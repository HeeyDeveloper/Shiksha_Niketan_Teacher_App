-- Migration: Saturday & Holiday Shift Automation
-- Author: Antigravity
-- Date: 2026-03-02

-- 1. Rename existing assigned_shift_id to weekday_shift_id for clarity
DO $$ 
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name = 'profiles' AND column_name = 'assigned_shift_id') THEN
        ALTER TABLE public.profiles RENAME COLUMN assigned_shift_id TO weekday_shift_id;
    END IF;
END $$;

-- 2. Add Saturday and Holiday Working Shift support
ALTER TABLE public.profiles
ADD COLUMN IF NOT EXISTS saturday_shift_id UUID REFERENCES public.shifts(id),
ADD COLUMN IF NOT EXISTS holiday_working_shift_id UUID REFERENCES public.shifts(id),
ADD COLUMN IF NOT EXISTS shift_effective_from DATE DEFAULT CURRENT_DATE,
ADD COLUMN IF NOT EXISTS shift_effective_to DATE;

-- 3. Document columns
COMMENT ON COLUMN public.profiles.weekday_shift_id IS 'Standard shift for Monday through Friday';
COMMENT ON COLUMN public.profiles.saturday_shift_id IS 'Specific shift for Saturdays. Fallback to weekday_shift_id if NULL';
COMMENT ON COLUMN public.profiles.holiday_working_shift_id IS 'Specific shift for holidays/Sundays marked as Working in calendar';
COMMENT ON COLUMN public.profiles.shift_effective_from IS 'Date from which these shift assignments become active';
