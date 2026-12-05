-- DB-40 the access matrix in docs/06 section 3, read and write, for user A,
-- user B, a technician with a job, a technician without one, the admin and an
-- anonymous caller. DB-41 direct device and redemption inserts.
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

-- Reads every relation in a space-separated "relation=rows" list as the current
-- role. "none" means no rows or no access at all.
create function tests.matrix(p_who text, p_spec text) returns void language plpgsql as $$
declare
  v_kv   text;
  v_rel  text;
  v_want text;
  v_got  bigint;
begin
  foreach v_kv in array regexp_split_to_array(trim(p_spec), '\s+') loop
    v_rel  := split_part(v_kv, '=', 1);
    v_want := split_part(v_kv, '=', 2);
    v_got  := tests.visible('public.' || v_rel);
    if v_want = 'none' then
      perform tests.ok(format('DB-40 %s reads nothing in %s (%s)', p_who, v_rel, v_got), v_got <= 0);
    else
      perform tests.eq(format('DB-40 %s reads %s', p_who, v_rel), v_got, v_want::numeric);
    end if;
  end loop;
end;
$$;

-- People: A and B are residents, e1 has the job at A's home, e2 has no job.
select tests.add_user('00000000-0000-0000-0000-0000000000a1');
select tests.add_user('00000000-0000-0000-0000-0000000000a2');
select tests.add_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.add_user('00000000-0000-0000-0000-0000000000e2', 'technician');
select tests.add_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');

-- One of everything for each home.
create function pg_temp.fill(p_n integer, p_area text) returns void language plpgsql as $$
declare
  v_user uuid := ('00000000-0000-0000-0000-0000000000a' || p_n)::uuid;
  v_home uuid := ('00000000-0000-0000-0000-0000000000b' || p_n)::uuid;
  v_dev  uuid := ('00000000-0000-0000-0000-0000000000c' || p_n)::uuid;
  v_app  uuid := ('00000000-0000-0000-0000-0000000000d' || p_n)::uuid;
begin
  perform tests.add_home(v_home, v_user, p_area);
  perform tests.add_device(v_dev, v_home);
  insert into public.readings (device_id, home_id, recorded_at, active_power_w)
  select v_dev, v_home, now() - k * interval '8 seconds', 300 from generate_series(1, 3) k;
  perform tests.add_hourly(v_dev, tests.cairo(current_date - 1, '10:00'), 2, 0.5);
  insert into public.device_live_status (device_id, last_recorded_at, final_state, home_id, active_power_w)
  values (v_dev, now(), '[]', v_home, 300);
  insert into public.appliances (id, device_id, name, kind) values (v_app, v_dev, 'Kettle', 'single');
  insert into public.appliance_states (appliance_id, calibration_id, state_label, active_power_w, reactive_power_var)
  values (v_app, gen_random_uuid(), 'ON', 2000, 0);
  insert into public.appliance_events (appliance_id, device_id, home_id, on_at, off_at, avg_power_w)
  values (v_app, v_dev, v_home, now() - interval '1 hour', now() - interval '50 minutes', 2000);
  insert into public.event_windows (device_id, home_id, recorded_at, active_power_w) values (v_dev, v_home, now(), 300);
  insert into public.labels (home_id, device_id, appliance_id, labelled_by, labelled_at, is_on)
  values (v_home, v_dev, v_app, v_user, now(), true);
  insert into public.ground_truth_events (device_id, appliance_id, action, client_timestamp) values (v_dev, v_app, 'ON', now());
  insert into public.flagged_readings (device_id, home_id, reason_code, raw_payload, check_day)
  values (v_dev, v_home, 'gap', '{}', current_date - 1);
  insert into public.tips (home_id, rule_id, title, suggested_action) values (v_home, 'goal_pace', 'Tip', 'Do less');
  insert into public.points (user_id, home_id, source, points) values (v_user, v_home, 'complaint', 10);
  insert into public.user_badges (user_id, badge_id) select v_user, id from public.badge_catalogue where code = 'first_steps';
  insert into public.notifications (user_id, kind, title) values (v_user, 'tip', 'Hello');
  insert into public.notification_preferences (user_id, kind, enabled) values (v_user, 'tip', true);
  insert into public.push_tokens (token, user_id, platform) values ('token-' || p_n, v_user, 'android');
  insert into public.reward_redemptions (user_id, reward_id, points_spent)
  values (v_user, '00000000-0000-0000-0000-0000000000f1', 5);
  insert into public.device_rate_limits (device_id, minute_start) values (v_dev, date_trunc('minute', now()));
  insert into public.area_alerts (distribution_area, alert_type, title, body)
  values (p_area, 'outage', 'Cut in ' || p_area, 'Repairs under way');
