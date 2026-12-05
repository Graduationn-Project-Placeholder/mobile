-- DB-01 to DB-05 and DB-35: the bill, billing cycles and the appliance limit.
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

select tests.add_user('00000000-0000-0000-0000-0000000000a1');
select tests.add_user('00000000-0000-0000-0000-0000000000a2');
select tests.add_home('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1');
select tests.add_device('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1');

-- The bill for one cycle holding p_kwh, read on 20 March 2026 (cycle from 1 March).
create function pg_temp.bill_for(p_kwh numeric) returns numeric
language plpgsql as $$
declare v_bill numeric;
begin
  delete from public.hourly_summaries where device_id = '00000000-0000-0000-0000-0000000000c1';
  if p_kwh > 0 then
    insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
    values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1',
            tests.cairo('2026-03-10', '09:00'), p_kwh);
  end if;
  select bill_egp into v_bill
  from public.calculate_home_cycle_bill_egp('00000000-0000-0000-0000-0000000000b1',
                                            tests.cairo('2026-03-20', '12:00'));
  return v_bill;
end;
$$;

-- DB-01: every worked value in docs/08 section 2, to the piastre.
select tests.eq('DB-01 0 kWh',     pg_temp.bill_for(0),       1.00);
select tests.eq('DB-01 50 kWh',    pg_temp.bill_for(50),     35.00);
select tests.eq('DB-01 51 kWh',    pg_temp.bill_for(51),     36.78);
select tests.eq('DB-01 100 kWh',   pg_temp.bill_for(100),    75.00);
select tests.eq('DB-01 100.5 kWh', pg_temp.bill_for(100.5),  75.39);
select tests.eq('DB-01 101 kWh',   pg_temp.bill_for(101),   101.95);
select tests.eq('DB-01 120 kWh',   pg_temp.bill_for(120),   120.00);
select tests.eq('DB-01 200 kWh',   pg_temp.bill_for(200),   196.00);
select tests.eq('DB-01 201 kWh',   pg_temp.bill_for(201),   202.55);
select tests.eq('DB-01 250 kWh',   pg_temp.bill_for(250),   278.50);
select tests.eq('DB-01 350 kWh',   pg_temp.bill_for(350),   433.50);
select tests.eq('DB-01 351 kWh',   pg_temp.bill_for(351),   439.45);
select tests.eq('DB-01 650 kWh',   pg_temp.bill_for(650),  1022.50);
select tests.eq('DB-01 651 kWh',   pg_temp.bill_for(651),  1392.10);
select tests.eq('DB-01 1000 kWh',  pg_temp.bill_for(1000), 2125.00);
select tests.eq('DB-01 1001 kWh',  pg_temp.bill_for(1001), 2622.58);
select tests.eq('DB-01 50.7 kWh',  pg_temp.bill_for(50.7),   35.55);
-- The same prices straight from price_kwh_egp, which the tips and views use.
select tests.eq('DB-01 price 651 kWh',  public.price_kwh_egp(651, '2026-03-20'), 1392.10);
select tests.eq('DB-01 price 0 kWh',    public.price_kwh_egp(0, '2026-03-20'), 1.00);
select tests.eq('DB-01 price null kWh', public.price_kwh_egp(null, '2026-03-20'), 1.00);

-- A bill reads only its own cycle: an hour in February is not in March's bill.
select pg_temp.bill_for(0);
insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1',
        tests.cairo('2026-02-27', '10:00'), 40);
select tests.eq('DB-01 last cycle left out',
  (select total_kwh from public.calculate_home_cycle_bill_egp('00000000-0000-0000-0000-0000000000b1',
                                                              tests.cairo('2026-03-20', '12:00'))), 0);
-- ... and an hour after the moment read is not counted yet.
insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1',
        tests.cairo('2026-03-25', '10:00'), 40);
select tests.eq('DB-01 later hours left out',
  (select total_kwh from public.calculate_home_cycle_bill_egp('00000000-0000-0000-0000-0000000000b1',
                                                              tests.cairo('2026-03-20', '12:00'))), 0);
delete from public.hourly_summaries where device_id = '00000000-0000-0000-0000-0000000000c1';

-- DB-02: no tariff rows in force on the day priced.
select tests.refused('DB-02 no tariff in force (2020)',
  $q$select public.price_kwh_egp(50, '2020-01-01')$q$);
