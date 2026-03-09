-- ========================================================
-- Production-Grade Salary Slip Module (Pro Refactor)
-- Standardized for AI-Compatibility and Dynamic Branding
-- Author: Antigravity
-- ========================================================

-- 1. Create School Settings Table (Branding)
CREATE TABLE IF NOT EXISTS public.school_settings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    school_name TEXT NOT NULL DEFAULT 'Shiksha Niketan',
    address TEXT,
    email TEXT,
    phone TEXT,
    website TEXT,
    logo_url TEXT,
    updated_at TIMESTAMPTZ DEFAULT now()
);

-- Seed initial branding row if empty
INSERT INTO public.school_settings (id, school_name)
SELECT gen_random_uuid(), 'Shiksha Niketan'
WHERE NOT EXISTS (SELECT 1 FROM public.school_settings);

-- 2. Extend Profiles with naming/positioning fields
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS first_name TEXT;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS last_name TEXT;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS position TEXT;

-- Migration: Split full_name into first/last for existing users
UPDATE public.profiles 
SET first_name = split_part(full_name, ' ', 1),
    last_name = substr(full_name, strpos(full_name, ' ') + 1)
WHERE first_name IS NULL AND full_name IS NOT NULL;

-- 3. Create Relational Earnings & Deductions Tables
-- These tables store the line items for each slip
CREATE TABLE IF NOT EXISTS public.salary_earnings (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    salary_slip_id UUID NOT NULL REFERENCES public.salary_slips(id) ON DELETE CASCADE,
    category TEXT NOT NULL,
    amount NUMERIC(15,2) NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.salary_deductions (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    salary_slip_id UUID NOT NULL REFERENCES public.salary_slips(id) ON DELETE CASCADE,
    category TEXT NOT NULL,
    amount NUMERIC(15,2) NOT NULL DEFAULT 0,
    created_at TIMESTAMPTZ DEFAULT now()
);

-- 4. Enable Row Level Security
ALTER TABLE public.school_settings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.salary_earnings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.salary_deductions ENABLE ROW LEVEL SECURITY;

-- 5. RLS Policies
CREATE POLICY "school_settings_read" ON public.school_settings FOR SELECT USING (TRUE);
CREATE POLICY "school_settings_admin_all" ON public.school_settings FOR ALL USING (current_user_role() = 'admin');

CREATE POLICY "earnings_read" ON public.salary_earnings FOR SELECT USING (
    EXISTS (SELECT 1 FROM public.salary_slips s WHERE s.id = salary_slip_id AND (s.employee_id = auth.uid() OR current_user_role() = 'admin'))
);
CREATE POLICY "earnings_admin_all" ON public.salary_earnings FOR ALL USING (current_user_role() = 'admin');

CREATE POLICY "deductions_read" ON public.salary_deductions FOR SELECT USING (
    EXISTS (SELECT 1 FROM public.salary_slips s WHERE s.id = salary_slip_id AND (s.employee_id = auth.uid() OR current_user_role() = 'admin'))
);
CREATE POLICY "deductions_admin_all" ON public.salary_deductions FOR ALL USING (current_user_role() = 'admin');

-- 6. Indexes
CREATE INDEX IF NOT EXISTS idx_earnings_slip ON public.salary_earnings(salary_slip_id);
CREATE INDEX IF NOT EXISTS idx_deductions_slip ON public.salary_deductions(salary_slip_id);
