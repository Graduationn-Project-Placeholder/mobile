-- DB-32 to DB-34: the six tip rules (docs/09 section 5) on appliance_events
-- and the always-on load, tip points and the measured result.
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.
-- Fixtures are placed relative to now() and the current billing cycle,
-- because generate_tips() works on today.

begin;

select tests.add_user('00000000-0000-0000-0000-0000000000a1');
select tests.add_user('00000000-0000-0000-0000-0000000000a2');   -- has tip notifications off

create function pg_temp.h(n integer) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-00000000b0' || lpad(n::text, 2, '0'))::uuid $$;
create function pg_temp.c(n integer) returns uuid language sql immutable as $$
  select ('00000000-0000-0000-0000-00000000c0' || lpad(n::text, 2, '0'))::uuid $$;

create function pg_temp.home(n integer, p_goal numeric default null, p_budget numeric default null,
                             p_owner uuid default '00000000-0000-0000-0000-0000000000a1')
returns void language plpgsql as $$
begin
  perform tests.add_home(pg_temp.h(n), p_owner, 'North Cairo', 1, p_goal, p_budget);
  perform tests.add_device(pg_temp.c(n), pg_temp.h(n));
end;
$$;

-- Metered energy so far in this cycle such that the projection is p_kwh.
create function pg_temp.project(n integer, p_kwh numeric) returns void language sql as $$
  insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
  select pg_temp.c(n), pg_temp.h(n), greatest(b.cycle_start + interval '1 second', now() - interval '1 minute'),
         p_kwh * b.days_elapsed / b.days_total
  from public.home_cycle_bounds(pg_temp.h(n)) b;
$$;

-- An appliance event of p_hours at p_w, starting p_ago before now.
create function pg_temp.event(n integer, p_name text, p_ago interval, p_hours numeric, p_w numeric)
returns void language plpgsql as $$
declare v_app uuid;
begin
  select id into v_app from public.appliances where device_id = pg_temp.c(n) and name = p_name;
  if v_app is null then
    insert into public.appliances (device_id, name, kind) values (pg_temp.c(n), p_name, 'single')
    returning id into v_app;
  end if;
  insert into public.appliance_events (appliance_id, device_id, home_id, on_at, off_at, avg_power_w)
  values (v_app, pg_temp.c(n), pg_temp.h(n), now() - p_ago,
          now() - p_ago + make_interval(secs => p_hours * 3600), p_w);
end;
$$;

-- Readings at p_w every 8 seconds from p_from_ago to p_to_ago before now.
create function pg_temp.load(n integer, p_w numeric, p_from_ago interval, p_to_ago interval default '0 seconds')
returns void language plpgsql as $$
begin
  perform tests.add_readings(pg_temp.c(n), now() - p_from_ago, now() - p_to_ago, p_w);
end;
$$;

create function pg_temp.tips(n integer, p_rule text default null) returns bigint language sql as $$
  select count(*) from public.tips where home_id = pg_temp.h(n) and (p_rule is null or rule_id = p_rule) $$;
create function pg_temp.tip(n integer, p_rule text) returns public.tips language sql as $$
  select * from public.tips where home_id = pg_temp.h(n) and rule_id = p_rule $$;

-- ---------------------------------------------------------------------------
-- Home 1 meets all six rules.
-- ---------------------------------------------------------------------------
select pg_temp.home(1, 30, 30);
select pg_temp.load(1, 180, '4 days');                          -- rule 1: 180 W always on
select pg_temp.project(1, 54);                                  -- rules 2, 4, 5
select pg_temp.event(1, 'AC',     '2 days', 10, 120);           -- this week: AC 1.2 kWh
select pg_temp.event(1, 'Fridge', '3 days', 10, 20);            --            Fridge 0.2 kWh
select pg_temp.event(1, 'AC',     '10 days', 1, 100);           -- last week: AC 0.1 kWh
select pg_temp.event(1, 'Fridge', '10 days', 10, 100);          --            Fridge 1.0 kWh

