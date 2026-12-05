// The ingest steps in order (docs/07 section 2). Every database call goes
// through `IngestStore`, so the tests run this file against an in-memory fake
// and index.ts plugs in Supabase.

import { bearer, json, sha256Hex } from "../_shared/http.ts";
import {
  checkRow,
  DEFAULT_HOME_MAX_W,
  type FlagCode,
  type GoodRow,
  MAX_ROWS,
  parseBody,
  UPLOADS_PER_MINUTE,
} from "./checks.ts";
import { type Appliance, detect, type DetEvent, diffEvents, type EventOp, type LiveAppliance } from "./detect.ts";

export interface Device {
  id: string;
  home_id: string;
  revoked_at: string | null;
  max_power_w: number | null;
}

export interface FlagRow {
  device_id: string | null;
  home_id: string | null;
  device_recorded_at: string | null;
  reason_code: FlagCode;
  reason_detail: Record<string, unknown>;
  raw_payload: unknown;
  group_no: 1;
}

export interface StoredReading {
  recorded_at: string;
  active_power_w: number;
  reactive_power_var: number | null;
  voltage_v: number | null;
  power_factor: number | null;
}

export interface LiveRow {
  last_recorded_at: string;
  active_power_w: number;
  reactive_power_var: number | null;
  voltage_v: number | null;
  power_factor: number | null;
  unknown_power_w: number;
  level_w: number | null;
  level_var: number | null;
  change_at: string | null;
  final_state: Record<string, LiveAppliance>;
}

export interface DetectorInput {
  live: LiveRow | null;
  appliances: Appliance[];
  events: DetEvent[];
}

export interface IngestStore {
  findDevice(tokenHash: string): Promise<Device | null>;
  registerRequest(deviceId: string, limit: number): Promise<boolean>;
  addFlags(flags: FlagRow[]): Promise<void>;
  /** Inserts with "on conflict do nothing"; returns how many rows were new. */
  insertReadings(deviceId: string, homeId: string, rows: GoodRow[]): Promise<number>;
  touchDevice(deviceId: string, firmwareVersion: string | null, seenAt: string): Promise<void>;
  loadDetector(deviceId: string): Promise<DetectorInput>;
  readingsAfter(deviceId: string, after: string, limit: number): Promise<StoredReading[]>;
  applyDetection(
    deviceId: string,
    expectedLast: string | null,
    live: LiveRow,
    ops: EventOp[],
    deleted: string[],
  ): Promise<void>;
}

/** Rows the detector catches up on in one upload after a failure. */
export const CATCH_UP_ROWS = 900;

export interface IngestDeps {
  store: IngestStore;
  now: () => number;
  log: (message: string) => void;
}

