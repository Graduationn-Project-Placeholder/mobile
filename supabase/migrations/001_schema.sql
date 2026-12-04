-- EcoWatt migration 001: schema, retention, admin helpers, RLS
-- Source of truth: the design doc (Google Doc "EcoWatt Design Document") as it stands on 4 December 2026.
-- Every statement names the doc section it implements. Where the doc is silent, the gap is a comment, not an invention.
-- Table order follows the foreign key dependency order recorded in the handoff (doc section 5).

-- NOTE (4 December 2026): this file is the schema as the design document defines it. The columns and
-- tables decided afterwards are in EcoWatt-migration-003-app-alignment.sql, which runs after this one.
-- ============================================================================
-- Enums (doc section 5)
-- ============================================================================

create type appliance_kind as enum ('single', 'multi_state', 'variable');

create type flag_reason_code as enum (
  'auth_invalid_key', 'schema_malformed', 'bounds_voltage', 'bounds_power',
  'bounds_power_factor', 'ts_too_old', 'ts_future', 'rate_limit_exceeded'
);

create type complaint_category as enum (
  'power_outage', 'voltage', 'flickering', 'billing', 'damaged_meter', 'device_problem'
);

create type complaint_status as enum (
  'submitted', 'in_progress', 'fixed', 'rejected'
);

create type ground_truth_action as enum ('ON', 'OFF');

-- ============================================================================
-- Tables (doc section 5, DDL taken verbatim unless a comment says otherwise)
-- ============================================================================

-- Doc section 5, "Homes, devices and complaints".
-- The doc defines no monthly_goal_kwh column (handoff open item 3, undecided).
create table homes (
  id                     uuid primary key default gen_random_uuid(),
  owner_id               uuid not null references auth.users (id) on delete cascade,
  name                   text not null,
  address_line           text,
  distribution_area      text,
  max_power_w            numeric not null default 15000,
  billing_cycle_start_day smallint not null default 1
    check (billing_cycle_start_day between 1 and 28),
  opening_kwh            numeric not null default 0,
  created_at             timestamptz not null default now()
);

-- Doc section 5. device_token stores the SHA-256 hash (doc section 10).
create table devices (
  id                uuid primary key default gen_random_uuid(),
  home_id           uuid not null references homes (id) on delete cascade,
  device_token      text not null unique,
  firmware_version  text,
  last_seen_at      timestamptz,
  revoked_at        timestamptz,
  created_at        timestamptz not null default now()
);

-- Doc section 5. devices rows are never deleted in the rotation model (rotation creates a new row),
-- so the plain references below match the doc; deleting a device that has child rows will fail by design.
create table appliances (
  id                uuid primary key default gen_random_uuid(),
  device_id         uuid not null references devices (id),
  name              text not null,
  kind              appliance_kind not null,
  min_power_w       numeric,
  max_power_w       numeric,
  expected_q_sign   smallint,
  max_reactive_var  numeric,
  is_enabled        boolean not null default true
);

-- Doc section 5: at most one active variable appliance per device.
create unique index appliances_one_variable_idx
  on appliances (device_id)
  where kind = 'variable' and is_enabled;

create table appliance_states (
  id                 uuid primary key default gen_random_uuid(),
  appliance_id       uuid not null references appliances (id),
  calibration_id     uuid not null,
  state_label        text not null,
  is_off_state       boolean not null default false,
  active_power_w     numeric not null,
  reactive_power_var numeric not null,
  power_factor       numeric,
  recorded_at        timestamptz not null default now(),
  superseded_at      timestamptz
);

-- Doc section 5: lookup of the states the solver uses.
create index appliance_states_active_idx
  on appliance_states (appliance_id)
  where superseded_at is null;

-- Doc section 5: exactly one OFF row per appliance per calibration.
create unique index appliance_states_one_off_idx
  on appliance_states (appliance_id, calibration_id)
  where is_off_state;

-- Doc section 5, "Raw readings". The unique constraint is the idempotent-ingest rule:
-- a retried or replayed batch is a no-op (doc section 10, replay protection).
create table readings (
  id                 uuid primary key default gen_random_uuid(),
  device_id          uuid not null references devices (id),
  home_id            uuid not null references homes (id) on delete cascade,
  recorded_at        timestamptz not null,
  active_power_w     numeric not null,
  reactive_power_var numeric,
  voltage_v          numeric,
  power_factor       numeric,
  created_at         timestamptz not null default now(),
  unique (device_id, recorded_at)
);

create index readings_home_time_idx
  on readings (home_id, recorded_at desc);

