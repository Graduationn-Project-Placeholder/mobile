# Roadmap, workflow and future work

Fixed dates: documentation around 1 January 2027, working prototype by 30 April 2027. Each person has 10 to 12 hours a week.

## 1. Rules that keep it small

- Build a thin path end to end first (meter -> database -> app), then add to it.
- Every week ends with something that runs, even if it runs on replayed data.
- No new feature after 7 March. From then on, only the MUST list, fixes and tests.
- Keep the last quarter of April for integration, a session in a real home and demo rehearsals.

## 2. Milestones

The same milestones exist on GitHub; each issue belongs to one.

| Milestone | Due | Done when |
|---|---|---|
| M0 Setup and cleanup | 12 Dec 2026 | Board, labels and templates in place; cleanup pull request reviewed; CI runs on every pull request; parts ordered; all nine students in the GitHub organisation |
| M1 Documentation | 1 Jan 2027 | This document set and report chapters 1-2 submitted |
| M2 The meter works | 31 Jan 2027 | A kettle on the bench shows on the app within 10 s; the bill matches the hand calculation; every Group 1 failure is flagged; the replay script drives the app with no hardware |
| M3 Detection and engagement | 28 Feb 2027 | Guided setup, step detection, ground-truth logger, tips, points and streaks working on the bench |
| M4 Governance features | 31 Mar 2027 | Complaints and the technician flow, push, area alerts, admin dashboard, daily checks, forecast, tariff editor, report, news feed, Arabic |
| M5 Test and demo | 30 Apr 2027 | Test matrix run, bench results written up, demo rehearsed twice |

## 3. Week by week

| Weeks | Work | Milestone |
|---|---|---|
| 6-12 Dec | Board and issues; review the cleanup pull request; CI; order parts; confirm the hosted Supabase project | M0 |
| 13-31 Dec | Documentation sprint; report chapters 1-2 | M1 |
| 1-11 Jan | Migration 004 and its SQL tests; ESP32 on USB posting test rows; PZEM bench test with the electrician | M2 |
| 12-18 Jan | Ingest split into checks and detector with tests; live home screen | M2 |
| 19-31 Jan | History and bill on screen; replay script; Group 1 failure tests; measure row size and function calls | M2 |
| 1-14 Feb | Ground-truth logger; guided setup from live rows | M3 |
| 15-21 Feb | Step detector on the bench; session in a real home with the electrician | M3 |
| 22-28 Feb | Tips, points, streaks, badges, levels on screen | M3 |
| 1-7 Mar | Freeze. Arabic and English | M4 |
| 8-14 Mar | Complaints, installation requests and the technician flow | M4 |
| 15-21 Mar | Admin dashboard: complaints, alerts, tariff, report, roles, flags | M4 |
| 22-31 Mar | Push, daily checks, forecast, news feed, leaderboard and partner rewards | M4 |
| 1-10 Apr | Run the test matrix and the bench sessions | M5 |
| 11-20 Apr | Fix what the tests found; write the results | M5 |
| 21-30 Apr | Two demo rehearsals (live with two medium appliances, heavy ones by replay); final documents | M5 |

If time runs short, SHOULD items are cut from the bottom of the list in [01-project-brief.md](01-project-brief.md).

## 4. How the team works on GitHub

| Piece | How it is used |
|---|---|
| Project board "EcoWatt" | Every piece of work is an issue on the board: Todo, In progress, In review, Done. Views by milestone and a roadmap view |
| Labels | `area:` hardware, firmware, backend, app, admin-web, docs, testing, devops; `type:` feature, bug, chore, test; `priority:` must, should, future |
| Issues | Written from the templates. Unassigned at the start; a student assigns themself when they pick one up |
| Branches | One per issue, named `feat/…`, `fix/…`, `docs/…`, `chore/…`. Nobody pushes to `main` |
| Pull requests | Linked to the issue ("Closes #n"), filled from the template, reviewed by one other student, merged only with green CI |
| CI | GitHub Actions runs the SQL, Deno, firmware and Flutter jobs on every pull request ([10-testing.md](10-testing.md)) |
| Releases | A tag at the end of each milestone, with the APK and the web build attached |

Zip files are no longer used to move code.

## 5. Future work (documented, not built)

| Item | What it needs | Why it waits |
|---|---|---|
| 1-second readings | Supabase Pro (about 25 USD a month), uploads of 8 one-second rows, retention review | Catches short events such as a microwave cycling or a motor start; not needed to meet the goals |
| A trained detection model | Several weeks to months of anonymised readings from users who opt in, with their corrections and ground-truth taps as labels; a model in the style of goruck/nilm trained offline; a small service reading from the database | Needs data that only exists after release. The 8-second period and the saved event windows keep this path open |
| iPhone app and a user web app | The same Flutter code built for iOS and web | Not in the course scope |
| NFC pairing | NFC tag on the meter box | The setup network already works |
| Over-the-air firmware updates | Signed images and rollback | One or two meters are updated over USB |
| Shared homes | Several members per home | One owner per home keeps privacy rules simple |
| Rename the repository to `ecowatt` | One click in GitHub settings; GitHub redirects the old address | The repository holds the whole system, not only the mobile app |

## 6. Open questions for the supervisor

1. Is a trained machine-learning model required, or is the rule-based detector with measured accuracy and the documented future model enough?
2. Is a recorded demo acceptable as a fallback if the network fails on the day?
3. How are marks split between documentation, prototype and presentation?

## 7. Risks

| Risk | Plan |
|---|---|
| No PZEM-004T in stock | JSY-MK-163 from Makers Electronics ([04-hardware.md](04-hardware.md)) |
| Free tier limits | One meter all month; the fallbacks in [03-architecture.md](03-architecture.md) section 5 |
| Detection accuracy below target on some appliances | Report the measured figure; a low figure is still a result |
| Network fails on demo day | Replay script and app demo mode |
| Students joining late | Unassigned issues and short pull requests make it easy to pick up work |
