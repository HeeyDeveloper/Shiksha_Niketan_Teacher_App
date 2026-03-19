-- Shiksha Niketan Staff Portal - Student & Finance Live Updates Fix
-- Run this in your Supabase SQL Editor to fix the issue where deleted students still show in the list

BEGIN;
  -- 1. Ensure the publication exists
  DO $$ 
  BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
      CREATE PUBLICATION supabase_realtime;
    END IF;
  EXCEPTION WHEN others THEN NULL;
  END $$;

  -- 2. Add Student-related tables to the live sync publication
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.students;                   EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.student_academic_records;    EXCEPTION WHEN others THEN NULL; END $$;
  
  -- 3. Add Finance-related tables for real-time balance and payment updates
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.fee_invoices;    EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.fee_payments;    EXCEPTION WHEN others THEN NULL; END $$;

  -- 4. Add Inventory-related tables for live stock and allocation updates
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.materials;                    EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.student_material_allocations; EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.material_transactions;        EXCEPTION WHEN others THEN NULL; END $$;

COMMIT;

-- Refresh schema cache
NOTIFY pgrst, 'reload schema';
