-- DB-09 to DB-11 and DB-43: hourly rollup, retention and the size of a row.
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

select tests.add_user('00000000-0000-0000-0000-0000000000a1');
select tests.add_home('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1');
select tests.add_device('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1'); -- midnight
select tests.add_device('00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-0000000000b1'); -- spring change
select tests.add_device('00000000-0000-0000-0000-0000000000c3', '00000000-0000-0000-0000-0000000000b1'); -- autumn change
select tests.add_device('00000000-0000-0000-0000-0000000000c4', '00000000-0000-0000-0000-0000000000b1'); -- normal day
select tests.add_device('00000000-0000-0000-0000-0000000000c5', '00000000-0000-0000-0000-0000000000b1'); -- gap
select tests.add_device('00000000-0000-0000-0000-0000000000c6', '00000000-0000-0000-0000-0000000000b1'); -- 1-second rows
select tests.add_device('00000000-0000-0000-0000-0000000000c7', '00000000-0000-0000-0000-0000000000b1'); -- late rows
select tests.add_device('00000000-0000-0000-0000-0000000000c8', '00000000-0000-0000-0000-0000000000b1'); -- retention

create function pg_temp.hour_kwh(p_device uuid, p_hour timestamptz) returns numeric language sql as $$
  select round(energy_kwh, 4) from public.hourly_summaries where device_id = p_device and hour_start = p_hour
$$;
create function pg_temp.day_kwh(p_device uuid, p_day date) returns numeric language sql as $$
  select round(coalesce(sum(hs.energy_kwh), 0), 4)
  from public.hourly_summaries hs, public.cairo_day_bounds(p_day) b
  where hs.device_id = p_device and hs.hour_start >= b.day_start and hs.hour_start < b.day_end
$$;
create function pg_temp.day_hours(p_device uuid, p_day date) returns bigint language sql as $$
  select count(*)
  from public.hourly_summaries hs, public.cairo_day_bounds(p_day) b
  where hs.device_id = p_device and hs.hour_start >= b.day_start and hs.hour_start < b.day_end
$$;

-- DB-09: across Cairo midnight. 1,000 W every 8 seconds from 23:00 to 01:00.
select tests.add_readings('00000000-0000-0000-0000-0000000000c1',
  tests.cairo('2026-03-10', '23:00'), tests.cairo('2026-03-11', '01:00'), 1000);
update public.readings set max_power_w = 3000
where device_id = '00000000-0000-0000-0000-0000000000c1' and recorded_at = tests.cairo('2026-03-10', '23:30');
select public.rollup_hourly_summaries_25h(tests.cairo('2026-03-11', '02:00'));

select tests.eq('DB-09 hour before midnight',
  pg_temp.hour_kwh('00000000-0000-0000-0000-0000000000c1', tests.cairo('2026-03-10', '23:00')), 1);
select tests.eq('DB-09 hour after midnight',
  pg_temp.hour_kwh('00000000-0000-0000-0000-0000000000c1', tests.cairo('2026-03-11', '00:00')), 1);
select tests.eq('DB-09 Cairo day before midnight', pg_temp.day_kwh('00000000-0000-0000-0000-0000000000c1', '2026-03-10'), 1);
select tests.eq('DB-09 Cairo day after midnight',  pg_temp.day_kwh('00000000-0000-0000-0000-0000000000c1', '2026-03-11'), 1);
select tests.eq('DB-09 rows per hour', (select max(reading_count) from public.hourly_summaries
  where device_id = '00000000-0000-0000-0000-0000000000c1'), 450);
select tests.eq('DB-09 peak kept from max_power_w',
  (select max_power_w from public.hourly_summaries
    where device_id = '00000000-0000-0000-0000-0000000000c1' and hour_start = tests.cairo('2026-03-10', '23:00')), 3000);
select tests.eq('DB-09 peak of the other hour',
  (select max_power_w from public.hourly_summaries
    where device_id = '00000000-0000-0000-0000-0000000000c1' and hour_start = tests.cairo('2026-03-11', '00:00')), 1000);

-- DB-09: the clock changes. 500 W for the whole Cairo day. The spring day
-- (24 April 2026) has 23 hours, the autumn day (29 October 2026) has 25, an
-- ordinary day 24. Each hour is counted once.
select tests.add_readings('00000000-0000-0000-0000-0000000000c2', b.day_start, b.day_end, 500)
from public.cairo_day_bounds('2026-04-24') b;
select public.rollup_hourly_summaries_25h(b.day_end) from public.cairo_day_bounds('2026-04-24') b;
select tests.add_readings('00000000-0000-0000-0000-0000000000c3', b.day_start, b.day_end, 500)
from public.cairo_day_bounds('2026-10-29') b;
select public.rollup_hourly_summaries_25h(b.day_end) from public.cairo_day_bounds('2026-10-29') b;
select tests.add_readings('00000000-0000-0000-0000-0000000000c4', b.day_start, b.day_end, 500)
from public.cairo_day_bounds('2026-03-12') b;
select public.rollup_hourly_summaries_25h(b.day_end) from public.cairo_day_bounds('2026-03-12') b;

