// ingest-telemetry: the meter's only endpoint (docs/05, docs/07). This file
// wires handler.ts to Supabase; the logic and its tests live next to it.

import { createClient } from "npm:@supabase/supabase-js@2.45.0";
import type { Appliance, DetEvent } from "./detect.ts";
import { handleIngest, type IngestStore, type LiveRow } from "./handler.ts";

// How far back the detector loads closed events: enough for the longest
// minimum off time (dishwasher, 30 minutes) and a washing machine's run.
const LOOK_BACK_MS = 3 * 3600 * 1000;

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

const num = (v: unknown): number | null => (v === null || v === undefined ? null : Number(v));

const store: IngestStore = {
  async findDevice(tokenHash) {
    const { data, error } = await db
      .from("devices")
      .select("id, home_id, revoked_at, homes(max_power_w)")
      .eq("device_token", tokenHash)
      .maybeSingle();
    if (error) throw error;
    if (!data) return null;
    const home = data.homes as { max_power_w?: number | null } | null;
    return { id: data.id, home_id: data.home_id, revoked_at: data.revoked_at, max_power_w: num(home?.max_power_w) };
  },

  async registerRequest(deviceId, limit) {
    const { data, error } = await db.rpc("register_request", { p_device_id: deviceId, p_limit: limit });
    if (error) {
      console.error(`register_request failed: ${error.message}`);
      return true; // the limit protects the database; it does not block a meter on its own failure
    }
    return data === true;
  },

  async addFlags(flags) {
    const { error } = await db.from("flagged_readings").insert(flags);
    if (error) console.error(`writing ${flags.length} flags failed: ${error.message}`);
  },

  async insertReadings(deviceId, homeId, rows) {
    const { data, error } = await db
      .from("readings")
      .upsert(rows.map((r) => ({ device_id: deviceId, home_id: homeId, ...r })), {
        onConflict: "device_id,recorded_at",
        ignoreDuplicates: true,
      })
      .select("id");
    if (error) throw error;
    return data?.length ?? 0;
  },

  async touchDevice(deviceId, firmwareVersion, seenAt) {
    const patch: Record<string, string> = { last_seen_at: seenAt };
    if (firmwareVersion) patch.firmware_version = firmwareVersion;
    const { error } = await db.from("devices").update(patch).eq("id", deviceId);
    if (error) throw error;
  },

  async loadDetector(deviceId) {
    const { data: live, error: liveErr } = await db
      .from("device_live_status")
      .select(
        "last_recorded_at, active_power_w, reactive_power_var, voltage_v, power_factor, unknown_power_w, level_w, level_var, change_at, final_state",
      )
      .eq("device_id", deviceId)
      .maybeSingle();
    if (liveErr) throw liveErr;

    const { data: apps, error: appErr } = await db
      .from("appliances")
      .select(
        "id, name, kind, on_threshold_w, max_power_w, min_on_s, min_off_s, appliance_states(id, state_label, is_off_state, active_power_w, reactive_power_var, superseded_at)",
      )
      .eq("device_id", deviceId)
      .eq("is_enabled", true);
    if (appErr) throw appErr;

    const since = new Date(
      (live ? Date.parse(live.last_recorded_at) : Date.now()) - LOOK_BACK_MS,
    ).toISOString();
    const { data: evs, error: evErr } = await db
      .from("appliance_events")
      .select("id, appliance_id, state_id, on_at, off_at, avg_power_w")
      .eq("device_id", deviceId)
      .or(`off_at.is.null,off_at.gte.${since}`);
    if (evErr) throw evErr;

    const appliances: Appliance[] = (apps ?? []).map((a) => ({
      id: a.id,
      name: a.name,
      kind: a.kind,
      on_threshold_w: num(a.on_threshold_w),
      max_power_w: num(a.max_power_w),
      min_on_s: Number(a.min_on_s ?? 16),
      min_off_s: Number(a.min_off_s ?? 16),
      states: ((a.appliance_states ?? []) as Array<Record<string, unknown>>)
        .filter((s) => s.superseded_at === null && !s.is_off_state && Number(s.active_power_w) > 0)
        .map((s) => ({
          id: s.id as string,
          label: s.state_label as string,
          power_w: Number(s.active_power_w),
          var: num(s.reactive_power_var),
        })),
    }));
    const events: DetEvent[] = (evs ?? []).map((e) => ({ ...e, avg_power_w: Number(e.avg_power_w) }));
    const liveRow: LiveRow | null = live
      ? {
        ...live,
        active_power_w: Number(live.active_power_w),
        reactive_power_var: num(live.reactive_power_var),
        voltage_v: num(live.voltage_v),
        power_factor: num(live.power_factor),
        unknown_power_w: Number(live.unknown_power_w ?? 0),
        level_w: num(live.level_w),
        level_var: num(live.level_var),
      }
      : null;
    return { live: liveRow, appliances, events };
  },

  async readingsAfter(deviceId, after, limit) {
    const { data, error } = await db
      .from("readings")
      .select("recorded_at, active_power_w, reactive_power_var, voltage_v, power_factor")
      .eq("device_id", deviceId)
      .gt("recorded_at", after)
      .order("recorded_at", { ascending: true })
      .limit(limit);
    if (error) throw error;
    return (data ?? []).map((r) => ({
      recorded_at: r.recorded_at,
      active_power_w: Number(r.active_power_w),
      reactive_power_var: num(r.reactive_power_var),
      voltage_v: num(r.voltage_v),
      power_factor: num(r.power_factor),
    }));
  },

  async applyDetection(deviceId, expectedLast, live, ops, deleted) {
    const { error } = await db.rpc("apply_detection", {
      p_device_id: deviceId,
      p_expected_last: expectedLast,
      p_live: live,
      p_events: ops,
      p_delete: deleted,
    });
    if (error) throw new Error(error.message);
  },
};

Deno.serve((req) => handleIngest(req, { store, now: Date.now, log: console.error }));
