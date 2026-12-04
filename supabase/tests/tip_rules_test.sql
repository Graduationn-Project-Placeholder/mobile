-- SQL checks for the six approved tip rules (doc section 9).
-- Run against a database that has 001, 002, 003 and the seed applied:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/tip_rules_test.sql
-- Any failure raises an exception and stops the script. Nothing is left behind:
-- the whole test runs in one transaction that is rolled back at the end.
--
-- The fixtures are placed relative to the current Cairo billing cycle, so the
-- test does not depend on today's date.

begin;

create or replace function pg_temp.check_eq(p_label text, p_got numeric, p_want numeric)
returns void language plpgsql as $$
begin
  if p_got is distinct from p_want then
    raise exception 'FAIL %: got %, want %', p_label, p_got, p_want;
  end if;
  raise notice 'ok   % = %', p_label, p_got;
end;
$$;

create or replace function pg_temp.check_true(p_label text, p_ok boolean)
returns void language plpgsql as $$
begin
  if not coalesce(p_ok, false) then
    raise exception 'FAIL %', p_label;
  end if;
  raise notice 'ok   %', p_label;
end;
$$;

-- The test user only needs an id; the row is rolled back with everything else.
-- Run this file as a role that can write to auth.users (the postgres role).
insert into auth.users (id) values ('00000000-0000-0000-0000-0000000000a1')
  on conflict do nothing;

-- Home A satisfies all six rules.
insert into public.homes (id, owner_id, name, billing_cycle_start_day, opening_kwh,
                          monthly_goal_kwh, monthly_budget_egp)
values ('00000000-0000-0000-0000-0000000000b1',
        '00000000-0000-0000-0000-0000000000a1', 'Tip test home', 1, 0, 30, 30);

insert into public.devices (id, home_id, device_token)
values ('00000000-0000-0000-0000-0000000000c1',
        '00000000-0000-0000-0000-0000000000b1', 'tip-test-token');

-- Rule 3 needs the appliance to exist by name, because the state map is keyed
-- by the appliance name.
insert into public.appliances (id, device_id, name, kind)
values ('00000000-0000-0000-0000-0000000000d1',
        '00000000-0000-0000-0000-0000000000c1', 'AC', 'single');

-- Rule 1 input: a 180 W baseline accepted four days ago.
insert into public.baseline_history (device_id, active_power_w, reactive_power_var, status, recorded_at)
values ('00000000-0000-0000-0000-0000000000c1', 180, 0, 'accepted', now() - interval '4 days');

-- Rules 2, 4 and 5 input: enough metered energy in this cycle to project 54 kWh,
-- which is inside the 10 percent window above the 50 kWh slab (50 to 55).
insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
select '00000000-0000-0000-0000-0000000000c1',
       '00000000-0000-0000-0000-0000000000b1',
       greatest(b.cycle_start + interval '1 second', now() - interval '1 minute'),
       54 * b.days_elapsed / b.days_total
from public.home_cycle_bounds('00000000-0000-0000-0000-0000000000b1') b;

-- Rules 3 and 6 input: this week the AC carries 90 percent of the attributed
-- power and 300 W of every 1000 W is unattributed; last week the AC was small.
insert into public.readings (id, device_id, home_id, recorded_at, active_power_w, voltage_v)
select ('00000000-0000-0000-0000-00000000010' || n)::uuid,
       '00000000-0000-0000-0000-0000000000c1',
       '00000000-0000-0000-0000-0000000000b1',
       now() - interval '1 hour' + make_interval(secs => n * 10), 1000, 220
from generate_series(1, 3) n;

insert into public.disaggregation_results
  (reading_id, co_state, final_state, co_confidence, unattributed_power_w)
select ('00000000-0000-0000-0000-00000000010' || n)::uuid,
       -- The arbitration trigger copies co_state into final_state when there is
       -- no CNN result, so the fixture sets co_state, the map the ingest writes.
       '{"AC": {"state": "ON", "power_w": 900}, "Fridge": {"state": "ON", "power_w": 100}}'::jsonb,
       '{"AC": {"state": "ON", "power_w": 900}, "Fridge": {"state": "ON", "power_w": 100}}'::jsonb,
       0.9, 300
from generate_series(1, 3) n;

insert into public.readings (id, device_id, home_id, recorded_at, active_power_w, voltage_v)
select ('00000000-0000-0000-0000-00000000020' || n)::uuid,
       '00000000-0000-0000-0000-0000000000c1',
       '00000000-0000-0000-0000-0000000000b1',
       now() - interval '9 days' + make_interval(secs => n * 10), 1000, 220
