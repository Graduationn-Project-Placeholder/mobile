// Group 1 checks on every upload (docs/07 section 2, docs/05 section 2).
// Pure functions: no database, no clock of their own.

export const MAX_ROWS = 60;
export const UPLOADS_PER_MINUTE = 15;
export const VOLTAGE_MIN = 180;
export const VOLTAGE_MAX = 260;
export const DEFAULT_HOME_MAX_W = 15000;
export const MAX_AGE_MS = 24 * 3600 * 1000;
export const MAX_AHEAD_MS = 60 * 1000;
export const PF_FLOOR = 0.1;
export const PF_FLOOR_ABOVE_W = 10;

export type FlagCode =
  | "auth_invalid_key"
  | "rate_limit_exceeded"
  | "schema_malformed"
  | "ts_too_old"
  | "ts_future"
  | "bounds_voltage"
  | "bounds_power"
  | "bounds_power_factor";

export interface GoodRow {
  recorded_at: string;
  active_power_w: number;
  max_power_w: number | null;
  voltage_v: number | null;
  power_factor: number | null;
  reactive_power_var: number;
}

export type RowResult =
  | { ok: true; row: GoodRow }
  | { ok: false; code: FlagCode; detail: Record<string, unknown>; recorded_at: string | null };

export type ParsedBody =
  | { ok: true; rows: unknown[]; firmwareVersion: string | null }
  | { ok: false; error: string };

// ISO 8601 with a zone, so a local time can never be read as UTC.
const ISO_UTC = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d{1,6})?(Z|[+-]\d{2}:\d{2})$/;

/** `{"readings": [...]}` or a bare object holding one row. */
export function parseBody(body: unknown): ParsedBody {
  if (body === null || typeof body !== "object" || Array.isArray(body)) {
    return { ok: false, error: "malformed body" };
  }
  const o = body as Record<string, unknown>;
  const fw = typeof o.firmware_version === "string" && o.firmware_version.length > 0 &&
      o.firmware_version.length <= 32
    ? o.firmware_version
    : null;
  if ("readings" in o) {
    if (!Array.isArray(o.readings) || o.readings.length === 0) {
      return { ok: false, error: "malformed body" };
    }
    return { ok: true, rows: o.readings, firmwareVersion: fw };
  }
  if ("recorded_at" in o || "active_power_w" in o) {
    return { ok: true, rows: [o], firmwareVersion: fw };
  }
  return { ok: false, error: "malformed body" };
}

/** Reactive power: as sent, else from power and power factor, else 0. */
export function deriveVar(p: number, q: number | null, pf: number | null): number {
  if (q !== null) return q;
  if (pf !== null && pf > 0 && pf <= 1) {
    const s = p / pf;
    return Math.round(Math.sqrt(Math.max(0, s * s - p * p)) * 10) / 10;
  }
  return 0;
}

type Num = { ok: true; value: number | null } | { ok: false };

// Absent or null is fine for optional fields; anything else must be a finite number.
function optionalNumber(o: Record<string, unknown>, key: string): Num {
  const v = o[key];
  if (v === undefined || v === null) return { ok: true, value: null };
  if (typeof v === "number" && Number.isFinite(v)) return { ok: true, value: v };
  return { ok: false };
}

/** Steps 3 to 5 for one row, in order. The first failure decides the code. */
export function checkRow(raw: unknown, nowMs: number, homeMaxW: number): RowResult {
  if (raw === null || typeof raw !== "object" || Array.isArray(raw)) {
    return { ok: false, code: "schema_malformed", detail: { reason: "not an object" }, recorded_at: null };
  }
  const o = raw as Record<string, unknown>;
  const ts = typeof o.recorded_at === "string" && ISO_UTC.test(o.recorded_at) ? Date.parse(o.recorded_at) : NaN;
  const p = optionalNumber(o, "active_power_w");
  const peak = optionalNumber(o, "max_power_w");
  const v = optionalNumber(o, "voltage_v");
  const pf = optionalNumber(o, "power_factor");
  const q = optionalNumber(o, "reactive_power_var");
  if (!Number.isFinite(ts) || !p.ok || p.value === null || !peak.ok || !v.ok || !pf.ok || !q.ok) {
    return {
      ok: false,
      code: "schema_malformed",
      detail: { recorded_at: o.recorded_at ?? null, active_power_w: o.active_power_w ?? null },
      recorded_at: null,
    };
  }
  const at = new Date(ts).toISOString();
  const power = p.value;

  if (ts < nowMs - MAX_AGE_MS) {
    return { ok: false, code: "ts_too_old", detail: { value: at, limit_hours: 24 }, recorded_at: at };
  }
  if (ts > nowMs + MAX_AHEAD_MS) {
    return { ok: false, code: "ts_future", detail: { value: at, limit_seconds: 60 }, recorded_at: at };
  }
  if (v.value !== null && (v.value < VOLTAGE_MIN || v.value > VOLTAGE_MAX)) {
    return {
      ok: false,
      code: "bounds_voltage",
      detail: { value: v.value, min: VOLTAGE_MIN, max: VOLTAGE_MAX, unit: "V" },
      recorded_at: at,
    };
  }
  if (power < 0 || power > homeMaxW) {
    return {
      ok: false,
      code: "bounds_power",
      detail: { value: power, min: 0, max: homeMaxW, unit: "W" },
      recorded_at: at,
    };
  }
  if (peak.value !== null && peak.value < power) {
    return {
      ok: false,
      code: "bounds_power",
      detail: { field: "max_power_w", value: peak.value, min: power, unit: "W" },
      recorded_at: at,
    };
  }
  if (
    pf.value !== null &&
    (pf.value < 0 || pf.value > 1 || (power > PF_FLOOR_ABOVE_W && pf.value < PF_FLOOR))
  ) {
    return {
      ok: false,
      code: "bounds_power_factor",
      detail: { value: pf.value, min: 0, max: 1, floor_above_10_w: PF_FLOOR, active_power_w: power },
      recorded_at: at,
    };
  }
  return {
    ok: true,
    row: {
      recorded_at: at,
      active_power_w: power,
      max_power_w: peak.value,
      voltage_v: v.value,
      power_factor: pf.value,
      reactive_power_var: deriveVar(power, q.value, pf.value),
    },
  };
}
