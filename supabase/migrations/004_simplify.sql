-- ============================================================================
-- EcoWatt migration 004: the simplified project
--
-- Runs after 001, 002 and 003. The full list of changes and the reasons are in
-- docs/06-data-model.md section 5. In short:
--   * 8-second readings on the Supabase Free plan, kept 60 days.
--   * Step-change appliance detection in the ingest Edge Function writes
--     appliance_events. The combination solver tables (disaggregation_results,
--     its CNN arbitration trigger) and baseline_history are dropped.
--   * Nightly data checks (Groups 2 to 4 and unusual use) and nightly awards.
--   * Forecast, monthly report and leaderboard views.
--   * Push tokens, news feeds, meter pairing by the installing technician, the
--     admin tariff editor, and reward redemption through a function.
--
-- Detection parameters (on threshold, maximum power, minimum on and off
-- durations) follow goruck/nilm by Lindo St. Angel (MIT licence), ml/common.py.
--
-- Cairo time decides every day and month boundary. Numbers marked (tune) are
-- starting values from the docs, to adjust on the bench and in the first weeks.
-- ============================================================================

begin;

-- ----------------------------------------------------------------------------
-- 1. New enum values. Postgres cannot use a new enum value inside the
--    transaction that adds it, so below they are only compared as text inside
--    plpgsql bodies, which run after this migration has committed.
-- ----------------------------------------------------------------------------
alter type complaint_category add value if not exists 'meter_installation';

alter type flag_reason_code add value if not exists 'gap';
alter type flag_reason_code add value if not exists 'house_outage';
alter type flag_reason_code add value if not exists 'device_offline';
alter type flag_reason_code add value if not exists 'clock_jump';
alter type flag_reason_code add value if not exists 'stuck_value';
alter type flag_reason_code add value if not exists 'spike_burst';
alter type flag_reason_code add value if not exists 'drift';
alter type flag_reason_code add value if not exists 'flat_zero';
alter type flag_reason_code add value if not exists 'sum_exceeds_total';
alter type flag_reason_code add value if not exists 'fake_saving';

-- ----------------------------------------------------------------------------
-- 2. Readings: one row per meter per 8 seconds, with the peak of the window.
-- ----------------------------------------------------------------------------
alter table readings add column if not exists max_power_w numeric;
alter table readings drop constraint if exists readings_max_not_below_mean;
alter table readings add constraint readings_max_not_below_mean
  check (max_power_w is null or max_power_w >= active_power_w);

-- The unique (device_id, recorded_at) constraint already gives this index.
drop index if exists readings_device_time_idx;

alter table event_windows add column if not exists max_power_w numeric;

-- ----------------------------------------------------------------------------
-- 3. The combination solver and its two layers are replaced by step-change
--    detection, so their tables and trigger go.
-- ----------------------------------------------------------------------------
drop trigger if exists trg_arbitrate_disaggregation on disaggregation_results;
drop function if exists arbitrate_disaggregation();
drop table if exists disaggregation_results;
drop table if exists baseline_history;

-- ----------------------------------------------------------------------------
-- 4. Appliances: detection parameters and a limit of 5 per meter.
-- ----------------------------------------------------------------------------
alter table appliances add column if not exists on_threshold_w numeric
  check (on_threshold_w is null or on_threshold_w > 0);
-- Defaults are goruck/nilm's values for "anything else" (heater, iron, fan).
alter table appliances add column if not exists min_on_s integer not null default 16
  check (min_on_s >= 0);
alter table appliances add column if not exists min_off_s integer not null default 16
  check (min_off_s >= 0);

-- One limit replaces the old 8-appliance and 4-state checks: more saved jumps
-- mean more near-matches, so a meter keeps at most 5 enabled appliances.
create or replace function public.enforce_appliance_count_limit()
returns trigger
language plpgsql
set search_path = public
as $$
declare v_count integer;
begin
  if new.is_enabled then
    -- Lock the device row so two setups on one meter are checked one at a time.
    perform 1 from public.devices where id = new.device_id for update;
    select count(*) into v_count
    from public.appliances
    where device_id = new.device_id and is_enabled and id <> new.id;
    if v_count >= 5 then
      raise exception 'A meter has at most 5 enabled appliances';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_states_per_calibration_limit on appliance_states;
drop function if exists public.enforce_states_per_calibration_limit();

-- ----------------------------------------------------------------------------
-- 5. appliance_events: one row each time an appliance switches on, closed when
--    it switches off. Written by the ingest function (service role).
-- ----------------------------------------------------------------------------
create table if not exists appliance_events (
  id           uuid primary key default gen_random_uuid(),
  appliance_id uuid not null references appliances (id) on delete cascade,
  state_id     uuid references appliance_states (id) on delete set null,
  device_id    uuid not null references devices (id) on delete cascade,
  home_id      uuid not null references homes (id) on delete cascade,
  on_at        timestamptz not null,
  off_at       timestamptz,
  avg_power_w  numeric not null check (avg_power_w > 0),
  energy_kwh   numeric generated always as (
                 case when off_at is null then null
                      else round(avg_power_w * extract(epoch from (off_at - on_at)) / 3600000.0, 6) end
               ) stored,
  created_at   timestamptz not null default now(),
  check (off_at is null or off_at >= on_at)
);

-- An appliance is on at most once at a time.
create unique index if not exists appliance_events_one_open_idx
  on appliance_events (appliance_id) where off_at is null;
create index if not exists appliance_events_device_time_idx
  on appliance_events (device_id, on_at desc);
create index if not exists appliance_events_home_time_idx
  on appliance_events (home_id, on_at desc);

-- ----------------------------------------------------------------------------
-- 6. Live status: the appliances on now and the unexplained remainder.
-- ----------------------------------------------------------------------------
alter table device_live_status add column if not exists unknown_power_w numeric not null default 0;
alter table device_live_status add column if not exists level_w numeric;
alter table device_live_status add column if not exists level_var numeric;
alter table device_live_status add column if not exists change_at timestamptz;
comment on column device_live_status.final_state is
  'Appliances on now, keyed by name: {"Kettle": {"appliance_id": "...", "state": "ON", "power_w": 2000, "on_at": "..."}}';
comment on column device_live_status.level_w is
  'The step detector''s last stable power level, so the next upload carries on from it';
comment on column device_live_status.level_var is
  'Reactive power at that level, for telling apart two appliances with similar jumps';
comment on column device_live_status.change_at is
  'When the power started to move away from the level; a switch confirmed in the next upload keeps this time';

-- ----------------------------------------------------------------------------
-- 7. Hourly totals keep the peak and the number of rows, so the monthly report
--    and the forecast work after the raw rows are gone.
-- ----------------------------------------------------------------------------
alter table hourly_summaries add column if not exists max_power_w numeric;
alter table hourly_summaries add column if not exists reading_count integer not null default 0;

-- ----------------------------------------------------------------------------
-- 8. Nightly findings are written once per meter, code, day and start time,
--    so running the checks twice adds nothing.
-- ----------------------------------------------------------------------------
alter table flagged_readings add column if not exists check_day date;
create unique index if not exists flagged_readings_daily_once_idx
  on flagged_readings (device_id, reason_code, check_day, device_recorded_at)
  where check_day is not null;
create index if not exists flagged_readings_home_day_idx
  on flagged_readings (home_id, check_day) where check_day is not null;

-- Same for nightly notifications.
alter table notifications add column if not exists dedupe_key text;
create unique index if not exists notifications_once_idx
  on notifications (user_id, dedupe_key) where dedupe_key is not null;

-- ----------------------------------------------------------------------------
-- 9. New tables: push tokens, news feeds and items.
-- ----------------------------------------------------------------------------
create table if not exists push_tokens (
  token      text primary key check (token <> ''),
  user_id    uuid not null references auth.users (id) on delete cascade,
  platform   text not null check (platform in ('android', 'ios', 'web')),
  updated_at timestamptz not null default now()
);
create index if not exists push_tokens_user_idx on push_tokens (user_id);

create table if not exists news_feeds (
  id              uuid primary key default gen_random_uuid(),
  name            text not null,
  url             text not null unique check (url ~* '^https?://'),
  is_active       boolean not null default true,
  last_fetched_at timestamptz,
  last_error      text,
  created_at      timestamptz not null default now()
);

create table if not exists news_items (
  id               uuid primary key default gen_random_uuid(),
  feed_id          uuid references news_feeds (id) on delete set null,
  title            text not null,
  link             text not null unique,
  summary          text,
  published_at     timestamptz,
  matched_keywords text[] not null default '{}',
  language         text not null check (language in ('ar', 'en')),
  fetched_at       timestamptz not null default now()
);
create index if not exists news_items_fetched_idx on news_items (fetched_at desc);

-- Redemptions carry the app's request id, so a retried tap spends once.
alter table reward_redemptions add column if not exists request_id uuid;
create unique index if not exists reward_redemptions_request_idx
  on reward_redemptions (user_id, request_id) where request_id is not null;

-- ----------------------------------------------------------------------------
-- 10. Cairo days, cycles and prices. Every function takes the moment it works
--     on, so the tests can pin it and the nightly jobs can work on yesterday.
-- ----------------------------------------------------------------------------
create or replace function public.cairo_day_bounds(p_day date)
returns table (day_start timestamptz, day_end timestamptz)
language sql stable set search_path = public as $$
  select (p_day::timestamp) at time zone 'Africa/Cairo',
         ((p_day + 1)::timestamp) at time zone 'Africa/Cairo';
$$;

drop function if exists public.home_cycle_bounds(uuid);
create function public.home_cycle_bounds(p_home_id uuid, p_at timestamptz default now())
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

  v_cairo_now := p_at at time zone 'Africa/Cairo';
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
  -- A cycle that started an hour ago would divide by almost zero, so elapsed
  -- time floors at one hour.
  days_elapsed := greatest(extract(epoch from (p_at - cycle_start)) / 86400.0, 1.0 / 24);
  return next;
end;
$$;

-- Prices any kWh total with the tariff rows in force on p_on (default today in
-- Cairo): the class comes from the whole kWh of the total, every block of that
-- class is charged from zero, and the service charge comes from the band that
-- holds the total. The bill, the tips, the projection and the report all price
-- through here, so they cannot disagree.
drop function if exists public.price_kwh_egp(numeric);
create function public.price_kwh_egp(p_kwh numeric, p_on date default null)
returns numeric
language plpgsql stable security definer set search_path = public as $$
declare
  v_on date := coalesce(p_on, (now() at time zone 'Africa/Cairo')::date);
  v_total numeric := coalesce(p_kwh, 0);
  v_n integer := floor(coalesce(p_kwh, 0))::int;
  v_kwh_cost numeric := 0;
  v_band integer;
  v_service numeric;
  v_rows integer;
begin
  select count(*) into v_rows
  from public.tariff_brackets tb
  where tb.effective_from <= v_on
    and (tb.effective_to is null or tb.effective_to >= v_on)
    and v_n >= tb.class_min_kwh
    and (tb.class_max_kwh is null or v_n <= tb.class_max_kwh);

  if v_rows = 0 then
    raise exception 'No tariff rows in force for % kWh on %', v_total, v_on;
  end if;

  select count(*), min(tb.service_charge_egp) into v_band, v_service
  from public.tariff_brackets tb
  where tb.effective_from <= v_on
    and (tb.effective_to is null or tb.effective_to >= v_on)
    and v_n >= tb.class_min_kwh
    and (tb.class_max_kwh is null or v_n <= tb.class_max_kwh)
    and (tb.from_kwh < v_n or tb.from_kwh = 0)
    and (tb.to_kwh is null or v_n <= tb.to_kwh);

  if v_band <> 1 then
    raise exception 'Tariff bands for % kWh on % match % rows, expected exactly 1', v_total, v_on, v_band;
  end if;

  select coalesce(sum(
    greatest(0, least(v_total, coalesce(tb.to_kwh, v_total)) - tb.from_kwh) * (tb.rate_pt_per_kwh / 100.0)
  ), 0) into v_kwh_cost
  from public.tariff_brackets tb
  where tb.effective_from <= v_on
    and (tb.effective_to is null or tb.effective_to >= v_on)
    and v_n >= tb.class_min_kwh
    and (tb.class_max_kwh is null or v_n <= tb.class_max_kwh)
    and v_total > tb.from_kwh;

  return round(coalesce(v_service, 0) + v_kwh_cost, 2);
