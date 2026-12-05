# Chapter 2: Project Planning and Analysis

## 2.1 Project Planning

Team member assigned: ______

### 2.1.1 Feasibility Study

**Technical feasibility.** Every part of EcoWatt uses proven, documented components. The PZEM-004T measures voltage, current, power and power factor on its own chip and reports them over a serial link [4]; the ESP32 reads it and uploads over Wi-Fi. Supabase provides the database, sign-in, row-level security, scheduled jobs and server functions in one managed service [5]. Flutter builds the Android app and the web dashboard from one code base. Much of the system already exists in the team's repository: the database schema, the tariff and bill functions, six tip rules, the upload function and the app screens. The riskiest part, recognising appliances from one whole-home sensor, uses a simple step-matching method that can be tested on a bench; a trained model is left as future work (Section 1.4).

**Operational feasibility.** The roles match how the service would run. Users only need a phone. A qualified electrician wires the meter and a technician pairs it during the same visit, so users never touch the mains side. Administrators work from a web browser. Arabic and English with right-to-left layout make the app usable by the target households.

**Economic feasibility.** One meter costs about 934 to 1,309 EGP in parts (Table 2.1). The cloud services run on free plans for the prototype (Table 2.2). The main cost is student time, which is part of the course.

**Schedule feasibility.** The work is split into six milestones between December 2026 and April 2027 (Section 2.1.3). A thin working path (meter to database to app) comes first, so that a complete, if basic, system exists by the end of January. A feature freeze on 7 March protects the testing and rehearsal time in April.

### 2.1.2 Estimated Cost

**Table 2.1 Hardware per meter (prices checked on 5 December 2026)**

| Item | Lower-cost build (EGP) | Recommended build (EGP) |
|---|---|---|
| PZEM-004T V3 100 A with split-core CT (estimate; out of stock locally) | about 500 | about 500 |
| ESP32 development board | 280 (one) | 560 (two, one spare) |
| Logic level converter | 28.50 | 28.50 |
| Capacitors | about 3 | about 3 |
| Dot board, jumpers, screw terminals | about 53 | about 53 |
| Project box | 70 (120 x 75 x 30 mm) | 165 (200 x 130 x 60 mm) |
| USB charger and cable | already owned | already owned |
| **Total** | **about 934** | **about 1,309** |

If the PZEM-004T cannot be found, the JSY-MK-163 module (850 EGP, in stock) replaces it and adds about 350 EGP. The bench board (breaker, wire, sockets) and the electrician's visit are priced locally and are not in the table.

**Table 2.2 Software and services**

| Service | Plan | Cost |
|---|---|---|
| Supabase (database, sign-in, functions, scheduled jobs) | Free | 0 |
| Firebase Cloud Messaging (push) | Free | 0 |
| GitHub (code, project board, automated tests) | Free for a public repository | 0 |
| Flutter, Deno, Docker, Arduino tools | Open source | 0 |
| Android distribution | APK installed directly | 0 |
| Future: Supabase Pro for 1-second readings | Pro | about 25 USD a month |

**Effort.** Nine students at 10 to 12 hours a week from December to April is about 2,000 student hours.

### 2.1.3 Gantt Chart

**Table 2.3 Milestones**

| Milestone | Due | Main outputs |
|---|---|---|
| M0 Setup and cleanup | 12 Dec 2026 | Project board and issues, automated tests on every change, parts ordered |
| M1 Documentation | 1 Jan 2027 | Design documents and report chapters 1-2 |
| M2 The meter works | 31 Jan 2027 | Live power, history and bill in the app from a real meter; data checks; replay |
| M3 Detection and engagement | 28 Feb 2027 | Guided setup, appliance detection, test logger, tips, points |
| M4 Governance features | 31 Mar 2027 | Complaints, technician flow, push, alerts, admin dashboard, nightly checks, forecast, tariff editor, report, news, Arabic |
| M5 Test and demo | 30 Apr 2027 | Test results, bench accuracy figures, two demo rehearsals |

**Figure 2.1 Gantt chart**

