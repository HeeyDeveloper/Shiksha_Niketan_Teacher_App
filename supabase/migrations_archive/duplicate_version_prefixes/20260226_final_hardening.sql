-- ============================================================
-- School ERP – Final Security Hardening (100% RLS Coverage)
-- Run this AFTER 20260226_rls_and_indexes.sql
-- ============================================================

-- ─── ENABLE RLS on remaining configuration tables ─────────────
ALTER TABLE public.campus_calendar    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.class_fee_config   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.class_fee_extras   ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fee_categories     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fee_category_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.fee_change_logs    ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.global_items       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.transport_locations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.uniform_sizes      ENABLE ROW LEVEL SECURITY;

-- ─── GENERAL POLICY: Read for All, Write for Admins ───────────

-- 1. Campus Calendar
DROP POLICY IF EXISTS "read_all" ON public.campus_calendar;
CREATE POLICY "read_all" ON public.campus_calendar FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "admin_all" ON public.campus_calendar;
CREATE POLICY "admin_all" ON public.campus_calendar FOR ALL USING (current_user_role() = 'admin');

-- 2. Class Fee Config
DROP POLICY IF EXISTS "read_all" ON public.class_fee_config;
CREATE POLICY "read_all" ON public.class_fee_config FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "admin_all" ON public.class_fee_config;
CREATE POLICY "admin_all" ON public.class_fee_config FOR ALL USING (current_user_role() = 'admin');

-- 3. Class Fee Extras
DROP POLICY IF EXISTS "read_all" ON public.class_fee_extras;
CREATE POLICY "read_all" ON public.class_fee_extras FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "admin_all" ON public.class_fee_extras;
CREATE POLICY "admin_all" ON public.class_fee_extras FOR ALL USING (current_user_role() = 'admin');

-- 4. Fee Categories
DROP POLICY IF EXISTS "read_all" ON public.fee_categories;
CREATE POLICY "read_all" ON public.fee_categories FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "admin_all" ON public.fee_categories;
CREATE POLICY "admin_all" ON public.fee_categories FOR ALL USING (current_user_role() = 'admin');

-- 5. Fee Category Items
DROP POLICY IF EXISTS "read_all" ON public.fee_category_items;
CREATE POLICY "read_all" ON public.fee_category_items FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "admin_all" ON public.fee_category_items;
CREATE POLICY "admin_all" ON public.fee_category_items FOR ALL USING (current_user_role() = 'admin');

-- 6. Fee Change Logs
DROP POLICY IF EXISTS "read_all" ON public.fee_change_logs;
CREATE POLICY "read_all" ON public.fee_change_logs FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "admin_all" ON public.fee_change_logs;
CREATE POLICY "admin_all" ON public.fee_change_logs FOR ALL USING (current_user_role() = 'admin');

-- 7. Global Items
DROP POLICY IF EXISTS "read_all" ON public.global_items;
CREATE POLICY "read_all" ON public.global_items FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "admin_all" ON public.global_items;
CREATE POLICY "admin_all" ON public.global_items FOR ALL USING (current_user_role() = 'admin');

-- 8. Transport Locations
DROP POLICY IF EXISTS "read_all" ON public.transport_locations;
CREATE POLICY "read_all" ON public.transport_locations FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "admin_all" ON public.transport_locations;
CREATE POLICY "admin_all" ON public.transport_locations FOR ALL USING (current_user_role() = 'admin');

-- 9. Uniform Sizes
DROP POLICY IF EXISTS "read_all" ON public.uniform_sizes;
CREATE POLICY "read_all" ON public.uniform_sizes FOR SELECT USING (TRUE);
DROP POLICY IF EXISTS "admin_all" ON public.uniform_sizes;
CREATE POLICY "admin_all" ON public.uniform_sizes FOR ALL USING (current_user_role() = 'admin');

-- ======================================================
-- FINAL VERIFICATION
-- ======================================================
SELECT schemaname, tablename, rowsecurity
FROM pg_tables
WHERE schemaname = 'public'
ORDER BY tablename;
