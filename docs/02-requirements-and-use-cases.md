# Requirements and use cases

## 1. Functional requirements

| ID | Requirement |
|---|---|
| FR-01 | The meter reads voltage, active power and power factor once a second and uploads one 8-second average (mean power, peak power, mean voltage, mean power factor) |
| FR-02 | The backend accepts uploads only with a valid, unrevoked device key and checks every row before storing it |
| FR-03 | Rows that fail a check are stored with a reason code and the failing value, never silently dropped |
| FR-04 | The app shows live power, today's kWh and today's cost in EGP for a selected home |
| FR-05 | The app shows usage history by day, week and month, with Cairo-time boundaries |
| FR-06 | The system prices each billing cycle under the retroactive Egyptian tariff, read from a tariff table |
| FR-07 | The app shows the projected kWh and cost for the current cycle and a 7-day forecast |
| FR-08 | A daily job flags unusual days, gaps, offline devices, stuck or drifting sensors and impossible savings |
| FR-09 | Users teach the system up to 5 appliances through guided setup; the system detects when each one switches on and off |
| FR-10 | Users log appliance on/off events for testing and export them as CSV |
| FR-11 | The system generates tips from six rules and records whether each tip was acted on and the measured result |
| FR-12 | Users earn points, streaks, badges and levels, appear on a nickname leaderboard and can redeem partner rewards |
| FR-13 | Users file complaints with up to 3 photos; admins assign them; technicians close them as fixed or rejected |
| FR-14 | Admins send area alerts; the system suggests a draft when many homes in one area go offline together |
| FR-15 | Notifications appear in the app and as push messages, with a switch per type; safety notices stay on |
| FR-16 | Technicians install and pair meters and see device status for their jobs |
| FR-17 | Admins edit tariff rows, export a monthly CSV report, assign roles, review flagged readings, manage news feeds and partner rewards |
| FR-18 | The app works in Arabic and English, with right-to-left layout for Arabic |

## 2. Non-functional requirements

| ID | Requirement |
|---|---|
| NFR-01 Security | Row-level security on every table; roles stored in `app_metadata`; device keys stored as SHA-256 hashes; no service key in the app or firmware |
| NFR-02 Privacy | Admins see summaries, never raw readings or full addresses; the leaderboard shows nicknames only |
| NFR-03 Performance | Live value on screen within one upload (8 s) plus 2 s; history query under 2 s for a month |
| NFR-04 Cost | Runs on the Supabase Free tier with one meter online all month and a second for test sessions (500 MB database, 500,000 function calls a month; see [03-architecture.md](03-architecture.md) section 5) |
| NFR-05 Reliability | The meter buffers about 2 hours of readings while Wi-Fi is down; retried uploads never create duplicates |
| NFR-06 Usability | Arabic and English; the main screen readable at a glance; mascot reflects the home's state |
| NFR-07 Maintainability | Every change through a pull request with passing automated tests |
| NFR-08 Safety | Mains wiring only by a qualified electrician; enclosure separates mains from low voltage |

## 3. Actors

| Actor | Type | Description |
|---|---|---|
| User | Person | Owns one or more homes and uses the app |
| Technician | Person | Installs meters and works assigned complaints |
| App admin | Person | Runs the system from the web dashboard; signs in with a second factor |
| ESP32 meter | Device | Uploads readings with its own key |

Supabase, Firebase, email and the database jobs are parts of the system or delivery channels. They are not actors.

## 4. Use-case catalogue

Priority follows [01-project-brief.md](01-project-brief.md). SD and AD mark the use cases that get a sequence and an activity diagram in the report.

### M1 Accounts and homes

| ID | Use case | Actor | Priority | Diagrams |
|---|---|---|---|---|
| UC-01 | Register | User | MUST | SD/AD-01 |
| UC-02 | Sign in (role decides the screens; admins use a second factor) | User, Technician, App admin | MUST | SD/AD-01 |
| UC-03 | Manage profile and privacy | User | SHOULD | |
| UC-04 | Create home (area, billing cycle start day, opening kWh) | User | MUST | SD/AD-02 |
| UC-05 | Manage home settings | User | SHOULD | |
| UC-06 | Switch language | User | SHOULD | |

### M2 Energy monitoring

| ID | Use case | Actor | Priority | Diagrams |
|---|---|---|---|---|
| UC-07 | View live power and today's cost | User | MUST | SD/AD-03 |
| UC-08 | View usage history | User | MUST | SD/AD-04 |
| UC-09 | View cycle projection and 7-day forecast | User | MUST | SD/AD-05 |
| UC-10 | Review an unusual-use notice | User | SHOULD | |

### M3 Appliance detection

| ID | Use case | Actor | Priority | Diagrams |
|---|---|---|---|---|
| UC-11 | Complete guided appliance setup | User | MUST | SD/AD-06 |
| UC-12 | View appliance breakdown | User | MUST | SD/AD-07 |
| UC-13 | Log ground-truth events and export CSV | User | MUST | |
| UC-14 | Correct an appliance estimate | User | SHOULD | |

### M4 Engagement and notifications