```mermaid
gantt
    dateFormat  YYYY-MM-DD
    axisFormat  %d %b
    todayMarker off
    section Setup
    Board, CI, cleanup, parts          :m0, 2026-12-06, 2026-12-12
    section Documentation
    Design docs and chapters 1-2       :m1, 2026-12-13, 2027-01-01
    section Meter works
    Database 004 and tests             :2027-01-01, 2027-01-11
    ESP32 and PZEM bench test          :2027-01-01, 2027-01-11
    Ingest split, live screen          :2027-01-12, 2027-01-18
    History, bill, replay, checks      :2027-01-19, 2027-01-31
    section Detection and engagement
    Test logger, guided setup          :2027-02-01, 2027-02-14
    Step detector, real-home session   :2027-02-15, 2027-02-21
    Tips, points, badges               :2027-02-22, 2027-02-28
    section Governance
    Freeze, Arabic                     :2027-03-01, 2027-03-07
    Complaints, technician flow        :2027-03-08, 2027-03-14
    Admin dashboard                    :2027-03-15, 2027-03-21
    Push, nightly checks, forecast, news :2027-03-22, 2027-03-31
    section Test and demo
    Test matrix and bench runs         :2027-04-01, 2027-04-10
    Fixes and results                  :2027-04-11, 2027-04-20
    Rehearsals, final documents        :2027-04-21, 2027-04-30
```

## 2.2 Analysis and Limitation of Existing System

Team member assigned: ______

A household today has three sources of information about its electricity:

| Source | What it gives | What it lacks |
|---|---|---|
| Monthly bill (postpaid meter) | The month's kWh and the amount due | Arrives after the month; no daily pattern, no appliances, no warning before a price boundary |
| Prepaid card meter | The remaining credit on the meter's display | No history on the phone, no breakdown, no projection; the display is often in a stairwell or a cabinet |
| Phone complaints (the electricity hotline 121, the local office) | A way to report outages and faults | No measured evidence attached; no status the household can follow; no link between complaints from the same area |

Imported home energy monitors exist, but they are priced for other markets, do not know the Egyptian tariff rules, and do not connect to any complaint process.

**Limitations.**
1. **Late information:** use is known only after the month ends.
2. **Hidden price jumps:** the retroactive tariff makes the 101st, 651st and 1,001st kWh very expensive, and nothing warns the household as it gets close.
3. **No detail:** one total cannot tell a family which appliance is responsible.
4. **No feedback loop:** advice, when it comes, is general and nobody measures whether it worked.
5. **Weak complaint handling:** complaints carry no data, cannot be grouped by area, and their progress is invisible to the household.

## 2.3 Need for the New System

Team member assigned: ______

Each limitation maps to something EcoWatt does:

| Limitation | What EcoWatt provides |
|---|---|
| Late information | Live power every 8 seconds and today's cost |
| Hidden price jumps | A cycle projection that names the next boundary and the days left before it is crossed, and a tip when the home is within 10% of it |
| No detail | Recognition of up to 5 taught appliances, with the unexplained remainder shown as "unknown" |
| No feedback loop | Tips that record what the user did and what the meter showed in the 7 days after; points and streaks for keeping to goals |
| Weak complaint handling | Complaints with attached voltage and outage data, assigned by an administrator, closed by a technician, with status notifications; area alerts when many homes in one area go dark |

## 2.4 Analysis of the New System

Team member assigned: ______

### 2.4.1 User Requirements

**User (home owner)**
- See how much power the home is using now and what today has cost.
- See past use by day, week and month, and where the bill is heading this cycle.
- Know which appliances are on and which use the most.
- Get advice that names an appliance and an amount of money, and see whether following it made a difference.
- Set a monthly goal and budget, and be rewarded for keeping to them.
- Report a problem with the supply or the meter and follow it to the end.
- Use the app in Arabic or English.

**Technician**
- See only the jobs assigned to them, with the data that comes with each.
- Install and pair a meter in one visit and confirm it is reporting.
- Close a job as fixed or rejected with a note.

