-- ============================================================
-- School ERP – RLS Policies, Indexes & New Tables
-- Run AFTER 20260226_erp_upgrade.sql (already included below for safety)
-- ============================================================

-- ─── HELPER: get current user role ───────────────────────────
CREATE OR REPLACE FUNCTION public.current_user_role()
RETURNS TEXT LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT role FROM public.profiles WHERE id = auth.uid()
$$;

-- ======================================================
-- IDEMPOTENT TABLE DEFINITIONS
-- ======================================================

-- Notifications
CREATE TABLE IF NOT EXISTS public.notifications (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID        REFERENCES public.profiles(id) ON DELETE CASCADE,
  title        TEXT        NOT NULL,
  message      TEXT        NOT NULL,
  type         TEXT        DEFAULT 'general',
  is_read      BOOLEAN     DEFAULT FALSE,
  created_at   TIMESTAMPTZ DEFAULT NOW()
);

-- Broadcast Messages
CREATE TABLE IF NOT EXISTS public.broadcast_messages (
  id             UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  title          TEXT        NOT NULL,
  message        TEXT        NOT NULL,
  target_type    TEXT        DEFAULT 'all',
  priority       TEXT        DEFAULT 'normal',
  attachment_url TEXT,
  created_by     UUID        REFERENCES public.profiles(id),
  scheduled_at   TIMESTAMPTZ,
  created_at     TIMESTAMPTZ DEFAULT NOW()
);

-- Broadcast Receipts
CREATE TABLE IF NOT EXISTS public.broadcast_receipts (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  broadcast_id UUID        REFERENCES public.broadcast_messages(id) ON DELETE CASCADE,
  staff_id     UUID        REFERENCES public.profiles(id) ON DELETE CASCADE,
  is_read      BOOLEAN     DEFAULT FALSE,
  read_at      TIMESTAMPTZ,
  delivered_at TIMESTAMPTZ DEFAULT NOW()
);

-- Leave Requests
CREATE TABLE IF NOT EXISTS public.leave_requests (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID        REFERENCES public.profiles(id) ON DELETE CASCADE,
  leave_type   TEXT        NOT NULL,
  start_date   DATE        NOT NULL,
  end_date     DATE        NOT NULL,
  reason       TEXT,
  status       TEXT        NOT NULL DEFAULT 'pending', -- pending, approved, rejected
  approved_by  UUID        REFERENCES public.profiles(id),
  created_at   TIMESTAMPTZ DEFAULT NOW()
);

-- Leave Balances
CREATE TABLE IF NOT EXISTS public.leave_balances (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID        REFERENCES public.profiles(id) ON DELETE CASCADE,
  type         TEXT        NOT NULL,
  balance      NUMERIC     DEFAULT 0,
  last_updated TIMESTAMPTZ DEFAULT NOW(),
  UNIQUE(user_id, type)
);

-- Fee Payments
CREATE TABLE IF NOT EXISTS public.fee_payments (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  student_id   UUID        NOT NULL, -- assuming students table exists
  amount_paid  NUMERIC     NOT NULL,
  payment_date DATE        DEFAULT CURRENT_DATE,
  payment_method TEXT,
  status       TEXT        DEFAULT 'success',
  created_at   TIMESTAMPTZ DEFAULT NOW()
);

-- Audit Logs
CREATE TABLE IF NOT EXISTS public.audit_logs (
  id           UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      UUID        REFERENCES public.profiles(id),
  action_type  TEXT        NOT NULL,
  module_name  TEXT        NOT NULL,
  record_id    TEXT,
  old_value    JSONB,
  new_value    JSONB,
  reason       TEXT,
  timestamp    TIMESTAMPTZ DEFAULT NOW()
);

-- Salary Advances
CREATE TABLE IF NOT EXISTS public.salary_advances (
  id              UUID        PRIMARY KEY DEFAULT gen_random_uuid(),
  teacher_id      UUID        NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  amount          NUMERIC(10,2) NOT NULL,
  reason          TEXT,
  status          TEXT        NOT NULL DEFAULT 'pending', -- pending | approved | rejected | deducted
  requested_on    DATE        DEFAULT CURRENT_DATE,
  approved_by     UUID        REFERENCES public.profiles(id),
  deducted_on     TIMESTAMPTZ,
  is_deleted      BOOLEAN     DEFAULT FALSE,
  created_at      TIMESTAMPTZ DEFAULT NOW()
);

