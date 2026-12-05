"""
Replay mode: posts a recorded CSV through ingest-telemetry as if a meter sent
it (docs/05). Times are shifted so the newest row lands at now, because rows
in the future are flagged ts_future and rows older than 24 hours ts_too_old.
Checks, detection, the live row and the bill all run as they would for a
real meter.

    set ECOWATT_DEVICE_KEY=ew_...   (the replay device's key)
    python ml_service/replay_runner.py recording.csv https://<project>.supabase.co/functions/v1/ingest-telemetry

CSV columns: recorded_at and active_power_w, plus any of max_power_w,
voltage_v, power_factor and reactive_power_var. An empty value is left out,
so the server works out reactive power from the power factor as it does for
the meter.
"""
import argparse
import csv
import json
import os
import time
import urllib.error
import urllib.request
from datetime import datetime, timezone

MAX_RETRIES = 5
MAX_ROWS = 60  # rows per upload, the server's limit
UPLOAD_GAP_S = 4.1  # keeps under 15 uploads a minute
OPTIONAL = ("max_power_w", "voltage_v", "power_factor", "reactive_power_var")


def _parse_ts(value: str) -> datetime:
    ts = datetime.fromisoformat(value.strip().replace("Z", "+00:00"))
    if ts.tzinfo is None:
        raise ValueError(f"recorded_at needs a time zone: {value}")
    return ts


def shift_rows(rows: list[dict], now: datetime) -> list[dict]:
    """Payload rows, oldest first, with the newest one at `now`."""
    parsed = sorted(((_parse_ts(r["recorded_at"]), r) for r in rows), key=lambda p: p[0])
    shift = now - parsed[-1][0]
    out = []
    for ts, r in parsed:
        row = {
            "recorded_at": (ts + shift).astimezone(timezone.utc).isoformat().replace("+00:00", "Z"),
            "active_power_w": float(r["active_power_w"]),
        }
        for key in OPTIONAL:
            value = (r.get(key) or "").strip()
            if value:
                row[key] = float(value)
        out.append(row)
    return out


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


def replay_csv(csv_path: str, ingest_url: str, device_token: str, now=None, post=_post_with_retry,
               sleep=time.sleep) -> int:
    """Posts the file in uploads of up to 60 rows; returns how many uploads were sent."""
    with open(csv_path, "r", newline="", encoding="utf-8") as f:
        rows = list(csv.DictReader(f))
    if not rows:
        return 0
    payload = shift_rows(rows, now or datetime.now(timezone.utc))
    uploads = 0
    for i in range(0, len(payload), MAX_ROWS):
        if uploads:
            sleep(UPLOAD_GAP_S)
        req = urllib.request.Request(
            ingest_url,
            data=json.dumps({"readings": payload[i: i + MAX_ROWS]}).encode("utf-8"),
            headers={"Content-Type": "application/json", "Authorization": f"Bearer {device_token}"},
            method="POST",
        )
        print("Upload", uploads + 1, post(req))
        uploads += 1
    return uploads


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Replay a recorded CSV through ingest-telemetry.")
    parser.add_argument("csv_path")
    parser.add_argument("ingest_url")
    args = parser.parse_args()
    key = os.environ.get("ECOWATT_DEVICE_KEY", "")
    if not key:
        parser.error("set ECOWATT_DEVICE_KEY to the replay device's key")
    replay_csv(args.csv_path, args.ingest_url, key)
