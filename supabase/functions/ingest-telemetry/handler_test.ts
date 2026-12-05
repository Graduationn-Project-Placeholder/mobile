// IN-01 to IN-15 (docs/10-testing.md): the ingest endpoint against an
// in-memory store that behaves like the database (unique readings, the
// optimistic check in apply_detection).

import { assert, assertEquals, assertMatch } from "jsr:@std/assert@^1.0.0";
import { sha256Hex } from "../_shared/http.ts";
import type { GoodRow } from "./checks.ts";
import type { Appliance, DetEvent, EventOp } from "./detect.ts";
import {
  CATCH_UP_ROWS,
  type DetectorInput,
  type Device,
  type FlagRow,
  handleIngest,
  type IngestStore,
  type LiveRow,
  type StoredReading,
} from "./handler.ts";

const NOW = Date.parse("2027-03-01T12:00:00Z");
const KEY = "ew_test_device_key";
const DEVICE: Device = { id: "dev-1", home_id: "home-1", revoked_at: null, max_power_w: null };
const KETTLE: Appliance = {
  id: "kettle",
  name: "Kettle",
  kind: "single",
  on_threshold_w: null,
  max_power_w: null,
  min_on_s: 12,
  min_off_s: 0,
  states: [{ id: "kettle:ON", label: "ON", power_w: 2000, var: null }],
};

class FakeStore implements IngestStore {
  devices = new Map<string, Device>();
  flags: FlagRow[] = [];
  readings = new Map<number, GoodRow & { device_id: string; home_id: string }>();
  batches: GoodRow[][] = [];
  uploadsThisMinute = 0;
  registerCalls = 0;
  touched: Array<{ firmware: string | null; seenAt: string }> = [];
  live: LiveRow | null = null;
  appliances: Appliance[] = [KETTLE];
  events: DetEvent[] = [];
  applyCalls = 0;
  catchUpLimits: number[] = [];
  fail: Partial<Record<"insert" | "touch" | "load" | "apply", boolean>> = {};
  /** Runs inside applyDetection before the check, to play a concurrent upload. */
  beforeApply: (() => void) | null = null;

  findDevice(hash: string) {
    return Promise.resolve(this.devices.get(hash) ?? null);
  }
  registerRequest(_deviceId: string, limit: number) {
    this.registerCalls++;
    this.uploadsThisMinute++;
    return Promise.resolve(this.uploadsThisMinute <= limit);
  }
  addFlags(flags: FlagRow[]) {
    this.flags.push(...flags);
    return Promise.resolve();
  }
  insertReadings(deviceId: string, homeId: string, rows: GoodRow[]) {
    if (this.fail.insert) return Promise.reject(new Error("insert down"));
    this.batches.push(rows);
    let added = 0;
    for (const r of rows) {
      const t = Date.parse(r.recorded_at);
      if (this.readings.has(t)) continue;
      this.readings.set(t, { ...r, device_id: deviceId, home_id: homeId });
      added++;
    }
    return Promise.resolve(added);
  }
  touchDevice(_deviceId: string, firmware: string | null, seenAt: string) {
    if (this.fail.touch) return Promise.reject(new Error("touch down"));
    this.touched.push({ firmware, seenAt });
    return Promise.resolve();
  }
  loadDetector(): Promise<DetectorInput> {
    if (this.fail.load) return Promise.reject(new Error("load down"));
    return Promise.resolve({
      live: this.live ? structuredClone(this.live) : null,
      appliances: this.appliances,
      events: structuredClone(this.events),
    });
  }
  readingsAfter(_deviceId: string, after: string, limit: number): Promise<StoredReading[]> {
    this.catchUpLimits.push(limit);
    const from = Date.parse(after);
    return Promise.resolve(
      [...this.readings.entries()]
        .filter(([t]) => t > from)
        .sort(([a], [b]) => a - b)
        .slice(0, limit)
        .map(([, r]) => ({
          recorded_at: r.recorded_at,
          active_power_w: r.active_power_w,
          reactive_power_var: r.reactive_power_var,
          voltage_v: r.voltage_v,
          power_factor: r.power_factor,
        })),
    );
  }
  applyDetection(_deviceId: string, expectedLast: string | null, live: LiveRow, ops: EventOp[], deleted: string[]) {
    this.applyCalls++;
    if (this.fail.apply) return Promise.reject(new Error("apply down"));
    this.beforeApply?.();
    if ((this.live?.last_recorded_at ?? null) !== expectedLast) {
      return Promise.reject(new Error("detector state changed; retry"));
    }
    this.events = this.events.filter((e) => !deleted.includes(e.id));
    for (const op of ops) {
      if (op.op === "insert") {
        const { op: _, ...e } = op;
        this.events.push(e);
      } else {
        const e = this.events.find((x) => x.id === op.id)!;
        e.off_at = op.op === "close" ? op.off_at : null;
      }
    }
    this.live = live;
    return Promise.resolve();
  }
}

