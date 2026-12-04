import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

async function sha256Hex(input: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(input));
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

// Item 8: the limit counts requests, not rows. One batch is one request,
// whatever its size. The old version counted rows in readings, so a 60-row
// batch counted as 60 requests and an honest device was throttled.
async function checkRateLimit(deviceId: string, limit = 15): Promise<boolean> {
  const { data, error } = await supabase.rpc("register_request", {
    p_device_id: deviceId,
    p_limit: limit,
  });
  if (error) return true;
  return data === true;
}

// The PZEM reports an unsigned power factor, so a derived Q is always a
// magnitude and the inductive/capacitive sign is unknown at the meter
// (handoff item 28). A signed reactive_power_var sent by the firmware is kept
// as-is. expected_q_sign is checked against the solver's residual, which can
// be negative even when the measured Q cannot.
function deriveQ(p: number, q?: number | null, pf?: number | null): number {
  if (typeof q === "number" && Number.isFinite(q)) return q;
  if (typeof pf === "number" && Number.isFinite(pf) && pf > 0 && pf <= 1) {
    const s = p / pf;
    return Math.sqrt(Math.max(0, s * s - p * p));
  }
  return 0;
}

function solveLayer1(
  measuredP: number,
  measuredQ: number,
  pBase: number,
  qBase: number,
  appliances: Array<Record<string, unknown>>,
  lambdaQ = 1.0
) {
  const tauTol = Math.max(50, 0.12 * measuredP);
  const discrete = appliances
    .filter((a) => a.kind !== "variable" && Array.isArray(a.states) && a.states.length > 0)
    .sort((a, b) => {
      const maxA = Math.max(...(a.states as Array<{ active_power_w: number }>).map((s) => s.active_power_w));
      const maxB = Math.max(...(b.states as Array<{ active_power_w: number }>).map((s) => s.active_power_w));
      return maxB - maxA;
    });
  const variable = appliances.find((a) => a.kind === "variable") ?? null;

  const suffixMax = new Array<number>(discrete.length + 1).fill(0);
  for (let i = discrete.length - 1; i >= 0; i--) {
    suffixMax[i] =
      suffixMax[i + 1] +
      Math.max(...(discrete[i].states as Array<{ active_power_w: number }>).map((s) => s.active_power_w));
  }

  const varMax = Number(variable?.max_power_w ?? 0);
  const targetP = measuredP - pBase;
  const targetQ = measuredQ - qBase;

  let bestCost = Number.POSITIVE_INFINITY;
  let bestChoice: Array<Record<string, unknown>> = [];
  let bestVarP = 0;
  let bestAbsorbed = false;
  let bestOn = Number.POSITIVE_INFINITY;
  const cur = new Array<Record<string, unknown>>(discrete.length);

  function dfs(idx: number, sumP: number, sumQ: number, onCnt: number) {
    if (sumP > targetP + tauTol) return;
    if (sumP + suffixMax[idx] + varMax < targetP - tauTol) return;

    if (idx === discrete.length) {
      let resP = targetP - sumP;
      let resQ = targetQ - sumQ;
      let varP = 0;
      let absorbed = false;
      if (variable) {
        // A variable appliance absorbs the leftover only when its own minimum
        // power is known. Treating a missing minimum as zero let a few watts of
        // noise count as the appliance being on.
        const minRaw = variable.min_power_w;
        const minV = typeof minRaw === "number" ? minRaw : null;
        const maxV = Number(variable.max_power_w ?? Number.POSITIVE_INFINITY);
        const expSign = variable.expected_q_sign as number | null;
        const maxQ = variable.max_reactive_var as number | null;
        const signOk = expSign == null || expSign === 0 || Math.sign(resQ) === expSign;
        const qOk = maxQ == null || Math.abs(resQ) <= maxQ;
        if (minV !== null && resP >= minV && resP <= maxV && signOk && qOk) {
          varP = resP;
          resP = 0;
          resQ = 0;
          absorbed = true;
        }
      }
      const cost = Math.abs(resP) + lambdaQ * Math.abs(resQ);
      const totalOn = onCnt + (varP > 0 ? 1 : 0);
      if (cost < bestCost - 1e-6 || (Math.abs(cost - bestCost) <= 1e-6 && totalOn < bestOn)) {
        bestCost = cost;
        bestChoice = [...cur];
        bestVarP = varP;
        bestAbsorbed = absorbed;
        bestOn = totalOn;
      }
      return;
    }

    for (const st of discrete[idx].states as Array<Record<string, unknown>>) {
      cur[idx] = st;
      dfs(
        idx + 1,
        sumP + Number(st.active_power_w),
        sumQ + Number(st.reactive_power_var ?? 0),
        onCnt + (st.is_off_state ? 0 : 1)
      );
    }
  }

  dfs(0, 0, 0, 0);

  const stateMap: Record<string, { state: string; power_w: number }> = {};
  if (bestCost <= tauTol) {
    discrete.forEach((app, i) => {
      const st = bestChoice[i];
      stateMap[app.name as string] = {
        state: st.is_off_state ? "OFF" : (st.state_label as string),
        power_w: Number(st.active_power_w),
      };
    });
    if (variable) {
      stateMap[variable.name as string] = {
        state: bestVarP > 0 ? "ON" : "OFF",
        power_w: Math.round(bestVarP * 10) / 10,
      };
    }
    const matched = bestChoice.reduce((a, s) => a + Number(s.active_power_w), 0) + bestVarP + pBase;
    const fit = Math.max(0, Math.min(1, 1 - bestCost / tauTol));
    return {
      coState: stateMap,
      // An absorbed leftover is a plausible fit, not a certain one: the variable
      // can swallow a load that belongs to something we do not know about. The
      // cap keeps "the AC is on" distinguishable from "something unknown is on
      // and the AC absorbed it".
      coConfidence: bestAbsorbed ? Math.min(0.9, fit) : fit,
      unattributedW: Math.max(0, Math.round((measuredP - matched) * 10) / 10),
      variableAbsorbedW: Math.round(bestVarP * 10) / 10,
    };
  }

  for (const app of appliances) {
    stateMap[app.name as string] = { state: "OFF", power_w: 0 };
  }
  return {
    coState: stateMap,
    coConfidence: 0,
    unattributedW: Math.max(0, Math.round((measuredP - pBase) * 10) / 10),
    variableAbsorbedW: 0,
  };
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const auth = req.headers.get("Authorization") ?? "";
  const token = auth.startsWith("Bearer ") ? auth.slice(7).trim() : "";

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return new Response(JSON.stringify({ error: "Invalid JSON" }), { status: 400 });
  }

  if (!token) {
    await supabase.from("flagged_readings").insert({
      reason_code: "auth_invalid_key",
      reason_detail: { reason: "missing_token" },
      raw_payload: body as Record<string, unknown>,
    });
    return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401 });
  }

  const tokenHash = await sha256Hex(token);
  const { data: device } = await supabase
    // 001 stores the SHA-256 hash of the token in devices.device_token.
    .from("devices")
    .select("id, home_id, revoked_at, homes(max_power_w)")
    .eq("device_token", tokenHash)
    .maybeSingle();

  if (!device || device.revoked_at !== null) {
    // Item 14: a revoked key is logged with the device it belonged to, so the
    // log answers which device kept sending, not only that something did.
    await supabase.from("flagged_readings").insert({
      device_id: device?.id ?? null,
      home_id: device?.home_id ?? null,
      reason_code: "auth_invalid_key",
      reason_detail: { reason: device?.revoked_at ? "revoked" : "unknown" },
      raw_payload: body as Record<string, unknown>,
    });
    return new Response(JSON.stringify({ error: "Forbidden" }), { status: 403 });
  }

  const maxPowerW = Number((device.homes as { max_power_w?: number } | null)?.max_power_w ?? 15000);
  const batch: unknown[] = Array.isArray(body)
    ? body
    : Array.isArray((body as { readings?: unknown[] })?.readings)
    ? (body as { readings: unknown[] }).readings
    : [body];

  const withinRate =
    batch.length > 0 && batch.length <= 60
      ? await checkRateLimit(device.id)
      : false;

  if (batch.length === 0 || batch.length > 60 || !withinRate) {
    await supabase.from("flagged_readings").insert({
      device_id: device.id,
      home_id: device.home_id,
      reason_code: "rate_limit_exceeded",
      reason_detail: { batch_size: batch.length },
      raw_payload: body as Record<string, unknown>,
    });
    return new Response(JSON.stringify({ error: "Rate limit exceeded" }), { status: 429 });
  }

  const [{ data: baseRow }, { data: appRows }] = await Promise.all([
    supabase
      .from("baseline_history")
      .select("active_power_w, reactive_power_var, recorded_at")
      .eq("device_id", device.id)
      .is("superseded_at", null)
      .order("recorded_at", { ascending: false })
      .limit(1)
      .maybeSingle(),
    supabase
      .from("appliances")
      .select("id, name, kind, min_power_w, max_power_w, expected_q_sign, max_reactive_var, appliance_states(state_label, is_off_state, active_power_w, reactive_power_var, superseded_at)")
      .eq("device_id", device.id)
      .eq("is_enabled", true),
  ]);

  const pBase = Number(baseRow?.active_power_w ?? 0);
  const qBase = Number(baseRow?.reactive_power_var ?? 0);
  const appliances = (appRows ?? []).map((a: Record<string, unknown>) => ({
    ...a,
    states: ((a.appliance_states as Array<Record<string, unknown>>) ?? []).filter((s) => s.superseded_at === null),
  }));

  const nowMs = Date.now();
  let accepted = 0;
  let flagged = 0;
  let latestValid: {
    recordedAt: string;
    activeP: number;
    reactiveQ: number;
    voltageV: number | null;
    pf: number | null;
    finalState: Record<string, unknown>;
  } | null = null;

  let writeErrors = 0;
  const offCandidates: Array<{ p: number; q: number }> = [];

  for (const item of batch) {
    const r = item as Record<string, unknown>;
    const tsMs = typeof r?.recorded_at === "string" ? Date.parse(r.recorded_at) : Number.NaN;
    const p = typeof r?.active_power_w === "number" ? (r.active_power_w as number) : Number.NaN;
    const v = typeof r?.voltage_v === "number" ? (r.voltage_v as number) : null;
    const pf = typeof r?.power_factor === "number" ? (r.power_factor as number) : null;
    const qRaw = typeof r?.reactive_power_var === "number" ? (r.reactive_power_var as number) : null;

    if (!Number.isFinite(tsMs) || !Number.isFinite(p)) {
      flagged++;
      await supabase.from("flagged_readings").insert({
        device_id: device.id,
        home_id: device.home_id,
        reason_code: "schema_malformed",
        reason_detail: { recorded_at: r?.recorded_at ?? null, active_power_w: r?.active_power_w ?? null },
        raw_payload: (item ?? {}) as Record<string, unknown>,
      });
      continue;
    }
    const isoTs = new Date(tsMs).toISOString();
    if (tsMs < nowMs - 24 * 3600 * 1000) {
      flagged++;
      await supabase.from("flagged_readings").insert({
        device_id: device.id, home_id: device.home_id, device_recorded_at: isoTs,
        reason_code: "ts_too_old", reason_detail: { value: isoTs }, raw_payload: item as Record<string, unknown>,
      });
      continue;
    }
    if (tsMs > nowMs + 60 * 1000) {
      flagged++;
      await supabase.from("flagged_readings").insert({
        device_id: device.id, home_id: device.home_id, device_recorded_at: isoTs,
        reason_code: "ts_future", reason_detail: { value: isoTs }, raw_payload: item as Record<string, unknown>,
      });
      continue;
    }
    if (v !== null && (!Number.isFinite(v) || v < 180 || v > 260)) {
      flagged++;
      await supabase.from("flagged_readings").insert({
        device_id: device.id, home_id: device.home_id, device_recorded_at: isoTs,
        reason_code: "bounds_voltage", reason_detail: { value: v, min: 180, max: 260, unit: "V" },
        raw_payload: item as Record<string, unknown>,
      });
      continue;
    }
    if (p < 0 || p > maxPowerW) {
      flagged++;
      await supabase.from("flagged_readings").insert({
        device_id: device.id, home_id: device.home_id, device_recorded_at: isoTs,
        reason_code: "bounds_power", reason_detail: { value: p, min: 0, max: maxPowerW, unit: "W" },
        raw_payload: item as Record<string, unknown>,
      });
      continue;
    }
    if (pf !== null && (!Number.isFinite(pf) || pf < 0 || pf > 1 || (p > 10 && pf < 0.1))) {
      flagged++;
      await supabase.from("flagged_readings").insert({
        device_id: device.id, home_id: device.home_id, device_recorded_at: isoTs,
        reason_code: "bounds_power_factor", reason_detail: { value: pf, active_power_w: p },
        raw_payload: item as Record<string, unknown>,
      });
      continue;
    }

    const q = deriveQ(p, qRaw, pf);
    const { data: upserted, error: readingsErr } = await supabase
      .from("readings")
      .upsert(
        { device_id: device.id, home_id: device.home_id, recorded_at: isoTs, active_power_w: p, reactive_power_var: q, voltage_v: v, power_factor: pf },
        { onConflict: "device_id,recorded_at", ignoreDuplicates: true }
      )
      .select("id")
      .maybeSingle();

    if (readingsErr) {
      writeErrors++;
      await supabase.from("flagged_readings").insert({
        device_id: device.id,
        home_id: device.home_id,
        device_recorded_at: isoTs,
        reason_code: "db_write_failed",
        reason_detail: { message: readingsErr.message },
        raw_payload: item as Record<string, unknown>,
      });
      continue;
    }

    let readingId = upserted?.id as string | undefined;
    if (!readingId) {
      const { data: existing } = await supabase
        .from("readings").select("id").eq("device_id", device.id).eq("recorded_at", isoTs).maybeSingle();
      readingId = existing?.id;
    }

    if (readingId) {
      const { data: exDis } = await supabase
        .from("disaggregation_results").select("reading_id, final_state").eq("reading_id", readingId).maybeSingle();
      let finalState = exDis?.final_state as Record<string, unknown> | undefined;
      if (!exDis) {
        const solved = solveLayer1(p, q, pBase, qBase, appliances);
        const { data: insDis, error: disErr } = await supabase
          .from("disaggregation_results")
          .insert({
            reading_id: readingId,
            co_state: solved.coState,
            co_confidence: solved.coConfidence,
            final_state: solved.coState,
            arbitration_source: "layer1",
            unattributed_power_w: solved.unattributedW,
          })
          .select("final_state")
          .maybeSingle();
        if (disErr) writeErrors++;
        finalState = (insDis?.final_state as Record<string, unknown>) ?? solved.coState;
      }
      accepted++;
      // Baseline recalibration candidate: every configured appliance OFF.
      const stateValues = Object.values(finalState ?? {}) as Array<{ state?: string }>;
      if (stateValues.length > 0 && stateValues.every((s) => (s?.state ?? "OFF") === "OFF")) {
        offCandidates.push({ p, q });
      }
      if (!latestValid || tsMs > Date.parse(latestValid.recordedAt)) {
        latestValid = { recordedAt: isoTs, activeP: p, reactiveQ: q, voltageV: v, pf, finalState: finalState ?? {} };
      }
    }
  }

  // last_seen_at lives on devices (migration 001); device_live_status has no
  // such column, so writing it there failed every batch with a 500.
  const { error: seenErr } = await supabase
    .from("devices")
    .update({ last_seen_at: new Date().toISOString() })
    .eq("id", device.id);
  if (seenErr) writeErrors++;

  let prevLiveRecordedAt: string | null = null;
  if (latestValid) {
    const { data: curLive } = await supabase
      .from("device_live_status").select("last_recorded_at").eq("device_id", device.id).maybeSingle();
    prevLiveRecordedAt = curLive?.last_recorded_at ?? null;
    if (!curLive || Date.parse(latestValid.recordedAt) > Date.parse(curLive.last_recorded_at)) {
      const { error: liveErr } = await supabase.from("device_live_status").upsert({
        device_id: device.id,
        home_id: device.home_id,
        last_recorded_at: latestValid.recordedAt,
        final_state: latestValid.finalState,
        active_power_w: latestValid.activeP,
        reactive_power_var: latestValid.reactiveQ,
        voltage_v: latestValid.voltageV,
        power_factor: latestValid.pf,
        updated_at: new Date().toISOString(),
      });
      if (liveErr) writeErrors++;
    }
  }

  // Baseline recalibration (design doc section 6): only when every configured
  // appliance, the variable one included, solved OFF, the window is flat
  // (about 15 W), and the total stays below the smallest configured
  // min_power_w. A jump over 25 percent is kept as flagged_jump instead of
  // applied. The first minutes after a data gap are skipped (the post-outage
  // cool-down), and one recalibration an hour at most (working value).
  try {
    if (offCandidates.length >= 5) {
      const ps = offCandidates.map((c) => c.p);
      const qs = offCandidates.map((c) => c.q);
      const meanP = ps.reduce((a, b) => a + b, 0) / ps.length;
      const meanQ = qs.reduce((a, b) => a + b, 0) / qs.length;
      const flat = Math.max(...ps) - Math.min(...ps) <= 15;
      const minPowers = appliances
        .map((a) => (typeof a.min_power_w === "number" ? (a.min_power_w as number) : null))
        .filter((x): x is number => x !== null && x > 0);
      const belowMin = minPowers.length > 0 && meanP < Math.min(...minPowers);
      const prevMs = prevLiveRecordedAt !== null ? Date.parse(prevLiveRecordedAt) : null;
      const gapOk = prevMs !== null && nowMs - prevMs <= 10 * 60 * 1000;
      const baseAge = baseRow?.recorded_at
        ? nowMs - Date.parse(baseRow.recorded_at as string)
        : Number.POSITIVE_INFINITY;
      const throttleOk = baseAge >= 60 * 60 * 1000;
      if (flat && belowMin && gapOk && throttleOk) {
        const jump = pBase > 0 && Math.abs(meanP - pBase) / pBase > 0.25;
        if (!jump) {
          await supabase.from("baseline_history")
            .update({ superseded_at: new Date().toISOString() })
            .eq("device_id", device.id).is("superseded_at", null);
        }
        await supabase.from("baseline_history").insert({
          device_id: device.id,
          active_power_w: Math.round(meanP * 10) / 10,
          reactive_power_var: Math.round(meanQ * 10) / 10,
          status: jump ? "flagged_jump" : "accepted",
        });
      }
    }
  } catch (e) {
    console.error("baseline recalibration failed", e);
  }

  if (writeErrors > 0) {
    return new Response(JSON.stringify({ ok: false, accepted, flagged, errors: writeErrors }), {
      status: 500,
      headers: { "Content-Type": "application/json" },
    });
  }

  return new Response(JSON.stringify({ ok: true, accepted, flagged }), {
    status: 200,
    headers: { "Content-Type": "application/json" },
  });
});
