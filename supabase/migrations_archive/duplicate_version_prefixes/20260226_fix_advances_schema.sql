-- Standardize salary_advances schema to fix loading hang
-- The Flutter code expects 'requested_at' (TIMESTAMPTZ) but schema has 'requested_on' (DATE)

ALTER TABLE public.salary_advances RENAME COLUMN requested_on TO requested_at;
-- If it was a DATE, convert to TIMESTAMPTZ
ALTER TABLE public.salary_advances ALTER COLUMN requested_at TYPE TIMESTAMPTZ USING requested_at::TIMESTAMPTZ;
ALTER TABLE public.salary_advances ALTER COLUMN requested_at SET DEFAULT NOW();

-- Standardize approve_at / approved_at (code uses approved_at)
-- Checked migrations: 20260226_erp_upgrade.sql had approved_at, 20260226_rls_and_indexes.sql had nothing or different names
-- Standardizing on 'approved_at' as per salary_advances_screen.dart:87
DO $$ 
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='approved_on') THEN
    ALTER TABLE public.salary_advances RENAME COLUMN approved_on TO approved_at;
  END IF;
END $$;

-- Standardize deducted_on / deducted_at / deducted_month
-- salary_advances_screen.dart doesn't use it yet but let's keep it consistent
DO $$ 
BEGIN
  IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='deducted_month') THEN
    ALTER TABLE public.salary_advances RENAME COLUMN deducted_month TO deducted_at;
    ALTER TABLE public.salary_advances ALTER COLUMN deducted_at TYPE TIMESTAMPTZ USING deducted_at::TIMESTAMPTZ;
  ELSIF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='deducted_on') THEN
    ALTER TABLE public.salary_advances RENAME COLUMN deducted_on TO deducted_at;
    ALTER TABLE public.salary_advances ALTER COLUMN deducted_at TYPE TIMESTAMPTZ USING deducted_at::TIMESTAMPTZ;
  END IF;
END $$;