async function setup(device: Device = DEVICE) {
  const store = new FakeStore();
  store.devices.set(await sha256Hex(KEY), device);
  const logs: string[] = [];
  const send = async (body: unknown, opts: { key?: string | null; method?: string; raw?: string } = {}) => {
    const headers: Record<string, string> = { "Content-Type": "application/json" };
    const key = opts.key === undefined ? KEY : opts.key;
    if (key !== null) headers.Authorization = `Bearer ${key}`;
    const method = opts.method ?? "POST";
    const res = await handleIngest(
      new Request("http://localhost/ingest-telemetry", {
        method,
        headers,
        body: method === "GET" ? undefined : opts.raw ?? JSON.stringify(body),
      }),
      { store, now: () => NOW, log: (m) => logs.push(m) },
    );
    return { status: res.status, body: await res.json() };
  };
  return { store, logs, send };
}

/** One row every 8 s; `start` is seconds before NOW. */
function rows(watts: number[], start = 600, extra: Record<string, unknown> = {}) {
  return watts.map((w, i) => ({
    recorded_at: new Date(NOW - start * 1000 + i * 8000).toISOString(),
    active_power_w: w,
    ...extra,
  }));
}
const iso = (start: number, i: number) => new Date(NOW - start * 1000 + i * 8000).toISOString();

// IN-01 -------------------------------------------------------------------

Deno.test("IN-01 no key: 401, one flag, nothing stored, no upload counted", async () => {
  const { store, send } = await setup();
  for (const key of [null, ""]) {
    const r = await send({ readings: rows([100]) }, { key });
    assertEquals(r.status, 401);
    assertEquals(r.body, { error: "invalid device key" });
  }
  assertEquals(store.flags.length, 2);
  for (const f of store.flags) {
    assertEquals(f.reason_code, "auth_invalid_key");
    assertEquals(f.reason_detail, { reason: "missing" });
    assertEquals(f.device_id, null);
    assertEquals(f.group_no, 1);
  }
  assertEquals(store.readings.size, 0);
  assertEquals(store.registerCalls, 0);
});

Deno.test("IN-01 a Basic header counts as no key", async () => {
  const { store } = await setup();
  const res = await handleIngest(
    new Request("http://localhost/", {
      method: "POST",
      headers: { Authorization: `Basic ${KEY}` },
      body: JSON.stringify({ readings: rows([100]) }),
    }),
    { store, now: () => NOW, log: () => {} },
  );
  assertEquals(res.status, 401);
  assertEquals(store.flags[0].reason_detail, { reason: "missing" });
});

Deno.test("IN-01 unknown key: 401, flag without a device, payload kept", async () => {
  const { store, send } = await setup();
  const body = { readings: rows([100]) };
  const r = await send(body, { key: "ew_someone_else" });
  assertEquals(r.status, 401);
  assertEquals(store.flags.length, 1);
  assertEquals(store.flags[0].reason_detail, { reason: "unknown" });
  assertEquals(store.flags[0].device_id, null);
  assertEquals(store.flags[0].raw_payload, body);
  assertEquals(store.readings.size, 0);
});

