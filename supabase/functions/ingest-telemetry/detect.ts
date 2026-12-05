// Step-change appliance detection (docs/07 section 4). A pure function: the
// previous state and new rows go in, the new state and the events come out.
//
// The per-appliance parameters (on threshold, maximum power, minimum on and
// off durations) and the on/off debounce follow goruck/nilm by Lindo St. Angel
// (MIT licence): ml/common.py `params_appliance` and `compute_status`.

export const GAP_S = 300; // a longer gap closes every open event
export const NOISE_W = 50; // smaller steps are not separated

export interface ApplianceState {
  id: string;
  label: string;
  power_w: number;
  var: number | null;
}

export interface Appliance {
  id: string;
  name: string;
  kind: "single" | "multi_state" | "variable";
  on_threshold_w: number | null;
  max_power_w: number | null;
  min_on_s: number;
  min_off_s: number;
  states: ApplianceState[];
}

export interface DetEvent {
  id: string;
  appliance_id: string;
  state_id: string | null;
  on_at: string;
  off_at: string | null;
  avg_power_w: number;
}

export interface Row {
  recorded_at: string;
  active_power_w: number;
  reactive_power_var: number | null;
}

export interface DetectorState {
  prev_at: string | null; // the last row seen
  prev_w: number | null;
  prev_var: number | null;
  level_w: number | null; // the last stable level a step is measured from
  level_var: number | null;
  change_at: string | null; // when the power started to move away from the level
  events: DetEvent[]; // open events and recently closed ones
}

export interface LiveAppliance {
  appliance_id: string;
  state: string;
  power_w: number;
  on_at: string;
}

export interface DetectResult {
  state: DetectorState;
  unknown_power_w: number;
  final_state: Record<string, LiveAppliance>;
}

export type EventOp =
  | {
    op: "insert";
    id: string;
    appliance_id: string;
    state_id: string | null;
    on_at: string;
    off_at: string | null;
    avg_power_w: number;
  }
  | { op: "close"; id: string; off_at: string }
  | { op: "reopen"; id: string };

interface Ev {
  id: string;
  appliance_id: string;
  state_id: string | null;
  on: number;
  off: number | null;
  w: number;
}

const ms = (s: string | null): number | null => (s === null ? null : Date.parse(s));
const iso = (t: number | null): string | null => (t === null ? null : new Date(t).toISOString());
const round1 = (x: number): number => Math.round(x * 10) / 10;

