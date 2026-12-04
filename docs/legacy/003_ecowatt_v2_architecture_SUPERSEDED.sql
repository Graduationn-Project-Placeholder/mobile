-- EcoWatt Canonical v2 Architecture Migration
CREATE EXTENSION IF NOT EXISTS pgcrypto;
CREATE EXTENSION IF NOT EXISTS pg_cron;

-- Clean up legacy v1 triggers, functions, and tables on fresh databases
DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
DROP FUNCTION IF EXISTS public.handle_new_user() CASCADE;
DROP TABLE IF EXISTS public.complaint_status_history CASCADE;
DROP TABLE IF EXISTS public.complaint_internal_notes CASCADE;
DROP TABLE IF EXISTS public.complaints CASCADE;
DROP TABLE IF EXISTS public.telemetry_readings CASCADE;
DROP TABLE IF EXISTS public.recommendations CASCADE;
DROP TABLE IF EXISTS public.alerts CASCADE;
DROP TABLE IF EXISTS public.devices CASCADE;
DROP TABLE IF EXISTS public.profiles CASCADE;


-- Role helpers strictly from auth.jwt() -> 'app_metadata' ->> 'role'
CREATE OR REPLACE FUNCTION public.current_app_role()
RETURNS TEXT LANGUAGE sql STABLE AS $$
  SELECT COALESCE(auth.jwt() -> 'app_metadata' ->> 'role', 'user');
$$;

CREATE OR REPLACE FUNCTION public.is_app_admin()
RETURNS BOOLEAN LANGUAGE sql STABLE AS $$
  SELECT public.current_app_role() = 'app_admin';
$$;

CREATE OR REPLACE FUNCTION public.is_technician()
RETURNS BOOLEAN LANGUAGE sql STABLE AS $$
  SELECT public.current_app_role() = 'technician';
$$;

