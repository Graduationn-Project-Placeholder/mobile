-- DB-12 to DB-14: cycle projection, 7-day forecast, monthly report and the
-- admin meter status. Run by supabase/tests/run.sh. One transaction, rolled
-- back at the end.

begin;

select tests.add_user('00000000-0000-0000-0000-0000000000a1');
select tests.add_user('00000000-0000-0000-0000-0000000000a2');
select tests.add_user('00000000-0000-0000-0000-0000000000a3', 'app_admin');
select tests.add_user('00000000-0000-0000-0000-0000000000a4', 'technician');

-- ---------------------------------------------------------------------------
-- DB-12: cycle projection, read at 00:00 on 11 March 2026 (cycle 1 March to
-- 1 April, 21 days left). Every home below belongs to user a1.
-- ---------------------------------------------------------------------------
create temp table p_at as select tests.cairo('2026-03-11') as t;
create function pg_temp.home(p_n integer, p_opening numeric default 0) returns uuid language plpgsql as $$
declare v_home uuid := ('00000000-0000-0000-0000-0000000001' || lpad(p_n::text, 2, '0'))::uuid;
begin
  perform tests.add_home(v_home, '00000000-0000-0000-0000-0000000000a1');
  perform tests.add_device(('00000000-0000-0000-0000-0000000002' || lpad(p_n::text, 2, '0'))::uuid, v_home);
  if p_opening > 0 then
    update public.homes set opening_kwh = p_opening, opening_kwh_recorded_at = tests.cairo('2026-03-01', '08:00')
    where id = v_home;
  end if;
  return v_home;
end;
$$;
create function pg_temp.dev(p_n integer) returns uuid language sql as $$
  select ('00000000-0000-0000-0000-0000000002' || lpad(p_n::text, 2, '0'))::uuid
$$;

select pg_temp.home(1);       -- no data
select pg_temp.home(2, 30);   -- no data, opening 30 kWh
select pg_temp.home(3);       -- exactly one day of data
select pg_temp.home(4);       -- 23 hours of data
select pg_temp.home(5);       -- ten days of data
select pg_temp.home(6, 30);   -- ten days of data, opening 30 kWh
select pg_temp.home(7);       -- slow: the next boundary is after the cycle ends

-- 0.5 kWh an hour = 12 kWh a day.
select tests.add_hourly(pg_temp.dev(3), (select t from p_at) - interval '24 hours', 24, 0.5);
select tests.add_hourly(pg_temp.dev(4), (select t from p_at) - interval '23 hours', 23, 0.5);
select tests.add_hourly(pg_temp.dev(5), tests.cairo('2026-03-01'), 240, 0.5);
select tests.add_hourly(pg_temp.dev(6), tests.cairo('2026-03-01'), 240, 0.5);
select tests.add_hourly(pg_temp.dev(7), tests.cairo('2026-03-01'), 240, 1 / 24.0);

create temp table proj as
select h.id, p.*
from public.homes h
cross join lateral public.cycle_projection(h.id, (select t from p_at)) p
where h.owner_id = '00000000-0000-0000-0000-0000000000a1';
create function pg_temp.p(p_n integer) returns proj language sql as $$
  select * from proj where id = ('00000000-0000-0000-0000-0000000001' || lpad(p_n::text, 2, '0'))::uuid
$$;

select tests.ok('DB-12 cycle bounds',
  (pg_temp.p(1)).cycle_start = tests.cairo('2026-03-01') and (pg_temp.p(1)).cycle_end = tests.cairo('2026-04-01'));
select tests.eq('DB-12 days left', (pg_temp.p(1)).days_left, 21);

select tests.eq('DB-12 no data: kWh so far',      (pg_temp.p(1)).kwh_so_far, 0);
select tests.eq('DB-12 no data: bill so far',     (pg_temp.p(1)).bill_so_far_egp, 1.00);
select tests.eq('DB-12 no data: no daily average', (pg_temp.p(1)).daily_avg_kwh, null);
select tests.eq('DB-12 no data: no projection',   (pg_temp.p(1)).projected_kwh, null);
select tests.eq('DB-12 no data: no projected bill', (pg_temp.p(1)).projected_egp, null);
select tests.eq('DB-12 no data: next boundary',   (pg_temp.p(1)).next_boundary_kwh, 50);
select tests.eq('DB-12 no data: no days to boundary', (pg_temp.p(1)).days_to_boundary, null);