from generate_series(1, 3) n;

insert into public.disaggregation_results
  (reading_id, co_state, final_state, co_confidence, unattributed_power_w)
select ('00000000-0000-0000-0000-00000000020' || n)::uuid,
       '{"AC": {"state": "ON", "power_w": 100}, "Fridge": {"state": "ON", "power_w": 900}}'::jsonb,
       '{"AC": {"state": "ON", "power_w": 100}, "Fridge": {"state": "ON", "power_w": 900}}'::jsonb,
       0.9, 0
from generate_series(1, 3) n;

-- Home B has nothing to say: no baseline, no energy, no goal, no budget.
insert into public.homes (id, owner_id, name, billing_cycle_start_day)
values ('00000000-0000-0000-0000-0000000000b2',
        '00000000-0000-0000-0000-0000000000a1', 'Quiet home', 1);

-- Home C has a high baseline but only one day old, so rule 1 must wait.
insert into public.homes (id, owner_id, name, billing_cycle_start_day)
values ('00000000-0000-0000-0000-0000000000b3',
        '00000000-0000-0000-0000-0000000000a1', 'Young baseline', 1);
insert into public.devices (id, home_id, device_token)
values ('00000000-0000-0000-0000-0000000000c3',
        '00000000-0000-0000-0000-0000000000b3', 'tip-test-token-3');
insert into public.baseline_history (device_id, active_power_w, reactive_power_var, status, recorded_at)
values ('00000000-0000-0000-0000-0000000000c3', 180, 0, 'accepted', now() - interval '1 day');

-- Home D projects 60 kWh, which is outside the 10 percent window above the
-- 50 kWh slab, so rule 2 must stay quiet.
insert into public.homes (id, owner_id, name, billing_cycle_start_day)
values ('00000000-0000-0000-0000-0000000000b4',
        '00000000-0000-0000-0000-0000000000a1', 'Past the cliff', 1);
insert into public.devices (id, home_id, device_token)
values ('00000000-0000-0000-0000-0000000000c4',
        '00000000-0000-0000-0000-0000000000b4', 'tip-test-token-4');
insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
select '00000000-0000-0000-0000-0000000000c4',
       '00000000-0000-0000-0000-0000000000b4',
       greatest(b.cycle_start + interval '1 second', now() - interval '1 minute'),
       60 * b.days_elapsed / b.days_total
from public.home_cycle_bounds('00000000-0000-0000-0000-0000000000b4') b;

-- Home E projects 104 kWh, which is 4 kWh past the 100 kWh class boundary. That
-- boundary reprices the whole month, so the money is the real bill at 104 kWh
-- (104 x 0.95 + 6 = 104.80) minus the bill at 100 kWh (75.00).
insert into public.homes (id, owner_id, name, billing_cycle_start_day)
values ('00000000-0000-0000-0000-0000000000b5',
        '00000000-0000-0000-0000-0000000000a1', 'Class cliff', 1);
insert into public.devices (id, home_id, device_token)
values ('00000000-0000-0000-0000-0000000000c5',
        '00000000-0000-0000-0000-0000000000b5', 'tip-test-token-5');
insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
select '00000000-0000-0000-0000-0000000000c5',
       '00000000-0000-0000-0000-0000000000b5',
       greatest(b.cycle_start + interval '1 second', now() - interval '1 minute'),
       104 * b.days_elapsed / b.days_total
from public.home_cycle_bounds('00000000-0000-0000-0000-0000000000b5') b;

select pg_temp.check_eq('tips written for home E',
  public.generate_tips('00000000-0000-0000-0000-0000000000b5'), 1);
