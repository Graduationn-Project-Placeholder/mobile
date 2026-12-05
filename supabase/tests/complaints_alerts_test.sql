-- DB-26 to DB-29 and DB-31: complaint moves, points, installation jobs and
-- area alerts. (DB-30, the photo cap, is complaint_photo_cap_test.sql.)
-- Run by supabase/tests/run.sh. One transaction, rolled back at the end.

begin;

-- People: two home owners in North Cairo (one with two homes there), one in
-- Alexandria, two technicians, one admin.
select tests.add_user('00000000-0000-0000-0000-0000000000a1');                -- owner, North Cairo
select tests.add_user('00000000-0000-0000-0000-0000000000a2');                -- owner, North Cairo
select tests.add_user('00000000-0000-0000-0000-0000000000a3');                -- owner, Alexandria
select tests.add_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.add_user('00000000-0000-0000-0000-0000000000e2', 'technician');
select tests.add_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.add_home('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'North Cairo');
select tests.add_home('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a2', 'North Cairo');
select tests.add_home('00000000-0000-0000-0000-0000000000b4', '00000000-0000-0000-0000-0000000000a2', 'North Cairo');
select tests.add_home('00000000-0000-0000-0000-0000000000b3', '00000000-0000-0000-0000-0000000000a3', 'Alexandria');

create function pg_temp.raise_complaint(p_id uuid, p_category text) returns void language plpgsql as $$
begin
  perform tests.as_user('00000000-0000-0000-0000-0000000000a1');
  execute format($q$insert into public.complaints (id, home_id, raised_by, category, description)
                    values (%L, '00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', %L, 'Test complaint')$q$,
                 p_id, p_category);
  perform tests.as_owner();
end;
$$;
create function pg_temp.status(p_id uuid) returns text language sql as $$
  select status::text from public.complaints where id = p_id $$;
create function pg_temp.notes(p_user uuid, p_kind text) returns bigint language sql as $$
  select count(*) from public.notifications where user_id = p_user and kind = p_kind $$;
create function pg_temp.complaint_points(p_user uuid) returns bigint language sql as $$
  select coalesce(sum(points), 0) from public.points where user_id = p_user and source = 'complaint' $$;

-- ---------------------------------------------------------------------------
-- DB-26: every legal move.
-- ---------------------------------------------------------------------------
-- A user raises a complaint; whatever status they send, it starts submitted.
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.allowed('DB-26 user raises a complaint',
  $q$insert into public.complaints (id, home_id, raised_by, category, description, status, points_awarded, assigned_to)
     values ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000b1',
             '00000000-0000-0000-0000-0000000000a1', 'voltage', 'Lights dim at night', 'fixed', 500,
             '00000000-0000-0000-0000-0000000000e1')$q$);
select tests.as_owner();
select tests.ok('DB-26 a new complaint is submitted, unassigned, with no points',
  (select status = 'submitted' and assigned_to is null and points_awarded = 0
     from public.complaints where id = '00000000-0000-0000-0000-0000000000f1'));

-- submitted -> in progress: the admin confirms and assigns.
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.allowed('DB-26 admin confirms and assigns',
  $q$update public.complaints set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e1'
     where id = '00000000-0000-0000-0000-0000000000f1'$q$);
select tests.as_owner();
select tests.ok('DB-26 confirmation recorded',
  (select confirmed_by = '00000000-0000-0000-0000-0000000000ad' and confirmed_at is not null
     from public.complaints where id = '00000000-0000-0000-0000-0000000000f1'));
select tests.eq('DB-26 the technician is told about the job',
  pg_temp.notes('00000000-0000-0000-0000-0000000000e1', 'job_assigned'), 1);
select tests.eq('DB-26 the user is told about the move',
  pg_temp.notes('00000000-0000-0000-0000-0000000000a1', 'complaint_status'), 1);
select tests.eq('DB-26 the move is audited',
  (select count(*) from public.audit_log
    where target_id = '00000000-0000-0000-0000-0000000000f1' and action = 'complaint_in_progress'
      and actor_id = '00000000-0000-0000-0000-0000000000ad'), 1);