end;
$$;

-- The opening reading applies only in the cycle it was recorded in.
create or replace function public.opening_kwh_in_cycle(
  p_home public.homes, p_cycle_start timestamptz, p_cycle_end timestamptz)
returns numeric
language sql stable set search_path = public as $$
  select case
    when coalesce(p_home.opening_kwh_recorded_at, p_home.created_at) >= p_cycle_start
     and coalesce(p_home.opening_kwh_recorded_at, p_home.created_at) < p_cycle_end
    then coalesce(p_home.opening_kwh, 0)
    else 0 end;
$$;

drop function if exists public.calculate_home_cycle_bill_egp(uuid);
create function public.calculate_home_cycle_bill_egp(p_home_id uuid, p_at timestamptz default now())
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
  v_start timestamptz;
  v_end timestamptz;
  v_metered numeric := 0;
  v_opening numeric := 0;
begin
  select * into v_home from public.homes where id = p_home_id;
  if not found then
    raise exception 'Home % not found', p_home_id;
  end if;

  -- Only the home owner or an admin reads a home's bill. Server-side callers
  -- (no signed-in user) pass; anonymous callers have no EXECUTE right.
  if auth.uid() is not null and not public.is_admin() and v_home.owner_id is distinct from auth.uid() then
    raise exception 'Not allowed to read this home bill';
  end if;

  select b.cycle_start, b.cycle_end into v_start, v_end
  from public.home_cycle_bounds(p_home_id, p_at) b;

  select coalesce(sum(hs.energy_kwh), 0) into v_metered
  from public.hourly_summaries hs
  where hs.home_id = p_home_id
    and hs.hour_start >= v_start
    and hs.hour_start < p_at;

  v_opening := public.opening_kwh_in_cycle(v_home, v_start, v_end);

  return query select v_start, v_metered, v_opening, v_metered + v_opening,
    public.price_kwh_egp(v_metered + v_opening, (p_at at time zone 'Africa/Cairo')::date);
end;
$$;

-- ----------------------------------------------------------------------------
-- 11. Hourly rollup of 8-second rows, and retention.
-- ----------------------------------------------------------------------------

-- Each row is the average of the window that starts at recorded_at, so it
-- counts for the time to the next row, at most 8 seconds. A missing row is
-- never filled in, and 1-second rows on a paid plan would count 1 second each.
-- The last 25 hours are recomputed every hour, so late rows are counted.
drop function if exists public.rollup_hourly_summaries_25h();
create function public.rollup_hourly_summaries_25h(p_now timestamptz default now())
returns integer
language plpgsql security definer set search_path = public as $$
declare v_count integer;
begin
  with ordered as (
    select device_id, home_id, recorded_at, active_power_w,
           coalesce(max_power_w, active_power_w) as peak_w,
           lead(recorded_at) over (partition by device_id order by recorded_at) as next_at
    from public.readings
    where recorded_at >= date_trunc('hour', p_now - interval '25 hours', 'UTC')
  ), rows as (
    select device_id, home_id,
           date_trunc('hour', recorded_at, 'UTC') as hour_start,
           active_power_w
             * least(coalesce(extract(epoch from (next_at - recorded_at)), 8), 8)
             / 3600000.0 as kwh,
           peak_w
    from ordered
  ), upserted as (
    insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh, max_power_w, reading_count)
    select device_id, home_id, hour_start, sum(kwh), max(peak_w), count(*)
    from rows
    group by device_id, home_id, hour_start
    on conflict (device_id, hour_start) do update
      set energy_kwh = excluded.energy_kwh,
          max_power_w = excluded.max_power_w,
          reading_count = excluded.reading_count
    returning 1
  )
  select count(*) into v_count from upserted;
  return v_count;
end;
$$;

-- Raw rows are kept 60 days (Free plan). Hourly totals stay for good. Deletes
-- run in batches so one batch never holds the table long.
drop function if exists public.cleanup_old_readings();
drop function if exists public.cleanup_old_readings_30d(integer);
create function public.cleanup_old_readings(p_batch integer default 50000, p_now timestamptz default now())
returns integer
language plpgsql security definer set search_path = public as $$
declare
  v_total integer := 0;
  v_n integer;
begin
  for i in 1..40 loop
    with old as (
      select id from public.readings
      where recorded_at < p_now - interval '60 days'
      order by recorded_at
      limit p_batch
    )
    delete from public.readings r using old where r.id = old.id;
    get diagnostics v_n = row_count;
    v_total := v_total + v_n;
    exit when v_n < p_batch;
  end loop;
  return v_total;
end;
$$;

-- News items are kept 90 days.
create or replace function public.cleanup_old_news(p_now timestamptz default now())
returns integer
language plpgsql security definer set search_path = public as $$
declare v_n integer;
begin
  delete from public.news_items where fetched_at < p_now - interval '90 days';
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;

-- ----------------------------------------------------------------------------
-- 12. Functions that read appliance_events.
-- ----------------------------------------------------------------------------

-- Copies the raw rows 2 minutes either side of every appliance switch, so they
-- survive the 60-day retention as training data for a future model. final_state
-- lists the appliances that were on at that row.
drop function if exists public.capture_event_windows(integer);
create function public.capture_event_windows(p_now timestamptz default now(), p_days integer default 2)
returns integer
language plpgsql security definer set search_path = public as $$
declare v_count integer;
begin
  with switches as (
    select device_id, on_at as at from public.appliance_events
    where on_at >= p_now - make_interval(days => p_days)
    union
    select device_id, off_at from public.appliance_events
    where off_at is not null and off_at >= p_now - make_interval(days => p_days)
  ), picked as (
    select distinct on (r.id) r.*
    from public.readings r
    join switches s on s.device_id = r.device_id
     and r.recorded_at between s.at - interval '2 minutes' and s.at + interval '2 minutes'
    order by r.id
  ), inserted as (
    insert into public.event_windows (device_id, home_id, reading_id, recorded_at, active_power_w,
                                      max_power_w, reactive_power_var, voltage_v, power_factor, final_state)
    select p.device_id, p.home_id, p.id, p.recorded_at, p.active_power_w, p.max_power_w,
           p.reactive_power_var, p.voltage_v, p.power_factor,
           (select coalesce(jsonb_agg(a.name order by a.name), '[]'::jsonb)
              from public.appliance_events e
              join public.appliances a on a.id = e.appliance_id
             where e.device_id = p.device_id
               and e.on_at <= p.recorded_at
               and (e.off_at is null or e.off_at > p.recorded_at))
    from picked p
    on conflict (reading_id) do nothing
    returning 1
  )
  select count(*) into v_count from inserted;
  return v_count;
end;
$$;

-- Energy per named appliance over a window, from its events. An event still
-- open counts up to now. total_kwh is the sum over the named appliances.
create or replace function public.appliance_energy_kwh(
  p_home_id uuid, p_from timestamptz, p_to timestamptz
)
returns table (appliance_name text, energy_kwh numeric, total_kwh numeric)
language sql stable security definer set search_path = public as $$
  with spans as (
    select a.name as appliance_name, e.avg_power_w,
           greatest(e.on_at, p_from) as s,
           least(coalesce(e.off_at, now()), p_to) as f
    from public.appliance_events e
    join public.appliances a on a.id = e.appliance_id
    where e.home_id = p_home_id
      and e.on_at < p_to
      and coalesce(e.off_at, now()) > p_from
  ), per_appliance as (
    select appliance_name,
           sum(avg_power_w * extract(epoch from (f - s))) / 3600000.0 as energy_kwh
    from spans
    where f > s
    group by appliance_name
  )
  select p.appliance_name,
         round(p.energy_kwh, 4),
         round(sum(p.energy_kwh) over (), 4)
  from per_appliance p
  where p.energy_kwh > 0
  order by p.energy_kwh desc;
$$;

-- The share of measured energy that no named appliance explains (tip rule 6).
create or replace function public.unattributed_share(p_home_id uuid, p_from timestamptz, p_to timestamptz)
returns table (unattributed_kwh numeric, measured_kwh numeric, share numeric)
language sql stable security definer set search_path = public as $$
  with r as (
    select greatest(rd.active_power_w, 0) as p,
           least(coalesce(extract(epoch from (
             lead(rd.recorded_at) over (partition by rd.device_id order by rd.recorded_at) - rd.recorded_at)), 8), 8) as secs
    from public.readings rd
    where rd.home_id = p_home_id
      and rd.recorded_at >= p_from
      and rd.recorded_at < p_to
  ), m as (
    select coalesce(sum(p * secs), 0) / 3600000.0 as measured from r
  ), a as (
    select coalesce(sum(x.energy_kwh), 0) as attributed
    from public.appliance_energy_kwh(p_home_id, p_from, p_to) x
  )
  select round(greatest(m.measured - a.attributed, 0), 4),
         round(m.measured, 4),
         round(case when m.measured > 0 then greatest(m.measured - a.attributed, 0) / m.measured else 0 end, 4)
  from m, a;
$$;

-- The always-on load: the 10th percentile of power over a window. Used by tip
-- rule 1 (standby creep) and the nightly drift check.
create or replace function public.always_on_w(p_home_id uuid, p_from timestamptz, p_to timestamptz)
returns numeric
language sql stable security definer set search_path = public as $$
  select round((percentile_cont(0.1) within group (order by active_power_w))::numeric, 1)
  from public.readings
  where home_id = p_home_id and recorded_at >= p_from and recorded_at < p_to;
$$;

-- ----------------------------------------------------------------------------
-- 13. Tips: the six approved rules. Only rule 1 changes: its always-on load now
--     comes from the readings instead of baseline_history.
-- ----------------------------------------------------------------------------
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

    -- Rule 1: standby creep. The always-on load over the last 3 days, read only
    -- once the meter has reported for at least that long.
    if not exists (select 1 from public.tips t
                   where t.home_id = v_home.id and t.rule_id = 'standby_creep'
                     and t.shown_at >= v_cycle_start) then
      select d.id into v_device_id
      from public.devices d
      where d.home_id = v_home.id and d.revoked_at is null
      order by d.created_at desc
      limit 1;

      v_baseline := null;
      if v_device_id is not null and exists (
           select 1 from public.readings r
           where r.home_id = v_home.id
             and r.recorded_at <= now() - make_interval(days => c_standby_days)) then
        v_baseline := public.always_on_w(v_home.id, now() - make_interval(days => c_standby_days), now());
      end if;

      if v_baseline > c_standby_w then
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

    -- Rule 2: tariff cliff. A slab boundary inside the class changes the rate on
    -- the kWh above it only. A class boundary (100, 650 and 1000 kWh) reprices
    -- the whole month, so its saving is the bill at the projected total minus
    -- the bill at the boundary itself.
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
         and v_projection <= v_class_boundary * (1 + c_cliff_margin) then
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

    -- The largest named appliance over the last 7 days, used by rules 3 and 4.
    v_appliance := null;
    v_kwh := null;
    v_app_total := null;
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
      v_prev_share := null;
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
    -- are in force, because pricing would raise.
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
        -- sits in; the bill is a step function, so an exact search is not worth it.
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

-- ----------------------------------------------------------------------------
-- 14. Notifications from the database: types, tips, complaints, area alerts.
--     Every type in docs/09-app-roles-engagement.md section 6 can be switched
--     off except area alerts, which always arrive.
-- ----------------------------------------------------------------------------
create or replace function public.notifications_enabled(p_user_id uuid, p_kind text)
returns boolean
language sql stable security definer set search_path = public as $$
  select case when p_kind = 'area_alert' then true
         else coalesce(
           (select enabled from notification_preferences
             where user_id = p_user_id and kind = p_kind),
           true) end;
$$;