| ID | Use case | Actor | Priority | Diagrams |
|---|---|---|---|---|
| UC-15 | View and act on tips | User | MUST | SD/AD-08 |
| UC-16 | Set energy goal and budget | User | MUST | |
| UC-17 | View points, streak, badges and level | User | MUST | |
| UC-18 | View nickname leaderboard | User | SHOULD | |
| UC-19 | Redeem a partner reward | User | SHOULD | |
| UC-20 | View notifications | User, Technician | MUST | |
| UC-21 | Manage notification preferences | User | SHOULD | |

### M5 Complaints

| ID | Use case | Actor | Priority | Diagrams |
|---|---|---|---|---|
| UC-22 | Submit a complaint | User | SHOULD | SD/AD-09 |
| UC-23 | Track complaint status | User | SHOULD | |
| UC-24 | Review and assign a complaint | App admin | SHOULD | SD/AD-10 |
| UC-25 | Work an assigned complaint | Technician | SHOULD | SD/AD-11 |

### M6 Administration

| ID | Use case | Actor | Priority | Diagrams |
|---|---|---|---|---|
| UC-26 | Assign a technician or admin role | App admin | SHOULD | |
| UC-27 | Edit tariff | App admin | SHOULD | |
| UC-28 | Export monthly report | App admin | SHOULD | |
| UC-29 | Send area alert (with suggested draft) | App admin | SHOULD | SD/AD-12 |
| UC-30 | Review flagged readings | App admin | SHOULD | |
| UC-31 | Manage news feeds and read news | App admin | SHOULD | |
| UC-32 | Manage partner rewards | App admin | SHOULD | |

### M7 Devices

| ID | Use case | Actor | Priority | Diagrams |
|---|---|---|---|---|
| UC-33 | Install and pair a meter | Technician | MUST | SD/AD-13 |
| UC-34 | Upload readings | ESP32 meter | MUST | SD/AD-14 |
| UC-35 | Check device status | User, Technician | SHOULD | |

Totals: 35 use cases, 15 MUST and 20 SHOULD, 14 diagram pairs. By primary actor: User 22, App admin 8, Technician 2, ESP32 1, and 2 shared by several roles (UC-02, UC-35).

## 5. Use-case specifications

Every home-based use case starts with the user choosing one of their homes.

**UC-01 Register.** The person enters email and password; Supabase Auth creates the account with the user role; the app continues to home creation. An existing email is refused. Technician and admin roles are given only by an admin (UC-26).

**UC-02 Sign in.** The person enters email and password. The app reads the role from the session and opens the user screens, the technician jobs, or the admin dashboard. Admins must pass a second factor. Wrong credentials are refused. Password reset uses the Supabase recovery email.

**UC-03 Manage profile and privacy.** The user sees name, email, homes and role, sets a unique nickname, and signs out. The full address is never shown to anyone else.

**UC-04 Create home.** The user enters a home name, district (the distribution company is suggested and can be changed), billing cycle start day (1 to 28) and the kWh from the last bill. The home is saved with the user as owner. A day above 28 is refused. The user can then request a meter installation, which enters the complaint queue with the category "meter installation" (UC-22 to UC-25) and earns no points.

**UC-05 Manage home settings.** The user edits the home's name, area, billing cycle day, maximum power, monthly goal and budget, and sees the device status (UC-35).

**UC-06 Switch language.** The user picks Arabic or English. Text and layout direction change at once and the choice is remembered on the phone.

**UC-07 View live power and today's cost.** The app subscribes to the home's live-status row. It shows watts, today's kWh and today's cost from the bill function, and the mascot state. If no reading arrives for 5 minutes the screen shows "offline".

**UC-08 View usage history.** The user picks day, week or month. The app reads hourly totals (and raw rows within 60 days for finer charts). Cost follows the home's billing cycle; charts follow calendar time in Cairo.

**UC-09 View cycle projection and 7-day forecast.** The app reads the projection view (kWh so far, days left, projected kWh and EGP, the next tariff boundary) and the forecast view (expected kWh for each of the next 7 days from the same weekday over the last 4 weeks). With less than 7 days of data the forecast shows "not enough data yet".

**UC-10 Review an unusual-use notice.** The daily job compares yesterday with the home's 28-day average. Above 130% it notifies the user with the figure and the appliance that used most. The user opens the notice and can jump to the breakdown.

**UC-11 Complete guided appliance setup.** The user ticks up to 5 appliances. The app records a 40-second quiet baseline, then for each appliance asks the user to switch it on, waits for the step, and asks to switch it off. It stores the step in watts and power factor as the appliance's signature. A capture is rejected if more than one step appears or the reading is not steady before and after. Points are awarded once per appliance. Re-running replaces the old signature.

**UC-12 View appliance breakdown.** The app lists the appliances on now (from the live-status row), today's estimated kWh per appliance from detected events, and the unidentified remainder. Values are labelled as estimates.

**UC-13 Log ground-truth events and export CSV.** On the test screen the user taps ON or OFF for an appliance as they switch it. Events queue on the phone if offline and sync later. The user exports the log as CSV for accuracy scoring.