-- ─── ENABLE RLS on all tables ────────────────────────────────
ALTER TABLE public.profiles          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attendance        ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.salaries          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.salary_advances   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notifications     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.broadcast_messages ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.broadcast_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.leave_requests    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.leave_balances    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fee_payments      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs        ENABLE ROW LEVEL SECURITY;

-- ─── PROFILES ────────────────────────────────────────────────
DROP POLICY IF EXISTS "profiles_self_read"   ON public.profiles;
DROP POLICY IF EXISTS "profiles_admin_all"   ON public.profiles;
DROP POLICY IF EXISTS "profiles_self_update" ON public.profiles;

CREATE POLICY "profiles_self_read" ON public.profiles
  FOR SELECT USING (id = auth.uid() OR current_user_role() = 'admin');

CREATE POLICY "profiles_admin_all" ON public.profiles
  FOR ALL USING (current_user_role() = 'admin');

CREATE POLICY "profiles_self_update" ON public.profiles
  FOR UPDATE USING (id = auth.uid());

-- ─── ATTENDANCE ───────────────────────────────────────────────
DROP POLICY IF EXISTS "attendance_self_read"  ON public.attendance;
DROP POLICY IF EXISTS "attendance_admin_all"  ON public.attendance;
DROP POLICY IF EXISTS "attendance_self_insert" ON public.attendance;

CREATE POLICY "attendance_self_read" ON public.attendance
  FOR SELECT USING (user_id = auth.uid() OR current_user_role() = 'admin');

CREATE POLICY "attendance_admin_all" ON public.attendance
  FOR ALL USING (current_user_role() = 'admin');

CREATE POLICY "attendance_self_insert" ON public.attendance
  FOR INSERT WITH CHECK (user_id = auth.uid());

-- ─── SALARIES ────────────────────────────────────────────────
DROP POLICY IF EXISTS "salaries_self_read"  ON public.salaries;
DROP POLICY IF EXISTS "salaries_admin_all"  ON public.salaries;

CREATE POLICY "salaries_self_read" ON public.salaries
  FOR SELECT USING (user_id = auth.uid() OR current_user_role() = 'admin');

CREATE POLICY "salaries_admin_all" ON public.salaries
  FOR ALL USING (current_user_role() = 'admin');

-- ─── SALARY ADVANCES ─────────────────────────────────────────
DROP POLICY IF EXISTS "advances_self_read"  ON public.salary_advances;
DROP POLICY IF EXISTS "advances_admin_all"  ON public.salary_advances;
DROP POLICY IF EXISTS "advances_self_insert" ON public.salary_advances;

CREATE POLICY "advances_self_read" ON public.salary_advances
  FOR SELECT USING (teacher_id = auth.uid() OR current_user_role() = 'admin');

CREATE POLICY "advances_admin_all" ON public.salary_advances
  FOR ALL USING (current_user_role() = 'admin');

CREATE POLICY "advances_self_insert" ON public.salary_advances
  FOR INSERT WITH CHECK (teacher_id = auth.uid());

-- ─── NOTIFICATIONS ────────────────────────────────────────────
DROP POLICY IF EXISTS "notif_self_read"   ON public.notifications;
DROP POLICY IF EXISTS "notif_self_update" ON public.notifications;
DROP POLICY IF EXISTS "notif_admin_insert" ON public.notifications;

CREATE POLICY "notif_self_read" ON public.notifications
  FOR SELECT USING (user_id = auth.uid());

CREATE POLICY "notif_self_update" ON public.notifications
  FOR UPDATE USING (user_id = auth.uid());

CREATE POLICY "notif_admin_insert" ON public.notifications
  FOR INSERT WITH CHECK (current_user_role() = 'admin' OR current_user_role() = 'system');

-- ─── BROADCAST MESSAGES ───────────────────────────────────────
DROP POLICY IF EXISTS "broadcast_admin_write" ON public.broadcast_messages;
DROP POLICY IF EXISTS "broadcast_admin_read"  ON public.broadcast_messages;

CREATE POLICY "broadcast_admin_write" ON public.broadcast_messages
  FOR ALL USING (current_user_role() = 'admin');

CREATE POLICY "broadcast_admin_read" ON public.broadcast_messages
  FOR SELECT USING (TRUE); -- All authenticated users can read

