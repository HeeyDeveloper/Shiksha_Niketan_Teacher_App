-- Shiksha Niketan Staff Portal - Parent Management & Realtime Stabilization
-- Run this in your Supabase SQL Editor to fix "Not Live" and "Foreign Key Constraint" errors

BEGIN;

-- 1. Ensure the publication exists and contains the parents table
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;
EXCEPTION WHEN others THEN NULL;
END $$;

-- 2. Set REPLICA IDENTITY FULL for detailed change data
-- This ensures that when a row is updated or deleted, the full old row is available in the stream
ALTER TABLE public.parents REPLICA IDENTITY FULL;
ALTER TABLE public.students REPLICA IDENTITY FULL;
ALTER TABLE public.student_academic_records REPLICA IDENTITY FULL;

-- 3. Idempotently add tables to the publication
DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.parents;                   EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.students;                  EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.student_academic_records;   EXCEPTION WHEN others THEN NULL; END $$;

-- 4. Fix Foreign Key Constraints for seamless deletion (ON DELETE CASCADE)
-- We drop and recreate constraints to ensure they are set to CASCADE

-- students -> parents
ALTER TABLE public.students DROP CONSTRAINT IF EXISTS students_parent_id_fkey;
ALTER TABLE public.students ADD CONSTRAINT students_parent_id_fkey 
    FOREIGN KEY (parent_id) REFERENCES public.parents(id) ON DELETE CASCADE;

-- student_academic_records -> students
ALTER TABLE public.student_academic_records DROP CONSTRAINT IF EXISTS student_academic_records_student_id_fkey;
ALTER TABLE public.student_academic_records ADD CONSTRAINT student_academic_records_student_id_fkey 
    FOREIGN KEY (student_id) REFERENCES public.students(id) ON DELETE CASCADE;

-- fee_invoices -> students
ALTER TABLE public.fee_invoices DROP CONSTRAINT IF EXISTS fee_invoices_student_id_fkey;
ALTER TABLE public.fee_invoices ADD CONSTRAINT fee_invoices_student_id_fkey 
    FOREIGN KEY (student_id) REFERENCES public.students(id) ON DELETE CASCADE;

-- fee_payments -> students
ALTER TABLE public.fee_payments DROP CONSTRAINT IF EXISTS fee_payments_student_id_fkey;
ALTER TABLE public.fee_payments ADD CONSTRAINT fee_payments_student_id_fkey 
    FOREIGN KEY (student_id) REFERENCES public.students(id) ON DELETE CASCADE;

-- student_material_allocations -> students
ALTER TABLE public.student_material_allocations DROP CONSTRAINT IF EXISTS student_material_allocations_student_id_fkey;
ALTER TABLE public.student_material_allocations ADD CONSTRAINT student_material_allocations_student_id_fkey 
    FOREIGN KEY (student_id) REFERENCES public.students(id) ON DELETE CASCADE;

COMMIT;

-- Refresh schema cache
NOTIFY pgrst, 'reload schema';
