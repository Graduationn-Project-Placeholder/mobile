// FN-05 to FN-07 (docs/10-testing.md). The fake pair_device applies the same
// rules as the database function; pairing_test.sql checks the real one
// (revoking the old key, the audit row, the technician's job).

import { assert, assertEquals, assertMatch, assertNotEquals } from "jsr:@std/assert@^1.0.0";
import { sha256Hex } from "../_shared/http.ts";
import { type AdminDeps, type AuditRow, type Caller, handleAdmin, newDeviceKey } from "./actions.ts";

const HOME = "11111111-1111-4111-8111-111111111111";
const OTHER_HOME = "22222222-2222-4222-8222-222222222222";
const OWNER: Caller = { id: "aaaaaaaa-0000-4000-8000-000000000001", role: "user" };
const TECH_WITH_JOB: Caller = { id: "aaaaaaaa-0000-4000-8000-000000000002", role: "technician" };
const TECH_NO_JOB: Caller = { id: "aaaaaaaa-0000-4000-8000-000000000003", role: "technician" };
const ADMIN: Caller = { id: "aaaaaaaa-0000-4000-8000-000000000004", role: "app_admin" };
const STRANGER: Caller = { id: "aaaaaaaa-0000-4000-8000-000000000005", role: "user" };
const ALL = [OWNER, TECH_WITH_JOB, TECH_NO_JOB, ADMIN, STRANGER];

function setup() {
  const paired: Array<{ jwt: string; homeId: string; hash: string; fw: string | null }> = [];
  const roles = new Map(ALL.map((c) => [c.id, c.role]));
  const audits: AuditRow[] = [];
  const logs: string[] = [];
  const fail: { audit?: boolean; setRole?: boolean; rpc?: string } = {};
  let n = 0;
  const deps: AdminDeps = {
    caller: (jwt) => Promise.resolve(ALL.find((c) => `jwt-${c.id}` === jwt) ?? null),
    pairDevice: (jwt, homeId, hash, fw) => {
      if (fail.rpc) return Promise.reject(new Error(fail.rpc));
      if (homeId === OTHER_HOME) return Promise.reject(new Error(`Home ${homeId} not found`));
      const who = ALL.find((c) => `jwt-${c.id}` === jwt)!;
      const allowed = who === OWNER || who === TECH_WITH_JOB || who.role === "app_admin";
      if (!allowed) return Promise.reject(new Error("Not allowed to pair a meter to this home"));
      paired.push({ jwt, homeId, hash, fw });
      return Promise.resolve(`device-${paired.length}`);
    },
    roleOf: (id) => Promise.resolve(roles.get(id) ?? null),
    setRole: (id, role) => {
      if (fail.setRole) return Promise.reject(new Error("auth down"));
      roles.set(id, role);
      return Promise.resolve();
    },
    audit: (row) => {
      if (fail.audit) return Promise.reject(new Error("audit down"));
      audits.push(row);
      return Promise.resolve();
    },
    newKey: () => `ew_${String(++n).padStart(48, "0")}`,
    log: (m) => logs.push(m),
  };
  const call = async (who: Caller | null, body: unknown, method = "POST") => {
    const headers: Record<string, string> = {};
    if (who) headers.Authorization = `Bearer jwt-${who.id}`;
    const res = await handleAdmin(
      new Request("http://localhost/admin-actions", {
        method,
        headers,
        body: method === "GET" ? undefined : typeof body === "string" ? body : JSON.stringify(body),
      }),
      deps,
    );
    return { status: res.status, body: await res.json() };
  };
  return { call, paired, roles, audits, logs, fail };
}

// FN-05 ---------------------------------------------------------------------

Deno.test("FN-05 owner, technician with the job, technician without it, admin: allowed, allowed, refused, allowed", async () => {
  const cases: Array<[Caller, number]> = [[OWNER, 200], [TECH_WITH_JOB, 200], [TECH_NO_JOB, 403], [ADMIN, 200], [
    STRANGER,
    403,
  ]];
  for (const [who, status] of cases) {
    const t = setup();
    const r = await t.call(who, { action: "pair_device", home_id: HOME });
    assertEquals(r.status, status, who.id);
    if (status === 403) {
      assertEquals(r.body, { error: "not allowed to pair a meter to this home" });
      assertEquals(t.paired.length, 0);
    }
  }
});

Deno.test("FN-05 the key is returned once and only its hash reaches the database", async () => {
  const t = setup();
  const r = await t.call(OWNER, { action: "pair_device", home_id: HOME, firmware_version: "2.0.1" });
  assertEquals(r.body, { device: { id: "device-1", home_id: HOME }, plaintext_token: `ew_${"0".repeat(47)}1` });
  const key = r.body.plaintext_token as string;
  assertEquals(t.paired, [{ jwt: `jwt-${OWNER.id}`, homeId: HOME, hash: await sha256Hex(key), fw: "2.0.1" }]);
  assert(!JSON.stringify(t.paired).includes(key), "the plain key never goes to the database");
});

Deno.test("FN-05 pairing runs with the caller's own login, never the service key", async () => {
  const t = setup();
  await t.call(TECH_WITH_JOB, { action: "pair_device", home_id: HOME });
  assertEquals(t.paired[0].jwt, `jwt-${TECH_WITH_JOB.id}`);
});

Deno.test("FN-06 pairing a home again gives a new key and a new hash", async () => {
  const t = setup();
  const first = await t.call(OWNER, { action: "pair_device", home_id: HOME });
  const second = await t.call(TECH_WITH_JOB, { action: "pair_device", home_id: HOME });
  assertNotEquals(first.body.plaintext_token, second.body.plaintext_token);
  assertNotEquals(t.paired[0].hash, t.paired[1].hash);
  assertEquals(second.body.device.id, "device-2");
});