create index readings_device_time_idx
  on readings (device_id, recorded_at desc);

-- Doc section 5, with the 4 December fix applied:
-- reading_id carries ON DELETE CASCADE so the 30-day pg_cron cleanup cannot die on FK violation 23503.
-- FK audit: this is the ONLY foreign key that points at readings, and nothing references
-- disaggregation_results, so the cleanup path is clear. (flagged_readings deliberately does not
-- reference readings; see its DDL comment.) On an existing database the same fix is:
--   alter table disaggregation_results drop constraint disaggregation_results_reading_id_fkey;
--   alter table disaggregation_results add constraint disaggregation_results_reading_id_fkey
--     foreign key (reading_id) references readings (id) on delete cascade;
create table disaggregation_results (
  reading_id           uuid primary key references readings (id) on delete cascade,
  co_state             text not null,
  cnn_state            text,
  cnn_confidence       numeric,
  final_state          text not null,
  arbitration_source   text not null check (arbitration_source in ('layer1', 'layer2')),
  co_confidence        numeric not null default 0.0,
  unattributed_power_w numeric not null default 0.0
);

create table device_live_status (
  device_id          uuid primary key references devices (id),
  last_recorded_at   timestamptz not null,
  final_state        text not null,
  home_id            uuid not null references homes (id) on delete cascade,
  active_power_w     numeric not null,
  reactive_power_var numeric,
  voltage_v          numeric,
  power_factor       numeric,
  updated_at         timestamptz not null default now()
);

create table baseline_history (
  id                 uuid primary key default gen_random_uuid(),
  device_id          uuid not null references devices (id) on delete cascade,
  active_power_w     numeric not null,
  reactive_power_var numeric not null,
  status             text not null default 'accepted' check (status in ('accepted', 'flagged_jump')),
  recorded_at        timestamptz not null default now(),
  superseded_at      timestamptz
);

-- Doc section 5. Kept non-unique: making this UNIQUE is a proposal awaiting a yes (handoff open item 17).
create index baseline_history_current_idx
  on baseline_history (device_id)
  where superseded_at is null;

-- Doc section 5. device_id, home_id and device_recorded_at are nullable on purpose:
-- a row with an unknown key or an unparseable timestamp still has to be logged, and it cannot carry a key.
-- Deliberately no reference to readings: a flag must survive the 30-day cleanup of the reading it describes.
create table flagged_readings (
  id                 uuid primary key default gen_random_uuid(),
  device_id          uuid references devices (id) on delete set null,
  home_id            uuid references homes (id) on delete set null,
  device_recorded_at timestamptz,
  received_at        timestamptz not null default now(),
  reason_code        flag_reason_code not null,
  reason_detail      jsonb,
  group_no           smallint not null default 1 check (group_no between 1 and 4),
  raw_payload        jsonb not null,
  is_resolved        boolean not null default false,
  resolved_by        uuid,
  resolved_at        timestamptz
);

-- Doc section 5: the open flags the dashboard lists.
create index flagged_readings_unresolved_idx
  on flagged_readings (home_id, group_no, reason_code, received_at desc)
  where is_resolved = false;

create table complaints (
  id             uuid primary key default gen_random_uuid(),
  home_id        uuid not null references homes (id) on delete cascade,
  raised_by      uuid not null references auth.users (id),
  category       complaint_category not null,
  description    text not null,
  photo_url      text,
  status         complaint_status not null default 'submitted',
  assigned_to    uuid references auth.users (id),
  confirmed_by   uuid references auth.users (id),
  confirmed_at   timestamptz,
  points_awarded integer not null default 0,
  created_at     timestamptz not null default now(),
  check (confirmed_at is null or status <> 'submitted')
);

create table points (
  id           uuid primary key default gen_random_uuid(),
  user_id      uuid not null references auth.users (id) on delete cascade,
  home_id      uuid not null references homes (id) on delete cascade,
  source       text not null check (source in ('baseline_saving', 'setup_labelling', 'streak',
                 'budget_goal', 'tip_response', 'complaint')),
  complaint_id uuid references complaints (id) on delete set null,
  points       integer not null check (points > 0),
  created_at   timestamptz not null default now()
);

-- Doc section 5: the complaint award happens once even if the trigger runs twice.
create unique index points_one_per_complaint_idx
  on points (complaint_id)
  where source = 'complaint';

