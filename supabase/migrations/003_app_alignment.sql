-- ============================================================================
-- EcoWatt migration 003: app alignment
--
-- Extends 001 (schema) and 002 (policies). It does not replace them and it does
-- not rebuild the schema. Everything here is either:
--   (a) a function, column or table the app or the Edge Functions call but 001
--       does not define, or
--   (b) a change the project owner decided on 4 December 2026.
--
-- This file replaces the old 003_ecowatt_v2_architecture.sql, which built a
-- second schema under different names (devices_v2, complaints_v2). Do not run
-- the old file and this one together.
--
-- "Handoff item N" below refers to the open-items table in section 8 of the
-- EcoWatt Database Engineering Handoff. Earlier revisions of this file used a
-- different numbering; the comments now match the handoff.
--
-- Naming follows the design document: devices, complaints, points.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. Columns the decisions added to existing tables
-- ----------------------------------------------------------------------------

-- Handoff item 3: the monthly goal. The app writes it from the Goals screen.
alter table homes add column if not exists monthly_goal_kwh numeric
  check (monthly_goal_kwh is null or monthly_goal_kwh > 0);

-- The app writes a monthly budget from the same screen.
alter table homes add column if not exists monthly_budget_egp numeric
  check (monthly_budget_egp is null or monthly_budget_egp > 0);

-- Handoff items 9 and 21: which cycle the opening reading belongs to. Without it the bill uses
-- a stale opening value from the second cycle onwards.
alter table homes add column if not exists opening_kwh_recorded_at timestamptz;

-- Handoff item 4: distribution_area drives area alerts, so one typo splits a district
-- and its alert silently never fires.
alter table homes drop constraint if exists homes_distribution_area_check;
alter table homes add constraint homes_distribution_area_check
  check (distribution_area is null or distribution_area in (
    'North Cairo', 'South Cairo', 'Alexandria', 'Canal',
    'North Delta', 'South Delta', 'Al Behira', 'Middle Egypt', 'Upper Egypt'
  ));

-- The technician writes a note the resident can read (complaint workflow prose). The document
-- describes it in the complaint workflow but never put it in the table.
alter table complaints add column if not exists technician_note text;

-- Handoff item 6: a complaint can belong to a group of complaints from one area.
alter table complaints add column if not exists complaint_group_id uuid;

-- Handoff item 28: expected_q_sign is a sign, so -1 has to be allowed.
alter table appliances drop constraint if exists appliances_expected_q_sign_check;
alter table appliances add constraint appliances_expected_q_sign_check
  check (expected_q_sign is null or expected_q_sign in (-1, 0, 1));

-- The ingest function stores the per-appliance state map, which is an object,
-- not a string. 001 typed both columns as text and the insert fails.
alter table disaggregation_results
  alter column co_state type jsonb using co_state::jsonb;
alter table disaggregation_results
  alter column final_state type jsonb using final_state::jsonb;
alter table device_live_status
  alter column final_state type jsonb using final_state::jsonb;

-- The Layer 2 arbitration trigger writes updated_at.
alter table disaggregation_results add column if not exists updated_at timestamptz
  not null default now();

-- Handoff item 26: a rejected device key is logged with the device it belonged to.
alter table flagged_readings add column if not exists device_id uuid
  references devices (id) on delete set null;

-- Handoff item 17, part one: the points idempotency key. Two awards for the same source
-- and the same event cannot both land.
alter table points add column if not exists idempotency_key text;
create unique index if not exists points_idempotency_key_idx
  on points (user_id, idempotency_key) where idempotency_key is not null;

-- The guided-setup RPC links each 25-point setup award to its appliance, so a
-- re-run of the wizard can stay idempotent (see section 5).
alter table points add column if not exists appliance_id uuid
  references appliances (id) on delete set null;

-- The ingest function flags a row it could not write to the database. 001's
-- enum has no code for that, so the flag insert itself failed.
alter type flag_reason_code add value if not exists 'db_write_failed';

-- Handoff item 17, part two: one current baseline per device. The predicate
-- also excludes flagged_jump rows: a flagged jump is a kept observation, not
-- the current baseline, and ingest does not supersede it, so without this
-- predicate a flagged row could never be inserted (re-audit, 4 December 2026).
drop index if exists baseline_history_one_current_idx;
create unique index baseline_history_one_current_idx
  on baseline_history (device_id) where superseded_at is null and status = 'accepted';

-- Handoff item 17, part three: two tariff slabs cannot overlap, and the bill needs the
-- date a table stops applying.
alter table tariff_brackets add column if not exists effective_to date;
create extension if not exists btree_gist;
alter table tariff_brackets drop constraint if exists tariff_brackets_no_overlap;
alter table tariff_brackets add constraint tariff_brackets_no_overlap
  exclude using gist (
    daterange(effective_from, effective_to, '[]') with &&,
    int4range(class_min_kwh, class_max_kwh, '[]') with &&,
    int4range(from_kwh, to_kwh, '[)') with &&
  );

-- Handoff item 20: the rate limit counts requests, not rows. The old counter counted
-- readings, so one 60-row batch counted as 60 requests.
create table if not exists device_rate_limits (
  device_id     uuid not null references devices (id) on delete cascade,
  minute_start  timestamptz not null,
  request_count integer not null default 0,
  primary key (device_id, minute_start)
);

-- Handoff item 8: a copy of the raw window around a detected event, so it survives the
-- 30-day raw retention. The copy holds only the event windows.
-- DRAFT: what counts as a detected event is a proposal, any reading where at
-- least one appliance was identified as running. Nothing in the doc defines it.
create table if not exists event_windows (
  id          bigserial primary key,
  device_id   uuid not null references devices (id) on delete cascade,
  home_id     uuid not null references homes (id) on delete cascade,
  reading_id  uuid references readings (id) on delete set null,
  recorded_at timestamptz not null,
  active_power_w     numeric not null,
  reactive_power_var numeric,
  voltage_v          numeric,
  power_factor       numeric,
  final_state        jsonb,
  captured_at timestamptz not null default now(),
  unique (reading_id)
);

create index if not exists event_windows_home_time_idx
  on event_windows (home_id, recorded_at desc);

-- ----------------------------------------------------------------------------
-- 2. Tips: the mechanism of the project
-- ----------------------------------------------------------------------------

-- One row per tip given to a home. This is the experiment log the results
-- section is built from: what was suggested, whether the person acted on it,
-- and what the meter showed afterwards.
create table if not exists tips (
  id                  uuid primary key default gen_random_uuid(),
  home_id             uuid not null references homes (id) on delete cascade,
  device_id           uuid references devices (id) on delete set null,
  appliance_id        uuid references appliances (id) on delete set null,
  rule_id             text not null,
  title               text not null,
  suggested_action    text not null,
  expected_saving_kwh numeric check (expected_saving_kwh is null or expected_saving_kwh >= 0),
  model_confidence    numeric check (model_confidence is null or model_confidence between 0 and 1),
  shown_at            timestamptz not null default now(),
  acted_on            boolean not null default false,
  acted_on_at         timestamptz,
  meter_result_kwh    numeric,
  meter_window_start  timestamptz,
  meter_window_end    timestamptz,
  created_at          timestamptz not null default now(),
  check (acted_on_at is null or acted_on)
);

create index if not exists tips_home_time_idx on tips (home_id, shown_at desc);
create index if not exists tips_acted_idx on tips (home_id) where acted_on;

-- The expected saving in money, for the rules whose saving is a price effect
-- rather than an energy one. A class boundary reprices the whole month, so its
-- saving is EGP; the kWh column holds the energy the person would have to trim.
alter table tips add column if not exists expected_saving_egp numeric
  check (expected_saving_egp is null or expected_saving_egp >= 0);

-- The points check in 001 does not include badge awards.
alter table points drop constraint if exists points_source_check;
alter table points add constraint points_source_check check (source in (
  'baseline_saving', 'setup_labelling', 'streak', 'budget_goal',
  'tip_response', 'complaint', 'badge'
));

-- ----------------------------------------------------------------------------
-- 3. Gamification (handoff items 5 and 14): user state, badge catalogue, levels, rewards
-- ----------------------------------------------------------------------------

-- One row per person. This is what draws the streak and the level.
create table if not exists user_gamification (
  user_id           uuid primary key references auth.users (id) on delete cascade,
  nickname          text unique,
  current_streak    integer not null default 0 check (current_streak >= 0),
  longest_streak    integer not null default 0 check (longest_streak >= 0),
  streak_multiplier numeric not null default 1.0 check (streak_multiplier between 1.0 and 2.0),
  level_id          uuid,
  total_points      integer not null default 0 check (total_points >= 0),
  last_evaluated_on date,
  updated_at        timestamptz not null default now()
);

-- DRAFT: the rows below are a starting set, not a decided list.
-- The list of badges and what earns each one. Reference data.
create table if not exists badge_catalogue (
  id          uuid primary key default gen_random_uuid(),
  code        text not null unique,
  name        text not null,
  description text not null,
  points      integer not null default 0 check (points >= 0),
  is_active   boolean not null default true,
  created_at  timestamptz not null default now()
);

