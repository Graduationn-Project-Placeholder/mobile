// DE-01 to DE-15 (docs/10-testing.md): the step detector on 8-second rows.

import { assert, assertAlmostEquals, assertEquals } from "jsr:@std/assert@^1.0.0";
import { type Appliance, detect, type DetectorState, type DetEvent, diffEvents, type Row } from "./detect.ts";

const T0 = Date.parse("2027-01-15T18:00:00Z");
const BASE = 150;

function app(
  id: string,
  kind: Appliance["kind"],
  states: Array<[string, number, number | null]>,
  opts: Partial<Appliance> = {},
): Appliance {
  return {
    id,
    name: id,
    kind,
    on_threshold_w: null,
    max_power_w: null,
    min_on_s: 16,
    min_off_s: 16,
    states: states.map(([label, w, v]) => ({ id: `${id}:${label}`, label, power_w: w, var: v })),
    ...opts,
  };
}

const KETTLE = app("kettle", "single", [["ON", 2000, 20]], { min_on_s: 12, min_off_s: 0 });
const HEATER = app("heater", "single", [["ON", 1200, 10]]);

/** Rows every 8 s from T0 + offset: each segment is [rows, watts] or [rows, watts, var]. */
function rows(segments: Array<[number, number, number?]>, startS = 0): Row[] {
  const out: Row[] = [];
  let t = T0 + startS * 1000;
  for (const [n, w, v] of segments) {
    for (let i = 0; i < n; i++) {
      out.push({ recorded_at: new Date(t).toISOString(), active_power_w: w, reactive_power_var: v ?? null });
      t += 8000;
    }
  }
  return out;
}

const at = (s: number) => new Date(T0 + s * 1000).toISOString();

const EMPTY: DetectorState = {
  prev_at: null,
  prev_w: null,
  prev_var: null,
  level_w: null,
  level_var: null,
  change_at: null,
  events: [],
};

let seq = 0;
const ids = () => `ev-${++seq}`;

function run(appliances: Appliance[], r: Row[], start: DetectorState = EMPTY) {
  return detect(start, appliances, r, ids);
}

const shape = (e: DetEvent) => ({
  appliance_id: e.appliance_id,
  state_id: e.state_id,
  on_at: e.on_at,
  off_at: e.off_at,
  avg_power_w: e.avg_power_w,
});

const energyKwh = (e: DetEvent) =>
  e.off_at === null ? null : (e.avg_power_w * (Date.parse(e.off_at) - Date.parse(e.on_at))) / 3_600_000_000;

Deno.test("DE-01 kettle on and off: one event with the right times and energy", () => {
  // 5 base rows (0-32 s), kettle 23 rows (40-216 s), base again from 224 s.
  const res = run([KETTLE], rows([[5, BASE], [23, BASE + 2000], [5, BASE]]));
  const ev = res.state.events;
  assertEquals(ev.length, 1);
  assertEquals(shape(ev[0]), {
    appliance_id: "kettle",
    state_id: "kettle:ON",
    on_at: at(40),
    off_at: at(224),
    avg_power_w: 2000,
  });
  assertAlmostEquals(energyKwh(ev[0]) as number, (2000 * 184) / 3_600_000, 1e-9);
  assertEquals(res.final_state, {});
  assertEquals(res.unknown_power_w, BASE);
});

Deno.test("DE-01 while on: the live state names the kettle and the rest is unknown", () => {
  const res = run([KETTLE], rows([[5, BASE], [10, BASE + 2000]]));
  assertEquals(Object.keys(res.final_state), ["kettle"]);
  assertEquals(res.final_state.kettle.state, "ON");
  assertEquals(res.final_state.kettle.on_at, at(40));
  assertEquals(res.unknown_power_w, BASE);
  assertEquals(res.state.level_w, BASE + 2000);
});

Deno.test("DE-02 a switch in mid-window: one event with the full jump, timed from the split row", () => {
  const res = run([KETTLE], rows([[5, BASE], [1, BASE + 1000], [20, BASE + 2000], [1, BASE + 900], [5, BASE]]));
  const ev = res.state.events;
  assertEquals(ev.length, 1);
  assertEquals(ev[0].avg_power_w, 2000);
  assertEquals(ev[0].on_at, at(40));
  assertEquals(ev[0].off_at, at(40 + 21 * 8));
});

Deno.test("DE-03 two appliances overlapping: two events with their own times", () => {
  // kettle on at 40 s, heater on at 120 s, kettle off at 200 s, heater off at 280 s.
  const r = rows([[5, BASE], [10, BASE + 2000], [10, BASE + 3200], [10, BASE + 1200], [5, BASE]]);
  const ev = run([KETTLE, HEATER], r).state.events.map(shape);
  assertEquals(ev, [
    { appliance_id: "kettle", state_id: "kettle:ON", on_at: at(40), off_at: at(200), avg_power_w: 2000 },
    { appliance_id: "heater", state_id: "heater:ON", on_at: at(120), off_at: at(280), avg_power_w: 1200 },
  ]);
});

