-- The database side of FN-05 and FN-06: pair_device() as the owner, the
-- technician with an open installation job, other technicians, another user,
-- the admin and an anonymous caller; key hash checks; replacing a meter.
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

create function pg_temp.hash(p_key text) returns text language sql immutable as $$
  select encode(sha256(convert_to(p_key, 'UTF8')), 'hex') $$;
create function pg_temp.active(p_home uuid) returns bigint language sql as $$
  select count(*) from public.devices where home_id = p_home and revoked_at is null $$;

select tests.add_user('00000000-0000-0000-0000-0000000000a1');                 -- owner of b1 and b3
select tests.add_user('00000000-0000-0000-0000-0000000000a2');                 -- owner of b2
select tests.add_user('00000000-0000-0000-0000-0000000000e1', 'technician');   -- installation job at b1
select tests.add_user('00000000-0000-0000-0000-0000000000e2', 'technician');   -- voltage job at b1
select tests.add_user('00000000-0000-0000-0000-0000000000e3', 'technician');   -- installation job at b1, closed
select tests.add_user('00000000-0000-0000-0000-0000000000e4', 'technician');   -- no job
select tests.add_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.add_home('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1');
select tests.add_home('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a2');
select tests.add_home('00000000-0000-0000-0000-0000000000b3', '00000000-0000-0000-0000-0000000000a1');

-- b1 already has a meter with two enabled appliances, one disabled, one open
-- and one closed event, and a live status row.
select tests.add_device('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1');
insert into public.appliances (id, device_id, name, kind, is_enabled) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000c1', 'Kettle', 'single', true),
  ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000c1', 'Washer', 'multi_state', true),
  ('00000000-0000-0000-0000-0000000000d3', '00000000-0000-0000-0000-0000000000c1', 'Old fan', 'single', false);
insert into public.appliance_events (id, appliance_id, device_id, home_id, on_at, off_at, avg_power_w) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000c1',
   '00000000-0000-0000-0000-0000000000b1', now() - interval '2 hours', now() - interval '110 minutes', 2000),
  ('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000c1',
   '00000000-0000-0000-0000-0000000000b1', now() - interval '20 minutes', null, 500);
insert into public.readings (device_id, home_id, recorded_at, active_power_w)
values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1', now() - interval '1 minute', 700);
insert into public.device_live_status (device_id, last_recorded_at, final_state, home_id, active_power_w)
values ('00000000-0000-0000-0000-0000000000c1', now(), '[]', '00000000-0000-0000-0000-0000000000b1', 700);

