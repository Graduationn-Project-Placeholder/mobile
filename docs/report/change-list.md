# Change list for report chapters 1 and 2

What changed between the team's "DRAFT OF DOCUMENTATION" (chapters 1-2) and the rewritten chapters in this folder, and why. Use it when moving the text into the Word report.

## Structure

| Draft | Rewrite | Why |
|---|---|---|
| Chapter 1 in 8 sections (introduction, definition, current system, problems, proposed system, objectives, SDLC, organisation) | 1.1 Overview, 1.2 Objectives, 1.3 Purpose, 1.4 Scope, 1.5 General Constraints | Matches the CIC report template |
| Chapter 2 in 8 sections (introduction, scope, schedule, staff, data collection, two feasibility sections, SWOT) | 2.1 Planning (feasibility, cost, Gantt), 2.2 Existing system, 2.3 Need, 2.4 Analysis (user, system, domain, functional, non-functional requirements), 2.5 Advantages, 2.6 Risks | Matches the CIC report template |
| Current system and problems in chapter 1 | Moved to 2.2 and 2.3 | Template places them in chapter 2 |
| SWOT analysis | Replaced by 2.5 Advantages and 2.6 Risks | The template asks for these; the SWOT points are covered there |
| SDLC and data-collection sections | Removed | Not in the template; the workflow is in `11-roadmap.md` if a later chapter needs it |

## Content

| Topic | Draft | Rewrite | Why |
|---|---|---|---|
| Project focus | Governance platform; appliance detection not mentioned | Monitoring, tariff-aware cost, appliance detection, tips and gamification, plus the governance features | Merges the Design Document and the draft into one system |
| Sensing | Current sensors, voltage "subject to final decisions" | PZEM-004T measures voltage, power and power factor itself | Hardware decision made |
| Machine learning | Intended prediction and anomaly models | Forecast and unusual-use check are plain SQL; a trained model is future work on anonymised, opted-in data | Feasible in the time; the report claims only what is built |
| Challenges | Automatic and administrator-created challenges | Not included; goals, streaks, badges, levels, leaderboard and partner rewards instead | Simpler; most of it is already built |
| Complaint reopening and official responses | Included | Not included; fixed is final, a repeat problem is a new complaint | Matches the Design Document's settled flow |
| Meter lifecycle for technicians | Register, assign, configure, monitor, troubleshoot | Install and pair at the visit, see device status | Smallest version that delivers the need |
| Email and push as actors | External actors | Delivery channels, not actors | Corrected modelling |
| Cost | Placeholders | Priced hardware table and free cloud plan | Prices checked 5 December 2026 |
| Schedule | Four two-month columns | Six dated milestones and a weekly Gantt chart | Plannable and trackable on GitHub |
| References [5] and [6] | General descriptions without titles | PZEM-004T manual, Supabase pricing page, Egypt's data protection law | Every reference names a real source |

## Still to fill in

- "Team member assigned" lines for each section.
- Student IDs on the cover page (only one is in the template).
- The supervisor's answers to the three open questions in `11-roadmap.md` section 6.
- The tariff's start date, once checked against EgyptERA (`08-tariff-bill-forecast.md` section 1).