Deno.test("DE-04 noise under 50 W: no event", () => {
  const wobble = [BASE, BASE + 20, BASE - 15, BASE + 35, BASE + 40, BASE + 10, BASE - 30, BASE + 45];
  const r: Row[] = wobble.map((w, i) => ({ recorded_at: at(i * 8), active_power_w: w, reactive_power_var: null }));
  const res = run([KETTLE, HEATER], r);
  assertEquals(res.state.events, []);
});

Deno.test("DE-04 a 49 W step after a quiet start is not separated", () => {
  const res = run([app("lamp", "single", [["ON", 49, null]])], rows([[5, BASE], [10, BASE + 49]]));
  assertEquals(res.state.events, []);
});

Deno.test("DE-05 a reading that keeps moving by more than 3% never settles, so no step is read from it", () => {
  const lamp = app("lamp", "single", [["ON", 100, null]], { min_on_s: 0, min_off_s: 0 });
  const wobble: Array<[number, number]> = [];
  for (let i = 0; i < 6; i++) wobble.push([1, BASE + 2100], [1, BASE + 2000]);
  const res = run([KETTLE, lamp], rows([[5, BASE], [3, BASE + 2000], ...wobble]));
  assertEquals(res.state.events.map((e) => e.appliance_id), ["kettle"]);
});

Deno.test("DE-05 a one-row spike: no event", () => {
  const res = run([KETTLE], rows([[5, BASE], [1, BASE + 2000], [5, BASE]]));
  assertEquals(res.state.events, []);
  assertEquals(res.state.level_w, BASE);
});

Deno.test("DE-06 an event shorter than min_on_s is deleted", () => {
  const shortOn = app("iron", "single", [["ON", 1200, null]], { min_on_s: 60 });
  // on at 40 s (confirmed at 48 s), off at 64 s: 24 s on, under 60 s.
  const res = run([shortOn], rows([[5, BASE], [3, BASE + 1200], [5, BASE]]));
  assertEquals(res.state.events, []);
});

Deno.test("DE-06 the same event at the minimum length is kept", () => {
  const shortOn = app("iron", "single", [["ON", 1200, null]], { min_on_s: 24 });
  const res = run([shortOn], rows([[5, BASE], [3, BASE + 1200], [5, BASE]]));
  assertEquals(res.state.events.length, 1);
});

Deno.test("DE-07 an off gap shorter than min_off_s joins the two halves", () => {
  const microwave = app("microwave", "single", [["ON", 1100, null]], { min_on_s: 12, min_off_s: 30 });
  // on 40-72 s, off 80-88 s (16 s), on 96-128 s, off from 136 s.
  const res = run([microwave], rows([[5, BASE], [5, BASE + 1100], [2, BASE], [5, BASE + 1100], [5, BASE]]));
  const ev = res.state.events;
  assertEquals(ev.length, 1);
  assertEquals(ev[0].on_at, at(40));
  assertEquals(ev[0].off_at, at(136));
});

Deno.test("DE-07 an off gap at min_off_s or longer gives two events", () => {
  const microwave = app("microwave", "single", [["ON", 1100, null]], { min_on_s: 12, min_off_s: 16 });
  const res = run([microwave], rows([[5, BASE], [5, BASE + 1100], [2, BASE], [5, BASE + 1100], [5, BASE]]));
  assertEquals(res.state.events.length, 2);
});

const WASHER = app("washer", "multi_state", [["HEAT", 2000, 30], ["WASH", 250, 120], ["SPIN", 450, 200]], {
  min_on_s: 1800,
  min_off_s: 160,
});

Deno.test("DE-08 a washing machine moving through its states: one event per state", () => {
  // heat 10 min, wash 15 min, spin 10 min: 75, 112 and 75 rows.
  const r = rows([[5, BASE], [75, BASE + 2000], [112, BASE + 250], [75, BASE + 450], [5, BASE]]);
  const ev = run([WASHER, HEATER], r).state.events.map(shape);
  const heatOn = 40, washOn = heatOn + 75 * 8, spinOn = washOn + 112 * 8, off = spinOn + 75 * 8;
  assertEquals(ev, [
    { appliance_id: "washer", state_id: "washer:HEAT", on_at: at(heatOn), off_at: at(washOn), avg_power_w: 2000 },
    { appliance_id: "washer", state_id: "washer:WASH", on_at: at(washOn), off_at: at(spinOn), avg_power_w: 250 },
    { appliance_id: "washer", state_id: "washer:SPIN", on_at: at(spinOn), off_at: at(off), avg_power_w: 450 },
  ]);
});

