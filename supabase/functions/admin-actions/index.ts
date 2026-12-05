// admin-actions wiring. The service client reads logins and changes roles;
// pairing runs through a client that carries the caller's own login, so the
// pair_device database function sees who is asking.

import { createClient } from "npm:@supabase/supabase-js@2.45.0";
import { type AdminDeps, handleAdmin, newDeviceKey } from "./actions.ts";

const url = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const service = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

const deps: AdminDeps = {
  async caller(jwt) {
    const { data, error } = await service.auth.getUser(jwt);
    if (error || !data.user) return null;
    return { id: data.user.id, role: (data.user.app_metadata?.role as string | undefined) ?? "user" };
  },
  async pairDevice(jwt, homeId, tokenHash, firmwareVersion) {
    const asCaller = createClient(url, anonKey, {
      auth: { persistSession: false },
      global: { headers: { Authorization: `Bearer ${jwt}` } },
    });
    const { data, error } = await asCaller.rpc("pair_device", {
      p_home_id: homeId,
      p_token_hash: tokenHash,
      p_firmware_version: firmwareVersion,
    });
    if (error) throw new Error(error.message);
    return data as string;
  },
  async roleOf(userId) {
    const { data, error } = await service.auth.admin.getUserById(userId);
    if (error || !data.user) return null;
    return (data.user.app_metadata?.role as string | undefined) ?? "user";
  },
  async setRole(userId, role) {
    const { error } = await service.auth.admin.updateUserById(userId, { app_metadata: { role } });
    if (error) throw new Error(error.message);
  },
  async audit(row) {
    const { error } = await service.from("audit_log").insert(row);
    if (error) throw new Error(error.message);
  },
  newKey: newDeviceKey,
  log: console.error,
};

Deno.serve((req) => handleAdmin(req, deps));
