# EcoWatt Smart Home Energy Monitoring & NILM System

University graduation project: IoT-based electricity monitoring, energy analytics, explainable saving recommendations and high-consumption alerts, with a complaint handling module for resident issues.

**Core workflow:** Measure → Transmit → Store → Analyze → Recommend → Act → Evaluate Results

## Tech stack

| Layer | Technology |
|-------|------------|
| Frontend | Flutter stable (use the version pubspec.lock was resolved with; run `flutter --version` and `flutter pub get`), Android + Web |
| State / routing | Riverpod, go_router |
| Auth & DB | Supabase Auth + PostgreSQL + RLS |
| Charts | fl_chart |
| IoT | ESP32 + current sensor (Wi-Fi) — contract documented |
| Localization | English + Arabic (ARB / gen-l10n) |

## Quick start (demo mode)

Demo mode runs **without** Supabase credentials and shows clearly labelled sample data.

```bash
cd ecowatt_v8_app
flutter pub get
flutter run -d chrome          # or an Android emulator / device
```

**Demo credentials**

| Role | Email | Password |
|------|-------|----------|
| Resident | any valid email | any password ≥ 8 chars with letter + number |
| Administrator | chosen at launch, see below | chosen at launch, see below |

The demo admin login is not stored in the code. Pick an email and password when you launch, and use them on the login screen:

```bash
flutter run -d chrome \
  --dart-define=DEMO_ADMIN_EMAIL=you@example.com \
  --dart-define=DEMO_ADMIN_PASSWORD=choose-one
```

Without both values there is no demo admin login.

A yellow **Demonstration mode** banner is always visible when sample data is used. Never treat demo readings as live telemetry.

> `pubspec.lock` is out of date (dependencies were removed). Run `flutter pub get` before the first build and commit the new lock file.

## Live mode (Supabase)

The whole backend runs on the hosted project. Docker is not needed for any step here; it is only used by the optional local stack (`supabase start`).

1. Create a project at https://supabase.com
2. Run the three migrations in order. Either open the dashboard SQL Editor, paste each file and run it (`supabase/migrations/001_schema.sql`, then `002_policies.sql`, then `003_app_alignment.sql`), or link the project once with `supabase link --project-ref <ref>` and run `supabase db push`. Each file must finish with "Success. No rows returned"; if one stops on an error, fix nothing in the file, read the error line first.
3. Load the tariff table. Same editor: run `supabase/seed/tariff_brackets_egyptera_april2026.sql`. It holds the EgyptERA April 2026 household rates and service charges, inserts them once, and does nothing if rows are already there. Without it the bill function raises "No active tariff_brackets configured".
4. Enable the scheduled jobs. Dashboard, Database, Extensions: enable `pg_cron`. Then in the SQL Editor run the five `cron.schedule` lines from the comment block at the end of `003_app_alignment.sql` (rollup, event capture, 30-day cleanup, daily tip generation at 03:25, daily tip results) and check them with `select jobname, schedule from cron.job;`. Without the rollup job `hourly_summaries` stays empty, and so do the bill and the history screen.
5. Storage for complaint photos. `003_app_alignment.sql` already creates the private `complaint-photos` bucket (2 MB, JPEG/PNG/WebP) and its two policies on a hosted project. Confirm it under Storage; if it is missing, create it there as private with the same limit and types, then re-run the storage block at the end of 003.
6. Deploy the Edge Functions from the project folder: `supabase functions deploy ingest-telemetry --no-verify-jwt` and `supabase functions deploy admin-actions`. The `--no-verify-jwt` flag is what keeps device batches from getting a 401 on hosted; `supabase/config.toml` only applies to `supabase functions serve`.
7. Assign the first administrator (once). Roles live in the auth user's `app_metadata`, which only the service role can write, so set it from the Supabase dashboard (Authentication, then the user, then Raw app metadata) or with the service role:

```json
{ "role": "app_admin" }
```

8. Launch with public credentials only (never the service-role key):

```bash
flutter run \
  --dart-define=SUPABASE_URL=https://YOUR_PROJECT.supabase.co \
  --dart-define=SUPABASE_ANON_KEY=YOUR_ANON_KEY
```

9. Force demo mode even with credentials:

```bash
flutter run --dart-define=DEMO_MODE=true
```

## Project structure

```
lib/
  core/           # config, theme, routing, shared widgets, errors
  features/
    auth/         # login, signup, password recovery
    dashboard/    # energy KPIs + charts
    recommendations/
    alerts/
    complaints/
    profile/
    admin/
  shared/         # models, demo data, services
  l10n/           # EN + AR ARB files
supabase/
  migrations/     # versioned SQL + RLS policies
docs/             # IoT contract, architecture notes
```

## Security highlights

- Roles live in the auth user's `app_metadata`; only the service role can write it, so a client cannot promote itself.
- RLS on every table; residents see only their own rows.
- Telemetry inserts are intended for a secured edge function / service role, not the public anon key.
- No secrets in Flutter source; only SUPABASE_URL and SUPABASE_ANON_KEY via --dart-define.

## Recommendation engine

Rule-based and explainable (`lib/features/recommendations/domain/recommendation_engine.dart`):

- High evening consumption vs baseline
- Overnight standby load
- Repeated morning peaks

Each recommendation includes title, reason, practical action, priority, metric comparison, and acknowledge / complete actions.

## IoT data contract

See `docs/IOT_TELEMETRY_CONTRACT.md`.

Current (A) alone does not yield accurate real power or kWh. Voltage measurement (or a documented assumption), power factor, sampling rate, and accumulation method must be stated. Demo data labels calculated values explicitly.

## Testing

```bash
flutter analyze
flutter test
```

- The Dart tests cover config, models, validators and the recommendation engine. RLS policies and the complaint guard triggers are not covered by them; verify those against a live Supabase project with a real resident and a real administrator account.

### SQL checks

Three SQL test files run against a database that already has 001, 002, 003 and the tariff seed applied. Each wraps everything in a transaction and rolls it back, so they leave nothing behind:

```bash
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/tariff_and_limits_test.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/tip_rules_test.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/complaint_photo_cap_test.sql
```

`tariff_and_limits_test.sql` checks sixteen bills from 0 to 1001 kWh (every tariff band boundary, including a fractional total), the 8-appliance limit and the 3-plus-OFF states limit. `tip_rules_test.sql` checks the six tip rules, the once-per-cycle guard, the two kinds of tariff boundary and three cases that must stay quiet. `complaint_photo_cap_test.sql` builds a stand-in storage schema, attaches the photo cap function and checks that three photos in one complaint are accepted and a fourth is refused. In the hosted dashboard SQL editor, paste each file and run it; a failure stops with the failing check named.

## Known limitations (graduation scope)

- Firmware uploads require pasting your project root CA into `SUPABASE_ROOT_CA` in `firmware/esp32_pzem_node/esp32_pzem_node.ino`. Until then the device logs a warning at boot and uploads nothing.
- Push notifications are not configured.
- File attachments for complaints require Supabase Storage setup.
- Arabic UI strings are prepared in ARB; run `flutter gen-l10n`.
- Admin CSV export and full user management activate against a live project with data.

## License

Academic / graduation project use.
