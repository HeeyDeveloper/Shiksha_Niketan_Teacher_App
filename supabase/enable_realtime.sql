-- Shiksha Niketan Staff Portal - Real-time Configuration
-- Ensures UI reflects deletions and updates immediately

-- 1. Check if the publication exists (usually created by Supabase)
-- 2. Add tables to the real-time publication if they aren't already there

DO $$ 
BEGIN
    IF NOT EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
        CREATE PUBLICATION supabase_realtime;
    END IF;
END $$;

ALTER PUBLICATION supabase_realtime ADD TABLE attendance;
ALTER PUBLICATION supabase_realtime ADD TABLE expenses;

-- ============================================================
-- NOTIFICATION REALTIME FIX
-- Run these in Supabase SQL Editor to enable push notifications
-- ============================================================

-- 1. Enable Realtime for the notifications table (THE CRITICAL FIX)
ALTER PUBLICATION supabase_realtime ADD TABLE notifications;

-- 2. Add target_role column for role-based filtering (admin/teacher)
ALTER TABLE notifications ADD COLUMN IF NOT EXISTS target_role TEXT DEFAULT NULL;

-- 3. Verify the publication includes notifications:
-- SELECT * FROM pg_publication_tables WHERE pubname = 'supabase_realtime';

-- Note: If a table is already in the publication, you'll get an error.
-- Use this pattern to safely re-add:
-- ALTER PUBLICATION supabase_realtime DROP TABLE notifications;
-- ALTER PUBLICATION supabase_realtime ADD TABLE notifications;

-- ============================================================
-- CLASS FEE EXTRAS  (run in Supabase SQL Editor)
-- Allows admins to define extra custom charges per class
-- ============================================================

CREATE TABLE IF NOT EXISTS class_fee_extras (
  id         UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
  class_name TEXT         NOT NULL,
  charge_name TEXT        NOT NULL,
  amount      NUMERIC      NOT NULL DEFAULT 0,
  charge_type TEXT         NOT NULL DEFAULT 'one_time', -- 'one_time' or 'monthly'
  created_at  TIMESTAMPTZ  DEFAULT NOW()
);

ALTER PUBLICATION supabase_realtime ADD TABLE class_fee_extras;
ALTER PUBLICATION supabase_realtime ADD TABLE campus_events;
ALTER PUBLICATION supabase_realtime ADD TABLE event_types;