export async function handleIngest(req: Request, deps: IngestDeps): Promise<Response> {
  const { store, now, log } = deps;
  if (req.method !== "POST") return json(405, { error: "method not allowed" });

  const text = await req.text();
  let body: unknown = undefined;
  let bodyOk = true;
  try {
    body = JSON.parse(text);
  } catch {
    bodyOk = false;
  }
  const rawPayload = bodyOk ? body : { raw: text.slice(0, 2000) };

  // Step 1: the device key.
  const token = bearer(req);
  const device = token ? await store.findDevice(await sha256Hex(token)) : null;
  if (!device || device.revoked_at !== null) {
    await store.addFlags([{
      device_id: device?.id ?? null,
      home_id: device?.home_id ?? null,
      device_recorded_at: null,
      reason_code: "auth_invalid_key",
      reason_detail: { reason: !token ? "missing" : device ? "revoked" : "unknown" },
      raw_payload: rawPayload,
      group_no: 1,
    }]);
    return json(401, { error: "invalid device key" });
  }

  const flag = (
    code: FlagCode,
    detail: Record<string, unknown>,
    payload: unknown,
    at: string | null = null,
  ): FlagRow => ({
    device_id: device.id,
    home_id: device.home_id,
    device_recorded_at: at,
    reason_code: code,
    reason_detail: detail,
    raw_payload: payload,
    group_no: 1,
  });

  const parsed = bodyOk ? parseBody(body) : { ok: false as const, error: "malformed body" };
  if (!parsed.ok) {
    await store.addFlags([flag("schema_malformed", { reason: bodyOk ? "no readings" : "not json" }, rawPayload)]);
    return json(400, { error: "malformed body" });
  }

  // Step 2: upload size, then the per-minute limit.
  if (parsed.rows.length > MAX_ROWS) {
    await store.addFlags([
      flag("rate_limit_exceeded", { batch_size: parsed.rows.length, limit: MAX_ROWS }, rawPayload),
    ]);
    return json(429, { error: "rate limit" });
  }
  if (!(await store.registerRequest(device.id, UPLOADS_PER_MINUTE))) {
    await store.addFlags([flag("rate_limit_exceeded", { uploads_per_minute_limit: UPLOADS_PER_MINUTE }, rawPayload)]);
    return json(429, { error: "rate limit" });
  }

  // Steps 3 to 5: one bad row never blocks the others.
  const nowMs = now();
  const homeMax = device.max_power_w ?? DEFAULT_HOME_MAX_W;
  const good: GoodRow[] = [];
  const flags: FlagRow[] = [];
  const seen = new Set<string>();
  for (const raw of parsed.rows) {
    const r = checkRow(raw, nowMs, homeMax);
    if (!r.ok) {
      flags.push(flag(r.code, r.detail, raw ?? null, r.recorded_at));
    } else if (!seen.has(r.row.recorded_at)) {
      seen.add(r.row.recorded_at);
      good.push(r.row);
    }
  }
  if (flags.length > 0) await store.addFlags(flags);

  // Step 6: store. A repeat of a stored row is a duplicate, not an error.
  let accepted = 0;
  if (good.length > 0) {
    try {
      accepted = await store.insertReadings(device.id, device.home_id, good);
    } catch (e) {
      log(`ingest ${device.id}: storing readings failed: ${(e as Error).message}`);
      return json(500, { error: "storage failed" });
    }
  }
  const duplicates = parsed.rows.length - flags.length - accepted;

  // Step 8 (device part): seen now, whatever detection does.
  try {
    await store.touchDevice(device.id, parsed.firmwareVersion, new Date(nowMs).toISOString());
  } catch (e) {
    log(`ingest ${device.id}: updating the device failed: ${(e as Error).message}`);
  }

  // Steps 7 and 8: detection and the live row, in one database transaction.
  // The readings are already stored; a failure here is logged, and the next
  // upload carries on from the live row.
  if (good.length > 0) {
    try {
      await runDetection(store, device.id);
    } catch (e) {
      log(`ingest ${device.id}: detection skipped: ${(e as Error).message}`);
    }
  }

  return json(200, { accepted, flagged: flags.length, duplicates });
}

// Runs every stored row newer than the live row, so rows left behind by a
// failed run are picked up by the next upload. A meter with no live row yet
// starts from its oldest stored row.
async function runDetection(store: IngestStore, deviceId: string): Promise<void> {
  const { live, appliances, events } = await store.loadDetector(deviceId);
  const after = live?.last_recorded_at ?? new Date(0).toISOString();
  const rows = await store.readingsAfter(deviceId, after, CATCH_UP_ROWS);
  if (rows.length === 0) return; // only rows older than the live row arrived

  const result = detect(
    {
      prev_at: live?.last_recorded_at ?? null,
      prev_w: live?.active_power_w ?? null,
      prev_var: live?.reactive_power_var ?? null,
      level_w: live?.level_w ?? null,
      level_var: live?.level_var ?? null,
      change_at: live?.change_at ?? null,
      events,
    },
    appliances,
    rows,
  );
  const last = rows.reduce((a, b) => (Date.parse(b.recorded_at) > Date.parse(a.recorded_at) ? b : a));
  const { ops, deleted } = diffEvents(events, result.state.events);
  await store.applyDetection(
    deviceId,
    live?.last_recorded_at ?? null,
    {
      last_recorded_at: last.recorded_at,
      active_power_w: last.active_power_w,
      reactive_power_var: last.reactive_power_var,
      voltage_v: last.voltage_v,
      power_factor: last.power_factor,
      unknown_power_w: result.unknown_power_w,
      level_w: result.state.level_w,
      level_var: result.state.level_var,
      change_at: result.state.change_at,
      final_state: result.final_state,
    },
    ops,
    deleted,
  );
}
