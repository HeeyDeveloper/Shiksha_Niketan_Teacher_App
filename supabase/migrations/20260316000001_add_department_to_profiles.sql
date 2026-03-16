-- Add department column to profiles table
ALTER TABLE public.profiles 
ADD COLUMN IF NOT EXISTS department TEXT;

-- Update existing profiles with a default value if needed (optional)
-- UPDATE public.profiles SET department = 'Academic' WHERE department IS NULL;

-- Ensure RLS policies are up to date (usually they apply to the whole table)
-- COMMENT ON COLUMN public.profiles.department IS 'Department of the staff member (e.g., Academic, Administrative, etc.)';
