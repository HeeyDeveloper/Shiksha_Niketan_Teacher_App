-- ========================================================
-- RLS Fix: Allow Admin Access to System Settings
-- Migration: 20260306_fix_system_settings_rls.sql
-- ========================================================

-- Ensure RLS is enabled
ALTER TABLE public.system_settings ENABLE ROW LEVEL SECURITY;

-- Drop existing restricted policies
DROP POLICY IF EXISTS "Admins can manage settings" ON public.system_settings;
DROP POLICY IF EXISTS "Authenticated users can view settings" ON public.system_settings;

-- 1. Allow all authenticated users to view settings (required for apps to read config)
CREATE POLICY "Allow select for authenticated users" 
ON public.system_settings 
FOR SELECT 
TO authenticated 
USING (true);

-- 2. Allow admins to manage settings
-- We use a simpler check: check the role column in profiles
CREATE POLICY "Allow all for admins" 
ON public.system_settings 
FOR ALL 
TO authenticated 
USING (
  EXISTS (
    SELECT 1 FROM public.profiles 
    WHERE id = auth.uid() 
    AND role = 'admin'
  )
)
WITH CHECK (
  EXISTS (
    SELECT 1 FROM public.profiles 
    WHERE id = auth.uid() 
    AND role = 'admin'
  )
);

-- 3. Grant full permissions to service_role (for skip RLS in Edge Functions)
GRANT ALL ON TABLE public.system_settings TO service_role;
GRANT ALL ON TABLE public.system_settings TO postgres;
