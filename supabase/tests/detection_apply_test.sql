-- apply_detection(): the one transaction that stores an upload's detection
-- result (IN-12 to IN-15 on the database side). Called by ingest-telemetry.
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

select tests.add_user('00000000-0000-0000-0000-0000000000a1');
select tests.add_user('00000000-0000-0000-0000-0000000000a2');
select tests.add_home('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1');
select tests.add_home('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a2');
select tests.add_device('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1');
select tests.add_device('00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-0000000000b2');
insert into public.appliances (id, device_id, name, kind) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000c1', 'Kettle', 'single'),
  ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000c1', 'Washer', 'multi_state'),
  ('00000000-0000-0000-0000-0000000000d9', '00000000-0000-0000-0000-0000000000c2', 'Heater', 'single');

create function pg_temp.live(p_at text, p_w numeric) returns jsonb language sql as $$
  select jsonb_build_object('last_recorded_at', p_at, 'active_power_w', p_w, 'reactive_power_var', 10,
                            'voltage_v', 229.5, 'power_factor', 0.95, 'unknown_power_w', 80, 'level_w', p_w,
                            'level_var', 12.5, 'change_at', p_at,
                            'final_state', '{"Kettle": {"state": "ON", "power_w": 2000}}'::jsonb) $$;
create function pg_temp.open_count(p_app uuid) returns bigint language sql as $$
  select count(*) from public.appliance_events where appliance_id = p_app and off_at is null $$;

-- A first upload: no live row yet, one kettle event opens.
select tests.allowed('apply: a first upload stores the live row and an event', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', null, %L,
    '[{"op": "insert", "id": "00000000-0000-0000-0000-0000000000e1", "appliance_id": "00000000-0000-0000-0000-0000000000d1",
       "on_at": "2026-12-01T10:00:00Z", "avg_power_w": 2000}]')$q$,
  pg_temp.live('2026-12-01T10:00:08Z', 2080)));
select tests.ok('apply: live row has every field',
  (select home_id = '00000000-0000-0000-0000-0000000000b1' and last_recorded_at = '2026-12-01T10:00:08Z'
          and active_power_w = 2080 and level_w = 2080 and unknown_power_w = 80 and voltage_v = 229.5
          and power_factor = 0.95 and reactive_power_var = 10 and final_state -> 'Kettle' ->> 'state' = 'ON'
          and level_var = 12.5 and change_at = '2026-12-01T10:00:08Z'
     from public.device_live_status where device_id = '00000000-0000-0000-0000-0000000000c1'));
select tests.ok('apply: the event is open, on this meter and home',
  (select off_at is null and device_id = '00000000-0000-0000-0000-0000000000c1'
          and home_id = '00000000-0000-0000-0000-0000000000b1' and energy_kwh is null
     from public.appliance_events where id = '00000000-0000-0000-0000-0000000000e1'));

-- The next upload must start from the live row the database holds.
select tests.refused('apply: a stale start point is refused', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', null, %L, '[]')$q$,
  pg_temp.live('2026-12-01T10:00:16Z', 2080)));
select tests.refused('apply: a wrong start point is refused', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T09:00:00Z', %L, '[]')$q$,
  pg_temp.live('2026-12-01T10:00:16Z', 2080)));
select tests.refused('apply: the live row cannot go back in time', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T10:00:08Z', %L, '[]')$q$,
  pg_temp.live('2026-12-01T10:00:08Z', 2080)));
