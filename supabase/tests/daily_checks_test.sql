-- DB-15 to DB-25: the nightly data checks, run_daily_checks(), for Tuesday
-- 10 March 2026 (Cairo). Every scenario has its own owner, home and meter, and
-- its own distribution area unless the scenario is about areas.
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

create temp table d as select date '2026-03-10' as day;

create function pg_temp.u(n integer) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-00000000a0' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.h(n integer) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-00000000b0' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.c(n integer) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-00000000c0' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.t(p_time text, p_days integer default 0) returns timestamptz language sql as $$
  select tests.cairo(date '2026-03-10' + p_days, p_time::time) $$;

-- Owner, home and meter number n in area p_area.
create function pg_temp.scenario(n integer, p_area text, p_goal numeric default null,
                                 p_created timestamptz default null)
returns void language plpgsql as $$
begin
  perform tests.add_user(pg_temp.u(n));
  perform tests.add_home(pg_temp.h(n), pg_temp.u(n), p_area, 1, p_goal);
  -- Paired 90 days before the checked day unless the scenario says otherwise.
  perform tests.add_device(pg_temp.c(n), pg_temp.h(n), coalesce(p_created, pg_temp.t('00:00', -90)));
end;
$$;

-- A normal stretch: a row a minute at about 300 W, never two identical rows.
-- A stretch at 0 W stays exactly zero.
create function pg_temp.fill(n integer, p_from timestamptz, p_to timestamptz,
                             p_power numeric default 300, p_step interval default '60 seconds')
returns void language plpgsql as $$
begin
  perform tests.add_readings(pg_temp.c(n), p_from, p_to, p_power, p_step,
                             case when p_power > 0 then 1 else 0 end);
end;
$$;

-- The day with a hole from p_gap_from (last row one minute before) to p_gap_to.
create function pg_temp.fill_with_gap(n integer, p_gap_from text, p_gap_to text) returns void language plpgsql as $$
begin
  perform pg_temp.fill(n, pg_temp.t('00:00'), pg_temp.t(p_gap_from));
  perform pg_temp.fill(n, pg_temp.t(p_gap_to), pg_temp.t('00:00', 1));
end;
$$;

-- Readings from p_from to p_to (both included) set to exactly p_power.
create function pg_temp.set_power(n integer, p_from text, p_to text, p_power numeric) returns void language sql as $$
  update public.readings set active_power_w = p_power, max_power_w = p_power
  where device_id = pg_temp.c(n) and recorded_at between pg_temp.t(p_from) and pg_temp.t(p_to);
$$;

create function pg_temp.f(n integer, p_code text) returns bigint language sql as $$
  select count(*) from public.flagged_readings
  where device_id = pg_temp.c(n) and check_day = date '2026-03-10' and reason_code::text = p_code $$;
create function pg_temp.fall(n integer) returns bigint language sql as $$
  select count(*) from public.flagged_readings where device_id = pg_temp.c(n) and check_day = date '2026-03-10' $$;
create function pg_temp.nt(n integer, p_kind text) returns bigint language sql as $$
  select count(*) from public.notifications where user_id = pg_temp.u(n) and kind = p_kind $$;

-- The admin who receives suggested area alerts.
select tests.add_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');