create or replace function public.notify_new_tip()
returns trigger
language plpgsql security definer set search_path = public as $$
declare v_owner uuid;
begin
  select owner_id into v_owner from public.homes where id = new.home_id;
  if v_owner is not null and public.notifications_enabled(v_owner, 'tip') then
    insert into public.notifications (user_id, kind, title, body, ref_id)
    values (v_owner, 'tip', new.title, new.suggested_action, new.id);
  end if;
  return new;
end;
$$;

drop trigger if exists trg_tip_notify on public.tips;
create trigger trg_tip_notify
  after insert on public.tips
  for each row execute function public.notify_new_tip();

-- Complaint moves: submitted -> in progress -> fixed or rejected; nothing leaves
-- fixed. Fixed earns 50 points once, except for meter installation requests.
-- The technician gets a job_assigned notification when a job is assigned.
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

  if v_role = 'technician' and (
    new.category is distinct from old.category or
    new.description is distinct from old.description or
    new.photo_url is distinct from old.photo_url or
    new.complaint_group_id is distinct from old.complaint_group_id
  ) then
    raise exception 'Technicians can change only the status and their note';
  end if;

  if old.status = 'fixed' then
    raise exception 'Fixed complaints are final and cannot change';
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
    if new.category::text = 'meter_installation' then
      new.points_awarded := 0;
    else
      new.points_awarded := 50;
      insert into public.points (user_id, home_id, source, complaint_id, points, idempotency_key)
      values (new.raised_by, new.home_id, 'complaint', new.id, 50, 'complaint:' || new.id::text)
      on conflict do nothing;
    end if;
  elsif v_role <> 'app_admin' then
    new.points_awarded := old.points_awarded;
  end if;

  if new.assigned_to is not null and new.assigned_to is distinct from old.assigned_to
     and public.notifications_enabled(new.assigned_to, 'job_assigned') then
    insert into public.notifications (user_id, kind, title, body, ref_id)
    values (new.assigned_to, 'job_assigned', 'New job assigned',
            replace(new.category::text, '_', ' ') || ': ' || left(new.description, 120), new.id);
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

-- An approved alert reaches every home owner in its area as an area_alert,
-- which cannot be switched off.
create or replace function public.handle_area_alert_approval()
returns trigger
language plpgsql security definer set search_path = public as $$
declare v_role text := coalesce((auth.jwt() -> 'app_metadata' ->> 'role'), 'user');
begin
  -- An alert written as approved goes through the same approval as a draft
  -- that is approved later: owners told, approver and audit row recorded.
  if new.status = 'approved' and (tg_op = 'INSERT' or old.status = 'draft') then
    if v_role <> 'app_admin' then
      raise exception 'Only app_admin can approve area alerts';
    end if;
    new.approved_by := auth.uid();
    new.approved_at := now();

    insert into public.notifications (user_id, kind, title, body, ref_id)
    select distinct h.owner_id, 'area_alert', new.title, new.body, new.id
    from public.homes h
    where h.distribution_area = new.distribution_area;

    insert into public.audit_log (actor_id, actor_role, action, target_table, target_id, before_state, after_state)
    values (auth.uid(), v_role, 'area_alert_approved', 'area_alerts', new.id,
            case when tg_op = 'UPDATE' then to_jsonb(old) end, to_jsonb(new));
  end if;
  return new;
end;
$$;

drop trigger if exists trg_area_alert_approval on public.area_alerts;
create trigger trg_area_alert_approval
  before insert or update on public.area_alerts
  for each row execute function public.handle_area_alert_approval();

-- ----------------------------------------------------------------------------
-- 15. Gamification: badges, streak with a freeze on flagged days, level-up.
-- ----------------------------------------------------------------------------

-- Awards one badge once: the badge row, a notification, and its points.
create or replace function public.award_badge(p_user_id uuid, p_code text)
returns boolean
language plpgsql security definer set search_path = public as $$
declare
  v_badge public.badge_catalogue%rowtype;
  v_n integer;
begin
  select * into v_badge from public.badge_catalogue where code = p_code and is_active;
  if not found then
    return false;
  end if;

  insert into public.user_badges (user_id, badge_id) values (p_user_id, v_badge.id)
  on conflict do nothing;
  get diagnostics v_n = row_count;
  if v_n = 0 then
    return false;
  end if;

  if public.notifications_enabled(p_user_id, 'badge') then
    insert into public.notifications (user_id, kind, title, body, ref_id, dedupe_key)
    values (p_user_id, 'badge', 'New badge: ' || v_badge.name, v_badge.description, v_badge.id,
            'badge:' || p_code)
    on conflict do nothing;
  end if;

  if v_badge.points > 0 then
    insert into public.points (user_id, home_id, source, points, idempotency_key)
    select p_user_id, h.id, 'badge', v_badge.points, 'badge:' || p_code
    from public.homes h where h.owner_id = p_user_id
    order by h.created_at limit 1
    on conflict do nothing;
  end if;
  return true;
end;
$$;

