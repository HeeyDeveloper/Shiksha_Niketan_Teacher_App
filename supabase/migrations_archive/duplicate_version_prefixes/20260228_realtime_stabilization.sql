-- Shiksha Niketan Staff Portal - Parent & Student Realtime Stabilization
-- Run this in your Supabase SQL Editor to fix "Not Live" issues

BEGIN;

-- 1. Ensure the publication exists
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;
EXCEPTION WHEN others THEN NULL;
END $$;

-- 2. Set REPLICA IDENTITY FULL
-- This is CRITICAL for UPDATE/DELETE events to be broadcasted with full row data
ALTER TABLE public.parents REPLICA IDENTITY FULL;
ALTER TABLE public.students REPLICA IDENTITY FULL;
ALTER TABLE public.student_academic_records REPLICA IDENTITY FULL;

-- 3. Safely add tables to the publication
DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.parents;                   EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.students;                  EXCEPTION WHEN others THEN NULL; END $$;
DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.student_academic_records;   EXCEPTION WHEN others THEN NULL; END $$;

-- 4. Ensure RLS allows the 'anon' role to see changes (Realtime often uses anon context)
-- If policies are restrictive, Realtime won't broadcast to unauthenticated/anon listeners
DO $$ 
BEGIN
    -- Check if parent select policy exists, if not, create a basic one
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'parents' AND policyname = 'Allow Select for All') THEN
        CREATE POLICY "Allow Select for All" ON public.parents FOR SELECT USING (true);
    END IF;

    -- Same for students
    IF NOT EXISTS (SELECT 1 FROM pg_policies WHERE tablename = 'students' AND policyname = 'Allow Select for All') THEN
        CREATE POLICY "Allow Select for All" ON public.students FOR SELECT USING (true);
    END IF;
EXCEPTION WHEN others THEN NULL;
END $$;

COMMIT;

-- Refresh schema cache
NOTIFY pgrst, 'reload schema';
