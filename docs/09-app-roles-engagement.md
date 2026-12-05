# App, roles and engagement

One Flutter code base builds two things: the Android app (users and technicians) and the web dashboard (admins). After sign-in the role in `app_metadata` decides which screens open. Arabic and English are both complete, with right-to-left layout in Arabic.

## 1. Screens by role

### User (Android)

| Screen | Shows and does | Use cases |
|---|---|---|
| Home | Live watts, today's kWh and cost, the mascot, appliances on now, the cycle projection card, any unusual-use banner | UC-07, UC-09, UC-10 |
| History | Day, week and month charts in Cairo time; cost by billing cycle | UC-08 |
| Forecast | Next 7 days in kWh; projected bill and the next price boundary | UC-09 |
| Appliances | Breakdown by appliance and "unknown"; guided setup for up to 5 appliances; one-tap corrections | UC-11, UC-12, UC-14 |
| Test logger | ON/OFF buttons per appliance, works offline, CSV export | UC-13 |
| Tips | Current tips with the appliance and the money at stake; "I did this" | UC-15 |
| Goals | Monthly kWh goal and EGP budget | UC-16 |
| Rewards | Points, streak and multiplier, badges, level, leaderboard, partner rewards | UC-17, UC-18, UC-19 |
| Complaints | New complaint (category, text, up to 3 photos), list and status; installation request | UC-22, UC-23 |
| Notifications | The in-app list; switches per type | UC-20, UC-21 |
| Settings | Homes, device status, language, nickname, sign out | UC-03, UC-05, UC-06, UC-35 |

### Technician (same Android app)

| Screen | Shows and does | Use cases |
|---|---|---|
| Jobs | Complaints and installation requests assigned to them | UC-25 |
| Job detail | Category, area, attached readings and flags, device status; note; close as fixed or rejected | UC-25, UC-35 |
| Install and pair | Creates the home's device key (shown once), shows the steps for the board's setup network, waits for the first reading, then closes the job | UC-33 |

### App admin (web dashboard)

| Screen | Shows and does | Use cases |
|---|---|---|
| Complaints | Queue with attached data and groups of similar complaints; assign a technician | UC-24 |
| Area alerts | Write an alert or start from a suggested draft (many homes offline in one area); approve | UC-29 |
| Tariff | Edit the tariff rows with a start date | UC-27 |
| Reports | Monthly CSV download | UC-28 |
| Roles | Make a user a technician or an admin | UC-26 |
| Data flags | Open flags by reason; mark resolved | UC-30 |
| News | Feed addresses; the filtered items | UC-31 |
| Rewards | Partner rewards and redemptions | UC-32 |

The admin never sees raw readings or full addresses. Admins sign in with a second factor.

## 2. App modes

| Mode | Data | Used for |
|---|---|---|
| Demo | Built-in sample data, no backend | Presentations without network, UI work |
| Live | Supabase | Everything else |

Each data area (`telemetry`, `complaints`, `recommendations`, `alerts`, `adminMetrics`) has a switch in `lib/core/config/data_source.dart`. A switch is turned on only when that area's repository tests pass. Today all are off.

## 3. Tips

Tips come from `generate_tips()` each night, at most one new tip per rule per home per cycle unless stated. Each tip stores the expected saving; 7 days after the user taps "I did this", `compute_tip_meter_results()` stores what the meter actually showed. That pair, promised against measured, is the project's evidence of behaviour change.

| Rule | Fires when (starting values) | Suggests |
|---|---|---|
| 1 Standby creep | Always-on load above 100 W for 20 hours a day, 3 days running | Find and switch off standby loads; target 60 W |
| 2 Tariff cliff | The cycle total is within 10% of a class or block boundary | How many kWh are left before the price jumps, and what it would cost |
| 3 Hungry appliance | One appliance uses over 40% of the home's energy and its share is rising week on week | Use it less; expected saving 6% |
| 4 Goal pace | The projection is over the monthly goal by 5% or more | Daily kWh needed to finish on goal |
| 5 Budget guard | The projected bill is over the monthly budget | Same, in EGP |
| 6 Mystery load | "Unknown" is over 15% of the home's energy | Teach the system that load in guided setup; expected saving 20% of it |