select tests.refused('apply: a live row needs a time', $q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T10:00:08Z', '{"active_power_w": 1}', '[]')$q$);
select tests.eq_text('apply: refusals changed nothing',
  (select last_recorded_at::text from public.device_live_status where device_id = '00000000-0000-0000-0000-0000000000c1'),
  '2026-12-01 10:00:08+00');

-- Close the kettle at 10:03; a washer event opens and closes in the same upload.
select tests.allowed('apply: close and insert in one upload', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T10:00:08Z', %L,
    '[{"op": "close", "id": "00000000-0000-0000-0000-0000000000e1", "off_at": "2026-12-01T10:03:00Z"},
      {"op": "insert", "id": "00000000-0000-0000-0000-0000000000e2", "appliance_id": "00000000-0000-0000-0000-0000000000d2",
       "on_at": "2026-12-01T10:04:00Z", "off_at": "2026-12-01T10:34:00Z", "avg_power_w": 2000}]')$q$,
  pg_temp.live('2026-12-01T10:40:00Z', 80)));
select tests.eq('apply: the kettle closed, 2000 W for 3 minutes = 0.1 kWh',
  (select energy_kwh from public.appliance_events where id = '00000000-0000-0000-0000-0000000000e1'), 0.1);
select tests.eq('apply: a closed new event stores its energy',
  (select energy_kwh from public.appliance_events where id = '00000000-0000-0000-0000-0000000000e2'), 1.0);

-- Washer moves between states: close the old state and open the next in one
-- call. The new open event is listed before the close on purpose.
select tests.allowed('apply: the washer starts heating', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T10:40:00Z', %L,
    '[{"op": "insert", "id": "00000000-0000-0000-0000-0000000000e3", "appliance_id": "00000000-0000-0000-0000-0000000000d2",
       "on_at": "2026-12-01T10:41:00Z", "avg_power_w": 2000}]')$q$,
  pg_temp.live('2026-12-01T10:41:08Z', 2080)));
select tests.allowed('apply: a state change never shows two open events', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T10:41:08Z', %L,
    '[{"op": "insert", "id": "00000000-0000-0000-0000-0000000000e4", "appliance_id": "00000000-0000-0000-0000-0000000000d2",
       "on_at": "2026-12-01T10:50:00Z", "avg_power_w": 300},
      {"op": "close", "id": "00000000-0000-0000-0000-0000000000e3", "off_at": "2026-12-01T10:50:00Z"}]')$q$,
  pg_temp.live('2026-12-01T10:50:08Z', 380)));
select tests.ok('apply: the old state closed at the change',
  (select off_at = '2026-12-01T10:50:00Z' from public.appliance_events where id = '00000000-0000-0000-0000-0000000000e3'));
select tests.eq('apply: one open washer event', pg_temp.open_count('00000000-0000-0000-0000-0000000000d2'), 1);
select tests.refused('apply: two ops for one event', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T10:50:08Z', %L,
    '[{"op": "reopen", "id": "00000000-0000-0000-0000-0000000000e2"},
      {"op": "close", "id": "00000000-0000-0000-0000-0000000000e2", "off_at": "2026-12-01T10:50:00Z"}]')$q$,
  pg_temp.live('2026-12-01T10:50:16Z', 380)));

-- Reopen: the washer's last state paused and carries on (min_off_s).
select tests.allowed('apply: close then reopen across uploads', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T10:50:08Z', %L,
    '[{"op": "close", "id": "00000000-0000-0000-0000-0000000000e4", "off_at": "2026-12-01T11:00:00Z"}]')$q$,
  pg_temp.live('2026-12-01T11:00:08Z', 80)));
select tests.allowed('apply: reopen', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T11:00:08Z', %L,
    '[{"op": "reopen", "id": "00000000-0000-0000-0000-0000000000e4"}]')$q$,
  pg_temp.live('2026-12-01T11:01:00Z', 380)));
select tests.ok('apply: the reopened event is open with no energy yet',
  (select off_at is null and energy_kwh is null from public.appliance_events where id = '00000000-0000-0000-0000-0000000000e4'));

-- Debounce: a too-short event is deleted.
select tests.allowed('apply: delete a debounced event', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T11:01:00Z', %L, '[]',
    array['00000000-0000-0000-0000-0000000000e4']::uuid[])$q$,
  pg_temp.live('2026-12-01T11:02:00Z', 80)));