Deno.test("DE-08 a washer run shorter than min_on_s in total is deleted, every state of it", () => {
  const r = rows([[5, BASE], [20, BASE + 2000], [20, BASE + 250], [5, BASE]]);
  assertEquals(run([WASHER], r).state.events, []);
});

Deno.test("DE-09 a jump that matches nothing: no event, unknown power rises", () => {
  const res = run([KETTLE, HEATER], rows([[5, BASE], [10, BASE + 700]]));
  assertEquals(res.state.events, []);
  assertEquals(res.unknown_power_w, BASE + 700);
  assertEquals(res.final_state, {});
});

Deno.test("DE-09 the match tolerance is 12% of the step: 1790 and 2270 W fit a 2000 W kettle, 1780 and 2280 W do not", () => {
  const fits = (step: number) => run([KETTLE], rows([[5, BASE], [10, BASE + step]])).state.events.length === 1;
  assertEquals([1780, 1790, 2270, 2280].map(fits), [false, true, true, false]);
});

Deno.test("DE-04 the 50 W floor: a 60 W lamp fits a 50 W step, which a 12% band alone would miss", () => {
  const lamp = app("lamp", "single", [["ON", 60, null]]);
  assertEquals(run([lamp], rows([[5, BASE], [10, BASE + 50]])).state.events.length, 1);
  assertEquals(run([lamp], rows([[5, BASE], [10, BASE + 111]])).state.events.length, 0);
});

Deno.test("DE-10 two saved appliances within tolerance: reactive power decides", () => {
  const iron = app("iron", "single", [["ON", 1100, 0]]);
  const fanHeater = app("fan_heater", "single", [["ON", 1150, 300]]);
  const motorish = run([iron, fanHeater], rows([[5, BASE, 50], [10, BASE + 1120, 340]])).state.events;
  assertEquals(motorish.map((e) => e.appliance_id), ["fan_heater"]);
  const resistive = run([iron, fanHeater], rows([[5, BASE, 50], [10, BASE + 1120, 55]])).state.events;
  assertEquals(resistive.map((e) => e.appliance_id), ["iron"]);
});

Deno.test("DE-10 without reactive power the closer jump wins", () => {
  const iron = app("iron", "single", [["ON", 1100, 0]]);
  const fanHeater = app("fan_heater", "single", [["ON", 1150, 300]]);
  const ev = run([iron, fanHeater], rows([[5, BASE], [10, BASE + 1140]])).state.events;
  assertEquals(ev.map((e) => e.appliance_id), ["fan_heater"]);
});

const AC = app("ac", "variable", [["ON", 900, 150]], { on_threshold_w: 400, max_power_w: 1800 });

Deno.test("DE-11 the variable appliance takes an unmatched jump in its range", () => {
  const ev = run([KETTLE, AC], rows([[5, BASE], [10, BASE + 700]])).state.events;
  assertEquals(ev.map(shape), [
    { appliance_id: "ac", state_id: "ac:ON", on_at: at(40), off_at: null, avg_power_w: 700 },
  ]);
});

Deno.test("DE-11 the variable appliance ignores jumps outside its range", () => {
  assertEquals(run([AC], rows([[5, BASE], [10, BASE + 300]])).state.events, []);
  assertEquals(run([AC], rows([[5, BASE], [10, BASE + 2500]])).state.events, []);
});

Deno.test("DE-11 a saved appliance is preferred to the variable one", () => {
  const ev = run([KETTLE, AC], rows([[5, BASE], [10, BASE + 2000]])).state.events;
  assertEquals(ev.map((e) => e.appliance_id), ["kettle"]);
});

Deno.test("DE-12 a missed off step: the newest events are closed until they fit", () => {
  // Kettle on at 40 s, heater on at 120 s, both off in the same 8 s at 200 s.
  const r = rows([[5, BASE], [10, BASE + 2000], [10, BASE + 3200], [5, BASE]]);
  const ev = run([KETTLE, HEATER], r).state.events.map(shape);
  assertEquals(ev, [
    { appliance_id: "kettle", state_id: "kettle:ON", on_at: at(40), off_at: at(200), avg_power_w: 2000 },
    { appliance_id: "heater", state_id: "heater:ON", on_at: at(120), off_at: at(200), avg_power_w: 1200 },
  ]);
});

Deno.test("DE-12 only as many events are closed as needed", () => {
  // Kettle and heater on; the total drops by 1,500 W, which matches neither.
  const r = rows([[5, BASE], [10, BASE + 2000], [10, BASE + 3200], [10, BASE + 1700]]);
  const ev = run([KETTLE, HEATER], r).state.events;
  const open = ev.filter((e) => e.off_at === null).map((e) => e.appliance_id);
  assertEquals(open, ["kettle"]);
});