create table labels (
  id           uuid primary key default gen_random_uuid(),
  home_id      uuid not null references homes (id) on delete cascade,
  device_id    uuid not null references devices (id),
  appliance_id uuid not null references appliances (id),
  labelled_by  uuid not null references auth.users (id),
  labelled_at  timestamptz not null,
  is_on        boolean not null,
  state_label  text,
  created_at   timestamptz not null default now()
);

-- Doc section 5: the only summary table. energy_kwh only; no cost per hour is stored (retroactive tariff).
create table hourly_summaries (
  device_id  uuid not null references devices (id),
  home_id    uuid not null references homes (id) on delete cascade,
  hour_start timestamptz not null,
  energy_kwh numeric not null,
  primary key (device_id, hour_start)
);

create table ground_truth_events (
  id               uuid primary key default gen_random_uuid(),
  device_id        uuid not null references devices (id) on delete cascade,
  appliance_id     uuid not null references appliances (id) on delete cascade,
  action           ground_truth_action not null,
  client_timestamp timestamptz not null,
  synced_at        timestamptz
);

create index ground_truth_events_device_time_idx
  on ground_truth_events (device_id, client_timestamp desc);

create table notifications (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  kind       text not null,
  title      text not null,
  body       text,
  ref_id     uuid,
  created_at timestamptz not null default now(),
  read_at    timestamptz
);

create table audit_log (
  id           uuid primary key default gen_random_uuid(),
  actor_id     uuid references auth.users (id) on delete set null,
  actor_role   text not null,
  action       text not null,
  target_table text not null,
  target_id    uuid,
  before_state jsonb,
  after_state  jsonb,
  created_at   timestamptz not null default now()
);

-- Doc section 5. The service charge depends on the kWh band the month's total falls in. It is
-- stored on each slab row and applies when the total falls in that slab (see the bill function in 003).
-- The tariff exclusion constraint is a proposal awaiting a yes (handoff open item 17), not in the doc.
create table tariff_brackets (
  id                 uuid primary key default gen_random_uuid(),
  effective_from     date not null,
  class_min_kwh      integer not null,
  class_max_kwh      integer,
  from_kwh           integer not null,
  to_kwh             integer,
  rate_pt_per_kwh    numeric not null,
  service_charge_egp numeric not null check (service_charge_egp >= 0),
  check (to_kwh is null or to_kwh > from_kwh)
);

-- ============================================================================
-- cleanup_old_readings (doc section 5, "Retention and rollups", and section 11)
-- ============================================================================

-- Doc rules implemented here:
--   "Raw readings are kept 30 days." A 7-day window was proposed and NOT taken (section 5).
--   "Raw retention is capped by database size as well as by 30 days" (section 11).
-- Threshold: 7 GB. The doc wrote the cap against the Free tier's 500 MB. The project is moving to
-- Supabase Pro (decision of 4 December 2026), where the included disk is 8 GB and disk autoscale
-- (which bills per extra GB) engages at about 90 percent, roughly 7.2 GB. 7 GB keeps the database
-- below the autoscale trigger with about 1 GB of headroom for WAL and growth between runs.
-- The doc names no number itself; 7 GB is the operator choice that implements its section 11 rule
-- against the new plan, and it is the one number in this file that is not from the doc.
create or replace function cleanup_old_readings()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_limit_bytes constant bigint := 7 * 1024 * 1024 * 1024; -- 7 GB, see header comment
  v_max_iterations constant int := 40;                     -- hard cap: 40 x 50,000 = 2,000,000 rows
  v_floor constant interval := interval '25 hours';        -- floor: never touch the 25-hour rollup window (section 5)
  v_deleted int;
  v_iter int := 0;
begin
  -- The 30-day eviction, oldest first. One batch per run; the schedule's frequency is open
  -- (handoff open item 7), and each run takes the next oldest 50,000.
  delete from readings
  where id in (
    select id from readings
    where recorded_at < now() - interval '30 days'
    order by recorded_at asc
    limit 50000
  );

  -- Size safety net (section 11: retention capped by database size).
  -- Caveat: pg_database_size does not shrink inside this transaction because deleted rows stay as
  -- dead tuples until vacuum. The loop therefore cannot observe its own effect, so it is bounded by
  -- the hard iteration cap and by the zero-delete floor; the next scheduled run re-measures after
  -- autovacuum and continues if the database is still over the threshold.
  while pg_database_size(current_database()) > v_limit_bytes
        and v_iter < v_max_iterations
  loop
    delete from readings
    where id in (
      select id from readings
      where recorded_at < now() - v_floor
      order by recorded_at asc
      limit 50000
    );
    get diagnostics v_deleted = row_count;
    exit when v_deleted = 0; -- floor: nothing left that the rules allow this function to delete
    v_iter := v_iter + 1;
  end loop;
