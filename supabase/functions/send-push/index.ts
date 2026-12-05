// send-push wiring: Supabase for preferences and tokens, Firebase for sending.
// Database webhook: notifications, INSERT, POST to this function with the
// header "Authorization: Bearer <service role key>", set up once in the dashboard.

import { createClient } from "npm:@supabase/supabase-js@2.45.0";
import { fcmSender, readServiceAccount } from "./fcm.ts";
import { handlePush, type PushStore } from "./push.ts";

const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const db = createClient(Deno.env.get("SUPABASE_URL")!, serviceKey, { auth: { persistSession: false } });
const account = readServiceAccount(Deno.env.get("FCM_SERVICE_ACCOUNT"));

const store: PushStore = {
  async enabled(userId, kind) {
    const { data, error } = await db.rpc("notifications_enabled", { p_user_id: userId, p_kind: kind });
    if (error) throw error;
    return data === true;
  },
  async tokens(userId) {
    const { data, error } = await db.from("push_tokens").select("token").eq("user_id", userId);
    if (error) throw error;
    return (data ?? []).map((r) => r.token as string);
  },
  async removeToken(token) {
    const { error } = await db.from("push_tokens").delete().eq("token", token);
    if (error) console.error(`removing a dead push token failed: ${error.message}`);
  },
};

Deno.serve((req) =>
  handlePush(req, { store, sender: account ? fcmSender(account) : null, serviceKey, log: console.error })
);
