# After-review of the EcoWatt material

Reviewed on 5 December 2026. Sources: the Design Document (15 sections, 3-4 December), the Database Engineering Handoff, the IoT Telemetry Contract, the App Changes note of 4 December, the mascot spec, the CIC report template, the team's draft of Chapters 1 and 2, the Section 3.2 use-case catalogue, the archived audit and earlier versions, the `mobile` repository, and the open-source project goruck/nilm.

## 1. What the review found

1. **Two projects on paper:** the Design Document describes a meter that names the appliances that are on, with tips and gamification. The team's draft Chapters 1 and 2 describe a governance platform with a 7-day forecast, anomaly detection, challenges, technician meter management, reports and complaint reopening. Neither document mentions the other's main feature.
2. **The design was heavier than the course needs.** The program is Business IT under BTEC. The report template asks for analysis and design: ERD, use cases, sequence and activity diagrams, architecture and pseudocode. The Design Document had grown to 29 tables, 31 use cases, a solver searching up to 65,536 appliance combinations, a neural network on a separate server, four live validation groups and a paid database plan.
3. **The code is ahead of the documents in some places and behind in others.** The repository has the schema, the bill function, six tip rules, the ingest function and an animated mascot. Every live-data switch in the app is still off, guided setup is simulated, and nothing has run on hardware.
4. **The repository has no process.** Thirteen commits went straight to `main`. Development happened in zip files that overwrote the repository. There are no issues, pull requests, labels, milestones or automated tests.

## 2. Decisions

The merged project keeps the core of both documents. Each feature uses the smallest build that still delivers it.

| Area | Before | After |
|---|---|---|
| Scope | Two conflicting baselines | One system: shared core, appliance detection, tips, full gamification, complaints, forecast, unusual-use flag, admin tariff and report screens, technician install and pairing |
| Readings | 1 per second, kept 30 days, Supabase Pro (25 USD a month) | One 8-second average per upload, kept 60 days, Supabase Free |
| Appliance detection | Combinatorial solver (up to 65,536 combinations) plus a CNN second opinion on a Python server | Step-change matching against saved signatures, at most 5 appliances, inside the ingest function |
| Machine learning | CNN pre-trained on public data, fine-tuned on recordings, served live | Future work: a model trained on anonymised, opted-in user data after release |
| Forecast | Not in the Design Document; ML forecast in the team draft | SQL projection of the billing cycle plus a same-weekday average for the next 7 days |
| Anomaly | Validation layer only (Design Document); ML anomaly view (team draft) | Daily check: today against the home's own 28-day average |
| Data checks | Four groups, all planned live | Group 1 live in ingest; Groups 2, 3 and 4 in one daily job |
| Offline buffer | Wear-levelled flash ring with boot-counter timestamp rebuild | Memory buffer of about 2 hours. A power cut also switches off the house, so there is nothing to record during it |
| Pairing | The user pairs a device wired to 220 V | The technician who installs the meter pairs it |
| Admin | Flutter Web dashboard | Same, built from the same code |
| Notifications | In-app list; push later | In-app list and push for every type, with per-type switches |
| News feed | Bottom of the queue | Built now: admin-listed RSS feeds, filtered by outage words in Arabic and English, never sends alerts by itself |
| Complaints | Four states, fixed is final (Design Document); reopen (team draft) | Four states, fixed is final. A repeat problem is a new complaint |
| Process | Zip files, direct pushes | GitHub Project board, issues, milestones, pull requests, automated tests |

## 3. Removed

| Item | Where | Why |
|---|---|---|
| `.github/skills/` (548 files) and `.mcp.json` | Repository | Developer tool files unrelated to EcoWatt |
| `ampy-lamp-bloom-patch.md` | Repository root | Patch notes already applied to `mascot_view.dart` |
| `docs/legacy/*.sql` | Repository | Superseded migrations marked "do not run" |
| Generated `lib/l10n/app_localizations*.dart` | Repository | Built by `flutter gen-l10n`; should not be committed |
| Demo admin email and password in `app_config.dart` and README | Repository | Credentials in a public repository; move to build-time settings |
| `ml_service/train_pipeline.py` | Repository | Runs on random tensors only; machine learning is future work |
| Layer 2 CNN, Python inference server, Render hosting, the pg_cron call that kept it awake | Design | Replaced by future work (see section 2) |
| `disaggregation_results` and its arbitration trigger | Database | Replaced by `appliance_events` |
| `baseline_history` | Database | Only the combination solver used it; step-change detection works from the jumps between rows |
| The 8-appliance and 4-state limit triggers | Database | Replaced by a 5-appliance limit |
| Flash ring buffer and boot counter | Firmware | Replaced by a memory buffer |
| Seven-module team-draft extras: challenges, meter assignment tables, report builder, complaint reopen, official response | Team draft | Out of the merged scope; reports became one monthly CSV |