end;
$$;

-- The doc says pg_cron deletes old raw rows on a schedule but names no frequency (handoff open
-- item 7). The schedule lives in EcoWatt-migration-003-app-alignment.sql: hourly, with the
-- event-window capture running before the cleanup so no event raw row is deleted before its copy
-- exists. Enable pg_cron once per project before uncommenting the two lines there:
--   create extension if not exists pg_cron;   (or Dashboard > Database > Extensions)

-- ============================================================================
-- is_admin() helper and admin views (doc section 5, "Row-level security")
-- ============================================================================

-- Doc section 5: "Every policy reads the role with auth.jwt() -> 'app_metadata' ->> 'role'."
create or replace function is_admin()
returns boolean
language sql
stable
set search_path = public
as $$
  select coalesce(auth.jwt() -> 'app_metadata' ->> 'role', '') = 'app_admin'
$$;

-- Doc section 5: "Admins never see raw readings, only summaries, so privacy holds even if an admin
-- account is misused." The doc names no admin views; these two implement handoff open item 11,
-- which exists because the doc requires summary-only admin access without defining the shape.
-- Both are plain (security definer) views filtered by is_admin(), revoked from public and anon,
-- granted to authenticated only, so the role check is the only door.
create or replace view admin_homes_overview
with (security_barrier = true) as
select
  id,
  owner_id,
  name,
  distribution_area,
  max_power_w,
  billing_cycle_start_day,
  created_at
from homes
where is_admin();
-- address_line is omitted: "nobody but the owner ever sees it" (section 5).
-- monthly_goal_kwh is not created here. It was decided on 4 December 2026 (open item 3)
-- and is added to homes in migration 003.

create or replace view admin_flagged_summary
with (security_barrier = true) as
select
  fr.home_id,
  h.distribution_area,
  fr.group_no,
  fr.reason_code,
  date_trunc('hour', fr.received_at) as hour_bucket,
  count(*) as flag_count,
  bool_and(fr.is_resolved) as all_resolved
from flagged_readings fr
left join homes h on h.id = fr.home_id
where is_admin()
group by fr.home_id, h.distribution_area, fr.group_no, fr.reason_code, date_trunc('hour', fr.received_at);

revoke all on admin_homes_overview from public, anon;
revoke all on admin_flagged_summary from public, anon;
grant select on admin_homes_overview to authenticated;
grant select on admin_flagged_summary to authenticated;

