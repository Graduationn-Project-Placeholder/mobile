# Testing

Every pull request runs the automated tests in GitHub Actions, and a pull request merges only when they pass. The same tests run on a laptop in Docker containers, so nobody installs Postgres, Deno, Flutter or the Arduino tools on their own machine.

## 1. Levels and tools

| Level | Covers | Tool | Runs in |
|---|---|---|---|
| Database | Bill, tariff, views, daily checks, triggers, row-level security, retention | SQL test files with `assert` blocks, on Postgres 15 with the Supabase `auth` schema stubbed | CI job `sql`; `docker compose -f docker-compose.test.yml run sql` |
| Edge Functions | Group 1 checks, the detector, push filtering, RSS parsing, handlers with a fake database | `deno test` | CI job `deno`; `... run deno` |
| Replay runner | Time shift, uploads of 60 rows paced under the rate limit, retries | Python `unittest` | CI job `replay`; `... run replay` |
| Firmware logic | `ecowatt_core.h` | Small C++ test program built with g++ | CI job `firmware`; `... run firmware` |
| Firmware build | The sketch compiles for the ESP32 | `arduino-cli compile` | CI job `firmware` |
| App | Repositories, view models, screens, role routing, Arabic layout | `flutter test`, `flutter analyze`, `flutter build web` | CI job `flutter`; `... run flutter` |
| Bench | Real meter against a plug-in power meter; detection accuracy | Ground-truth logger, CSV, metrics script | By hand, results in the report |
| Acceptance | Each MUST use case walked through on a phone and the dashboard | Checklist | By hand before the demo |

## 2. Test matrix

Every row is an automated test unless marked "bench" or "manual".

### Database

| ID | Case | Expected |
|---|---|---|
| DB-01 | Bill at 0, 50, 51, 100, 100.5, 101, 120, 200, 201, 250, 350, 351, 650, 651, 1,000, 1,001 kWh | The values in [08](08-tariff-bill-forecast.md) section 2, to the piastre |
| DB-02 | No tariff rows in force | The bill function raises a clear error |
| DB-03 | Two overlapping bands | The bill function raises a clear error |
| DB-04 | Opening kWh in the first cycle, not in the second | Added once, then ignored |
| DB-05 | Billing cycle start day 1, 15 and 28; today before and after the start day | Correct cycle start and end in Cairo time |
| DB-06 | `replace_tariff` with valid rows | Old rows closed the day before, new rows in force, audit row written |
| DB-07 | `replace_tariff` with a gap, an overlap, a closed last block, a class not starting at 0 | Each refused; nothing changed |
| DB-08 | `replace_tariff` called by a user or a technician | Refused |
| DB-09 | Hourly rollup across Cairo midnight and across the daylight-saving changes | Each hour counted once; day totals in Cairo time |
| DB-10 | Rollup with late rows inside the last 25 hours | Hour recomputed |
| DB-11 | Retention: rows aged 59 and 61 days | 61-day rows deleted, hourly totals kept |
| DB-12 | `v_cycle_projection` with 0, 1 and 10 days of data, with and without opening kWh | Expected projection; boundary and days to boundary right |
| DB-13 | `v_next7_forecast` with 6 days, 7 days, 4 full weeks and days with under 20 hours of data | No rows / averages of the right weekdays / short days left out |
| DB-14 | `v_monthly_report` | One row per home per month; no address or raw readings |
| DB-15 | Daily check `gap` and `device_offline` | Gap of 4 minutes: nothing. Gap of 31 minutes: one flag |
| DB-16 | Daily check `house_outage` | Same gap at three homes in one area: outage flags and an admin draft; same gap in different areas: offline flags only |
| DB-17 | `clock_jump` | Rows 31 seconds ahead of receipt: flagged; 29 seconds: not |
| DB-18 | `stuck_value` | 30 minutes of identical power above 0: flagged; 29 minutes or identical zeros: not |
| DB-19 | `spike_burst` | 21 lone spikes: flagged; 20: not |
| DB-20 | `drift` | Always-on load halved for 3 days: flagged; for 2 days: not |
| DB-21 | `flat_zero` | 2 hours of 0 W: flagged; 1 h 59 min: not |
| DB-22 | `sum_exceeds_total` | 31 minutes over the margin: flagged; 29: not |
| DB-23 | `fake_saving` | 24 hours of zero with saving points: flagged and the day's points withheld |
| DB-24 | `unusual_use` | 131% of the 28-day average: notification; 129%: none; 6 days of history: none |
| DB-25 | Daily checks run twice for the same day | No duplicate flags or notifications |
| DB-26 | Complaint moves: every legal move | Allowed, audit row, notification |
| DB-27 | Complaint moves: every illegal move (leave fixed, skip in progress, technician assigning, user changing status) | Refused |
| DB-28 | Complaint fixed twice (trigger re-run) | 50 points once |
| DB-29 | Installation request fixed | No points |
| DB-30 | Fourth photo on a complaint | Refused |
| DB-31 | Area alert approved | One notification per user in that area, none outside |
| DB-32 | Each tip rule, firing and not firing at its threshold | Tip created or not |
| DB-33 | Tip acted on twice | 15 points once |
| DB-34 | Tip meter result 7 days later | kWh before and after stored |
| DB-35 | Guided setup: 5th appliance accepted, 6th refused | Limit holds |
| DB-36 | Streak, multiplier cap at 2.0, levels at 199/200 and 999/1,000 points, each badge | Values as in [09](09-app-roles-engagement.md) |
| DB-37 | Nightly saving points on a day flagged `flat_zero` | None awarded |
| DB-38 | `redeem_reward` with enough and too few points; twice for the same request | Recorded once / refused / no double spend |
| DB-39 | News items with the same link twice | Stored once |
| DB-40 | Row-level security: every table in [06](06-data-model.md) section 3, as user A, user B, technician with and without the job, admin, anonymous | Exactly the access in the matrix, nothing more |
| DB-41 | User tries to insert a device row or a redemption directly | Refused |
| DB-42 | Push tokens: a user reads or deletes another user's token | Refused |
| DB-43 | Size of 100,000 readings with indexes | Recorded; the Free-tier estimate in [03](03-architecture.md) is updated from it |

