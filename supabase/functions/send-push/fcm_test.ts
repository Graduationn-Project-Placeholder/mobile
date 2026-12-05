// The Firebase sender: the signed JWT, token reuse, and which errors drop a token.

import { assert, assertEquals, assertRejects } from "jsr:@std/assert@^1.0.0";
import { fcmSender, isDeadToken, readServiceAccount, SCOPE, type ServiceAccount, signJwt, TOKEN_URL } from "./fcm.ts";

const NOW = Date.parse("2027-03-01T12:00:00Z");

async function account(): Promise<{ sa: ServiceAccount; publicKey: CryptoKey }> {
  const pair = await crypto.subtle.generateKey(
    { name: "RSASSA-PKCS1-v1_5", modulusLength: 2048, publicExponent: new Uint8Array([1, 0, 1]), hash: "SHA-256" },
    true,
    ["sign", "verify"],
  );
  const der = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  const b64 = btoa(String.fromCharCode(...der)).replace(/(.{64})/g, "$1\n");
  return {
    sa: {
      project_id: "ecowatt-test",
      client_email: "push@ecowatt-test.iam.gserviceaccount.com",
      private_key: `-----BEGIN PRIVATE KEY-----\n${b64}\n-----END PRIVATE KEY-----\n`,
    },
    publicKey: pair.publicKey,
  };
}

const unb64url = (s: string) => Uint8Array.from(atob(s.replace(/-/g, "+").replace(/_/g, "/")), (c) => c.charCodeAt(0));

Deno.test("signJwt: RS256 over the header and claims, verifiable with the public key", async () => {
  const { sa, publicKey } = await account();
  const jwt = await signJwt(sa, 1_800_000_000);
  const [h, c, s] = jwt.split(".");
  assertEquals(JSON.parse(new TextDecoder().decode(unb64url(h))), { alg: "RS256", typ: "JWT" });
  assertEquals(JSON.parse(new TextDecoder().decode(unb64url(c))), {
    iss: sa.client_email,
    scope: SCOPE,
    aud: TOKEN_URL,
    iat: 1_800_000_000,
    exp: 1_800_003_600,
  });
  assert(!/[+/=]/.test(jwt), "base64url without padding");
  assert(
    await crypto.subtle.verify("RSASSA-PKCS1-v1_5", publicKey, unb64url(s), new TextEncoder().encode(`${h}.${c}`)),
  );
});

function fakeFetch(replies: Array<{ status: number; body: unknown }>, tokenExpires = 3600) {
  const calls: Array<{ url: string; init: RequestInit }> = [];
  let tokenCount = 0;
  const fn = (input: string | URL | Request, init?: RequestInit) => {
    const url = String(input);
    calls.push({ url, init: init ?? {} });
    if (url === TOKEN_URL) {
      tokenCount++;
      return Promise.resolve(Response.json({ access_token: `access-${tokenCount}`, expires_in: tokenExpires }));
    }
    const r = replies.shift() ?? { status: 200, body: { name: "projects/x/messages/1" } };
    return Promise.resolve(Response.json(r.body, { status: r.status }));
  };
  return { fn: fn as typeof fetch, calls, tokens: () => tokenCount };
}

const MSG = { title: "Hi", body: "There", data: { kind: "tip", notification_id: "n-1", ref_id: "" } };

Deno.test("send: the request goes to the project's endpoint with the access token and the message", async () => {
  const { sa } = await account();
  const f = fakeFetch([]);
  assertEquals(await fcmSender(sa, f.fn, () => NOW).send("phone-a", MSG), "sent");
  const [tokenCall, sendCall] = f.calls;
  assertEquals(tokenCall.url, TOKEN_URL);
  const form = new URLSearchParams(String(tokenCall.init.body));
  assertEquals(form.get("grant_type"), "urn:ietf:params:oauth:grant-type:jwt-bearer");
  assertEquals(form.get("assertion")!.split(".").length, 3);
  assertEquals(sendCall.url, "https://fcm.googleapis.com/v1/projects/ecowatt-test/messages:send");
  assertEquals((sendCall.init.headers as Record<string, string>).Authorization, "Bearer access-1");
  assertEquals(JSON.parse(String(sendCall.init.body)), {
    message: { token: "phone-a", notification: { title: "Hi", body: "There" }, data: MSG.data },
  });
});

Deno.test("send: the access token is reused until a minute before it expires", async () => {
  const { sa } = await account();
  const f = fakeFetch([]);
  let now = NOW;
  const sender = fcmSender(sa, f.fn, () => now);
  await sender.send("a", MSG);
  await sender.send("b", MSG);
  assertEquals(f.tokens(), 1);
  now += (3600 - 61) * 1000;
  await sender.send("c", MSG);
  assertEquals(f.tokens(), 1);
  now += 2000;
  await sender.send("d", MSG);
  assertEquals(f.tokens(), 2);
});

Deno.test("send: Firebase errors map to a dead token or a plain failure", async () => {
  const { sa } = await account();
  const err = (status: number, s: string, message: string, errorCode?: string) => ({
    status,
    body: {
      error: {
        code: status,
        status: s,
        message,
        details: errorCode ? [{ "@type": "type.googleapis.com/google.firebase.fcm.v1.FcmError", errorCode }] : [],
      },
    },
  });
  const cases: Array<[{ status: number; body: unknown }, string]> = [
    [err(404, "NOT_FOUND", "Requested entity was not found.", "UNREGISTERED"), "invalid_token"],
    [err(400, "INVALID_ARGUMENT", "The registration token is not a valid FCM registration token"), "invalid_token"],
    [err(400, "INVALID_ARGUMENT", "Invalid value at 'message.data[0].value'"), "failed"],
    [err(429, "RESOURCE_EXHAUSTED", "Quota exceeded", "QUOTA_EXCEEDED"), "failed"],
    [err(500, "INTERNAL", "Internal error", "INTERNAL"), "failed"],
    [err(401, "UNAUTHENTICATED", "Request had invalid authentication credentials"), "failed"],
    [{ status: 503, body: "not json" }, "failed"],
  ];
  const f = fakeFetch(cases.map(([r]) => r));
  const sender = fcmSender(sa, f.fn, () => NOW);
  for (const [, expected] of cases) assertEquals(await sender.send("t", MSG), expected);
});

Deno.test("send: a failed token request throws, so the handler counts that phone as failed", async () => {
  const { sa } = await account();
  const fn = (() => Promise.resolve(new Response("denied", { status: 400 }))) as typeof fetch;
  await assertRejects(() => fcmSender(sa, fn, () => NOW).send("t", MSG), Error, "HTTP 400");
});

Deno.test("isDeadToken: a 404 without details still counts", () => {
  assertEquals(isDeadToken(404, null), true);
  assertEquals(isDeadToken(400, null), false);
  assertEquals(isDeadToken(400, { error: { status: "INVALID_ARGUMENT" } }), false);
});

Deno.test("readServiceAccount: the three fields or nothing", () => {
  const ok = { project_id: "p", client_email: "e", private_key: "k", type: "service_account" };
  assertEquals(readServiceAccount(JSON.stringify(ok)), { project_id: "p", client_email: "e", private_key: "k" });
  for (const raw of [undefined, "", "{", "null", JSON.stringify({ project_id: "p", client_email: "e" })]) {
    assertEquals(readServiceAccount(raw), null, String(raw));
  }
});
