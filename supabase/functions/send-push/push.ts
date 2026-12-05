// send-push: one Firebase push to each of a person's phones for every new
// notification row (docs/09 section 6). The database webhook on
// notifications INSERT calls it with the service role key.

import { isServiceCall, json } from "../_shared/http.ts";

/** Safety notices reach every phone: this type cannot be switched off. */
export const ALWAYS_SENT = new Set(["area_alert"]);

export interface NotificationRow {
  id: string;
  user_id: string;
  kind: string;
  title: string;
  body: string | null;
  ref_id: string | null;
}

export interface PushMessage {
  title: string;
  body: string;
  data: Record<string, string>; // Firebase data values must be strings
}

export type SendResult = "sent" | "invalid_token" | "failed";

export interface PushStore {
  enabled(userId: string, kind: string): Promise<boolean>;
  tokens(userId: string): Promise<string[]>;
  removeToken(token: string): Promise<void>;
}

export interface Sender {
  send(token: string, message: PushMessage): Promise<SendResult>;
}

export interface PushDeps {
  store: PushStore;
  sender: Sender | null; // null until the Firebase secret is set
  serviceKey: string;
  log: (message: string) => void;
}

/** The row from a Supabase database webhook, or null when it is not a notifications INSERT. */
export function readWebhook(body: unknown): NotificationRow | null {
  if (body === null || typeof body !== "object") return null;
  const b = body as Record<string, unknown>;
  if (b.type !== "INSERT" || b.table !== "notifications") return null;
  const r = b.record as Record<string, unknown> | null;
  if (
    !r || typeof r.id !== "string" || typeof r.user_id !== "string" || typeof r.kind !== "string" ||
    typeof r.title !== "string"
  ) {
    return null;
  }
  return {
    id: r.id,
    user_id: r.user_id,
    kind: r.kind,
    title: r.title,
    body: typeof r.body === "string" ? r.body : null,
    ref_id: typeof r.ref_id === "string" ? r.ref_id : null,
  };
}

export async function handlePush(req: Request, deps: PushDeps): Promise<Response> {
  const { store, sender, log } = deps;
  if (req.method !== "POST") return json(405, { error: "method not allowed" });
  if (!isServiceCall(req, deps.serviceKey)) return json(401, { error: "service key required" });

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "not json" });
  }
  const n = readWebhook(body);
  if (!n) return json(400, { error: "expected a notifications INSERT" });

  if (!sender) {
    log("send-push: FCM_SERVICE_ACCOUNT is not set, so no push was sent");
    return json(200, { sent: 0, skipped: "push not configured" });
  }
  if (!ALWAYS_SENT.has(n.kind) && !(await store.enabled(n.user_id, n.kind))) {
    return json(200, { sent: 0, skipped: "switched off" });
  }

  const message: PushMessage = {
    title: n.title,
    body: n.body ?? "",
    data: { kind: n.kind, notification_id: n.id, ref_id: n.ref_id ?? "" },
  };
  let sent = 0;
  let removed = 0;
  let failed = 0;
  for (const token of await store.tokens(n.user_id)) {
    let result: SendResult;
    try {
      result = await sender.send(token, message);
    } catch (e) {
      log(`send-push ${n.id}: ${(e as Error).message}`);
      result = "failed";
    }
    if (result === "sent") {
      sent++;
    } else if (result === "invalid_token") {
      await store.removeToken(token); // the app was removed or signed out
      removed++;
    } else {
      failed++;
    }
  }
  return json(200, { sent, removed, failed });
}
