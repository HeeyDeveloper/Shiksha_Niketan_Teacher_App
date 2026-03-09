-- Shiksha Niketan Staff Portal - True Live Updates Fix
-- Run this in your Supabase SQL Editor to enable automatic UI refreshes

BEGIN;
  -- 1. Ensure the publication exists
  DO $$ 
  BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
      CREATE PUBLICATION supabase_realtime;
    END IF;
  EXCEPTION WHEN others THEN NULL;
  END $$;

  -- 2. Add missing core tables to the live sync publication
  -- We use a safe sub-block for each table to ignore errors if they are already added
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.shifts;    EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.profiles;  EXCEPTION WHEN others THEN NULL; END $$;

  -- 3. Verify other critical tables are included for a fully "Live" experience
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.attendance;         EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.leave_requests;     EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;      EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.penalty_appeals;    EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.salary_slips;       EXCEPTION WHEN others THEN NULL; END $$;

COMMIT;

-- Refresh schema cache
NOTIFY pgrst, 'reload schema';
