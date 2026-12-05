// Firebase Cloud Messaging HTTP v1. The service account JSON comes from the
// FCM_SERVICE_ACCOUNT secret. An access token is made from it with an
// RS256-signed JWT (WebCrypto, no library) and reused until a minute before
// it expires.

import type { PushMessage, Sender, SendResult } from "./push.ts";

export const TOKEN_URL = "https://oauth2.googleapis.com/token";
export const SCOPE = "https://www.googleapis.com/auth/firebase.messaging";

export interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

/** The parsed secret, or null when it is missing or incomplete. */
export function readServiceAccount(raw: string | undefined): ServiceAccount | null {
  if (!raw) return null;
  try {
    const o = JSON.parse(raw);
    if (typeof o.project_id === "string" && typeof o.client_email === "string" && typeof o.private_key === "string") {
      return { project_id: o.project_id, client_email: o.client_email, private_key: o.private_key };
    }
  } catch {
    // fall through
  }
  return null;
}

const b64url = (bytes: Uint8Array): string =>
  btoa(String.fromCharCode(...bytes)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
const b64urlText = (s: string): string => b64url(new TextEncoder().encode(s));

export async function signJwt(sa: ServiceAccount, nowS: number): Promise<string> {
  const header = b64urlText(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64urlText(
    JSON.stringify({ iss: sa.client_email, scope: SCOPE, aud: TOKEN_URL, iat: nowS, exp: nowS + 3600 }),
  );
  const pem = sa.private_key.replace(/-----(BEGIN|END) PRIVATE KEY-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, [
    "sign",
  ]);
  const signature = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`));
  return `${header}.${claims}.${b64url(new Uint8Array(signature))}`;
}

/**
 * A token Firebase will never accept again: the app was uninstalled
 * (UNREGISTERED, 404) or the token is not a token at all. Other errors
 * (quota, server, our own payload) keep the token.
 */
export function isDeadToken(status: number, body: unknown): boolean {
  const e = (body as { error?: Record<string, unknown> } | null)?.error;
  const details = Array.isArray(e?.details) ? e.details as Array<Record<string, unknown>> : [];
  if (status === 404 || details.some((d) => d?.errorCode === "UNREGISTERED")) return true;
  return status === 400 && e?.status === "INVALID_ARGUMENT" && /registration token/i.test(String(e?.message ?? ""));
}

export function fcmSender(sa: ServiceAccount, fetchFn: typeof fetch = fetch, now: () => number = Date.now): Sender {
  let cached: { token: string; until: number } | null = null;

  async function accessToken(): Promise<string> {
    if (cached && now() < cached.until) return cached.token;
    const res = await fetchFn(TOKEN_URL, {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
        assertion: await signJwt(sa, Math.floor(now() / 1000)),
      }),
    });
    if (!res.ok) throw new Error(`Firebase token request failed: HTTP ${res.status}`);
    const t = await res.json() as { access_token: string; expires_in: number };
    cached = { token: t.access_token, until: now() + (t.expires_in - 60) * 1000 };
    return t.access_token;
  }

  return {
    async send(token: string, message: PushMessage): Promise<SendResult> {
      const res = await fetchFn(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
        method: "POST",
        headers: { Authorization: `Bearer ${await accessToken()}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: { token, notification: { title: message.title, body: message.body }, data: message.data },
        }),
      });
      if (res.ok) {
        await res.body?.cancel();
        return "sent";
      }
      const body = await res.json().catch(() => null);
      return isDeadToken(res.status, body) ? "invalid_token" : "failed";
    },
  };
}
