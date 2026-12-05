# Firmware and telemetry contract

The firmware lives in `firmware/esp32_pzem_node/`. Its logic that does not touch hardware (averaging, the memory buffer, building the upload, reacting to the server's answer) sits in one header, `ecowatt_core.h`, so it can be unit-tested on a PC. The `.ino` file only reads the PZEM, keeps the clock, runs the pairing portal and makes the HTTPS call.

## 1. What the meter does

| Step | Behaviour |
|---|---|
| First start | No saved Wi-Fi or key, so the board opens its own setup network (`EcoWatt-XXXX`, password on the box label and in its QR code). The technician joins it, and the setup page opens by itself (or at `http://192.168.4.1`). The technician enters the home Wi-Fi and the device key from the app. Both are saved in the board's flash |
| Clock | Time comes from NTP after Wi-Fi connects and is refreshed every hour. No row is recorded before the first sync, so every row has a true time |
| Sampling | Once a second the board reads voltage, power and power factor from the PZEM. A failed read counts as a missing sample |
| One row per 8 s | Windows are aligned to the clock (the start time is a multiple of 8 seconds). A window with at least 5 good samples becomes one row: mean power, peak power, mean voltage, mean power factor. A window with fewer good samples is skipped, which shows as a gap |
| Buffer | Rows wait in a memory ring of 900 rows, about 2 hours. When it is full the oldest row is dropped |
| Upload | Every 8 seconds, if rows are waiting, the board sends the oldest ones, up to 60 per upload. A normal upload holds one row |
| Power cut | Memory is lost and the house is off anyway. On restart the board reconnects, syncs the clock and starts a fresh window |
| Status light | Slow blink: setup network open. Fast blink: no Wi-Fi or no time yet. Steady: uploading. Double blink: key refused, needs pairing again |

Firmware updates are done over USB. Over-the-air updates are future work.

## 2. The upload

```
POST {SUPABASE_URL}/functions/v1/ingest-telemetry
Authorization: Bearer <device key>
Content-Type: application/json
```

```json
{
  "firmware_version": "2.0.0",
  "readings": [
    {
      "recorded_at": "2027-01-15T18:42:00Z",
      "active_power_w": 700.1,
      "max_power_w": 2150.0,
      "voltage_v": 228.5,
      "power_factor": 0.91
    }
  ]
}
```

| Field | Required | Meaning and limits |
|---|---|---|
| `firmware_version` | No | Saved on the device row so the technician can see it |
| `readings` | Yes | 1 to 60 rows. A bare object with the row fields is accepted as one row |
| `recorded_at` | Yes | Start of the 8-second window, ISO 8601 in UTC. From 24 hours ago to 60 seconds ahead of server time |
| `active_power_w` | Yes | Mean real power over the window, from 0 to the home's `max_power_w` (default 15,000 W) |
| `max_power_w` | No | Highest 1-second sample in the window. Must not be below `active_power_w` |
| `voltage_v` | No | Mean voltage, 180 to 260 V |
| `power_factor` | No | Mean power factor, 0 to 1. Below 0.1 while power is above 10 W is flagged |
| `reactive_power_var` | No | Rarely sent. If absent, the server works it out from power and power factor |

The device key is never in the body. It is the Bearer token.

## 3. The answer

| Status | Body | Meter does |
|---|---|---|
| 200 | `{"accepted": 1, "flagged": 0, "duplicates": 0}` | Removes the sent rows from the buffer. Flagged and duplicate rows are final too |
| 400 | `{"error": "malformed body"}` | Removes the rows (resending the same bytes would fail again) and logs it to the serial port |
| 401 | `{"error": "invalid device key"}` | Stops uploading, keeps the buffer, double-blinks until it is paired again |
| 429 | `{"error": "rate limit"}` | Waits 30 seconds, then resends the same rows |
| 5xx or no answer | | Resends the same rows after 8, 16, 32, then every 60 seconds |

A resend can never create a duplicate: the database ignores a second row with the same device and `recorded_at`.

## 4. Settings in the firmware

| Setting | Value | Why |
|---|---|---|
| `SAMPLE_MS` | 1000 | The PZEM's own update rate |
| `WINDOW_S` | 8 | Same sample period as the REFIT dataset and goruck/nilm |
| `MIN_SAMPLES` | 5 | A window with fewer good samples is not representative |
| `RING_ROWS` | 900 | 2 hours of rows, about 18 KB of memory |
| `MAX_ROWS_PER_UPLOAD` | 60 | The server's limit |
| `UPLOAD_EVERY_S` | 8 | Set to 16 if two meters must run all month on the Free tier ([03](03-architecture.md) section 5) |
| `MAX_POWER_GUARD_W` | 15000 | Same default as the server's ceiling |

## 5. Changes from contract version 1

| Version 1 (Design Document) | Version 2 (this file) | Reason |
|---|---|---|
| One row per second, uploaded every 10 s in batches of 10 | One 8-second average per upload | Fits the Supabase Free tier |
| Mean power only | Mean and peak power | The peak keeps short starts (kettle, motor) visible inside the average |
| Flash ring buffer with a boot counter to rebuild timestamps | Memory ring of 2 hours; rows only after the clock syncs | A power cut switches the house off too, so there is nothing to record during it |
| User pairs the meter | Technician pairs at install | The meter needs an electrician anyway |
| Resistor divider on the PZEM TX line | Logic level converter | Cleaner levels, no tolerance worries |
| Uploads disabled until a root certificate is pasted | Same; the build fails if `SUPABASE_ROOT_CA` is empty | An insecure upload is never the default |

## 6. Without hardware

- **Replay script:** `ml_service/replay_runner.py` reads a recorded CSV (or a public dataset resampled to 8 s), shifts the times so the newest row lands at now, and posts the rows to the same function with a replay device's key (`ECOWATT_DEVICE_KEY`), 60 rows an upload and under 15 uploads a minute. Validation, detection, the live row and the bill all run as they would for a real meter. This is the fallback for the demo.
- **App demo mode:** the app can run on built-in sample data with no backend at all.
- **curl:**

```bash
curl -X POST "$SUPABASE_URL/functions/v1/ingest-telemetry" \
  -H "Authorization: Bearer $DEVICE_KEY" \
  -H "Content-Type: application/json" \
  -d '{"readings":[{"recorded_at":"2027-01-15T18:42:00Z","active_power_w":700.1}]}'
```

## 7. Tests

| Where | What |
|---|---|
| PC (g++, in Docker and CI) | `ecowatt_core.h`: averaging, peak, the 5-sample rule, window alignment, ring overflow drops the oldest row, upload size cap, JSON format, the reaction to 200, 400, 401, 429 and 5xx |
| CI | `arduino-cli compile` for the ESP32 board, so the sketch always builds |
| Bench | Readings against a plug-in power meter; unplug the router for 30 minutes and check that no row is lost; cut the power and check that rows restart after the clock syncs |