select tests.eq('DB-12 opening only: kWh so far',  (pg_temp.p(2)).kwh_so_far, 30);
select tests.eq('DB-12 opening only: bill so far', (pg_temp.p(2)).bill_so_far_egp, 21.40);
select tests.eq('DB-12 opening only: no projection', (pg_temp.p(2)).projected_kwh, null);

select tests.eq('DB-12 one day: daily average',   (pg_temp.p(3)).daily_avg_kwh, 12);
select tests.eq('DB-12 one day: projection',      (pg_temp.p(3)).projected_kwh, 264);
select tests.eq('DB-12 one day: projected bill',  (pg_temp.p(3)).projected_egp, 300.20);
select tests.eq('DB-12 one day: next boundary',   (pg_temp.p(3)).next_boundary_kwh, 50);
select tests.eq('DB-12 one day: days to boundary', (pg_temp.p(3)).days_to_boundary, 3.2);

select tests.eq('DB-12 23 hours: kWh so far',      (pg_temp.p(4)).kwh_so_far, 11.5);
select tests.eq('DB-12 23 hours: too little to project', (pg_temp.p(4)).projected_kwh, null);

select tests.eq('DB-12 ten days: kWh so far',     (pg_temp.p(5)).kwh_so_far, 120);
select tests.eq('DB-12 ten days: bill so far',    (pg_temp.p(5)).bill_so_far_egp, 120.00);
select tests.eq('DB-12 ten days: daily average',  (pg_temp.p(5)).daily_avg_kwh, 12);
select tests.eq('DB-12 ten days: projection',     (pg_temp.p(5)).projected_kwh, 372);
select tests.eq('DB-12 ten days: projected bill', (pg_temp.p(5)).projected_egp, 480.40);
select tests.eq('DB-12 ten days: next boundary',  (pg_temp.p(5)).next_boundary_kwh, 200);
select tests.eq('DB-12 ten days: days to boundary', (pg_temp.p(5)).days_to_boundary, 6.7);

select tests.eq('DB-12 ten days + opening: kWh so far',    (pg_temp.p(6)).kwh_so_far, 150);
select tests.eq('DB-12 ten days + opening: bill so far',   (pg_temp.p(6)).bill_so_far_egp, 148.50);
select tests.eq('DB-12 ten days + opening: average ignores the opening', (pg_temp.p(6)).daily_avg_kwh, 12);
select tests.eq('DB-12 ten days + opening: projection',    (pg_temp.p(6)).projected_kwh, 402);
select tests.eq('DB-12 ten days + opening: projected bill', (pg_temp.p(6)).projected_egp, 538.90);
select tests.eq('DB-12 ten days + opening: days to boundary', (pg_temp.p(6)).days_to_boundary, 4.2);

select tests.eq('DB-12 slow home: boundary after the cycle ends, no countdown', (pg_temp.p(7)).days_to_boundary, null);
select tests.eq('DB-12 slow home: next boundary still shown', (pg_temp.p(7)).next_boundary_kwh, 50);