These removals sit in a draft pull request with one commit per item, so the team can review each one before it is merged.

## 4. Redundant or overlapping

| Overlap | Resolution |
|---|---|
| Two identical Use Case documents (one marked backup) | Keep one; the backup stays in the Drive archive |
| Archived Phase E, E2 and F copies | Stay in the Drive archive only |
| Design Document and Database Handoff repeat the same tables | The data model lives in [06-data-model.md](06-data-model.md) only |
| `labels` and `ground_truth_events` both record what was on | Both stay, with separate jobs: labels are user corrections, ground truth is the test logger |
| `complaints.points_awarded` and the matching `points` row | The points ledger is the record; the column is a display copy |
| `user_gamification.total_points` and the sum of `points` | The ledger is the record; the total is a cache refreshed by trigger |
| "Signatures" in the prose and `appliance_states` in the schema | Same thing. The documents now say `appliance_states` |

## 5. Replaced

| Old | New | Reason |
|---|---|---|
| Solver over every on/off combination | Step-change matching | Easy to explain, test and debug; fits 5 appliances |
| 1 Hz storage | 8-second averages | Fits the Free tier; same sample period as the REFIT dataset that most NILM research uses |
| Live Groups 2-4 | One daily job | Same checks, one schedule, shared with the unusual-use flag |
| User pairing | Technician pairing at install | The meter needs an electrician anyway; users never touch the 220 V side |
| Drive zip releases | Pull requests with automated tests | History, review and a working main branch |

## 6. Kept, because it is the project's strength

- The retroactive Egyptian tariff, priced by a database function from cumulative kWh in each home's own billing cycle.
- The ingest function with device tokens stored as SHA-256 hashes and the Group 1 checks.
- The single live-status row per device for Realtime, which keeps the app smooth and the message count low.
- Guided appliance setup and the ground-truth logger, which make accuracy measurable.
- Tips that record what the user did and what the meter showed afterwards. This is the project's evidence of behaviour change.
- Arabic and English with right-to-left layout.
- Day and month boundaries in Cairo time.
- Roles stored where users cannot change them (`app_metadata`) and enforced by row-level security.

## 7. Contradictions resolved

| Contradiction | Resolution |
|---|---|
| Complaint reopen (team draft) against "fixed is final" (Design Document) | Fixed is final |
| Email and push as actors (audit) | They are delivery channels, not actors |
| "Current-only sensing" (team draft) | The PZEM measures voltage, power and power factor itself |
| React, Node.js and SQL Server in the early proposal | Flutter, Supabase and PostgreSQL |
| Tariff seed labelled "April 2026" with `effective_from = 2024-08-01` | Check the rates against EgyptERA and set the correct date before the bill is demonstrated |

## 8. Other findings to act on

- **Mascot style names:** one mascot style is described as "Headspace-inspired". Rename the styles with neutral names and keep the artwork original.
- **Two direct writes bypass the rules.** Policy `devices_owner_all` lets a user insert a device row with any key hash, and `reward_redemptions_self_all` lets a user record a redemption without spending points. Migration 004 moves both to functions.
- **README is out of date.** It refers to `cd ecowatt_v8_app` and a generic current sensor.
- **Repository name:** the repository is called `mobile` but holds the whole system. Renaming it to `ecowatt` is suggested; GitHub redirects the old address.
- **Missing members:** four of the nine students are not in the GitHub organisation yet.
- **Supervisor questions are still open:** whether a trained ML model is required, whether a recorded demo is acceptable, and how marks are split.

## 9. Reference project: goruck/nilm

goruck/nilm (MIT licence) estimates appliance power from a whole-home reading with one small neural network per appliance. It samples every 8 seconds, looks at 599-sample windows (about 80 minutes), and was trained on the UK REFIT dataset for kettle, microwave, fridge, dishwasher and washing machine. It publishes no trained weights. Training all five took about 19 GPU-hours on two GPUs, and its own results in a real house were poor until fine-tuned on weeks of local labelled data.

EcoWatt takes three things from it, with credit:
1. Per-appliance parameters: on threshold, minimum on and off durations, maximum power.
2. Its on/off debounce rule, applied to detected steps.
3. Its evaluation metrics: F1 for on/off, mean absolute error and signal aggregate error for power.

EcoWatt does not train or run its neural networks. The 8-second sample period keeps that path open for the future work in [11-roadmap.md](11-roadmap.md).