**App administrator**
- Review, group and assign complaints.
- Send alerts to everyone in a distribution area, starting from a suggested draft when many homes go offline together.
- Keep the tariff up to date when EgyptERA changes it.
- Download a monthly report, review data problems, manage roles, news feeds and partner rewards.

### 2.4.2 System Requirements

| Part | Requirement |
|---|---|
| Meter | PZEM-004T V3 100 A (or JSY-MK-163), ESP32 board, logic level converter, 5 V 2 A USB charger, project box; home Wi-Fi with internet |
| Phone | Android phone with internet access |
| Dashboard | A current web browser |
| Cloud | A Supabase project with Postgres 15, the pg_cron and pg_net extensions, Edge Functions and Realtime; a Firebase project for push |
| Development | GitHub organisation with Actions; Docker for running the tests locally; Flutter, Deno and Arduino tools inside containers |

### 2.4.3 Domain Requirements

- **Tariff:** prices follow EgyptERA's household tariff: the month's total sets the class, blocks inside a class are priced from zero, crossing a class reprices the whole month, and the service charge depends on the band of the total [1] (Tables 2.4 and 2.5).
- **Billing cycle:** each home has its own cycle start day (1 to 28) and may start with kWh already used in the first cycle.
- **Time:** days and months follow Cairo time, including daylight-saving changes.
- **Electrical supply:** single-phase 220 V at 50 Hz. Voltage outside 180 to 260 V is treated as a fault or a supply problem.
- **Areas:** homes belong to one of the distribution areas used for alerts and complaint grouping.
- **Safety:** mains wiring is done and signed off by a qualified electrician.
- **Personal data:** readings tied to a person are personal data under Egypt's Personal Data Protection Law (Law No. 151 of 2020) [6]. Users agree to collection at sign-up; administrators see summaries only.
- **Language:** Arabic with right-to-left layout, and English.

**Table 2.4 Household tariff (EgyptERA, April 2026 page)**

