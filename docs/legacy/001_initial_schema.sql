-- SUPERSEDED: Do not run on new databases. Canonical schema lives in 003_ecowatt_v2_architecture.sql.
-- EcoWatt initial schema
-- Apply via Supabase SQL editor or CLI: supabase db push
-- Never put service-role keys in client code.

-- ---------------------------------------------------------------------------
-- Profiles (extends auth.users)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
  id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email TEXT NOT NULL,
  full_name TEXT,
  role TEXT NOT NULL DEFAULT 'resident'
    CHECK (role IN ('resident', 'admin')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_profiles_role ON public.profiles(role);

-- Auto-create profile on signup
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, email, full_name, role)
  VALUES (
    NEW.id,
    NEW.email,
    COALESCE(NEW.raw_user_meta_data->>'full_name', ''),
    'resident'  -- role is NEVER taken from client input
  );
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- ---------------------------------------------------------------------------
-- Devices
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.devices (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_key TEXT UNIQUE NOT NULL,  -- hardware identifier
  user_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  name TEXT,
  status TEXT DEFAULT 'unknown',
  last_seen_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_devices_user ON public.devices(user_id);

-- ---------------------------------------------------------------------------
-- Telemetry readings
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.telemetry_readings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  device_id UUID NOT NULL REFERENCES public.devices(id) ON DELETE CASCADE,
  user_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  measured_at TIMESTAMPTZ NOT NULL,
  current_amps REAL,
  voltage_volts REAL,
  power_watts REAL,
  energy_kwh REAL,
  is_calculated BOOLEAN NOT NULL DEFAULT false,
  data_quality TEXT,
  status TEXT,
  received_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CONSTRAINT telemetry_measured_at_reasonable
    CHECK (measured_at > '2020-01-01'::timestamptz AND measured_at < now() + interval '1 hour')
);

CREATE INDEX IF NOT EXISTS idx_telemetry_device_time
  ON public.telemetry_readings(device_id, measured_at DESC);
CREATE INDEX IF NOT EXISTS idx_telemetry_user_time
  ON public.telemetry_readings(user_id, measured_at DESC);

-- ---------------------------------------------------------------------------
-- Recommendations
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.recommendations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  title TEXT NOT NULL,
  reason TEXT NOT NULL,
  action TEXT NOT NULL,
  priority TEXT NOT NULL DEFAULT 'medium'
    CHECK (priority IN ('high', 'medium', 'low')),
  related_metric TEXT,
  related_value REAL,
  baseline_comparison TEXT,
  rule_id TEXT,
  acknowledged BOOLEAN NOT NULL DEFAULT false,
  completed BOOLEAN NOT NULL DEFAULT false,
  acknowledged_at TIMESTAMPTZ,
  completed_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_recommendations_user
  ON public.recommendations(user_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- Alerts
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.alerts (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  type TEXT NOT NULL,
  title TEXT NOT NULL,
  message TEXT NOT NULL,
  is_read BOOLEAN NOT NULL DEFAULT false,
  related_entity_id UUID,
  related_entity_type TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_alerts_user
  ON public.alerts(user_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- Complaints
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.complaints (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  reference_number TEXT UNIQUE NOT NULL,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  category TEXT NOT NULL,
  title TEXT NOT NULL,
  description TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'submitted'
    CHECK (status IN ('submitted', 'under_review', 'in_progress', 'resolved', 'rejected', 'closed')),
  assigned_admin_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  resolution_notes TEXT,           -- VULNERABLE: row RLS does not hide this column from the owner. See 002_complaint_internal_notes.sql (proposed; do not treat as fixed until applied and verified).
  resident_visible_response TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ
);

CREATE INDEX IF NOT EXISTS idx_complaints_user ON public.complaints(user_id);
CREATE INDEX IF NOT EXISTS idx_complaints_status ON public.complaints(status);

CREATE TABLE IF NOT EXISTS public.complaint_status_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  complaint_id UUID NOT NULL REFERENCES public.complaints(id) ON DELETE CASCADE,
  from_status TEXT,
  to_status TEXT NOT NULL,
  changed_by UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  note TEXT,
  is_internal BOOLEAN NOT NULL DEFAULT false,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_complaint_history
  ON public.complaint_status_history(complaint_id, created_at);

-- ---------------------------------------------------------------------------
-- Helper: is_admin()
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND role = 'admin'
  );
$$;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.devices ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.telemetry_readings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.recommendations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.alerts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.complaints ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.complaint_status_history ENABLE ROW LEVEL SECURITY;

-- Profiles
CREATE POLICY profiles_select_own ON public.profiles
  FOR SELECT USING (id = auth.uid() OR public.is_admin());
CREATE POLICY profiles_update_own ON public.profiles
  FOR UPDATE USING (id = auth.uid())
  WITH CHECK (
    id = auth.uid()
    AND role = (SELECT role FROM public.profiles WHERE id = auth.uid())
    -- users cannot escalate their own role
  );

-- Devices: residents see own; admins see all
CREATE POLICY devices_select ON public.devices
  FOR SELECT USING (user_id = auth.uid() OR public.is_admin());

-- Telemetry: residents see own; admins see all
CREATE POLICY telemetry_select ON public.telemetry_readings
  FOR SELECT USING (user_id = auth.uid() OR public.is_admin());
-- Inserts only via service role / edge function (no public insert policy)

-- Recommendations
CREATE POLICY recommendations_select ON public.recommendations
  FOR SELECT USING (user_id = auth.uid() OR public.is_admin());
CREATE POLICY recommendations_update_own ON public.recommendations
  FOR UPDATE USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- Alerts
CREATE POLICY alerts_select ON public.alerts
  FOR SELECT USING (user_id = auth.uid() OR public.is_admin());
CREATE POLICY alerts_update_own ON public.alerts
  FOR UPDATE USING (user_id = auth.uid())
  WITH CHECK (user_id = auth.uid());

-- Complaints
CREATE POLICY complaints_select ON public.complaints
  FOR SELECT USING (user_id = auth.uid() OR public.is_admin());
CREATE POLICY complaints_insert_own ON public.complaints
  FOR INSERT WITH CHECK (user_id = auth.uid());
CREATE POLICY complaints_update_admin ON public.complaints
  FOR UPDATE USING (public.is_admin());

-- Status history: residents see non-internal only; admins see all
CREATE POLICY history_select ON public.complaint_status_history
  FOR SELECT USING (
    public.is_admin()
    OR (
      NOT is_internal
      AND EXISTS (
        SELECT 1 FROM public.complaints c
        WHERE c.id = complaint_id AND c.user_id = auth.uid()
      )
    )
  );
CREATE POLICY history_insert_admin ON public.complaint_status_history
  FOR INSERT WITH CHECK (public.is_admin());

-- ---------------------------------------------------------------------------
-- Assign initial admin (run once manually, replace email):
-- UPDATE public.profiles SET role = 'admin' WHERE email = 'your-admin@example.com';
-- ---------------------------------------------------------------------------