select tests.refused('DB-02 bill with no tariff in force',
  $q$select * from public.calculate_home_cycle_bill_egp('00000000-0000-0000-0000-0000000000b1',
                                                      tests.cairo('2020-01-20'))$q$);

-- DB-03: two overlapping bands. The table refuses them outright (exclusion
-- constraint), so the bill can never meet them.
select tests.refused('DB-03 overlapping band refused by the table',
  $q$insert into public.tariff_brackets
       (effective_from, class_min_kwh, class_max_kwh, from_kwh, to_kwh, rate_pt_per_kwh, service_charge_egp)
     values ('2024-08-01', 0, 100, 40, null, 90, 3)$q$);
-- A hole between bands is not an overlap, so the bill function itself must
-- refuse a total that falls in no band.
update public.tariff_brackets set from_kwh = 60
where class_min_kwh = 0 and from_kwh = 50 and effective_to is null;
select tests.refused('DB-03 total in no band', $q$select public.price_kwh_egp(55, '2026-03-20')$q$);
update public.tariff_brackets set from_kwh = 50
where class_min_kwh = 0 and from_kwh = 60 and effective_to is null;
select tests.eq('DB-03 prices again once the bands are whole', public.price_kwh_egp(60, '2026-03-20'), 43.80);

-- DB-04: the opening reading counts in the cycle it was recorded in, never after.
update public.homes
set opening_kwh = 20, opening_kwh_recorded_at = tests.cairo('2026-03-05', '18:00')
where id = '00000000-0000-0000-0000-0000000000b1';
insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1',
        tests.cairo('2026-03-10', '09:00'), 30),
       ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1',
        tests.cairo('2026-04-10', '09:00'), 30);

select tests.eq('DB-04 opening in its own cycle',
  (select opening_applied_kwh from public.calculate_home_cycle_bill_egp(
     '00000000-0000-0000-0000-0000000000b1', tests.cairo('2026-03-20', '12:00'))), 20);
select tests.eq('DB-04 total in its own cycle',
  (select total_kwh from public.calculate_home_cycle_bill_egp(
     '00000000-0000-0000-0000-0000000000b1', tests.cairo('2026-03-20', '12:00'))), 50);
select tests.eq('DB-04 bill in its own cycle (50 kWh)',
  (select bill_egp from public.calculate_home_cycle_bill_egp(
     '00000000-0000-0000-0000-0000000000b1', tests.cairo('2026-03-20', '12:00'))), 35.00);
select tests.eq('DB-04 opening ignored in the next cycle',
  (select opening_applied_kwh from public.calculate_home_cycle_bill_egp(
     '00000000-0000-0000-0000-0000000000b1', tests.cairo('2026-04-20', '12:00'))), 0);
select tests.eq('DB-04 next cycle is metered only',
  (select total_kwh from public.calculate_home_cycle_bill_egp(
     '00000000-0000-0000-0000-0000000000b1', tests.cairo('2026-04-20', '12:00'))), 30);
select tests.eq('DB-04 opening ignored in the cycle before',
  (select opening_applied_kwh from public.calculate_home_cycle_bill_egp(
     '00000000-0000-0000-0000-0000000000b1', tests.cairo('2026-02-20', '12:00'))), 0);

-- Without a recorded time the home's creation time decides the cycle.
update public.homes set opening_kwh_recorded_at = null, created_at = tests.cairo('2026-03-02')
where id = '00000000-0000-0000-0000-0000000000b1';
select tests.eq('DB-04 opening by creation time',
  (select opening_applied_kwh from public.calculate_home_cycle_bill_egp(
     '00000000-0000-0000-0000-0000000000b1', tests.cairo('2026-03-20', '12:00'))), 20);
update public.homes set opening_kwh = 0 where id = '00000000-0000-0000-0000-0000000000b1';

-- Only the owner or an admin reads a home's bill.
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.ok('DB-04 owner reads the bill',
  (select bill_egp from public.calculate_home_cycle_bill_egp(
     '00000000-0000-0000-0000-0000000000b1', tests.cairo('2026-03-20', '12:00'))) is not null);
