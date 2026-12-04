# Superseded migrations

`001_initial_schema.sql` and `002_complaint_internal_notes.sql` are kept here as a record of the v1 schema and what replaced it.

**Do not run them.** They are not part of the current schema. `supabase/migrations/001_schema.sql`, `002_policies.sql` and `003_app_alignment.sql`, in that order, are the only migrations that should be applied.

They were moved out of `supabase/migrations/` because `supabase db push` runs every file in that folder. Running 001 leaves a trigger on `auth.users` that inserts into `public.profiles`, a table 003 drops, which makes every sign-up fail on a fresh database.

## 003_ecowatt_v2_architecture_SUPERSEDED.sql

This file built a second schema under different names (`devices_v2`,
`complaints_v2`) and was the migration inside the v7 app zip. It is kept here
for history only. Do not run it. The current migrations are:

- `supabase/migrations/001_schema.sql` (from `EcoWatt-migration-001-schema.sql`)
- `supabase/migrations/002_policies.sql` (from `EcoWatt-migration-002-policies.sql`)
- `supabase/migrations/003_app_alignment.sql` (the updates decided on 4 December 2026)