Deno.test("IN-01 revoked key: 401, flag names the device and home", async () => {
  const { store, send } = await setup({ ...DEVICE, revoked_at: "2027-02-01T00:00:00Z" });
  const r = await send({ readings: rows([100]) });
  assertEquals(r.status, 401);
  assertEquals(store.flags.length, 1);
  assertEquals(store.flags[0].reason_detail, { reason: "revoked" });
  assertEquals(store.flags[0].device_id, DEVICE.id);
  assertEquals(store.flags[0].home_id, DEVICE.home_id);
  assertEquals(store.readings.size, 0);
  assertEquals(store.touched.length, 0);
});

Deno.test("IN-01 a body that is not JSON from an unknown sender keeps the first 2000 characters", async () => {
  const { store, send } = await setup();
  const r = await send(null, { key: null, raw: "x".repeat(5000) });
  assertEquals(r.status, 401);
  assertEquals(store.flags[0].raw_payload, { raw: "x".repeat(2000) });
});

// IN-02 to IN-04 ------------------------------------------------------------

Deno.test("IN-02 60 rows are accepted", async () => {
  const { store, send } = await setup();
  const r = await send({ readings: rows(Array(60).fill(150)) });
  assertEquals(r.status, 200);
  assertEquals(r.body, { accepted: 60, flagged: 0, duplicates: 0 });
  assertEquals(store.readings.size, 60);
});

Deno.test("IN-03 61 rows: 429, one flag, nothing stored, upload not counted", async () => {
  const { store, send } = await setup();
  const r = await send({ readings: rows(Array(61).fill(150)) });
  assertEquals(r.status, 429);
  assertEquals(store.flags.length, 1);
  assertEquals(store.flags[0].reason_code, "rate_limit_exceeded");
  assertEquals(store.flags[0].reason_detail, { batch_size: 61, limit: 60 });
  assertEquals(store.readings.size, 0);
  assertEquals(store.registerCalls, 0);
});

Deno.test("IN-04 the 16th upload in a minute: 429 and a flag; the first 15 pass", async () => {
  const { store, send } = await setup();
  for (let i = 0; i < 15; i++) {
    const r = await send({ readings: rows([150], 600 - i * 8) });
    assertEquals(r.status, 200, `upload ${i + 1}`);
  }
  const r = await send({ readings: rows([150], 400) });
  assertEquals(r.status, 429);
  assertEquals(r.body, { error: "rate limit" });
  assertEquals(store.readings.size, 15);
  assertEquals(store.flags.length, 1);
  assertEquals(store.flags[0].reason_detail, { uploads_per_minute_limit: 15 });
});

// IN-05 and IN-06 -----------------------------------------------------------

Deno.test("IN-05 a body that is not JSON: 400 and a flag", async () => {
  const { store, send } = await setup();
  const r = await send(null, { raw: "{not json" });
  assertEquals(r.status, 400);
  assertEquals(store.flags.length, 1);
  assertEquals(store.flags[0].reason_code, "schema_malformed");
  assertEquals(store.flags[0].reason_detail, { reason: "not json" });
  assertEquals(store.flags[0].raw_payload, { raw: "{not json" });
  assertEquals(store.registerCalls, 0);
});

Deno.test("IN-05 no readings, empty readings, an array body: 400", async () => {
  const { store, send } = await setup();
  for (const body of [{}, { readings: [] }, { readings: "x" }, [rows([1])[0]], "text"]) {
    const r = await send(body);
    assertEquals(r.status, 400, JSON.stringify(body));
  }
  assertEquals(store.flags.length, 5);
  assert(store.flags.every((f) => f.reason_detail.reason === "no readings"));
  assertEquals(store.readings.size, 0);
});