select pg_temp.check_eq('class boundary kWh to trim',
  (select expected_saving_kwh from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b5' and rule_id = 'tariff_cliff'), 4);
select pg_temp.check_eq('class boundary money is the real repricing',
  (select expected_saving_egp from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b5' and rule_id = 'tariff_cliff'), 29.8);
select pg_temp.check_true('class boundary text is the approved sentence',
  (select suggested_action like 'You are on track to pass the next tariff slab by about 4 kWh. Passing 100 kWh reprices%' from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b5' and rule_id = 'tariff_cliff'));
select pg_temp.check_true('class boundary text names the repricing',
  (select suggested_action like '%reprices the whole month in a higher band, about 29.8%EGP more%' from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b5' and rule_id = 'tariff_cliff'));

-- The six rules fire once for home A and write the expected rows.
select pg_temp.check_eq('tips written for home A',
  public.generate_tips('00000000-0000-0000-0000-0000000000b1'), 6);

select pg_temp.check_eq('standby_creep rows',
  (select count(*) from public.tips where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'standby_creep'), 1);
select pg_temp.check_eq('tariff_cliff rows',
  (select count(*) from public.tips where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'tariff_cliff'), 1);
select pg_temp.check_eq('hungry_appliance rows',
  (select count(*) from public.tips where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'hungry_appliance'), 1);
select pg_temp.check_eq('goal_pace rows',
  (select count(*) from public.tips where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'goal_pace'), 1);
select pg_temp.check_eq('budget_guard rows',
  (select count(*) from public.tips where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'budget_guard'), 1);
select pg_temp.check_eq('mystery_load rows',
  (select count(*) from public.tips where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'mystery_load'), 1);

-- Rule 1: (180 - 60) W x 20 h x 30 days.
select pg_temp.check_eq('standby_creep expected saving',
  (select expected_saving_kwh from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'standby_creep'), 72);

-- Rule 2 on a slab boundary: 54 kWh is 4 kWh past the 50 kWh slab, so the person
-- would have to trim 4 kWh, and the money on those 4 kWh is (0.78 - 0.68) x 4.
select pg_temp.check_eq('tariff_cliff kWh to trim',
  (select expected_saving_kwh from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'tariff_cliff'), 4);
select pg_temp.check_eq('tariff_cliff money on a slab boundary',
  (select expected_saving_egp from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'tariff_cliff'), 0.4);
select pg_temp.check_true('tariff_cliff text is the approved sentence',
  (select suggested_action like 'You are on track to pass the next tariff slab by about 4 kWh.%' from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'tariff_cliff'));

-- Rule 4: 54 kWh projected against a 30 kWh goal.
select pg_temp.check_eq('goal_pace expected saving',
  (select expected_saving_kwh from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'goal_pace'), 24);

-- Rule 5: 54 kWh prices at 39.12 EGP, so 9.12 EGP over budget at 0.78 EGP a kWh
-- is 12 kWh.
select pg_temp.check_eq('budget_guard expected saving',
  (select expected_saving_kwh from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'budget_guard'), 12);

-- Rule 3 carries the appliance it is about.
select pg_temp.check_true('hungry_appliance points at the AC',
  (select t.appliance_id is not null
     and exists (select 1 from public.appliances ap where ap.id = t.appliance_id and ap.name = 'AC')
   from public.tips t
   where t.home_id = '00000000-0000-0000-0000-0000000000b1' and t.rule_id = 'hungry_appliance'));

-- Rule 6: 30 percent of measured power is unattributed, so 20 percent of that
-- energy is the reducible share.
select pg_temp.check_true('mystery_load share is 30 percent',
  (select suggested_action like 'About 30%% of your power%' from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b1' and rule_id = 'mystery_load'));

-- Every tip carries a confidence and a rule id.
select pg_temp.check_eq('every tip has a confidence',
  (select count(*) from public.tips
    where home_id = '00000000-0000-0000-0000-0000000000b1' and model_confidence is null), 0);

-- A second run in the same cycle writes nothing.
select pg_temp.check_eq('second run in the same cycle',
  public.generate_tips('00000000-0000-0000-0000-0000000000b1'), 0);

-- Negative cases.
select pg_temp.check_eq('quiet home writes nothing',
  public.generate_tips('00000000-0000-0000-0000-0000000000b2'), 0);
select pg_temp.check_eq('young baseline does not fire rule 1',
  public.generate_tips('00000000-0000-0000-0000-0000000000b3'), 0);
select pg_temp.check_eq('projection past the 10 percent window does not fire rule 2',
  public.generate_tips('00000000-0000-0000-0000-0000000000b4'), 0);

-- A second pass over this file's own homes writes nothing new. The pass is
-- scoped to those homes on purpose: on a shared development database a bare
-- generate_tips() would touch every home in the project.
select pg_temp.check_eq('second pass over the test homes',
  (select coalesce(sum(public.generate_tips(h.id)), 0)
     from public.homes h
    where h.id in ('00000000-0000-0000-0000-0000000000b1',
                   '00000000-0000-0000-0000-0000000000b2',
                   '00000000-0000-0000-0000-0000000000b3',
                   '00000000-0000-0000-0000-0000000000b4',
                   '00000000-0000-0000-0000-0000000000b5')), 0);

rollback;