-- ─── BROADCAST RECEIPTS ───────────────────────────────────────
DROP POLICY IF EXISTS "receipt_self_read"   ON public.broadcast_receipts;
DROP POLICY IF EXISTS "receipt_self_update" ON public.broadcast_receipts;
DROP POLICY IF EXISTS "receipt_admin_all"   ON public.broadcast_receipts;

CREATE POLICY "receipt_self_read" ON public.broadcast_receipts
  FOR SELECT USING (staff_id = auth.uid() OR current_user_role() = 'admin');

CREATE POLICY "receipt_self_update" ON public.broadcast_receipts
  FOR UPDATE USING (staff_id = auth.uid());

CREATE POLICY "receipt_admin_all" ON public.broadcast_receipts
  FOR ALL USING (current_user_role() = 'admin');

-- ─── LEAVE REQUESTS ───────────────────────────────────────────
DROP POLICY IF EXISTS "leave_self_rw"    ON public.leave_requests;
DROP POLICY IF EXISTS "leave_admin_all"  ON public.leave_requests;

CREATE POLICY "leave_self_rw" ON public.leave_requests
  FOR ALL USING (user_id = auth.uid());

CREATE POLICY "leave_admin_all" ON public.leave_requests
  FOR ALL USING (current_user_role() = 'admin');

-- ─── LEAVE BALANCES ───────────────────────────────────────────
DROP POLICY IF EXISTS "lb_self_read"   ON public.leave_balances;
DROP POLICY IF EXISTS "lb_admin_all"   ON public.leave_balances;

CREATE POLICY "lb_self_read" ON public.leave_balances
  FOR SELECT USING (user_id = auth.uid() OR current_user_role() = 'admin');

CREATE POLICY "lb_admin_all" ON public.leave_balances
  FOR ALL USING (current_user_role() = 'admin');

-- ─── FEE PAYMENTS ─────────────────────────────────────────────
DROP POLICY IF EXISTS "fee_admin_all" ON public.fee_payments;

CREATE POLICY "fee_admin_all" ON public.fee_payments
  FOR ALL USING (current_user_role() = 'admin');

-- ─── AUDIT LOGS ───────────────────────────────────────────────
DROP POLICY IF EXISTS "auditlog_admin_read" ON public.audit_logs;
DROP POLICY IF EXISTS "auditlog_insert_all" ON public.audit_logs;

CREATE POLICY "auditlog_admin_read" ON public.audit_logs
  FOR SELECT USING (current_user_role() = 'admin');

CREATE POLICY "auditlog_insert_all" ON public.audit_logs
  FOR INSERT WITH CHECK (auth.uid() IS NOT NULL);

-- ======================================================
-- PERFORMANCE INDEXES
-- ======================================================
CREATE INDEX IF NOT EXISTS idx_attendance_user_date ON public.attendance(user_id, date DESC);
CREATE INDEX IF NOT EXISTS idx_attendance_date ON public.attendance(date DESC);
CREATE INDEX IF NOT EXISTS idx_salaries_user ON public.salaries(user_id);
CREATE INDEX IF NOT EXISTS idx_salaries_month_year ON public.salaries(month_year);
CREATE INDEX IF NOT EXISTS idx_fee_payments_student ON public.fee_payments(student_id);
CREATE INDEX IF NOT EXISTS idx_fee_payments_created ON public.fee_payments(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_notifications_user_read ON public.notifications(user_id, is_read);
CREATE INDEX IF NOT EXISTS idx_notifications_created ON public.notifications(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_leave_requests_user ON public.leave_requests(user_id, status);
CREATE INDEX IF NOT EXISTS idx_salary_advances_teacher ON public.salary_advances(teacher_id, status);
CREATE INDEX IF NOT EXISTS idx_broadcast_receipts_staff ON public.broadcast_receipts(staff_id, is_read);
CREATE INDEX IF NOT EXISTS idx_audit_logs_timestamp ON public.audit_logs(timestamp DESC);

-- ======================================================
-- SCHEMA UPDATES (fcm_token, is_deleted)
-- ======================================================
ALTER TABLE public.salary_advances ADD COLUMN IF NOT EXISTS is_deleted BOOLEAN DEFAULT FALSE;
ALTER TABLE public.profiles ADD COLUMN IF NOT EXISTS fcm_token TEXT;

-- ======================================================
-- VERIFY OUTPUT
-- ======================================================
SELECT schemaname, tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY tablename;