-- ============================================================================
-- Row-level security (doc section 5: "Row-level security is on for every table,
-- and each table gets an explicit policy in the migration.")
-- ============================================================================

alter table homes enable row level security;
alter table devices enable row level security;
alter table appliances enable row level security;
alter table appliance_states enable row level security;
alter table readings enable row level security;
alter table disaggregation_results enable row level security;
alter table device_live_status enable row level security;
alter table baseline_history enable row level security;
alter table flagged_readings enable row level security;
alter table complaints enable row level security;
alter table points enable row level security;
alter table labels enable row level security;
alter table hourly_summaries enable row level security;
alter table ground_truth_events enable row level security;
alter table notifications enable row level security;
alter table audit_log enable row level security;
alter table tariff_brackets enable row level security;

-- homes and devices: the doc has no per-table policy sentence for these two, but section 1 says
-- "a user owns a home ... and sees that home's data" and section 5 says "Only the home owner sees
-- the home's live data and history. Nobody else sees the full address." Policies derived from that.
create policy homes_owner_all on homes
  for all using (owner_id = auth.uid()) with check (owner_id = auth.uid());

create policy devices_owner_all on devices
  for all using (exists (select 1 from homes h where h.id = devices.home_id and h.owner_id = auth.uid()))
  with check (exists (select 1 from homes h where h.id = devices.home_id and h.owner_id = auth.uid()));

-- Doc section 5: "one rule covers most tables: a row is visible to the owner of its home_id.
-- That covers readings, disaggregation_results, device_live_status, baseline_history,
-- flagged_readings, labels, hourly_summaries and ground_truth_events (the last through its device)."
-- Writes on the telemetry tables go through the Edge Function's service role, which bypasses RLS
-- (doc section 4), so the client policies are read-only except where the app writes directly.
create policy readings_owner_select on readings
  for select using (exists (select 1 from homes h where h.id = readings.home_id and h.owner_id = auth.uid()));

create policy disaggregation_results_owner_select on disaggregation_results
  for select using (exists (
    select 1 from readings r join homes h on h.id = r.home_id
    where r.id = disaggregation_results.reading_id and h.owner_id = auth.uid()
  ));

create policy device_live_status_owner_select on device_live_status
  for select using (exists (select 1 from homes h where h.id = device_live_status.home_id and h.owner_id = auth.uid()));

create policy baseline_history_owner_select on baseline_history
  for select using (exists (
    select 1 from devices d join homes h on h.id = d.home_id
    where d.id = baseline_history.device_id and h.owner_id = auth.uid()
  ));

create policy flagged_readings_owner_select on flagged_readings
  for select using (exists (select 1 from homes h where h.id = flagged_readings.home_id and h.owner_id = auth.uid()));

-- labels: the app writes the one-tap corrections directly (doc sections 5 and 7), so owner read and write.
create policy labels_owner_all on labels
  for all using (exists (select 1 from homes h where h.id = labels.home_id and h.owner_id = auth.uid()))
  with check (
    labelled_by = auth.uid()
    and exists (select 1 from homes h where h.id = labels.home_id and h.owner_id = auth.uid())
  );

-- hourly_summaries: owner reads own home. Admins read summaries: "Admins never see raw readings,
-- only summaries" (section 5), and this is the only summary table.
create policy hourly_summaries_owner_or_admin_select on hourly_summaries
  for select using (
    is_admin()
    or exists (select 1 from homes h where h.id = hourly_summaries.home_id and h.owner_id = auth.uid())
  );

-- ground_truth_events: the phone writes these directly (doc section 5: "synced_at being null means
-- the row is still queued on the phone"), visible "through its device" per the home rule.
create policy ground_truth_events_owner_all on ground_truth_events
  for all using (exists (
    select 1 from devices d join homes h on h.id = d.home_id
    where d.id = ground_truth_events.device_id and h.owner_id = auth.uid()
  ));

-- Doc section 5: "Complaints are visible to the user who raised them, the technician in assigned_to
-- and admins."
create policy complaints_select on complaints
  for select using (
    raised_by = auth.uid()
    or assigned_to = auth.uid()
    or is_admin()
  );

create policy complaints_insert_owner on complaints
  for insert with check (
    raised_by = auth.uid()
    and exists (select 1 from homes h where h.id = complaints.home_id and h.owner_id = auth.uid())
  );

-- The status flow itself is enforced by the complaints trigger (doc section 5); the policy only
-- decides who may attempt an update: the assigned technician and admins (doc section 5, flow text).
create policy complaints_update_staff on complaints
  for update using (assigned_to = auth.uid() or is_admin());

-- Doc section 5: "Points are visible to their own user." The same sentence says "the household total
-- is read by the home owner", which per-user visibility cannot serve on its own. That gap is real
-- and unresolved (handoff open item 11); no second policy is invented here.
create policy points_owner_select on points
  for select using (user_id = auth.uid());

-- Doc section 5: a points row is written only by the complaint-flow trigger, so no client writes.
revoke insert, update, delete on points from authenticated, anon;

-- appliances, appliance_states, notifications, audit_log, tariff_brackets:
-- RLS is enabled above per the every-table rule, but the doc's prose defines NO policy for these
-- five tables (the gap is recorded as handoff open item 11). No policy is invented for them here.
-- With RLS on and no policy, clients see nothing; the service role is unaffected.

-- ============================================================================
-- Realtime (doc section 5: raw readings and disaggregation_results stay off Realtime;
-- "The only table the app subscribes to is device_live_status.")
-- ============================================================================

alter publication supabase_realtime set table device_live_status;

-- ============================================================================
-- Left out on purpose (the doc does not define these; nothing here is from the doc's silence)
-- ============================================================================
-- 1. The bill function: described in prose in section 5, but its SQL is not written in the doc.
-- 2. The complaint-flow, arbitration, appliance-count and states-per-calibration triggers: described
--    in prose in sections 5 and 6; no DDL in the doc.
-- 3. The hourly rollup function: the doc requires a 25-hour recompute but does not write the
--    integration rule (handoff open item 18).
-- 4. The retention frequency (open item 7) and the training-retention mechanism (open item 8).
-- 5. monthly_goal_kwh, user_gamification, system_config, area_alerts, device_rate_limits: not in the doc.
-- 6. The three section 3.3 proposals (points.idempotency_key, unique baseline index, tariff exclusion
--    constraint): decided yes on 4 December 2026 and applied in 003 (open item 17).
-- 7. Policies for appliances, appliance_states, notifications, audit_log, tariff_brackets: the doc's
--    prose defines none (open item 11).