Deno.test("DE-13 a gap over 5 minutes closes the events at the last row before it", () => {
  const before = rows([[5, BASE], [10, BASE + 2000]]);
  const after = rows([[5, BASE]], 40 + 10 * 8 + 301);
  const ev = run([KETTLE], [...before, ...after]).state.events;
  assertEquals(ev.length, 1);
  assertEquals(ev[0].off_at, at(40 + 9 * 8));
});

Deno.test("DE-13 a gap of exactly 5 minutes does not", () => {
  const before = rows([[5, BASE], [10, BASE + 2000]]);
  const after = rows([[5, BASE + 2000]], 40 + 9 * 8 + 300);
  const ev = run([KETTLE], [...before, ...after]).state.events;
  assertEquals(ev[0].off_at, null);
});

Deno.test("DE-14 the same rows in one batch or one by one give the same events", () => {
  const r = rows([
    [5, BASE],
    [1, BASE + 900],
    [10, BASE + 2000],
    [10, BASE + 3200],
    [1, BASE + 2400],
    [10, BASE + 1200],
    [3, BASE],
    [1, BASE + 2000],
    [5, BASE],
  ]);
  const whole = run([KETTLE, HEATER], r);
  let state = EMPTY;
  for (const row of r) state = run([KETTLE, HEATER], [row], state).state;
  assertEquals(state.events.map(shape), whole.state.events.map(shape));
  assertEquals(state.level_w, whole.state.level_w);
  assertEquals(state.change_at, whole.state.change_at);
  assertEquals(whole.state.events.length, 2);
});

Deno.test("DE-14 rows already seen are ignored", () => {
  const r = rows([[5, BASE], [10, BASE + 2000]]);
  const first = run([KETTLE], r);
  const again = run([KETTLE], r, first.state);
  assertEquals(again.state.events.map(shape), first.state.events.map(shape));
  assertEquals(again.state.prev_at, first.state.prev_at);
});

Deno.test("DE-15 replay of a noisy kettle session: one event", () => {
  // Synthetic stand-in for the bench recording: base load wandering by up to
  // 15 W, a kettle switched on mid-window, 3 minutes on with a few watts of
  // ripple, switched off mid-window. Seeded, so the test never flakes.
  let seed = 42;
  const rnd = () => ((seed = (seed * 1103515245 + 12345) % 2 ** 31) / 2 ** 31) - 0.5;
  const r: Row[] = [];
  let base = 180;
  for (let i = 0; i < 120; i++) {
    base = Math.max(160, Math.min(200, base + rnd() * 6));
    let w = base;
    if (i === 30) w += 1100; // the switch falls inside this window
    if (i > 30 && i < 53) w += 2150 + rnd() * 20;
    if (i === 53) w += 800;
    r.push({ recorded_at: at(i * 8), active_power_w: Math.round(w * 10) / 10, reactive_power_var: null });
  }
  const kettle = app("kettle", "single", [["ON", 2140, null]], { min_on_s: 12, min_off_s: 0 });
  const ev = run([kettle, HEATER], r).state.events;
  assertEquals(ev.length, 1);
  assertEquals(ev[0].appliance_id, "kettle");
  assertEquals(ev[0].on_at, at(30 * 8));
  assertEquals(ev[0].off_at, at(53 * 8));
});

Deno.test("diffEvents: new, closed, reopened and deleted events", () => {
  const base = { appliance_id: "a", state_id: null, avg_power_w: 100 };
  const before: DetEvent[] = [
    { id: "1", on_at: at(0), off_at: null, ...base },
    { id: "2", on_at: at(0), off_at: at(10), ...base },
    { id: "3", on_at: at(0), off_at: null, ...base },
    { id: "4", on_at: at(0), off_at: at(20), ...base },
  ];
  const after: DetEvent[] = [
    { id: "1", on_at: at(0), off_at: at(30), ...base },
    { id: "2", on_at: at(0), off_at: null, ...base },
    { id: "4", on_at: at(0), off_at: "2027-01-15T18:00:20.000+00:00", ...base },
    { id: "5", on_at: at(40), off_at: null, ...base },
  ];
  const { ops, deleted } = diffEvents(before, after);
  assertEquals(ops, [
    { op: "close", id: "1", off_at: at(30) },
    { op: "reopen", id: "2" },
    { op: "insert", id: "5", on_at: at(40), off_at: null, ...base },
  ]);
  assertEquals(deleted, ["3"]);
});

Deno.test("every event the detector returns has a positive power and off after on", () => {
  const r = rows([[5, BASE], [75, BASE + 2000], [112, BASE + 250], [75, BASE + 450], [5, BASE], [10, BASE + 3200]]);
  for (const e of run([WASHER, KETTLE, HEATER, AC], r).state.events) {
    assert(e.avg_power_w > 0);
    assert(e.off_at === null || Date.parse(e.off_at) >= Date.parse(e.on_at));
  }
});