-- in progress -> fixed: the assigned technician closes it with a note.
select tests.as_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.allowed('DB-26 technician fixes the assigned job',
  $q$update public.complaints set status = 'fixed', technician_note = 'Loose neutral tightened'
     where id = '00000000-0000-0000-0000-0000000000f1'$q$);
select tests.as_owner();
select tests.ok('DB-26 fixed with the note and 50 points',
  (select status = 'fixed' and technician_note = 'Loose neutral tightened' and points_awarded = 50
     from public.complaints where id = '00000000-0000-0000-0000-0000000000f1'));
select tests.eq('DB-26 the user earned 50 points', pg_temp.complaint_points('00000000-0000-0000-0000-0000000000a1'), 50);
select tests.eq('DB-26 the user is told again', pg_temp.notes('00000000-0000-0000-0000-0000000000a1', 'complaint_status'), 2);
select tests.eq('DB-26 the fix is audited',
  (select count(*) from public.audit_log
    where target_id = '00000000-0000-0000-0000-0000000000f1' and action = 'complaint_fixed'), 1);

-- in progress -> rejected, by the technician and by the admin.
select pg_temp.raise_complaint('00000000-0000-0000-0000-0000000000f2', 'billing');
select pg_temp.raise_complaint('00000000-0000-0000-0000-0000000000f3', 'flickering');
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.allowed('DB-26 admin assigns two more',
  $q$update public.complaints set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e1'
     where id in ('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-0000000000f3')$q$, 2);
select tests.allowed('DB-26 admin rejects one in progress',
  $q$update public.complaints set status = 'rejected' where id = '00000000-0000-0000-0000-0000000000f2'$q$);