| Class (month's total) | Block | Rate (piastres/kWh) | Service charge (EGP) |
|---|---|---|---|
| 0-100 kWh | 0-50 / 51-100 | 68 / 78 | 1 / 2 |
| 101-650 kWh | 0-200 / 201-350 / 351-650 | 95 / 155 / 195 | 6 / 11 / 15 |
| 651-1,000 kWh | every kWh | 210 | 25 |
| Over 1,000 kWh | every kWh | 258 | 40 |

**Table 2.5 Bills either side of each class boundary**

| Month's total | Bill (EGP) | Month's total | Bill (EGP) | Cost of the extra kWh |
|---|---|---|---|---|
| 100 kWh | 75.00 | 101 kWh | 101.95 | 26.95 |
| 650 kWh | 1,022.50 | 651 kWh | 1,392.10 | 369.60 |
| 1,000 kWh | 2,125.00 | 1,001 kWh | 2,622.58 | 497.58 |

### 2.4.4 Functional Requirements

| ID | Requirement |
|---|---|
| FR-01 | The meter reads voltage, power and power factor every second and uploads one 8-second average |
| FR-02 | Uploads are accepted only with a valid, unrevoked device key, and every row is checked |
| FR-03 | Failed rows are stored with a reason, never silently dropped |
| FR-04 | The app shows live power, today's kWh and today's cost |
| FR-05 | The app shows history by day, week and month in Cairo time |
| FR-06 | The bill follows the retroactive EgyptERA tariff, read from a tariff table |
| FR-07 | The app shows the cycle projection and a 7-day forecast |
| FR-08 | A nightly job flags gaps, offline meters, stuck or drifting sensors, impossible savings and unusual days |
| FR-09 | Users teach up to 5 appliances; the system detects when each switches on and off |
| FR-10 | Users log appliance switches for testing and export them |
| FR-11 | Tips come from six rules and record the action taken and the measured result |
| FR-12 | Users earn points, streaks, badges and levels, appear on a nickname leaderboard and redeem partner rewards |
| FR-13 | Users file complaints with up to 3 photos; administrators assign them; technicians close them |
| FR-14 | Administrators send area alerts, with a suggested draft when many homes in an area go offline |
| FR-15 | Notifications appear in the app and as push messages, with a switch per type; safety notices stay on |
| FR-16 | Technicians install and pair meters and see device status |
| FR-17 | Administrators edit the tariff, export a monthly report, assign roles, review data flags, manage news feeds and partner rewards |
| FR-18 | The app works in Arabic and English |

### 2.4.5 Non-Functional Requirements

| ID | Requirement |
|---|---|
| NFR-01 Security | Row-level security on every table; roles where users cannot change them; device keys stored only as hashes; no server key in the app or the meter |
| NFR-02 Privacy | Administrators never see raw readings or full addresses; the leaderboard shows nicknames only |
| NFR-03 Performance | Live value on screen within one upload plus 2 seconds; a month of history loads in under 2 seconds |
| NFR-04 Cost | Runs on the Supabase Free tier with one meter online all month |
| NFR-05 Reliability | The meter keeps about 2 hours of readings while Wi-Fi is down; a repeated upload never creates duplicates |
| NFR-06 Usability | The main screen can be read at a glance; the mascot shows the home's state |
| NFR-07 Maintainability | Every change goes through a reviewed pull request with passing automated tests |
| NFR-08 Safety | Mains wiring only by a qualified electrician; mains and low voltage separated in the enclosure |

## 2.5 Advantages of the New System

Team member assigned: ______

1. **Timely:** use and cost are visible within seconds instead of a month later.
2. **Tariff-aware:** the bill, the projection and the tips use the published retroactive tariff, so each warning states the money at stake.
3. **Specific:** advice names the appliance and the amount at stake.
4. **Measured:** every tip records what happened afterwards, so savings are shown, not assumed.
5. **Engaging:** points, streaks, badges, levels and partner rewards give a reason to keep going.
6. **Accountable service:** complaints carry evidence, follow a fixed path, notify the household at each step, and leave an audit trail.
7. **Low cost:** about 1,000 EGP of hardware per home and no paid cloud services for the prototype.
8. **Secure by design:** the database itself enforces who can see what.

## 2.6 Risk and Risk Management

Team member assigned: ______

| ID | Risk | Likelihood | Impact | Response |
|---|---|---|---|---|
| R1 | PZEM-004T not available in time | High | High | Ask the two stores that list it; buy the in-stock JSY-MK-163 by mid-December if there is no date |
| R2 | Electrical accident on the mains side | Low | Very high | Only a qualified electrician touches mains; closed enclosure; the team works on the USB side |
| R3 | Appliance detection below the target on some appliances | Medium | Medium | Measure and report the figure as found; limit to 5 appliances; show unexplained power as "unknown" |
| R4 | Free-tier limits exceeded | Low | Medium | One meter all month; slower uploads or shorter retention for a second meter; Pro plan as the documented upgrade |
| R5 | Network or cloud failure on demo day | Medium | High | Replay of recorded data through the same function; app demo mode; a recorded video if the supervisor accepts it |
| R6 | Schedule slip | Medium | High | Feature freeze on 7 March; SHOULD list cut from the bottom; weekly working builds |
| R7 | Team members join late or leave | Medium | Medium | Small, labelled issues on the board; pull requests reviewed by a second student so knowledge is shared |
| R8 | Tariff changes during the project | Medium | Low | The administrator adds new rows with a start date; history is never repriced |
| R9 | Personal data exposure | Low | High | Row-level security tested for every table and role; keys hashed; administrators see summaries only |

## References

[1] EgyptERA, "Household electricity tariff," April 2026 page. Available: https://egyptera.org/ar/TarrifApril2026.aspx (read 4 December 2026).

[4] Peacefair, "PZEM-004T V3.0 user manual."

[5] Supabase, "Pricing and plan limits." Available: https://supabase.com/pricing

[6] Arab Republic of Egypt, Law No. 151 of 2020 on the Protection of Personal Data.

References [2] and [3] are listed in Chapter 1.
