-- ============================================================
-- School ERP Full Upgrade – DB Migrations
-- Run this entire file in Supabase SQL Editor
-- ============================================================

-- ─── 1. Extend salaries table ─────────────────────────────
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS salary_type    TEXT          DEFAULT 'monthly';
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS hourly_rate    NUMERIC(10,2) DEFAULT 0;
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS daily_rate     NUMERIC(10,2) DEFAULT 0;
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS effective_date DATE;
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS is_locked      BOOLEAN       DEFAULT FALSE;
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS bonus          NUMERIC(10,2) DEFAULT 0;
ALTER TABLE salaries ADD COLUMN IF NOT EXISTS advance_deduction NUMERIC(10,2) DEFAULT 0;

-- ─── 2. Salary advances ───────────────────────────────────
CREATE TABLE IF NOT EXISTS salary_advances (
  id           UUID         PRIMARY KEY DEFAULT gen_random_uuid(),
  teacher_id   UUID         REFERENCES profiles(id) ON DELETE CASCADE,
  amount       NUMERIC(10,2) NOT NULL,
  reason       TEXT,
  status       TEXT         NOT NULL DEFAULT 'pending', -- pending, approved, rejected, deducted
  requested_at TIMESTAMPTZ  DEFAULT NOW(),
  approved_at  TIMESTAMPTZ,
  approved_by  UUID         REFERENCES profiles(id),
  deducted_month DATE,
  created_at   TIMESTAMPTZ  DEFAULT NOW()
);

-- ─── 3. Broadcast messages ────────────────────────────────
CREATE TABLE IF NOT EXISTS broadcast_messages (
  id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  title          TEXT        NOT NULL,
  message        TEXT        NOT NULL,
  target_type    TEXT        DEFAULT 'all',    -- 'all','teacher','staff'
  priority       TEXT        DEFAULT 'normal', -- 'normal','high','urgent'
  attachment_url TEXT,
  created_by     UUID        REFERENCES profiles(id),
  scheduled_at   TIMESTAMPTZ,
  created_at     TIMESTAMPTZ DEFAULT NOW()
);

-- ─── 4. Broadcast receipts ───────────────────────────────
CREATE TABLE IF NOT EXISTS broadcast_receipts (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  broadcast_id UUID        REFERENCES broadcast_messages(id) ON DELETE CASCADE,
  staff_id     UUID        REFERENCES profiles(id) ON DELETE CASCADE,
  is_read      BOOLEAN     DEFAULT FALSE,
  read_at      TIMESTAMPTZ,
  delivered_at TIMESTAMPTZ DEFAULT NOW()
);

-- ─── 5. Add to realtime publication ──────────────────────
DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE salary_advances;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE broadcast_messages;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE broadcast_receipts;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- ─── 6. pg_cron jobs ─────────────────────────────────────
-- ⚠ DO NOT RUN THIS SECTION YET.
-- First enable pg_cron:  Dashboard → Database → Extensions → pg_cron → Enable
-- Then run the separate file: supabase/migrations/20260226_cron_jobs.sql