-- The badges that follow from the points rows and the streak. goal_met and
-- baseline_ace are awarded at the close of a billing cycle (award_daily_points).
create or replace function public.check_user_badges(p_user_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_setup integer;
  v_tips integer;
  v_streak integer;
begin
  select
    count(*) filter (where source = 'setup_labelling'),
    count(*) filter (where source = 'tip_response')
  into v_setup, v_tips
  from public.points where user_id = p_user_id;

  select coalesce(max(current_streak), 0) into v_streak
  from public.user_gamification where user_id = p_user_id;

  if v_setup > 0 then perform public.award_badge(p_user_id, 'first_steps'); end if;
  if v_tips > 0 then perform public.award_badge(p_user_id, 'first_saving'); end if;
  if v_tips >= 10 then perform public.award_badge(p_user_id, 'tip_master'); end if;
  if v_streak >= 7 then perform public.award_badge(p_user_id, 'streak_7'); end if;
end;
$$;

-- Totals, level and streak. The streak counts Cairo days before p_today under
-- the daily goal (monthly goal / 30). A day the nightly checks flagged as a
-- power cut, an offline meter, a flat-zero reading or a fake saving neither
-- counts nor breaks the streak. The multiplier is 1.0 + 0.1 per day, capped at 2.0.
drop function if exists public.recompute_user_gamification(uuid);
create function public.recompute_user_gamification(p_user_id uuid, p_today date default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_today date := coalesce(p_today, (now() at time zone 'Africa/Cairo')::date);
  v_total integer;
  v_level uuid;
  v_level_no integer;
  v_level_name text;
  v_old_level_no integer;
  v_home uuid;
  v_goal numeric;
  v_streak integer := 0;
  v_day date;
  v_kwh numeric;
  v_has_data boolean;
begin
  select coalesce(sum(p.points), 0) into v_total
  from public.points p where p.user_id = p_user_id;

  select l.id, l.level_number, l.name into v_level, v_level_no, v_level_name
  from public.levels l
  where l.min_points <= v_total
  order by l.min_points desc limit 1;

  select l.level_number into v_old_level_no
  from public.user_gamification ug
  join public.levels l on l.id = ug.level_id
  where ug.user_id = p_user_id;

  select h.id, h.monthly_goal_kwh into v_home, v_goal
  from public.homes h where h.owner_id = p_user_id
  order by h.created_at limit 1;

  if v_goal is not null and v_goal > 0 then
    for i in 1..370 loop
      v_day := v_today - i;
      continue when exists (
        select 1 from public.flagged_readings f
        where f.home_id = v_home and f.check_day = v_day
          and f.reason_code::text in ('house_outage', 'device_offline', 'flat_zero', 'fake_saving'));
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
     least(2.0, 1.0 + 0.1 * v_streak), v_today, now())
  on conflict (user_id) do update set
    total_points = excluded.total_points,
    level_id = excluded.level_id,
    current_streak = excluded.current_streak,
    longest_streak = greatest(ug.longest_streak, excluded.current_streak),
    streak_multiplier = excluded.streak_multiplier,
    last_evaluated_on = excluded.last_evaluated_on,
    updated_at = now();

  if v_old_level_no is not null and v_level_no > v_old_level_no
     and public.notifications_enabled(p_user_id, 'level_up') then
    insert into public.notifications (user_id, kind, title, body, dedupe_key)
    values (p_user_id, 'level_up', 'Level up', format('You reached %s.', v_level_name),
            'level_up:' || v_level_no)
    on conflict do nothing;
  end if;
end;
$$;

-- ----------------------------------------------------------------------------
-- 16. Nightly data checks: Groups 2 to 4 and unusual use, for one Cairo day
--     (docs/07-ingest-checks-detection.md section 3). Each finding is one
--     flagged_readings row; the user is told where the table says so. Running
--     it twice for the same day adds nothing.
-- ----------------------------------------------------------------------------
create or replace function public.run_daily_checks(p_day date default null)
returns integer
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_day   date := coalesce(p_day, (now() at time zone 'Africa/Cairo')::date - 1);
  v_start timestamptz := (v_day::timestamp) at time zone 'Africa/Cairo';
  v_end   timestamptz := ((v_day + 1)::timestamp) at time zone 'Africa/Cairo';
  -- Starting values (tune).
  c_gap           constant interval := interval '5 minutes';
  c_offline       constant interval := interval '30 minutes';
  c_outage_homes  constant integer  := 2;     -- other homes in the area with an overlapping gap
  c_clock_ahead   constant interval := interval '30 seconds';
  c_stuck         constant interval := interval '30 minutes';
  c_spikes        constant integer  := 20;
  c_spike_w       constant numeric  := 100;   -- a spike is this far from both neighbours ...
  c_spike_share   constant numeric  := 0.5;   -- ... and at least half their level
  c_drift_low     constant numeric  := 0.5;
  c_drift_high    constant numeric  := 2.0;
  c_drift_days    constant integer  := 3;
  c_flat_zero     constant interval := interval '2 hours';
  c_sum_margin    constant numeric  := 0.15;
  c_sum_margin_w  constant numeric  := 50;
  c_sum_time      constant interval := interval '30 minutes';
  c_unusual       constant numeric  := 1.30;
  c_history_days  constant integer  := 7;
  c_payload       constant jsonb    := '{"source": "run_daily_checks"}';
  v_flags integer := 0;
  v_n integer;
  v_area record;
  v_title text;
  v_alert_id uuid;
begin
  -- Group 2, time. Gaps over 5 minutes, measured between rows and to the edges
  -- of the day (or of the meter's life, when it was paired or revoked that day).
  -- A gap that crosses midnight counts on both days, with its full length.
  if to_regclass('pg_temp.dc_gaps') is not null then drop table pg_temp.dc_gaps; end if;
  create temp table dc_gaps on commit drop as
  with devs as (
    select d.id as device_id, d.home_id, h.distribution_area,
           greatest(v_start, d.created_at) as win_start,
           least(v_end, coalesce(d.revoked_at, v_end)) as win_end
    from public.devices d
    join public.homes h on h.id = d.home_id
    where d.created_at < v_end
      and (d.revoked_at is null or d.revoked_at > v_start)
  ), pts as (
    select v.device_id, r.recorded_at as t
    from devs v
    join public.readings r on r.device_id = v.device_id
     and r.recorded_at >= v.win_start and r.recorded_at < v.win_end
    union all
    select v.device_id, coalesce(
      (select max(r.recorded_at) from public.readings r
        where r.device_id = v.device_id
          and r.recorded_at >= v.win_start - interval '1 day' and r.recorded_at < v.win_start),
      v.win_start)
    from devs v
    union all
    select v.device_id, coalesce(
      (select min(r.recorded_at) from public.readings r
        where r.device_id = v.device_id
          and r.recorded_at >= v.win_end and r.recorded_at < v.win_end + interval '1 day'),
      v.win_end)
    from devs v
  ), seq as (
    select device_id, t, lead(t) over (partition by device_id order by t) as next_t
    from pts
  )
  select v.device_id, v.home_id, v.distribution_area, s.t as gap_start, s.next_t as gap_end
  from seq s
  join devs v using (device_id)
  where s.next_t - s.t > c_gap
    and s.next_t > v.win_start
    and s.t < v.win_end;

  if to_regclass('pg_temp.dc_gap_class') is not null then drop table pg_temp.dc_gap_class; end if;
  create temp table dc_gap_class on commit drop as
  select g.*,
         (select count(distinct o.home_id) from dc_gaps o
           where o.distribution_area = g.distribution_area
             and o.home_id <> g.home_id
             and o.gap_start < g.gap_end and o.gap_end > g.gap_start) as other_homes,
         case
           when (select count(distinct o.home_id) from dc_gaps o
                  where o.distribution_area = g.distribution_area
                    and o.home_id <> g.home_id
                    and o.gap_start < g.gap_end and o.gap_end > g.gap_start) >= c_outage_homes
             then 'house_outage'
           when g.gap_end - g.gap_start > c_offline then 'device_offline'
           else 'gap'
         end as code
  from dc_gaps g;

  insert into public.flagged_readings
    (device_id, home_id, device_recorded_at, reason_code, reason_detail, group_no, raw_payload, check_day)
  select device_id, home_id, gap_start, code::public.flag_reason_code,
         jsonb_build_object('gap_start', gap_start, 'gap_end', gap_end,
                            'minutes', round(extract(epoch from (gap_end - gap_start)) / 60.0, 1),
                            'limit_minutes', case when code = 'gap' then 5 else 30 end,
                            'other_homes', other_homes),
         2, c_payload, v_day
  from dc_gap_class
  on conflict do nothing;
  get diagnostics v_n = row_count;
  v_flags := v_flags + v_n;

  -- The user hears about an offline meter or a power cut once per day.
  insert into public.notifications (user_id, kind, title, body, ref_id, dedupe_key)
  select h.owner_id, 'meter_problem',
         case when c.code = 'house_outage' then 'Power cut recorded' else 'Meter offline' end,
         case when c.code = 'house_outage'
              then format('Your meter and meters nearby went quiet together for %s minutes on %s. This looks like a power cut in your area.', c.minutes, v_day)
              else format('Your meter sent no readings for %s minutes on %s. Check its power and Wi-Fi.', c.minutes, v_day) end,
         c.home_id,
         'meter_problem:' || c.code || ':' || c.home_id || ':' || v_day
  from (
    select home_id, code,
           round(max(extract(epoch from (gap_end - gap_start))) / 60.0) as minutes
    from dc_gap_class
    where code in ('house_outage', 'device_offline')
    group by home_id, code
  ) c
  join public.homes h on h.id = c.home_id
  where public.notifications_enabled(h.owner_id, 'meter_problem')
  on conflict do nothing;

  -- A power cut at three or more homes in one area: a suggested area alert for
  -- the admin to check and approve. It is never sent on its own.
  for v_area in
    select distribution_area, count(distinct home_id) as homes
    from dc_gap_class
    where code = 'house_outage' and distribution_area is not null
    group by distribution_area
  loop
    v_title := format('Possible power cut in %s on %s', v_area.distribution_area, v_day);
    if not exists (select 1 from public.area_alerts a
                   where a.source = 'auto_detection'
                     and a.distribution_area = v_area.distribution_area
                     and a.title = v_title) then
      insert into public.area_alerts (distribution_area, alert_type, title, body, status, source)
      values (v_area.distribution_area, 'outage', v_title,
              format('%s meters in %s went quiet at the same time on %s. Check with the distribution company before approving.',
                     v_area.homes, v_area.distribution_area, v_day),
              'draft', 'auto_detection')
      returning id into v_alert_id;

      insert into public.notifications (user_id, kind, title, body, ref_id, dedupe_key)
      select u.id, 'alert_draft', 'Suggested area alert', v_title, v_alert_id,
             'alert_draft:' || v_alert_id
      from auth.users u
      where u.raw_app_meta_data ->> 'role' = 'app_admin'
        and public.notifications_enabled(u.id, 'alert_draft')
      on conflict do nothing;
    end if;
  end loop;

  -- Group 2: rows stamped more than 30 seconds after the server received them.
  insert into public.flagged_readings
    (device_id, home_id, device_recorded_at, reason_code, reason_detail, group_no, raw_payload, check_day)
  select r.device_id, r.home_id, min(r.recorded_at), 'clock_jump',
         jsonb_build_object('rows', count(*),
                            'max_ahead_s', round(max(extract(epoch from (r.recorded_at - r.created_at))), 1),
                            'limit_s', extract(epoch from c_clock_ahead)),
         2, c_payload, v_day
  from public.readings r
  where r.recorded_at >= v_start and r.recorded_at < v_end
    and r.recorded_at - r.created_at > c_clock_ahead
  group by r.device_id, r.home_id
  on conflict do nothing;
  get diagnostics v_n = row_count;
  v_flags := v_flags + v_n;

  -- Group 3, pattern. Runs of exactly the same power.
  if to_regclass('pg_temp.dc_runs') is not null then drop table pg_temp.dc_runs; end if;
  create temp table dc_runs on commit drop as
  with r as (
    select device_id, home_id, recorded_at, active_power_w,
           case when active_power_w = lag(active_power_w) over w then 0 else 1 end as brk
    from public.readings
    where recorded_at >= v_start and recorded_at < v_end
    window w as (partition by device_id order by recorded_at)
  ), g as (
    select *, sum(brk) over (partition by device_id order by recorded_at) as grp from r
  )
  select device_id, home_id, active_power_w as power_w,
         min(recorded_at) as run_start, max(recorded_at) as run_end, count(*) as rows
  from g
  group by device_id, home_id, grp, active_power_w;

  -- stuck_value: the same power above 0 W for 30 minutes or more.
  insert into public.flagged_readings
    (device_id, home_id, device_recorded_at, reason_code, reason_detail, group_no, raw_payload, check_day)
  select device_id, home_id, run_start, 'stuck_value',
         jsonb_build_object('power_w', power_w,
                            'minutes', round(extract(epoch from (run_end - run_start)) / 60.0, 1),
                            'limit_minutes', 30),
         3, c_payload, v_day
  from dc_runs
  where power_w > 0 and run_end - run_start >= c_stuck
  on conflict do nothing;
  get diagnostics v_n = row_count;
  v_flags := v_flags + v_n;

  -- flat_zero: 0 W for 2 hours or more. A home with a fridge never reads zero.
  insert into public.flagged_readings
    (device_id, home_id, device_recorded_at, reason_code, reason_detail, group_no, raw_payload, check_day)
  select device_id, home_id, run_start, 'flat_zero',
         jsonb_build_object('minutes', round(extract(epoch from (run_end - run_start)) / 60.0, 1),
                            'limit_minutes', 120),
         3, c_payload, v_day
  from dc_runs
  where power_w = 0 and run_end - run_start >= c_flat_zero
  on conflict do nothing;
  get diagnostics v_n = row_count;
  v_flags := v_flags + v_n;

  -- spike_burst: more than 20 lone spikes, each far from both neighbours while
  -- the neighbours agree with each other.
  insert into public.flagged_readings
    (device_id, home_id, device_recorded_at, reason_code, reason_detail, group_no, raw_payload, check_day)
  select device_id, home_id, min(recorded_at), 'spike_burst',
         jsonb_build_object('spikes', count(*), 'limit', c_spikes),
         3, c_payload, v_day
  from (
    select device_id, home_id, recorded_at, active_power_w as p,
           lag(active_power_w) over w as pp,
           lead(active_power_w) over w as np
    from public.readings
    where recorded_at >= v_start and recorded_at < v_end
    window w as (partition by device_id order by recorded_at)
  ) s
  where pp is not null and np is not null
    and abs(p - pp) > greatest(c_spike_w, c_spike_share * pp)
    and abs(p - np) > greatest(c_spike_w, c_spike_share * np)
    and abs(pp - np) <= greatest(50, 0.03 * pp)
  group by device_id, home_id
  having count(*) > c_spikes
  on conflict do nothing;
  get diagnostics v_n = row_count;
  v_flags := v_flags + v_n;

  -- drift: the always-on load (10th percentile of the day) under half or over
  -- double its median of the 28 days before, three days running. Usually the
  -- clamp has moved.
  insert into public.flagged_readings
    (device_id, home_id, device_recorded_at, reason_code, reason_detail, group_no, raw_payload, check_day)
  with daily as (
    select r.device_id, r.home_id, (r.recorded_at at time zone 'Africa/Cairo')::date as d,
           (percentile_cont(0.1) within group (order by r.active_power_w))::numeric as p10
    from public.readings r
    where r.recorded_at >= ((v_day - 30)::timestamp at time zone 'Africa/Cairo')
      and r.recorded_at < v_end
    group by 1, 2, 3
  ), base as (
    select device_id,
           (percentile_cont(0.5) within group (order by p10))::numeric as med,
           count(*) as days
    from daily
    where d between v_day - 30 and v_day - c_drift_days
    group by device_id
  ), recent as (
    select d.device_id, d.home_id, max(b.med) as med,
           count(*) as days,
           count(*) filter (where d.p10 < c_drift_low * b.med) as low,
           count(*) filter (where d.p10 > c_drift_high * b.med) as high,
           jsonb_agg(round(d.p10, 1) order by d.d) as recent_p10
    from daily d
    join base b using (device_id)
    where d.d between v_day - c_drift_days + 1 and v_day
      and b.days >= c_history_days
      and b.med > 0
    group by d.device_id, d.home_id
  )
  select device_id, home_id, v_start, 'drift',
         jsonb_build_object('median_w', round(med, 1), 'recent_p10_w', recent_p10,
                            'days', c_drift_days, 'low_share', c_drift_low, 'high_share', c_drift_high),
         3, c_payload, v_day
  from recent
  where days = c_drift_days and (low = c_drift_days or high = c_drift_days)
  on conflict do nothing;
  get diagnostics v_n = row_count;
  v_flags := v_flags + v_n;

  -- The user hears about stuck, flat-zero and drifting readings once per day.
  insert into public.notifications (user_id, kind, title, body, ref_id, dedupe_key)
  select h.owner_id, 'meter_problem',
         case f.code when 'stuck_value' then 'Meter reading stuck'
                     when 'flat_zero' then 'Meter reads zero'
                     else 'Meter readings shifted' end,
         case f.code
           when 'stuck_value' then format('Your meter repeated the same power for a long time on %s. Restart it; if it happens again, report a device problem.', v_day)
           when 'flat_zero' then format('Your meter read 0 W for two hours or more on %s. The clamp may have slipped off the cable; ask for a technician visit.', v_day)
           else 'Your home''s always-on power has been far from its usual level for three days. The clamp may have moved; ask for a technician visit.'
         end,
         f.home_id,
         'meter_problem:' || f.code || ':' || f.home_id || ':' || v_day
  from (
    select distinct home_id, reason_code::text as code
    from public.flagged_readings
    where check_day = v_day and reason_code::text in ('stuck_value', 'flat_zero', 'drift')
  ) f
  join public.homes h on h.id = f.home_id
  where public.notifications_enabled(h.owner_id, 'meter_problem')
  on conflict do nothing;

  -- Group 4, logic. sum_exceeds_total: for more than 30 minutes the appliances
  -- marked on add up to more than the measured total plus 15% and 50 W, so an
  -- off step was missed.
  insert into public.flagged_readings
    (device_id, home_id, device_recorded_at, reason_code, reason_detail, group_no, raw_payload, check_day)
  with r as (
    select r.device_id, r.home_id, r.recorded_at, r.active_power_w as p,
           (select coalesce(sum(e.avg_power_w), 0) from public.appliance_events e
             where e.device_id = r.device_id
               and e.on_at <= r.recorded_at
               and (e.off_at is null or e.off_at > r.recorded_at)) as on_w
    from public.readings r
    where r.recorded_at >= v_start and r.recorded_at < v_end
      and exists (select 1 from public.appliance_events e
                  where e.device_id = r.device_id
                    and e.on_at < v_end and (e.off_at is null or e.off_at > v_start))
  ), x as (
    select *, on_w > p * (1 + c_sum_margin) + c_sum_margin_w as over from r
  ), g as (
    select *, sum(case when over then 0 else 1 end)
                over (partition by device_id order by recorded_at) as grp
    from x
  )
  select device_id, home_id, min(recorded_at), 'sum_exceeds_total',
         jsonb_build_object('minutes', round(extract(epoch from (max(recorded_at) - min(recorded_at))) / 60.0, 1),
                            'max_on_w', max(on_w), 'limit_minutes', 30),
         4, c_payload, v_day
  from g
  where over
  group by device_id, home_id, grp
  having max(recorded_at) - min(recorded_at) > c_sum_time
  on conflict do nothing;
  get diagnostics v_n = row_count;
  v_flags := v_flags + v_n;

  -- fake_saving: a whole day with no reading above 0 W at a home that takes part
  -- in saving (a goal set, or a week of history). The day earns no saving or
  -- streak points (award_daily_points skips it).
  insert into public.flagged_readings
    (device_id, home_id, device_recorded_at, reason_code, reason_detail, group_no, raw_payload, check_day)
  select d.id, d.home_id, v_start, 'fake_saving',
         jsonb_build_object('rule', 'no reading above 0 W for the whole day'),
         4, c_payload, v_day
  from public.devices d
  join public.homes h on h.id = d.home_id
  where d.created_at <= v_start
    and (d.revoked_at is null or d.revoked_at >= v_end)
    and not exists (select 1 from public.readings r
                    where r.device_id = d.id
                      and r.recorded_at >= v_start and r.recorded_at < v_end
                      and r.active_power_w > 0)
    and (h.monthly_goal_kwh is not null
         or (select count(distinct (hs.hour_start at time zone 'Africa/Cairo')::date)
               from public.hourly_summaries hs
              where hs.home_id = h.id
                and hs.hour_start >= ((v_day - 28)::timestamp at time zone 'Africa/Cairo')
                and hs.hour_start < v_start) >= c_history_days)
  on conflict do nothing;
  get diagnostics v_n = row_count;
  v_flags := v_flags + v_n;

  -- Unusual use (a notification, not a flag): the day's kWh above 130% of the
  -- home's own daily average over the 28 days before, with 7 days of history.
  insert into public.notifications (user_id, kind, title, body, ref_id, dedupe_key)
  with day_kwh as (
    select hs.home_id, sum(hs.energy_kwh) as kwh
    from public.hourly_summaries hs
    where hs.hour_start >= v_start and hs.hour_start < v_end
    group by hs.home_id
  ), hist as (
    select hs.home_id, (hs.hour_start at time zone 'Africa/Cairo')::date as d, sum(hs.energy_kwh) as kwh
    from public.hourly_summaries hs
    where hs.hour_start >= ((v_day - 28)::timestamp at time zone 'Africa/Cairo')
      and hs.hour_start < v_start
    group by 1, 2
  ), usual as (
    select home_id, avg(kwh) as avg_kwh, count(*) as days from hist group by home_id
  )
  select h.owner_id, 'unusual_use', format('Unusual use on %s', v_day),
         format('Your home used %s kWh on %s, %s%% of its usual %s kWh a day.',
                round(k.kwh, 1), v_day, round(100 * k.kwh / u.avg_kwh), round(u.avg_kwh, 1)),
         h.id,
         'unusual_use:' || h.id || ':' || v_day
  from day_kwh k
  join usual u using (home_id)
  join public.homes h on h.id = k.home_id
  where u.days >= c_history_days
    and u.avg_kwh > 0
    and k.kwh > c_unusual * u.avg_kwh
    and public.notifications_enabled(h.owner_id, 'unusual_use')
  on conflict do nothing;

  return v_flags;
end;
$$;

-- ----------------------------------------------------------------------------
-- 17. Nightly awards (docs/09-app-roles-engagement.md section 4): a day under
--     the daily goal, a day under 90% of the usual, and at the close of a
--     billing cycle the budget award and the goal_met and baseline_ace badges,
--     when the meter reported on at least 80% of the cycle's days.
--     Days flagged as a power cut, offline, flat zero or fake saving earn no
--     saving or streak points. Every award has an idempotency key.
-- ----------------------------------------------------------------------------
create or replace function public.award_daily_points(p_day date default null)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  v_day   date := coalesce(p_day, (now() at time zone 'Africa/Cairo')::date - 1);
  v_start timestamptz := (v_day::timestamp) at time zone 'Africa/Cairo';
  v_end   timestamptz := ((v_day + 1)::timestamp) at time zone 'Africa/Cairo';
  -- Starting values (tune).
  c_streak_points   constant integer := 5;
  c_baseline_points constant integer := 10;
  c_baseline_share  constant numeric := 0.90;
  c_budget_points   constant integer := 100;
  c_ace_share       constant numeric := 0.85;
  c_history_days    constant integer := 7;
  c_cycle_cover     constant numeric := 0.80;
  v_home record;
  v_kwh numeric;
  v_has boolean;
  v_flagged boolean;
  v_avg numeric;
  v_days integer;
  v_cover integer;
  v_mult numeric;
  v_cycle record;
  v_bill record;
  v_written integer := 0;
  v_n integer;
begin
  for v_home in
    select h.id, h.owner_id, h.monthly_goal_kwh, h.monthly_budget_egp
    from public.homes h
    order by h.id
  loop
    select coalesce(sum(energy_kwh), 0), count(*) > 0 into v_kwh, v_has
    from public.hourly_summaries
    where home_id = v_home.id and hour_start >= v_start and hour_start < v_end;

    v_flagged := exists (
      select 1 from public.flagged_readings f
      where f.home_id = v_home.id and f.check_day = v_day
        and f.reason_code::text in ('house_outage', 'device_offline', 'flat_zero', 'fake_saving'));

    -- The streak and its multiplier as of the end of v_day.
    perform public.recompute_user_gamification(v_home.owner_id, v_day + 1);

    if v_has and not v_flagged then
      if v_home.monthly_goal_kwh > 0 and v_kwh < v_home.monthly_goal_kwh / 30.0 then
        select streak_multiplier into v_mult
        from public.user_gamification where user_id = v_home.owner_id;
        insert into public.points (user_id, home_id, source, points, idempotency_key)
        values (v_home.owner_id, v_home.id, 'streak',
                round(c_streak_points * coalesce(v_mult, 1.0))::int,
                'streak:' || v_home.id || ':' || v_day)
        on conflict do nothing;
        get diagnostics v_n = row_count;
        v_written := v_written + v_n;
      end if;

      select avg(kwh), count(*) into v_avg, v_days
      from (
        select (hour_start at time zone 'Africa/Cairo')::date as d, sum(energy_kwh) as kwh
        from public.hourly_summaries
        where home_id = v_home.id
          and hour_start >= ((v_day - 28)::timestamp at time zone 'Africa/Cairo')
          and hour_start < v_start
        group by 1
      ) x;
      if v_days >= c_history_days and v_avg > 0 and v_kwh < c_baseline_share * v_avg then
        insert into public.points (user_id, home_id, source, points, idempotency_key)
        values (v_home.owner_id, v_home.id, 'baseline_saving', c_baseline_points,
                'baseline:' || v_home.id || ':' || v_day)
        on conflict do nothing;
        get diagnostics v_n = row_count;
        v_written := v_written + v_n;
      end if;
    end if;

    -- Cycle close: v_day is the last day of the home's billing cycle. The
    -- cycle awards need readings on at least 80% of the cycle's days, so a meter
    -- that was unplugged, switched off or not yet installed cannot win them.
    select * into v_cycle from public.home_cycle_bounds(v_home.id, v_end - interval '1 second');
    v_cover := 0;
    if v_cycle.cycle_end = v_end then
      select count(distinct (hour_start at time zone 'Africa/Cairo')::date) into v_cover
      from public.hourly_summaries
      where home_id = v_home.id
        and hour_start >= v_cycle.cycle_start and hour_start < v_cycle.cycle_end;
    end if;
    if v_cycle.cycle_end = v_end and v_cover >= ceil(c_cycle_cover * v_cycle.days_total) then
      select * into v_bill from public.calculate_home_cycle_bill_egp(v_home.id, v_end - interval '1 second');

      if v_home.monthly_budget_egp is not null and v_bill.bill_egp < v_home.monthly_budget_egp then
        insert into public.points (user_id, home_id, source, points, idempotency_key)
        values (v_home.owner_id, v_home.id, 'budget_goal', c_budget_points,
                'budget:' || v_home.id || ':' || (v_cycle.cycle_start at time zone 'Africa/Cairo')::date)
        on conflict do nothing;
        get diagnostics v_n = row_count;
        v_written := v_written + v_n;
      end if;

      if v_home.monthly_goal_kwh is not null and v_bill.total_kwh < v_home.monthly_goal_kwh then
        perform public.award_badge(v_home.owner_id, 'goal_met');
      end if;

      -- baseline_ace: the cycle 15% under the home's usual, where the usual is
      -- its daily average over the 28 days before the cycle times the cycle's days.
      select avg(kwh), count(*) into v_avg, v_days
      from (
        select (hour_start at time zone 'Africa/Cairo')::date as d, sum(energy_kwh) as kwh
        from public.hourly_summaries
        where home_id = v_home.id
          and hour_start >= v_cycle.cycle_start - interval '28 days'
          and hour_start < v_cycle.cycle_start
        group by 1
      ) x;
      if v_days >= c_history_days and v_avg > 0
         and v_bill.metered_kwh < c_ace_share * v_avg * v_cycle.days_total then
        perform public.award_badge(v_home.owner_id, 'baseline_ace');
      end if;
    end if;

    perform public.recompute_user_gamification(v_home.owner_id, v_day + 1);
    perform public.check_user_badges(v_home.owner_id);
  end loop;

  return v_written;
end;
$$;

-- ----------------------------------------------------------------------------
-- 18. Projection, forecast, monthly report, leaderboard and device status
--     (docs/08-tariff-bill-forecast.md sections 3 and 5).
-- ----------------------------------------------------------------------------

-- The current cycle so far and where it is heading at today's pace.
create or replace function public.cycle_projection(p_home_id uuid, p_at timestamptz default now())
returns table (
  home_id uuid,
  cycle_start timestamptz,
  cycle_end timestamptz,
  kwh_so_far numeric,
  bill_so_far_egp numeric,
  daily_avg_kwh numeric,
  days_left numeric,
  projected_kwh numeric,
  projected_egp numeric,
  next_boundary_kwh numeric,
  days_to_boundary numeric
)
language plpgsql stable security definer set search_path = public as $$
declare
  v_home public.homes%rowtype;
  v_on date := (p_at at time zone 'Africa/Cairo')::date;
  v_start timestamptz;
  v_end timestamptz;
  v_metered numeric;
  v_first timestamptz;
  v_total numeric;
  v_days_metered numeric;
  v_left numeric;
  v_avg numeric;
  v_proj numeric;
  v_boundary numeric;
begin
  select * into v_home from public.homes where id = p_home_id;
  if not found then
    raise exception 'Home % not found', p_home_id;
  end if;
  if auth.uid() is not null and not public.is_admin() and v_home.owner_id is distinct from auth.uid() then
    raise exception 'Not allowed to read this home';
  end if;

  select b.cycle_start, b.cycle_end into v_start, v_end
  from public.home_cycle_bounds(p_home_id, p_at) b;

  select coalesce(sum(hs.energy_kwh), 0), min(hs.hour_start) into v_metered, v_first
  from public.hourly_summaries hs
  where hs.home_id = p_home_id and hs.hour_start >= v_start and hs.hour_start < p_at;

  v_total := v_metered + public.opening_kwh_in_cycle(v_home, v_start, v_end);
  v_days_metered := case when v_first is null then 0
                         else extract(epoch from (p_at - v_first)) / 86400.0 end;
  v_left := greatest(extract(epoch from (v_end - p_at)) / 86400.0, 0);

  -- Less than a day of data is too little to project from.
  if v_days_metered >= 1 then
    v_avg := v_metered / v_days_metered;
    v_proj := v_total + v_avg * v_left;
  end if;

  select min(x) into v_boundary
  from (
    select tb.to_kwh::numeric as x from public.tariff_brackets tb
    where tb.effective_from <= v_on and (tb.effective_to is null or tb.effective_to >= v_on)
    union
    select tb.class_max_kwh::numeric from public.tariff_brackets tb
    where tb.effective_from <= v_on and (tb.effective_to is null or tb.effective_to >= v_on)
  ) s
  where x > v_total;

  return query select
    p_home_id, v_start, v_end,
    round(v_total, 3),
    public.price_kwh_egp(v_total, v_on),
    round(v_avg, 3),
    round(v_left, 2),
    round(v_proj, 3),
    case when v_proj is null then null else public.price_kwh_egp(v_proj, v_on) end,
    v_boundary,
    case when v_avg > 0 and v_boundary is not null and (v_boundary - v_total) / v_avg <= v_left
         then round((v_boundary - v_total) / v_avg, 1) end;
end;
$$;

-- The next 7 days: for each, the average kWh of the same weekday over the last
-- 4 weeks, counting only days with at least 20 hours of data. A home with fewer
-- than 7 such days gets no rows.
create or replace function public.next7_forecast(p_home_id uuid, p_at timestamptz default now())
returns table (home_id uuid, forecast_day date, expected_kwh numeric, sample_days integer)
language plpgsql stable security definer set search_path = public as $$
declare
  v_owner uuid;
  v_today date := (p_at at time zone 'Africa/Cairo')::date;
begin
  select h.owner_id into v_owner from public.homes h where h.id = p_home_id;
  if not found then
    raise exception 'Home % not found', p_home_id;
  end if;
  if auth.uid() is not null and not public.is_admin() and v_owner is distinct from auth.uid() then
    raise exception 'Not allowed to read this home';
  end if;

  return query
  with days as (
    select (hs.hour_start at time zone 'Africa/Cairo')::date as d, sum(hs.energy_kwh) as kwh
    from public.hourly_summaries hs
    where hs.home_id = p_home_id
      and hs.hour_start >= ((v_today - 28)::timestamp at time zone 'Africa/Cairo')
      and hs.hour_start < (v_today::timestamp at time zone 'Africa/Cairo')
    group by 1
    having count(*) >= 20
  ), enough as (
    select count(*) >= 7 as ok from days
  )
  select p_home_id, v_today + i,
         round(avg(d.kwh), 3),
         count(d.d)::int
  from generate_series(1, 7) i
  cross join enough
  left join days d on extract(dow from d.d) = extract(dow from v_today + i)
  where enough.ok
  group by i
  order by i;
end;
$$;

create or replace view public.v_cycle_projection
with (security_barrier = true) as
select p.*
from public.homes h
cross join lateral public.cycle_projection(h.id) p
where h.owner_id = auth.uid();

create or replace view public.v_next7_forecast
with (security_barrier = true) as
select f.*
from public.homes h
cross join lateral public.next7_forecast(h.id) f
where h.owner_id = auth.uid();

-- One row per home per Cairo month, for the admin's CSV. No names, addresses
-- or raw readings.
create or replace view public.v_monthly_report
with (security_barrier = true) as
with months as (
  select hs.home_id,
         date_trunc('month', hs.hour_start at time zone 'Africa/Cairo')::date as month,
         sum(hs.energy_kwh) as kwh,
         max(hs.max_power_w) as peak_power_w,
         count(*) as hours_of_data
  from public.hourly_summaries hs
  group by 1, 2
), bounds as (
  select m.*,
         (m.month::timestamp at time zone 'Africa/Cairo') as m_start,
         ((m.month + interval '1 month')::timestamp at time zone 'Africa/Cairo') as m_end
  from months m
)
select
  b.month,
  b.home_id,
  h.distribution_area,
  round(b.kwh, 3) as kwh,
  public.price_kwh_egp(b.kwh, (b.month + interval '1 month - 1 day')::date) as estimated_bill_egp,
  b.peak_power_w,
  b.hours_of_data,
  (select count(*) from public.flagged_readings f
    where f.home_id = b.home_id and f.received_at >= b.m_start and f.received_at < b.m_end) as flag_count,
  (select count(*) from public.complaints c
    where c.home_id = b.home_id and c.created_at >= b.m_start and c.created_at < b.m_end) as complaint_count,
  (select count(*) from public.tips t
    where t.home_id = b.home_id and t.shown_at >= b.m_start and t.shown_at < b.m_end) as tips_shown,
  (select count(*) from public.tips t
    where t.home_id = b.home_id and t.acted_on and t.acted_on_at >= b.m_start and t.acted_on_at < b.m_end) as tips_acted,
  (select coalesce(sum(p.points), 0) from public.points p
    where p.home_id = b.home_id and p.created_at >= b.m_start and p.created_at < b.m_end) as points_awarded
from bounds b
join public.homes h on h.id = b.home_id
where public.is_admin();

-- This month's points by nickname and level. A user without a nickname is left out.
create or replace view public.v_leaderboard as
select ug.nickname,
       l.name as level_name,
       l.level_number,
       coalesce(sum(p.points), 0)::int as month_points,
       rank() over (order by coalesce(sum(p.points), 0) desc) as rank
from public.user_gamification ug
left join public.levels l on l.id = ug.level_id
left join public.points p
  on p.user_id = ug.user_id
 and p.created_at >= (date_trunc('month', now() at time zone 'Africa/Cairo') at time zone 'Africa/Cairo')
where ug.nickname is not null
group by ug.user_id, ug.nickname, l.name, l.level_number;

-- Meter status for the admin dashboard, without readings.
create or replace view public.admin_device_status
with (security_barrier = true) as
select d.id as device_id,
       d.home_id,
       h.distribution_area,
       d.firmware_version,
       d.last_seen_at,
       d.revoked_at,
       s.last_recorded_at,
       coalesce(s.last_recorded_at > now() - interval '5 minutes', false) as online
from public.devices d
join public.homes h on h.id = d.home_id
left join public.device_live_status s on s.device_id = d.id
where public.is_admin();

-- ----------------------------------------------------------------------------
-- 19. The admin tariff editor (docs/08-tariff-bill-forecast.md section 4).
-- ----------------------------------------------------------------------------

-- Every change to a tariff row is logged, whoever makes it.
create or replace function public.audit_tariff_change()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.audit_log (actor_id, actor_role, action, target_table, target_id, before_state, after_state)
  values (auth.uid(),
          coalesce(auth.jwt() -> 'app_metadata' ->> 'role', case when auth.uid() is null then 'service' else 'user' end),
          'tariff_' || lower(tg_op), 'tariff_brackets',
          coalesce(new.id, old.id),
          case when tg_op in ('UPDATE', 'DELETE') then to_jsonb(old) end,
          case when tg_op in ('INSERT', 'UPDATE') then to_jsonb(new) end);
  return coalesce(new, old);
end;
$$;

drop trigger if exists trg_audit_tariff on public.tariff_brackets;
create trigger trg_audit_tariff
  after insert or update or delete on public.tariff_brackets
  for each row execute function public.audit_tariff_change();

-- Replaces the tariff from p_effective_from (today or later) in one
-- transaction: checks the rows, closes the current ones the day before, inserts
-- the new ones and logs both sets. Bills are never repriced backwards.
-- p_rows: [{"class_min_kwh":0,"class_max_kwh":100,"from_kwh":0,"to_kwh":50,
--           "rate_pt_per_kwh":68,"service_charge_egp":1}, ...]
create or replace function public.replace_tariff(p_effective_from date, p_rows jsonb)
returns integer
language plpgsql security definer set search_path = public as $$
declare
  v_today date := (now() at time zone 'Africa/Cairo')::date;
  v_old jsonb;
  v_bad text;
  v_n integer;
begin
  if not public.is_admin() then
    raise exception 'Only app_admin can change the tariff';
  end if;
  if p_effective_from is null or p_effective_from < v_today then
    raise exception 'The new tariff must start today or later';
  end if;
  if p_effective_from <= (select max(effective_from) from public.tariff_brackets) then
    raise exception 'The new tariff must start after the current one';
  end if;
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then
    raise exception 'The tariff needs at least one row';
  end if;

  if to_regclass('pg_temp.rt_rows') is not null then drop table pg_temp.rt_rows; end if;
  create temp table rt_rows (
    class_min_kwh integer, class_max_kwh integer, from_kwh integer, to_kwh integer,
    rate_pt_per_kwh numeric, service_charge_egp numeric
  ) on commit drop;
  insert into rt_rows
  select * from jsonb_to_recordset(p_rows) as x(
    class_min_kwh integer, class_max_kwh integer, from_kwh integer, to_kwh integer,
    rate_pt_per_kwh numeric, service_charge_egp numeric);

  if exists (select 1 from rt_rows
             where class_min_kwh is null or from_kwh is null
                or rate_pt_per_kwh is null or service_charge_egp is null
                or rate_pt_per_kwh <= 0 or service_charge_egp < 0
                or (class_max_kwh is not null and class_max_kwh < class_min_kwh)
                or (to_kwh is not null and to_kwh <= from_kwh)) then
    raise exception 'Every row needs a class start, a block start, a rate above 0 and a service charge of 0 or more';
  end if;

  -- The classes cover every total from 0 upwards with no gap or overlap, and
  -- the last class is open-ended.
  with c as (
    select distinct class_min_kwh, class_max_kwh from rt_rows
  ), o as (
    select class_min_kwh, class_max_kwh,
           lag(class_max_kwh) over (order by class_min_kwh, class_max_kwh nulls last) as prev_max,
           row_number() over (order by class_min_kwh, class_max_kwh nulls last) as rn,
           count(*) over () as n
    from c
  )
  select string_agg(format('class %s-%s', class_min_kwh, coalesce(class_max_kwh::text, 'open')), ', ')
  into v_bad
  from o
  where (rn = 1 and class_min_kwh <> 0)
     or (rn > 1 and (prev_max is null or class_min_kwh <> prev_max + 1))
     or (rn = n and class_max_kwh is not null)
     or (rn < n and class_max_kwh is null);
  if v_bad is not null then
    raise exception 'The classes must start at 0, follow each other with no gap or overlap and end open: %', v_bad;
  end if;

  -- Inside each class the blocks start at 0, follow each other with no gap or
  -- overlap, and the last block is open-ended.
  with o as (
    select class_min_kwh, from_kwh, to_kwh,
           lag(to_kwh) over (partition by class_min_kwh order by from_kwh, to_kwh nulls last) as prev_to,
           row_number() over (partition by class_min_kwh order by from_kwh, to_kwh nulls last) as rn,
           count(*) over (partition by class_min_kwh) as n
    from rt_rows
  )
  select string_agg(format('class from %s, block %s-%s', class_min_kwh, from_kwh, coalesce(to_kwh::text, 'open')), ', ')
  into v_bad
  from o
  where (rn = 1 and from_kwh <> 0)
     or (rn > 1 and (prev_to is null or from_kwh <> prev_to))
     or (rn = n and to_kwh is not null)
     or (rn < n and to_kwh is null);
  if v_bad is not null then
    raise exception 'Blocks must start at 0, follow each other with no gap or overlap and end open: %', v_bad;
  end if;

  select coalesce(jsonb_agg(to_jsonb(tb) order by tb.class_min_kwh, tb.from_kwh), '[]'::jsonb) into v_old
  from public.tariff_brackets tb
  where tb.effective_to is null or tb.effective_to >= p_effective_from;

  update public.tariff_brackets
  set effective_to = p_effective_from - 1
  where effective_to is null or effective_to >= p_effective_from;

  insert into public.tariff_brackets
    (effective_from, effective_to, class_min_kwh, class_max_kwh, from_kwh, to_kwh, rate_pt_per_kwh, service_charge_egp)
  select p_effective_from, null, class_min_kwh, class_max_kwh, from_kwh, to_kwh, rate_pt_per_kwh, service_charge_egp
  from rt_rows;
  get diagnostics v_n = row_count;

  insert into public.audit_log (actor_id, actor_role, action, target_table, target_id, before_state, after_state)
  values (auth.uid(), 'app_admin', 'tariff_replaced', 'tariff_brackets', null,
          jsonb_build_object('rows', v_old),
          jsonb_build_object('effective_from', p_effective_from, 'rows', p_rows));
  return v_n;
end;
$$;

-- ----------------------------------------------------------------------------
-- 20. Functions the app calls for writes that tables no longer allow directly.
-- ----------------------------------------------------------------------------

-- Pairs a meter to a home. The Edge Function admin-actions makes the key,
-- passes only its SHA-256 hash here with the caller's token, and shows the key
-- once. Allowed for the home owner, an admin, or the technician assigned to an
-- in-progress meter installation job for that home. The home's old key is
-- revoked, its taught appliances move to the new meter, and the pairing is
-- logged.
create or replace function public.pair_device(p_home_id uuid, p_token_hash text, p_firmware_version text default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_role text := coalesce(auth.jwt() -> 'app_metadata' ->> 'role', 'user');
  v_owner uuid;
  v_old uuid[];
  v_new uuid;
begin
  -- The row lock makes two pairings of one home run one after the other.
  select owner_id into v_owner from public.homes where id = p_home_id for update;
  if not found then
    raise exception 'Home % not found', p_home_id;
  end if;
  if p_token_hash is null or p_token_hash !~ '^[0-9a-f]{64}$' then
    raise exception 'The device key hash must be 64 lowercase hex characters';
  end if;
  if not (
    public.is_admin()
    or (auth.uid() is not null and v_owner = auth.uid())
    or (v_role = 'technician' and exists (
          select 1 from public.complaints c
          where c.home_id = p_home_id
            and c.assigned_to = auth.uid()
            and c.category::text = 'meter_installation'
            and c.status = 'in_progress'))
  ) then
    raise exception 'Not allowed to pair a meter to this home';
  end if;

  select coalesce(array_agg(id), '{}') into v_old
  from public.devices where home_id = p_home_id and revoked_at is null;

  update public.devices set revoked_at = now() where id = any(v_old);
  update public.appliance_events set off_at = now() where device_id = any(v_old) and off_at is null;
  delete from public.device_live_status where device_id = any(v_old);

  insert into public.devices (home_id, device_token, firmware_version)
  values (p_home_id, p_token_hash, p_firmware_version)
  returning id into v_new;

  update public.appliances set device_id = v_new
  where device_id = any(v_old) and is_enabled;

  insert into public.audit_log (actor_id, actor_role, action, target_table, target_id, before_state, after_state)
  values (auth.uid(), v_role, 'device_paired', 'devices', v_new,
          jsonb_build_object('revoked_device_ids', to_jsonb(v_old)),
          jsonb_build_object('device_id', v_new, 'home_id', p_home_id));
  return v_new;
end;
$$;

-- Redeems a partner reward: checks the balance and records the spend in one
-- step. The balance is every point earned minus what live redemptions spent.
-- The same request id returns the first redemption instead of spending twice.
create or replace function public.redeem_reward(p_reward_id uuid, p_request_id uuid)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_uid uuid := auth.uid();
  v_cost integer;
  v_balance integer;
  v_id uuid;
begin
  if v_uid is null then
    raise exception 'Sign in to redeem a reward';
  end if;
  if p_request_id is null then
    raise exception 'A request id is required';
  end if;

  -- One redemption at a time per person.
  perform pg_advisory_xact_lock(hashtextextended('redeem:' || v_uid::text, 0));

  select id into v_id from public.reward_redemptions
  where user_id = v_uid and request_id = p_request_id;
  if found then
    return v_id;
  end if;

  select points_cost into v_cost from public.partner_rewards
  where id = p_reward_id and is_active;
  if not found then
    raise exception 'This reward is not available';
  end if;

  select (select coalesce(sum(points), 0) from public.points where user_id = v_uid)
       - (select coalesce(sum(points_spent), 0) from public.reward_redemptions
           where user_id = v_uid and status <> 'cancelled')
  into v_balance;

  if v_balance < v_cost then
    raise exception 'Not enough points: % available, % needed', v_balance, v_cost;
  end if;

  insert into public.reward_redemptions (user_id, reward_id, points_spent, request_id)
  values (v_uid, p_reward_id, v_cost, p_request_id)
  returning id into v_id;
  return v_id;
end;
$$;

-- Saves this phone's Firebase token for the signed-in person. A token that
-- moved to another account on a shared phone is taken over.
create or replace function public.register_push_token(p_token text, p_platform text)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then
    raise exception 'Sign in to register for notifications';
  end if;
  insert into public.push_tokens (token, user_id, platform, updated_at)
  values (p_token, auth.uid(), p_platform, now())
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform, updated_at = now();
end;
$$;

-- The admin marks a home's open flags of one code as resolved, from the summary
-- view, without reading the raw rows.
create or replace function public.resolve_flags(p_home_id uuid, p_reason_code text)
returns integer
language plpgsql security definer set search_path = public as $$
declare v_n integer;
begin
  if not public.is_admin() then
    raise exception 'Only app_admin can resolve flags';
  end if;
  update public.flagged_readings
  set is_resolved = true, resolved_by = auth.uid(), resolved_at = now()
  where home_id = p_home_id and reason_code::text = p_reason_code and not is_resolved;
  get diagnostics v_n = row_count;

  insert into public.audit_log (actor_id, actor_role, action, target_table, target_id, before_state, after_state)
  values (auth.uid(), 'app_admin', 'flags_resolved', 'flagged_readings', p_home_id,
          null, jsonb_build_object('reason_code', p_reason_code, 'rows', v_n));
  return v_n;
end;
$$;

-- Guided setup: the appliance, its measured steps and the setup points in one
-- transaction. p_settings may carry on_threshold_w, max_power_w, min_on_s and
-- min_off_s; otherwise the threshold is half the smallest step, the maximum the
-- largest step plus 20%, and the durations goruck/nilm's general defaults.
drop function if exists public.save_calibrated_appliance_with_points(uuid, uuid, text, public.appliance_kind, uuid, jsonb);
create function public.save_calibrated_appliance_with_points(
  p_device_id uuid,
  p_home_id uuid,
  p_name text,
  p_kind public.appliance_kind,
  p_calibration_id uuid,
  p_states jsonb,
  p_settings jsonb default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_app_id uuid;
  v_owner uuid;
  v_st jsonb;
  v_min_step numeric;
  v_max_step numeric;
begin
  select h.owner_id into v_owner
  from public.homes h
  join public.devices d on d.home_id = h.id
  where d.id = p_device_id and h.id = p_home_id and d.revoked_at is null;

  if v_owner is distinct from auth.uid() then
    raise exception 'Unauthorized device/home calibration';
  end if;

  -- Re-running setup for the same appliance name replaces this calibration's
  -- steps instead of adding a second appliance or paying twice.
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

  select min(active_power_w), max(active_power_w) into v_min_step, v_max_step
  from public.appliance_states
  where appliance_id = v_app_id and calibration_id = p_calibration_id and not is_off_state
    and active_power_w > 0;

  update public.appliances set
    on_threshold_w = coalesce((p_settings ->> 'on_threshold_w')::numeric, round(v_min_step / 2.0, 1)),
    max_power_w    = coalesce((p_settings ->> 'max_power_w')::numeric, round(v_max_step * 1.2, 1)),
    min_on_s       = coalesce((p_settings ->> 'min_on_s')::integer, min_on_s),
    min_off_s      = coalesce((p_settings ->> 'min_off_s')::integer, min_off_s)
  where id = v_app_id;

  insert into public.points (user_id, home_id, source, appliance_id, points, idempotency_key)
  values (auth.uid(), p_home_id, 'setup_labelling', v_app_id, 25, 'setup:' || v_app_id::text)
  on conflict do nothing;

  return v_app_id;
end;
$$;

-- Writes one upload's detection result in one transaction: the event changes
-- and the live-status row (docs/07 section 2, steps 7 and 8). Called by
-- ingest-telemetry with the service role. p_expected_last is the live row's
-- last_recorded_at the detector started from (null on a meter's first upload).
-- If another upload moved it meanwhile, nothing is written and the call fails,
-- so an event is never counted twice. Event ops, one per event: 'close' sets
-- off_at on an existing event, 'reopen' clears it, 'insert' adds a new one;
-- closes run first so an appliance never has two open events, even for a moment.
create or replace function public.apply_detection(
  p_device_id     uuid,
  p_expected_last timestamptz,
  p_live          jsonb,
  p_events        jsonb default '[]'::jsonb,
  p_delete        uuid[] default '{}'
)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_home  uuid;
  v_last  timestamptz;
  v_found boolean;
begin
  -- The device row lock makes two uploads from one meter apply one at a time.
  select home_id into v_home from public.devices
  where id = p_device_id and revoked_at is null
  for update;
  if not found then
    raise exception 'Device % not found or revoked', p_device_id;
  end if;

  select last_recorded_at into v_last from public.device_live_status where device_id = p_device_id;
  v_found := found;
  if (v_found and v_last is distinct from p_expected_last) or (not v_found and p_expected_last is not null) then
    raise exception 'Detector state for device % changed; this upload''s detection is skipped', p_device_id
      using errcode = '40001';
  end if;
  if (p_live ->> 'last_recorded_at') is null
     or (v_found and (p_live ->> 'last_recorded_at')::timestamptz <= v_last) then
    raise exception 'The live row must move forward in time';
  end if;
  if exists (
    select 1 from jsonb_to_recordset(coalesce(p_events, '[]'::jsonb)) e(op text, appliance_id uuid)
    where e.op is null or e.op not in ('insert', 'close', 'reopen')
       or (e.op = 'insert' and not exists (
             select 1 from public.appliances a where a.id = e.appliance_id and a.device_id = p_device_id))
  ) then
    raise exception 'Every event needs a known op and an appliance on this meter';
  end if;
  if (select count(*) <> count(distinct e.id)
      from jsonb_to_recordset(coalesce(p_events, '[]'::jsonb)) e(id uuid)) then
    raise exception 'One op per event';
  end if;

  delete from public.appliance_events where device_id = p_device_id and id = any(coalesce(p_delete, '{}'));

  update public.appliance_events a set off_at = e.off_at
  from jsonb_to_recordset(coalesce(p_events, '[]'::jsonb)) e(id uuid, op text, off_at timestamptz)
  where e.op = 'close' and a.id = e.id and a.device_id = p_device_id;

  update public.appliance_events a set off_at = null
  from jsonb_to_recordset(coalesce(p_events, '[]'::jsonb)) e(id uuid, op text)
  where e.op = 'reopen' and a.id = e.id and a.device_id = p_device_id;

  insert into public.appliance_events (id, appliance_id, state_id, device_id, home_id, on_at, off_at, avg_power_w)
  select e.id, e.appliance_id, e.state_id, p_device_id, v_home, e.on_at, e.off_at, e.avg_power_w
  from jsonb_to_recordset(coalesce(p_events, '[]'::jsonb))
       e(id uuid, op text, appliance_id uuid, state_id uuid, on_at timestamptz, off_at timestamptz, avg_power_w numeric)
  where e.op = 'insert';

  insert into public.device_live_status (device_id, home_id, last_recorded_at, final_state, active_power_w,
                                         reactive_power_var, voltage_v, power_factor, unknown_power_w,
                                         level_w, level_var, change_at, updated_at)
  values (p_device_id, v_home, (p_live ->> 'last_recorded_at')::timestamptz,
          coalesce(p_live -> 'final_state', '{}'::jsonb), (p_live ->> 'active_power_w')::numeric,
          (p_live ->> 'reactive_power_var')::numeric, (p_live ->> 'voltage_v')::numeric,
          (p_live ->> 'power_factor')::numeric, coalesce((p_live ->> 'unknown_power_w')::numeric, 0),
          (p_live ->> 'level_w')::numeric, (p_live ->> 'level_var')::numeric,
          (p_live ->> 'change_at')::timestamptz, now())
  on conflict (device_id) do update
    set home_id = excluded.home_id, last_recorded_at = excluded.last_recorded_at,
        final_state = excluded.final_state, active_power_w = excluded.active_power_w,
        reactive_power_var = excluded.reactive_power_var, voltage_v = excluded.voltage_v,
        power_factor = excluded.power_factor, unknown_power_w = excluded.unknown_power_w,
        level_w = excluded.level_w, level_var = excluded.level_var, change_at = excluded.change_at,
        updated_at = excluded.updated_at;
end;
$$;

-- ----------------------------------------------------------------------------
-- 21. Row-level security (docs/06-data-model.md section 3).
-- ----------------------------------------------------------------------------
alter table appliance_events enable row level security;
alter table push_tokens enable row level security;
alter table news_feeds enable row level security;
alter table news_items enable row level security;

-- Devices are created only by pair_device; the owner reads them.
drop policy if exists devices_owner_all on devices;
drop policy if exists devices_owner_select on devices;
create policy devices_owner_select on devices
  for select using (exists (select 1 from homes h where h.id = devices.home_id and h.owner_id = auth.uid()));
drop policy if exists devices_admin_select on devices;
create policy devices_admin_select on devices
  for select using (is_admin());

drop policy if exists device_live_status_technician_select on device_live_status;
create policy device_live_status_technician_select on device_live_status
  for select using (exists (select 1 from complaints c
                            where c.home_id = device_live_status.home_id and c.assigned_to = auth.uid()));

drop policy if exists appliance_events_owner_select on appliance_events;
create policy appliance_events_owner_select on appliance_events
  for select using (exists (select 1 from homes h where h.id = appliance_events.home_id and h.owner_id = auth.uid()));

drop policy if exists push_tokens_self_all on push_tokens;
create policy push_tokens_self_all on push_tokens
  for all using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists news_feeds_admin_all on news_feeds;
create policy news_feeds_admin_all on news_feeds
  for all using (is_admin()) with check (is_admin());
drop policy if exists news_items_admin_all on news_items;
create policy news_items_admin_all on news_items
  for all using (is_admin()) with check (is_admin());

-- Reference data: signed-in people read it, admins edit it.
drop policy if exists badge_catalogue_read on badge_catalogue;
create policy badge_catalogue_read on badge_catalogue
  for select to authenticated using (true);
drop policy if exists badge_catalogue_admin_all on badge_catalogue;
create policy badge_catalogue_admin_all on badge_catalogue
  for all to authenticated using (is_admin()) with check (is_admin());

drop policy if exists levels_read on levels;
create policy levels_read on levels
  for select to authenticated using (true);
drop policy if exists levels_admin_all on levels;
create policy levels_admin_all on levels
  for all to authenticated using (is_admin()) with check (is_admin());

drop policy if exists partner_rewards_read on partner_rewards;
create policy partner_rewards_read on partner_rewards
  for select to authenticated using (is_active = true);
drop policy if exists partner_rewards_admin_all on partner_rewards;
create policy partner_rewards_admin_all on partner_rewards
  for all to authenticated using (is_admin()) with check (is_admin());

-- Redemptions go through redeem_reward(); the admin reads them and marks them issued.
drop policy if exists reward_redemptions_self_all on reward_redemptions;
drop policy if exists reward_redemptions_self_select on reward_redemptions;
create policy reward_redemptions_self_select on reward_redemptions
  for select using (user_id = auth.uid());
drop policy if exists reward_redemptions_admin_select on reward_redemptions;
create policy reward_redemptions_admin_select on reward_redemptions
  for select using (is_admin());
drop policy if exists reward_redemptions_admin_update on reward_redemptions;
create policy reward_redemptions_admin_update on reward_redemptions
  for update using (is_admin()) with check (is_admin());

-- ----------------------------------------------------------------------------
-- 22. Privileges. Supabase grants the API roles everything by default; these
--     revokes leave clients only the writes the matrix allows.
-- ----------------------------------------------------------------------------
grant select, insert, update, delete on appliance_events, push_tokens, news_feeds, news_items
  to authenticated, service_role;

revoke insert, update, delete on devices from authenticated, anon;
revoke insert, update, delete on appliance_events from authenticated, anon;
revoke insert, update, delete on reward_redemptions from authenticated, anon;
grant update (status) on reward_redemptions to authenticated;
revoke all on push_tokens, news_feeds, news_items, appliance_events from anon;

revoke all on public.v_cycle_projection, public.v_next7_forecast, public.v_monthly_report,
              public.v_leaderboard, public.admin_device_status from public, anon;
grant select on public.v_cycle_projection, public.v_next7_forecast, public.v_monthly_report,
                public.v_leaderboard, public.admin_device_status to authenticated;

-- Views run as their owner, past row-level security, and Postgres makes a
-- single-table view such as admin_homes_overview writable: an insert through it
-- could plant a home for anyone. Clients only read views.
revoke insert, update, delete on public.admin_homes_overview, public.admin_flagged_summary,
  public.admin_device_status, public.v_cycle_projection, public.v_next7_forecast,
  public.v_monthly_report, public.v_leaderboard from public, anon, authenticated;
revoke all on public.admin_homes_overview, public.admin_flagged_summary from anon;
-- TRUNCATE skips row-level security; no client needs it, nor TRIGGER or REFERENCES.
revoke truncate, trigger, references on all tables in schema public from public, anon, authenticated;

-- Server-side functions: closed to every client role.
revoke execute on function public.home_cycle_bounds(uuid, timestamptz) from public, anon, authenticated;
revoke execute on function public.rollup_hourly_summaries_25h(timestamptz) from public, anon, authenticated;
revoke execute on function public.cleanup_old_readings(integer, timestamptz) from public, anon, authenticated;
revoke execute on function public.cleanup_old_news(timestamptz) from public, anon, authenticated;
revoke execute on function public.capture_event_windows(timestamptz, integer) from public, anon, authenticated;
revoke execute on function public.always_on_w(uuid, timestamptz, timestamptz) from public, anon, authenticated;
revoke execute on function public.appliance_energy_kwh(uuid, timestamptz, timestamptz) from public, anon, authenticated;
revoke execute on function public.unattributed_share(uuid, timestamptz, timestamptz) from public, anon, authenticated;
revoke execute on function public.generate_tips(uuid) from public, anon, authenticated;
revoke execute on function public.run_daily_checks(date) from public, anon, authenticated;
revoke execute on function public.apply_detection(uuid, timestamptz, jsonb, jsonb, uuid[]) from public, anon, authenticated;
revoke execute on function public.award_daily_points(date) from public, anon, authenticated;
revoke execute on function public.award_badge(uuid, text) from public, anon, authenticated;
revoke execute on function public.check_user_badges(uuid) from public, anon, authenticated;
revoke execute on function public.recompute_user_gamification(uuid, date) from public, anon, authenticated;
revoke execute on function public.notifications_enabled(uuid, text) from public, anon, authenticated;
revoke execute on function public.notify_new_tip() from public, anon, authenticated;
revoke execute on function public.audit_tariff_change() from public, anon, authenticated;
revoke execute on function public.opening_kwh_in_cycle(public.homes, timestamptz, timestamptz) from public, anon, authenticated;
grant execute on function public.home_cycle_bounds(uuid, timestamptz) to service_role;
grant execute on function public.rollup_hourly_summaries_25h(timestamptz) to service_role;
grant execute on function public.cleanup_old_readings(integer, timestamptz) to service_role;
grant execute on function public.cleanup_old_news(timestamptz) to service_role;
grant execute on function public.capture_event_windows(timestamptz, integer) to service_role;
grant execute on function public.always_on_w(uuid, timestamptz, timestamptz) to service_role;
grant execute on function public.appliance_energy_kwh(uuid, timestamptz, timestamptz) to service_role;
grant execute on function public.unattributed_share(uuid, timestamptz, timestamptz) to service_role;
grant execute on function public.generate_tips(uuid) to service_role;
grant execute on function public.run_daily_checks(date) to service_role;
grant execute on function public.award_daily_points(date) to service_role;
grant execute on function public.award_badge(uuid, text) to service_role;
grant execute on function public.check_user_badges(uuid) to service_role;
grant execute on function public.recompute_user_gamification(uuid, date) to service_role;
grant execute on function public.notifications_enabled(uuid, text) to service_role;
grant execute on function public.opening_kwh_in_cycle(public.homes, timestamptz, timestamptz) to service_role;

-- Functions the app calls: signed-in people only. Each checks the caller inside.
-- price_kwh_egp reads only the public tariff, so the views may call it.
revoke execute on function public.price_kwh_egp(numeric, date) from public, anon;
revoke execute on function public.calculate_home_cycle_bill_egp(uuid, timestamptz) from public, anon;
revoke execute on function public.cycle_projection(uuid, timestamptz) from public, anon;
revoke execute on function public.next7_forecast(uuid, timestamptz) from public, anon;
revoke execute on function public.replace_tariff(date, jsonb) from public, anon;
revoke execute on function public.pair_device(uuid, text, text) from public, anon;
revoke execute on function public.redeem_reward(uuid, uuid) from public, anon;
revoke execute on function public.register_push_token(text, text) from public, anon;
revoke execute on function public.resolve_flags(uuid, text) from public, anon;
revoke execute on function public.save_calibrated_appliance_with_points(uuid, uuid, text, public.appliance_kind, uuid, jsonb, jsonb) from public, anon;
grant execute on function public.price_kwh_egp(numeric, date) to authenticated, service_role;
grant execute on function public.calculate_home_cycle_bill_egp(uuid, timestamptz) to authenticated, service_role;
grant execute on function public.cycle_projection(uuid, timestamptz) to authenticated, service_role;
grant execute on function public.next7_forecast(uuid, timestamptz) to authenticated, service_role;
grant execute on function public.replace_tariff(date, jsonb) to authenticated, service_role;
grant execute on function public.pair_device(uuid, text, text) to authenticated, service_role;
grant execute on function public.redeem_reward(uuid, uuid) to authenticated, service_role;
grant execute on function public.register_push_token(text, text) to authenticated, service_role;
grant execute on function public.resolve_flags(uuid, text) to authenticated, service_role;
grant execute on function public.save_calibrated_appliance_with_points(uuid, uuid, text, public.appliance_kind, uuid, jsonb, jsonb) to authenticated, service_role;

-- ----------------------------------------------------------------------------
-- 23. Schedules. pg_cron runs in UTC; the nightly jobs work on yesterday in
--     Cairo. Skipped where pg_cron is not installed (the local test database).
-- ----------------------------------------------------------------------------
create or replace function public.run_nightly_jobs(p_day date default null)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  v_day date := coalesce(p_day, (now() at time zone 'Africa/Cairo')::date - 1);
  v_result jsonb := jsonb_build_object('day', v_day);
begin
  v_result := v_result || jsonb_build_object('flags', public.run_daily_checks(v_day));
  v_result := v_result || jsonb_build_object('event_rows', public.capture_event_windows());
  v_result := v_result || jsonb_build_object('tips', public.generate_tips());
  v_result := v_result || jsonb_build_object('tip_results', public.compute_tip_meter_results());
  v_result := v_result || jsonb_build_object('points', public.award_daily_points(v_day));
  v_result := v_result || jsonb_build_object('readings_deleted', public.cleanup_old_readings());
  v_result := v_result || jsonb_build_object('news_deleted', public.cleanup_old_news());
  return v_result;
end;
$$;

revoke execute on function public.run_nightly_jobs(date) from public, anon, authenticated;
grant execute on function public.run_nightly_jobs(date) to service_role;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.unschedule(jobid) from cron.job
    where jobname in ('rollup-hourly', 'capture-events', 'cleanup-raw', 'tip-generate',
                      'tip-results', 'ecowatt-rollup', 'ecowatt-nightly');
    perform cron.schedule('ecowatt-rollup', '5 * * * *',
                          'select public.rollup_hourly_summaries_25h()');
    perform cron.schedule('ecowatt-nightly', '0 1 * * *',
                          'select public.run_nightly_jobs()');
  end if;
end;
$$;

commit;
