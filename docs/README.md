# EcoWatt documentation

EcoWatt is a home electricity monitor for Egyptian households. A PZEM-004T meter and an ESP32 measure the whole home, Supabase stores and checks the readings, and a Flutter app shows live power, cost in EGP under the Egyptian tiered tariff, history, a short forecast, the appliances that are on, and tips to use less. Technicians install meters and handle complaints. Admins run complaints, tariffs, alerts, reports and the news feed.

This folder is the single source of truth for the design. The graduation report is built from it.

| File | What it covers |
|---|---|
| [00-after-review.md](00-after-review.md) | Review of the earlier material: what was removed, merged, replaced and kept, and why |
| [01-project-brief.md](01-project-brief.md) | Problem, goals, roles, scope, priorities |
| [02-requirements-and-use-cases.md](02-requirements-and-use-cases.md) | Functional and non-functional requirements, use-case catalogue |
| [03-architecture.md](03-architecture.md) | System architecture, data path, failure handling, the alternative design |
| [04-hardware.md](04-hardware.md) | Parts list, where to buy, wiring, safety |
| [05-firmware-and-telemetry.md](05-firmware-and-telemetry.md) | ESP32 behaviour and the upload contract |
| [06-data-model.md](06-data-model.md) | Tables, relationships, row-level security |
| [07-ingest-checks-detection.md](07-ingest-checks-detection.md) | Data checks and appliance detection |
| [08-tariff-bill-forecast.md](08-tariff-bill-forecast.md) | Tariff, bill, projection and forecast |
| [09-app-roles-engagement.md](09-app-roles-engagement.md) | Screens per role, gamification, mascot, notifications, news |
| [10-testing.md](10-testing.md) | Test plan and test matrix |
| [11-roadmap.md](11-roadmap.md) | Milestones, team workflow, future work |
| [report/](report/) | Report chapters 1 and 2 and the change list |
| [diagrams/](diagrams/) | Architecture diagrams (SVG source, PNG) |

Older working files kept for reference: [IOT_TELEMETRY_CONTRACT.md](IOT_TELEMETRY_CONTRACT.md), [LIVE_VS_DEMO.md](LIVE_VS_DEMO.md), [ecowatt-mascot-spec-v5.md](ecowatt-mascot-spec-v5.md), [CHANGES_2026-12-04.md](CHANGES_2026-12-04.md).

Where a number is a starting value that still needs measuring, the text says so.
