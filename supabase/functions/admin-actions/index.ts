import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const supabase = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!
);

async function sha256Hex(input: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(input));
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return new Response("Method not allowed", { status: 405 });
  const authHeader = req.headers.get("Authorization") ?? "";
  const jwt = authHeader.startsWith("Bearer ") ? authHeader.slice(7).trim() : "";
  if (!jwt) return new Response(JSON.stringify({ error: "Unauthorized" }), { status: 401 });

  const { data: userRes, error: authErr } = await supabase.auth.getUser(jwt);
  if (authErr || !userRes.user) return new Response(JSON.stringify({ error: "Invalid JWT" }), { status: 401 });

  const caller = userRes.user;
  const callerRole = (caller.app_metadata?.role as string) ?? "user";
  const body = await req.json();
  const action = body.action as string;

  // Action A: Pair or rotate a device token (returns plaintext token ONCE, stores SHA-256 hash)
  if (action === "pair_device") {
    const homeId = body.home_id as string;
    const deviceName = (body.name as string) || "Main Panel Monitor";
    const { data: home } = await supabase.from("homes").select("owner_id").eq("id", homeId).maybeSingle();
    if (!home || (home.owner_id !== caller.id && callerRole !== "app_admin")) {
      return new Response(JSON.stringify({ error: "Forbidden" }), { status: 403 });
    }

    const rawBytes = new Uint8Array(24);
    crypto.getRandomValues(rawBytes);
    const plaintextToken = "ew_" + Array.from(rawBytes).map((b) => b.toString(16).padStart(2, "0")).join("");
    const tokenHash = await sha256Hex(plaintextToken);

    // 001 stores the SHA-256 hash in devices.device_token. The schema has no
    // device name column, so the name the person typed stays in the app.
    const { data: dev, error: insErr } = await supabase
      .from("devices")
      .insert({ home_id: homeId, device_token: tokenHash })
      .select("id, home_id, created_at")
      .single();

    if (insErr) return new Response(JSON.stringify({ error: insErr.message }), { status: 400 });
    return new Response(JSON.stringify({
      device: dev,
      plaintext_token: plaintextToken,
      wifi_qr_payload: "",
    }), { status: 200, headers: { "Content-Type": "application/json" } });
  }

  // Action B: Assign role in auth.users.raw_app_meta_data (app_admin only)
  if (action === "assign_role") {
    if (callerRole !== "app_admin") {
      return new Response(JSON.stringify({ error: "Admin role required" }), { status: 403 });
    }
    const targetUserId = body.target_user_id as string;
    const newRole = body.role as string;
    if (!["user", "technician", "app_admin"].includes(newRole)) {
      return new Response(JSON.stringify({ error: "Invalid role" }), { status: 400 });
    }
    const { error: updErr } = await supabase.auth.admin.updateUserById(targetUserId, {
      app_metadata: { role: newRole },
    });
    if (updErr) return new Response(JSON.stringify({ error: updErr.message }), { status: 400 });

    await supabase.from("audit_log").insert({
      actor_id: caller.id,
      actor_role: callerRole,
      action: "assign_role_" + newRole,
      target_table: "auth.users",
      target_id: targetUserId,
      after_state: { role: newRole },
    });
    return new Response(JSON.stringify({ ok: true }), { status: 200, headers: { "Content-Type": "application/json" } });
  }

  return new Response(JSON.stringify({ error: "Unknown action" }), { status: 400 });
});