-- Which badges a person has unlocked.
create table if not exists user_badges (
  user_id    uuid not null references auth.users (id) on delete cascade,
  badge_id   uuid not null references badge_catalogue (id) on delete cascade,
  awarded_at timestamptz not null default now(),
  primary key (user_id, badge_id)
);

-- DRAFT: the four levels and their point thresholds are a starting set, not a
-- decided list.
-- The levels and the points each one starts at.
create table if not exists levels (
  id            uuid primary key default gen_random_uuid(),
  level_number  integer not null unique check (level_number > 0),
  name          text not null,
  min_points    integer not null unique check (min_points >= 0),
  created_at    timestamptz not null default now()
);

alter table user_gamification
  add constraint user_gamification_level_fk
  foreign key (level_id) references levels (id) on delete set null;

-- The catalogue itself. These rows are a starting set, not a decided list.
insert into badge_catalogue (code, name, description, points) values
  ('first_steps',   'First Steps',    'Finished the guided setup for the first appliance.', 20),
  ('first_saving',  'First Saving',   'Acted on a tip for the first time.',                 30),
  ('streak_7',      'Seven Days',     'Kept a seven-day streak.',                           50),
  ('goal_met',      'Goal Met',       'Finished a billing cycle under the monthly goal.',   80),
  ('tip_master',    'Tip Master',     'Acted on ten tips.',                                100),
  ('baseline_ace',  'Baseline Ace',   'Beat the home baseline by 15 percent in one cycle.', 120)
on conflict (code) do nothing;

insert into levels (level_number, name, min_points) values
  (1, 'Bronze',   0),
  (2, 'Silver',   200),
  (3, 'Gold',     500),
  (4, 'Platinum', 1000)
on conflict (level_number) do nothing;

-- Partner rewards. Decided in item 21: build now with the other tables.
create table if not exists partner_rewards (
  id           uuid primary key default gen_random_uuid(),
  partner_name text not null,
  title        text not null,
  description  text,
  points_cost  integer not null check (points_cost > 0),
  is_active    boolean not null default false,
  created_at   timestamptz not null default now()
);

-- Which reward a person redeemed.
create table if not exists reward_redemptions (
  id         uuid primary key default gen_random_uuid(),
  user_id    uuid not null references auth.users (id) on delete cascade,
  reward_id  uuid not null references partner_rewards (id) on delete restrict,
  points_spent integer not null check (points_spent > 0),
  status     text not null default 'pending' check (status in ('pending', 'issued', 'cancelled')),
  created_at timestamptz not null default now()
);

-- ----------------------------------------------------------------------------
-- 3b. Notification switches (handoff item 15). Push tokens wait for the Firebase step.
-- ----------------------------------------------------------------------------

-- Which notifications a person wants. A missing row means on, so the default
-- is unchanged for anyone who never opens the settings.
create table if not exists notification_preferences (
  user_id    uuid not null references auth.users (id) on delete cascade,
  kind       text not null,
  enabled    boolean not null default true,
  updated_at timestamptz not null default now(),
  primary key (user_id, kind)
);

create or replace function public.notifications_enabled(p_user_id uuid, p_kind text)
returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(
    (select enabled from notification_preferences
      where user_id = p_user_id and kind = p_kind),
    true);
$$;

-- ----------------------------------------------------------------------------
-- 4. Area alerts and complaint groups (handoff item 6)
-- ----------------------------------------------------------------------------

-- Area alerts are stored as a draft for the distribution area they target.
-- Approving one writes a notification to every home in that area.
create table if not exists area_alerts (
  id                uuid primary key default gen_random_uuid(),
  distribution_area text not null check (distribution_area in (
    'North Cairo', 'South Cairo', 'Alexandria', 'Canal',
    'North Delta', 'South Delta', 'Al Behira', 'Middle Egypt', 'Upper Egypt'
  )),
  alert_type        text not null check (alert_type in (
    'outage', 'voltage_problem', 'planned_maintenance', 'high_demand_warning', 'safety_notice'
  )),
  title             text not null,
  body              text not null,
  status            text not null default 'draft' check (status in ('draft', 'approved', 'rejected')),
  source            text not null default 'manual' check (source in ('manual', 'auto_detection')),
  approved_by       uuid references auth.users (id) on delete set null,
  approved_at       timestamptz,
  created_at        timestamptz not null default now()
);

create index if not exists area_alerts_area_status_idx
  on area_alerts (distribution_area, status, created_at desc);

-- Complaints that look like one area fault rather than many home faults.
create table if not exists complaint_groups (
  id                uuid primary key default gen_random_uuid(),
  distribution_area text not null,
  category          complaint_category not null,
  window_start      timestamptz not null,
  window_end        timestamptz not null,
  complaint_count   integer not null default 0 check (complaint_count >= 0),
  status            text not null default 'open' check (status in ('open', 'confirmed', 'dismissed')),
  note              text,
  created_at        timestamptz not null default now(),
  check (window_end > window_start)
);

alter table complaints
  add constraint complaints_group_fk
  foreign key (complaint_group_id) references complaint_groups (id) on delete set null;

-- ----------------------------------------------------------------------------
-- 5. Functions
-- ----------------------------------------------------------------------------

-- Handoff item 20: one request counts once, whatever its batch size.
create or replace function public.register_request(
  p_device_id uuid,
  p_limit integer default 15
) returns boolean
language plpgsql security definer set search_path = public as $$
declare
  v_bucket timestamptz := date_trunc('minute', now());
  v_count integer;
begin
  insert into device_rate_limits (device_id, minute_start, request_count)
  values (p_device_id, v_bucket, 1)
  on conflict (device_id, minute_start)
    do update set request_count = device_rate_limits.request_count + 1
  returning request_count into v_count;

  delete from device_rate_limits
  where device_id = p_device_id and minute_start < now() - interval '10 minutes';

  return v_count <= p_limit;
end;
$$;

revoke execute on function public.register_request(uuid, integer) from public, anon, authenticated;

-- Handoff item 8: copy the raw window around every detected event before the raw
-- readings are deleted.
create or replace function public.capture_event_windows(p_limit integer default 50000)
returns integer
language plpgsql security definer set search_path = public as $$
declare v_count integer;
begin
  with candidate as (
    select r.id, r.device_id, r.home_id, r.recorded_at, r.active_power_w,
           r.reactive_power_var, r.voltage_v, r.power_factor, d.final_state
    from readings r
    join disaggregation_results d on d.reading_id = r.id
    where r.recorded_at < now() - interval '30 days'
      and not exists (select 1 from event_windows e where e.reading_id = r.id)
      and exists (
        select 1 from jsonb_each(d.final_state) kv
        where coalesce(kv.value ->> 'state', 'OFF') <> 'OFF'
      )
    order by r.recorded_at
    limit p_limit
  ), inserted as (
    insert into event_windows (device_id, home_id, reading_id, recorded_at,
      active_power_w, reactive_power_var, voltage_v, power_factor, final_state)
    select device_id, home_id, id, recorded_at, active_power_w,
           reactive_power_var, voltage_v, power_factor, final_state
    from candidate
    on conflict (reading_id) do nothing
    returning 1
  )
  select count(*) into v_count from inserted;
  return v_count;
end;
$$;

revoke execute on function public.capture_event_windows(integer) from public, anon, authenticated;

-- Handoff item 18: the rollup rule. Rows arrive in 10-second batches, so a gap up to 15
-- seconds is normal timing. A longer gap would invent energy for a device that
-- is offline, so it is capped at 15 seconds rather than 10.
-- Scheduling (pg_cron). These jobs keep hourly_summaries, event_windows, the
-- 30-day raw-reading retention, the tip generation pass and the tip meter results
-- alive. They are
-- commented out because pg_cron must be enabled on the project first.
-- VERIFY checklist for the owner: enable the pg_cron extension in the
-- Supabase dashboard, then uncomment and run all four lines:
--   select cron.schedule('rollup-hourly',  '0 * * * *',  $$select public.rollup_hourly_summaries_25h()$$);
--   select cron.schedule('capture-events', '5 * * * *',  $$select public.capture_event_windows()$$);
--   select cron.schedule('cleanup-raw',    '15 * * * *', $$select public.cleanup_old_readings_30d()$$);
--   select cron.schedule('tip-generate',   '25 3 * * *', $$select public.generate_tips()$$);
--   select cron.schedule('tip-results',    '25 3 * * *', $$select public.compute_tip_meter_results()$$);
-- Without the first line hourly_summaries stays empty, and with it the bill's
-- metered_kwh and the history screen. The fourth fills tips.meter_result_kwh
-- once a day; nothing else calls it.
create or replace function public.rollup_hourly_summaries_25h()
returns void
language plpgsql security definer set search_path = public as $$
begin
  with ordered as (
    select device_id, home_id, recorded_at, active_power_w,
      lead(recorded_at) over (partition by device_id order by recorded_at) as next_at
    from public.readings
    where recorded_at >= date_trunc('hour', now() - interval '25 hours')
  ),
  intervals as (
    select device_id, home_id, date_trunc('hour', recorded_at) as hour_start,
      (active_power_w / 1000.0)
        * (least(coalesce(extract(epoch from (next_at - recorded_at)), 1.0), 15.0) / 3600.0) as kwh
    from ordered
  ),
  agg as (
    select device_id, home_id, hour_start, coalesce(sum(kwh), 0) as energy_kwh
    from intervals
    group by device_id, home_id, hour_start
  )
  insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
  select device_id, home_id, hour_start, energy_kwh from agg
  on conflict (device_id, hour_start) do update set energy_kwh = excluded.energy_kwh;
