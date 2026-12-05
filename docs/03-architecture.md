# Architecture

EcoWatt has three parts: a meter node in the home, a Supabase project in the cloud, and one Flutter code base that builds the Android app for users and technicians and the web dashboard for admins. The meter posts its readings straight to a Supabase Edge Function. There is no server of our own to keep running.

This is Variation A. Variation B, a message broker with a Python service, was weighed and set aside; it is described at the end of this file.

![Variation A: Supabase only](diagrams/architecture-A-supabase.png)

## 1. Components

| Component | Job | Built with |
|---|---|---|
| Meter node | Reads the PZEM-004T once a second, averages 8 seconds into one row, uploads it with its device key, keeps about 2 hours of rows in memory while Wi-Fi is down | ESP32, PZEM-004T V3 100 A, Arduino C++ ([05](05-firmware-and-telemetry.md)) |
| `ingest-telemetry` | The only way in for device data. Checks the key, size and rate of the upload, runs the Group 1 checks on each row, stores good rows, flags bad ones, detects appliance steps, updates the live-status row | Supabase Edge Function, TypeScript on Deno ([07](07-ingest-checks-detection.md)) |
| Postgres | All data, the bill function, the forecast and report views, the daily checks, row-level security | Supabase Postgres 15 ([06](06-data-model.md), [08](08-tariff-bill-forecast.md)) |
| Realtime | Pushes the one live-status row per device to the app | Supabase Realtime |
| Auth | Email sign-in; the role (user, technician, app admin) lives in `app_metadata`, where users cannot change it | Supabase Auth |
| Scheduled jobs | Hourly totals, nightly checks and tips, 60-day cleanup, daily news pull | pg_cron (and pg_net to call a function) |
| `send-push` | Sends a push message for each new notification the user has not switched off | Edge Function, Firebase Cloud Messaging HTTP v1 |
| `fetch-news` | Reads the RSS feeds the admin listed and keeps outage and maintenance items | Edge Function |
| `admin-actions` | Pairs a meter (creates the device key), assigns roles | Edge Function |
| Flutter app | User screens and the technician screens, chosen by role | Flutter for Android ([09](09-app-roles-engagement.md)) |
| Admin dashboard | Complaints, alerts, tariff, reports, roles, flags, news, rewards | The same Flutter code built for the web |

## 2. One reading, start to finish

1. Every second the ESP32 asks the PZEM for voltage, power and power factor over UART.
2. Every 8 seconds it turns those 8 samples into one row: mean power, peak power, mean voltage, mean power factor, stamped with NTP time.
3. It sends `POST /functions/v1/ingest-telemetry` with `Authorization: Bearer <device key>` and `{"readings":[...]}`. Normally the upload holds one row; after an outage it holds up to 60 buffered rows.
4. The function hashes the key and finds an unrevoked device. It checks the upload size and the rate. A failure here rejects the whole upload.
5. Each row is checked for format, time window and physical bounds. A failed row goes to `flagged_readings` with its reason; the other rows carry on.
6. Good rows are inserted with `on conflict do nothing`, so a retried upload never creates a duplicate.
7. The step detector compares the new row with the previous one and opens or closes an `appliance_events` row when an appliance switches on or off.
8. The function updates `device_live_status`: latest power, voltage, power factor and the appliances on now.
9. Realtime sends that one changed row to the app, and the number on screen moves. The time from the end of the 8-second window to the screen is about 1 to 2 seconds.
10. Every hour a job turns the rows into kWh per hour in `hourly_summaries`. History charts and the bill read that table.

## 3. What runs when

| When | Job | What it does |
|---|---|---|
| Every 8 s per meter | `ingest-telemetry` | Steps 4 to 8 above |
| Every hour, minute 5 | `rollup_hourly_summaries_25h()` | Recomputes the last 25 hours of hourly kWh, so late rows are counted |
| Nightly, 01:00 UTC (03:00 or 04:00 Cairo) | `run_daily_checks()` | Groups 2 to 4 and the unusual-use check for the Cairo day that just ended |
| Nightly, after the checks | `generate_tips()`, `compute_tip_meter_results()`, `recompute_user_gamification()` | New tips, the measured result of old tips, streaks, badges and levels |
| Nightly | `cleanup_old_readings()` | Deletes raw rows older than 60 days; hourly totals stay |
| Daily, 05:00 UTC | `fetch-news` | Pulls the admin's RSS feeds and keeps outage items |
| On each new notification | `send-push` | Database webhook; sends the push if the user has that type switched on |

Cairo time decides day and month boundaries everywhere. pg_cron itself runs in UTC, so the nightly jobs work on "yesterday in Cairo" rather than on the clock time they start.