export function detect(
  start: DetectorState,
  appliances: Appliance[],
  rows: Row[],
  newId: () => string = () => crypto.randomUUID(),
): DetectResult {
  const apps = new Map(appliances.map((a) => [a.id, a]));
  const stateOf = (e: Ev): ApplianceState | null =>
    apps.get(e.appliance_id)?.states.find((s) => s.id === e.state_id) ?? null;

  let events: Ev[] = start.events.map((e) => ({
    id: e.id,
    appliance_id: e.appliance_id,
    state_id: e.state_id,
    on: Date.parse(e.on_at),
    off: ms(e.off_at),
    w: e.avg_power_w,
  }));
  let prevAt = ms(start.prev_at);
  let prevW = start.prev_w;
  let prevVar = start.prev_var;
  let level = start.level_w;
  let levelVar = start.level_var;
  let changeAt = ms(start.change_at);

  const open = (): Ev[] => events.filter((e) => e.off === null);
  const isOn = (appId: string): boolean => events.some((e) => e.appliance_id === appId && e.off === null);
  const openSum = (): number => open().reduce((s, e) => s + e.w, 0);

  // One activation can be several state events back to back (a washing
  // machine). The minimum on time applies to the whole activation.
  function activation(e: Ev): Ev[] {
    const chain = [e];
    let cur = e;
    for (;;) {
      const before = events.find((x) => x !== cur && x.appliance_id === e.appliance_id && x.off === cur.on);
      if (!before) return chain;
      chain.push(before);
      cur = before;
    }
  }

  function close(e: Ev, at: number): void {
    const minOn = (apps.get(e.appliance_id)?.min_on_s ?? 0) * 1000;
    const chain = activation(e);
    if (at - chain[chain.length - 1].on < minOn) {
      events = events.filter((x) => !chain.includes(x)); // too short: it never happened
    } else {
      e.off = at;
    }
  }

  function switchOn(a: Appliance, s: ApplianceState | null, w: number, at: number): void {
    const last = events
      .filter((x) => x.appliance_id === a.id && x.off !== null)
      .sort((x, y) => (y.off as number) - (x.off as number))[0];
    if (last && last.state_id === (s?.id ?? null) && at - (last.off as number) < a.min_off_s * 1000) {
      last.off = null; // a short pause: the same event carries on
      return;
    }
    events.push({ id: newId(), appliance_id: a.id, state_id: s?.id ?? null, on: at, off: null, w });
  }

  function changeState(e: Ev, s: ApplianceState, w: number, at: number): void {
    e.off = at;
    events.push({ id: newId(), appliance_id: e.appliance_id, state_id: s.id, on: at, off: null, w });
  }

  function step(stepW: number, stepVar: number | null, at: number): void {
    const tol = Math.max(NOISE_W, 0.12 * Math.abs(stepW));
    const found: Array<{ err: number; varErr: number | null; apply: () => void }> = [];
    const consider = (dw: number, dvar: number | null, apply: () => void) => {
      const err = Math.abs(stepW - dw);
      if (err <= tol) {
        found.push({ err, varErr: stepVar !== null && dvar !== null ? Math.abs(stepVar - dvar) : null, apply });
      }
    };

    if (stepW > 0) {
      for (const a of appliances) {
        if (a.kind === "variable" || isOn(a.id)) continue;
        for (const s of a.states) consider(s.power_w, s.var, () => switchOn(a, s, stepW, at));
      }
    } else {
      for (const e of open()) {
        const s = stateOf(e);
        consider(-e.w, s && s.var !== null ? -s.var : null, () => close(e, at));
      }
    }
    // A multi-state appliance moving from one state to another.
    for (const e of open()) {
      const a = apps.get(e.appliance_id);
      const from = stateOf(e);
      if (!a || a.kind !== "multi_state" || !from) continue;
      for (const to of a.states) {
        if (to.id === from.id || e.w + stepW <= 0) continue;
        const dvar = to.var !== null && from.var !== null ? to.var - from.var : null;
        consider(to.power_w - from.power_w, dvar, () => changeState(e, to, e.w + stepW, at));
      }
    }

    if (found.length > 0) {
      // Several fits: reactive power decides when every one of them has it.
      const byVar = found.length > 1 && found.every((c) => c.varErr !== null);
      found.sort((x, y) => (byVar ? (x.varErr as number) - (y.varErr as number) || x.err - y.err : x.err - y.err));
      found[0].apply();
      return;
    }
    if (stepW > 0) {
      const v = appliances.find((a) => a.kind === "variable" && !isOn(a.id));
      if (v && stepW >= (v.on_threshold_w ?? NOISE_W) && stepW <= (v.max_power_w ?? Infinity)) {
        switchOn(v, v.states[0] ?? null, stepW, at);
      }
    }
  }

  const sorted = rows
    .map((r) => ({ t: Date.parse(r.recorded_at), p: r.active_power_w, q: r.reactive_power_var }))
    .filter((r) => prevAt === null || r.t > prevAt)
    .sort((x, y) => x.t - y.t);

  for (const r of sorted) {
    if (prevAt === null || prevW === null || level === null) {
      level = r.p;
      levelVar = r.q;
      changeAt = null;
    } else if (r.t - prevAt > GAP_S * 1000) {
      const lastSeen = prevAt;
      for (const e of open()) close(e, lastSeen);
      level = r.p;
      levelVar = r.q;
      changeAt = null;
    } else if (Math.abs(r.p - prevW) >= Math.max(NOISE_W, 0.03 * r.p)) {
      changeAt ??= r.t; // moving: a switch in progress or a lone spike
    } else {
      const stepW = r.p - level;
      if (Math.abs(stepW) >= NOISE_W) {
        const at = changeAt ?? r.t;
        step(stepW, r.q !== null && levelVar !== null ? r.q - levelVar : null, at);
        // An off step was missed: close the newest events until they fit.
        const fit = Math.max(NOISE_W, 0.12 * r.p);
        for (const e of open().sort((x, y) => y.on - x.on)) {
          if (openSum() <= r.p + fit) break;
          close(e, at);
        }
        level = r.p;
        levelVar = r.q;
      }
      changeAt = null;
    }
    prevAt = r.t;
    prevW = r.p;
    prevVar = r.q;
  }

  const final_state: Record<string, LiveAppliance> = {};
  for (const e of open()) {
    const a = apps.get(e.appliance_id);
    final_state[a?.name ?? e.appliance_id] = {
      appliance_id: e.appliance_id,
      state: stateOf(e)?.label ?? "ON",
      power_w: round1(e.w),
      on_at: iso(e.on) as string,
    };
  }

  return {
    state: {
      prev_at: iso(prevAt),
      prev_w: prevW,
      prev_var: prevVar,
      level_w: level,
      level_var: levelVar,
      change_at: iso(changeAt),
      events: events.map((e) => ({
        id: e.id,
        appliance_id: e.appliance_id,
        state_id: e.state_id,
        on_at: iso(e.on) as string,
        off_at: iso(e.off),
        avg_power_w: round1(e.w),
      })),
    },
    unknown_power_w: Math.max(0, round1((prevW ?? 0) - openSum())),
    final_state,
  };
}

/** What changed between the events loaded and the events after detection. */
export function diffEvents(before: DetEvent[], after: DetEvent[]): { ops: EventOp[]; deleted: string[] } {
  const old = new Map(before.map((e) => [e.id, e]));
  const kept = new Set(after.map((e) => e.id));
  const ops: EventOp[] = [];
  for (const e of after) {
    const b = old.get(e.id);
    if (!b) {
      ops.push({ op: "insert", ...e });
    } else if (ms(b.off_at) !== ms(e.off_at)) {
      ops.push(e.off_at === null ? { op: "reopen", id: e.id } : { op: "close", id: e.id, off_at: e.off_at });
    }
  }
  return { ops, deleted: before.filter((e) => !kept.has(e.id)).map((e) => e.id) };
}
