// Group 1 row checks (docs/10 IN-05 to IN-10) and the body parser.

import { assertEquals } from "jsr:@std/assert@^1.0.0";
import { checkRow, DEFAULT_HOME_MAX_W, deriveVar, type FlagCode, parseBody } from "./checks.ts";

const NOW = Date.parse("2027-03-01T12:00:00Z");
const at = (offsetMs: number) => new Date(NOW + offsetMs).toISOString();
const row = (extra: Record<string, unknown> = {}) => ({ recorded_at: at(-8000), active_power_w: 500, ...extra });
const code = (raw: unknown, homeMax = DEFAULT_HOME_MAX_W): FlagCode | "ok" => {
  const r = checkRow(raw, NOW, homeMax);
  return r.ok ? "ok" : r.code;
};

Deno.test("parseBody: a readings array", () => {
  const p = parseBody({ readings: [row(), row()], firmware_version: "1.2.0" });
  assertEquals(p.ok && p.rows.length, 2);
  assertEquals(p.ok && p.firmwareVersion, "1.2.0");
});

Deno.test("parseBody IN-05: a bare object is one row", () => {
  const p = parseBody(row());
  assertEquals(p.ok && p.rows.length, 1);
  assertEquals(parseBody({ active_power_w: 5 }).ok, true);
});

Deno.test("parseBody IN-05: no readings, empty readings, readings not an array, arrays and scalars are refused", () => {
  for (const b of [{}, { readings: [] }, { readings: "x" }, { readings: null }, [row()], null, 7, "text", true]) {
    assertEquals(parseBody(b).ok, false, JSON.stringify(b));
  }
});

Deno.test("parseBody: a firmware version that is empty, too long or not text is ignored", () => {
  for (const fw of ["", "x".repeat(33), 12, null]) {
    const p = parseBody({ readings: [row()], firmware_version: fw });
    assertEquals(p.ok && p.firmwareVersion, null, String(fw));
  }
  const p = parseBody({ readings: [row()], firmware_version: "x".repeat(32) });
  assertEquals(p.ok && p.firmwareVersion, "x".repeat(32));
});

Deno.test("deriveVar: sent value first, then from the power factor, else 0", () => {
  assertEquals(deriveVar(1000, 123, 0.5), 123);
  assertEquals(deriveVar(1000, 0, 0.5), 0);
  assertEquals(deriveVar(1000, null, 0.8), 750);
  assertEquals(deriveVar(1000, null, 1), 0);
  assertEquals(deriveVar(1000, null, 0), 0);
  assertEquals(deriveVar(1000, null, null), 0);
  assertEquals(deriveVar(1000, null, 1.2), 0);
});

Deno.test("IN-06: rows that are not objects are malformed", () => {
  for (const raw of [null, 5, "row", [row()]]) assertEquals(code(raw), "schema_malformed", JSON.stringify(raw));
});

Deno.test("IN-06: bad timestamps are malformed", () => {
  for (
    const ts of [
      undefined,
      null,
      1700000000,
      "",
      "yesterday",
      "2027-03-01 11:59:52Z", // space instead of T
      "2027-03-01T11:59:52", // no zone: could be read as local time
      "2027-03-01T11:59Z", // no seconds
      "2027-13-01T11:59:52Z", // month 13
      "2027-03-01T11:59:52.1234567Z", // seven decimals
    ]
  ) {
    assertEquals(code(row({ recorded_at: ts })), "schema_malformed", String(ts));
  }
});

Deno.test("IN-06: accepted timestamp forms", () => {
  for (const ts of ["2027-03-01T11:59:52Z", "2027-03-01T11:59:52.5Z", "2027-03-01T11:59:52.123456Z"]) {
    assertEquals(code(row({ recorded_at: ts })), "ok", ts);
  }
  // A zone offset is converted to UTC.
  const r = checkRow(row({ recorded_at: "2027-03-01T13:59:52+02:00" }), NOW, DEFAULT_HOME_MAX_W);
  assertEquals(r.ok && r.row.recorded_at, "2027-03-01T11:59:52.000Z");
});

Deno.test("IN-06: missing or non-number power is malformed", () => {
  assertEquals(code({ recorded_at: at(-8000) }), "schema_malformed");
  for (const p of [null, "500", true, NaN, Infinity, {}]) {
    assertEquals(code(row({ active_power_w: p })), "schema_malformed", String(p));
  }
});

Deno.test("IN-06: optional fields may be absent or null, but never another type", () => {
  for (const f of ["max_power_w", "voltage_v", "power_factor", "reactive_power_var"]) {
    assertEquals(code(row({ [f]: null })), "ok", `${f} null`);
    for (const bad of ["1", true, NaN, -Infinity, []]) {
      assertEquals(code(row({ [f]: bad })), "schema_malformed", `${f} ${String(bad)}`);
    }
  }
});

