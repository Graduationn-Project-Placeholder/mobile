// Small helpers shared by the Edge Functions. No database or network access,
// so the handlers that use them stay testable with fakes.

export function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/** The token after "Bearer ", or "" when the header is missing or malformed. */
export function bearer(req: Request): string {
  const header = req.headers.get("Authorization") ?? "";
  return header.startsWith("Bearer ") ? header.slice(7).trim() : "";
}

export async function sha256Hex(input: string): Promise<string> {
  const digest = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(input));
  return Array.from(new Uint8Array(digest))
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

/** Constant-time comparison, so a wrong secret does not leak how much of it matched. */
export function sameSecret(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  let diff = x.length ^ y.length;
  for (let i = 0; i < Math.max(x.length, y.length); i++) {
    diff |= (x[i] ?? 0) ^ (y[i] ?? 0);
  }
  return diff === 0;
}

/**
 * Scheduled jobs and database webhooks call with the service role key as the
 * Bearer token. Nothing else may run send-push or fetch-news.
 */
export function isServiceCall(req: Request, serviceKey: string): boolean {
  const token = bearer(req);
  return token !== "" && serviceKey !== "" && sameSecret(token, serviceKey);
}