end;
$$;

revoke execute on function public.rollup_hourly_summaries_25h() from public, anon, authenticated;

-- Handoff item 7: raw readings are kept for 30 days, deleted hourly in batches so one
-- run never holds the table long enough to block ingest.
create or replace function public.cleanup_old_readings_30d(p_batch integer default 50000)
returns integer
language plpgsql security definer set search_path = public as $$
declare v_count integer;
begin
  with old as (
    select id from public.readings
    where recorded_at < now() - interval '30 days'
    order by recorded_at
    limit p_batch
  ), del as (
    delete from public.readings r using old where r.id = old.id returning 1
  )
  select count(*) into v_count from del;
  return v_count;
end;
$$;

revoke execute on function public.cleanup_old_readings_30d(integer) from public, anon, authenticated;

-- Keep the original no-argument name working for the schedule already written.
-- 001 created this function returning void and Postgres cannot change a return
-- type with CREATE OR REPLACE (error 42P13 rolls back the whole migration), so
-- it is dropped first.
drop function if exists public.cleanup_old_readings();
create or replace function public.cleanup_old_readings()
returns integer
language sql security definer set search_path = public as $$
  select public.cleanup_old_readings_30d(50000);
$$;

revoke execute on function public.cleanup_old_readings() from public, anon, authenticated;

-- Handoff item 22: half-open slabs. The service charge depends on the kWh band the
-- month's total falls in (EgyptERA April 2026: 0-50, 51-100, 101-200, 201-350,
-- 351-650, 651-1000, over 1000 kWh), so it is read from the slab row that holds the
-- total, not from the class. A total of n whole kWh (floor of the total) falls in the
-- row where from_kwh < n <= to_kwh (a null to_kwh is open ended; n = 0 uses the row
-- that starts at 0), which matches the inclusive bands on the EgyptERA page.
-- ----------------------------------------------------------------------------
-- Doc section 9, "Tip generation rules (APPROVED, first set)". The six approved
-- rules run as one daily pass and write rows into tips. rule_id is free text and
-- holds the rule name from the doc: standby_creep, tariff_cliff,
-- hungry_appliance, goal_pace, budget_guard, mystery_load. Every number the doc
-- marks (tune) is a variable below, holding the doc's starting value.

-- One source of truth for the billing cycle: the bill, the tips and the streak
-- rule all need the same window.
create or replace function public.home_cycle_bounds(p_home_id uuid)
returns table (
  cycle_start timestamptz,
  cycle_end timestamptz,
  days_total numeric,
  days_elapsed numeric
)
language plpgsql stable security definer set search_path = public as $$
declare
  v_home public.homes%rowtype;
  v_cairo_now timestamp;
  v_start_local timestamp;
begin
  select * into v_home from public.homes where id = p_home_id;
  if not found then
    raise exception 'Home % not found', p_home_id;
  end if;

  v_cairo_now := now() at time zone 'Africa/Cairo';
  if extract(day from v_cairo_now) >= v_home.billing_cycle_start_day then
    v_start_local := make_timestamp(
      extract(year from v_cairo_now)::int, extract(month from v_cairo_now)::int,
      v_home.billing_cycle_start_day, 0, 0, 0);
  else
    v_start_local := make_timestamp(
      extract(year from (v_cairo_now - interval '1 month'))::int,
      extract(month from (v_cairo_now - interval '1 month'))::int,
      v_home.billing_cycle_start_day, 0, 0, 0);
  end if;

  cycle_start := v_start_local at time zone 'Africa/Cairo';
  cycle_end := (v_start_local + interval '1 month') at time zone 'Africa/Cairo';
  days_total := extract(epoch from (cycle_end - cycle_start)) / 86400.0;
  -- Guard, not a doc threshold: a cycle that started an hour ago would divide by
  -- almost zero and project a wild total, so elapsed time floors at one hour.
  days_elapsed := greatest(extract(epoch from (now() - cycle_start)) / 86400.0, 1.0 / 24);
  return next;
end;
$$;

-- Prices any kWh figure with the active slabs: the class comes from the total,
-- the blocks of that class are summed cumulatively from zero, and the service
-- charge comes from the band that holds the total (the band, not the class).
-- The bill and the tips both price through here, so the two cannot drift apart.
create or replace function public.price_kwh_egp(p_kwh numeric)
returns numeric
language plpgsql stable security definer set search_path = public as $$
declare
  v_today date := (now() at time zone 'Africa/Cairo')::date;
  v_total numeric := coalesce(p_kwh, 0);
  v_n integer := floor(coalesce(p_kwh, 0))::int;
  v_kwh_cost numeric := 0;
  v_band integer;
  v_service numeric;
  v_rows integer;
begin
  select count(*) into v_rows
  from public.tariff_brackets tb
  where tb.effective_from <= v_today
    and (tb.effective_to is null or tb.effective_to >= v_today)
    and v_n >= tb.class_min_kwh
    and (tb.class_max_kwh is null or v_n <= tb.class_max_kwh);

  if v_rows = 0 then
    raise exception 'No active tariff_brackets configured for % kWh on %', v_total, v_today;
  end if;

  select count(*), min(tb.service_charge_egp) into v_band, v_service
  from public.tariff_brackets tb
  where tb.effective_from <= v_today
    and (tb.effective_to is null or tb.effective_to >= v_today)
    and v_n >= tb.class_min_kwh
    and (tb.class_max_kwh is null or v_n <= tb.class_max_kwh)
    and (tb.from_kwh < v_n or tb.from_kwh = 0)
    and (tb.to_kwh is null or v_n <= tb.to_kwh);

  if v_band <> 1 then
    raise exception 'Tariff bands for % kWh on % match % rows, expected exactly 1', v_total, v_today, v_band;
  end if;

  select coalesce(sum(
    greatest(0, least(v_total, coalesce(tb.to_kwh, v_total)) - tb.from_kwh) * (tb.rate_pt_per_kwh / 100.0)
  ), 0) into v_kwh_cost
  from public.tariff_brackets tb
  where tb.effective_from <= v_today
    and (tb.effective_to is null or tb.effective_to >= v_today)
    and v_n >= tb.class_min_kwh
    and (tb.class_max_kwh is null or v_n <= tb.class_max_kwh)
    and v_total > tb.from_kwh;

  return round(coalesce(v_service, 0) + v_kwh_cost, 2);
end;
$$;

create or replace function public.calculate_home_cycle_bill_egp(p_home_id uuid)
returns table (
  cycle_start timestamptz,
  metered_kwh numeric,
  opening_applied_kwh numeric,
  total_kwh numeric,
  bill_egp numeric
)
language plpgsql stable security definer set search_path = public as $$
declare
  v_home public.homes%rowtype;
  v_cycle_start_utc timestamptz;
  v_cycle_end_utc timestamptz;
  v_metered numeric := 0;
  v_opening numeric := 0;
  v_total numeric := 0;
begin
  select * into v_home from public.homes where id = p_home_id;
  if not found then
    raise exception 'Home % not found', p_home_id;
  end if;

  -- The function is executable by every signed-in user, so it checks the
  -- caller itself: only the home owner or an admin reads a home's bill. The
  -- service role (auth.uid() is null) passes for server-side calls; anon is
  -- blocked by the EXECUTE revoke in section 8.
  if auth.uid() is not null and not is_admin() and v_home.owner_id is distinct from auth.uid() then
    raise exception 'Not allowed to read this home bill';
  end if;

  -- Cycle window and pricing live in home_cycle_bounds and price_kwh_egp, so the
  -- bill, the tips and the streak rule all read the same cycle and the same slabs.
  select b.cycle_start, b.cycle_end into v_cycle_start_utc, v_cycle_end_utc
  from public.home_cycle_bounds(p_home_id) b;

  select coalesce(sum(hs.energy_kwh), 0) into v_metered
  from public.hourly_summaries hs
  where hs.home_id = p_home_id
    and hs.hour_start >= v_cycle_start_utc
    and hs.hour_start < now();

  -- Handoff items 9 and 21: the opening reading applies only to the cycle it
  -- was recorded in, marked by opening_kwh_recorded_at. homes.created_at is the
  -- fallback for rows captured before that column existed.
  if v_home.opening_kwh_recorded_at is not null then
    if v_home.opening_kwh_recorded_at >= v_cycle_start_utc and v_home.opening_kwh_recorded_at < v_cycle_end_utc then
      v_opening := coalesce(v_home.opening_kwh, 0);
    end if;
  elsif v_home.created_at >= v_cycle_start_utc and v_home.created_at < v_cycle_end_utc then
    v_opening := coalesce(v_home.opening_kwh, 0);
  end if;

  v_total := v_metered + v_opening;

  return query select v_cycle_start_utc, v_metered, v_opening, v_total,
    public.price_kwh_egp(v_total);
end;
$$;