select tests.eq('DB-09 spring day has 23 hours', pg_temp.day_hours('00000000-0000-0000-0000-0000000000c2', '2026-04-24'), 23);
select tests.eq('DB-09 spring day energy',       pg_temp.day_kwh('00000000-0000-0000-0000-0000000000c2', '2026-04-24'), 11.5);
select tests.eq('DB-09 autumn day has 25 hours', pg_temp.day_hours('00000000-0000-0000-0000-0000000000c3', '2026-10-29'), 25);
select tests.eq('DB-09 autumn day energy',       pg_temp.day_kwh('00000000-0000-0000-0000-0000000000c3', '2026-10-29'), 12.5);
select tests.eq('DB-09 ordinary day has 24 hours', pg_temp.day_hours('00000000-0000-0000-0000-0000000000c4', '2026-03-12'), 24);
select tests.eq('DB-09 ordinary day energy',       pg_temp.day_kwh('00000000-0000-0000-0000-0000000000c4', '2026-03-12'), 12);
select tests.eq('DB-09 every autumn hour once (450 rows each)',
  (select count(*) from public.hourly_summaries
    where device_id = '00000000-0000-0000-0000-0000000000c3' and reading_count = 450), 25);

-- A missing stretch is never filled in: 30 minutes, 10 minutes of nothing, 20
-- minutes. 375 rows of 8 seconds at 1,000 W.
select tests.add_readings('00000000-0000-0000-0000-0000000000c5',
  tests.cairo('2026-03-10', '10:00'), tests.cairo('2026-03-10', '10:30'), 1000);
select tests.add_readings('00000000-0000-0000-0000-0000000000c5',
  tests.cairo('2026-03-10', '10:40'), tests.cairo('2026-03-10', '11:00'), 1000);
select public.rollup_hourly_summaries_25h(tests.cairo('2026-03-10', '12:00'));
select tests.eq('DB-09 a gap adds nothing (375 x 8 s at 1 kW)',
  pg_temp.hour_kwh('00000000-0000-0000-0000-0000000000c5', tests.cairo('2026-03-10', '10:00')), 0.8333);

-- 1-second rows (the Pro upgrade) count one second each.
select tests.add_readings('00000000-0000-0000-0000-0000000000c6',
  tests.cairo('2026-03-10', '10:00'), tests.cairo('2026-03-10', '11:00:05'), 1000, '1 second');
select public.rollup_hourly_summaries_25h(tests.cairo('2026-03-10', '12:00'));
select tests.eq('DB-09 3,600 one-second rows at 1 kW',
  pg_temp.hour_kwh('00000000-0000-0000-0000-0000000000c6', tests.cairo('2026-03-10', '10:00')), 1);

-- DB-10: late rows inside the last 25 hours are counted on the next run.
select tests.add_readings('00000000-0000-0000-0000-0000000000c7',
  tests.cairo('2026-03-10', '10:00'), tests.cairo('2026-03-10', '10:30'), 1000);
select public.rollup_hourly_summaries_25h(tests.cairo('2026-03-10', '12:00'));
select tests.eq('DB-10 first run: half an hour',
  pg_temp.hour_kwh('00000000-0000-0000-0000-0000000000c7', tests.cairo('2026-03-10', '10:00')), 0.5);
select tests.add_readings('00000000-0000-0000-0000-0000000000c7',
  tests.cairo('2026-03-10', '10:30'), tests.cairo('2026-03-10', '11:00'), 1000);
select public.rollup_hourly_summaries_25h(tests.cairo('2026-03-11', '09:00'));
select tests.eq('DB-10 late rows recomputed the hour',
  pg_temp.hour_kwh('00000000-0000-0000-0000-0000000000c7', tests.cairo('2026-03-10', '10:00')), 1);
select tests.eq('DB-10 row count follows',
  (select reading_count from public.hourly_summaries
    where device_id = '00000000-0000-0000-0000-0000000000c7' and hour_start = tests.cairo('2026-03-10', '10:00')), 450);
select tests.eq('DB-10 one row per hour, no duplicate',
  (select count(*) from public.hourly_summaries where device_id = '00000000-0000-0000-0000-0000000000c7'), 1);
-- An hour older than 25 hours keeps its stored total.
select tests.add_readings('00000000-0000-0000-0000-0000000000c7',
  tests.cairo('2026-03-08', '10:00'), tests.cairo('2026-03-08', '11:00'), 1000);
select tests.add_hourly('00000000-0000-0000-0000-0000000000c7', tests.cairo('2026-03-08', '10:00'), 1, 0.25);
select public.rollup_hourly_summaries_25h(tests.cairo('2026-03-11', '09:00'));
select tests.eq('DB-10 hour outside the window untouched',
  pg_temp.hour_kwh('00000000-0000-0000-0000-0000000000c7', tests.cairo('2026-03-08', '10:00')), 0.25);