select tests.as_user('00000000-0000-0000-0000-0000000000a2');
select tests.refused('DB-04 another user reads the bill',
  $q$select * from public.calculate_home_cycle_bill_egp('00000000-0000-0000-0000-0000000000b1')$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000a2', 'app_admin');
select tests.ok('DB-04 admin reads the bill',
  (select bill_egp from public.calculate_home_cycle_bill_egp(
     '00000000-0000-0000-0000-0000000000b1', tests.cairo('2026-03-20', '12:00'))) is not null);
select tests.as_anon();
select tests.refused('DB-04 anonymous reads the bill',
  $q$select * from public.calculate_home_cycle_bill_egp('00000000-0000-0000-0000-0000000000b1')$q$);
select tests.as_owner();

-- DB-05: cycle start days 1, 15 and 28, read before and after the start day,
-- all in Cairo time.
create function pg_temp.cycle(p_day integer, p_at timestamptz)
returns table (cycle_start timestamptz, cycle_end timestamptz)
language sql as $$
  update public.homes set billing_cycle_start_day = p_day where id = '00000000-0000-0000-0000-0000000000b1';
  select b.cycle_start, b.cycle_end from public.home_cycle_bounds('00000000-0000-0000-0000-0000000000b1', p_at) b;
$$;

select tests.ok('DB-05 day 1, mid-month',
  (select cycle_start = tests.cairo('2026-03-01') and cycle_end = tests.cairo('2026-04-01')
     from pg_temp.cycle(1, tests.cairo('2026-03-20', '12:00'))));
select tests.ok('DB-05 day 1, last minute of the month',
  (select cycle_start = tests.cairo('2026-03-01') and cycle_end = tests.cairo('2026-04-01')
     from pg_temp.cycle(1, tests.cairo('2026-03-31', '23:59'))));
-- 22:30 UTC on 28 Feb is 00:30 on 1 March in Cairo: the new cycle.
select tests.ok('DB-05 day 1, Cairo midnight before UTC midnight',
  (select cycle_start = tests.cairo('2026-03-01')
     from pg_temp.cycle(1, '2026-02-28 22:30:00+00')));
select tests.ok('DB-05 day 15, before the start day',
  (select cycle_start = tests.cairo('2026-02-15') and cycle_end = tests.cairo('2026-03-15')
     from pg_temp.cycle(15, tests.cairo('2026-03-10', '12:00'))));
select tests.ok('DB-05 day 15, on the start day',
  (select cycle_start = tests.cairo('2026-03-15') and cycle_end = tests.cairo('2026-04-15')
     from pg_temp.cycle(15, tests.cairo('2026-03-15', '00:30'))));
select tests.ok('DB-05 day 15, minute before the start day',
  (select cycle_start = tests.cairo('2026-02-15')
     from pg_temp.cycle(15, tests.cairo('2026-03-14', '23:59'))));
select tests.ok('DB-05 day 28, early in the month',
  (select cycle_start = tests.cairo('2026-02-28') and cycle_end = tests.cairo('2026-03-28')
     from pg_temp.cycle(28, tests.cairo('2026-03-01', '08:00'))));
select tests.ok('DB-05 day 28, after the start day',
  (select cycle_start = tests.cairo('2026-03-28') and cycle_end = tests.cairo('2026-04-28')
     from pg_temp.cycle(28, tests.cairo('2026-03-29', '08:00'))));
select tests.ok('DB-05 day 15 across the new year',
  (select cycle_start = tests.cairo('2025-12-15') and cycle_end = tests.cairo('2026-01-15')
     from pg_temp.cycle(15, tests.cairo('2026-01-03'))));
-- The cycle that holds the spring clock change still ends on Cairo midnight.
select tests.ok('DB-05 cycle across the April clock change',
  (select cycle_start = tests.cairo('2026-04-15') and cycle_end = tests.cairo('2026-05-15')
     and extract(epoch from cycle_end - cycle_start) = (30 * 24 - 1) * 3600
     from pg_temp.cycle(15, tests.cairo('2026-04-30', '12:00'))));
select tests.refused('DB-05 start day 29',
  $q$update public.homes set billing_cycle_start_day = 29
     where id = '00000000-0000-0000-0000-0000000000b1'$q$);
select pg_temp.cycle(1, now());

-- DB-35: guided setup takes a 5th appliance and refuses a 6th.
create function tests.setup_appliance(p_name text, p_steps jsonb, p_settings jsonb default null)
returns uuid
language sql as $$
  select public.save_calibrated_appliance_with_points(
    '00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1',
    p_name, 'single', '00000000-0000-0000-0000-0000000000e1', p_steps, p_settings);
$$;

select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.setup_appliance('Kettle', '[{"state_label": "ON", "active_power_w": 2000}]');
select tests.setup_appliance('Fridge', '[{"state_label": "ON", "active_power_w": 120}]');
select tests.setup_appliance('Iron',   '[{"state_label": "ON", "active_power_w": 1100}]');
select tests.setup_appliance('TV',     '[{"state_label": "ON", "active_power_w": 90}]');
select tests.setup_appliance('Washer',
  '[{"state_label": "WASH", "active_power_w": 300}, {"state_label": "HEAT", "active_power_w": 2100}]',
  '{"min_on_s": 1800, "min_off_s": 160}');
select tests.as_owner();
select tests.eq('DB-35 five appliances saved',
  (select count(*) from public.appliances where device_id = '00000000-0000-0000-0000-0000000000c1'), 5);

select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.refused('DB-35 6th appliance through setup',
  $q$select tests.setup_appliance('Heater', '[{"state_label": "ON", "active_power_w": 1500}]')$q$);
-- Setting up an existing appliance again replaces its steps; it is not a 6th.
select tests.setup_appliance('Kettle', '[{"state_label": "ON", "active_power_w": 1900}]');
select tests.as_owner();
select tests.refused('DB-35 6th appliance by direct insert',
  $q$insert into public.appliances (device_id, name, kind)
     values ('00000000-0000-0000-0000-0000000000c1', 'Heater', 'variable')$q$);
select tests.eq('DB-35 still five after re-running setup',
  (select count(*) from public.appliances where device_id = '00000000-0000-0000-0000-0000000000c1'), 5);
select tests.eq('DB-35 re-run replaced the kettle step',
  (select max(s.active_power_w) from public.appliance_states s
     join public.appliances a on a.id = s.appliance_id
    where a.name = 'Kettle' and not s.is_off_state), 1900);
select tests.eq('DB-35 one OFF row per appliance',
  (select count(*) from public.appliance_states s
     join public.appliances a on a.id = s.appliance_id
    where a.name = 'Kettle' and s.is_off_state), 1);
select tests.eq('DB-35 setup points once per appliance (5 x 25)',
  (select coalesce(sum(points), 0) from public.points
    where user_id = '00000000-0000-0000-0000-0000000000a1' and source = 'setup_labelling'), 125);

-- Detection settings: half the smallest step, largest step plus 20 percent,
-- general durations, unless the setup passed its own.
select tests.eq('DB-35 kettle on threshold', (select on_threshold_w from public.appliances where name = 'Kettle'), 950);
select tests.eq('DB-35 kettle max power',    (select max_power_w from public.appliances where name = 'Kettle'), 2280);
select tests.eq('DB-35 kettle min on',       (select min_on_s from public.appliances where name = 'Kettle'), 16);
select tests.eq('DB-35 washer on threshold', (select on_threshold_w from public.appliances where name = 'Washer'), 150);
select tests.eq('DB-35 washer max power',    (select max_power_w from public.appliances where name = 'Washer'), 2520);
select tests.eq('DB-35 washer min on',       (select min_on_s from public.appliances where name = 'Washer'), 1800);
select tests.eq('DB-35 washer min off',      (select min_off_s from public.appliances where name = 'Washer'), 160);

-- A switched-off appliance frees its place.
update public.appliances set is_enabled = false where name = 'TV';
insert into public.appliances (device_id, name, kind)
values ('00000000-0000-0000-0000-0000000000c1', 'Heater', 'variable');
select tests.ok('DB-35 a disabled appliance frees a place', true);
select tests.refused('DB-35 enabling it again makes six',
  $q$update public.appliances set is_enabled = true where name = 'TV'$q$);
select tests.refused('DB-35 zero on threshold',
  $q$update public.appliances set on_threshold_w = 0 where name = 'Heater'$q$);

-- Another user cannot set up an appliance on this meter.
select tests.as_user('00000000-0000-0000-0000-0000000000a2');
select tests.refused('DB-35 setup on someone else''s meter',
  $q$select tests.setup_appliance('Fan', '[{"state_label": "ON", "active_power_w": 60}]')$q$);
select tests.as_owner();

rollback;
