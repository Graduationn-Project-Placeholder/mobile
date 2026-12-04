"""
Replay Mode Runner: posts recorded CSV/JSON sessions through the ingest Edge Function
with timestamps shifted so the newest recorded row lands at the present, keeping every
row in the past (future rows would be flagged ts_future). Layer 1, live status, and
billing run identically to live ingest.
"""
import csv
import time
from datetime import datetime, timezone
import urllib.error
import urllib.request
import json

MAX_RETRIES = 5


def _parse_ts(value: str) -> datetime:
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def _post_with_retry(req: urllib.request.Request) -> str:
    """POST with backoff on HTTP 429 and 5xx; urllib raises HTTPError for those."""
    delay = 2.0
    for attempt in range(MAX_RETRIES):
        try:
            with urllib.request.urlopen(req, timeout=10) as resp:
                return resp.read().decode("utf-8")
        except urllib.error.HTTPError as e:
            if e.code == 429 or 500 <= e.code < 600:
                if attempt == MAX_RETRIES - 1:
                    raise
                retry_after = e.headers.get("Retry-After") if e.headers else None
                wait = float(retry_after) if retry_after else delay
                print(f"HTTP {e.code}, retrying in {wait:.0f}s")
                time.sleep(wait)
                delay *= 2
            else:
                raise
    raise RuntimeError("unreachable")


def replay_csv(csv_path: str, ingest_url: str, device_token: str, batch_size: int = 10):
    with open(csv_path, "r", newline="") as f:
        rows = list(csv.DictReader(f))
    if not rows:
        return

    # Shift so the LAST row lands at now: every replayed row is in the past and
    # passes the ts_future check while the relative spacing is preserved.
    last_ts = max(_parse_ts(r["recorded_at"]) for r in rows)
    shift = datetime.now(timezone.utc) - last_ts

    for i in range(0, len(rows), batch_size):
        chunk = []
        for r in rows[i : i + batch_size]:
            orig_ts = _parse_ts(r["recorded_at"])
            shifted_ts = (orig_ts + shift).isoformat().replace("+00:00", "Z")
            chunk.append({
                "recorded_at": shifted_ts,
                "active_power_w": float(r["active_power_w"]),
                "reactive_power_var": float(r.get("reactive_power_var") or 0.0),
                "voltage_v": float(r.get("voltage_v") or 222.0),
                "power_factor": float(r.get("power_factor") or 0.95),
            })

        req = urllib.request.Request(
            ingest_url,
            data=json.dumps({"readings": chunk}).encode("utf-8"),
            headers={
                "Content-Type": "application/json",
                "Authorization": f"Bearer {device_token}",
            },
            method="POST",
        )
        print("Batch response:", _post_with_retry(req))
        time.sleep(1.0)