-- Handoff item 22 (revised 4 December 2026): the service charge is not the same on every
-- slab of a class, it depends on the kWh band. The earlier one-charge-per-class trigger is
-- removed; databases that already have it are cleaned here.
drop trigger if exists trg_consistent_tariff_service_charge on public.tariff_brackets;
drop function if exists public.enforce_consistent_tariff_service_charge();

-- Layer 2 arbitration: a CNN result above 0.75 wins, otherwise Layer 1 stands.
create or replace function public.arbitrate_disaggregation()
returns trigger
language plpgsql as $$
begin
  if new.cnn_state is not null and coalesce(new.cnn_confidence, 0) >= 0.75 then
    new.final_state := new.cnn_state;
    new.arbitration_source := 'layer2';
  else
    new.final_state := new.co_state;
    new.arbitration_source := 'layer1';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_arbitrate_disaggregation on public.disaggregation_results;
create trigger trg_arbitrate_disaggregation
  before insert or update on public.disaggregation_results
  for each row execute function public.arbitrate_disaggregation();

-- Complaint insert guard: only an admin sets status, assignment or points.
create or replace function public.guard_complaint_insert()
returns trigger
language plpgsql security definer set search_path = public as $$
declare v_role text := coalesce(
  (auth.jwt() -> 'app_metadata' ->> 'role'), 'user');
begin
  if v_role <> 'app_admin' then
    new.status := 'submitted';
    new.points_awarded := 0;
    new.assigned_to := null;
    new.confirmed_by := null;
    new.confirmed_at := null;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_guard_complaint_insert on public.complaints;
create trigger trg_guard_complaint_insert
  before insert on public.complaints
  for each row execute function public.guard_complaint_insert();

-- Complaint transitions, with the 50 points on fixed and the audit trail.
create or replace function public.handle_complaint_transition()
returns trigger
language plpgsql security definer set search_path = public as $$
declare v_role text := coalesce((auth.jwt() -> 'app_metadata' ->> 'role'), 'user');
begin
  if new.raised_by is distinct from old.raised_by or new.home_id is distinct from old.home_id then
    raise exception 'Cannot change raised_by or home_id on an existing complaint';
  end if;

  if v_role = 'technician' and (
    new.assigned_to is distinct from old.assigned_to or
    new.confirmed_by is distinct from old.confirmed_by or
    new.points_awarded is distinct from old.points_awarded
  ) then
    raise exception 'Technicians cannot modify assignment, confirmation, or points_awarded';
  end if;

  if old.status = 'fixed' then
    raise exception 'Fixed complaints are final and cannot change status';
  end if;

  if old.status = 'submitted' and new.status = 'in_progress' then
    if v_role <> 'app_admin' then
      raise exception 'Only app_admin can confirm and assign submitted complaints';
    end if;
    new.confirmed_by := auth.uid();
    new.confirmed_at := now();
  elsif old.status = 'in_progress' and new.status in ('fixed', 'rejected') then
    if v_role not in ('technician', 'app_admin') then
      raise exception 'Only technician or app_admin can close in_progress complaints';
    end if;
  elsif old.status <> new.status then
    raise exception 'Invalid transition % -> %', old.status, new.status;
  end if;

  if new.status = 'fixed' and old.status <> 'fixed' then
    new.points_awarded := 50;
    insert into public.points (user_id, home_id, source, complaint_id, points, idempotency_key)
    values (new.raised_by, new.home_id, 'complaint', new.id, 50, 'complaint:' || new.id::text)
    on conflict do nothing;
  elsif v_role <> 'app_admin' then
    -- Roles below admin can never set points. An admin's deliberate value
    -- stands instead of being overwritten with the old one.
    new.points_awarded := old.points_awarded;
  end if;

  if old.status is distinct from new.status then
    if public.notifications_enabled(new.raised_by, 'complaint_status') then
      insert into public.notifications (user_id, kind, title, body, ref_id)
      values (new.raised_by, 'complaint_status', 'Complaint status updated',
              'Status: ' || new.status::text, new.id);
    end if;

    insert into public.audit_log (actor_id, actor_role, action, target_table, target_id, before_state, after_state)
    values (auth.uid(), v_role, 'complaint_' || new.status::text, 'complaints', new.id,
            to_jsonb(old), to_jsonb(new));
  end if;
  return new;
end;
$$;

drop trigger if exists trg_complaint_transition on public.complaints;
create trigger trg_complaint_transition
  before update on public.complaints
  for each row execute function public.handle_complaint_transition();

-- Area alert approval: a notification to every home in the target area.
create or replace function public.handle_area_alert_approval()
returns trigger
language plpgsql security definer set search_path = public as $$
declare v_role text := coalesce((auth.jwt() -> 'app_metadata' ->> 'role'), 'user');
begin
  if old.status = 'draft' and new.status = 'approved' then
    if v_role <> 'app_admin' then
      raise exception 'Only app_admin can approve area alerts';
    end if;
    new.approved_by := auth.uid();
    new.approved_at := now();

    insert into public.notifications (user_id, kind, title, body, ref_id)
    select distinct h.owner_id, new.alert_type, new.title, new.body, new.id
    from public.homes h
    where h.distribution_area = new.distribution_area
      and public.notifications_enabled(h.owner_id, new.alert_type);

    insert into public.audit_log (actor_id, actor_role, action, target_table, target_id, before_state, after_state)
    values (auth.uid(), v_role, 'area_alert_approved', 'area_alerts', new.id,
            to_jsonb(old), to_jsonb(new));
  end if;
  return new;
end;
$$;

drop trigger if exists trg_area_alert_approval on public.area_alerts;
create trigger trg_area_alert_approval
  before update on public.area_alerts
  for each row execute function public.handle_area_alert_approval();

