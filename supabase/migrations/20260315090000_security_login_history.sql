-- Security: User login history tracking
-- - Records each successful login with device/platform and timestamp
-- - Adds indexes for audit queries
-- - Enables RLS so users see only their own history; admins see all

CREATE TABLE IF NOT EXISTS public.user_login_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  auth_method TEXT NOT NULL DEFAULT 'password',
  device_label TEXT NOT NULL,
  platform TEXT NOT NULL,
  login_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb
);

CREATE INDEX IF NOT EXISTS idx_user_login_history_user_login_at
  ON public.user_login_history(user_id, login_at DESC);

CREATE INDEX IF NOT EXISTS idx_user_login_history_login_at
  ON public.user_login_history(login_at DESC);

ALTER TABLE public.user_login_history ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_login_history'
      AND policyname = 'user_login_history_self_read'
  ) THEN
    CREATE POLICY "user_login_history_self_read" ON public.user_login_history
      FOR SELECT TO authenticated
      USING (user_id = auth.uid());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_login_history'
      AND policyname = 'user_login_history_admin_read'
  ) THEN
    CREATE POLICY "user_login_history_admin_read" ON public.user_login_history
      FOR SELECT TO authenticated
      USING (public.current_user_role() = 'admin');
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'user_login_history'
      AND policyname = 'user_login_history_self_insert'
  ) THEN
    CREATE POLICY "user_login_history_self_insert" ON public.user_login_history
      FOR INSERT TO authenticated
      WITH CHECK (user_id = auth.uid() OR public.current_user_role() = 'admin');
  END IF;
END$$;

