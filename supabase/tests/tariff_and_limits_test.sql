-- SQL checks for the bill function and the two solver invariants.
-- Run against a database that has 001, 002, 003 and the seed applied:
--   psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/tariff_and_limits_test.sql
-- Any failure raises an exception and stops the script. Nothing is left behind:
-- the whole test runs in one transaction that is rolled back at the end.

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

create or replace function pg_temp.expect_error(p_label text, p_sql text)
returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    raise notice 'ok   % refused: %', p_label, sqlerrm;
    return;
  end;
  raise exception 'FAIL %: the statement was accepted but should have been refused', p_label;
end;
$$;

-- The test user only needs an id; the row is rolled back with everything else.
-- Run this file as a role that can write to auth.users (the postgres role).
insert into auth.users (id) values ('00000000-0000-0000-0000-0000000000a1')
  on conflict do nothing;

insert into public.homes (id, owner_id, name, billing_cycle_start_day, opening_kwh)
values ('00000000-0000-0000-0000-0000000000b1',
        '00000000-0000-0000-0000-0000000000a1', 'Tariff test home', 1, 0)
  on conflict do nothing;

insert into public.devices (id, home_id, device_token)
values ('00000000-0000-0000-0000-0000000000c1',
        '00000000-0000-0000-0000-0000000000b1', 'tariff-test-token')
  on conflict do nothing;

create or replace function pg_temp.bill_for(p_kwh numeric)
returns numeric language plpgsql as $$
declare
  v_cycle_start timestamptz;
  v_hour timestamptz;
  v_bill numeric;
begin
  v_cycle_start := make_timestamp(
    extract(year from (now() at time zone 'Africa/Cairo'))::int,
    extract(month from (now() at time zone 'Africa/Cairo'))::int,
    1, 0, 0, 0) at time zone 'Africa/Cairo';
  v_hour := greatest(v_cycle_start + interval '1 second', now() - interval '1 minute');
  delete from public.hourly_summaries where device_id = '00000000-0000-0000-0000-0000000000c1';
  if p_kwh > 0 then
    insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
    values ('00000000-0000-0000-0000-0000000000c1',
            '00000000-0000-0000-0000-0000000000b1', v_hour, p_kwh);
  end if;
  select bill_egp into v_bill
  from public.calculate_home_cycle_bill_egp('00000000-0000-0000-0000-0000000000b1');
  return v_bill;
end;
$$;

select pg_temp.check_eq('0 kWh',    pg_temp.bill_for(0),        1.00);
select pg_temp.check_eq('50 kWh',   pg_temp.bill_for(50),      35.00);
select pg_temp.check_eq('51 kWh',   pg_temp.bill_for(51),      36.78);
select pg_temp.check_eq('100 kWh',  pg_temp.bill_for(100),     75.00);
select pg_temp.check_eq('101 kWh',  pg_temp.bill_for(101),    101.95);
select pg_temp.check_eq('120 kWh',  pg_temp.bill_for(120),    120.00);
select pg_temp.check_eq('200 kWh',  pg_temp.bill_for(200),    196.00);
select pg_temp.check_eq('201 kWh',  pg_temp.bill_for(201),    202.55);
select pg_temp.check_eq('250 kWh',  pg_temp.bill_for(250),    278.50);
select pg_temp.check_eq('350 kWh',  pg_temp.bill_for(350),    433.50);
select pg_temp.check_eq('351 kWh',  pg_temp.bill_for(351),    439.45);
select pg_temp.check_eq('650 kWh',  pg_temp.bill_for(650),   1022.50);
select pg_temp.check_eq('651 kWh',  pg_temp.bill_for(651),   1392.10);
select pg_temp.check_eq('1000 kWh', pg_temp.bill_for(1000),  2125.00);
select pg_temp.check_eq('1001 kWh', pg_temp.bill_for(1001),  2622.58);
select pg_temp.check_eq('50.7 kWh', pg_temp.bill_for(50.7),    35.55);

-- Doc section 5: at most 8 enabled discrete appliances per device.
insert into public.appliances (device_id, name, kind)
select '00000000-0000-0000-0000-0000000000c1', 'appliance ' || n, 'single'
from generate_series(1, 7) n;

insert into public.appliances (id, device_id, name, kind)
values ('00000000-0000-0000-0000-0000000000d1',
        '00000000-0000-0000-0000-0000000000c1', 'multi test', 'multi_state');
do $$ begin raise notice 'ok   the 8th appliance is accepted'; end $$;

select pg_temp.expect_error('9th appliance', $q$
  insert into public.appliances (device_id, name, kind)
  values ('00000000-0000-0000-0000-0000000000c1', 'appliance 9', 'single')
$q$);

-- Doc section 5: at most 3 active sub-states plus the OFF row per calibration.
insert into public.appliance_states (appliance_id, calibration_id, state_label, is_off_state, active_power_w, reactive_power_var)
select '00000000-0000-0000-0000-0000000000d1',
       '00000000-0000-0000-0000-0000000000e1', 'state ' || n, false, 100, 0
from generate_series(1, 3) n;

select pg_temp.expect_error('4th active sub-state', $q$
  insert into public.appliance_states (appliance_id, calibration_id, state_label, is_off_state, active_power_w, reactive_power_var)
  values ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000e1', 'state 4', false, 100, 0)
$q$);

insert into public.appliance_states (appliance_id, calibration_id, state_label, is_off_state, active_power_w, reactive_power_var)
values ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000e1', 'OFF', true, 0, 0);
do $$ begin raise notice 'ok   OFF row accepted after 3 active sub-states'; end $$;

rollback;
