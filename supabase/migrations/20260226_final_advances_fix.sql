-- ========================================================
-- Final Fix for Salary Advances: Schema & RLS
-- Ensures columns match Flutter code and Admin can Approve/Reject
-- ========================================================

-- 1. Ensure columns exist and match expected names/types
DO $$ 
BEGIN
    -- Ensure requested_at exists
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='requested_at') THEN
        IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='requested_on') THEN
            ALTER TABLE public.salary_advances RENAME COLUMN requested_on TO requested_at;
        ELSE
            ALTER TABLE public.salary_advances ADD COLUMN requested_at TIMESTAMPTZ DEFAULT NOW();
        END IF;
    END IF;
    ALTER TABLE public.salary_advances ALTER COLUMN requested_at TYPE TIMESTAMPTZ USING requested_at::TIMESTAMPTZ;

    -- Ensure approved_at exists (CRITICAL FIX)
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='approved_at') THEN
        IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='approved_on') THEN
            ALTER TABLE public.salary_advances RENAME COLUMN approved_on TO approved_at;
        ELSE
            ALTER TABLE public.salary_advances ADD COLUMN approved_at TIMESTAMPTZ;
        END IF;
    END IF;
    ALTER TABLE public.salary_advances ALTER COLUMN approved_at TYPE TIMESTAMPTZ USING approved_at::TIMESTAMPTZ;

    -- Ensure approved_by exists
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='approved_by') THEN
        ALTER TABLE public.salary_advances ADD COLUMN approved_by UUID REFERENCES public.profiles(id);
    END IF;

    -- Ensure deducted_at exists
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='deducted_at') THEN
         IF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='deducted_on') THEN
            ALTER TABLE public.salary_advances RENAME COLUMN deducted_on TO deducted_at;
        ELSIF EXISTS (SELECT 1 FROM information_schema.columns WHERE table_name='salary_advances' AND column_name='deducted_month') THEN
            ALTER TABLE public.salary_advances RENAME COLUMN deducted_month TO deducted_at;
        ELSE
            ALTER TABLE public.salary_advances ADD COLUMN deducted_at TIMESTAMPTZ;
        END IF;
    END IF;
END $$;

-- 2. Hardening RLS Policies
-- Use casting to handle potential Enum vs Text comparison issues
CREATE OR REPLACE FUNCTION public.current_user_role_text()
RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT role::TEXT FROM public.profiles WHERE id = auth.uid()
$$;

DROP POLICY IF EXISTS "advances_admin_all" ON public.salary_advances;
CREATE POLICY "advances_admin_all" ON public.salary_advances
  FOR ALL USING (public.current_user_role_text() = 'admin');

DROP POLICY IF EXISTS "notif_admin_all" ON public.notifications;
CREATE POLICY "notif_admin_all" ON public.notifications
  FOR ALL USING (public.current_user_role_text() = 'admin');

-- Ensure notifications can be read by users
DROP POLICY IF EXISTS "notif_self_read" ON public.notifications;
CREATE POLICY "notif_self_read" ON public.notifications
  FOR SELECT USING (user_id = auth.uid());
