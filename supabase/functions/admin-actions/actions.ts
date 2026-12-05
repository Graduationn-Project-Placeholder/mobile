// admin-actions: the two jobs that need a server.
//
// pair_device: makes a new meter key, returns it once and stores only its
// SHA-256 hash. The pair_device database function runs with the caller's own
// login, so its checks decide who may pair (owner, technician on an open
// installation job, admin), and it revokes the old key and writes the audit row.
//
// assign_role: an admin sets someone's role in their app_metadata, the place
// the database's row-level security reads it from, and the change is audited.

import { bearer, json, sha256Hex } from "../_shared/http.ts";

export const ROLES = ["user", "technician", "app_admin"];
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export interface Caller {
  id: string;
  role: string;
}

export interface AuditRow {
  actor_id: string;
  actor_role: string;
  action: string;
  target_table: string;
  target_id: string;
  before_state: Record<string, unknown>;
  after_state: Record<string, unknown>;
}

export interface AdminDeps {
  /** The signed-in user behind a login token, or null. */
  caller(jwt: string): Promise<Caller | null>;
  /** Calls the pair_device database function as the caller; returns the new device id. */
  pairDevice(jwt: string, homeId: string, tokenHash: string, firmwareVersion: string | null): Promise<string>;
  /** The user's current role, or null when there is no such user. */
  roleOf(userId: string): Promise<string | null>;
  setRole(userId: string, role: string): Promise<void>;
  audit(row: AuditRow): Promise<void>;
  newKey(): string;
  log: (message: string) => void;
}

/** "ew_" and 48 hex characters: 192 random bits. */
export function newDeviceKey(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(24));
  return "ew_" + Array.from(bytes, (b) => b.toString(16).padStart(2, "0")).join("");
}

export async function handleAdmin(req: Request, deps: AdminDeps): Promise<Response> {
  if (req.method !== "POST") return json(405, { error: "method not allowed" });
  const jwt = bearer(req);
  const caller = jwt ? await deps.caller(jwt) : null;
  if (!caller) return json(401, { error: "sign in first" });

  let body: Record<string, unknown>;
  try {
    const parsed = await req.json();
    if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) throw new Error();
    body = parsed;
  } catch {
    return json(400, { error: "the body must be a JSON object" });
  }

  if (body.action === "pair_device") return await pairDevice(jwt, body, deps);
  if (body.action === "assign_role") return await assignRole(caller, body, deps);
  return json(400, { error: "unknown action" });
}

async function pairDevice(jwt: string, body: Record<string, unknown>, deps: AdminDeps): Promise<Response> {
  const homeId = body.home_id;
  if (typeof homeId !== "string" || !UUID.test(homeId)) return json(400, { error: "home_id must be a uuid" });
  const fw = body.firmware_version;
  if (fw !== undefined && fw !== null && (typeof fw !== "string" || fw.length > 32)) {
    return json(400, { error: "firmware_version must be text of up to 32 characters" });
  }

  const key = deps.newKey();
  let deviceId: string;
  try {
    deviceId = await deps.pairDevice(jwt, homeId, await sha256Hex(key), (fw as string | undefined) ?? null);
  } catch (e) {
    const message = (e as Error).message;
    if (/not allowed/i.test(message)) return json(403, { error: "not allowed to pair a meter to this home" });
    if (/not found/i.test(message)) return json(404, { error: "home not found" });
    deps.log(`pair_device ${homeId}: ${message}`);
    return json(400, { error: "pairing failed" });
  }
  // The only time the key leaves the server. The database keeps the hash.
  return json(200, { device: { id: deviceId, home_id: homeId }, plaintext_token: key });
}

async function assignRole(caller: Caller, body: Record<string, unknown>, deps: AdminDeps): Promise<Response> {
  if (caller.role !== "app_admin") return json(403, { error: "admins only" });
  const target = body.target_user_id;
  const role = body.role;
  if (typeof target !== "string" || !UUID.test(target)) return json(400, { error: "target_user_id must be a uuid" });
  if (typeof role !== "string" || !ROLES.includes(role)) {
    return json(400, { error: `role must be one of ${ROLES.join(", ")}` });
  }
  if (target === caller.id && role !== "app_admin") {
    return json(400, { error: "an admin cannot remove their own admin role" });
  }
  const before = await deps.roleOf(target);
  if (before === null) return json(404, { error: "user not found" });

  try {
    await deps.setRole(target, role);
  } catch (e) {
    deps.log(`assign_role ${target}: ${(e as Error).message}`);
    return json(500, { error: "the role was not changed" });
  }
  try {
    await deps.audit({
      actor_id: caller.id,
      actor_role: caller.role,
      action: "role_assigned",
      target_table: "auth.users",
      target_id: target,
      before_state: { role: before },
      after_state: { role },
    });
  } catch (e) {
    deps.log(`assign_role ${target}: the audit row failed: ${(e as Error).message}`);
  }
  return json(200, { ok: true, user_id: target, role });
}