## 4. When something fails

| Failure | What happens |
|---|---|
| Home Wi-Fi down | The meter keeps rows in memory (about 2 hours) and sends them in uploads of up to 60 rows when Wi-Fi returns. Rows up to 24 hours old are accepted. Beyond 2 hours the oldest rows are dropped and the daily job records the gap |
| Power cut | The house and the meter are both off, so there is nothing to measure. The meter reboots, waits for NTP, and starts again. Rows from before the time sync are dropped. The daily job marks the gap as a house outage, and several homes in one area going dark at once gives the admin a suggested area alert |
| Bad or revoked device key | The function answers 401. The meter stops uploading, keeps its buffer, and shows that it needs pairing again |
| Too many uploads | The function answers 429. The meter waits and retries with the same rows |
| One bad row in an upload | That row is flagged, the rest are stored |
| Supabase unreachable on the demo day | The replay script sends recorded rows through the same function or a local copy of it |
| Firebase unavailable | The notification is still in the in-app list; only the push is missing |
| An RSS feed is down | That feed is skipped for the day; the others are read |

## 5. Fitting the Supabase Free tier

| Limit (Free tier) | One meter online all month | Notes |
|---|---|---|
| 500,000 Edge Function calls | 324,000 (one upload every 8 s) | Push, news and admin calls add a few thousand |
| 500 MB database | About 200 MB for 60 days of 8-second rows | Estimate. The SQL test suite measures the real size of a row; the figure is updated then |
| 2 million Realtime messages | One message per upload per open app | The app subscribes only while a screen is open |
| 50,000 monthly active users | A handful | |
| Pauses after 7 days without activity | A running meter keeps the project in use | When no meter is running, someone opens the app or the dashboard at least once a week |

One meter online all month fits. A second meter for a test session of a few weeks also fits. If two meters must run all month, the meters upload every 16 seconds with two 8-second rows each (same data, live view 8 seconds slower) and raw rows are kept 30 days, or the project moves to the Pro plan. The 1-second upgrade in [11-roadmap.md](11-roadmap.md) needs Pro in any case.

## 6. Security in one place

- The meter holds only its own device key. The database stores the key's SHA-256 hash, so a database read cannot recover it.
- The service key lives only inside Edge Functions. Neither the app nor the firmware has it.
- Every table has row-level security. Users see their own homes. Technicians see the homes of the jobs assigned to them. Admins see summaries, never raw readings or full addresses ([06](06-data-model.md)).
- Roles are read from `app_metadata`, which only the `admin-actions` function can change, and each change writes an audit row.
- Admins sign in with a second factor.
- During pairing, the key crosses from the technician's phone to the board over the board's own password-protected Wi-Fi without TLS. This is an accepted limit: it needs someone inside the home during the install.

## 7. The alternative: MQTT broker and Python service (Variation B)

![Variation B: MQTT and Python](diagrams/architecture-B-mqtt-python.png)

In Variation B the meter publishes to an MQTT broker (HiveMQ Cloud free tier), a Python service subscribes, runs the checks and the detection, and writes to the same Supabase tables with the service key.

| | A: Supabase only (chosen) | B: MQTT and Python |
|---|---|---|
| Path for one reading | Meter -> function -> database | Meter -> broker -> Python service -> database |
| Servers to keep awake | None | The Python service, all the time (Render's free tier sleeps after 15 minutes) |
| Single points of failure on the demo day | Supabase, with the replay fallback | Supabase, the broker and the service |
| Code already in the repository | Firmware, ingest function, migrations and app all fit | Firmware transport and ingest rewritten |
| Languages | Dart, TypeScript, SQL | Dart, Python, SQL |
| Where a future ML model fits | A separate service fed from the database | In the same Python process |

**Decision: A.** B's one advantage is a single language for future machine learning. That work is future scope, and it can sit beside A later as a separate service that reads from the database, without being on the live path.

## 8. Diagrams in this set

| Diagram | Shows |
|---|---|
| [architecture-A-supabase.png](diagrams/architecture-A-supabase.png) | The chosen architecture |
| [architecture-B-mqtt-python.png](diagrams/architecture-B-mqtt-python.png) | The alternative |
| [checks-live-and-daily.png](diagrams/checks-live-and-daily.png) | Which checks run on each upload and which run nightly |
| [step-change-detection.png](diagrams/step-change-detection.png) | A worked example of the appliance detector |

The diagrams are drawn by `diagrams/make_diagrams.py` (SVG sources in `diagrams/svg/`, PNG beside them).
