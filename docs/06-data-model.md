# Data model

The database is Supabase Postgres 15. Migrations live in `supabase/migrations/` and run in order: `001_schema.sql` (core tables), `002_policies.sql` (the remaining policies), `003_app_alignment.sql` (app features: tips, gamification, alerts, complaints extras), `004_simplify.sql` (this design: 8-second rows, step detection, daily checks, push, news). This file describes the state after 004.

Users are Supabase `auth.users`. There is no separate profile table. The role (`user`, `technician`, `app_admin`) is stored in `app_metadata` and read by policies through `auth.jwt()`.

## 1. Tables by area

### Homes and meters

| Table | Holds | Key columns |
|---|---|---|
| `homes` | One row per home; one owner each | `owner_id`, `name`, `address_line` (owner only), `distribution_area` (one of 9 areas), `max_power_w` (default 15,000), `billing_cycle_start_day` (1-28), `opening_kwh`, `opening_kwh_recorded_at`, `monthly_goal_kwh`, `monthly_budget_egp` |
| `devices` | One active meter per home; old rows stay as history | `home_id`, `device_token` (SHA-256 hash of the key), `firmware_version`, `last_seen_at`, `revoked_at` |
| `push_tokens` (new) | Firebase tokens for each phone a person signs in on | `user_id`, `token`, `platform`, `updated_at` |

### Readings and live status

