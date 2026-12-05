# EcoWatt firmware

`esp32_pzem_node/` is the meter: an ESP32 reading a PZEM-004T V3 over UART (Serial2, GPIO16/17, 9600 baud).

- Reads the PZEM once a second (median of 3 on voltage and power factor).
- Sends one row per 8 s window to the `ingest-telemetry` Edge Function: `active_power_w` (mean), `max_power_w`, `voltage_v` (mean), `power_factor` (mean). See `docs/IOT_TELEMETRY_CONTRACT.md`.
- Keeps up to 900 rows (about 2 hours) in RAM while Wi-Fi or the server is down; when full, the oldest row is dropped. Nothing is kept across a reboot.
- Drops reads taken before the first NTP sync.
- The technician pairs the meter at install through the WiFiManager portal (`EcoWatt-XXXXXX` network): home Wi-Fi, Supabase URL, one-time device token.
- Uploads stay off until the Supabase root CA is pasted into `SUPABASE_ROOT_CA`.

The logic (averaging, ring buffer, JSON payload, upload rules) is in `esp32_pzem_node/ecowatt_core.h`, which has no Arduino headers so it is unit-tested on a PC.

## Upload rules

| Reply | Rows sent | Next try |
|-------|-----------|----------|
| 2xx | removed | 8 s |
| 429 | kept | 30 s |
| 401 / 403 | kept; 5 in a row wipe the token and stop uploads until the meter is paired again | 8 s |
| 400 / 413 / 422 | removed (the server refused those exact bytes) | 8 s |
| 5xx, other codes | kept | 8 s |
| no reply (Wi-Fi drop, TLS error, timeout) | kept | 8 s |
| no Wi-Fi | kept, no request made | when Wi-Fi is back |

## Build and flash (Arduino IDE)

- Board package: esp32 by Espressif 3.3.13, board "ESP32 Dev Module".
- Libraries: WiFiManager by tzapu 2.0.17, PZEM004Tv30 by Jakub Mandula 1.2.1.

## Tests (Docker, nothing installed on the PC)

Run from the repository root in PowerShell.

Native unit tests (g++ with AddressSanitizer and UBSan):

```powershell
docker run --rm -v "${PWD}:/src" -w /src/firmware/test gcc:14 make
```

ESP32 compile with the same pinned versions as CI (the image has the curl and python3 the build needs; the two volumes cache the core download):

```powershell
docker run --rm -v "${PWD}:/src" -v ecowatt-arduino-data:/root/.arduino15 -v ecowatt-arduino-libs:/root/Arduino python:3.12-bookworm bash /src/firmware/scripts/arduino_compile.sh
```

CI runs both in `.github/workflows/firmware.yml` on every pull request that touches `firmware/`.