-- Quiet home: nothing to say.
select pg_temp.home(2);
-- Readings only one day old: rule 1 must wait (rule 6 still speaks).
select pg_temp.home(3, null, null, '00000000-0000-0000-0000-0000000000a2');
select pg_temp.load(3, 180, '1 day');
insert into public.notification_preferences (user_id, kind, enabled)
values ('00000000-0000-0000-0000-0000000000a2', 'tip', false);
-- Projected 60 kWh: past the 10 percent window above the 50 kWh slab.
select pg_temp.home(4);  select pg_temp.project(4, 60);
-- Projected 104 kWh: 4 kWh past the 100 kWh class boundary, which reprices the
-- whole month (104 x 0.95 + 6 = 104.80 against 75.00 at 100 kWh).
select pg_temp.home(5);  select pg_temp.project(5, 104);

-- DB-32: home 1, every rule fires once.
select tests.eq('DB-32 home 1: six tips', public.generate_tips(pg_temp.h(1)), 6);
select tests.ok('DB-32 home 1: one of each rule',
  pg_temp.tips(1, 'standby_creep') = 1 and pg_temp.tips(1, 'tariff_cliff') = 1
  and pg_temp.tips(1, 'hungry_appliance') = 1 and pg_temp.tips(1, 'goal_pace') = 1
  and pg_temp.tips(1, 'budget_guard') = 1 and pg_temp.tips(1, 'mystery_load') = 1);

-- Rule 1: (180 - 60) W x 20 h x 30 days, on the active meter.
select tests.eq('DB-32 rule 1 saving', (pg_temp.tip(1, 'standby_creep')).expected_saving_kwh, 72);
select tests.ok('DB-32 rule 1 names the load and the meter',
  (pg_temp.tip(1, 'standby_creep')).suggested_action like 'Your home burns 180 W while everything is off.%'
  and (pg_temp.tip(1, 'standby_creep')).device_id = pg_temp.c(1));
-- Rule 2 on a slab boundary: 4 kWh past 50 kWh, (0.78 - 0.68) x 4 EGP.
select tests.eq('DB-32 rule 2 kWh to trim', (pg_temp.tip(1, 'tariff_cliff')).expected_saving_kwh, 4);
select tests.eq('DB-32 rule 2 money', (pg_temp.tip(1, 'tariff_cliff')).expected_saving_egp, 0.4);
select tests.ok('DB-32 rule 2 text',
  (pg_temp.tip(1, 'tariff_cliff')).suggested_action like
  'You are on track to pass the next tariff slab by about 4 kWh. Every kWh past 50 costs 0.78 EGP instead of 0.68 EGP.%');
-- Rule 3: the AC had 86 percent of named energy this week, 9 percent last week.
select tests.eq('DB-32 rule 3 saving (6 percent of 1.2 kWh)', (pg_temp.tip(1, 'hungry_appliance')).expected_saving_kwh, 0.072);
select tests.ok('DB-32 rule 3 points at the AC',
  (select a.name = 'AC' from public.appliances a where a.id = (pg_temp.tip(1, 'hungry_appliance')).appliance_id));
