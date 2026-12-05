// FN-01 and FN-02 (docs/10-testing.md) plus the webhook contract.

import { assertEquals, assertMatch } from "jsr:@std/assert@^1.0.0";
import { handlePush, type PushMessage, type PushStore, readWebhook, type Sender, type SendResult } from "./push.ts";

const SERVICE = "service-role-key";

function setup(prefs: Record<string, boolean> = {}, tokens: string[] = ["phone-a"]) {
  const removed: string[] = [];
  const asked: string[] = [];
  const store: PushStore = {
    enabled: (_u, kind) => {
      asked.push(kind);
      return Promise.resolve(prefs[kind] ?? true);
    },
    tokens: () => Promise.resolve([...tokens]),
    removeToken: (t) => {
      removed.push(t);
      return Promise.resolve();
    },
  };
  const sent: Array<{ token: string; message: PushMessage }> = [];
  const replies: Record<string, SendResult | Error> = {};
  const sender: Sender = {
    send: (token, message) => {
      sent.push({ token, message });
      const r = replies[token] ?? "sent";
      return r instanceof Error ? Promise.reject(r) : Promise.resolve(r);
    },
  };
  const logs: string[] = [];
  const call = async (body: unknown, opts: { key?: string; method?: string; noSender?: boolean } = {}) => {
    const res = await handlePush(
      new Request("http://localhost/send-push", {
        method: opts.method ?? "POST",
        headers: { Authorization: `Bearer ${opts.key ?? SERVICE}` },
        body: opts.method === "GET" ? undefined : typeof body === "string" ? body : JSON.stringify(body),
      }),
      { store, sender: opts.noSender ? null : sender, serviceKey: SERVICE, log: (m) => logs.push(m) },
    );
    return { status: res.status, body: await res.json() };
  };
  return { call, sent, removed, asked, replies, logs };
}

const webhook = (record: Record<string, unknown>) => ({
  type: "INSERT",
  table: "notifications",
  schema: "public",
  record: {
    id: "n-1",
    user_id: "u-1",
    kind: "complaint_status",
    title: "Your complaint was fixed",
    body: "The technician closed it.",
    ref_id: "c-9",
    ...record,
  },
  old_record: null,
});

Deno.test("FN-01 a type switched on is sent", async () => {
  const t = setup({ complaint_status: true });
  const r = await t.call(webhook({}));
  assertEquals(r.status, 200);
  assertEquals(r.body, { sent: 1, removed: 0, failed: 0 });
  assertEquals(t.sent.length, 1);
});

Deno.test("FN-01 a type switched off is not sent", async () => {
  const t = setup({ tip: false });
  const r = await t.call(webhook({ kind: "tip" }));
  assertEquals(r.body, { sent: 0, skipped: "switched off" });
  assertEquals(t.sent.length, 0);
});

Deno.test("FN-01 a safety alert is sent even when its type is switched off", async () => {
  const t = setup({ area_alert: false });
  const r = await t.call(webhook({ kind: "area_alert" }));
  assertEquals(r.body, { sent: 1, removed: 0, failed: 0 });
  assertEquals(t.asked, []); // the preference is not even read
});

Deno.test("FN-01 every other type follows its switch", async () => {
  for (const kind of ["complaint_status", "job_assigned", "tip", "badge", "level_up", "unusual_use", "meter_problem"]) {
    const on = setup({ [kind]: true });
    assertEquals((await on.call(webhook({ kind }))).body.sent, 1, `${kind} on`);
    const off = setup({ [kind]: false });
    assertEquals((await off.call(webhook({ kind }))).body.sent, 0, `${kind} off`);
  }
});

Deno.test("FN-02 two phones, one token rejected: both tried, the rejected one removed", async () => {
  const t = setup({}, ["phone-a", "phone-b"]);
  t.replies["phone-a"] = "invalid_token";
  const r = await t.call(webhook({}));
  assertEquals(t.sent.map((s) => s.token), ["phone-a", "phone-b"]);
  assertEquals(t.removed, ["phone-a"]);
  assertEquals(r.body, { sent: 1, removed: 1, failed: 0 });
});

Deno.test("FN-02 a failed send keeps the token, and a thrown error does not stop the other phones", async () => {
  const t = setup({}, ["phone-a", "phone-b", "phone-c"]);
  t.replies["phone-a"] = "failed";
  t.replies["phone-b"] = new Error("network down");
  const r = await t.call(webhook({}));
  assertEquals(t.sent.length, 3);
  assertEquals(t.removed, []);
  assertEquals(r.body, { sent: 1, removed: 0, failed: 2 });
  assertMatch(t.logs[0], /n-1: network down/);
});

Deno.test("no phones registered: nothing sent, 200", async () => {
  const t = setup({}, []);
  assertEquals((await t.call(webhook({}))).body, { sent: 0, removed: 0, failed: 0 });
});

Deno.test("the message carries the title, the body and string data", async () => {
  const t = setup();
  await t.call(webhook({ body: null, ref_id: null }));
  assertEquals(t.sent[0].message, {
    title: "Your complaint was fixed",
    body: "",
    data: { kind: "complaint_status", notification_id: "n-1", ref_id: "" },
  });
});

Deno.test("without the Firebase secret nothing is sent and the gap is logged", async () => {
  const t = setup();
  const r = await t.call(webhook({}), { noSender: true });
  assertEquals(r.status, 200);
  assertEquals(r.body, { sent: 0, skipped: "push not configured" });
  assertMatch(t.logs[0], /FCM_SERVICE_ACCOUNT/);
});

Deno.test("only the service key may call it", async () => {
  for (const key of ["", "anon-key", `${SERVICE}x`, SERVICE.slice(0, -1)]) {
    const t = setup();
    const r = await t.call(webhook({}), { key });
    assertEquals(r.status, 401, key);
    assertEquals(t.sent.length, 0);
  }
});

Deno.test("GET is refused", async () => {
  assertEquals((await setup().call(null, { method: "GET" })).status, 405);
});

Deno.test("a body that is not a notifications INSERT is refused", async () => {
  const t = setup();
  const bad = [
    "{oops",
    { ...webhook({}), type: "UPDATE" },
    { ...webhook({}), table: "complaints" },
    { type: "INSERT", table: "notifications", record: null },
    webhook({ user_id: 5 }),
    webhook({ title: null }),
    webhook({ kind: undefined }),
  ];
  for (const b of bad) assertEquals((await t.call(b)).status, 400, JSON.stringify(b));
  assertEquals(t.sent.length, 0);
});

Deno.test("readWebhook keeps the fields the push needs", () => {
  assertEquals(readWebhook(webhook({ extra: 1 })), {
    id: "n-1",
    user_id: "u-1",
    kind: "complaint_status",
    title: "Your complaint was fixed",
    body: "The technician closed it.",
    ref_id: "c-9",
  });
  assertEquals(readWebhook(null), null);
  assertEquals(readWebhook("text"), null);
});