-- Only the owner and the admin read a projection.
select tests.as_user('00000000-0000-0000-0000-0000000000a2');
select tests.refused('DB-12 another user',
  $q$select * from public.cycle_projection('00000000-0000-0000-0000-000000000105')$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000a4', 'technician');
select tests.refused('DB-12 technician',
  $q$select * from public.cycle_projection('00000000-0000-0000-0000-000000000105')$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000a3', 'app_admin');
select tests.eq('DB-12 admin reads it',
  (select kwh_so_far from public.cycle_projection('00000000-0000-0000-0000-000000000105', tests.cairo('2026-03-11'))), 120);
select tests.as_anon();
select tests.refused('DB-12 anonymous',
  $q$select * from public.cycle_projection('00000000-0000-0000-0000-000000000105')$q$);
select tests.as_owner();

-- ---------------------------------------------------------------------------
-- DB-13: the next 7 days, read at noon on Friday 20 March 2026. A day's kWh is
-- its weekday number plus one (Sunday 1 ... Saturday 7), so each forecast day
-- must equal its own weekday's value.
-- ---------------------------------------------------------------------------
create temp table f_at as select tests.cairo('2026-03-20', '12:00') as t, date '2026-03-20' as today;
create function pg_temp.fill_days(p_device uuid, p_first date, p_last date, p_skip date default null)
returns void language plpgsql as $$
begin
  perform tests.add_hourly(p_device, tests.cairo(d::date), 24, (extract(dow from d) + 1) / 24.0)
  from generate_series(p_first, p_last, interval '1 day') d
  where d::date is distinct from p_skip;
end;
$$;

select pg_temp.home(11);   -- four full weeks, one short day
select pg_temp.home(12);   -- exactly seven full days
select pg_temp.home(13);   -- six full days
select pg_temp.home(14);   -- seven days, one of them short
select pg_temp.fill_days(pg_temp.dev(11), date '2026-02-20', date '2026-03-19', date '2026-03-13');
select tests.add_hourly(pg_temp.dev(11), tests.cairo('2026-03-13'), 19, 100);   -- 19 hours: left out
select pg_temp.fill_days(pg_temp.dev(12), date '2026-03-13', date '2026-03-19');
select pg_temp.fill_days(pg_temp.dev(13), date '2026-03-14', date '2026-03-19');
select pg_temp.fill_days(pg_temp.dev(14), date '2026-03-14', date '2026-03-19');
select tests.add_hourly(pg_temp.dev(14), tests.cairo('2026-03-13'), 19, 1);
-- Data on today and before the 28-day window is not used.
select tests.add_hourly(pg_temp.dev(11), tests.cairo('2026-03-20'), 12, 50);
select tests.add_hourly(pg_temp.dev(11), tests.cairo('2026-02-19'), 24, 50);

create temp table f11 as select * from public.next7_forecast('00000000-0000-0000-0000-000000000111', (select t from f_at));
select tests.eq('DB-13 four weeks: seven rows', (select count(*) from f11), 7);
select tests.ok('DB-13 four weeks: days are tomorrow to a week ahead',
  (select min(forecast_day) = date '2026-03-21' and max(forecast_day) = date '2026-03-27' from f11));
select tests.ok('DB-13 four weeks: each day is its weekday''s average',
  (select bool_and(expected_kwh = extract(dow from forecast_day) + 1) from f11));
select tests.ok('DB-13 four weeks: four samples a weekday, except Friday',
  (select bool_and(sample_days = case when extract(dow from forecast_day) = 5 then 3 else 4 end) from f11));
select tests.eq('DB-13 short Friday left out of Friday''s average',
  (select expected_kwh from f11 where forecast_day = date '2026-03-27'), 6);

create temp table f12 as select * from public.next7_forecast('00000000-0000-0000-0000-000000000112', (select t from f_at));
select tests.eq('DB-13 seven days: seven rows', (select count(*) from f12), 7);
select tests.ok('DB-13 seven days: one sample each, right weekday',
  (select bool_and(sample_days = 1 and expected_kwh = extract(dow from forecast_day) + 1) from f12));

select tests.eq('DB-13 six days: no forecast',
  (select count(*) from public.next7_forecast('00000000-0000-0000-0000-000000000113', (select t from f_at))), 0);
select tests.eq('DB-13 seven days with one short: no forecast',
  (select count(*) from public.next7_forecast('00000000-0000-0000-0000-000000000114', (select t from f_at))), 0);
select tests.eq('DB-13 no data: no forecast',
  (select count(*) from public.next7_forecast('00000000-0000-0000-0000-000000000101', (select t from f_at))), 0);

select tests.as_user('00000000-0000-0000-0000-0000000000a2');
select tests.refused('DB-13 another user',
  $q$select * from public.next7_forecast('00000000-0000-0000-0000-000000000111')$q$);
select tests.as_owner();

-- The two views show the signed-in person's own homes at today's date. User a2
-- gets a home with the last seven days filled.
select tests.add_home('00000000-0000-0000-0000-0000000001f1', '00000000-0000-0000-0000-0000000000a2');
select tests.add_device('00000000-0000-0000-0000-0000000002f1', '00000000-0000-0000-0000-0000000001f1');
select pg_temp.fill_days('00000000-0000-0000-0000-0000000002f1',
  (now() at time zone 'Africa/Cairo')::date - 7, (now() at time zone 'Africa/Cairo')::date - 1);

select tests.as_user('00000000-0000-0000-0000-0000000000a2');
select tests.eq('DB-12 view: own homes only', tests.visible('public.v_cycle_projection'), 1);
select tests.eq('DB-13 view: own forecast', tests.visible('public.v_next7_forecast'), 7);
select tests.ok('DB-13 view: only own home',
  (select bool_and(home_id = '00000000-0000-0000-0000-0000000001f1') from public.v_next7_forecast));
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.eq('DB-12 view: a1 sees its 11 homes', tests.visible('public.v_cycle_projection'), 11);
select tests.eq('DB-13 view: a1 has no recent data', tests.visible('public.v_next7_forecast'), 0);
select tests.as_user('00000000-0000-0000-0000-0000000000a4', 'technician');
select tests.eq('DB-12 view: technician sees nothing', tests.visible('public.v_cycle_projection'), 0);
select tests.as_anon();
select tests.ok('DB-12 view: anonymous refused', tests.visible('public.v_cycle_projection') = -1);
select tests.ok('DB-13 view: anonymous refused', tests.visible('public.v_next7_forecast') = -1);
select tests.as_owner();

-- ---------------------------------------------------------------------------
-- DB-14: the monthly report.
-- ---------------------------------------------------------------------------
select tests.add_home('00000000-0000-0000-0000-0000000001e1', '00000000-0000-0000-0000-0000000000a1', 'Alexandria');
select tests.add_home('00000000-0000-0000-0000-0000000001e2', '00000000-0000-0000-0000-0000000000a2', 'Canal');
update public.homes set address_line = '12 Secret Street' where id = '00000000-0000-0000-0000-0000000001e1';
select tests.add_device('00000000-0000-0000-0000-0000000002e1', '00000000-0000-0000-0000-0000000001e1');
select tests.add_device('00000000-0000-0000-0000-0000000002e2', '00000000-0000-0000-0000-0000000001e2');

-- Home e1: 20 kWh in January (the last hour is 23:00 on 31 January in Cairo),
-- 20 kWh in February (the first hour is 00:00 on 1 February in Cairo).
select tests.add_hourly('00000000-0000-0000-0000-0000000002e1', tests.cairo('2026-01-31', '14:00'), 10, 2);
select tests.add_hourly('00000000-0000-0000-0000-0000000002e1', tests.cairo('2026-02-01', '00:00'), 5, 4);
update public.hourly_summaries set max_power_w = 1500
where device_id = '00000000-0000-0000-0000-0000000002e1' and hour_start = tests.cairo('2026-01-31', '20:00');
-- Home e2: 150 kWh in February.
select tests.add_hourly('00000000-0000-0000-0000-0000000002e2', tests.cairo('2026-02-02'), 100, 1.5);

-- January activity at home e1: 2 flags, 1 complaint, 2 tips (1 acted on), 15 points.
insert into public.flagged_readings (device_id, home_id, received_at, reason_code, group_no, raw_payload)
values ('00000000-0000-0000-0000-0000000002e1', '00000000-0000-0000-0000-0000000001e1', tests.cairo('2026-01-10'), 'gap', 2, '{}'),
       ('00000000-0000-0000-0000-0000000002e1', '00000000-0000-0000-0000-0000000001e1', tests.cairo('2026-01-11'), 'gap', 2, '{}'),
       ('00000000-0000-0000-0000-0000000002e1', '00000000-0000-0000-0000-0000000001e1', tests.cairo('2026-02-11'), 'gap', 2, '{}');
insert into public.complaints (home_id, raised_by, category, description, created_at)
select '00000000-0000-0000-0000-0000000001e1', '00000000-0000-0000-0000-0000000000a1', min(e), 'Lights flicker', tests.cairo('2026-01-12')
from unnest(enum_range(null::public.complaint_category)) e;
insert into public.tips (home_id, rule_id, title, suggested_action, shown_at, acted_on, acted_on_at)
values ('00000000-0000-0000-0000-0000000001e1', 'goal_pace', 'T1', 'A1', tests.cairo('2026-01-05'), true, tests.cairo('2026-01-06')),
       ('00000000-0000-0000-0000-0000000001e1', 'tariff_cliff', 'T2', 'A2', tests.cairo('2026-01-07'), false, null);
insert into public.points (user_id, home_id, source, points, created_at)
values ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000001e1', 'tip_response', 15, tests.cairo('2026-01-06'));

select tests.as_user('00000000-0000-0000-0000-0000000000a3', 'app_admin');
create temp table rep as
select * from public.v_monthly_report
where home_id in ('00000000-0000-0000-0000-0000000001e1', '00000000-0000-0000-0000-0000000001e2');
select tests.as_owner();

select tests.eq('DB-14 one row per home per month', (select count(*) from rep), 3);
select tests.ok('DB-14 months in Cairo time',
  (select array_agg(month order by month) = array[date '2026-01-01', date '2026-02-01']
     from rep where home_id = '00000000-0000-0000-0000-0000000001e1'));
select tests.ok('DB-14 January row for e1',
  (select kwh = 20 and estimated_bill_egp = 14.60 and peak_power_w = 1500 and hours_of_data = 10
      and flag_count = 2 and complaint_count = 1 and tips_shown = 2 and tips_acted = 1
      and points_awarded = 15 and distribution_area = 'Alexandria'
     from rep where home_id = '00000000-0000-0000-0000-0000000001e1' and month = date '2026-01-01'));
select tests.ok('DB-14 February row for e1',
  (select kwh = 20 and hours_of_data = 5 and flag_count = 1 and complaint_count = 0 and tips_shown = 0
     from rep where home_id = '00000000-0000-0000-0000-0000000001e1' and month = date '2026-02-01'));
select tests.ok('DB-14 February row for e2',
  (select kwh = 150 and estimated_bill_egp = 148.50 and distribution_area = 'Canal'
     from rep where home_id = '00000000-0000-0000-0000-0000000001e2'));
select tests.eq('DB-14 no names, addresses, owners or readings in the columns',
  (select count(*) from information_schema.columns
    where table_schema = 'public' and table_name = 'v_monthly_report'
      and column_name in ('name', 'address_line', 'owner_id', 'raised_by', 'description',
                          'active_power_w', 'voltage_v', 'recorded_at', 'email')), 0);

select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.eq('DB-14 a user sees no report rows', tests.visible('public.v_monthly_report'), 0);
select tests.as_user('00000000-0000-0000-0000-0000000000a4', 'technician');
select tests.eq('DB-14 a technician sees no report rows', tests.visible('public.v_monthly_report'), 0);
select tests.as_anon();
select tests.ok('DB-14 anonymous refused', tests.visible('public.v_monthly_report') = -1);
select tests.as_owner();

-- The admin's meter status: online means a row in the last 5 minutes.
insert into public.device_live_status (device_id, home_id, last_recorded_at, final_state, active_power_w)
values ('00000000-0000-0000-0000-0000000002e1', '00000000-0000-0000-0000-0000000001e1', now() - interval '1 minute', '{}', 300),
       ('00000000-0000-0000-0000-0000000002e2', '00000000-0000-0000-0000-0000000001e2', now() - interval '6 minutes', '{}', 300);
select tests.as_user('00000000-0000-0000-0000-0000000000a3', 'app_admin');
select tests.ok('DB-14 status: recent meter online',
  (select online from public.admin_device_status where device_id = '00000000-0000-0000-0000-0000000002e1'));
select tests.ok('DB-14 status: quiet meter offline',
  (select not online from public.admin_device_status where device_id = '00000000-0000-0000-0000-0000000002e2'));
select tests.ok('DB-14 status: meter that never reported offline',
  (select not online from public.admin_device_status where device_id = '00000000-0000-0000-0000-000000000201'));
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.eq('DB-14 status: hidden from users', tests.visible('public.admin_device_status'), 0);
select tests.as_owner();

rollback;