Deno.test("IN-05 a bare object is stored as one row", async () => {
  const { store, send } = await setup();
  const r = await send(rows([180])[0]);
  assertEquals(r.status, 200);
  assertEquals(r.body, { accepted: 1, flagged: 0, duplicates: 0 });
  assertEquals(store.readings.size, 1);
});

Deno.test("IN-06 bad rows are flagged one by one and the rest stored", async () => {
  const { store, send } = await setup();
  const good = rows([150, 160], 600);
  const bad = [
    { recorded_at: "not a time", active_power_w: 100 },
    { recorded_at: iso(600, 5), active_power_w: "100" },
    "a string row",
  ];
  const r = await send({ readings: [good[0], ...bad, good[1]] });
  assertEquals(r.status, 200);
  assertEquals(r.body, { accepted: 2, flagged: 3, duplicates: 0 });
  assertEquals(store.readings.size, 2);
  assertEquals(store.flags.map((f) => f.reason_code), ["schema_malformed", "schema_malformed", "schema_malformed"]);
  assertEquals(store.flags.map((f) => f.raw_payload), bad);
  assert(store.flags.every((f) => f.device_id === DEVICE.id && f.home_id === DEVICE.home_id));
});

Deno.test("a batch where every row is flagged stores nothing and runs no detection", async () => {
  const { store, send } = await setup();
  const r = await send({ readings: rows([-5, -6]) });
  assertEquals(r.body, { accepted: 0, flagged: 2, duplicates: 0 });
  assertEquals(store.readings.size, 0);
  assertEquals(store.applyCalls, 0);
  assertEquals(store.touched.length, 1); // the meter still checked in
});

// IN-07 to IN-10 through the endpoint ----------------------------------------

Deno.test("IN-07 to IN-10 boundary rows: each flagged or stored as expected", async () => {
  const { store, send } = await setup({ ...DEVICE, max_power_w: 9000 });
  const H = 3600;
  const t = (s: number) => new Date(NOW + s * 1000).toISOString();
  let n = 0;
  const r = (extra: Record<string, unknown>) => ({ recorded_at: t(-1000 + 8 * n++), active_power_w: 500, ...extra });
  const cases: Array<[unknown, string]> = [
    [{ recorded_at: t(-(24 * H + 1)), active_power_w: 500 }, "ts_too_old"],
    [{ recorded_at: t(61), active_power_w: 500 }, "ts_future"],
    [{ recorded_at: t(-(24 * H - 60)), active_power_w: 500 }, "ok"],
    [{ recorded_at: t(59), active_power_w: 500 }, "ok"],
    [r({ voltage_v: 179 }), "bounds_voltage"],
    [r({ voltage_v: 180 }), "ok"],
    [r({ voltage_v: 260 }), "ok"],
    [r({ voltage_v: 261 }), "bounds_voltage"],
    [r({ active_power_w: -1 }), "bounds_power"],
    [r({ active_power_w: 0 }), "ok"],
    [r({ active_power_w: 9000 }), "ok"],
    [r({ active_power_w: 9001 }), "bounds_power"],
    [r({ active_power_w: 500, max_power_w: 499 }), "bounds_power"],
    [r({ power_factor: -0.1 }), "bounds_power_factor"],
    [r({ active_power_w: 0, power_factor: 0 }), "ok"],
    [r({ power_factor: 1 }), "ok"],
    [r({ power_factor: 1.1 }), "bounds_power_factor"],
    [r({ active_power_w: 500, power_factor: 0.05 }), "bounds_power_factor"],
    [r({ active_power_w: 5, power_factor: 0.05 }), "ok"],
  ];
  const res = await send({ readings: cases.map(([row]) => row) });
  const expectedFlags = cases.filter(([, c]) => c !== "ok").map(([, c]) => c);
  assertEquals(res.status, 200);
  assertEquals(res.body, {
    accepted: cases.length - expectedFlags.length,
    flagged: expectedFlags.length,
    duplicates: 0,
  });
  assertEquals(store.flags.map((f) => f.reason_code), expectedFlags);
  // A flagged row keeps its own timestamp for the review screen.
  assertEquals(store.flags[0].device_recorded_at, t(-(24 * H + 1)));
});