| Table | Holds | Key columns |
|---|---|---|
| `readings` | One row per meter per 8 seconds, kept 60 days | `device_id`, `home_id`, `recorded_at` (unique per device), `active_power_w`, `max_power_w` (new), `voltage_v`, `power_factor`, `reactive_power_var` |
| `device_live_status` | One row per meter: the latest reading and the appliances on now. The only table on Realtime | `device_id`, `last_recorded_at`, `active_power_w`, `voltage_v`, `power_factor`, `final_state` (appliances on now), `unknown_power_w` (new), `level_w` (new: the detector's last stable power level) |
| `hourly_summaries` | kWh per meter per hour, kept for good | `device_id`, `hour_start`, `energy_kwh` |
| `flagged_readings` | Every failed check, with reason, value and limit | `group_no` (1-4), `reason_code`, `reason_detail`, `raw_payload`, `is_resolved` |
| `device_rate_limits` | Upload count per meter per minute | `device_id`, `minute_start`, `request_count` |
| `event_windows` | Copies of the raw rows around each appliance switch, kept past the 60 days for future model training | `device_id`, `recorded_at`, power columns |

### Appliances

| Table | Holds | Key columns |
|---|---|---|
| `appliances` | Up to 5 per meter, taught in guided setup | `name`, `kind` (single, multi-state, variable), `min_power_w`, `max_power_w`, and new: `on_threshold_w`, `min_on_s`, `min_off_s` |
| `appliance_states` | The measured step for each state (a washing machine has several) | `appliance_id`, `calibration_id`, `state_label`, `active_power_w`, `power_factor`, `superseded_at` |
| `appliance_events` (new) | One row each time an appliance switches on, closed when it switches off | `appliance_id`, `state_id`, `device_id`, `on_at`, `off_at`, `avg_power_w`, `energy_kwh` |
| `labels` | One-tap corrections by the user | `appliance_id`, `labelled_at`, `is_on` |
| `ground_truth_events` | ON/OFF taps from the test logger, used to measure accuracy | `appliance_id`, `action`, `client_timestamp` |

### Bill

| Table or function | Holds |
|---|---|
| `tariff_brackets` | Tariff rows: class range, block range, rate in piastres per kWh, service charge, `effective_from`, `effective_to`. Admins edit them |
| `price_kwh_egp(kwh, at)` | The cost of a cycle's kWh under the retroactive tariff in force at that time |
| `calculate_home_cycle_bill_egp(home, at)` | The bill for the cycle that contains `at` |
| `v_cycle_projection` (new view) | kWh so far, days left, projected kWh and EGP, the next price boundary |
| `v_next7_forecast` (new view) | Expected kWh for each of the next 7 days |
| `v_monthly_report` (new view) | One row per home per month for the admin's CSV export |

Details and worked examples are in [08-tariff-bill-forecast.md](08-tariff-bill-forecast.md).

### Engagement

| Table | Holds |
|---|---|
| `tips` | Each tip shown: rule, appliance, suggested action, expected saving, whether the user acted, and the kWh measured in the 7 days after |
| `points` | The points ledger. One row per award; points never go down. Idempotency keys stop double awards |
| `user_gamification` | Per user: nickname, streak, longest streak, multiplier, level, total points (a cache of the ledger) |
| `badge_catalogue`, `user_badges` | Badges and who has them |
| `levels` | Level names and point thresholds |
| `partner_rewards`, `reward_redemptions` | Rewards offered by partners and the user's redemptions |
| `v_leaderboard` (new view) | This month's points by nickname and level; users without a nickname are left out |

### Complaints, alerts and notifications

| Table | Holds |
|---|---|
| `complaints` | Category (outage, voltage, flickering, billing, damaged meter, device problem, meter installation), description, up to 3 photos, status, assigned technician, technician note, attached readings |
| `complaint_groups` | Complaints of the same category from one area in one time window, for the admin |
| `area_alerts` | Alerts for one distribution area: draft or approved, written by an admin, optionally from a suggested draft |
| `notifications` | The in-app list, one row per person per message |
| `notification_preferences` | One switch per person per notification type |
| `news_feeds` (new) | RSS addresses the admin added |
| `news_items` (new) | Items kept from those feeds: title, link (unique), published time, matched keywords, language |
| `audit_log` | Who changed what: roles, complaint moves, alert approvals, tariff edits, pairings |

## 2. Relationships

The relationships are split into two diagrams so each stays readable. `USERS` and `HOMES` appear in both.

**Metering and appliance detection**

```mermaid
erDiagram
    direction LR
    USERS ||--o{ HOMES : owns
    HOMES ||--o{ DEVICES : "has (one active)"
    DEVICES ||--o{ APPLIANCES : "taught on"
    DEVICES ||--o{ READINGS : sends
    DEVICES ||--|| DEVICE_LIVE_STATUS : "latest state"
    DEVICES ||--o{ HOURLY_SUMMARIES : "rolled up into"
    DEVICES ||--o{ FLAGGED_READINGS : "flagged in"
    APPLIANCES ||--o{ APPLIANCE_STATES : "measured as"
    APPLIANCES ||--o{ APPLIANCE_EVENTS : "switches in"
    APPLIANCES ||--o{ LABELS : "corrected by"
    APPLIANCES ||--o{ GROUND_TRUTH_EVENTS : "logged by"
```

**Service and engagement**

```mermaid
erDiagram
    direction LR
    USERS ||--o{ HOMES : owns
    USERS ||--o{ PUSH_TOKENS : has
    USERS ||--o{ NOTIFICATIONS : receives
    USERS ||--o{ POINTS : earns
    USERS ||--|| USER_GAMIFICATION : has
    HOMES ||--o{ COMPLAINTS : raises
    HOMES ||--o{ TIPS : gets
    COMPLAINTS }o--o| COMPLAINT_GROUPS : "grouped in"
    COMPLAINTS ||--o| POINTS : "fixed awards"
    TIPS ||--o| POINTS : "acted on awards"
    PARTNER_REWARDS ||--o{ REWARD_REDEMPTIONS : "redeemed as"
    NEWS_FEEDS ||--o{ NEWS_ITEMS : yields
```

## 3. Who can see and change what (row-level security)

Every table has row-level security switched on. Edge Functions and scheduled jobs use the service role, which bypasses it; the app and the dashboard never have that key.

| Table | User | Technician | App admin |
|---|---|---|---|
| `homes` | Own homes: read and write | Homes of assigned jobs: read | Summary view without addresses |
| `devices` | Own: read | Homes of assigned jobs: read | Read |
| `push_tokens`, `notification_preferences` | Own rows | Own rows | Own rows |
| `readings`, `appliance_events`, `event_windows` | Own homes: read | No | No |
| `device_live_status` | Own homes: read | Homes of assigned jobs: read | Status summary view |
| `hourly_summaries` | Own homes: read | No | Read |
| `appliances`, `appliance_states` | Own: read; written through the guided-setup function | No | No |
| `labels`, `ground_truth_events` | Own homes: read and write | No | No |
| `flagged_readings` | Own homes: read | No | Summary view; mark resolved |
| `complaints` | Own: read and create | Assigned: read, add note, close | Read and assign |
| `complaint_groups` | No | Assigned: read | Read and write |
| `tips` | Own: read; acted-on through a function | No | No |
| `points`, `user_badges` | Own: read | Own: read | No |
| `user_gamification` | Own: read; nickname | Own | No |
| `badge_catalogue`, `levels`, `partner_rewards` | Read | Read | Read and write |
| `reward_redemptions` | Own: read; redeem through a function | Own | Read; mark fulfilled |
| `area_alerts` | Approved alerts for own areas: read | Same | Read and write |
| `notifications` | Own: read, mark read | Own | Own |
| `news_feeds`, `news_items` | No | No | Read and write |
| `tariff_brackets` | Read | Read | Read and write |
| `audit_log` | No | No | Read |
| `device_rate_limits` | No | No | No |

Four direct-write gaps from migrations 001 and 003 are closed in 004:
- `devices_owner_all` let a user insert a device row with any key hash. Devices are now created only by the pairing function.
- `reward_redemptions_self_all` let a user insert a redemption without spending points. Redemptions now go through `redeem_reward()`, which checks and records the points in one transaction.
- Views run as their owner, past row-level security, and Postgres makes a single-table view writable. Any signed-in user could insert a home for someone else through `admin_homes_overview`. Clients now only read views.
- The default grants gave every client `TRUNCATE`, which skips row-level security. It is revoked, with `TRIGGER` and `REFERENCES`.

## 4. Writes that happen in the database

| Trigger or function | When | Does |
|---|---|---|
| `guard_complaint_insert`, `handle_complaint_transition` | Complaint created or moved | Enforces submitted -> in progress -> fixed or rejected, nothing leaves fixed; writes the audit row and the user's notification; awards 50 points once on fixed (not for installation requests) |
| `attach_complaint_context` | Complaint created | Attaches voltage readings and outage flags from that time |
| `handle_area_alert_approval` | Alert approved, or written as approved in one step | One notification per user in that area, approver and audit row recorded |
| `save_calibrated_appliance_with_points` | Guided setup saved | Appliance and states in one transaction, setup points once, limit of 5 appliances per meter |
| `award_tip_points` | User marks a tip as done | Points once per tip |
| `recompute_user_gamification`, `check_user_badges` | Nightly and on new points | Streak, multiplier, level, badges; skips days flagged as fake saving |
| `redeem_reward` (new) | User redeems | Checks the balance, records the redemption |
| `run_daily_checks` (new) | Nightly | Groups 2-4 and unusual use ([07](07-ingest-checks-detection.md)) |
| `capture_event_windows` | Nightly | Copies the rows 2 minutes either side of each appliance switch |
| `rollup_hourly_summaries_25h`, `cleanup_old_readings` | Hourly, nightly | Hourly kWh, 60-day retention |

## 5. What migration 004 changes

| Change | Why |
|---|---|
| `readings.max_power_w`; extra index on `(device_id, recorded_at)` dropped (the unique constraint already covers it) | 8-second rows; smaller table |
| `appliance_events` added; `disaggregation_results`, `arbitrate_disaggregation` and `baseline_history` dropped | Step-change detection replaces the combination solver and its two layers |
| `appliances` gain `on_threshold_w`, `min_on_s`, `min_off_s`; the 8-appliance and 4-state triggers become one 5-appliance check | Detection parameters from goruck/nilm; a simpler limit |
| `device_live_status.final_state` holds the appliances on now; `unknown_power_w` and `level_w` added | The live screen shows named appliances and the unexplained remainder as "unknown"; the detector carries its last stable level from one upload to the next |
| `appliance_energy_kwh`, `unattributed_share`, `capture_event_windows` read `appliance_events` | Tip rules 3 and 6 and the training copies keep working |
| Retention 60 days; rollup integrates 8-second rows | Free tier |
| `run_daily_checks()` and the new flag codes for Groups 2-4 | Nightly checks |
| `v_cycle_projection`, `v_next7_forecast`, `v_monthly_report` | Forecast and report |
| `push_tokens`, `news_feeds`, `news_items` | Push and news |
| Complaint category `meter_installation`; pairing allowed for the technician assigned to that home | Technician installs and pairs |
| Tariff write policy logs to `audit_log`; seed date corrected once checked | Admin tariff editor |
| `devices` and `reward_redemptions` direct writes removed; `redeem_reward()` added | Close two write gaps |
| Nightly awards for the `streak`, `baseline_saving` and `budget_goal` point sources, which existed with no code; `v_leaderboard` | Points rules in [09](09-app-roles-engagement.md) section 4 |
| pg_cron schedules switched on | The jobs in [03](03-architecture.md) section 3 |

## 6. Sizes and retention

| Data | Kept | Size estimate for one meter |
|---|---|---|
| `readings` | 60 days | About 650,000 rows per meter, about 175 MB with indexes (283 bytes a row, measured by SQL test DB-43) |
| `hourly_summaries` | For good | About 8,800 rows a year |
| `event_windows` | For good | About 30 rows per switch; a few MB a month |
| `news_items` | 90 days | Small |
| `flagged_readings`, `notifications`, `audit_log` | For good | Small |