Deno.test("IN-07: timestamp limits", () => {
  const H = 3600 * 1000;
  assertEquals(code(row({ recorded_at: at(-(24 * H + 1000)) })), "ts_too_old");
  assertEquals(code(row({ recorded_at: at(-(24 * H - 60_000)) })), "ok");
  assertEquals(code(row({ recorded_at: at(-24 * H) })), "ok"); // exactly 24 h
  assertEquals(code(row({ recorded_at: at(61_000) })), "ts_future");
  assertEquals(code(row({ recorded_at: at(59_000) })), "ok");
  assertEquals(code(row({ recorded_at: at(60_000) })), "ok"); // exactly 60 s
});

Deno.test("IN-08: voltage 179, 180, 260, 261", () => {
  assertEquals(code(row({ voltage_v: 179 })), "bounds_voltage");
  assertEquals(code(row({ voltage_v: 180 })), "ok");
  assertEquals(code(row({ voltage_v: 260 })), "ok");
  assertEquals(code(row({ voltage_v: 261 })), "bounds_voltage");
});

Deno.test("IN-09: power -1, 0, home max, home max + 1, peak below mean", () => {
  assertEquals(code(row({ active_power_w: -1 })), "bounds_power");
  assertEquals(code(row({ active_power_w: 0 })), "ok");
  assertEquals(code(row({ active_power_w: DEFAULT_HOME_MAX_W })), "ok");
  assertEquals(code(row({ active_power_w: DEFAULT_HOME_MAX_W + 1 })), "bounds_power");
  assertEquals(code(row({ active_power_w: 500, max_power_w: 499 })), "bounds_power");
  assertEquals(code(row({ active_power_w: 500, max_power_w: 500 })), "ok");
});

Deno.test("IN-09: the home's own maximum replaces the default", () => {
  assertEquals(code(row({ active_power_w: 8001 }), 8000), "bounds_power");
  assertEquals(code(row({ active_power_w: 8000 }), 8000), "ok");
});

Deno.test("IN-10: power factor -0.1, 0, 1, 1.1; 0.05 at 500 W; 0.05 at 5 W", () => {
  assertEquals(code(row({ power_factor: -0.1 })), "bounds_power_factor");
  assertEquals(code(row({ active_power_w: 0, power_factor: 0 })), "ok");
  assertEquals(code(row({ power_factor: 1 })), "ok");
  assertEquals(code(row({ power_factor: 1.1 })), "bounds_power_factor");
  assertEquals(code(row({ active_power_w: 500, power_factor: 0.05 })), "bounds_power_factor");
  assertEquals(code(row({ active_power_w: 5, power_factor: 0.05 })), "ok");
  assertEquals(code(row({ active_power_w: 10, power_factor: 0.05 })), "ok"); // the floor starts above 10 W
  assertEquals(code(row({ active_power_w: 500, power_factor: 0.1 })), "ok");
});

Deno.test("check order: the first failing check names the flag", () => {
  // too old and out of bounds: the timestamp wins
  assertEquals(code(row({ recorded_at: at(-48 * 3600 * 1000), voltage_v: 100 })), "ts_too_old");
  // voltage before power, power before power factor
  assertEquals(code(row({ voltage_v: 100, active_power_w: -5 })), "bounds_voltage");
  assertEquals(code(row({ active_power_w: -5, power_factor: 2 })), "bounds_power");
});

Deno.test("a flagged row keeps its timestamp; a malformed one has none", () => {
  const r = checkRow(row({ voltage_v: 300 }), NOW, DEFAULT_HOME_MAX_W);
  assertEquals(!r.ok && r.recorded_at, at(-8000));
  assertEquals(!r.ok && r.detail, { value: 300, min: 180, max: 260, unit: "V" });
  const m = checkRow(row({ active_power_w: "x" }), NOW, DEFAULT_HOME_MAX_W);
  assertEquals(!m.ok && m.recorded_at, null);
});

Deno.test("a good row carries every field, with reactive power filled in", () => {
  const r = checkRow(row({ max_power_w: 900, voltage_v: 230, power_factor: 0.8 }), NOW, DEFAULT_HOME_MAX_W);
  assertEquals(r.ok && r.row, {
    recorded_at: at(-8000),
    active_power_w: 500,
    max_power_w: 900,
    voltage_v: 230,
    power_factor: 0.8,
    reactive_power_var: 375,
  });
  const bare = checkRow(row(), NOW, DEFAULT_HOME_MAX_W);
  assertEquals(bare.ok && bare.row.reactive_power_var, 0);
  assertEquals(bare.ok && bare.row.voltage_v, null);
});
