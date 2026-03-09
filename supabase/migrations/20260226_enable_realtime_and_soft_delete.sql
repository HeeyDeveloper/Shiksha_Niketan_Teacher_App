-- ========================================================
-- Enable Realtime and Standardize Soft Delete
-- Fixes: Auto-refresh not working & Transport deletion failure
-- ========================================================

-- 1. Ensure status column exists for soft deletes
-- (Most of these already exist based on StudentListScreen checks)
ALTER TABLE public.transport_locations ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'active';
ALTER TABLE public.global_items ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'active';
ALTER TABLE public.class_fee_config ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'active';
ALTER TABLE public.class_fee_extras ADD COLUMN IF NOT EXISTS status TEXT DEFAULT 'active';

-- 2. Enable Supabase Realtime for these tables
BEGIN;
  DO $$ 
  BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
      CREATE PUBLICATION supabase_realtime;
    END IF;
  EXCEPTION WHEN others THEN NULL;
  END $$;

  -- Add tables to publication if not already there
  -- We use a safe sub-block for each table
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.class_fee_config;   EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.class_fee_extras;   EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.transport_locations; EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.global_items;       EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.fee_categories;     EXCEPTION WHEN others THEN NULL; END $$;
  DO $$ BEGIN ALTER PUBLICATION supabase_realtime ADD TABLE public.fee_category_items; EXCEPTION WHEN others THEN NULL; END $$;
COMMIT;

-- Refresh the schema cache
NOTIFY pgrst, 'reload schema';