// IN-11 -------------------------------------------------------------------

Deno.test("IN-11 the same upload twice: the second reports duplicates and adds nothing", async () => {
  const { store, logs, send } = await setup();
  const body = { readings: rows([150, 150, 2150, 2150, 2150]) };
  const first = await send(body);
  assertEquals(first.body, { accepted: 5, flagged: 0, duplicates: 0 });
  const eventsAfterFirst = structuredClone(store.events);
  const liveAfterFirst = structuredClone(store.live);
  const second = await send(body);
  assertEquals(second.status, 200);
  assertEquals(second.body, { accepted: 0, flagged: 0, duplicates: 5 });
  assertEquals(store.readings.size, 5);
  assertEquals(store.events, eventsAfterFirst);
  assertEquals(store.live, liveAfterFirst);
  assertEquals(store.applyCalls, 1); // nothing newer than the live row: no detection
  assertEquals(logs, []);
});

Deno.test("IN-11 a repeated timestamp inside one upload is stored once", async () => {
  const { store, send } = await setup();
  const [a, b] = rows([150, 160]);
  const r = await send({ readings: [a, b, { ...a, active_power_w: 999 }] });
  assertEquals(r.body, { accepted: 2, flagged: 0, duplicates: 1 });
  assertEquals(store.readings.get(Date.parse(a.recorded_at))!.active_power_w, 150); // the first copy wins
  assertEquals(store.batches[0].map((x) => x.active_power_w), [150, 160]); // the repeat never reaches the database
});

// IN-12 and IN-13 -----------------------------------------------------------

Deno.test("IN-12 buffered rows from an outage are stored and run in time order", async () => {
  const { store, send } = await setup();
  await send({ readings: rows([150, 150], 3600) }); // before the outage
  const buffered = rows([150, 150, 150, 2150, 2150, 2150, 2150, 2150, 150, 150], 1800);
  const r = await send({ readings: [...buffered].reverse() }); // the order in the upload does not matter
  assertEquals(r.body, { accepted: 10, flagged: 0, duplicates: 0 });
  assertEquals(store.readings.size, 12);
  assertEquals(store.events.length, 1);
  assertEquals(store.events[0].on_at, iso(1800, 3));
  assertEquals(store.events[0].off_at, iso(1800, 8));
  assertEquals(store.events[0].avg_power_w, 2000);
  assertEquals(store.live!.last_recorded_at, iso(1800, 9));
});

Deno.test("IN-13 a row older than the live row is stored but not run", async () => {
  const { store, logs, send } = await setup();
  await send({ readings: rows([150, 150, 150], 300) });
  const live = structuredClone(store.live);
  const r = await send({ readings: rows([2150], 900) });
  assertEquals(r.body, { accepted: 1, flagged: 0, duplicates: 0 });
  assertEquals(store.readings.size, 4);
  assertEquals(store.applyCalls, 1);
  assertEquals(store.live, live);
  assertEquals(store.events.length, 0);
  assertEquals(logs, []);
});

// IN-14 -------------------------------------------------------------------

Deno.test("IN-14 live row, last_seen_at and firmware_version", async () => {
  const { store, send } = await setup();
  await send({
    readings: rows([150, 150, 2150, 2150], 600, { voltage_v: 231, power_factor: 0.9 }),
    firmware_version: "2.0.1",
  });
  assertEquals(store.touched, [{ firmware: "2.0.1", seenAt: new Date(NOW).toISOString() }]);
  const live = store.live!;
  assertEquals(live.last_recorded_at, iso(600, 3));
  assertEquals(live.active_power_w, 2150);
  assertEquals(live.voltage_v, 231);
  assertEquals(live.power_factor, 0.9);
  assertEquals(live.level_w, 2150);
  assertEquals(live.change_at, null);
  assertEquals(Object.keys(live.final_state), ["Kettle"]);
  assertEquals(live.final_state.Kettle.state, "ON");
  assertEquals(live.final_state.Kettle.on_at, iso(600, 2));
  assertEquals(live.unknown_power_w, 150);

  await send({ readings: rows([2150], 560) }); // no firmware_version this time
  assertEquals(store.touched[1].firmware, null);
});

