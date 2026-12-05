# EcoWatt IoT Telemetry Contract

## Data flow

```
Current Sensor(s) → ESP32 → Wi-Fi → Secure Backend (Edge Function) → PostgreSQL → Analytics → Recommendations → Dashboard
```

## Payload format (JSON)

One reading, or a batch of up to 60 in one request:

```json
{
  "readings": [
    {
      "recorded_at": "2026-10-12T18:42:00Z",
      "active_power_w": 700.1,
      "max_power_w": 2140.0,
      "voltage_v": 228.5,
      "power_factor": 0.91,
      "reactive_power_var": 312.0
    }
  ]
}
```

A bare object with the same fields is accepted as a batch of one.

### Field notes

| Field | Required | Notes |
|-------|----------|-------|
| recorded_at | yes | ISO-8601. Older than 24 hours or more than 60 seconds in the future is flagged and rejected row by row. |
| active_power_w | yes | Real power in watts. Must be between 0 and `homes.max_power_w`. From the firmware it is the mean of the 1 Hz reads in the 8 s window. |
| max_power_w | no | Largest 1 Hz power read in the 8 s window, in watts. Keeps short peaks that the mean hides. A server without the `readings.max_power_w` column ignores it. |
| voltage_v | no | 180 to 260 V. Outside that is flagged. |
| power_factor | no | 0 to 1. A value under 0.1 with more than 10 W is flagged. |
| reactive_power_var | no | If absent the server derives it from power and power factor. |
| device_token | n/a | Not in the body. It is the Bearer token in the Authorization header. |

The firmware in `firmware/esp32_pzem_node/` sends `recorded_at` and `active_power_w` and whatever else the sensor has.

### Cadence (8 s rows)

- The ESP32 reads the PZEM once a second and sends one row per 8 s window, the REFIT sampling interval.
- `recorded_at` is the window start in UTC, a multiple of 8 s. `active_power_w`, `voltage_v` and `power_factor` are means of the valid reads in the window; `max_power_w` is the largest read.
- In steady state the device posts one row every 8 s (about 10,800 rows a day). After an outage it sends the backlog oldest first, up to 60 rows per request.
- Energy for a row is `active_power_w` x 8 s.

## Ingestion security

1. Register each physical device in `devices` and issue a unique token at pairing. Only its SHA-256 hash is stored, in `devices.device_token`, and the plaintext is shown once.
2. ESP32 authenticates to the Edge Function with that token as a Bearer token.
3. The Edge Function (service role) validates the token, rate-limits, deduplicates, and inserts into `readings`.
4. **Do not** allow the Flutter anon key to insert telemetry.
5. **Do not** put the Supabase service-role key or database password in ESP32 firmware.

## Power and energy accuracy

- **Current alone is not real power.** Real power \(P = V \times I \times \mathrm{PF}\).
- Without a voltage sensor, any power figure is an **estimate** and must be labelled as such.
- Energy (kWh) requires integration over time with consistent sampling. State the sampling interval and accumulation method in firmware docs.
- Calibration offsets for the current transformer (CT) should be applied on-device or recorded in `data_quality`.

## Development simulator

When hardware is unavailable, use demo mode in the app or POST sample payloads to the Edge Function from a script:

```bash
# Example (replace URL and signature)
curl -X POST "$SUPABASE_URL/functions/v1/ingest-telemetry" \
  -H "Authorization: Bearer $DEVICE_TOKEN" \
  -H "Content-Type: application/json" \
  -d @sample_payload.json
```

## Status

The firmware in `firmware/esp32_pzem_node/` implements this contract. Uploads stay disabled until a root CA is pasted into `SUPABASE_ROOT_CA`.