-- 1. Homes
CREATE TABLE IF NOT EXISTS public.homes (
  id                      UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner_id                UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name                    TEXT NOT NULL,
  address_line            TEXT,
  distribution_area       TEXT NOT NULL CHECK (distribution_area IN (
    'North Cairo', 'South Cairo', 'Alexandria', 'Canal',
    'North Delta', 'South Delta', 'Al Behira', 'Middle Egypt', 'Upper Egypt'
  )),
  max_power_w             NUMERIC NOT NULL DEFAULT 15000 CHECK (max_power_w > 0),
  billing_cycle_start_day SMALLINT NOT NULL DEFAULT 1 CHECK (billing_cycle_start_day BETWEEN 1 AND 28),
  opening_kwh             NUMERIC NOT NULL DEFAULT 0 CHECK (opening_kwh >= 0),
  monthly_goal_kwh        NUMERIC CHECK (monthly_goal_kwh IS NULL OR monthly_goal_kwh > 0),
  monthly_budget_egp      NUMERIC CHECK (monthly_budget_egp IS NULL OR monthly_budget_egp > 0),
  share_training_data     BOOLEAN NOT NULL DEFAULT false,
  created_at              TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_homes_owner ON public.homes(owner_id);
CREATE INDEX IF NOT EXISTS idx_homes_area ON public.homes(distribution_area);

-- 2. Devices (SHA-256 token hash, revocable)
CREATE TABLE IF NOT EXISTS public.devices_v2 (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  home_id           UUID NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE,
  name              TEXT NOT NULL DEFAULT 'Main Panel Monitor',
  device_token_hash TEXT NOT NULL UNIQUE,
  firmware_version  TEXT,
  last_seen_at      TIMESTAMPTZ,
  revoked_at        TIMESTAMPTZ,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_devices_v2_home ON public.devices_v2(home_id);

-- 3. Appliances & Calibrated Signatures
DO $$ BEGIN
  CREATE TYPE public.appliance_kind AS ENUM ('single', 'multi_state', 'variable');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS public.appliances (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id         UUID NOT NULL REFERENCES public.devices_v2(id) ON DELETE CASCADE,
  name              TEXT NOT NULL,
  kind              public.appliance_kind NOT NULL,
  min_power_w       NUMERIC,
  max_power_w       NUMERIC,
  expected_q_sign   SMALLINT CHECK (expected_q_sign IN (-1, 0, 1)),
  max_reactive_var  NUMERIC,
  is_enabled        BOOLEAN NOT NULL DEFAULT true,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS appliances_one_variable_idx
  ON public.appliances (device_id)
  WHERE kind = 'variable' AND is_enabled;

CREATE OR REPLACE FUNCTION public.enforce_max_discrete_appliances()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE discrete_count INTEGER;
BEGIN
  PERFORM 1 FROM public.devices_v2 WHERE id = NEW.device_id FOR UPDATE;
  IF NEW.is_enabled AND NEW.kind <> 'variable' THEN
    SELECT COUNT(*) INTO discrete_count
    FROM public.appliances
    WHERE device_id = NEW.device_id AND is_enabled = true AND kind <> 'variable'
      AND id <> COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::uuid);
    IF discrete_count >= 8 THEN
      RAISE EXCEPTION 'Maximum 8 enabled discrete appliances per device exceeded';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_max_discrete_appliances ON public.appliances;
CREATE TRIGGER trg_enforce_max_discrete_appliances
  BEFORE INSERT OR UPDATE ON public.appliances
  FOR EACH ROW EXECUTE FUNCTION public.enforce_max_discrete_appliances();

CREATE TABLE IF NOT EXISTS public.appliance_states (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  appliance_id       UUID NOT NULL REFERENCES public.appliances(id) ON DELETE CASCADE,
  calibration_id     UUID NOT NULL,
  state_label        TEXT NOT NULL,
  is_off_state       BOOLEAN NOT NULL DEFAULT false,
  active_power_w     NUMERIC NOT NULL,
  reactive_power_var NUMERIC NOT NULL DEFAULT 0,
  power_factor       NUMERIC,
  recorded_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  superseded_at      TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS appliance_states_active_idx
  ON public.appliance_states (appliance_id) WHERE superseded_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS appliance_states_one_off_idx
  ON public.appliance_states (appliance_id, calibration_id) WHERE is_off_state;

CREATE OR REPLACE FUNCTION public.enforce_max_appliance_states()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE non_off_count INTEGER; total_count INTEGER;
BEGIN
  IF NEW.superseded_at IS NULL THEN
    PERFORM 1 FROM public.appliances WHERE id = NEW.appliance_id FOR UPDATE;
    SELECT COUNT(*) FILTER (WHERE NOT is_off_state), COUNT(*)
    INTO non_off_count, total_count
    FROM public.appliance_states
    WHERE appliance_id = NEW.appliance_id AND superseded_at IS NULL
      AND id <> COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::uuid);
    IF NOT NEW.is_off_state AND non_off_count >= 3 THEN
      RAISE EXCEPTION 'Maximum 3 active non-OFF states per appliance exceeded';
    END IF;
    IF total_count >= 4 THEN
      RAISE EXCEPTION 'Maximum 4 active states per appliance exceeded';
    END IF;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_enforce_max_appliance_states ON public.appliance_states;
CREATE TRIGGER trg_enforce_max_appliance_states
  BEFORE INSERT OR UPDATE ON public.appliance_states
  FOR EACH ROW EXECUTE FUNCTION public.enforce_max_appliance_states();

-- 4. Readings & Disaggregation Results
CREATE TABLE IF NOT EXISTS public.readings (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id          UUID NOT NULL REFERENCES public.devices_v2(id) ON DELETE CASCADE,
  home_id            UUID NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE,
  recorded_at        TIMESTAMPTZ NOT NULL,
  active_power_w     NUMERIC NOT NULL,
  reactive_power_var NUMERIC,
  voltage_v          NUMERIC,
  power_factor       NUMERIC,
  created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (device_id, recorded_at)
);
CREATE INDEX IF NOT EXISTS readings_home_time_idx ON public.readings (home_id, recorded_at DESC);
CREATE INDEX IF NOT EXISTS readings_device_time_idx ON public.readings (device_id, recorded_at DESC);

CREATE TABLE IF NOT EXISTS public.disaggregation_results (
  reading_id           UUID PRIMARY KEY REFERENCES public.readings(id) ON DELETE CASCADE,
  co_state             JSONB NOT NULL,
  co_confidence        NUMERIC NOT NULL DEFAULT 0.0,
  cnn_state            JSONB,
  cnn_confidence       NUMERIC,
  final_state          JSONB NOT NULL,
  arbitration_source   TEXT NOT NULL CHECK (arbitration_source IN ('layer1', 'layer2')),
  unattributed_power_w NUMERIC NOT NULL DEFAULT 0.0,
  updated_at           TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION public.arbitrate_disaggregation()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
BEGIN
  IF NEW.cnn_state IS NOT NULL AND COALESCE(NEW.cnn_confidence, 0) >= 0.75 THEN
    NEW.final_state := NEW.cnn_state;
    NEW.arbitration_source := 'layer2';
  ELSE
    NEW.final_state := NEW.co_state;
    NEW.arbitration_source := 'layer1';
  END IF;
  NEW.updated_at := now();
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_arbitrate_disaggregation ON public.disaggregation_results;
CREATE TRIGGER trg_arbitrate_disaggregation
  BEFORE INSERT OR UPDATE ON public.disaggregation_results
  FOR EACH ROW EXECUTE FUNCTION public.arbitrate_disaggregation();

-- 5. Device Live Status
CREATE TABLE IF NOT EXISTS public.device_live_status (
  device_id          UUID PRIMARY KEY REFERENCES public.devices_v2(id) ON DELETE CASCADE,
  home_id            UUID NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE,
  last_recorded_at   TIMESTAMPTZ NOT NULL,
  final_state        JSONB NOT NULL,
  active_power_w     NUMERIC NOT NULL,
  reactive_power_var NUMERIC,
  voltage_v          NUMERIC,
  power_factor       NUMERIC,
  updated_at         TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Enable Realtime on device_live_status
DO $$
BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.device_live_status;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

-- 6. Baseline History & Flagged Readings
CREATE TABLE IF NOT EXISTS public.baseline_history (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id          UUID NOT NULL REFERENCES public.devices_v2(id) ON DELETE CASCADE,
  active_power_w     NUMERIC NOT NULL,
  reactive_power_var NUMERIC NOT NULL DEFAULT 0,
  status             TEXT NOT NULL DEFAULT 'accepted' CHECK (status IN ('accepted', 'flagged_jump')),
  recorded_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  superseded_at      TIMESTAMPTZ
);

DO $$ BEGIN
  CREATE TYPE public.flag_reason_code AS ENUM (
    'auth_invalid_key', 'schema_malformed', 'bounds_voltage', 'bounds_power',
    'bounds_power_factor', 'ts_too_old', 'ts_future', 'rate_limit_exceeded'
  );
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS public.flagged_readings (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id          UUID REFERENCES public.devices_v2(id) ON DELETE SET NULL,
  home_id            UUID REFERENCES public.homes(id) ON DELETE SET NULL,
  device_recorded_at TIMESTAMPTZ,
  received_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  reason_code        public.flag_reason_code NOT NULL,
  reason_detail      JSONB,
  group_no           SMALLINT NOT NULL DEFAULT 1 CHECK (group_no BETWEEN 1 AND 4),
  raw_payload        JSONB NOT NULL,
  is_resolved        BOOLEAN NOT NULL DEFAULT false,
  resolved_by        UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  resolved_at        TIMESTAMPTZ
);

-- 7. Complaints v2 & Area Alerts
DO $$ BEGIN
  CREATE TYPE public.complaint_category_v2 AS ENUM (
    'power_outage', 'voltage', 'flickering', 'billing', 'damaged_meter', 'device_problem'
  );
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  CREATE TYPE public.complaint_status_v2 AS ENUM (
    'submitted', 'in_progress', 'fixed', 'rejected'
  );
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS public.complaints_v2 (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  home_id           UUID NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE,
  raised_by         UUID NOT NULL REFERENCES auth.users(id),
  category          public.complaint_category_v2 NOT NULL,
  description       TEXT NOT NULL,
  photo_url         TEXT,
  attached_telemetry JSONB DEFAULT '{}'::jsonb,
  status            public.complaint_status_v2 NOT NULL DEFAULT 'submitted',
  assigned_to       UUID REFERENCES auth.users(id),
  confirmed_by      UUID REFERENCES auth.users(id),
  confirmed_at      TIMESTAMPTZ,
  technician_note   TEXT,
  points_awarded    INTEGER NOT NULL DEFAULT 0,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (confirmed_at IS NULL OR status <> 'submitted')
);

CREATE TABLE IF NOT EXISTS public.area_alerts (
  id                UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  distribution_area TEXT NOT NULL CHECK (distribution_area IN (
    'North Cairo', 'South Cairo', 'Alexandria', 'Canal',
    'North Delta', 'South Delta', 'Al Behira', 'Middle Egypt', 'Upper Egypt'
  )),
  alert_type        TEXT NOT NULL CHECK (alert_type IN (
    'outage', 'voltage_problem', 'planned_maintenance', 'high_demand_warning', 'safety_notice'
  )),
  title             TEXT NOT NULL,
  body              TEXT NOT NULL,
  status            TEXT NOT NULL DEFAULT 'draft' CHECK (status IN ('draft', 'approved', 'rejected')),
  approved_by       UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  approved_at       TIMESTAMPTZ,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 8. Gamification (server-controlled multipliers & points)
CREATE TABLE IF NOT EXISTS public.user_gamification (
  user_id           UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  nickname          TEXT UNIQUE NOT NULL,
  current_streak    INTEGER NOT NULL DEFAULT 0 CHECK (current_streak >= 0),
  streak_multiplier NUMERIC NOT NULL DEFAULT 1.0 CHECK (streak_multiplier BETWEEN 1.0 AND 2.0),
  last_evaluated_on DATE,
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.points (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  home_id      UUID NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE,
  source       TEXT NOT NULL CHECK (source IN (
    'baseline_saving', 'setup_labelling', 'streak', 'budget_goal', 'tip_response', 'complaint'
  )),
  complaint_id UUID REFERENCES public.complaints_v2(id) ON DELETE SET NULL,
  appliance_id UUID REFERENCES public.appliances(id) ON DELETE SET NULL,
  tip_key      TEXT,
  points       INTEGER NOT NULL CHECK (points > 0),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE UNIQUE INDEX IF NOT EXISTS points_one_per_complaint_idx
  ON public.points (complaint_id) WHERE source = 'complaint';

CREATE UNIQUE INDEX IF NOT EXISTS points_one_per_appliance_setup_idx
  ON public.points (home_id, appliance_id) WHERE source = 'setup_labelling';

CREATE UNIQUE INDEX IF NOT EXISTS points_one_per_tip_idx
  ON public.points (user_id, tip_key) WHERE source = 'tip_response';

CREATE TABLE IF NOT EXISTS public.partner_rewards (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_name TEXT NOT NULL,
  title        TEXT NOT NULL,
  points_cost  INTEGER NOT NULL CHECK (points_cost > 0),
  is_active    BOOLEAN NOT NULL DEFAULT false,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 9. Labels, Ground Truth, Notifications, Audit Log
CREATE TABLE IF NOT EXISTS public.labels (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  home_id      UUID NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE,
  device_id    UUID NOT NULL REFERENCES public.devices_v2(id) ON DELETE CASCADE,
  appliance_id UUID NOT NULL REFERENCES public.appliances(id) ON DELETE CASCADE,
  labelled_by  UUID NOT NULL REFERENCES auth.users(id),
  labelled_at  TIMESTAMPTZ NOT NULL,
  is_on        BOOLEAN NOT NULL,
  state_label  TEXT,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

DO $$ BEGIN
  CREATE TYPE public.ground_truth_action AS ENUM ('ON', 'OFF');
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

CREATE TABLE IF NOT EXISTS public.ground_truth_events (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id        UUID NOT NULL REFERENCES public.devices_v2(id) ON DELETE CASCADE,
  appliance_id     UUID NOT NULL REFERENCES public.appliances(id) ON DELETE CASCADE,
  action           public.ground_truth_action NOT NULL,
  client_timestamp TIMESTAMPTZ NOT NULL,
  synced_at        TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.notifications (
  id         UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  kind       TEXT NOT NULL,
  title      TEXT NOT NULL,
  body       TEXT,
  ref_id     UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  read_at    TIMESTAMPTZ
);

CREATE TABLE IF NOT EXISTS public.audit_log (
  id           UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  actor_id     UUID REFERENCES auth.users(id) ON DELETE SET NULL,
  actor_role   TEXT NOT NULL,
  action       TEXT NOT NULL,
  target_table TEXT NOT NULL,
  target_id    UUID,
  before_state JSONB,
  after_state  JSONB,
  created_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- Guard complaint inserts so residents cannot forge status, points_awarded, or assignment
CREATE OR REPLACE FUNCTION public.guard_complaint_v2_insert()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_role TEXT := public.current_app_role();
BEGIN
  IF v_role <> 'app_admin' THEN
    NEW.status := 'submitted';
    NEW.points_awarded := 0;
    NEW.assigned_to := NULL;
    NEW.confirmed_by := NULL;
    NEW.confirmed_at := NULL;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_guard_complaint_v2_insert ON public.complaints_v2;
CREATE TRIGGER trg_guard_complaint_v2_insert
  BEFORE INSERT ON public.complaints_v2
  FOR EACH ROW EXECUTE FUNCTION public.guard_complaint_v2_insert();

-- Guard complaint updates so technicians cannot mutate ownership, home_id, assignment, or points_awarded
CREATE OR REPLACE FUNCTION public.handle_complaint_v2_transition()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_role TEXT := public.current_app_role();
BEGIN
  IF NEW.raised_by IS DISTINCT FROM OLD.raised_by OR NEW.home_id IS DISTINCT FROM OLD.home_id THEN
    RAISE EXCEPTION 'Cannot change raised_by or home_id on an existing complaint';
  END IF;

  IF v_role = 'technician' AND (
    NEW.assigned_to IS DISTINCT FROM OLD.assigned_to OR
    NEW.confirmed_by IS DISTINCT FROM OLD.confirmed_by OR
    NEW.points_awarded IS DISTINCT FROM OLD.points_awarded
  ) THEN
    RAISE EXCEPTION 'Technicians cannot modify assignment, confirmation, or points_awarded';
  END IF;

  IF OLD.status = 'fixed' THEN
    RAISE EXCEPTION 'Fixed complaints are final and cannot change status';
  END IF;

  IF OLD.status = 'submitted' AND NEW.status = 'in_progress' THEN
    IF v_role <> 'app_admin' THEN
      RAISE EXCEPTION 'Only app_admin can confirm and assign submitted complaints';
    END IF;
    NEW.confirmed_by := auth.uid();
    NEW.confirmed_at := now();
  ELSIF OLD.status = 'in_progress' AND NEW.status IN ('fixed', 'rejected') THEN
    IF v_role NOT IN ('technician', 'app_admin') THEN
      RAISE EXCEPTION 'Only technician or app_admin can close in_progress complaints';
    END IF;
  ELSIF OLD.status <> NEW.status THEN
    RAISE EXCEPTION 'Invalid transition % -> %', OLD.status, NEW.status;
  END IF;

  IF NEW.status = 'fixed' AND OLD.status <> 'fixed' THEN
    NEW.points_awarded := 50;
    INSERT INTO public.points (user_id, home_id, source, complaint_id, points)
    VALUES (NEW.raised_by, NEW.home_id, 'complaint', NEW.id, 50)
    ON CONFLICT (complaint_id) WHERE source = 'complaint' DO NOTHING;
  ELSE
    NEW.points_awarded := OLD.points_awarded;
  END IF;

  IF OLD.status IS DISTINCT FROM NEW.status THEN
    INSERT INTO public.notifications (user_id, kind, title, body, ref_id)
    VALUES (NEW.raised_by, 'complaint_status', 'Complaint status updated', 'Status: ' || NEW.status::text, NEW.id);

    INSERT INTO public.audit_log (actor_id, actor_role, action, target_table, target_id, before_state, after_state)
    VALUES (auth.uid(), v_role, 'complaint_' || NEW.status::text, 'complaints_v2', NEW.id, to_jsonb(OLD), to_jsonb(NEW));
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_complaint_v2_transition ON public.complaints_v2;
CREATE TRIGGER trg_complaint_v2_transition
  BEFORE UPDATE ON public.complaints_v2
  FOR EACH ROW EXECUTE FUNCTION public.handle_complaint_v2_transition();

-- Area alert approval trigger
CREATE OR REPLACE FUNCTION public.handle_area_alert_approval()
RETURNS TRIGGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF OLD.status = 'draft' AND NEW.status = 'approved' THEN
    IF NOT public.is_app_admin() THEN
      RAISE EXCEPTION 'Only app_admin can approve area alerts';
    END IF;
    NEW.approved_by := auth.uid();
    NEW.approved_at := now();

    INSERT INTO public.notifications (user_id, kind, title, body, ref_id)
    SELECT DISTINCT h.owner_id, NEW.alert_type, NEW.title, NEW.body, NEW.id
    FROM public.homes h
    WHERE h.distribution_area = NEW.distribution_area;

    INSERT INTO public.audit_log (actor_id, actor_role, action, target_table, target_id, before_state, after_state)
    VALUES (auth.uid(), public.current_app_role(), 'area_alert_approved', 'area_alerts', NEW.id, to_jsonb(OLD), to_jsonb(NEW));
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_area_alert_approval ON public.area_alerts;
CREATE TRIGGER trg_area_alert_approval
  BEFORE UPDATE ON public.area_alerts
  FOR EACH ROW EXECUTE FUNCTION public.handle_area_alert_approval();

-- Atomic calibration RPC: inserts appliance + states + awards setup_labelling points once
CREATE OR REPLACE FUNCTION public.save_calibrated_appliance_with_points(
  p_device_id UUID,
  p_home_id UUID,
  p_name TEXT,
  p_kind public.appliance_kind,
  p_calibration_id UUID,
  p_states JSONB
) RETURNS UUID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_app_id UUID;
  v_owner UUID;
  v_st JSONB;
BEGIN
  SELECT owner_id INTO v_owner
  FROM public.homes h
  JOIN public.devices_v2 d ON d.home_id = h.id
  WHERE d.id = p_device_id AND h.id = p_home_id;

  IF v_owner IS DISTINCT FROM auth.uid() THEN
    RAISE EXCEPTION 'Unauthorized device/home calibration';
  END IF;

  INSERT INTO public.appliances (device_id, name, kind)
  VALUES (p_device_id, p_name, p_kind)
  RETURNING id INTO v_app_id;

  INSERT INTO public.appliance_states (appliance_id, calibration_id, state_label, is_off_state, active_power_w, reactive_power_var)
  VALUES (v_app_id, p_calibration_id, 'OFF', true, 0, 0)
  ON CONFLICT (appliance_id, calibration_id) WHERE is_off_state DO NOTHING;

  IF p_states IS NOT NULL AND jsonb_typeof(p_states) = 'array' THEN
    FOR v_st IN SELECT * FROM jsonb_array_elements(p_states)
    LOOP
      INSERT INTO public.appliance_states (appliance_id, calibration_id, state_label, is_off_state, active_power_w, reactive_power_var, power_factor)
      VALUES (
        v_app_id,
        p_calibration_id,
        COALESCE(v_st->>'state_label', 'ON'),
        false,
        COALESCE((v_st->>'active_power_w')::numeric, 0),
        COALESCE((v_st->>'reactive_power_var')::numeric, 0),
        (v_st->>'power_factor')::numeric
      );
    END LOOP;
  END IF;

  INSERT INTO public.points (user_id, home_id, source, appliance_id, points)
  VALUES (auth.uid(), p_home_id, 'setup_labelling', v_app_id, 25)
  ON CONFLICT (home_id, appliance_id) WHERE source = 'setup_labelling' DO NOTHING;

  RETURN v_app_id;
END;
$$;

-- 10. Hourly Summaries, Retention (7 days), Tariff Brackets & Billing
CREATE TABLE IF NOT EXISTS public.hourly_summaries (
  device_id  UUID NOT NULL REFERENCES public.devices_v2(id) ON DELETE CASCADE,
  home_id    UUID NOT NULL REFERENCES public.homes(id) ON DELETE CASCADE,
  hour_start TIMESTAMPTZ NOT NULL,
  energy_kwh NUMERIC NOT NULL CHECK (energy_kwh >= 0),
  PRIMARY KEY (device_id, hour_start)
);

CREATE TABLE IF NOT EXISTS public.tariff_brackets (
  id                 UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  effective_from     DATE NOT NULL,
  effective_to       DATE,
  class_min_kwh      INTEGER NOT NULL,
  class_max_kwh      INTEGER,
  from_kwh           INTEGER NOT NULL,
  to_kwh             INTEGER,
  rate_pt_per_kwh    NUMERIC NOT NULL CHECK (rate_pt_per_kwh >= 0),
  service_charge_egp NUMERIC NOT NULL CHECK (service_charge_egp >= 0),
  CHECK (to_kwh IS NULL OR to_kwh > from_kwh),
  CHECK (effective_to IS NULL OR effective_to >= effective_from)
);

CREATE OR REPLACE FUNCTION public.enforce_consistent_tariff_service_charge()
RETURNS TRIGGER LANGUAGE plpgsql AS $$
DECLARE existing_charge NUMERIC;
BEGIN
  SELECT service_charge_egp INTO existing_charge
  FROM public.tariff_brackets
  WHERE effective_from = NEW.effective_from
    AND effective_to IS NOT DISTINCT FROM NEW.effective_to
    AND class_min_kwh = NEW.class_min_kwh
    AND class_max_kwh IS NOT DISTINCT FROM NEW.class_max_kwh
    AND id <> COALESCE(NEW.id, '00000000-0000-0000-0000-000000000000'::uuid)
  LIMIT 1;

  IF FOUND AND existing_charge IS DISTINCT FROM NEW.service_charge_egp THEN
    RAISE EXCEPTION 'Inconsistent service_charge_egp (% vs %) within tariff class [%, %]',
      NEW.service_charge_egp, existing_charge, NEW.class_min_kwh, NEW.class_max_kwh;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_consistent_tariff_service_charge ON public.tariff_brackets;
CREATE TRIGGER trg_consistent_tariff_service_charge
  BEFORE INSERT OR UPDATE ON public.tariff_brackets
  FOR EACH ROW EXECUTE FUNCTION public.enforce_consistent_tariff_service_charge();

-- Tariff brackets are seeded separately; any seeded class must use to_kwh = NULL on its final slab with FLOOR(v_total).

CREATE OR REPLACE FUNCTION public.rollup_hourly_summaries_25h()
RETURNS VOID LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  WITH ordered AS (
    SELECT device_id, home_id, recorded_at, active_power_w,
      LEAD(recorded_at) OVER (PARTITION BY device_id ORDER BY recorded_at) AS next_at
    FROM public.readings
    WHERE recorded_at >= date_trunc('hour', now() - interval '25 hours')
  ),
  intervals AS (
    SELECT device_id, home_id, date_trunc('hour', recorded_at) AS hour_start,
      (active_power_w / 1000.0) * (LEAST(COALESCE(EXTRACT(EPOCH FROM (next_at - recorded_at)), 1.0), 10.0) / 3600.0) AS kwh
    FROM ordered
  ),
  agg AS (
    SELECT device_id, home_id, hour_start, COALESCE(SUM(kwh), 0) AS energy_kwh
    FROM intervals GROUP BY device_id, home_id, hour_start
  )
  INSERT INTO public.hourly_summaries (device_id, home_id, hour_start, energy_kwh)
  SELECT device_id, home_id, hour_start, energy_kwh FROM agg
  ON CONFLICT (device_id, hour_start) DO UPDATE SET energy_kwh = EXCLUDED.energy_kwh;
END;
$$;

-- Keep raw readings for 7 days to stay comfortably inside Supabase free-tier storage limits
CREATE OR REPLACE FUNCTION public.cleanup_old_readings_30d()
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE deleted_count INTEGER;
BEGIN
  DELETE FROM public.readings WHERE recorded_at < now() - interval '7 days';
  GET DIAGNOSTICS deleted_count = ROW_COUNT;
  RETURN deleted_count;
END;
$$;

-- High-consumption alert: compare the latest completed hour per home against its own
-- trailing 24-hour hourly average, and notify the owner at most once per day.
CREATE OR REPLACE FUNCTION public.check_high_consumption_alerts()
RETURNS INTEGER LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_inserted INTEGER := 0;
BEGIN
  WITH home_hours AS (
    SELECT home_id, hour_start, SUM(energy_kwh) AS kwh
    FROM public.hourly_summaries
    WHERE hour_start >= date_trunc('hour', now()) - interval '26 hours'
    GROUP BY home_id, hour_start
  ),
  latest AS (
    SELECT home_id, MAX(hour_start) AS hour_start FROM home_hours GROUP BY home_id
  ),
  current_hour AS (
    SELECT hh.home_id, hh.kwh
    FROM home_hours hh
    JOIN latest l ON l.home_id = hh.home_id AND l.hour_start = hh.hour_start
  ),
  baseline AS (
    SELECT home_id, AVG(kwh) AS avg_kwh, COUNT(*) AS samples
    FROM home_hours
    WHERE hour_start < date_trunc('hour', now())
    GROUP BY home_id
    HAVING COUNT(*) >= 6
  ),
  flagged AS (
    SELECT c.home_id, c.kwh, b.avg_kwh
    FROM current_hour c
    JOIN baseline b ON b.home_id = c.home_id
    WHERE c.kwh >= 0.3 AND c.kwh >= b.avg_kwh * 1.6
  )
  INSERT INTO public.notifications (user_id, kind, title, body, ref_id)
  SELECT h.owner_id,
         'high_consumption',
         'High consumption this hour',
         'Your home used ' || round(f.kwh, 2) || ' kWh in the last hour, about '
           || round(f.kwh / NULLIF(f.avg_kwh, 0), 1) || ' times your usual.',
         h.id
  FROM flagged f
  JOIN public.homes h ON h.id = f.home_id
  WHERE NOT EXISTS (
    SELECT 1 FROM public.notifications n
    WHERE n.user_id = h.owner_id
      AND n.kind = 'high_consumption'
      AND n.created_at > now() - interval '1 day'
  );

  GET DIAGNOSTICS v_inserted = ROW_COUNT;
  RETURN v_inserted;
END;
$$;

-- Lock down cron functions from anon/authenticated/PUBLIC execution
REVOKE EXECUTE ON FUNCTION public.rollup_hourly_summaries_25h() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.cleanup_old_readings_30d() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.check_high_consumption_alerts() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.calculate_home_cycle_bill_egp(p_home_id UUID)
RETURNS TABLE (
  cycle_start TIMESTAMPTZ,
  metered_kwh NUMERIC,
  opening_applied_kwh NUMERIC,
  total_kwh NUMERIC,
  bill_egp NUMERIC
) LANGUAGE plpgsql STABLE AS $$
DECLARE
  v_home public.homes%ROWTYPE;
  v_cairo_now TIMESTAMP;
  v_cycle_start_local TIMESTAMP;
  v_cycle_start_utc TIMESTAMPTZ;
  v_cycle_end_utc TIMESTAMPTZ;
  v_metered NUMERIC := 0;
  v_opening NUMERIC := 0;
  v_total NUMERIC := 0;
  v_slab_count INTEGER := 0;
  v_distinct_charges INTEGER := 0;
  v_service_charge NUMERIC := 0;
  v_kwh_cost NUMERIC := 0;
BEGIN
  SELECT * INTO v_home FROM public.homes WHERE id = p_home_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Home % not found', p_home_id; END IF;

  v_cairo_now := now() AT TIME ZONE 'Africa/Cairo';
  IF EXTRACT(DAY FROM v_cairo_now) >= v_home.billing_cycle_start_day THEN
    v_cycle_start_local := make_timestamp(
      EXTRACT(YEAR FROM v_cairo_now)::int, EXTRACT(MONTH FROM v_cairo_now)::int,
      v_home.billing_cycle_start_day, 0, 0, 0
    );
  ELSE
    v_cycle_start_local := make_timestamp(
      EXTRACT(YEAR FROM (v_cairo_now - interval '1 month'))::int,
      EXTRACT(MONTH FROM (v_cairo_now - interval '1 month'))::int,
      v_home.billing_cycle_start_day, 0, 0, 0
    );
  END IF;

  v_cycle_start_utc := v_cycle_start_local AT TIME ZONE 'Africa/Cairo';
  v_cycle_end_utc := (v_cycle_start_local + interval '1 month') AT TIME ZONE 'Africa/Cairo';

  SELECT COALESCE(SUM(hs.energy_kwh), 0) INTO v_metered
  FROM public.hourly_summaries hs
  WHERE hs.home_id = p_home_id AND hs.hour_start >= v_cycle_start_utc AND hs.hour_start < now();

  IF v_home.created_at >= v_cycle_start_utc AND v_home.created_at < v_cycle_end_utc THEN
    v_opening := v_home.opening_kwh;
  END IF;

  v_total := v_metered + v_opening;

  SELECT
    COUNT(*),
    COUNT(DISTINCT tb.service_charge_egp),
    MIN(tb.service_charge_egp),
    COALESCE(SUM(
      GREATEST(0, LEAST(v_total, COALESCE(tb.to_kwh, v_total)) - tb.from_kwh) * (tb.rate_pt_per_kwh / 100.0)
    ), 0)
  INTO v_slab_count, v_distinct_charges, v_service_charge, v_kwh_cost
  FROM public.tariff_brackets tb
  WHERE tb.effective_from <= (v_cairo_now::date)
    AND (tb.effective_to IS NULL OR tb.effective_to >= (v_cairo_now::date))
    AND FLOOR(v_total) >= tb.class_min_kwh
    AND (tb.class_max_kwh IS NULL OR FLOOR(v_total) <= tb.class_max_kwh);

  IF v_slab_count = 0 THEN
    RAISE EXCEPTION 'No active tariff_brackets configured for % kWh on %', v_total, v_cairo_now::date;
  END IF;

  IF v_distinct_charges <> 1 THEN
    RAISE EXCEPTION 'Corrupt tariff_brackets: multiple distinct service_charge_egp values (%) for % kWh',
      v_distinct_charges, v_total;
  END IF;

  RETURN QUERY SELECT v_cycle_start_utc, v_metered, v_opening, v_total, ROUND(v_service_charge + v_kwh_cost, 2);
END;
$$;

-- 11. Strict RLS Policies across ALL 20 tables
ALTER TABLE public.homes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.devices_v2 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.appliances ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.appliance_states ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.readings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.disaggregation_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_live_status ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.baseline_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.flagged_readings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.complaints_v2 ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.area_alerts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_gamification ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.points ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.partner_rewards ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.labels ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.ground_truth_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.hourly_summaries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tariff_brackets ENABLE ROW LEVEL SECURITY;

CREATE POLICY homes_owner_all ON public.homes
  FOR ALL USING (owner_id = auth.uid()) WITH CHECK (owner_id = auth.uid());

CREATE POLICY devices_v2_owner_all ON public.devices_v2
  FOR ALL USING (EXISTS (SELECT 1 FROM public.homes h WHERE h.id = home_id AND h.owner_id = auth.uid()));

CREATE POLICY appliances_owner_all ON public.appliances
  FOR ALL USING (EXISTS (
    SELECT 1 FROM public.devices_v2 d JOIN public.homes h ON h.id = d.home_id
    WHERE d.id = device_id AND h.owner_id = auth.uid()
  ));

CREATE POLICY appliance_states_owner_all ON public.appliance_states
  FOR ALL USING (EXISTS (
    SELECT 1 FROM public.appliances a JOIN public.devices_v2 d ON d.id = a.device_id
    JOIN public.homes h ON h.id = d.home_id WHERE a.id = appliance_id AND h.owner_id = auth.uid()
  ));

CREATE POLICY readings_owner_select ON public.readings
  FOR SELECT USING (EXISTS (SELECT 1 FROM public.homes h WHERE h.id = home_id AND h.owner_id = auth.uid()));

CREATE POLICY disaggregation_owner_select ON public.disaggregation_results
  FOR SELECT USING (EXISTS (
    SELECT 1 FROM public.readings r JOIN public.homes h ON h.id = r.home_id
    WHERE r.id = reading_id AND h.owner_id = auth.uid()
  ));

CREATE POLICY live_status_owner_select ON public.device_live_status
  FOR SELECT USING (EXISTS (SELECT 1 FROM public.homes h WHERE h.id = home_id AND h.owner_id = auth.uid()));

CREATE POLICY baseline_owner_select ON public.baseline_history
  FOR SELECT USING (EXISTS (
    SELECT 1 FROM public.devices_v2 d JOIN public.homes h ON h.id = d.home_id
    WHERE d.id = device_id AND h.owner_id = auth.uid()
  ));

CREATE POLICY flagged_owner_select ON public.flagged_readings
  FOR SELECT USING (EXISTS (SELECT 1 FROM public.homes h WHERE h.id = home_id AND h.owner_id = auth.uid()));

-- Verify both device and appliance belong to a home owned by auth.uid()
CREATE POLICY labels_owner_all ON public.labels
  FOR ALL USING (
    EXISTS (
      SELECT 1
      FROM public.homes h
      JOIN public.devices_v2 d ON d.home_id = h.id
      JOIN public.appliances a ON a.device_id = d.id
      WHERE h.id = labels.home_id
        AND h.owner_id = auth.uid()
        AND d.id = labels.device_id
        AND a.id = labels.appliance_id
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.homes h
      JOIN public.devices_v2 d ON d.home_id = h.id
      JOIN public.appliances a ON a.device_id = d.id
      WHERE h.id = labels.home_id
        AND h.owner_id = auth.uid()
        AND d.id = labels.device_id
        AND a.id = labels.appliance_id
    )
  );

-- Verify both device and appliance belong to a home owned by auth.uid()
CREATE POLICY ground_truth_owner_all ON public.ground_truth_events
  FOR ALL USING (
    EXISTS (
      SELECT 1
      FROM public.devices_v2 d
      JOIN public.homes h ON h.id = d.home_id
      JOIN public.appliances a ON a.device_id = d.id
      WHERE d.id = ground_truth_events.device_id
        AND h.owner_id = auth.uid()
        AND a.id = ground_truth_events.appliance_id
    )
  )
  WITH CHECK (
    EXISTS (
      SELECT 1
      FROM public.devices_v2 d
      JOIN public.homes h ON h.id = d.home_id
      JOIN public.appliances a ON a.device_id = d.id
      WHERE d.id = ground_truth_events.device_id
        AND h.owner_id = auth.uid()
        AND a.id = ground_truth_events.appliance_id
    )
  );

CREATE POLICY hourly_summaries_select ON public.hourly_summaries
  FOR SELECT USING (
    public.is_app_admin() OR EXISTS (SELECT 1 FROM public.homes h WHERE h.id = home_id AND h.owner_id = auth.uid())
  );

CREATE POLICY complaints_v2_select ON public.complaints_v2
  FOR SELECT USING (raised_by = auth.uid() OR assigned_to = auth.uid() OR public.is_app_admin());

CREATE POLICY complaints_v2_insert ON public.complaints_v2
  FOR INSERT WITH CHECK (
    raised_by = auth.uid() AND EXISTS (SELECT 1 FROM public.homes h WHERE h.id = home_id AND h.owner_id = auth.uid())
  );

CREATE POLICY complaints_v2_update ON public.complaints_v2
  FOR UPDATE USING (public.is_app_admin() OR (public.is_technician() AND assigned_to = auth.uid()))
  WITH CHECK (public.is_app_admin() OR (public.is_technician() AND assigned_to = auth.uid()));

CREATE POLICY area_alerts_select ON public.area_alerts
  FOR SELECT USING (
    public.is_app_admin() OR (status = 'approved' AND EXISTS (
      SELECT 1 FROM public.homes h WHERE h.owner_id = auth.uid() AND h.distribution_area = area_alerts.distribution_area
    ))
  );

CREATE POLICY area_alerts_admin_write ON public.area_alerts
  FOR ALL USING (public.is_app_admin()) WITH CHECK (public.is_app_admin());

-- Restrict gamification reads to own row or app_admin; prevent client manipulation of streak/multiplier
CREATE POLICY gamification_select ON public.user_gamification
  FOR SELECT USING (user_id = auth.uid() OR public.is_app_admin());

CREATE POLICY gamification_insert ON public.user_gamification
  FOR INSERT WITH CHECK (
    user_id = auth.uid() AND current_streak = 0 AND streak_multiplier = 1.0
  );

CREATE POLICY gamification_update ON public.user_gamification
  FOR UPDATE USING (user_id = auth.uid())
  WITH CHECK (
    user_id = auth.uid() AND current_streak = 0 AND streak_multiplier = 1.0
  );

CREATE POLICY points_select ON public.points
  FOR SELECT USING (
    user_id = auth.uid() OR EXISTS (SELECT 1 FROM public.homes h WHERE h.id = home_id AND h.owner_id = auth.uid())
  );

CREATE POLICY partner_rewards_read ON public.partner_rewards
  FOR SELECT TO authenticated USING (is_active = true OR public.is_app_admin());

CREATE POLICY notifications_owner_all ON public.notifications
  FOR ALL USING (user_id = auth.uid()) WITH CHECK (user_id = auth.uid());

CREATE POLICY audit_log_admin_select ON public.audit_log
  FOR SELECT USING (public.is_app_admin());

CREATE POLICY tariff_brackets_read ON public.tariff_brackets
  FOR SELECT TO authenticated USING (true);

-- 12. Scheduled Background Jobs (pg_cron)
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'ecowatt-hourly-rollup-25h') THEN
    PERFORM cron.unschedule('ecowatt-hourly-rollup-25h');
  END IF;
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'ecowatt-cleanup-readings-7d') THEN
    PERFORM cron.unschedule('ecowatt-cleanup-readings-7d');
  END IF;
  IF EXISTS (SELECT 1 FROM cron.job WHERE jobname = 'ecowatt-high-consumption-alerts') THEN
    PERFORM cron.unschedule('ecowatt-high-consumption-alerts');
  END IF;

  PERFORM cron.schedule(
    'ecowatt-hourly-rollup-25h',
    '5 * * * *',
    $cmd$SELECT public.rollup_hourly_summaries_25h();$cmd$
  );

  PERFORM cron.schedule(
    'ecowatt-cleanup-readings-7d',
    '15 3 * * *',
    $cmd$SELECT public.cleanup_old_readings_30d();$cmd$
  );

  PERFORM cron.schedule(
    'ecowatt-high-consumption-alerts',
    '20 * * * *',
    $cmd$SELECT public.check_high_consumption_alerts();$cmd$
  );
END;
$$;