Deno.test("IN-14 a kettle switched on in one upload and off in the next gives one event", async () => {
  const { store, send } = await setup();
  await send({ readings: rows([150, 150, 2150, 2150, 2150], 600) });
  assertEquals(store.events.length, 1);
  assertEquals(store.events[0].off_at, null);
  await send({ readings: rows([2150, 150, 150], 560) });
  assertEquals(store.events.length, 1);
  assertEquals(store.events[0].on_at, iso(600, 2));
  assertEquals(store.events[0].off_at, iso(560, 1));
  assertEquals(store.live!.final_state, {});
});

Deno.test("IN-14 the meter is marked seen even when the device update fails", async () => {
  const { store, logs, send } = await setup();
  store.fail.touch = true;
  const r = await send({ readings: rows([150]) });
  assertEquals(r.status, 200);
  assertEquals(store.readings.size, 1);
  assertMatch(logs[0], /updating the device failed: touch down/);
});

// IN-15 -------------------------------------------------------------------

Deno.test("IN-15 detection fails: rows stay stored, the error is logged, 200", async () => {
  for (const part of ["load", "apply"] as const) {
    const { store, logs, send } = await setup();
    store.fail[part] = true;
    const r = await send({ readings: rows([150, 150, 2150, 2150]) });
    assertEquals(r.status, 200, part);
    assertEquals(r.body, { accepted: 4, flagged: 0, duplicates: 0 });
    assertEquals(store.readings.size, 4);
    assertEquals(store.live, null);
    assertMatch(logs[0], new RegExp(`detection skipped: ${part} down`));
  }
});

Deno.test("IN-15 after a failure the next upload catches up from the live row", async () => {
  const { store, send } = await setup();
  store.fail.apply = true;
  await send({ readings: rows([150, 150, 2150, 2150], 600) });
  store.fail.apply = false;
  await send({ readings: rows([2150, 150, 150], 568) });
  assertEquals(store.events.length, 1);
  assertEquals(store.events[0].on_at, iso(600, 2));
  assertEquals(store.events[0].off_at, iso(568, 1));
  assertEquals(store.catchUpLimits.at(-1), CATCH_UP_ROWS);
});

Deno.test("a concurrent upload moved the live row: this one's detection is refused and logged", async () => {
  const { store, logs, send } = await setup();
  await send({ readings: rows([150, 150], 600) });
  store.beforeApply = () => {
    store.live = { ...store.live!, last_recorded_at: iso(600, 5) };
  };
  const r = await send({ readings: rows([2150, 2150], 584) });
  assertEquals(r.status, 200);
  assertEquals(store.readings.size, 4);
  assertEquals(store.events.length, 0);
  assertMatch(logs[0], /detection skipped: detector state changed/);
});

Deno.test("storing the readings fails: 500 and a log line", async () => {
  const { store, logs, send } = await setup();
  store.fail.insert = true;
  const r = await send({ readings: rows([150]) });
  assertEquals(r.status, 500);
  assertEquals(r.body, { error: "storage failed" });
  assertEquals(store.applyCalls, 0);
  assertMatch(logs[0], /storing readings failed: insert down/);
});

Deno.test("GET is refused with 405 before anything is read", async () => {
  const { store, send } = await setup();
  const r = await send(null, { method: "GET" });
  assertEquals(r.status, 405);
  assertEquals(store.flags.length, 0);
  assertEquals(store.registerCalls, 0);
});