select tests.eq('apply: the debounced event is gone',
  (select count(*) from public.appliance_events where id = '00000000-0000-0000-0000-0000000000e4'), 0);

-- Another meter's events are never touched.
insert into public.appliance_events (id, appliance_id, device_id, home_id, on_at, avg_power_w)
values ('00000000-0000-0000-0000-0000000000e9', '00000000-0000-0000-0000-0000000000d9',
        '00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-0000000000b2', '2026-12-01T09:00:00Z', 1500);
select tests.allowed('apply: ops on another meter''s event do nothing', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T11:02:00Z', %L,
    '[{"op": "close", "id": "00000000-0000-0000-0000-0000000000e9", "off_at": "2026-12-01T11:00:00Z"}]',
    array['00000000-0000-0000-0000-0000000000e9']::uuid[])$q$,
  pg_temp.live('2026-12-01T11:03:00Z', 80)));
select tests.ok('apply: the other meter''s event is still open',
  (select off_at is null from public.appliance_events where id = '00000000-0000-0000-0000-0000000000e9'));
select tests.refused('apply: an event for another meter''s appliance', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T11:03:00Z', %L,
    '[{"op": "insert", "id": "00000000-0000-0000-0000-0000000000ea", "appliance_id": "00000000-0000-0000-0000-0000000000d9",
       "on_at": "2026-12-01T11:03:00Z", "avg_power_w": 1500}]')$q$,
  pg_temp.live('2026-12-01T11:04:00Z', 1580)));
select tests.refused('apply: an unknown op', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T11:03:00Z', %L,
    '[{"op": "update", "id": "00000000-0000-0000-0000-0000000000e1"}]')$q$,
  pg_temp.live('2026-12-01T11:04:00Z', 80)));
select tests.refused('apply: a second open event for one appliance', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T11:03:00Z', %L,
    '[{"op": "insert", "id": "00000000-0000-0000-0000-0000000000eb", "appliance_id": "00000000-0000-0000-0000-0000000000d1",
       "on_at": "2026-12-01T11:03:00Z", "avg_power_w": 2000},
      {"op": "insert", "id": "00000000-0000-0000-0000-0000000000ec", "appliance_id": "00000000-0000-0000-0000-0000000000d1",
       "on_at": "2026-12-01T11:03:30Z", "avg_power_w": 2000}]')$q$,
  pg_temp.live('2026-12-01T11:04:00Z', 4080)));
select tests.eq('apply: a refused call writes no event',
  (select count(*) from public.appliance_events where id in ('00000000-0000-0000-0000-0000000000eb', '00000000-0000-0000-0000-0000000000ec')), 0);

-- A revoked or unknown meter.
update public.devices set revoked_at = now() where id = '00000000-0000-0000-0000-0000000000c2';
select tests.refused('apply: a revoked meter', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c2', null, %L, '[]')$q$,
  pg_temp.live('2026-12-01T11:04:00Z', 80)));
select tests.refused('apply: an unknown meter', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000cf', null, %L, '[]')$q$,
  pg_temp.live('2026-12-01T11:04:00Z', 80)));

-- Only the service role calls it.
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.refused('apply: the home owner cannot call it', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T11:03:00Z', %L, '[]')$q$,
  pg_temp.live('2026-12-01T11:05:00Z', 80)));
select tests.as_anon();
select tests.refused('apply: anonymous cannot call it', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T11:03:00Z', %L, '[]')$q$,
  pg_temp.live('2026-12-01T11:05:00Z', 80)));
select tests.as_service();
select tests.allowed('apply: the service role calls it', format($q$
  select public.apply_detection('00000000-0000-0000-0000-0000000000c1', '2026-12-01T11:03:00Z', %L, '[]')$q$,
  pg_temp.live('2026-12-01T11:05:00Z', 80)));
select tests.as_owner();

rollback;
