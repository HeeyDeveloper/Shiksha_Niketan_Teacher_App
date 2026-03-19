-- ========================================================
-- Enable Realtime for Staff Portal Modules
-- Fixes: Leave requests and Appeals not auto-refreshing
-- ========================================================

BEGIN;
  -- Add tables to supabase_realtime publication
  -- (Handling cases where publication might not exist or tables already added)
  
  DO $$ 
  BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
      CREATE PUBLICATION supabase_realtime;
    END IF;
  EXCEPTION WHEN others THEN NULL;
  END $$;

  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.leave_requests;  EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.leave_balances;  EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.penalty_appeals; EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;   EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.salaries;        EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.salary_slips;     EXCEPTION WHEN others THEN NULL; END $$;

COMMIT;

-- Refresh schema cache
NOTIFY pgrst, 'reload schema';
