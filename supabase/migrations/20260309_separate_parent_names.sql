-- Migration: Separate Father and Mother names
-- Target: parents and students tables

-- 1. Update parents table
ALTER TABLE public.parents ADD COLUMN IF NOT EXISTS father_name TEXT;
ALTER TABLE public.parents ADD COLUMN IF NOT EXISTS mother_name TEXT;

-- Migrate existing data if parent_name exists
DO $$ 
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='parents' AND column_name='parent_name') THEN
        UPDATE public.parents SET father_name = parent_name WHERE father_name IS NULL;
    END IF;
END $$;

-- 2. Update students table
-- Note: students already has father_name in some contexts (it's added in migration 20260226_automated_fee_system_step1 via some other migration or original schema)
-- Let's ensure mother_name is there.
ALTER TABLE public.students ADD COLUMN IF NOT EXISTS mother_name TEXT;

-- Migrate existing father_name if needed (usually it's already there)
-- ALTER TABLE public.students ADD COLUMN IF NOT EXISTS father_name TEXT; 

-- 3. Cleanup: We keep parent_name in parents table for backward compatibility if needed, but it should eventually be deprecated.