### Ingest function

| ID | Case | Expected |
|---|---|---|
| IN-01 | No key, unknown key, revoked key | 401, one `auth_invalid_key` flag, nothing stored |
| IN-02 | 60 rows | Accepted |
| IN-03 | 61 rows | 429, `rate_limit_exceeded`, nothing stored |
| IN-04 | 16th upload in a minute | 429 |
| IN-05 | Body not JSON; no `readings`; a bare object | 400 / 400 / accepted as one row |
| IN-06 | Row with a bad timestamp or a non-number | That row flagged `schema_malformed`, others stored |
| IN-07 | Rows 24 h + 1 s old and 61 s ahead; 23 h 59 min old and 59 s ahead | Flagged / accepted |
| IN-08 | Voltage 179, 180, 260, 261 | Flagged, accepted, accepted, flagged |
| IN-09 | Power -1, 0, home max, home max + 1; peak below mean | Flagged, accepted, accepted, flagged, flagged |
| IN-10 | Power factor -0.1, 0, 1, 1.1; 0.05 at 500 W; 0.05 at 5 W | Flagged, accepted, accepted, flagged, flagged, accepted |
| IN-11 | The same upload sent twice | Second answer reports duplicates; no new rows |
| IN-12 | Buffered rows from an outage, oldest first | All stored, detector runs in order |
| IN-13 | A row older than the live-status row | Stored, not run through the detector |
| IN-14 | Live status and `last_seen_at` updated; `firmware_version` saved | |
| IN-15 | Detector fails | Rows stay stored, error logged, 200 |

### Detector