end;
$$;
insert into public.partner_rewards (id, partner_name, title, points_cost, is_active)
values ('00000000-0000-0000-0000-0000000000f1', 'Bookshop', 'Voucher', 5, true),
       ('00000000-0000-0000-0000-0000000000f2', 'Cafe', 'Coffee', 5, false);
select pg_temp.fill(1, 'North Cairo');
select pg_temp.fill(2, 'Canal');
insert into public.area_alerts (distribution_area, alert_type, title, body)
values ('North Cairo', 'planned_maintenance', 'Draft', 'Not approved yet');
insert into public.complaint_groups (id, distribution_area, category, window_start, window_end)
values ('00000000-0000-0000-0000-0000000000f7', 'North Cairo', 'power_outage', now() - interval '1 hour', now()),
       ('00000000-0000-0000-0000-0000000000f8', 'Canal', 'power_outage', now() - interval '1 hour', now());

-- A's complaint goes to e1; B's waits for the admin.
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
insert into public.complaints (id, home_id, raised_by, category, description)
values ('00000000-0000-0000-0000-0000000000f5', '00000000-0000-0000-0000-0000000000b1',
        '00000000-0000-0000-0000-0000000000a1', 'voltage', 'Lights dim');
select tests.as_user('00000000-0000-0000-0000-0000000000a2');
insert into public.complaints (id, home_id, raised_by, category, description)
values ('00000000-0000-0000-0000-0000000000f6', '00000000-0000-0000-0000-0000000000b2',
        '00000000-0000-0000-0000-0000000000a2', 'flickering', 'Lights flicker');
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
update public.complaints
set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e1',
    complaint_group_id = '00000000-0000-0000-0000-0000000000f7'
where id = '00000000-0000-0000-0000-0000000000f5';
update public.area_alerts set status = 'approved' where title like 'Cut in %';
select tests.as_owner();

