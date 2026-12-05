# Chapter 1: Introduction

*EcoWatt: Smart Energy Monitoring and Tiered Tariff Governance Platform. Canadian International College, Department of Business Information Technology, BTEC Final Year Project, academic year 2026/2027. Supervised by Dr. Marwa Gahreeb, with Teaching Assistant Heba Fathy Kotb.*

*Section owners follow the report template; the team fills in each "Team member assigned" line.*

## 1.1 Overview

Team member assigned: ______

Most Egyptian households learn how much electricity they used once a month, from the bill or the balance on a prepaid meter, after the money has been spent. The bill gives one number. It does not say which appliances caused it, whether this month was unusual, or how close the home is to a price boundary.

Those boundaries matter. The household tariff published by the Egyptian Electric Utility and Consumer Protection Regulatory Agency (EgyptERA) is tiered and retroactive: the month's total decides the price class, and moving into a higher class reprices every kWh of the month [1]. Under the current rates, a home that uses 651 kWh instead of 650 pays about 370 EGP more for that single kWh (Chapter 2, Table 2.5). A family can cross that line without knowing it.

Complaints about outages, low voltage or faulty meters usually go through phone calls or paper forms. They carry no measured evidence, and the household rarely sees what happened to them.

Studies of household energy feedback report that timely feedback tied to measured use can help households reduce consumption [2], [3].

EcoWatt is a response to these three gaps. A small meter in the home, a PZEM-004T energy module read by an ESP32 microcontroller, measures the whole home and uploads an 8-second average reading to a Supabase cloud backend. A Flutter app turns those readings into:

- live power, today's use and today's cost in Egyptian pounds under the published EgyptERA tariff;
- history, a projection for the current billing cycle and a forecast for the next 7 days;
- the appliances that are on, recognised from the jumps they cause in the total;
- tips that name the appliance and the money at stake, with points, streaks, badges and levels for acting on them;
- a complaint channel that attaches the measured voltage and outage data, handled by an administrator and a field technician.

The information flow is: measure, upload, check, store, analyse, advise, then measure again to see whether the advice worked.

## 1.2 Objectives

Team member assigned: ______

1. **Measure:** build a meter node that reports a home's power, voltage and power factor to the cloud every 8 seconds, within 3% of a reference plug-in power meter on a kettle and a heater.
2. **Show:** display live power within one upload plus 2 seconds, and history by day, week and month in Cairo time.
3. **Price correctly:** calculate each home's bill under the retroactive EgyptERA tariff and its own billing cycle, matching hand calculations at every class and block boundary.
4. **Look ahead:** project the current cycle's kWh and cost, warn before a price boundary, and forecast the next 7 days from the home's own history.
5. **Recognise appliances:** detect when up to 5 taught appliances switch on and off, with an F1 score of 0.8 or more for a kettle, a heater and a washing machine's heating phase on the test bench.
6. **Change behaviour, and measure it:** give tips tied to measured use, record whether the user acted, and store the kWh measured in the 7 days after. Support this with points, streaks, badges, levels, a nickname leaderboard and partner rewards.
7. **Handle complaints and alerts:** provide a complaint workflow across users, administrators and technicians, area alerts with push notifications, and technician installation of meters.
8. **Protect data:** enforce row-level security so that no user can read another home's data, and keep device keys and roles out of users' reach.

## 1.3 Purpose

Team member assigned: ______

EcoWatt's purpose is to help households use less electricity and pay less for it, by making use visible and specific at the moment it happens. The tiered, retroactive tariff gives that a direct money value: knowing that the home is 20 kWh from the next class is worth acting on.

A second purpose is better service. When a complaint arrives with the voltage readings and outage records from the time it describes, an administrator can judge it faster and a technician arrives knowing what to look for.

The project also has a learning purpose for the team: to design, build and test a complete system across hardware, firmware, cloud, database, mobile and web, under real limits of budget, time and safety.

## 1.4 Scope

Team member assigned: ______

**Users of the system.**

| Role | Uses | Main tasks |
|---|---|---|
| User (home owner) | Android app | Views live use, cost, forecast and appliances; sets goals; acts on tips; earns points; files complaints |
| Technician | Android app (technician screens) | Installs and pairs meters; works assigned complaints; checks device status |
| App administrator | Web dashboard | Assigns complaints; sends area alerts; edits the tariff; exports monthly reports; manages roles, news feeds and partner rewards |
| ESP32 meter | Device | Uploads readings with its own key |

**In scope.** The meter node; the Supabase backend (database, authentication, Edge Functions, scheduled jobs); the Android app for users and technicians; the web dashboard for administrators, built from the same Flutter code; Arabic and English with right-to-left layout; in-app and push notifications; an administrator news feed of outage reports; automated tests and a recorded-data replay for demonstrations.

**Out of scope.** Switching appliances on or off; issuing official bills or replacing the utility; iPhone builds; homes shared by several accounts; over-the-air firmware updates; any accuracy claim that the tests have not measured.

**Priorities.**

| Priority | Features |
|---|---|
| MUST | Meter to database to app; checks on every upload; live power, cost and history; cycle projection and 7-day forecast; sign-in with roles; home creation; technician installation and pairing; guided appliance setup; appliance breakdown; ground-truth logger with accuracy figures; tips; points and streaks; in-app notifications; documentation, test results and a replay demo |
| SHOULD (cut from the bottom if time runs out) | Arabic and English; complaints and the technician flow; push notifications; area alerts; administrator dashboard; nightly data checks and unusual-use notices; tariff editor and monthly report; badges, levels, leaderboard and partner rewards; news feed |
| FUTURE (documented, not built) | 1-second readings on a paid cloud plan; a detection model trained on anonymised, opted-in user data; iPhone and web apps for users; NFC pairing; over-the-air updates |

## 1.5 General Constraints

Team member assigned: ______

| Constraint | Effect on the design |
|---|---|
| **Budget:** about 1,000 EGP of hardware per meter; no paid cloud plan | One PZEM-004T and one ESP32 per home, powered by a USB charger; the Supabase Free tier, which sets the 8-second reading interval and the 60-day raw-data retention |
| **Time:** documentation due around 1 January 2027; prototype by 30 April 2027; 10 to 12 hours a week per student | A thin working path first, a feature freeze on 7 March, and a ranked SHOULD list that can be cut from the bottom |
| **Safety:** mains electricity at 220 V | A qualified electrician installs and signs off the mains side; the team works only on the USB-powered side; the enclosure separates the two |
| **Measurement:** one sensor for the whole home | Loads under about 20 W cannot be separated; appliances switching within the same 8 seconds appear as one jump |
| **Hardware supply:** the PZEM-004T 100 A was out of stock at the Egyptian stores checked in December 2026 | A JSY-MK-163 module is the in-stock alternative with the same connection |
| **Privacy:** readings reveal daily routines | Row-level security on every table; administrators see summaries only; the leaderboard shows nicknames |
| **Course:** BTEC Business IT, nine students | Plain, testable designs over research-grade methods; every part small enough for the student who builds it to explain |

## References

[1] EgyptERA, "Household electricity tariff," April 2026 page. Available: https://egyptera.org/ar/TarrifApril2026.aspx (read 4 December 2026).

[2] International Energy Agency, "The potential of behavioural interventions for optimising energy use at home," 2021. Available: https://www.iea.org/articles/the-potential-of-behavioural-interventions-for-optimising-energy-use-at-home

[3] U.S. Department of Energy, "Reducing Residential Plug-Load Energy Use Through Nonintrusive Submetering and Personalized Feedback," 2017.