Deno.test("pair_device input: a bad home id, a bad firmware version, an unknown home", async () => {
  const t = setup();
  for (const home_id of [undefined, "", "not-a-uuid", 5]) {
    assertEquals((await t.call(OWNER, { action: "pair_device", home_id })).status, 400, String(home_id));
  }
  for (const firmware_version of [12, "x".repeat(33)]) {
    assertEquals((await t.call(OWNER, { action: "pair_device", home_id: HOME, firmware_version })).status, 400);
  }
  assertEquals((await t.call(OWNER, { action: "pair_device", home_id: HOME, firmware_version: null })).status, 200);
  const missing = await t.call(ADMIN, { action: "pair_device", home_id: OTHER_HOME });
  assertEquals(missing, { status: 404, body: { error: "home not found" } });
});

Deno.test("pair_device: any other database error is logged and not shown", async () => {
  const t = setup();
  t.fail.rpc = "duplicate key value violates unique constraint devices_device_token_key";
  const r = await t.call(OWNER, { action: "pair_device", home_id: HOME });
  assertEquals(r, { status: 400, body: { error: "pairing failed" } });
  assertMatch(t.logs[0], /duplicate key/);
});

Deno.test("newDeviceKey: ew_ and 48 hex characters, different every time", () => {
  const keys = new Set(Array.from({ length: 100 }, newDeviceKey));
  assertEquals(keys.size, 100);
  for (const k of keys) assertMatch(k, /^ew_[0-9a-f]{48}$/);
});

// FN-07 ---------------------------------------------------------------------

Deno.test("FN-07 assign_role as admin: changed, with an audit row", async () => {
  const t = setup();
  const r = await t.call(ADMIN, { action: "assign_role", target_user_id: STRANGER.id, role: "technician" });
  assertEquals(r, { status: 200, body: { ok: true, user_id: STRANGER.id, role: "technician" } });
  assertEquals(t.roles.get(STRANGER.id), "technician");
  assertEquals(t.audits, [{
    actor_id: ADMIN.id,
    actor_role: "app_admin",
    action: "role_assigned",
    target_table: "auth.users",
    target_id: STRANGER.id,
    before_state: { role: "user" },
    after_state: { role: "technician" },
  }]);
});

Deno.test("FN-07 assign_role as a user or a technician: refused, nothing changed", async () => {
  for (const who of [OWNER, TECH_WITH_JOB]) {
    const t = setup();
    const r = await t.call(who, { action: "assign_role", target_user_id: who.id, role: "app_admin" });
    assertEquals(r, { status: 403, body: { error: "admins only" } });
    assertEquals(t.roles.get(who.id), who.role);
    assertEquals(t.audits, []);
  }
});

Deno.test("FN-07 an unknown role, a bad user id, an unknown user: refused", async () => {
  const t = setup();
  for (const role of ["superuser", "ADMIN", "", null]) {
    const r = await t.call(ADMIN, { action: "assign_role", target_user_id: STRANGER.id, role });
    assertEquals(r.status, 400, String(role));
  }
  assertEquals((await t.call(ADMIN, { action: "assign_role", target_user_id: "x", role: "user" })).status, 400);
  const ghost = "bbbbbbbb-0000-4000-8000-000000000009";
  assertEquals((await t.call(ADMIN, { action: "assign_role", target_user_id: ghost, role: "user" })).status, 404);
  assertEquals(t.audits, []);
  assertEquals(t.roles.get(STRANGER.id), "user");
});

Deno.test("FN-07 an admin cannot remove their own admin role, but may set it again", async () => {
  const t = setup();
  const r = await t.call(ADMIN, { action: "assign_role", target_user_id: ADMIN.id, role: "user" });
  assertEquals(r.status, 400);
  assertEquals(t.roles.get(ADMIN.id), "app_admin");
  assertEquals(
    (await t.call(ADMIN, { action: "assign_role", target_user_id: ADMIN.id, role: "app_admin" })).status,
    200,
  );
});

Deno.test("FN-07 the role change fails: 500, no audit row", async () => {
  const t = setup();
  t.fail.setRole = true;
  const r = await t.call(ADMIN, { action: "assign_role", target_user_id: STRANGER.id, role: "technician" });
  assertEquals(r, { status: 500, body: { error: "the role was not changed" } });
  assertEquals(t.audits, []);
});

Deno.test("FN-07 the audit row fails after the change: 200 and a log line", async () => {
  const t = setup();
  t.fail.audit = true;
  const r = await t.call(ADMIN, { action: "assign_role", target_user_id: STRANGER.id, role: "technician" });
  assertEquals(r.status, 200);
  assertMatch(t.logs[0], /audit row failed: audit down/);
});

// Common ------------------------------------------------------------------

Deno.test("no login or an unknown login: 401", async () => {
  const t = setup();
  assertEquals((await t.call(null, { action: "pair_device", home_id: HOME })).status, 401);
  assertEquals((await t.call({ id: "nobody", role: "user" }, { action: "pair_device", home_id: HOME })).status, 401);
  assertEquals(t.paired, []);
});

Deno.test("GET, a body that is not an object, and an unknown action are refused", async () => {
  const t = setup();
  assertEquals((await t.call(OWNER, null, "GET")).status, 405);
  for (const body of ["{oops", "[1]", "null", "7"]) assertEquals((await t.call(OWNER, body)).status, 400, body);
  assertEquals((await t.call(OWNER, { action: "drop_tables" })).body, { error: "unknown action" });
});