-- Running again with nothing new changes nothing.
select public.rollup_hourly_summaries_25h(tests.cairo('2026-03-11', '09:00'));
select tests.eq('DB-10 second run, same total',
  pg_temp.hour_kwh('00000000-0000-0000-0000-0000000000c7', tests.cairo('2026-03-10', '10:00')), 1);

-- DB-11: raw rows older than 60 days go, in batches; hourly totals stay.
create temp table ret_now as select tests.cairo('2026-01-01', '12:00') as t;
select tests.add_readings('00000000-0000-0000-0000-0000000000c8',
  (select t from ret_now) - interval '61 days', (select t from ret_now) - interval '61 days' + interval '80 seconds', 400);
select tests.add_readings('00000000-0000-0000-0000-0000000000c8',
  (select t from ret_now) - interval '59 days', (select t from ret_now) - interval '59 days' + interval '80 seconds', 400);
insert into public.readings (device_id, home_id, recorded_at, active_power_w)
select '00000000-0000-0000-0000-0000000000c8', '00000000-0000-0000-0000-0000000000b1', t, 400
from (values ((select t from ret_now) - interval '60 days' - interval '1 second'),
             ((select t from ret_now) - interval '60 days' + interval '1 second')) v(t);
select tests.add_hourly('00000000-0000-0000-0000-0000000000c8', (select t from ret_now) - interval '61 days', 3, 0.4);

select tests.eq('DB-11 rows deleted (10 at 61 days, 1 just past 60)',
  public.cleanup_old_readings(3, (select t from ret_now)), 11);
select tests.eq('DB-11 59-day rows kept',
  (select count(*) from public.readings
    where device_id = '00000000-0000-0000-0000-0000000000c8'
      and recorded_at >= (select t from ret_now) - interval '59 days'), 10);
select tests.eq('DB-11 row just inside 60 days kept',
  (select count(*) from public.readings
    where device_id = '00000000-0000-0000-0000-0000000000c8'
      and recorded_at = (select t from ret_now) - interval '60 days' + interval '1 second'), 1);
select tests.eq('DB-11 nothing older than 60 days left',
  (select count(*) from public.readings where recorded_at < (select t from ret_now) - interval '60 days'), 0);
select tests.eq('DB-11 hourly totals kept', (select count(*) from public.hourly_summaries
  where device_id = '00000000-0000-0000-0000-0000000000c8'), 3);
select tests.eq('DB-11 a second run deletes nothing', public.cleanup_old_readings(3, (select t from ret_now)), 0);
select tests.eq('DB-11 newer meters untouched',
  (select count(*) from public.readings where device_id = '00000000-0000-0000-0000-0000000000c1'), 900);

-- News items are kept 90 days.
insert into public.news_feeds (id, name, url) values
  ('00000000-0000-0000-0000-0000000000f1', 'Test feed', 'https://example.org/rss');
insert into public.news_items (feed_id, title, link, language, fetched_at) values
  ('00000000-0000-0000-0000-0000000000f1', 'Old', 'https://example.org/old', 'en', (select t from ret_now) - interval '91 days'),
  ('00000000-0000-0000-0000-0000000000f1', 'New', 'https://example.org/new', 'ar', (select t from ret_now) - interval '89 days');
select tests.eq('DB-11 news older than 90 days deleted', public.cleanup_old_news((select t from ret_now)), 1);
select tests.eq('DB-11 newer news kept', (select count(*) from public.news_items), 1);

-- The jobs are closed to the app.
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.refused('DB-11 user runs the cleanup', 'select public.cleanup_old_readings()');
select tests.refused('DB-11 user runs the rollup', 'select public.rollup_hourly_summaries_25h()');
select tests.as_owner();

-- DB-43: the size of 100,000 rows with their indexes, measured in a copy of
-- the readings table so earlier test files' dead rows do not count.
create temp table size_probe (like public.readings including all);
insert into size_probe (device_id, home_id, recorded_at, active_power_w, max_power_w,
                        reactive_power_var, voltage_v, power_factor)
select '00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1',
       tests.cairo('2026-03-01') + make_interval(secs => n * 8),
       300 + (n % 50), 400 + (n % 50), 20, 221.5, 0.93
from generate_series(1, 100000) n;

do $$
declare
  v_bytes bigint := pg_total_relation_size('size_probe');
  v_per_row numeric := round(v_bytes / 100000.0, 1);
  v_60_days_mb numeric := round(v_bytes / 100000.0 * 10800 * 60 / 1024 / 1024, 0);
begin
  raise notice 'DB-43 100,000 rows with indexes: % bytes, % bytes a row, about % MB for 60 days of one meter',
    v_bytes, v_per_row, v_60_days_mb;
  perform tests.ok(format('DB-43 60 days of one meter (%s MB) fits the 500 MB Free plan with room', v_60_days_mb),
                   v_60_days_mb < 300);
end;
$$;

rollback;