## 4. Points, streaks, badges, levels

Points go into a ledger and never go down. Every award has an idempotency key, so a job that runs twice cannot pay twice.

| Source | Points (starting values) |
|---|---|
| Guided setup, per appliance | 25 |
| Acting on a tip | 15 |
| Complaint closed as fixed (not installation requests) | 50 |
| A day under the daily goal (monthly goal / 30) | 5 x streak multiplier |
| A day under 90% of the home's 28-day average | 10 |
| A billing cycle under the monthly budget | 100 |
| A badge | The badge's own points |

Days flagged as fake saving, flat zero, offline or a power cut earn no saving or streak points. The cycle awards (the budget award, Goal Met and Baseline Ace) need readings on at least 80% of the cycle's days, so a meter that was unplugged or not yet installed cannot win them.

- **Streak:** consecutive days under the daily goal. The multiplier is 1.0 + 0.1 per streak day, capped at 2.0.
- **Badges:** First Steps (first appliance taught, 20), First Saving (first tip acted on, 30), Seven Days (7-day streak, 50), Goal Met (cycle under goal, 80), Tip Master (ten tips acted on, 100), Baseline Ace (a cycle 15% under the home's usual, 120).
- **Levels:** Bronze from 0, Silver from 200, Gold from 500, Platinum from 1,000 points.
- **Leaderboard:** points earned this month, by nickname and level. A user without a nickname does not appear.
- **Partner rewards:** offered by partners with a points cost. Redeeming checks the balance and records the spend in one step; the admin marks it fulfilled.

## 5. The mascot

The mascot shows the home's state at a glance. Five states:

| State | When |
|---|---|
| Normal | Today's use is 85% to 120% of the 7-day average |
| Doing well | Below 85% |
| Using too much | Above 120%, or an unusual-use notice is open today |
| Offline | No reading for 5 minutes |
| Reward | A streak milestone, badge or level up |

There are five drawing styles, all original artwork, chosen in settings. Two style names in the code (`headspaceModern`, `headspacePonytail`) refer to another company's brand and are renamed to `modernBold` and `modernBoldPonytail`. Reduced-motion settings are respected.

## 6. Notifications and push

Every notification is a row in `notifications`. Inserting the row fires the `send-push` function, which sends a Firebase push to each of the person's phones unless that type is switched off.

| Type | Sent to | Can be switched off |
|---|---|---|
| `complaint_status` | The user who raised it | Yes |
| `job_assigned` | The technician | Yes |
| `area_alert` (outage, maintenance, safety) | Every user in the area | No: safety notices always arrive |
| `tip` | The home owner | Yes |
| `badge`, `level_up` | The user | Yes |
| `unusual_use` | The home owner | Yes |
| `meter_problem` (offline, stuck, flat zero, drift) | The home owner | Yes |
| `alert_draft` | Admins | Yes |

The app registers its Firebase token in `push_tokens` after sign-in and removes it on sign-out. A token Firebase reports as no longer registered (the app was removed) is deleted by `send-push`. If Firebase is down, the in-app list still has every message. Only the database webhook may call `send-push`: it sends the service role key, which the function checks.

## 7. News feed

The admin lists RSS feed addresses (for example the distribution companies' and major news sites' feeds). Once a day `fetch-news` reads each feed and keeps items whose title or summary contains an outage word:

| Arabic | English |
|---|---|
| انقطاع, فصل التيار, تخفيف الأحمال, صيانة, الكهرباء | outage, power cut, blackout, load shedding, maintenance |

Items are stored once per link, with the matched words and the language, and kept 90 days. A feed that is down or not valid RSS or Atom is skipped and its error is shown next to it; the other feeds are still read. A daily Supabase Cron job calls `fetch-news` with the service role key. Only admins see the list. The feed never sends an alert on its own; the admin reads it and decides whether to write one.