**UC-14 Correct an appliance estimate.** When the app asks "Was that the kettle?", the user confirms or picks the right appliance. The answer is stored as a label. Labels never change saved signatures.

**UC-15 View and act on tips.** The user reads the tips for the home: the appliance or load, what to do, and the expected saving in kWh and EGP. Marking a tip done awards 15 points once and starts a 7-day measurement against the 7 days before.

**UC-16 Set energy goal and budget.** The user sets a monthly kWh goal and an EGP budget for the home. Streaks count days under the goal pace; budget points come when the cycle closes under budget.

**UC-17 View points, streak, badges and level.** The rewards screen shows points (user and household), streak and multiplier (capped at 2x), level and badges. Points never go down; an outage day freezes the streak.

**UC-18 View nickname leaderboard.** Users are ranked by points under nicknames. Real names and areas are not shown.

**UC-19 Redeem a partner reward.** The user picks an active reward with enough points. The redemption is stored as pending for the admin.

**UC-20 View notifications.** The notification list shows items with unread markers; a banner appears when a new one arrives. The same items are pushed to the phone when the app is closed.

**UC-21 Manage notification preferences.** The user switches each notification type on or off. Safety notices cannot be switched off.

**UC-22 Submit a complaint.** The user picks a category (outage, voltage, flickering, billing, damaged meter, device problem, meter installation), writes a description and adds up to 3 photos. The system saves it as submitted and attaches the voltage readings and outage flags from that time.

**UC-23 Track complaint status.** The user sees each complaint's status (submitted, in progress, fixed, rejected) and is notified at every change. Fixed is final.

**UC-24 Review and assign a complaint.** The admin opens a submitted complaint with its attached data and any group of similar complaints from the same area. Assigning a technician moves it to in progress and records who confirmed it.

**UC-25 Work an assigned complaint.** The technician sees only their jobs, adds a note and closes the job as fixed or rejected. Fixed awards the user 50 points once, except for installation requests.

**UC-26 Assign a role.** The admin sets an account's role to user, technician or app admin. The change is written in the audit log.

**UC-27 Edit tariff.** The admin adds a new set of tariff rows with a start date. Old rows stay for past bills. Overlapping blocks are refused.

**UC-28 Export monthly report.** The admin picks a month and downloads a CSV per distribution area: homes, total kWh, average bill, complaints by status, flags by type. No addresses or raw readings.

**UC-29 Send area alert.** The admin writes an alert (outage, voltage, maintenance, high demand, safety) for one distribution area and sends it. When several homes in an area go offline together, the system prepares a draft for the admin to approve. Every user with a home in the area is notified.

**UC-30 Review flagged readings.** The admin lists open flags by reason and marks them resolved. Only summary fields are shown, never the raw payload.

**UC-31 Manage news feeds and read news.** The admin adds or removes RSS feed addresses. A daily job keeps items that mention outages or maintenance in Arabic or English. The admin reads the list and may write an alert; the feed never sends one by itself.

**UC-32 Manage partner rewards.** The admin adds partner rewards with a points cost, activates them, and marks redemptions as fulfilled.

**UC-33 Install and pair a meter.** The job reaches the technician as an assigned installation request. After the electrician wires the meter, the technician creates a one-time device key for that home in the app, scans the board's setup QR code, joins its setup network, enters the home Wi-Fi and the device key, confirms the first reading arrives, and closes the job as fixed. The device row stores only the key's hash.

**UC-34 Upload readings.** Every 8 seconds the meter sends its average reading with its key. The ingest function checks the key, batch size and rate, then each row's time and values; stores good rows and flags bad ones; runs appliance detection; and updates the live-status row. While Wi-Fi is down the meter keeps about 2 hours of rows in memory and sends them later. Duplicates are ignored.

**UC-35 Check device status.** The user or technician sees whether the meter is reporting, offline, or affected by an area outage, based on its last-seen time.

## 6. Old to new use-case numbers

| Old | New | Change |
|---|---|---|
| UC-01, 02, 03, 15, 04, 31 | UC-01, 02, 03, 06, 04, 05 | Renumbered |
| UC-07, 08 | UC-07, 08 | Same |
| UC-10, 12, 13, 14 | UC-11, 12, 13, 14 | Setup now records step signatures |
| UC-09, 33 | UC-20, 21 | Push added |
| UC-37, 16, 17, 18 | UC-15, 16, 17, 18 | Same |
| UC-25, 23, 24 | UC-29 | Merged: one alert use case with a suggested draft |
| UC-19, 20, 21, 22 | UC-22, 23, 24, 25 | Same flow |
| UC-27, 29 | UC-26, 30 | Same |
| UC-30 (inference server health) | Removed | No inference server |
| UC-05 (user pairs device) | UC-33 | Technician pairs at install |
| UC-06, 28 | UC-34, 35 | 8-second rows; technician can check status |
| New | UC-09, 10, 19, 27, 28, 31, 32 | Forecast, unusual use, rewards redemption, tariff, report, news, partner rewards |