-- ---- DB-15: gaps -------------------------------------------------------------
select pg_temp.scenario(1, null);  select pg_temp.fill(1, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
select pg_temp.scenario(2, null);     select pg_temp.fill_with_gap(2, '10:00', '10:03');  -- 09:59 -> 10:03
select pg_temp.scenario(3, null);     select pg_temp.fill_with_gap(3, '10:00', '10:05');  -- 6 minutes
select pg_temp.scenario(4, null);    select pg_temp.fill_with_gap(4, '10:00', '10:30');  -- 31 minutes
select pg_temp.scenario(5, null);    select pg_temp.fill_with_gap(5, '10:00', '10:29');  -- 30 minutes
-- Paired at noon: nothing before noon is missing.
select pg_temp.scenario(17, null, null, pg_temp.t('12:00'));
select pg_temp.fill(17, pg_temp.t('12:00'), pg_temp.t('00:00', 1));
-- Revoked at 15:00: nothing after is missing.
select pg_temp.scenario(18, null);
select pg_temp.fill(18, pg_temp.t('00:00'), pg_temp.t('15:00'));
update public.devices set revoked_at = pg_temp.t('15:00') where id = pg_temp.c(18);
-- Paired the next day: not checked at all.
select pg_temp.scenario(19, null, null, pg_temp.t('09:00', 1));
-- A gap across midnight: last row 23:50 the day before, next 00:20.
select pg_temp.scenario(20, null);
select pg_temp.fill(20, pg_temp.t('22:00', -1), pg_temp.t('23:50:30', -1));
select pg_temp.fill(20, pg_temp.t('00:20'), pg_temp.t('00:00', 1));
-- A meter that sent nothing all day.
select pg_temp.scenario(21, null);
-- Offline, but the owner switched meter notifications off.
select pg_temp.scenario(46, null); select pg_temp.fill_with_gap(46, '10:00', '10:45');
insert into public.notification_preferences (user_id, kind, enabled) values (pg_temp.u(46), 'meter_problem', false);

-- ---- DB-16: power cuts -------------------------------------------------------
-- The same 41-minute gap at three homes in Canal: a power cut.
select pg_temp.scenario(6, 'Canal');  select pg_temp.fill_with_gap(6, '10:00', '10:40');
select pg_temp.scenario(7, 'Canal');  select pg_temp.fill_with_gap(7, '10:00', '10:40');
select pg_temp.scenario(8, 'Canal');  select pg_temp.fill_with_gap(8, '10:00', '10:40');
-- The same gap in three different areas: three offline meters.
select pg_temp.scenario(9,  'Alexandria');   select pg_temp.fill_with_gap(9,  '10:00', '10:40');
select pg_temp.scenario(10, 'North Delta');  select pg_temp.fill_with_gap(10, '10:00', '10:40');
select pg_temp.scenario(11, 'South Delta');  select pg_temp.fill_with_gap(11, '10:00', '10:40');
-- Only two homes in one area: one other home is not enough.
select pg_temp.scenario(12, 'Upper Egypt');  select pg_temp.fill_with_gap(12, '10:00', '10:40');
select pg_temp.scenario(13, 'Upper Egypt');  select pg_temp.fill_with_gap(13, '10:00', '10:40');
-- Three homes in one area, gaps at different times: no overlap.
select pg_temp.scenario(14, 'Middle Egypt'); select pg_temp.fill_with_gap(14, '10:00', '10:40');
select pg_temp.scenario(15, 'Middle Egypt'); select pg_temp.fill_with_gap(15, '13:00', '13:40');
select pg_temp.scenario(16, 'Middle Egypt'); select pg_temp.fill_with_gap(16, '16:00', '16:40');
-- Three homes with no area and the same gap: a home without an area is never
-- part of a power cut.
select pg_temp.scenario(47, null); select pg_temp.fill_with_gap(47, '10:00', '10:40');
select pg_temp.scenario(48, null); select pg_temp.fill_with_gap(48, '10:00', '10:40');
select pg_temp.scenario(49, null); select pg_temp.fill_with_gap(49, '10:00', '10:40');

-- ---- DB-17: clock ahead of the server ----------------------------------------
select pg_temp.scenario(22, null); select pg_temp.fill(22, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
update public.readings set created_at = recorded_at - interval '31 seconds'
where device_id = pg_temp.c(22) and recorded_at between pg_temp.t('08:00') and pg_temp.t('08:04');
select pg_temp.scenario(23, null); select pg_temp.fill(23, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
update public.readings set created_at = recorded_at - interval '29 seconds'
where device_id = pg_temp.c(23) and recorded_at between pg_temp.t('08:00') and pg_temp.t('08:04');

-- ---- DB-18: stuck values -----------------------------------------------------
select pg_temp.scenario(24, null); select pg_temp.fill(24, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
select pg_temp.set_power(24, '10:00', '10:30', 500);    -- 30 minutes of 500 W
select pg_temp.scenario(25, null); select pg_temp.fill(25, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
select pg_temp.set_power(25, '10:00', '10:29', 500);    -- 29 minutes
select pg_temp.scenario(26, null); select pg_temp.fill(26, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
select pg_temp.set_power(26, '10:00', '10:30', 0);      -- 30 minutes of zeros

-- ---- DB-19: lone spikes ------------------------------------------------------
select pg_temp.scenario(27, null); select pg_temp.fill(27, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
update public.readings set active_power_w = 2000, max_power_w = 2000
where device_id = pg_temp.c(27)
  and recorded_at in (select pg_temp.t('02:00') + make_interval(mins => 10 * k) from generate_series(0, 20) k);
select pg_temp.scenario(28, null); select pg_temp.fill(28, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
update public.readings set active_power_w = 2000, max_power_w = 2000
where device_id = pg_temp.c(28)
  and recorded_at in (select pg_temp.t('02:00') + make_interval(mins => 10 * k) from generate_series(0, 19) k);
-- Two spikes side by side are a real load, not lone spikes.
update public.readings set active_power_w = 2000, max_power_w = 2000
where device_id = pg_temp.c(28) and recorded_at in (pg_temp.t('20:00'), pg_temp.t('20:01'));

-- ---- DB-20: drift of the always-on load --------------------------------------
-- 200 W (always-on) for the 28 days before, then 3 or 2 days changed.
select pg_temp.scenario(29, null);
select pg_temp.fill(29, pg_temp.t('00:00', -30), pg_temp.t('00:00', -2), 200, '10 minutes');
select pg_temp.fill(29, pg_temp.t('00:00', -2), pg_temp.t('00:00', 1), 80, '10 minutes');
select pg_temp.scenario(30, null);
select pg_temp.fill(30, pg_temp.t('00:00', -30), pg_temp.t('00:00', -1), 200, '10 minutes');
select pg_temp.fill(30, pg_temp.t('00:00', -1), pg_temp.t('00:00', 1), 80, '10 minutes');
select pg_temp.scenario(31, null);
select pg_temp.fill(31, pg_temp.t('00:00', -30), pg_temp.t('00:00', -2), 200, '10 minutes');
select pg_temp.fill(31, pg_temp.t('00:00', -2), pg_temp.t('00:00', 1), 450, '10 minutes');
select pg_temp.scenario(32, null);                 -- 5 days of history only
select pg_temp.fill(32, pg_temp.t('00:00', -7), pg_temp.t('00:00', -2), 200, '10 minutes');
select pg_temp.fill(32, pg_temp.t('00:00', -2), pg_temp.t('00:00', 1), 80, '10 minutes');

-- ---- DB-21: flat zero --------------------------------------------------------
select pg_temp.scenario(33, null);   select pg_temp.fill(33, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
select pg_temp.set_power(33, '10:00', '12:00', 0);
select pg_temp.scenario(34, null);  select pg_temp.fill(34, pg_temp.t('00:00'), pg_temp.t('00:00', 1));
select pg_temp.set_power(34, '10:00', '11:59', 0);

-- ---- DB-22: appliances on add up to more than the meter ----------------------
create function pg_temp.event(n integer, p_on text, p_off text, p_w numeric) returns void language plpgsql as $$
declare v_app uuid;
begin
  insert into public.appliances (device_id, name, kind) values (pg_temp.c(n), 'Heater', 'single')
  returning id into v_app;
  insert into public.appliance_events (appliance_id, device_id, home_id, on_at, off_at, avg_power_w)
  values (v_app, pg_temp.c(n), pg_temp.h(n), pg_temp.t(p_on), pg_temp.t(p_off), p_w);
end;
$$;
select pg_temp.scenario(35, null); select pg_temp.fill(35, pg_temp.t('09:50'), pg_temp.t('10:40'), 100, '8 seconds');
select pg_temp.event(35, '10:00', '10:31:30', 500);
select pg_temp.scenario(36, null); select pg_temp.fill(36, pg_temp.t('09:50'), pg_temp.t('10:40'), 100, '8 seconds');
select pg_temp.event(36, '10:00', '10:29:30', 500);
select pg_temp.scenario(37, null); select pg_temp.fill(37, pg_temp.t('09:50'), pg_temp.t('11:10'), 100, '8 seconds');
select pg_temp.event(37, '10:00', '11:00', 150);         -- inside the margin

-- ---- DB-23: fake saving --------------------------------------------------------
select pg_temp.scenario(38, null, 30);           -- a goal, zero all day
select pg_temp.fill(38, pg_temp.t('00:00'), pg_temp.t('00:00', 1), 0);
select tests.add_hourly(pg_temp.c(38), pg_temp.t('00:00'), 24, 0);
select pg_temp.scenario(39, null);               -- no goal, no history
select pg_temp.fill(39, pg_temp.t('00:00'), pg_temp.t('00:00', 1), 0);
select pg_temp.scenario(40, null);            -- no goal, a week of history
select pg_temp.fill(40, pg_temp.t('00:00'), pg_temp.t('00:00', 1), 0);
select tests.add_hourly(pg_temp.c(40), pg_temp.t('12:00', -k), 1, 5) from generate_series(1, 7) k;
select pg_temp.scenario(41, null, 30, pg_temp.t('06:00'));  -- paired that morning
select pg_temp.fill(41, pg_temp.t('06:00'), pg_temp.t('00:00', 1), 0);
select pg_temp.scenario(42, null, 30);               -- a real low day: 30 W
select pg_temp.fill(42, pg_temp.t('00:00'), pg_temp.t('00:00', 1), 30);
select tests.add_hourly(pg_temp.c(42), pg_temp.t('00:00'), 24, 0.03);

-- ---- DB-24: unusual use --------------------------------------------------------
-- 28 days at 10 kWh, then the checked day.
select pg_temp.scenario(43, null);
select tests.add_hourly(pg_temp.c(43), pg_temp.t('12:00', -k), 1, 10) from generate_series(1, 28) k;
select tests.add_hourly(pg_temp.c(43), pg_temp.t('12:00'), 1, 13.1);
select pg_temp.scenario(44, null);
select tests.add_hourly(pg_temp.c(44), pg_temp.t('12:00', -k), 1, 10) from generate_series(1, 28) k;
select tests.add_hourly(pg_temp.c(44), pg_temp.t('12:00'), 1, 12.9);
select pg_temp.scenario(45, null);
select tests.add_hourly(pg_temp.c(45), pg_temp.t('12:00', -k), 1, 10) from generate_series(1, 6) k;
select tests.add_hourly(pg_temp.c(45), pg_temp.t('12:00'), 1, 30);

-- ---- Run the checks once ------------------------------------------------------
create temp table run1 as select public.run_daily_checks(date '2026-03-10') as flags;

select tests.eq('run: return value is the number of flags written',
  (select flags from run1), (select count(*) from public.flagged_readings where check_day = date '2026-03-10'));
select tests.ok('run: every flag carries the source, its group and the day',
  (select bool_and(raw_payload ->> 'source' = 'run_daily_checks' and group_no between 2 and 4)
     from public.flagged_readings where check_day = date '2026-03-10'));

-- DB-15
select tests.eq('DB-15 control day: no flags', pg_temp.fall(1), 0);
select tests.eq('DB-15 4-minute gap: no flags', pg_temp.fall(2), 0);
select tests.eq('DB-15 6-minute gap: one gap flag', pg_temp.f(3, 'gap'), 1);
select tests.eq('DB-15 6-minute gap: nothing else', pg_temp.fall(3), 1);
select tests.eq('DB-15 6-minute gap: no notification', pg_temp.nt(3, 'meter_problem'), 0);
select tests.eq('DB-15 31-minute gap: one offline flag', pg_temp.f(4, 'device_offline'), 1);
select tests.eq('DB-15 31-minute gap: not also a gap flag', pg_temp.f(4, 'gap'), 0);
select tests.eq('DB-15 31-minute gap: length recorded',
  (select (reason_detail ->> 'minutes')::numeric from public.flagged_readings
    where device_id = pg_temp.c(4) and check_day = date '2026-03-10'), 31);
select tests.eq('DB-15 31-minute gap: owner told once', pg_temp.nt(4, 'meter_problem'), 1);
select tests.eq_text('DB-15 31-minute gap: notification title',
  (select title from public.notifications where user_id = pg_temp.u(4)), 'Meter offline');
select tests.eq('DB-15 exactly 30 minutes is a gap, not offline', pg_temp.f(5, 'gap'), 1);
select tests.eq('DB-15 exactly 30 minutes: no offline flag', pg_temp.f(5, 'device_offline'), 0);
select tests.eq('DB-15 paired at noon: no flags', pg_temp.fall(17), 0);
select tests.eq('DB-15 revoked at 15:00: no flags', pg_temp.fall(18), 0);
select tests.eq('DB-15 paired the next day: not checked', pg_temp.fall(19), 0);
select tests.eq('DB-15 gap across midnight: one gap flag', pg_temp.f(20, 'gap'), 1);
select tests.ok('DB-15 gap across midnight: full length from the evening before',
  (select device_recorded_at = pg_temp.t('23:50', -1) and (reason_detail ->> 'minutes')::numeric = 30
     from public.flagged_readings where device_id = pg_temp.c(20) and check_day = date '2026-03-10'));
select tests.eq('DB-15 silent all day: offline', pg_temp.f(21, 'device_offline'), 1);
select tests.eq('DB-15 silent all day: 24 hours',
  (select (reason_detail ->> 'minutes')::numeric from public.flagged_readings
    where device_id = pg_temp.c(21) and reason_code::text = 'device_offline'), 1440);
select tests.eq('DB-15 notifications off: still flagged', pg_temp.f(46, 'device_offline'), 1);
select tests.eq('DB-15 notifications off: not told', pg_temp.nt(46, 'meter_problem'), 0);

-- DB-16
select tests.ok('DB-16 three homes, one area: power cut at each',
  pg_temp.f(6, 'house_outage') = 1 and pg_temp.f(7, 'house_outage') = 1 and pg_temp.f(8, 'house_outage') = 1);
select tests.ok('DB-16 power cut: not also offline',
  pg_temp.f(6, 'device_offline') + pg_temp.f(7, 'device_offline') + pg_temp.f(8, 'device_offline') = 0);
select tests.eq('DB-16 power cut: other homes counted',
  (select (reason_detail ->> 'other_homes')::int from public.flagged_readings
    where device_id = pg_temp.c(6) and reason_code::text = 'house_outage'), 2);
select tests.ok('DB-16 power cut: each owner told',
  pg_temp.nt(6, 'meter_problem') = 1 and pg_temp.nt(7, 'meter_problem') = 1 and pg_temp.nt(8, 'meter_problem') = 1);
select tests.eq_text('DB-16 power cut: notification title',
  (select title from public.notifications where user_id = pg_temp.u(6)), 'Power cut recorded');
select tests.eq('DB-16 one suggested alert for Canal',
  (select count(*) from public.area_alerts where distribution_area = 'Canal'), 1);
select tests.ok('DB-16 the suggestion is a draft from detection, about an outage',
  (select status = 'draft' and source = 'auto_detection' and alert_type = 'outage'
          and body like '3 meters in Canal%'
     from public.area_alerts where distribution_area = 'Canal'));
select tests.eq('DB-16 the admin is told about the draft',
  (select count(*) from public.notifications
    where user_id = '00000000-0000-0000-0000-0000000000ad' and kind = 'alert_draft'), 1);
select tests.eq('DB-16 nobody else is told about the draft',
  (select count(*) from public.notifications where kind = 'alert_draft'), 1);
select tests.ok('DB-16 different areas: offline flags only',
  pg_temp.f(9, 'device_offline') = 1 and pg_temp.f(10, 'device_offline') = 1 and pg_temp.f(11, 'device_offline') = 1
  and pg_temp.f(9, 'house_outage') + pg_temp.f(10, 'house_outage') + pg_temp.f(11, 'house_outage') = 0);
select tests.ok('DB-16 two homes in one area: offline flags only',
  pg_temp.f(12, 'device_offline') = 1 and pg_temp.f(13, 'device_offline') = 1
  and pg_temp.f(12, 'house_outage') + pg_temp.f(13, 'house_outage') = 0);
select tests.ok('DB-16 gaps that do not overlap: offline flags only',
  pg_temp.f(14, 'device_offline') = 1 and pg_temp.f(15, 'device_offline') = 1 and pg_temp.f(16, 'device_offline') = 1
  and pg_temp.f(14, 'house_outage') + pg_temp.f(15, 'house_outage') + pg_temp.f(16, 'house_outage') = 0);
select tests.eq('DB-16 no alerts outside Canal',
  (select count(*) from public.area_alerts where distribution_area <> 'Canal'), 0);
select tests.ok('DB-16 homes without an area: offline flags only',
  pg_temp.f(47, 'device_offline') = 1 and pg_temp.f(48, 'device_offline') = 1 and pg_temp.f(49, 'device_offline') = 1
  and pg_temp.f(47, 'house_outage') + pg_temp.f(48, 'house_outage') + pg_temp.f(49, 'house_outage') = 0);

-- DB-17
select tests.eq('DB-17 31 seconds ahead: flagged once', pg_temp.f(22, 'clock_jump'), 1);
select tests.eq('DB-17 31 seconds ahead: rows counted',
  (select (reason_detail ->> 'rows')::int from public.flagged_readings
    where device_id = pg_temp.c(22) and reason_code::text = 'clock_jump'), 5);
select tests.eq('DB-17 29 seconds ahead: not flagged', pg_temp.f(23, 'clock_jump'), 0);
select tests.eq('DB-17 normal rows: not flagged', pg_temp.f(1, 'clock_jump'), 0);

-- DB-18
select tests.eq('DB-18 30 minutes of the same power: stuck', pg_temp.f(24, 'stuck_value'), 1);
select tests.ok('DB-18 stuck: value and start recorded',
  (select (reason_detail ->> 'power_w')::numeric = 500 and device_recorded_at = pg_temp.t('10:00')
     from public.flagged_readings where device_id = pg_temp.c(24) and reason_code::text = 'stuck_value'));
select tests.eq('DB-18 stuck: owner told', pg_temp.nt(24, 'meter_problem'), 1);
select tests.eq('DB-18 29 minutes: not stuck', pg_temp.f(25, 'stuck_value'), 0);
select tests.eq('DB-18 identical zeros: not stuck', pg_temp.f(26, 'stuck_value'), 0);
select tests.eq('DB-18 30 minutes of zeros: not flat zero either', pg_temp.f(26, 'flat_zero'), 0);

-- DB-19
select tests.eq('DB-19 21 lone spikes: flagged', pg_temp.f(27, 'spike_burst'), 1);
select tests.eq('DB-19 21 lone spikes: counted',
  (select (reason_detail ->> 'spikes')::int from public.flagged_readings
    where device_id = pg_temp.c(27) and reason_code::text = 'spike_burst'), 21);
select tests.eq('DB-19 20 lone spikes and a real load: not flagged', pg_temp.f(28, 'spike_burst'), 0);

-- DB-20
select tests.eq('DB-20 always-on halved for 3 days: drift', pg_temp.f(29, 'drift'), 1);
select tests.ok('DB-20 drift: median and recent values recorded',
  (select (reason_detail ->> 'median_w')::numeric = 200 and jsonb_array_length(reason_detail -> 'recent_p10_w') = 3
     from public.flagged_readings where device_id = pg_temp.c(29) and reason_code::text = 'drift'));
select tests.eq('DB-20 drift: owner told', pg_temp.nt(29, 'meter_problem'), 1);
select tests.eq('DB-20 halved for 2 days: no drift', pg_temp.f(30, 'drift'), 0);
select tests.eq('DB-20 more than doubled for 3 days: drift', pg_temp.f(31, 'drift'), 1);
select tests.eq('DB-20 under 7 days of history: no drift', pg_temp.f(32, 'drift'), 0);

-- DB-21
select tests.eq('DB-21 2 hours of 0 W: flat zero', pg_temp.f(33, 'flat_zero'), 1);
select tests.eq('DB-21 flat zero: owner told', pg_temp.nt(33, 'meter_problem'), 1);
select tests.eq('DB-21 1 h 59 min of 0 W: not flagged', pg_temp.f(34, 'flat_zero'), 0);

-- DB-22
select tests.eq('DB-22 31 minutes over the margin: flagged', pg_temp.f(35, 'sum_exceeds_total'), 1);
select tests.eq('DB-22 flagged in group 4',
  (select group_no from public.flagged_readings where device_id = pg_temp.c(35) and reason_code::text = 'sum_exceeds_total'), 4);
select tests.eq('DB-22 29 minutes over the margin: not flagged', pg_temp.f(36, 'sum_exceeds_total'), 0);
select tests.eq('DB-22 inside the margin: not flagged', pg_temp.f(37, 'sum_exceeds_total'), 0);

-- DB-23
select tests.eq('DB-23 zero all day with a goal: fake saving', pg_temp.f(38, 'fake_saving'), 1);
select tests.eq('DB-23 zero all day, no goal, no history: no fake saving', pg_temp.f(39, 'fake_saving'), 0);
select tests.eq('DB-23 zero all day, no goal, a week of history: fake saving', pg_temp.f(40, 'fake_saving'), 1);
select tests.eq('DB-23 paired that morning: no fake saving', pg_temp.f(41, 'fake_saving'), 0);
select tests.eq('DB-23 a real low day: no fake saving', pg_temp.fall(42), 0);

select public.award_daily_points(date '2026-03-10');
select tests.eq('DB-23 fake-saving day earns no streak points',
  (select count(*) from public.points where idempotency_key = 'streak:' || pg_temp.h(38) || ':2026-03-10'), 0);
select tests.eq('DB-23 fake-saving day earns no saving points',
  (select count(*) from public.points where user_id = pg_temp.u(38)), 0);
select tests.eq('DB-23 the real low day earns its streak points (5 x 1.1)',
  (select points from public.points where idempotency_key = 'streak:' || pg_temp.h(42) || ':2026-03-10'), 6);

-- DB-24
select tests.eq('DB-24 131 percent of usual: told', pg_temp.nt(43, 'unusual_use'), 1);
select tests.ok('DB-24 the notice gives the numbers',
  (select body like '%13.1 kWh%' and body like '%131%%' and body like '%10.0 kWh a day%'
     from public.notifications where user_id = pg_temp.u(43) and kind = 'unusual_use'));
select tests.eq('DB-24 129 percent of usual: not told', pg_temp.nt(44, 'unusual_use'), 0);
select tests.eq('DB-24 6 days of history: not told', pg_temp.nt(45, 'unusual_use'), 0);
select tests.eq('DB-24 unusual use is not a flag', (select count(*) from public.flagged_readings
  where device_id = pg_temp.c(43) and reason_code::text = 'unusual_use'), 0);

-- DB-25: running the same day again adds nothing.
create temp table before2 as
select (select count(*) from public.flagged_readings) as flags,
       (select count(*) from public.notifications) as notes,
       (select count(*) from public.area_alerts) as alerts;
select tests.eq('DB-25 second run writes no flags', public.run_daily_checks(date '2026-03-10'), 0);
select tests.eq('DB-25 flags unchanged', (select count(*) from public.flagged_readings), (select flags from before2));
select tests.eq('DB-25 notifications unchanged', (select count(*) from public.notifications), (select notes from before2));
select tests.eq('DB-25 area alerts unchanged', (select count(*) from public.area_alerts), (select alerts from before2));

-- Only the server runs the checks.
select tests.as_user(pg_temp.u(1));
select tests.refused('DB-25 a user runs the checks', $q$select public.run_daily_checks(date '2026-03-10')$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.refused('DB-25 the admin runs the checks', $q$select public.run_daily_checks(date '2026-03-10')$q$);
select tests.as_owner();

rollback;