| ID | Case | Expected |
|---|---|---|
| DE-01 | Kettle on and off, one appliance saved | One event with the right on and off times and energy |
| DE-02 | Switch in mid-window (jump split across two rows) | One event, full jump |
| DE-03 | Two appliances overlapping (kettle on, heater on, kettle off, heater off) | Two events, correct times |
| DE-04 | Noise under 50 W | No event |
| DE-05 | One-row spike | No event |
| DE-06 | Event shorter than `min_on_s` | Deleted |
| DE-07 | Off gap shorter than `min_off_s` | One joined event |
| DE-08 | Washing machine moving through its states | One event per state, each with its state |
| DE-09 | A jump that matches nothing | No event; unknown power rises |
| DE-10 | Two saved appliances within tolerance; reactive power decides | The closer one in reactive power |
| DE-11 | Variable appliance takes an unmatched jump in its range; ignores one out of range | |
| DE-12 | Off jump missed, total drops below the open events | Newest events closed until they fit |
| DE-13 | Gap over 5 minutes with appliances on | Events closed at the last row before the gap |
| DE-14 | Same rows fed in one batch or one by one | Same events |
| DE-15 | Replay of a recorded kettle session | One `appliance_events` row |

### Other Edge Functions

| ID | Case | Expected |
|---|---|---|
| FN-01 | `send-push`: type switched on, off, and a safety alert switched off | Sent, not sent, sent |
| FN-02 | `send-push`: two phones; one token rejected by Firebase | Both tried; the rejected token removed |
| FN-03 | `fetch-news`: Arabic and English items, matching and not matching | Only matching items kept, language recorded |
| FN-04 | `fetch-news`: one feed down, one broken XML | Others still read |
| FN-05 | `admin-actions pair_device` as the home owner, the technician with an open installation job, a technician without the job, an admin | Allowed, allowed, refused, allowed; key returned once, only the hash stored |
| FN-06 | Pairing a home that already has a meter | Old key revoked, audit row written |
| FN-07 | `assign_role` as admin and as user; an unknown role | Allowed, refused, refused; audit row |

### Firmware logic

| ID | Case | Expected |
|---|---|---|
| FW-01 | 8 good samples | Mean and peak right; time is the window start |
| FW-02 | 5 good samples; 4 good samples | Row; no row |
| FW-03 | Window alignment across a minute | Start times are multiples of 8 s |
| FW-04 | Ring of 900 rows plus one | Oldest dropped |
| FW-05 | 75 rows waiting | Upload of 60, then 15 |
| FW-06 | JSON body | Matches the contract exactly |
| FW-07 | Answers 200, 400, 401, 429, 500, no answer | Rows removed, removed, kept and stopped, kept with 30 s wait, kept with backoff 8/16/32/60 s |

### App

| ID | Case | Expected |
|---|---|---|
| AP-01 | Sign-in as user, technician and admin | Each lands on its own screens; others are blocked by the router |
| AP-02 | Each repository maps Supabase rows to models (including empty and missing fields) | |
| AP-03 | Home screen: live update, offline after 5 minutes, unusual-use banner | |
| AP-04 | Forecast with "not enough data yet" | |
| AP-05 | Mascot state for each threshold | |
| AP-06 | Complaint form: 3 photos allowed, 4th refused; installation request | |
| AP-07 | Technician install flow: key shown once, wait for first reading, close job | |
| AP-08 | Admin: tariff editor validation, CSV download, alert draft approve, news list | |
| AP-09 | Notification switches saved; safety alerts cannot be switched off | |
| AP-10 | Arabic: every screen renders right to left with no missing strings | |
| AP-11 | Web build of the admin dashboard | Builds and opens |

### Bench and acceptance (manual)

| ID | Case | Expected |
|---|---|---|
| HW-01 | Kettle and heater against the plug-in meter | Within 3% |
| HW-02 | Router off for 30 minutes | No rows lost |
| HW-03 | Power off and on | Rows restart after the clock syncs; gap recorded |
| HW-04 | Detection session: 20 switches each of kettle, heater, washing machine heating, fridge cycles | F1, MAE, SAE per appliance in the report |
| HW-05 | Wrong key on the board | Double blink; no rows stored |
| UA-01 | Every MUST use case on a phone and the dashboard | Checklist signed |

## 3. Test data

- A seed script creates three users (user, technician, admin), two homes in different areas, one meter each, five appliances and 30 days of 8-second readings generated from appliance patterns.
- Accounts and keys used in tests exist only in the test database. No real password or key is committed.
- The replay CSVs for the demo come from the bench sessions.
