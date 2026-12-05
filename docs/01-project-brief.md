# Project brief

## The problem

Egyptian households see their electricity use once a month, on the bill, after the money is spent. The residential tariff is tiered and retroactive: when a month passes 650 kWh, and again at 1,000 kWh, every kWh of that month is repriced at a higher rate. A family can cross a boundary without knowing it and pay much more for the same use. Complaints about outages, voltage and meters go through phone calls or paper, with no link to measured data.

## What EcoWatt does

EcoWatt measures a home's electricity live and turns it into decisions the household can act on.

- **See it:** live watts, today's kWh and cost in EGP under the tiered tariff, history by day, week and month.
- **Understand it:** which appliances are on, how this billing cycle is heading, the next 7 days, and a notice when a day is unusual for this home.
- **Act on it:** tips that name the appliance and the money at stake, goals and budgets, points and streaks for keeping to them.
- **Report it:** complaints with measured voltage and outage data attached, handled by an admin and a field technician, and area alerts for outages and maintenance.

The aim is behaviour change: homes that use less energy. Tips and gamification are the mechanism. Monitoring and detection supply the data.

## Who uses it

| Role | Uses | Main tasks |
|---|---|---|
| User (home owner) | Android app | Sees live use, cost, forecast and appliances; sets goals; acts on tips; files complaints; earns points |
| Technician | Android app (technician view) | Installs and pairs meters; works assigned complaints; checks device status |
| App admin | Web dashboard (same Flutter code) | Reviews and assigns complaints; sends area alerts; edits the tariff; exports reports; manages roles, news feeds and partner rewards |
| ESP32 meter | Device | Sends an 8-second average reading with its own key |

Each home has one owner. A user can own several homes.

## Goals

1. A working meter path: PZEM-004T and ESP32 send readings to Supabase, and the app shows live power, cost and history.
2. A correct bill under the retroactive Egyptian tariff, using each home's own billing cycle.
3. Appliance detection for up to 5 appliances per home, with measured accuracy (F1 and mean absolute error).
4. Behaviour change that can be measured: every tip records whether the user acted and what the meter showed in the 7 days after.
5. A complaint and alert workflow across three roles, protected by row-level security.
6. A documented, tested system the team can explain part by part.

## Scope

**In scope:** the meter node, the Supabase backend, the Android app for users and technicians, the web dashboard for admins, Arabic and English, push and in-app notifications, the news feed, and the test suite.

**Out of scope:** switching appliances on or off, issuing official bills, replacing the utility, iPhone builds, shared homes with several members, over-the-air firmware updates, and any claim of accuracy that the tests have not measured.

## Constraints

- Budget: hardware under about 1,000 EGP per meter where possible; cloud on the Supabase Free tier.
- Time: documentation due around 1 January 2027; working prototype by the end of April 2027; 10 to 12 hours a week per person.
- Safety: mains wiring and the current transformer are installed and signed off by a qualified electrician. The team works only on the low-voltage side.
- Measurement: loads under about 20 W cannot be separated with a 100 A current transformer.

## Priorities

**MUST** (the project fails without these): meter to database to app; Group 1 data checks; live power, cost and history; cycle projection and 7-day forecast; login with roles; home creation; technician install and pairing; guided appliance setup; appliance breakdown; ground-truth logger with accuracy numbers; tips; points and streaks; in-app notifications; documentation, test results and a replay demo.

**SHOULD** (built in this order, cut from the bottom if time runs out): Arabic and English; complaints and the technician flow; push notifications; area alerts; the admin dashboard; daily checks (Groups 2-4 and unusual use); tariff editor and monthly report; badges, levels, leaderboard and partner rewards; news feed.

**FUTURE** (documented, not built): 1-second sampling on a paid plan for faster events; a model trained on anonymised, opted-in user data; iPhone and web app for users; NFC pairing; over-the-air updates.

## Success measures

| Measure | Target |
|---|---|
| Live update delay | New reading on screen within one upload (8 s) plus 2 s |
| Bill accuracy | Matches the hand-calculated tariff at every class and block boundary |
| Hardware accuracy | Within 3% of a reference plug-in meter on a kettle and a heater |
| Detection | F1 of 0.8 or more for kettle, heater and washing machine heating on the bench; the fridge's lower figure reported as measured |
| Behaviour | Count of tips acted on and the measured kWh change in the 7 days after, per home |
| Security | Every row-level security test passes; no user can read another home's data |
