-- Shiksha Niketan Staff Portal - Fix Realtime Channel Errors
-- Resets the publication for events and event types to ensure server-side alignment.

DO $$ 
BEGIN
    -- 1. Ensure the publication exists
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;
END $$;

-- 2. Safely re-add tables to the publication
-- This pattern ensures the table is freshly registered even if it was partially bugged.

-- Events Table
DO $$ 
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'campus_events') THEN
        ALTER PUBLICATION supabase_realtime DROP TABLE campus_events;
    END IF;
    ALTER PUBLICATION supabase_realtime ADD TABLE campus_events;
END $$;

-- Event Types Table
DO $$ 
BEGIN
    IF EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND tablename = 'event_types') THEN
        ALTER PUBLICATION supabase_realtime DROP TABLE event_types;
    END IF;
    ALTER PUBLICATION supabase_realtime ADD TABLE event_types;
END $$;

-- 3. Verify (Run this manually in SQL Editor to see current state)
-- SELECT * FROM pg_publication_tables WHERE pubname = 'supabase_realtime';