select tests.ok('DB-32 rule 3 text', (pg_temp.tip(1, 'hungry_appliance')).suggested_action like 'AC ate 86% of your electricity this week.%');
-- Rule 4: 54 kWh projected against a 30 kWh goal.
select tests.eq('DB-32 rule 4 saving', (pg_temp.tip(1, 'goal_pace')).expected_saving_kwh, 24);
select tests.ok('DB-32 rule 4 names the biggest appliance', (pg_temp.tip(1, 'goal_pace')).suggested_action like '%one fewer hour of AC a day.');
-- Rule 5: 54 kWh costs 39.12 EGP, 9.12 over the budget, 12 kWh at 0.78.
select tests.eq('DB-32 rule 5 kWh', (pg_temp.tip(1, 'budget_guard')).expected_saving_kwh, 12);
select tests.eq('DB-32 rule 5 money', (pg_temp.tip(1, 'budget_guard')).expected_saving_egp, 9.12);
-- Rule 6: 17.28 kWh measured over 4 days of 180 W, 1.4 kWh named.
select tests.eq('DB-32 rule 6 saving (20 percent of 15.88 kWh)', (pg_temp.tip(1, 'mystery_load')).expected_saving_kwh, 3.176);
select tests.ok('DB-32 rule 6 text', (pg_temp.tip(1, 'mystery_load')).suggested_action like 'About 92% of your power%');
select tests.eq('DB-32 every tip has a confidence', (select count(*) from public.tips where model_confidence is null), 0);
select tests.eq('DB-32 the owner is told about each tip',
  (select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-0000000000a1' and kind = 'tip'), 6);

select tests.eq('DB-32 second run in the same cycle', public.generate_tips(pg_temp.h(1)), 0);
select tests.eq('DB-32 quiet home', public.generate_tips(pg_temp.h(2)), 0);
select tests.eq('DB-32 young readings: one tip', public.generate_tips(pg_temp.h(3)), 1);
select tests.eq('DB-32 young readings: no standby tip yet', pg_temp.tips(3, 'standby_creep'), 0);
select tests.eq('DB-32 young readings: the mystery tip', pg_temp.tips(3, 'mystery_load'), 1);
select tests.eq('DB-32 tip notifications switched off: not told',
  (select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-0000000000a2'), 0);
select tests.eq('DB-32 projection past the window: no cliff tip', public.generate_tips(pg_temp.h(4)), 0);
select tests.eq('DB-32 class boundary: one tip', public.generate_tips(pg_temp.h(5)), 1);
select tests.eq('DB-32 class boundary kWh', (pg_temp.tip(5, 'tariff_cliff')).expected_saving_kwh, 4);
select tests.eq('DB-32 class boundary money is the whole repricing', (pg_temp.tip(5, 'tariff_cliff')).expected_saving_egp, 29.8);
select tests.ok('DB-32 class boundary text',
  (pg_temp.tip(5, 'tariff_cliff')).suggested_action like '%Passing 100 kWh reprices the whole month in a higher band, about 29.8% EGP more%');

-- ---------------------------------------------------------------------------
-- DB-32: each rule just below and just above its threshold.
-- ---------------------------------------------------------------------------
-- Rule 1: the always-on load must be above 100 W, on an active meter.
select pg_temp.home(6);  select pg_temp.load(6, 100, '4 days');
select pg_temp.home(7);  select pg_temp.load(7, 101, '4 days');
select pg_temp.home(8);  select pg_temp.load(8, 180, '4 days');
update public.devices set revoked_at = now() - interval '1 hour' where id = pg_temp.c(8);
select public.generate_tips(pg_temp.h(n)) from generate_series(6, 8) n;
select tests.eq('DB-32 rule 1 at 100 W: no tip', pg_temp.tips(6, 'standby_creep'), 0);
select tests.eq('DB-32 rule 1 at 101 W: tip', pg_temp.tips(7, 'standby_creep'), 1);
select tests.eq('DB-32 rule 1 at 101 W: saving', (pg_temp.tip(7, 'standby_creep')).expected_saving_kwh, 24.6);
select tests.eq('DB-32 rule 1 with no active meter: no tip', pg_temp.tips(8, 'standby_creep'), 0);

-- Rule 2: the projection must be past the slab and within 10 percent of it.
select pg_temp.home(9);   select pg_temp.project(9, 54.9);
select pg_temp.home(10);  select pg_temp.project(10, 55.2);
select pg_temp.home(11);  select pg_temp.project(11, 49.5);
select public.generate_tips(pg_temp.h(n)) from generate_series(9, 11) n;
select tests.eq('DB-32 rule 2 at 54.9 kWh: tip', pg_temp.tips(9, 'tariff_cliff'), 1);
select tests.eq('DB-32 rule 2 at 55.2 kWh: no tip', pg_temp.tips(10, 'tariff_cliff'), 0);
select tests.eq('DB-32 rule 2 at 49.5 kWh: no tip', pg_temp.tips(11, 'tariff_cliff'), 0);

-- Rule 3: the top appliance must have more than 40 percent and be rising.
select pg_temp.home(12);
select pg_temp.event(12, 'AC', '2 days', 4, 100);      -- 0.4 kWh: exactly 40 percent
select pg_temp.event(12, 'Fridge', '2 days', 3, 100);
select pg_temp.event(12, 'TV', '2 days', 3, 100);
select pg_temp.home(13);
select pg_temp.event(13, 'AC', '2 days', 5, 100);      -- 50 percent this week ...
select pg_temp.event(13, 'Fridge', '2 days', 3, 100);
select pg_temp.event(13, 'TV', '2 days', 2, 100);
select pg_temp.event(13, 'AC', '10 days', 6, 100);     -- ... down from 60 percent
select pg_temp.event(13, 'Fridge', '10 days', 4, 100);
select public.generate_tips(pg_temp.h(n)) from generate_series(12, 13) n;
select tests.eq('DB-32 rule 3 at exactly 40 percent: no tip', pg_temp.tips(12, 'hungry_appliance'), 0);
select tests.eq('DB-32 rule 3 at 50 percent but falling: no tip', pg_temp.tips(13, 'hungry_appliance'), 0);

-- Rule 4: the projection must be more than 5 percent over the goal.
select pg_temp.home(14, 100);  select pg_temp.project(14, 104.9);
select pg_temp.home(15, 100);  select pg_temp.project(15, 105.2);
select pg_temp.home(16);       select pg_temp.project(16, 200);    -- no goal
select public.generate_tips(pg_temp.h(n)) from generate_series(14, 16) n;
select tests.eq('DB-32 rule 4 at 104.9 percent: no tip', pg_temp.tips(14, 'goal_pace'), 0);
select tests.eq('DB-32 rule 4 at 105.2 percent: tip', pg_temp.tips(15, 'goal_pace'), 1);
select tests.eq('DB-32 rule 4 saving', (pg_temp.tip(15, 'goal_pace')).expected_saving_kwh, 5.2);
select tests.eq('DB-32 rule 4 without a goal: no tip', pg_temp.tips(16, 'goal_pace'), 0);

-- Rule 5: the projected bill must be over the budget (54 kWh = 39.12 EGP).
select pg_temp.home(17, null, 39.12);  select pg_temp.project(17, 54);
select pg_temp.home(18, null, 39.11);  select pg_temp.project(18, 54);
select public.generate_tips(pg_temp.h(n)) from generate_series(17, 18) n;
select tests.eq('DB-32 rule 5 bill equal to the budget: no tip', pg_temp.tips(17, 'budget_guard'), 0);
select tests.eq('DB-32 rule 5 bill one piastre over: tip', pg_temp.tips(18, 'budget_guard'), 1);
select tests.eq('DB-32 rule 5 one piastre is one kWh to shift', (pg_temp.tip(18, 'budget_guard')).expected_saving_kwh, 1);

-- Rule 6: more than 15 percent of measured energy must be unnamed. 10 kWh
-- measured (1,000 W for 10 hours); the heater explains 8.5 or 8.4 kWh.
select pg_temp.home(19);  select pg_temp.load(19, 1000, '20 hours', '10 hours');
select pg_temp.event(19, 'Heater', '20 hours', 8.5, 1000);
select pg_temp.home(20);  select pg_temp.load(20, 1000, '20 hours', '10 hours');
select pg_temp.event(20, 'Heater', '20 hours', 8.4, 1000);
select public.generate_tips(pg_temp.h(n)) from generate_series(19, 20) n;
select tests.eq('DB-32 rule 6 at 15 percent: no tip', pg_temp.tips(19, 'mystery_load'), 0);
select tests.eq('DB-32 rule 6 at 16 percent: tip', pg_temp.tips(20, 'mystery_load'), 1);
select tests.eq('DB-32 rule 6 saving (20 percent of 1.6 kWh)', (pg_temp.tip(20, 'mystery_load')).expected_saving_kwh, 0.32);

-- A pass over every test home writes nothing new.
select tests.eq('DB-32 second pass over every home',
  (select sum(public.generate_tips(pg_temp.h(n))) from generate_series(1, 20) n), 0);

-- ---------------------------------------------------------------------------
-- DB-33: acting on a tip pays 15 points once, only to the owner.
-- ---------------------------------------------------------------------------
select (pg_temp.tip(1, 'goal_pace')).id as tip_id \gset
select tests.as_user('00000000-0000-0000-0000-0000000000a2');
select tests.refused('DB-33 another user acts on the tip', format('select public.award_tip_points(%L)', :'tip_id'));
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select public.award_tip_points(:'tip_id');
select public.award_tip_points(:'tip_id');
select tests.denied('DB-33 the owner cannot mark a tip directly',
  format('update public.tips set acted_on = true where id = %L', :'tip_id'));
select tests.as_anon();
select tests.refused('DB-33 anonymous acts on the tip', format('select public.award_tip_points(%L)', :'tip_id'));
select tests.as_owner();
select tests.eq('DB-33 15 points once',
  (select sum(points) from public.points where user_id = '00000000-0000-0000-0000-0000000000a1' and source = 'tip_response'), 15);
select tests.ok('DB-33 the tip is marked acted on',
  (select acted_on and acted_on_at is not null from public.tips where id = :'tip_id'));

-- ---------------------------------------------------------------------------
-- DB-34: the measured result, 7 days before against 7 days after.
-- ---------------------------------------------------------------------------
select pg_temp.home(21);
insert into public.tips (id, home_id, rule_id, title, suggested_action, shown_at, acted_on, acted_on_at)
values ('00000000-0000-0000-0000-0000000000d1', pg_temp.h(21), 'goal_pace', 'Old tip', 'Do less',
        now() - interval '9 days', true, now() - interval '8 days'),
       ('00000000-0000-0000-0000-0000000000d2', pg_temp.h(21), 'tariff_cliff', 'Recent tip', 'Do less',
        now() - interval '7 days', true, now() - interval '6 days'),
       ('00000000-0000-0000-0000-0000000000d3', pg_temp.h(21), 'budget_guard', 'Ignored tip', 'Do less',
        now() - interval '20 days', false, null);
-- 10 kWh a day in the week before, 7 kWh a day in the week after.
select tests.add_hourly(pg_temp.c(21), now() - interval '8 days' - make_interval(days => k) + interval '1 hour', 1, 10)
from generate_series(1, 7) k;
select tests.add_hourly(pg_temp.c(21), now() - interval '8 days' + make_interval(days => k - 1) + interval '1 hour', 1, 7)
from generate_series(1, 7) k;

select tests.eq('DB-34 one tip measured', public.compute_tip_meter_results(), 1);
select tests.eq('DB-34 saving of 3 kWh a day',
  (select meter_result_kwh from public.tips where id = '00000000-0000-0000-0000-0000000000d1'), 3);
select tests.ok('DB-34 window stored',
  (select meter_window_start = acted_on_at - interval '7 days' and meter_window_end = acted_on_at + interval '7 days'
     from public.tips where id = '00000000-0000-0000-0000-0000000000d1'));
select tests.eq('DB-34 a tip acted on 6 days ago waits',
  (select count(*) from public.tips where id = '00000000-0000-0000-0000-0000000000d2' and meter_result_kwh is null), 1);
select tests.eq('DB-34 a tip never acted on is not measured',
  (select count(*) from public.tips where id = '00000000-0000-0000-0000-0000000000d3' and meter_result_kwh is null), 1);
select tests.eq('DB-34 measured once', public.compute_tip_meter_results(), 0);

rollback;
