-- SUPERSEDED: Do not run on new databases. Canonical schema lives in 003_ecowatt_v2_architecture.sql.
-- EcoWatt 002 — complaint internal notes (PROPOSED)
--
-- Requires database-owner approval before it is applied to any Supabase project.
-- This file is not applied by the app. Do not run it against production
-- until reviewed.
--
-- Why this exists
-- ---------------
-- 001 stores internal text in public.complaints.resolution_notes and comments
-- that RLS hides it from residents. PostgreSQL RLS is row-level, not
-- column-level. Policy complaints_select allows
--   user_id = auth.uid() OR public.is_admin()
-- so a resident session can run:
--   select resolution_notes from public.complaints where user_id = auth.uid();
-- and receive the internal text. Hiding the field in Flutter does not help.
--
-- What this migration does
-- ------------------------
-- 1. Creates public.complaint_internal_notes (admin-only RLS, all commands).
-- 2. Copies existing complaints.resolution_notes into that table.
-- 3. Drops complaints.resolution_notes so the column cannot be selected.
-- 4. Keeps complaints.resident_visible_response on the complaint row.
-- 5. Stops a resident insert from forging status, assignee, or the
--    resident-visible response (those stay admin-controlled).
--
-- What it does not change
-- -----------------------
-- Complaint submission, status values, complaint_status_history (including
-- the existing is_internal filter), or administrator UPDATE of complaints.
--
-- After approval, apply only this file on a database that already has 001.
-- Verify with supabase/tests/verify_complaint_privacy.sql on a non-production
-- database before trusting it.

CREATE TABLE IF NOT EXISTS public.complaint_internal_notes (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  complaint_id UUID NOT NULL REFERENCES public.complaints(id) ON DELETE CASCADE,
  author_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
  body TEXT NOT NULL CHECK (length(btrim(body)) > 0),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_complaint_internal_notes_complaint
  ON public.complaint_internal_notes (complaint_id, created_at);

-- Copy legacy column when it still exists. Safe to re-run only before DROP.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'complaints'
      AND column_name = 'resolution_notes'
  ) THEN
    INSERT INTO public.complaint_internal_notes (complaint_id, body)
    SELECT c.id, btrim(c.resolution_notes)
    FROM public.complaints c
    WHERE c.resolution_notes IS NOT NULL
      AND btrim(c.resolution_notes) <> ''
      AND NOT EXISTS (
        SELECT 1
        FROM public.complaint_internal_notes n
        WHERE n.complaint_id = c.id
          AND n.body = btrim(c.resolution_notes)
      );

    ALTER TABLE public.complaints DROP COLUMN resolution_notes;
  END IF;
END $$;

ALTER TABLE public.complaint_internal_notes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.complaint_internal_notes FORCE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS internal_notes_admin_select ON public.complaint_internal_notes;
CREATE POLICY internal_notes_admin_select
  ON public.complaint_internal_notes
  FOR SELECT
  USING (public.is_admin());

DROP POLICY IF EXISTS internal_notes_admin_insert ON public.complaint_internal_notes;
CREATE POLICY internal_notes_admin_insert
  ON public.complaint_internal_notes
  FOR INSERT
  WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS internal_notes_admin_update ON public.complaint_internal_notes;
CREATE POLICY internal_notes_admin_update
  ON public.complaint_internal_notes
  FOR UPDATE
  USING (public.is_admin())
  WITH CHECK (public.is_admin());

DROP POLICY IF EXISTS internal_notes_admin_delete ON public.complaint_internal_notes;
CREATE POLICY internal_notes_admin_delete
  ON public.complaint_internal_notes
  FOR DELETE
  USING (public.is_admin());

-- PostgREST roles. RLS, not the grant, decides who sees rows.
-- anon receives no privileges on this table.
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'authenticated') THEN
    EXECUTE 'REVOKE ALL ON TABLE public.complaint_internal_notes FROM PUBLIC, anon, authenticated';
    EXECUTE 'GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.complaint_internal_notes TO authenticated';
  END IF;
END $$;

-- Resident inserts must not set workflow fields that only administrators own.
CREATE OR REPLACE FUNCTION public.complaints_resident_insert_guard()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NOT NULL AND NOT public.is_admin() THEN
    NEW.status := 'submitted';
    NEW.assigned_admin_id := NULL;
    NEW.resident_visible_response := NULL;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS complaints_resident_insert_guard ON public.complaints;
CREATE TRIGGER complaints_resident_insert_guard
  BEFORE INSERT ON public.complaints
  FOR EACH ROW
  EXECUTE FUNCTION public.complaints_resident_insert_guard();