-- Counts the triggers and the seed decide, read as the owner.
select (select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-0000000000a1') as notes_a,
       (select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-0000000000a2') as notes_b,
       (select count(*) from public.notifications where user_id = '00000000-0000-0000-0000-0000000000e1') as notes_e1,
       (select count(*) from public.badge_catalogue) as badges,
       (select count(*) from public.levels) as levels,
       (select count(*) from public.tariff_brackets) as tariff,
       (select count(*) from public.audit_log) as audit \gset
select tests.ok('DB-40 the job reached e1', :notes_e1 >= 1);
select tests.ok('DB-40 A was told about the approved alert in North Cairo',
  exists (select 1 from public.notifications where user_id = '00000000-0000-0000-0000-0000000000a1' and kind = 'area_alert'));

-- ---------------------------------------------------------------------------
-- DB-40 reads.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.matrix('user A',
  'homes=1 devices=1 push_tokens=1 notification_preferences=1 readings=3 appliance_events=1 event_windows=1
   device_live_status=1 hourly_summaries=2 appliances=1 appliance_states=1 labels=1 ground_truth_events=1
   flagged_readings=1 complaints=1 complaint_groups=0 tips=1 points=1 user_badges=1 user_gamification=1
   partner_rewards=1 reward_redemptions=1 area_alerts=1 news_feeds=0 news_items=0 audit_log=0 device_rate_limits=0
   admin_homes_overview=0 admin_flagged_summary=0 admin_device_status=0'
  || ' notifications=' || :notes_a || ' badge_catalogue=' || :badges || ' levels=' || :levels || ' tariff_brackets=' || :tariff);

select tests.as_user('00000000-0000-0000-0000-0000000000a2');
select tests.matrix('user B',
  'homes=1 devices=1 push_tokens=1 notification_preferences=1 readings=3 appliance_events=1 event_windows=1
   device_live_status=1 hourly_summaries=2 appliances=1 appliance_states=1 labels=1 ground_truth_events=1
   flagged_readings=1 complaints=1 complaint_groups=0 tips=1 points=1 user_badges=1 user_gamification=1
   partner_rewards=1 reward_redemptions=1 area_alerts=1 news_feeds=0 news_items=0 audit_log=0 device_rate_limits=0
   admin_homes_overview=0 admin_flagged_summary=0 admin_device_status=0'
  || ' notifications=' || :notes_b || ' badge_catalogue=' || :badges || ' levels=' || :levels || ' tariff_brackets=' || :tariff);
select tests.ok('DB-40 user B sees only their own home',
  (select bool_and(owner_id = '00000000-0000-0000-0000-0000000000a2') from public.homes));
select tests.ok('DB-40 user B sees only the Canal alert',
  (select bool_and(distribution_area = 'Canal') from public.area_alerts));

select tests.as_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.matrix('technician with the job',
  'homes=1 devices=1 device_live_status=1 complaints=1 complaint_groups=1
   push_tokens=0 notification_preferences=0 readings=0 appliance_events=0 event_windows=0 hourly_summaries=0
   appliances=0 appliance_states=0 labels=0 ground_truth_events=0 flagged_readings=0 tips=0 points=0
   user_badges=0 user_gamification=0 partner_rewards=1 reward_redemptions=0 area_alerts=0 news_feeds=0
   news_items=0 audit_log=0 device_rate_limits=0 admin_homes_overview=0 admin_flagged_summary=0 admin_device_status=0'
  || ' notifications=' || :notes_e1 || ' badge_catalogue=' || :badges || ' levels=' || :levels || ' tariff_brackets=' || :tariff);
select tests.ok('DB-40 the technician sees the job''s home, not the address',
  (select bool_and(id = '00000000-0000-0000-0000-0000000000b1') from public.homes));

select tests.as_user('00000000-0000-0000-0000-0000000000e2', 'technician');
select tests.matrix('technician without a job',
  'homes=0 devices=0 device_live_status=0 complaints=0 complaint_groups=0 notifications=0
   push_tokens=0 notification_preferences=0 readings=0 appliance_events=0 event_windows=0 hourly_summaries=0
   appliances=0 appliance_states=0 labels=0 ground_truth_events=0 flagged_readings=0 tips=0 points=0
   user_badges=0 user_gamification=0 partner_rewards=1 reward_redemptions=0 area_alerts=0 news_feeds=0
   news_items=0 audit_log=0 device_rate_limits=0 admin_homes_overview=0 admin_flagged_summary=0 admin_device_status=0'
  || ' badge_catalogue=' || :badges || ' levels=' || :levels || ' tariff_brackets=' || :tariff);

select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.matrix('admin',
  'homes=0 admin_homes_overview=2 devices=2 device_live_status=0 admin_device_status=2 hourly_summaries=4
   readings=0 appliance_events=0 event_windows=0 appliances=0 appliance_states=0 labels=0 ground_truth_events=0
   flagged_readings=0 admin_flagged_summary=2 complaints=2 complaint_groups=2 tips=0 points=0 user_badges=0
   user_gamification=0 partner_rewards=2 reward_redemptions=2 area_alerts=3 notifications=0 push_tokens=0
   notification_preferences=0 news_feeds=0 news_items=0 device_rate_limits=0'
  || ' badge_catalogue=' || :badges || ' levels=' || :levels || ' tariff_brackets=' || :tariff || ' audit_log=' || :audit);
select tests.ok('DB-40 the admin overview has no address column',
  not exists (select 1 from information_schema.columns
              where table_schema = 'public' and table_name = 'admin_homes_overview' and column_name = 'address_line'));

select tests.as_anon();
select tests.matrix('anonymous',
  'homes=none devices=none push_tokens=none notification_preferences=none readings=none appliance_events=none
   event_windows=none device_live_status=none hourly_summaries=none appliances=none appliance_states=none
   labels=none ground_truth_events=none flagged_readings=none complaints=none complaint_groups=none tips=none
   points=none user_badges=none user_gamification=none badge_catalogue=none levels=none partner_rewards=none
   reward_redemptions=none area_alerts=none notifications=none news_feeds=none news_items=none tariff_brackets=none
   audit_log=none device_rate_limits=none admin_homes_overview=none admin_flagged_summary=none
   admin_device_status=none v_cycle_projection=none v_next7_forecast=none v_monthly_report=none v_leaderboard=none');
select tests.as_owner();

-- ---------------------------------------------------------------------------
-- DB-40 and DB-41 writes: user A.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.allowed('DB-40 A adds a home',
  $q$insert into public.homes (id, owner_id, name) values
     ('00000000-0000-0000-0000-0000000000b9', '00000000-0000-0000-0000-0000000000a1', 'Flat 2')$q$);
select tests.refused('DB-40 A adds a home for B',
  $q$insert into public.homes (owner_id, name) values ('00000000-0000-0000-0000-0000000000a2', 'Planted')$q$);
select tests.allowed('DB-40 A renames their home',
  $q$update public.homes set name = 'Home' where id = '00000000-0000-0000-0000-0000000000b1'$q$);
select tests.refused('DB-40 A gives their home to B',
  $q$update public.homes set owner_id = '00000000-0000-0000-0000-0000000000a2' where id = '00000000-0000-0000-0000-0000000000b9'$q$);
select tests.denied('DB-40 A renames B''s home',
  $q$update public.homes set name = 'Mine' where id = '00000000-0000-0000-0000-0000000000b2'$q$);
select tests.denied('DB-40 A deletes B''s home', $q$delete from public.homes where id = '00000000-0000-0000-0000-0000000000b2'$q$);
select tests.allowed('DB-40 A deletes their spare home', $q$delete from public.homes where id = '00000000-0000-0000-0000-0000000000b9'$q$);

select tests.refused('DB-41 A inserts a device row',
  $q$insert into public.devices (home_id, device_token) values ('00000000-0000-0000-0000-0000000000b1', repeat('a', 64))$q$);
select tests.denied('DB-40 A edits their device',
  $q$update public.devices set revoked_at = now() where home_id = '00000000-0000-0000-0000-0000000000b1'$q$);
select tests.denied('DB-40 A deletes their device',
  $q$delete from public.devices where home_id = '00000000-0000-0000-0000-0000000000b1'$q$);
select tests.refused('DB-41 A inserts a redemption',
  $q$insert into public.reward_redemptions (user_id, reward_id, points_spent)
     values ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000f1', 1)$q$);

select tests.refused('DB-40 A writes a reading',
  $q$insert into public.readings (device_id, home_id, recorded_at, active_power_w)
     values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1', now(), 1)$q$);
select tests.denied('DB-40 A edits a reading', $q$update public.readings set active_power_w = 1$q$);
select tests.denied('DB-40 A deletes readings', $q$delete from public.readings$q$);
select tests.refused('DB-40 A writes an hourly total',
  $q$insert into public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
     values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1', date_trunc('hour', now()), 0)$q$);
select tests.denied('DB-40 A edits an hourly total', $q$update public.hourly_summaries set energy_kwh = 0$q$);
select tests.denied('DB-40 A edits the live status', $q$update public.device_live_status set active_power_w = 0$q$);
select tests.refused('DB-40 A writes an event window',
  $q$insert into public.event_windows (device_id, home_id, recorded_at, active_power_w)
     values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1', now(), 1)$q$);
select tests.refused('DB-40 A writes an appliance event',
  $q$insert into public.appliance_events (appliance_id, device_id, home_id, on_at, avg_power_w)
     values ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000c1',
             '00000000-0000-0000-0000-0000000000b1', now(), 1)$q$);
select tests.refused('DB-40 A adds an appliance directly',
  $q$insert into public.appliances (device_id, name, kind) values ('00000000-0000-0000-0000-0000000000c1', 'Fan', 'single')$q$);
select tests.denied('DB-40 A edits an appliance directly', $q$update public.appliances set name = 'Fan'$q$);
select tests.denied('DB-40 A edits a saved signature', $q$update public.appliance_states set active_power_w = 1$q$);
select tests.refused('DB-40 A writes a flag',
  $q$insert into public.flagged_readings (home_id, reason_code, raw_payload)
     values ('00000000-0000-0000-0000-0000000000b1', 'gap', '{}')$q$);
select tests.denied('DB-40 A clears their flags', $q$update public.flagged_readings set is_resolved = true$q$);
select tests.refused('DB-40 A writes a rate limit row',
  $q$insert into public.device_rate_limits (device_id, minute_start) values ('00000000-0000-0000-0000-0000000000c1', now())$q$);

select tests.allowed('DB-40 A labels their appliance',
  $q$insert into public.labels (home_id, device_id, appliance_id, labelled_by, labelled_at, is_on)
     values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000c1',
             '00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000a1', now(), false)$q$);
select tests.refused('DB-40 A labels B''s appliance',
  $q$insert into public.labels (home_id, device_id, appliance_id, labelled_by, labelled_at, is_on)
     values ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000c2',
             '00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000a1', now(), false)$q$);
select tests.refused('DB-40 A labels in B''s name',
  $q$insert into public.labels (home_id, device_id, appliance_id, labelled_by, labelled_at, is_on)
     values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000c1',
             '00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000a2', now(), false)$q$);
select tests.allowed('DB-40 A logs a ground-truth switch',
  $q$insert into public.ground_truth_events (device_id, appliance_id, action, client_timestamp)
     values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000d1', 'OFF', now())$q$);
select tests.refused('DB-40 A logs on B''s meter',
  $q$insert into public.ground_truth_events (device_id, appliance_id, action, client_timestamp)
     values ('00000000-0000-0000-0000-0000000000c2', '00000000-0000-0000-0000-0000000000d2', 'OFF', now())$q$);
select tests.denied('DB-40 A deletes B''s labels', $q$delete from public.labels where home_id = '00000000-0000-0000-0000-0000000000b2'$q$);

select tests.allowed('DB-40 A raises a complaint',
  $q$insert into public.complaints (home_id, raised_by, category, description)
     values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'billing', 'Bill too high')$q$);
select tests.refused('DB-40 A raises a complaint on B''s home',
  $q$insert into public.complaints (home_id, raised_by, category, description)
     values ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a1', 'billing', 'Not mine')$q$);
select tests.refused('DB-40 A raises a complaint in B''s name',
  $q$insert into public.complaints (home_id, raised_by, category, description)
     values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a2', 'billing', 'Not me')$q$);
select tests.denied('DB-40 A edits their complaint', $q$update public.complaints set description = 'Edited'$q$);
select tests.denied('DB-40 A closes their complaint', $q$update public.complaints set status = 'fixed'$q$);
select tests.denied('DB-40 A deletes their complaint', $q$delete from public.complaints$q$);
select tests.refused('DB-40 A opens a complaint group',
  $q$insert into public.complaint_groups (distribution_area, category, window_start, window_end)
     values ('North Cairo', 'voltage', now(), now())$q$);

select tests.refused('DB-40 A writes a tip', $q$insert into public.tips (home_id, rule_id, title, suggested_action)
  values ('00000000-0000-0000-0000-0000000000b1', 'goal_pace', 'Mine', 'x')$q$);
select tests.refused('DB-40 A marks a tip done directly', $q$update public.tips set acted_on = true$q$);
select tests.refused('DB-40 A writes points',
  $q$insert into public.points (user_id, source, points) values ('00000000-0000-0000-0000-0000000000a1', 'complaint', 999)$q$);
select tests.refused('DB-40 A awards a badge',
  $q$insert into public.user_badges (user_id, badge_id)
     select '00000000-0000-0000-0000-0000000000a1', id from public.badge_catalogue where code = 'tip_master'$q$);
select tests.refused('DB-40 A sets their level', $q$update public.user_gamification set level_id = null$q$);
select tests.refused('DB-40 A adds a badge to the catalogue',
  $q$insert into public.badge_catalogue (code, name, points) values ('mine', 'Mine', 1)$q$);
select tests.denied('DB-40 A edits a level', $q$update public.levels set min_points = 0$q$);
select tests.refused('DB-40 A adds a reward', $q$insert into public.partner_rewards (partner_name, title, points_cost) values ('Me', 'Free', 1)$q$);
select tests.denied('DB-40 A edits a reward', $q$update public.partner_rewards set points_cost = 1$q$);
select tests.denied('DB-40 A edits the tariff', $q$update public.tariff_brackets set rate_pt_per_kwh = 1$q$);
select tests.refused('DB-40 A drafts an area alert',
  $q$insert into public.area_alerts (distribution_area, alert_type, title, body)
     values ('North Cairo', 'outage', 'Fake', 'Fake')$q$);
select tests.refused('DB-40 A sends an approved area alert',
  $q$insert into public.area_alerts (distribution_area, alert_type, title, body, status)
     values ('North Cairo', 'outage', 'Fake', 'Fake', 'approved')$q$);
select tests.refused('DB-40 A writes the audit log',
  $q$insert into public.audit_log (actor_role, action, target_table) values ('user', 'x', 'homes')$q$);

select tests.allowed('DB-40 A marks a notification read',
  $q$update public.notifications set read_at = now() where kind = 'tip' and title = 'Hello'$q$);
select tests.refused('DB-40 A rewrites a notification', $q$update public.notifications set title = 'Edited'$q$);
select tests.refused('DB-40 A writes a notification',
  $q$insert into public.notifications (user_id, kind, title) values ('00000000-0000-0000-0000-0000000000a1', 'tip', 'x')$q$);
select tests.refused('DB-40 A deletes a notification', $q$delete from public.notifications$q$);
select tests.allowed('DB-40 A switches a notification type off',
  $q$insert into public.notification_preferences (user_id, kind, enabled) values ('00000000-0000-0000-0000-0000000000a1', 'badge', false)$q$);
select tests.refused('DB-40 A switches B''s notifications off',
  $q$insert into public.notification_preferences (user_id, kind, enabled) values ('00000000-0000-0000-0000-0000000000a2', 'badge', false)$q$);

-- Views run as their owner, past row-level security, and a single-table view
-- is writable in Postgres: writes through views must be closed.
select tests.refused('DB-40 A plants a home for B through the admin view',
  $q$insert into public.admin_homes_overview (owner_id, name) values ('00000000-0000-0000-0000-0000000000a2', 'Planted')$q$);
select tests.refused('DB-40 A edits through the admin view', $q$update public.admin_homes_overview set name = 'x'$q$);
select tests.refused('DB-40 A deletes through the admin view', $q$delete from public.admin_homes_overview$q$);
-- TRUNCATE skips row-level security.
select tests.refused('DB-40 A truncates readings', $q$truncate public.readings$q$);
select tests.refused('DB-40 A truncates homes', $q$truncate public.homes cascade$q$);
select tests.as_owner();
select tests.eq('DB-40 no home was planted', (select count(*) from public.homes where name = 'Planted'), 0);
select tests.eq('DB-40 the readings are still there', (select count(*) from public.readings), 6);

-- ---------------------------------------------------------------------------
-- Writes: technicians.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.allowed('DB-40 the technician adds a note to the job',
  $q$update public.complaints set technician_note = 'Loose neutral' where id = '00000000-0000-0000-0000-0000000000f5'$q$);
select tests.denied('DB-40 the technician touches another complaint',
  $q$update public.complaints set technician_note = 'x' where id = '00000000-0000-0000-0000-0000000000f6'$q$);
select tests.denied('DB-40 the technician edits the job''s home',
  $q$update public.homes set name = 'x' where id = '00000000-0000-0000-0000-0000000000b1'$q$);
select tests.refused('DB-41 the technician inserts a device row',
  $q$insert into public.devices (home_id, device_token) values ('00000000-0000-0000-0000-0000000000b1', repeat('b', 64))$q$);
select tests.denied('DB-40 the technician edits the group', $q$update public.complaint_groups set note = 'x'$q$);
select tests.refused('DB-40 the technician writes an area alert',
  $q$insert into public.area_alerts (distribution_area, alert_type, title, body) values ('Canal', 'outage', 'x', 'x')$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000e2', 'technician');
select tests.denied('DB-40 a technician without the job adds a note',
  $q$update public.complaints set technician_note = 'x' where id = '00000000-0000-0000-0000-0000000000f5'$q$);

-- ---------------------------------------------------------------------------
-- Writes: the admin.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.denied('DB-40 the admin edits a home directly', $q$update public.homes set name = 'x'$q$);
select tests.refused('DB-40 the admin edits a home through the view', $q$update public.admin_homes_overview set name = 'x'$q$);
select tests.refused('DB-40 the admin deletes homes through the view', $q$delete from public.admin_homes_overview$q$);
select tests.refused('DB-40 the admin plants a home through the view',
  $q$insert into public.admin_homes_overview (owner_id, name) values ('00000000-0000-0000-0000-0000000000a1', 'Planted')$q$);
select tests.denied('DB-40 the admin edits a device', $q$update public.devices set revoked_at = now()$q$);
select tests.refused('DB-41 the admin inserts a device row',
  $q$insert into public.devices (home_id, device_token) values ('00000000-0000-0000-0000-0000000000b1', repeat('c', 64))$q$);
select tests.denied('DB-40 the admin edits readings', $q$update public.readings set active_power_w = 0$q$);
select tests.denied('DB-40 the admin edits hourly totals', $q$update public.hourly_summaries set energy_kwh = 0$q$);
select tests.allowed('DB-40 the admin assigns B''s complaint',
  $q$update public.complaints set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e2'
     where id = '00000000-0000-0000-0000-0000000000f6'$q$);
select tests.allowed('DB-40 the admin edits a complaint group', $q$update public.complaint_groups set note = 'Feeder 4'$q$, 2);
select tests.allowed('DB-40 the admin writes an area alert',
  $q$insert into public.area_alerts (distribution_area, alert_type, title, body) values ('Canal', 'outage', 'x', 'x')$q$);
select tests.allowed('DB-40 the admin adds a reward',
  $q$insert into public.partner_rewards (partner_name, title, points_cost) values ('Grocer', 'Bag', 30)$q$);
select tests.allowed('DB-40 the admin edits a level', $q$update public.levels set name = name where level_number = 1$q$);
select tests.allowed('DB-40 the admin edits a badge', $q$update public.badge_catalogue set points = points where code = 'goal_met'$q$);
select tests.refused('DB-40 the admin writes the audit log',
  $q$insert into public.audit_log (actor_role, action, target_table) values ('app_admin', 'x', 'homes')$q$);
select tests.refused('DB-40 the admin deletes the audit log', $q$delete from public.audit_log$q$);
select tests.refused('DB-40 the admin writes points',
  $q$insert into public.points (user_id, source, points) values ('00000000-0000-0000-0000-0000000000a1', 'complaint', 999)$q$);
select tests.denied('DB-40 the admin reads or edits tips', $q$update public.tips set title = 'x'$q$);
select tests.refused('DB-40 the admin truncates the audit log', $q$truncate public.audit_log$q$);
select tests.as_owner();
select tests.ok('DB-40 the audit log is intact', (select count(*) from public.audit_log) >= :audit);

-- ---------------------------------------------------------------------------
-- Writes: anonymous.
-- ---------------------------------------------------------------------------
select tests.as_anon();
select tests.refused('DB-40 anonymous adds a home',
  $q$insert into public.homes (owner_id, name) values ('00000000-0000-0000-0000-0000000000a1', 'x')$q$);
select tests.refused('DB-40 anonymous raises a complaint',
  $q$insert into public.complaints (home_id, raised_by, category, description)
     values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'billing', 'x')$q$);
select tests.refused('DB-40 anonymous writes a reading',
  $q$insert into public.readings (device_id, home_id, recorded_at, active_power_w)
     values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000b1', now(), 1)$q$);
select tests.refused('DB-40 anonymous drafts an area alert',
  $q$insert into public.area_alerts (distribution_area, alert_type, title, body)
     values ('North Cairo', 'outage', 'x', 'x')$q$);
select tests.refused('DB-41 anonymous inserts a device row',
  $q$insert into public.devices (home_id, device_token) values ('00000000-0000-0000-0000-0000000000b1', repeat('d', 64))$q$);
select tests.refused('DB-40 anonymous plants a home through the admin view',
  $q$insert into public.admin_homes_overview (owner_id, name) values ('00000000-0000-0000-0000-0000000000a1', 'x')$q$);
select tests.refused('DB-40 anonymous truncates readings', $q$truncate public.readings$q$);
select tests.as_owner();

rollback;