-- The calibration RPC the app calls: appliance, states and setup points in one
-- transaction. 001 defines none of this.
-- Callers must be authenticated end users. Calling this as service_role
-- fails on points.user_id not null, because auth.uid() is null for the
-- service role; it is granted to service_role above only so the service can
-- relay a user's own call, not to call it directly.
create or replace function public.save_calibrated_appliance_with_points(
  p_device_id uuid,
  p_home_id uuid,
  p_name text,
  p_kind public.appliance_kind,
  p_calibration_id uuid,
  p_states jsonb
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_app_id uuid;
  v_owner uuid;
  v_st jsonb;
begin
  select h.owner_id into v_owner
  from public.homes h
  join public.devices d on d.home_id = h.id
  where d.id = p_device_id and h.id = p_home_id;

  if v_owner is distinct from auth.uid() then
    raise exception 'Unauthorized device/home calibration';
  end if;

  -- Idempotent: re-running the wizard for the same device and appliance name
  -- reuses the existing appliance and re-records the states of this
  -- calibration instead of duplicating the appliance and re-awarding points.
  select a.id into v_app_id
  from public.appliances a
  where a.device_id = p_device_id and a.name = p_name and a.is_enabled
  limit 1;

  if v_app_id is null then
    insert into public.appliances (device_id, name, kind)
    values (p_device_id, p_name, p_kind)
    returning id into v_app_id;
  else
    update public.appliances set kind = p_kind where id = v_app_id;
    delete from public.appliance_states
    where appliance_id = v_app_id and calibration_id = p_calibration_id;
  end if;

  insert into public.appliance_states
    (appliance_id, calibration_id, state_label, is_off_state, active_power_w, reactive_power_var)
  values (v_app_id, p_calibration_id, 'OFF', true, 0, 0)
  on conflict (appliance_id, calibration_id) where is_off_state do nothing;

  if p_states is not null and jsonb_typeof(p_states) = 'array' then
    for v_st in select * from jsonb_array_elements(p_states)
    loop
      insert into public.appliance_states
        (appliance_id, calibration_id, state_label, is_off_state,
         active_power_w, reactive_power_var, power_factor)
      values (
        v_app_id,
        p_calibration_id,
        coalesce(v_st ->> 'state_label', 'ON'),
        false,
        coalesce((v_st ->> 'active_power_w')::numeric, 0),
        coalesce((v_st ->> 'reactive_power_var')::numeric, 0),
        (v_st ->> 'power_factor')::numeric
      );
    end loop;
  end if;

  insert into public.points (user_id, home_id, source, appliance_id, points, idempotency_key)
  values (auth.uid(), p_home_id, 'setup_labelling', v_app_id, 25,
          'setup:' || v_app_id::text)
  on conflict do nothing;

  return v_app_id;
end;
$$;

-- Tip response points, once per tip.
create or replace function public.award_tip_points(p_tip_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_tip public.tips%rowtype;
  v_owner uuid;
begin
  select * into v_tip from public.tips where id = p_tip_id;
  if not found then
    raise exception 'Tip % not found', p_tip_id;
  end if;

  -- Only the owner of the tip's home can act on it.
  select h.owner_id into v_owner from public.homes h where h.id = v_tip.home_id;
  if v_owner is distinct from auth.uid() then
    raise exception 'Not allowed to act on this tip';
  end if;

  -- Once per tip: a tip already acted on is a no-op.
  if v_tip.acted_on then
    return;
  end if;

  update public.tips set acted_on = true, acted_on_at = now() where id = p_tip_id;

  insert into public.points (user_id, home_id, source, points, idempotency_key)
  values (v_owner, v_tip.home_id, 'tip_response', 15, 'tip:' || p_tip_id::text)
  on conflict do nothing;
end;
$$;

-- ----------------------------------------------------------------------------
-- 6. The admin view the dashboard reads, now with the goal column
-- ----------------------------------------------------------------------------

drop view if exists admin_homes_overview;
create view admin_homes_overview
with (security_barrier = true) as
select
  h.id,
  h.owner_id,
  h.name,
  h.distribution_area,
  h.max_power_w,
  h.billing_cycle_start_day,
  h.monthly_goal_kwh,
  h.created_at
from homes h
where is_admin();
revoke all on admin_homes_overview from public, anon;
grant select on admin_homes_overview to authenticated;

-- ----------------------------------------------------------------------------
-- 7. Row-level security for the new tables
-- ----------------------------------------------------------------------------

alter table tips enable row level security;
alter table user_gamification enable row level security;
alter table badge_catalogue enable row level security;
alter table user_badges enable row level security;
alter table levels enable row level security;
alter table partner_rewards enable row level security;
alter table reward_redemptions enable row level security;
alter table area_alerts enable row level security;
alter table complaint_groups enable row level security;
alter table event_windows enable row level security;
alter table device_rate_limits enable row level security;
alter table notification_preferences enable row level security;

-- Tips are written server side (the tip engine and award_tip_points, both
-- security definer). A client reads its own home's tips and nothing more; the
-- table-level write revoke is in section 8.
create policy tips_owner_select on tips
  for select using (
    exists (select 1 from homes h where h.id = tips.home_id and h.owner_id = auth.uid())
  );

create policy gamification_self_select on user_gamification
  for select using (user_id = auth.uid());
create policy gamification_self_update on user_gamification
  for update using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy badge_catalogue_read on badge_catalogue
  for select using (true);

create policy user_badges_self_select on user_badges
  for select using (user_id = auth.uid());

create policy levels_read on levels
  for select using (true);

create policy partner_rewards_read on partner_rewards
  for select using (is_active = true);

create policy reward_redemptions_self_all on reward_redemptions
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

create policy area_alerts_read on area_alerts
  for select using (
    is_admin()
    or (
      status = 'approved'
      and exists (select 1 from homes h
                  where h.owner_id = auth.uid()
                    and h.distribution_area = area_alerts.distribution_area)
    )
  );
create policy area_alerts_admin_write on area_alerts
  for all using (is_admin()) with check (is_admin());

create policy complaint_groups_admin_all on complaint_groups
  for all using (is_admin()) with check (is_admin());
create policy complaint_groups_technician_select on complaint_groups
  for select using (
    exists (select 1 from complaints c
            where c.complaint_group_id = complaint_groups.id and c.assigned_to = auth.uid())
  );

-- event_windows holds raw reading copies, so the admin exception is removed:
-- "Admins never see raw readings, only summaries" (design doc section 5).
create policy event_windows_owner_select on event_windows
  for select using (
    exists (select 1 from homes h where h.id = event_windows.home_id and h.owner_id = auth.uid())
  );

create policy notification_preferences_self_all on notification_preferences
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- device_rate_limits has no policy on purpose: only the service role writes it.

-- ----------------------------------------------------------------------------
-- 7b. The enforcement and computation the doc promises (Phase B, 4 December 2026)
-- ----------------------------------------------------------------------------

-- Doc section 5: "A device has at most 8 enabled discrete appliances" and each
-- multi-state appliance has "off plus up to 3 active sub-states". The doc says
-- these are enforced in the database; nothing enforced them before.
create or replace function public.enforce_appliance_count_limit()
returns trigger
language plpgsql
set search_path = public
as $$
declare v_count integer;
begin
  if new.is_enabled and new.kind in ('single', 'multi_state') then
    -- Lock the device row first, so two concurrent calibrations on one device
    -- run this check one after the other and cannot both slip past the count.
    perform 1 from public.devices where id = new.device_id for update;
    select count(*) into v_count
    from public.appliances
    where device_id = new.device_id
      and is_enabled
      and kind in ('single', 'multi_state')
      and id <> new.id;
    if v_count >= 8 then
      raise exception 'A device has at most 8 enabled discrete appliances (design doc section 5)';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_appliance_count_limit on public.appliances;
create trigger trg_appliance_count_limit
  before insert or update on public.appliances
  for each row execute function public.enforce_appliance_count_limit();

create or replace function public.enforce_states_per_calibration_limit()
returns trigger
language plpgsql
set search_path = public
as $$
declare v_count integer;
begin
  if not new.is_off_state then
    -- Same reason: serialise concurrent writers on the appliance row.
    perform 1 from public.appliances where id = new.appliance_id for update;
    select count(*) into v_count
    from public.appliance_states
    where appliance_id = new.appliance_id
      and calibration_id = new.calibration_id
      and not is_off_state
      and superseded_at is null
      and id <> new.id;
    if v_count >= 3 then
      raise exception 'A calibration has at most 3 active sub-states plus OFF (design doc section 5)';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_states_per_calibration_limit on public.appliance_states;
create trigger trg_states_per_calibration_limit
  before insert or update on public.appliance_states
  for each row execute function public.enforce_states_per_calibration_limit();

-- Doc section 9: totals, level, streak and badges follow the points rows, so
-- no client ever writes them (the grant rules in section 8 rely on this).
-- Streak rule from the doc: consecutive Cairo days under the home's goal,
-- today excluded because it is still running; the daily goal is the monthly
-- goal divided by 30 (the doc names no daily share, this is the working value).
-- A day with no data breaks the streak. The outage freeze is not implemented
-- because Group 1 validation defines no outage flag yet; every freeze condition
-- in the doc depends on it (marked (check) in the doc).
create or replace function public.recompute_user_gamification(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_total integer;
  v_level uuid;
  v_home uuid;
  v_goal numeric;
  v_streak integer := 0;
  v_day date;
  v_kwh numeric;
  v_has_data boolean;
begin
  select coalesce(sum(p.points), 0) into v_total
  from public.points p where p.user_id = p_user_id;

  select l.id into v_level
  from public.levels l
  where l.min_points <= v_total
  order by l.min_points desc limit 1;

  select h.id, h.monthly_goal_kwh into v_home, v_goal
  from public.homes h where h.owner_id = p_user_id
  order by h.created_at limit 1;

  if v_goal is not null and v_goal > 0 then
    for i in 1..370 loop
      v_day := (now() at time zone 'Africa/Cairo')::date - i;
      select coalesce(sum(hs.energy_kwh), 0), count(*) > 0 into v_kwh, v_has_data
      from public.hourly_summaries hs
      where hs.home_id = v_home
        and hs.hour_start >= (v_day::timestamp at time zone 'Africa/Cairo')
        and hs.hour_start < ((v_day + 1)::timestamp at time zone 'Africa/Cairo');
      exit when not v_has_data;
      exit when v_kwh >= v_goal / 30.0;
      v_streak := v_streak + 1;
    end loop;
  end if;

  insert into public.user_gamification as ug
    (user_id, total_points, level_id, current_streak, longest_streak,
     streak_multiplier, last_evaluated_on, updated_at)
  values
    (p_user_id, v_total, v_level, v_streak, v_streak,
     least(2.0, 1.0 + 0.1 * v_streak), (now() at time zone 'Africa/Cairo')::date, now())
  on conflict (user_id) do update set
    total_points = excluded.total_points,
    level_id = excluded.level_id,
    current_streak = excluded.current_streak,
    longest_streak = greatest(ug.longest_streak, excluded.current_streak),
    streak_multiplier = excluded.streak_multiplier,
    last_evaluated_on = excluded.last_evaluated_on,
    updated_at = now();
end;
$$;

-- Badges with rules computable from the points rows and the streak. goal_met
-- and baseline_ace need a billing-cycle close evaluation that no job computes
-- yet, so they stay unawarded until that job exists.
create or replace function public.check_user_badges(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_setup integer;
  v_tips integer;
  v_streak integer;
  v_badge record;
begin
  select
    count(*) filter (where source = 'setup_labelling'),
    count(*) filter (where source = 'tip_response')
  into v_setup, v_tips
  from public.points where user_id = p_user_id;

  select coalesce(current_streak, 0) into v_streak
  from public.user_gamification where user_id = p_user_id;
  v_streak := coalesce(v_streak, 0);

  for v_badge in
    select b.* from public.badge_catalogue b
    where b.is_active
      and not exists (
        select 1 from public.user_badges ub
        where ub.user_id = p_user_id and ub.badge_id = b.id)
  loop
    if (v_badge.code = 'first_steps' and v_setup > 0)
       or (v_badge.code = 'first_saving' and v_tips > 0)
       or (v_badge.code = 'tip_master' and v_tips >= 10)
       or (v_badge.code = 'streak_7' and v_streak >= 7) then
      insert into public.user_badges (user_id, badge_id)
      values (p_user_id, v_badge.id)
      on conflict do nothing;
      if v_badge.points > 0 then
        insert into public.points (user_id, home_id, source, points, idempotency_key)
        select p_user_id, h.id, 'badge', v_badge.points, 'badge:' || v_badge.code
        from public.homes h where h.owner_id = p_user_id
        order by h.created_at limit 1
        on conflict do nothing;
      end if;
    end if;
  end loop;
end;
$$;

create or replace function public.trg_points_recompute_gamification()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.recompute_user_gamification(new.user_id);
  perform public.check_user_badges(new.user_id);
  return new;
end;
$$;

drop trigger if exists trg_points_recompute on public.points;
create trigger trg_points_recompute
  after insert on public.points
  for each row execute function public.trg_points_recompute_gamification();

-- Doc section 12: the results section measures acted tips "against each home's
-- own past". The doc does not define the window; 7 days before against 7 days
-- after is the working value, computed from hourly_summaries.
create or replace function public.compute_tip_meter_results(p_window_days integer default 7)
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_tip record;
  v_before numeric;
  v_after numeric;
  v_count integer := 0;
begin
  for v_tip in
    select t.id, t.home_id, t.acted_on_at
    from public.tips t
    where t.acted_on
      and t.meter_result_kwh is null
      and t.acted_on_at < now() - make_interval(days => p_window_days)
  loop
    select coalesce(sum(hs.energy_kwh), 0) / p_window_days into v_before
    from public.hourly_summaries hs
    where hs.home_id = v_tip.home_id
      and hs.hour_start >= v_tip.acted_on_at - make_interval(days => p_window_days)
      and hs.hour_start < v_tip.acted_on_at;

    select coalesce(sum(hs.energy_kwh), 0) / p_window_days into v_after
    from public.hourly_summaries hs
    where hs.home_id = v_tip.home_id
      and hs.hour_start >= v_tip.acted_on_at
      and hs.hour_start < v_tip.acted_on_at + make_interval(days => p_window_days);

    update public.tips
    set meter_result_kwh = round(v_before - v_after, 3),
        meter_window_start = v_tip.acted_on_at - make_interval(days => p_window_days),
        meter_window_end = v_tip.acted_on_at + make_interval(days => p_window_days)
    where id = v_tip.id;
    v_count := v_count + 1;
  end loop;
  return v_count;
end;
$$;

-- Per-appliance energy over a window, read from the per-appliance state map the
-- arbitration layer stores on every reading. The gap between one reading and the
-- next is capped at 15 seconds, the same cap the hourly rollup uses, so a device
-- that went offline does not invent energy. total_kwh is the sum over the named
-- appliances, so a share is a share of the power the solver attributed.
create or replace function public.appliance_energy_kwh(
  p_home_id uuid, p_from timestamptz, p_to timestamptz
)
returns table (appliance_name text, energy_kwh numeric, total_kwh numeric)
language sql stable security definer set search_path = public as $$
  with r as (
    select
      case when jsonb_typeof(dr.final_state) = 'object' then dr.final_state else '{}'::jsonb end as st,
      least(
        coalesce(
          lead(rd.recorded_at) over (partition by rd.device_id order by rd.recorded_at) - rd.recorded_at,
          interval '15 seconds'),
        interval '15 seconds') as iv
    from public.readings rd
    join public.disaggregation_results dr on dr.reading_id = rd.id
    where rd.home_id = p_home_id
      and rd.recorded_at >= p_from
      and rd.recorded_at < p_to
  ), per_appliance as (
    select e.key as appliance_name,
           sum(coalesce((e.value ->> 'power_w')::numeric, 0) * extract(epoch from r.iv)) / 3600.0 as energy_kwh
    from r, jsonb_each(r.st) e
    group by e.key
  )
  select p.appliance_name,
         round(p.energy_kwh, 4),
         round(sum(p.energy_kwh) over (), 4)
  from per_appliance p
  where p.energy_kwh > 0
  order by p.energy_kwh desc;
$$;

-- Rule 6 reads the same readings for the unexplained share.
create or replace function public.unattributed_share(p_home_id uuid, p_from timestamptz, p_to timestamptz)
returns table (unattributed_kwh numeric, measured_kwh numeric, share numeric)
language sql stable security definer set search_path = public as $$
  with r as (
    select dr.unattributed_power_w,
           rd.active_power_w,
           least(
             coalesce(
               lead(rd.recorded_at) over (partition by rd.device_id order by rd.recorded_at) - rd.recorded_at,
               interval '15 seconds'),
             interval '15 seconds') as iv
    from public.readings rd
    join public.disaggregation_results dr on dr.reading_id = rd.id
    where rd.home_id = p_home_id
      and rd.recorded_at >= p_from
      and rd.recorded_at < p_to
  )
  select
    round(coalesce(sum(greatest(r.unattributed_power_w, 0) * extract(epoch from r.iv)) / 3600.0, 0), 4),
    round(coalesce(sum(greatest(r.active_power_w, 0) * extract(epoch from r.iv)) / 3600.0, 0), 4),
    round(coalesce(sum(greatest(r.unattributed_power_w, 0) * extract(epoch from r.iv))
      / nullif(sum(greatest(r.active_power_w, 0) * extract(epoch from r.iv)), 0), 0), 4)
  from r;
$$;

create or replace function public.generate_tips(p_home_id uuid default null)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  -- Rule 1, standby creep (tune).
  c_standby_w        constant numeric := 100;
  c_standby_target_w constant numeric := 60;
  c_standby_hours    constant numeric := 20;
  c_standby_days     constant integer := 3;
  -- Rule 2, tariff cliff (tune).
  c_cliff_margin     constant numeric := 0.10;
  -- Rule 3, hungry appliance (tune).
  c_hungry_share     constant numeric := 0.40;
  c_hungry_saving    constant numeric := 0.06;
  -- Rule 4, goal pace (tune).
  c_goal_over        constant numeric := 0.05;
  -- Rule 6, mystery load (tune).
  c_mystery_share    constant numeric := 0.15;
  c_mystery_saving   constant numeric := 0.20;

  v_home         record;
  v_written      integer := 0;
  v_today        date := (now() at time zone 'Africa/Cairo')::date;
  v_cycle_start  timestamptz;
  v_cycle_end    timestamptz;
  v_days_total   numeric;
  v_days_elapsed numeric;
  v_metered      numeric;
  v_projection   numeric;
  v_baseline     numeric;
  v_baseline_at  timestamptz;
  v_device_id    uuid;
  v_boundary     numeric;
  v_class_boundary numeric;
  v_rate1        numeric;
  v_rate2        numeric;
  v_egp          numeric;
  v_n            numeric;
  v_saving       numeric;
  v_appliance    text;
  v_appliance_id uuid;
  v_kwh          numeric;
  v_app_total    numeric;
  v_share        numeric;
  v_prev_share   numeric;
  v_top          text;
  v_goal         numeric;
  v_budget       numeric;
  v_bill         numeric;
  v_gap_kwh      numeric;
  v_marginal     numeric;
  v_um           record;
begin
  for v_home in
    select h.id, h.monthly_goal_kwh, h.monthly_budget_egp
    from public.homes h
    where p_home_id is null or h.id = p_home_id
    order by h.id
  loop
    select b.cycle_start, b.cycle_end, b.days_total, b.days_elapsed
    into v_cycle_start, v_cycle_end, v_days_total, v_days_elapsed
    from public.home_cycle_bounds(v_home.id) b;

    select coalesce(sum(hs.energy_kwh), 0) into v_metered
    from public.hourly_summaries hs
    where hs.home_id = v_home.id
      and hs.hour_start >= v_cycle_start
      and hs.hour_start < now();

    v_projection := v_metered * v_days_total / v_days_elapsed;

    -- Rule 1: standby creep.
    if not exists (select 1 from public.tips t
                   where t.home_id = v_home.id and t.rule_id = 'standby_creep'
                     and t.shown_at >= v_cycle_start) then
      select b.active_power_w, b.recorded_at, b.device_id
      into v_baseline, v_baseline_at, v_device_id
      from public.baseline_history b
      join public.devices d on d.id = b.device_id
      where d.home_id = v_home.id
        and b.superseded_at is null
        and b.status = 'accepted'
      order by b.recorded_at desc
      limit 1;

      if found and v_baseline > c_standby_w
         and v_baseline_at <= now() - make_interval(days => c_standby_days) then
        v_saving := round((v_baseline - c_standby_target_w) * c_standby_hours * 30 / 1000.0, 3);
        insert into public.tips
          (home_id, device_id, rule_id, title, suggested_action,
           expected_saving_kwh, model_confidence)
        values (
          v_home.id, v_device_id, 'standby_creep',
          'Standby load is running the meter',
          format('Your home burns %s W while everything is off. Chargers, the set top box and the water cooler on standby add up. Unplug them tonight and watch the baseline drop.',
                 round(v_baseline)),
          v_saving, 0.6);
        v_written := v_written + 1;
      end if;
    end if;

    -- Rule 2: tariff cliff. Two kinds of boundary count. A slab boundary inside
    -- the class the total sits in changes the rate on the kWh above it only. A
    -- class boundary (100, 650 and 1000 kWh) reprices the whole month in the next
    -- band, so its saving is the real bill at the projected total minus the bill
    -- at the boundary itself.
    if v_projection > 0
       and not exists (select 1 from public.tips t
                       where t.home_id = v_home.id and t.rule_id = 'tariff_cliff'
                         and t.shown_at >= v_cycle_start) then
      select min(tb.class_min_kwh) - 1 into v_class_boundary
      from public.tariff_brackets tb
      where tb.effective_from <= v_today
        and (tb.effective_to is null or tb.effective_to >= v_today)
        and floor(v_projection) >= tb.class_min_kwh
        and (tb.class_max_kwh is null or floor(v_projection) <= tb.class_max_kwh);

      if coalesce(v_class_boundary, 0) > 0
         and v_projection > v_class_boundary
         and v_projection <= v_class_boundary * (1 + c_cliff_margin)
         and exists (select 1 from public.tariff_brackets tb
                     where tb.effective_from <= v_today
                       and (tb.effective_to is null or tb.effective_to >= v_today)) then
        v_n := round(v_projection - v_class_boundary, 1);
        v_saving := v_n;
        v_egp := round(public.price_kwh_egp(v_projection)
                       - public.price_kwh_egp(v_class_boundary), 3);
        insert into public.tips
          (home_id, rule_id, title, suggested_action, expected_saving_kwh,
           expected_saving_egp, model_confidence)
        values (
          v_home.id, 'tariff_cliff',
          'The next tariff slab is close',
          format('You are on track to pass the next tariff slab by about %s kWh. Passing %s kWh reprices the whole month in a higher band, about %s EGP more at this pace. A quieter weekend keeps the whole month cheaper.',
                 trim_scale(v_n), trim_scale(v_class_boundary), v_egp),
          v_saving, v_egp, 0.7);
        v_written := v_written + 1;
      else
        select s.from_kwh, s.prev_rate, s.rate_pt_per_kwh
        into v_boundary, v_rate1, v_rate2
        from (
          select tb.from_kwh, tb.rate_pt_per_kwh,
                 lag(tb.rate_pt_per_kwh) over (order by tb.from_kwh) as prev_rate
          from public.tariff_brackets tb
          where tb.effective_from <= v_today
            and (tb.effective_to is null or tb.effective_to >= v_today)
            and floor(v_projection) >= tb.class_min_kwh
            and (tb.class_max_kwh is null or floor(v_projection) <= tb.class_max_kwh)
        ) s
        where s.from_kwh > 0
          and s.from_kwh <= v_projection
          and s.prev_rate is not null
        order by s.from_kwh desc
        limit 1;

        if found and v_projection <= v_boundary * (1 + c_cliff_margin) then
          v_n := round(v_projection - v_boundary, 1);
          v_saving := v_n;
          v_egp := round((v_rate2 - v_rate1) / 100.0 * (v_projection - v_boundary), 3);
          insert into public.tips
            (home_id, rule_id, title, suggested_action, expected_saving_kwh,
             expected_saving_egp, model_confidence)
          values (
            v_home.id, 'tariff_cliff',
            'The next tariff slab is close',
            format('You are on track to pass the next tariff slab by about %s kWh. Every kWh past %s costs %s EGP instead of %s EGP. A quieter weekend keeps the whole month cheaper.',
                   trim_scale(v_n), trim_scale(v_boundary),
                   round(v_rate2 / 100.0, 2), round(v_rate1 / 100.0, 2)),
            v_saving, v_egp, 0.7);
          v_written := v_written + 1;
        end if;
      end if;
    end if;

    -- The largest attributed appliance over the last 7 days, used by rules 3 and 4.
    select a.appliance_name, a.energy_kwh, a.total_kwh
    into v_appliance, v_kwh, v_app_total
    from public.appliance_energy_kwh(v_home.id, now() - interval '7 days', now()) a
    order by a.energy_kwh desc
    limit 1;
    v_top := v_appliance;
    v_share := case when coalesce(v_app_total, 0) > 0 then v_kwh / v_app_total else 0 end;

    -- Rule 3: hungry appliance, only when its share is also rising week over week.
    if v_appliance is not null and v_share > c_hungry_share
       and not exists (select 1 from public.tips t
                       where t.home_id = v_home.id and t.rule_id = 'hungry_appliance'
                         and t.shown_at >= v_cycle_start) then
      select case when p.total_kwh > 0 then p.energy_kwh / p.total_kwh else 0 end
      into v_prev_share
      from public.appliance_energy_kwh(v_home.id, now() - interval '14 days', now() - interval '7 days') p
      where p.appliance_name = v_appliance
      limit 1;
      v_prev_share := coalesce(v_prev_share, 0);

      if v_share > v_prev_share then
        select ap.id into v_appliance_id
        from public.appliances ap
        join public.devices d on d.id = ap.device_id
        where d.home_id = v_home.id and ap.name = v_appliance
        limit 1;

        v_saving := round(v_kwh * c_hungry_saving, 3);
        insert into public.tips
          (home_id, appliance_id, rule_id, title, suggested_action,
           expected_saving_kwh, model_confidence)
        values (
          v_home.id, v_appliance_id, 'hungry_appliance',
          format('%s is eating your electricity', v_appliance),
          format('%s ate %s%% of your electricity this week. For an AC, one degree higher on the remote saves about 6%%. For anything else, check filters and door seals.',
                 v_appliance, round(v_share * 100)),
          v_saving, 0.55);
        v_written := v_written + 1;
      end if;
    end if;

    -- Rule 4: goal pace, at most once per cycle.
    v_goal := v_home.monthly_goal_kwh;
    if v_goal is not null and v_goal > 0
       and v_projection > v_goal * (1 + c_goal_over)
       and not exists (select 1 from public.tips t
                       where t.home_id = v_home.id and t.rule_id = 'goal_pace'
                         and t.shown_at >= v_cycle_start) then
      v_saving := round(v_projection - v_goal, 3);
      insert into public.tips
        (home_id, rule_id, title, suggested_action, expected_saving_kwh, model_confidence)
      values (
        v_home.id, 'goal_pace',
        'The month is heading over your goal',
        format('At this pace the month ends at %s kWh against your %s kWh goal. Cutting %s kWh is one fewer hour of %s a day.',
               round(v_projection), round(v_goal), round(v_projection - v_goal),
               coalesce(v_top, 'the largest load')),
        v_saving, 0.7);
      v_written := v_written + 1;
    end if;

    -- Rule 6: mystery load.
    select * into v_um
    from public.unattributed_share(v_home.id, now() - interval '7 days', now());

    if coalesce(v_um.measured_kwh, 0) > 0 and coalesce(v_um.share, 0) > c_mystery_share
       and not exists (select 1 from public.tips t
                       where t.home_id = v_home.id and t.rule_id = 'mystery_load'
                         and t.shown_at >= v_cycle_start) then
      v_saving := round(v_um.unattributed_kwh * c_mystery_saving, 3);
      insert into public.tips
        (home_id, rule_id, title, suggested_action, expected_saving_kwh, model_confidence)
      values (
        v_home.id, 'mystery_load',
        'Part of your load has no name',
        format('About %s%% of your power comes from something I cannot name. If it is the boiler or an outdoor unit, label it during quiet hours and I will track it properly.',
               round(v_um.share * 100)),
        v_saving, 0.4);
      v_written := v_written + 1;
    end if;

    -- Rule 5: budget guard, at most once per cycle. Skipped where no tariff rows
    -- are seeded, because pricing would raise.
    v_budget := v_home.monthly_budget_egp;
    if v_budget is not null and v_budget > 0 and v_projection > 0
       and exists (select 1 from public.tariff_brackets tb
                   where tb.effective_from <= v_today
                     and (tb.effective_to is null or tb.effective_to >= v_today))
       and not exists (select 1 from public.tips t
                       where t.home_id = v_home.id and t.rule_id = 'budget_guard'
                         and t.shown_at >= v_cycle_start) then
      v_bill := public.price_kwh_egp(v_projection);
      if v_bill > v_budget then
        -- The gap is converted at the marginal rate of the slab the projection
        -- sits in. Working value: the bill is a step function, so the exact kWh
        -- that lands on the budget is not worth a search for a tip.
        select tb.rate_pt_per_kwh / 100.0 into v_marginal
        from public.tariff_brackets tb
        where tb.effective_from <= v_today
          and (tb.effective_to is null or tb.effective_to >= v_today)
          and floor(v_projection) >= tb.class_min_kwh
          and (tb.class_max_kwh is null or floor(v_projection) <= tb.class_max_kwh)
          and v_projection > tb.from_kwh
        order by tb.from_kwh desc
        limit 1;

        v_gap_kwh := case when coalesce(v_marginal, 0) > 0
                          then ceil((v_bill - v_budget) / v_marginal)
                          else 0 end;

        insert into public.tips
          (home_id, rule_id, title, suggested_action, expected_saving_kwh,
           expected_saving_egp, model_confidence)
        values (
          v_home.id, 'budget_guard',
          'The bill is heading over your budget',
          format('The meter is heading for %s EGP against your %s EGP budget. Shifting %s kWh keeps you inside it.',
                 round(v_bill, 2), round(v_budget, 2), v_gap_kwh),
          v_gap_kwh, round(v_bill - v_budget, 3), 0.7);
        v_written := v_written + 1;
      end if;
    end if;
  end loop;

  return v_written;
end;
$$;

-- Handoff item 12: "the system attaches voltage readings and outage flags from
-- the time of the complaint". The doc names no column, so the copy is a jsonb
-- summary of the hour before filing (window is a working value, not the doc's).
alter table complaints add column if not exists attached_readings jsonb;

create or replace function public.attach_complaint_context()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  select jsonb_build_object(
      'window_minutes', 60,
      'samples', count(*),
      'voltage_min', min(r.voltage_v),
      'voltage_max', max(r.voltage_v),
      'voltage_avg', round(avg(r.voltage_v)::numeric, 1),
      'power_max_w', max(r.active_power_w))
  into new.attached_readings
  from public.readings r
  where r.home_id = new.home_id
    and r.recorded_at between new.created_at - interval '1 hour' and new.created_at;

  new.attached_readings := coalesce(new.attached_readings, '{}'::jsonb) || jsonb_build_object(
    'outage_flags', (
      select count(*) from public.flagged_readings fr
      where fr.home_id = new.home_id
        and fr.received_at between new.created_at - interval '1 hour' and new.created_at));
  return new;
end;
$$;

drop trigger if exists trg_complaint_attach_context on public.complaints;
create trigger trg_complaint_attach_context
  before insert on public.complaints
  for each row execute function public.attach_complaint_context();

-- Handoff item 12: one private bucket for complaint photos, images only, 2 MB
-- each, and at most 3 photos per complaint (decided on 4 December 2026). A photo
-- lives under a folder named by the complaint id, so the cap counts the objects
-- in that folder. The guard is a trigger on storage.objects, so it holds for any
-- client, including a manual upload from the dashboard. Skipped where the
-- storage schema does not exist (local runs).

-- The count guard itself lives in public so it can be tested without the storage
-- schema; 003 attaches it to storage.objects below when that schema exists.
create or replace function public.enforce_complaint_photo_cap()
returns trigger
language plpgsql security definer set search_path = public as $$
declare
  v_count integer;
begin
  if new.bucket_id is distinct from 'complaint-photos' then
    return new;
  end if;

  select count(*) into v_count
  from storage.objects o
  where o.bucket_id = 'complaint-photos'
    and (storage.foldername(o.name))[1] = (storage.foldername(new.name))[1];

  if v_count >= 3 then
    raise exception 'A complaint can hold at most 3 photos';
  end if;

  return new;
end;
$$;
do $$
begin
  if exists (select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values ('complaint-photos', 'complaint-photos', false, 2097152,
            array['image/jpeg', 'image/png', 'image/webp'])
    on conflict (id) do nothing;

    execute $policy$
      drop policy if exists complaint_photos_insert on storage.objects
    $policy$;
    execute $policy$
      create policy complaint_photos_insert on storage.objects
      for insert to authenticated
      with check (
        bucket_id = 'complaint-photos'
        and exists (
          select 1 from public.complaints c
          where c.id::text = (storage.foldername(name))[1]
            and c.raised_by = auth.uid()))
    $policy$;

    execute $cap$
      drop trigger if exists trg_complaint_photo_cap on storage.objects
    $cap$;
    execute $cap$
      create trigger trg_complaint_photo_cap
        before insert on storage.objects
        for each row execute function public.enforce_complaint_photo_cap()
    $cap$;

    execute $policy$
      drop policy if exists complaint_photos_select on storage.objects
    $policy$;
    execute $policy$
      create policy complaint_photos_select on storage.objects
      for select to authenticated
      using (
        bucket_id = 'complaint-photos'
        and exists (
          select 1 from public.complaints c
          where c.id::text = (storage.foldername(name))[1]
            and (c.raised_by = auth.uid() or c.assigned_to = auth.uid() or public.is_admin())))
    $policy$;
  end if;
end;
$$;

-- Handoff items 11 and 25: a technician reads the home and the devices of the
-- complaint assigned to them (decided yes on 4 December 2026).
create policy homes_technician_select on homes
  for select using (
    exists (select 1 from complaints c
            where c.home_id = homes.id and c.assigned_to = auth.uid()));

create policy devices_technician_select on devices
  for select using (
    exists (select 1 from complaints c
            where c.home_id = devices.home_id and c.assigned_to = auth.uid()));

-- ----------------------------------------------------------------------------
-- 8. Explicit privilege baseline and function EXECUTE rules
--
-- The table grants below are point-in-time: they cover the tables that exist
-- when this file runs. If the project does not have auto-grant on, every
-- future table needs its own grant statements in a later migration.
-- ----------------------------------------------------------------------------

-- Project settings this file assumes: Data API ON, "Grant API access to new
-- tables automatically" ON, "Enable RLS on new tables automatically" OFF. The
-- explicit grants below make the API work even if auto-grant is ever turned
-- off. The protective revokes from 001 and 002 are re-applied after them, so
-- nothing here widens what a client role can do; RLS policies still decide
-- which rows a role can reach.
grant usage on schema public to anon, authenticated, service_role;
grant select, insert, update, delete on all tables in schema public to authenticated, service_role;
grant usage on all sequences in schema public to authenticated, service_role;

-- Re-applied protections from 001 and 002, plus the write rules of this file.
revoke insert, update, delete on points from authenticated, anon;
revoke insert, update, delete on notifications from authenticated, anon;
grant update (read_at) on notifications to authenticated;
revoke insert on audit_log from authenticated, anon;
-- audit_log is immutable for every role, including the service role (the
-- triggers and Edge Functions only ever insert it).
revoke update, delete on audit_log from public, anon, authenticated, service_role;
revoke all on tariff_brackets from anon;
revoke insert, update, delete on tips from authenticated, anon;
-- appliances and appliance_states are written by the guided-setup RPC only.
revoke insert, update, delete on appliances from authenticated, anon;
revoke insert, update, delete on appliance_states from authenticated, anon;
-- Gamification totals, streaks and levels are computed server side; a user
-- can change only their own nickname.
revoke insert, update, delete on user_gamification from authenticated, anon;
grant update (nickname) on user_gamification to authenticated;
revoke all on admin_homes_overview from public, anon;
grant select on admin_homes_overview to authenticated;
revoke all on admin_flagged_summary from public, anon;
grant select on admin_flagged_summary to authenticated;

-- Postgres grants EXECUTE on new functions to PUBLIC by default. Scheduled
-- and service-only functions are closed to every client role; the three RPCs
-- the app calls stay open to authenticated users and check the caller inside.
revoke execute on function public.register_request(uuid, integer) from public, anon, authenticated;
revoke execute on function public.capture_event_windows(integer) from public, anon, authenticated;
revoke execute on function public.rollup_hourly_summaries_25h() from public, anon, authenticated;
revoke execute on function public.cleanup_old_readings_30d(integer) from public, anon, authenticated;
revoke execute on function public.cleanup_old_readings() from public, anon, authenticated;
revoke execute on function public.calculate_home_cycle_bill_egp(uuid) from public, anon;
revoke execute on function public.save_calibrated_appliance_with_points(uuid, uuid, text, public.appliance_kind, uuid, jsonb) from public, anon;
revoke execute on function public.award_tip_points(uuid) from public, anon;

-- Revoking the default PUBLIC grant also removes it for roles with no explicit
-- grant, so the callers are granted back by name: the service role runs
-- register_request from ingest-telemetry (and the scheduled functions when the
-- schedule runs as the service role), and the app calls the three RPCs as
-- authenticated. Each of the three checks the caller inside the body.
grant execute on function public.register_request(uuid, integer) to service_role;
grant execute on function public.capture_event_windows(integer) to service_role;
grant execute on function public.rollup_hourly_summaries_25h() to service_role;
grant execute on function public.cleanup_old_readings_30d(integer) to service_role;
grant execute on function public.cleanup_old_readings() to service_role;
grant execute on function public.calculate_home_cycle_bill_egp(uuid) to authenticated, service_role;
grant execute on function public.save_calibrated_appliance_with_points(uuid, uuid, text, public.appliance_kind, uuid, jsonb) to authenticated, service_role;
grant execute on function public.award_tip_points(uuid) to authenticated, service_role;

-- The Phase B computation functions run from triggers, cron or the service
-- role, never from a client.
revoke execute on function public.recompute_user_gamification(uuid) from public, anon, authenticated;
revoke execute on function public.check_user_badges(uuid) from public, anon, authenticated;
revoke execute on function public.compute_tip_meter_results(integer) from public, anon, authenticated;
revoke execute on function public.generate_tips(uuid) from public, anon, authenticated;
revoke execute on function public.price_kwh_egp(numeric) from public, anon, authenticated;
revoke execute on function public.home_cycle_bounds(uuid) from public, anon, authenticated;
revoke execute on function public.appliance_energy_kwh(uuid, timestamptz, timestamptz) from public, anon, authenticated;
revoke execute on function public.unattributed_share(uuid, timestamptz, timestamptz) from public, anon, authenticated;
grant execute on function public.recompute_user_gamification(uuid) to service_role;
grant execute on function public.check_user_badges(uuid) to service_role;
grant execute on function public.compute_tip_meter_results(integer) to service_role;
grant execute on function public.generate_tips(uuid) to service_role;
grant execute on function public.price_kwh_egp(numeric) to service_role;
grant execute on function public.home_cycle_bounds(uuid) to service_role;
grant execute on function public.appliance_energy_kwh(uuid, timestamptz, timestamptz) to service_role;
grant execute on function public.unattributed_share(uuid, timestamptz, timestamptz) to service_role;

commit;