-- The jobs. The owner asks; the admin assigns; e3 closes theirs.
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.complaints (id, home_id, raised_by, category, description) values
  ('00000000-0000-0000-0000-0000000000f5', '00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'meter_installation', 'Install'),
  ('00000000-0000-0000-0000-0000000000f6', '00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'voltage', 'Low voltage'),
  ('00000000-0000-0000-0000-0000000000f7', '00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'meter_installation', 'Install earlier');
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
update public.complaints set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e1'
where id = '00000000-0000-0000-0000-0000000000f5';
update public.complaints set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e2'
where id = '00000000-0000-0000-0000-0000000000f6';
update public.complaints set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e3'
where id = '00000000-0000-0000-0000-0000000000f7';
select tests.as_user('00000000-0000-0000-0000-0000000000e3', 'technician');
update public.complaints set status = 'fixed' where id = '00000000-0000-0000-0000-0000000000f7';
select tests.as_owner();
select tests.eq_text('FN-05 setup: e3''s job is closed',
  (select status::text from public.complaints where id = '00000000-0000-0000-0000-0000000000f7'), 'fixed');

-- ---------------------------------------------------------------------------
-- The owner pairs a home without a meter.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select public.pair_device('00000000-0000-0000-0000-0000000000b3', pg_temp.hash('key-1'), '1.2.0') as dev_b3 \gset
select tests.as_owner();
select tests.ok('FN-05 the owner pairs: one active meter with the hash',
  (select count(*) = 1 and bool_and(device_token = pg_temp.hash('key-1') and firmware_version = '1.2.0' and revoked_at is null)
     from public.devices where home_id = '00000000-0000-0000-0000-0000000000b3'));
select tests.ok('FN-05 the returned id is the new meter',
  exists (select 1 from public.devices where id = :'dev_b3' and home_id = '00000000-0000-0000-0000-0000000000b3'));
select tests.ok('FN-05 only the hash is stored, never the key',
  not exists (select 1 from public.devices where device_token = 'key-1'));
select tests.ok('FN-05 the pairing is audited: owner, no meter replaced',
  (select actor_id = '00000000-0000-0000-0000-0000000000a1' and actor_role = 'user'
          and before_state -> 'revoked_device_ids' = '[]'::jsonb
          and after_state ->> 'home_id' = '00000000-0000-0000-0000-0000000000b3'
     from public.audit_log where action = 'device_paired' and target_id = :'dev_b3'));

-- ---------------------------------------------------------------------------
-- FN-06: the owner replaces b1's meter.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select public.pair_device('00000000-0000-0000-0000-0000000000b1', pg_temp.hash('key-2')) as dev_b1 \gset
select tests.as_owner();
select tests.eq('FN-06 one active meter', pg_temp.active('00000000-0000-0000-0000-0000000000b1'), 1);
select tests.ok('FN-06 the old meter is revoked, not deleted',
  (select revoked_at is not null from public.devices where id = '00000000-0000-0000-0000-0000000000c1'));
select tests.eq('FN-06 enabled appliances move to the new meter',
  (select count(*) from public.appliances where device_id = :'dev_b1' and is_enabled), 2);
select tests.ok('FN-06 a disabled appliance stays with the old meter',
  (select device_id = '00000000-0000-0000-0000-0000000000c1' from public.appliances where id = '00000000-0000-0000-0000-0000000000d3'));
select tests.ok('FN-06 the open event is closed',
  (select off_at is not null from public.appliance_events where id = '00000000-0000-0000-0000-0000000000f2'));
select tests.ok('FN-06 a closed event keeps its times',
  (select off_at < now() - interval '100 minutes' from public.appliance_events where id = '00000000-0000-0000-0000-0000000000f1'));
select tests.eq('FN-06 the old meter''s live status is gone',
  (select count(*) from public.device_live_status where home_id = '00000000-0000-0000-0000-0000000000b1'), 0);
select tests.eq('FN-06 the old readings stay as history',
  (select count(*) from public.readings where device_id = '00000000-0000-0000-0000-0000000000c1'), 1);
select tests.ok('FN-06 the audit row names the revoked meter',
  (select before_state -> 'revoked_device_ids' = '["00000000-0000-0000-0000-0000000000c1"]'::jsonb
     from public.audit_log where action = 'device_paired' and target_id = :'dev_b1'));

-- ---------------------------------------------------------------------------
-- FN-05: who may pair b1.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select public.pair_device('00000000-0000-0000-0000-0000000000b1', pg_temp.hash('key-3')) as dev_e1 \gset
select tests.as_owner();
select tests.ok('FN-05 the technician with the installation job pairs',
  (select revoked_at is null and home_id = '00000000-0000-0000-0000-0000000000b1' from public.devices where id = :'dev_e1'));
select tests.ok('FN-05 the meter they replaced is revoked',
  (select revoked_at is not null from public.devices where id = :'dev_b1'));
select tests.ok('FN-05 the technician''s pairing is audited',
  (select actor_id = '00000000-0000-0000-0000-0000000000e1' and actor_role = 'technician'
     from public.audit_log where action = 'device_paired' and target_id = :'dev_e1'));

select tests.as_user('00000000-0000-0000-0000-0000000000e2', 'technician');
select tests.refused('FN-05 a technician with a voltage job at the home',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b1', pg_temp.hash('key-x2')));
select tests.as_user('00000000-0000-0000-0000-0000000000e3', 'technician');
select tests.refused('FN-05 a technician whose installation job is closed',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b1', pg_temp.hash('key-x3')));
select tests.as_user('00000000-0000-0000-0000-0000000000e4', 'technician');
select tests.refused('FN-05 a technician without a job',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b1', pg_temp.hash('key-x4')));
select tests.as_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.refused('FN-05 the installer at another home',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b2', pg_temp.hash('key-x5')));
select tests.as_user('00000000-0000-0000-0000-0000000000a2');
select tests.refused('FN-05 another user',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b1', pg_temp.hash('key-x6')));
select tests.as_anon();
select tests.refused('FN-05 anonymous',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b1', pg_temp.hash('key-x7')));
select tests.as_owner();
select tests.eq('FN-05 refused attempts changed nothing', pg_temp.active('00000000-0000-0000-0000-0000000000b1'), 1);
select tests.ok('FN-05 the installer''s meter is still the active one',
  (select revoked_at is null from public.devices where id = :'dev_e1'));

select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.ok('FN-05 the admin pairs any home',
  public.pair_device('00000000-0000-0000-0000-0000000000b2', pg_temp.hash('key-4')) is not null);
select tests.as_owner();
select tests.eq('FN-05 b2 has one meter', pg_temp.active('00000000-0000-0000-0000-0000000000b2'), 1);

-- ---------------------------------------------------------------------------
-- Key hash checks.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.refused('FN-05 an upper-case hash',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b3', upper(pg_temp.hash('key-5'))));
select tests.refused('FN-05 a hash one character short',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b3', left(pg_temp.hash('key-5'), 63)));
select tests.refused('FN-05 a hash one character long',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b3', pg_temp.hash('key-5') || 'a'));
select tests.refused('FN-05 a hash that is not hex',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b3', 'g' || right(pg_temp.hash('key-5'), 63)));
select tests.refused('FN-05 the raw key instead of its hash',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b3', 'key-5'));
select tests.refused('FN-05 no hash',
  format('select public.pair_device(%L, null)', '00000000-0000-0000-0000-0000000000b3'));
select tests.refused('FN-05 a home that does not exist',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b9', pg_temp.hash('key-5')));
select tests.refused('FN-05 a key already in use',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b3', pg_temp.hash('key-4')));
select tests.refused('FN-05 a revoked meter''s key is never reused',
  format('select public.pair_device(%L, %L)', '00000000-0000-0000-0000-0000000000b3', pg_temp.hash('key-2')));
select tests.as_owner();
select tests.ok('FN-05 b3 keeps its first meter after the refusals',
  (select count(*) = 1 and bool_and(id = :'dev_b3' and revoked_at is null)
     from public.devices where home_id = '00000000-0000-0000-0000-0000000000b3'));
select tests.eq('FN-05 one audit row per pairing', (select count(*) from public.audit_log where action = 'device_paired'), 4);

rollback;