-- Reassigning an open job is not a move; the new technician is told.
select tests.allowed('DB-26 admin reassigns an open job',
  $q$update public.complaints set assigned_to = '00000000-0000-0000-0000-0000000000e2'
     where id = '00000000-0000-0000-0000-0000000000f3'$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000e2', 'technician');
select tests.allowed('DB-26 technician rejects one in progress',
  $q$update public.complaints set status = 'rejected', technician_note = 'Not a grid fault'
     where id = '00000000-0000-0000-0000-0000000000f3'$q$);
select tests.as_owner();
select tests.ok('DB-26 both rejected, no points',
  pg_temp.status('00000000-0000-0000-0000-0000000000f2') = 'rejected'
  and pg_temp.status('00000000-0000-0000-0000-0000000000f3') = 'rejected'
  and pg_temp.complaint_points('00000000-0000-0000-0000-0000000000a1') = 50);
select tests.eq('DB-26 the second technician is told about the reassigned job',
  pg_temp.notes('00000000-0000-0000-0000-0000000000e2', 'job_assigned'), 1);
select tests.eq('DB-26 a reassignment is not audited as a move',
  (select count(*) from public.audit_log where target_id = '00000000-0000-0000-0000-0000000000f3'), 2);

-- A user who switched complaint updates off is not told; the move still happens.
insert into public.notification_preferences (user_id, kind, enabled)
values ('00000000-0000-0000-0000-0000000000a1', 'complaint_status', false),
       ('00000000-0000-0000-0000-0000000000e1', 'job_assigned', false);
select pg_temp.raise_complaint('00000000-0000-0000-0000-0000000000f4', 'power_outage');
create temp table pref_before as
select pg_temp.notes('00000000-0000-0000-0000-0000000000a1', 'complaint_status') as user_notes,
       pg_temp.notes('00000000-0000-0000-0000-0000000000e1', 'job_assigned') as tech_notes;
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.allowed('DB-26 admin assigns with preferences off',
  $q$update public.complaints set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e1'
     where id = '00000000-0000-0000-0000-0000000000f4'$q$);
select tests.as_owner();
select tests.eq('DB-26 preferences off: user not told',
  pg_temp.notes('00000000-0000-0000-0000-0000000000a1', 'complaint_status'), (select user_notes from pref_before));
select tests.eq('DB-26 preferences off: technician not told',
  pg_temp.notes('00000000-0000-0000-0000-0000000000e1', 'job_assigned'), (select tech_notes from pref_before));
delete from public.notification_preferences;

-- ---------------------------------------------------------------------------
-- DB-27: every illegal move.
-- ---------------------------------------------------------------------------
-- f1 is fixed, f2 rejected, f4 in progress (technician e1); f5 is submitted.
select pg_temp.raise_complaint('00000000-0000-0000-0000-0000000000f5', 'damaged_meter');

select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.refused('DB-27 leave fixed (admin, to in progress)',
  $q$update public.complaints set status = 'in_progress' where id = '00000000-0000-0000-0000-0000000000f1'$q$);
select tests.refused('DB-27 leave fixed (admin, to rejected)',
  $q$update public.complaints set status = 'rejected' where id = '00000000-0000-0000-0000-0000000000f1'$q$);
select tests.refused('DB-27 edit a fixed complaint (admin, note only)',
  $q$update public.complaints set technician_note = 'changed' where id = '00000000-0000-0000-0000-0000000000f1'$q$);
select tests.refused('DB-27 skip in progress (submitted to fixed)',
  $q$update public.complaints set status = 'fixed' where id = '00000000-0000-0000-0000-0000000000f5'$q$);
select tests.refused('DB-27 skip in progress (submitted to rejected)',
  $q$update public.complaints set status = 'rejected' where id = '00000000-0000-0000-0000-0000000000f5'$q$);
select tests.refused('DB-27 back to submitted',
  $q$update public.complaints set status = 'submitted' where id = '00000000-0000-0000-0000-0000000000f4'$q$);
select tests.refused('DB-27 reopen a rejected complaint',
  $q$update public.complaints set status = 'in_progress' where id = '00000000-0000-0000-0000-0000000000f2'$q$);
select tests.refused('DB-27 change who raised it',
  $q$update public.complaints set raised_by = '00000000-0000-0000-0000-0000000000a2' where id = '00000000-0000-0000-0000-0000000000f4'$q$);
select tests.refused('DB-27 move it to another home',
  $q$update public.complaints set home_id = '00000000-0000-0000-0000-0000000000b2' where id = '00000000-0000-0000-0000-0000000000f4'$q$);

select tests.as_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.refused('DB-27 technician reassigns',
  $q$update public.complaints set assigned_to = '00000000-0000-0000-0000-0000000000e2' where id = '00000000-0000-0000-0000-0000000000f4'$q$);
select tests.refused('DB-27 technician sets points',
  $q$update public.complaints set points_awarded = 500 where id = '00000000-0000-0000-0000-0000000000f4'$q$);
select tests.refused('DB-27 technician edits the description',
  $q$update public.complaints set description = 'Something else' where id = '00000000-0000-0000-0000-0000000000f4'$q$);
select tests.refused('DB-27 technician changes the category',
  $q$update public.complaints set category = 'billing' where id = '00000000-0000-0000-0000-0000000000f4'$q$);
select tests.denied('DB-27 technician confirms a submitted complaint',
  $q$update public.complaints set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e1'
     where id = '00000000-0000-0000-0000-0000000000f5'$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000e2', 'technician');
select tests.denied('DB-27 technician closes a job not assigned to them',
  $q$update public.complaints set status = 'fixed' where id = '00000000-0000-0000-0000-0000000000f4'$q$);

select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.denied('DB-27 user changes the status of their own complaint',
  $q$update public.complaints set status = 'in_progress' where id = '00000000-0000-0000-0000-0000000000f5'$q$);
select tests.denied('DB-27 user deletes their complaint',
  $q$delete from public.complaints where id = '00000000-0000-0000-0000-0000000000f5'$q$);
select tests.refused('DB-27 user raises a complaint for another home',
  $q$insert into public.complaints (home_id, raised_by, category, description)
     values ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a1', 'voltage', 'Not mine')$q$);
select tests.refused('DB-27 user raises a complaint in another name',
  $q$insert into public.complaints (home_id, raised_by, category, description)
     values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a2', 'voltage', 'Not me')$q$);
select tests.as_owner();
select tests.ok('DB-27 nothing moved',
  pg_temp.status('00000000-0000-0000-0000-0000000000f1') = 'fixed'
  and pg_temp.status('00000000-0000-0000-0000-0000000000f2') = 'rejected'
  and pg_temp.status('00000000-0000-0000-0000-0000000000f4') = 'in_progress'
  and pg_temp.status('00000000-0000-0000-0000-0000000000f5') = 'submitted');
select tests.eq('DB-27 f4 still with technician e1',
  (select count(*) from public.complaints
    where id = '00000000-0000-0000-0000-0000000000f4' and assigned_to = '00000000-0000-0000-0000-0000000000e1'), 1);

-- ---------------------------------------------------------------------------
-- DB-28: the fix pays 50 points once, however often the trigger runs.
-- ---------------------------------------------------------------------------
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.refused('DB-28 fixed again by the admin',
  $q$update public.complaints set status = 'fixed' where id = '00000000-0000-0000-0000-0000000000f1'$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.denied('DB-28 fixed again by the technician',
  $q$update public.complaints set status = 'fixed' where id = '00000000-0000-0000-0000-0000000000f1'$q$);
select tests.as_owner();
-- The same award row inserted again is ignored.
insert into public.points (user_id, home_id, source, complaint_id, points, idempotency_key)
values ('00000000-0000-0000-0000-0000000000a1', '00000000-0000-0000-0000-0000000000b1', 'complaint',
        '00000000-0000-0000-0000-0000000000f1', 50, 'complaint:00000000-0000-0000-0000-0000000000f1')
on conflict do nothing;
select tests.eq('DB-28 50 points once', pg_temp.complaint_points('00000000-0000-0000-0000-0000000000a1'), 50);
select tests.eq('DB-28 one points row', (select count(*) from public.points where complaint_id = '00000000-0000-0000-0000-0000000000f1'), 1);

-- ---------------------------------------------------------------------------
-- DB-29: a meter installation request pays no points.
-- ---------------------------------------------------------------------------
select pg_temp.raise_complaint('00000000-0000-0000-0000-0000000000f6', 'meter_installation');
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.allowed('DB-29 admin assigns the installation',
  $q$update public.complaints set status = 'in_progress', assigned_to = '00000000-0000-0000-0000-0000000000e2'
     where id = '00000000-0000-0000-0000-0000000000f6'$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000e2', 'technician');
select tests.allowed('DB-29 technician completes the installation',
  $q$update public.complaints set status = 'fixed', technician_note = 'Meter fitted and paired'
     where id = '00000000-0000-0000-0000-0000000000f6'$q$);
select tests.as_owner();
select tests.ok('DB-29 installation fixed with 0 points',
  (select status = 'fixed' and points_awarded = 0 from public.complaints where id = '00000000-0000-0000-0000-0000000000f6'));
select tests.eq('DB-29 no points row for the installation',
  (select count(*) from public.points where complaint_id = '00000000-0000-0000-0000-0000000000f6'), 0);
select tests.eq('DB-29 the user still has only the 50 points', pg_temp.complaint_points('00000000-0000-0000-0000-0000000000a1'), 50);

-- ---------------------------------------------------------------------------
-- DB-31: an approved area alert reaches each owner in the area once.
-- ---------------------------------------------------------------------------
-- a2 switched area alerts off; they arrive anyway.
insert into public.notification_preferences (user_id, kind, enabled)
values ('00000000-0000-0000-0000-0000000000a2', 'area_alert', false);

select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.allowed('DB-31 admin drafts an alert',
  $q$insert into public.area_alerts (id, distribution_area, alert_type, title, body)
     values ('00000000-0000-0000-0000-0000000000c1', 'North Cairo', 'planned_maintenance',
             'Maintenance on Saturday', 'Power off 09:00 to 11:00.')$q$);
select tests.as_owner();
select tests.eq('DB-31 a draft notifies nobody', (select count(*) from public.notifications where kind = 'area_alert'), 0);

select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.eq('DB-31 owners cannot see a draft', tests.visible('public.area_alerts'), 0);
select tests.as_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.denied('DB-31 technician approves',
  $q$update public.area_alerts set status = 'approved' where id = '00000000-0000-0000-0000-0000000000c1'$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.denied('DB-31 owner approves',
  $q$update public.area_alerts set status = 'approved' where id = '00000000-0000-0000-0000-0000000000c1'$q$);

select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.allowed('DB-31 admin approves',
  $q$update public.area_alerts set status = 'approved' where id = '00000000-0000-0000-0000-0000000000c1'$q$);
select tests.as_owner();
select tests.ok('DB-31 approval recorded',
  (select approved_by = '00000000-0000-0000-0000-0000000000ad' and approved_at is not null
     from public.area_alerts where id = '00000000-0000-0000-0000-0000000000c1'));
select tests.eq('DB-31 owner a1 told once', pg_temp.notes('00000000-0000-0000-0000-0000000000a1', 'area_alert'), 1);
select tests.eq('DB-31 owner a2 told once (two homes, alerts switched off)',
  pg_temp.notes('00000000-0000-0000-0000-0000000000a2', 'area_alert'), 1);
select tests.eq('DB-31 owner in Alexandria not told', pg_temp.notes('00000000-0000-0000-0000-0000000000a3', 'area_alert'), 0);
select tests.eq('DB-31 staff not told', (select count(*) from public.notifications
  where kind = 'area_alert' and user_id in ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000ad')), 0);
select tests.eq('DB-31 approval audited', (select count(*) from public.audit_log
  where target_id = '00000000-0000-0000-0000-0000000000c1' and action = 'area_alert_approved'), 1);

select tests.as_user('00000000-0000-0000-0000-0000000000a1');
select tests.eq('DB-31 owner in the area sees the approved alert', tests.visible('public.area_alerts'), 1);
select tests.as_user('00000000-0000-0000-0000-0000000000a3');
select tests.eq('DB-31 owner elsewhere does not', tests.visible('public.area_alerts'), 0);

-- An alert written as approved in one step is handled like an approval.
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.allowed('DB-31 admin sends an alert in one step',
  $q$insert into public.area_alerts (id, distribution_area, alert_type, title, body, status)
     values ('00000000-0000-0000-0000-0000000000c2', 'Alexandria', 'outage', 'Cable fault', 'Crews on site.', 'approved')$q$);
select tests.as_owner();
select tests.eq('DB-31 one-step alert: owner in Alexandria told', pg_temp.notes('00000000-0000-0000-0000-0000000000a3', 'area_alert'), 1);
select tests.eq('DB-31 one-step alert: North Cairo not told again', pg_temp.notes('00000000-0000-0000-0000-0000000000a1', 'area_alert'), 1);
select tests.ok('DB-31 one-step alert: approver recorded',
  (select approved_by = '00000000-0000-0000-0000-0000000000ad' and approved_at is not null
     from public.area_alerts where id = '00000000-0000-0000-0000-0000000000c2'));
select tests.eq('DB-31 one-step alert: audited', (select count(*) from public.audit_log
  where target_id = '00000000-0000-0000-0000-0000000000c2' and action = 'area_alert_approved' and before_state is null), 1);
select tests.as_user('00000000-0000-0000-0000-0000000000e1', 'technician');
select tests.refused('DB-31 a technician cannot send an approved alert',
  $q$insert into public.area_alerts (distribution_area, alert_type, title, body, status)
     values ('Alexandria', 'outage', 'x', 'x', 'approved')$q$);
select tests.as_user('00000000-0000-0000-0000-0000000000ad', 'app_admin');
select tests.allowed('DB-31 editing an approved alert does not resend it',
  $q$update public.area_alerts set body = 'Crews on site. Back by 18:00.' where id = '00000000-0000-0000-0000-0000000000c2'$q$);
select tests.as_owner();
select tests.eq('DB-31 still told once', pg_temp.notes('00000000-0000-0000-0000-0000000000a3', 'area_alert'), 1);

rollback;
