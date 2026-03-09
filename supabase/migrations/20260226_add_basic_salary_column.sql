-- ========================================================
-- Add basic_salary to Profiles Table
-- Fixes: Could not find the 'basic_salary' column of 'profiles'
-- ========================================================

ALTER TABLE public.profiles 
ADD COLUMN IF NOT EXISTS basic_salary NUMERIC(15,2) DEFAULT 0;

-- Refresh the schema cache
NOTIFY pgrst, 'reload schema';
