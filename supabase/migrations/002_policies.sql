-- EcoWatt migration 002 (APPROVED 4 December 2026): policies for the five tables migration 001 left with
-- RLS on and no policy: appliances, appliance_states, notifications, audit_log, tariff_brackets.
--
-- STATUS: approved by the project owner on 4 December 2026 (open item 1, all seven policies).
-- The text below still reads as a proposal in places; it is kept word for word from the approved version. The design doc (Google Doc "EcoWatt Design Document") defines no policy
-- for these tables (handoff open item 11). Each one is derived from the doc's ownership model and the
-- handoff section 5 matrix cells that follow from it, and is labelled "PROPOSAL n" so it can be approved or
-- rejected one at a time. Delete a block to reject it: with RLS on and no policy, clients see nothing.
-- Run after 001. Requires is_admin() from 001. Style matches 001: owner checks go through homes.owner_id,
-- admin checks call is_admin(), writes by triggers and the Edge Function use the service role (bypasses RLS).

-- ============================================================================
-- PROPOSAL 1: appliances, read (ownership root: devices.home_id -> homes.owner_id)
-- Intent: a home owner can see the appliances on their own devices, and nobody else can. Clients do not write
-- this table directly (see "Writes" below).
-- Basis: handoff section 5 matrix, "Own device's rows"; DD section 5 (appliances belong to a device).
-- Technicians and admins get no access (matrix: technician "No access", admin "Not specified").
-- The Edge Function reads appliances for the solver with the service role, so it needs no policy.
-- ============================================================================
create policy appliances_owner_select on appliances
  for select using (exists (
    select 1 from devices d join homes h on h.id = d.home_id
    where d.id = appliances.device_id and h.owner_id = auth.uid()
  ));

-- ============================================================================
-- PROPOSAL 2: appliance_states, read (through appliances -> devices -> homes)
-- Intent: a home owner can read the calibrated states of their own appliances, and nobody else can.
-- Basis: handoff section 5 matrix, "Own device's rows".
-- ============================================================================
create policy appliance_states_owner_select on appliance_states
  for select using (exists (
    select 1 from appliances a
    join devices d on d.id = a.device_id
    join homes h on h.id = d.home_id
    where a.id = appliance_states.appliance_id and h.owner_id = auth.uid()
  ));

-- Writes (no client policy, by decision): the old proposal to let the owner insert and update appliance_states
-- directly was dropped. DD section 5 says only guided setup writes states and that the app runs setup, but it
-- does not say the app writes the tables directly. The only code evidence, the superseded ecowatt_v7_fixed.zip
-- (lib/features/telemetry/data/repositories/live_telemetry_repository.dart, saveCalibratedAppliance), calls one
-- security definer function (save_calibrated_appliance_with_points in its migration 003) that inserts the
-- appliance and its states in one transaction. So guided setup is proposed to write through a function, not
-- through table policies. That function is not in the doc as SQL and is not in 001 or here. Until it exists,
-- appliances and appliance_states are read-only for clients. The one-OFF-row and 3-sub-state rules are enforced
-- by the states trigger (DD section 5), not by policy.

-- ============================================================================
-- PROPOSAL 3: notifications, read (own rows, any role)
-- Intent: every signed-in person, whether user, technician or admin, can read their own notifications only.
-- Basis: DD section 7, "A notification list inside the app is a must-have"; notifications.user_id is the owner;
-- handoff matrix: own rows for user, technician and app_admin.
-- ============================================================================
create policy notifications_owner_select on notifications
  for select using (user_id = auth.uid());

-- ============================================================================
-- PROPOSAL 4: notifications, mark as read
-- Intent: a person can mark their own notifications read, and can change nothing else on them.
-- Basis: handoff matrix, user "Own rows, can set read_at". The row policy limits which rows; the column grant
-- below limits which column, so title, body and ref_id cannot be edited from the client.
-- ============================================================================
create policy notifications_owner_update on notifications
  for update using (user_id = auth.uid()) with check (user_id = auth.uid());

revoke insert, update, delete on notifications from authenticated, anon;
grant update (read_at) on notifications to authenticated;

-- Not proposed: client inserts and deletes. DD section 5: the complaint trigger writes the user's notification,
-- and an admin approving an area alert writes one row per matching user. Both run server side with the service
-- role (handoff matrix: "Service role writes"), so no admin insert policy is needed or proposed.

-- ============================================================================
-- PROPOSAL 5: audit_log, admin read only
-- Intent: only admins can read the audit trail, and nobody can change it from a client.
-- Basis: DD section 9 "Accountability" (sensitive actions are logged so admin power stays accountable);
-- handoff matrix: admin "Read-only", user and technician "No access", "Trigger writes";
-- handoff section 7 item 3, "A user cannot read audit_log. Only admins read it."
-- ============================================================================
create policy audit_log_admin_select on audit_log
  for select using (is_admin());

revoke insert, update, delete on audit_log from authenticated, anon;

-- Note: the triggers that write audit_log are prose-only in the doc and are not in 001 or here. When written they
-- must be security definer or run as the service role, because clients have no insert right.

-- ============================================================================
-- PROPOSAL 6: tariff_brackets, read for signed-in users
-- Intent: any signed-in person can read the tariff, and signed-out visitors cannot.
-- Basis: DD section 5 "The tariff and the bill" (the bill function reads rates from this table; the app shows
-- the tiers); handoff matrix: user "Read, needed by the bill function", technician "Read".
-- Shared reference data with no owner, so there is no home check.
-- ============================================================================
create policy tariff_brackets_authenticated_select on tariff_brackets
  for select to authenticated using (true);

revoke all on tariff_brackets from anon;

-- ============================================================================
-- PROPOSAL 7: tariff_brackets, admin manage
-- Intent: only admins can add, change or remove tariff rows.
-- Basis: handoff section 2, "app_admin (rates)"; matrix: admin "Manage rows". DD section 5: rates go into
-- this table only after they are read from the EgyptERA or ministry statement; this policy does not check that.
-- ============================================================================
create policy tariff_brackets_admin_write on tariff_brackets
  for all using (is_admin()) with check (is_admin());

-- ============================================================================
-- Not covered, still open
-- ============================================================================
-- 1. Technician and admin access to appliances and appliance_states: the doc says nothing, so neither role has a
--    policy (technician "No access" in the matrix, admin "Not specified"). Handoff open item 11 stays open for these.
-- 2. The points household-total tension is untouched here (not one of the five tables).
-- 3. The guided-setup function that writes appliances and appliance_states (see Writes above), and the writers of audit_log and notifications (the complaint, role-change and alert-approval triggers) are not
--    defined in the doc as SQL and are not in this file.
