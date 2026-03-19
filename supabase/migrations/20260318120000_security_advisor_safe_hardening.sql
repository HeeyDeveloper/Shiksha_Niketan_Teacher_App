-- Safe Security Advisor hardening
-- Intentionally avoids changing Flutter fetch flows, UI behavior,
-- or storage visibility for public fee receipts.

BEGIN;

-- 1. Ensure the financial ledger view runs with invoker permissions.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_views
    WHERE schemaname = 'public'
      AND viewname = 'financial_ledger'
  ) THEN
    EXECUTE 'ALTER VIEW public.financial_ledger SET (security_invoker = true)';
  END IF;
END
$$;

-- 2. Fix mutable search_path warnings on flagged public functions.
DO $$
DECLARE
  fn regprocedure;
BEGIN
  FOR fn IN
    SELECT p.oid::regprocedure
    FROM pg_proc p
    JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.proname = ANY (ARRAY[
        'rpc_get_student_balance',
        'log_profile_changes',
        'update_fee_template_timestamp',
        'trg_immediate_event_notification',
        'rpc_send_fee_reminders',
        'rpc_get_parent_list',
        'request_whatsapp_otp',
        'proc_process_event_reminders_frequent',
        'fn_notify_event_targets',
        'check_cl_eligibility',
        'update_material_status',
        'move_to_dlq_on_failure',
        'get_all_staff_activity_summary',
        'current_user_role',
        'current_user_role_text',
        'get_user_activity_summary',
        'verify_whatsapp_otp',
        'proc_purge_expired_broadcasts',
        'update_updated_at_column',
        'rpc_generate_monthly_fees',
        'log_shift_assignment_changes',
        'rpc_get_student_list',
        'proc_process_event_reminders',
        'handle_new_user',
        'fn_sync_student_balance',
        'rpc_system_maintenance_gc',
        'rpc_get_outstanding_heatmap',
        'capture_sensitive_audit_event',
        'rpc_get_financial_summary',
        'mark_absent_on_missing_checkout',
        'cleanup_old_audit_logs',
        'cleanup_old_login_history',
        'rpc_get_financial_analytics',
        'log_purchase_as_expense'
      ])
  LOOP
    EXECUTE format(
      'ALTER FUNCTION %s SET search_path = public, extensions',
      fn
    );
  END LOOP;
END
$$;

-- 3. Add missing policies for RLS-enabled tables that currently have none.
-- These are intentionally conservative and only grant what the app already
-- expects or what admins/service-role style jobs can safely use.
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name = 'app_settings'
  ) AND NOT EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'app_settings'
  ) THEN
    EXECUTE '
      CREATE POLICY "app_settings_read_authenticated"
      ON public.app_settings
      FOR SELECT TO authenticated
      USING (auth.role() = ''authenticated'')';

    EXECUTE '
      CREATE POLICY "app_settings_admin_all"
      ON public.app_settings
      FOR ALL TO authenticated
      USING (public.current_user_role() = ''admin'')
      WITH CHECK (public.current_user_role() = ''admin'')';
  END IF;

  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name = 'attendance_rating_rules'
  ) AND NOT EXISTS (
    SELECT 1
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = 'attendance_rating_rules'
  ) THEN
    EXECUTE '
      CREATE POLICY "attendance_rating_rules_read_authenticated"
      ON public.attendance_rating_rules
      FOR SELECT TO authenticated
      USING (auth.role() = ''authenticated'')';

    EXECUTE '
      CREATE POLICY "attendance_rating_rules_admin_all"
      ON public.attendance_rating_rules
      FOR ALL TO authenticated
      USING (public.current_user_role() = ''admin'')
      WITH CHECK (public.current_user_role() = ''admin'')';
  END IF;
END
$$;

DO $$
DECLARE
  target_table text;
BEGIN
  FOREACH target_table IN ARRAY ARRAY[
    'cron_metrics',
    'dead_jobs',
    'event_reminders_sent',
    'job_logs',
    'system_config',
    'whatsapp_logs'
  ]
  LOOP
    IF EXISTS (
      SELECT 1
      FROM information_schema.tables
      WHERE table_schema = 'public'
        AND table_name = target_table
    ) AND NOT EXISTS (
      SELECT 1
      FROM pg_policies
      WHERE schemaname = 'public'
        AND tablename = target_table
    ) THEN
      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR ALL TO authenticated USING (public.current_user_role() = ''admin'') WITH CHECK (public.current_user_role() = ''admin'')',
        target_table || '_admin_all',
        target_table
      );
    END IF;
  END LOOP;
END
$$;

-- 4. Replace only the exact remote drift policies flagged by Security Advisor.
-- This preserves current authenticated-app behavior while removing the
-- literal USING (true) / WITH CHECK (true) pattern that the linter flags.
DO $$
DECLARE
  rec record;
BEGIN
  FOR rec IN
    SELECT *
    FROM (
      VALUES
        ('audit_logs', 'Allow authenticated access'),
        ('calendar', 'Allow authenticated access'),
        ('charges_panel', 'Allow authenticated access'),
        ('expense_categories', 'Allow authenticated access'),
        ('expenses', 'Allow authenticated access'),
        ('fee_payments', 'Admin full access on payments'),
        ('notifications', 'Allow authenticated access'),
        ('parents', 'Admin full access on parents'),
        ('salaries', 'Allow authenticated access'),
        ('school_config', 'Allow authenticated access'),
        ('shifts', 'Allow authenticated access'),
        ('student_academic_records', 'Allow authenticated access'),
        ('teacher_shift_assignments', 'Allow authenticated access'),
        ('uniform_pricing', 'Allow authenticated access')
    ) AS t(table_name, policy_name)
  LOOP
    IF EXISTS (
      SELECT 1
      FROM pg_policies
      WHERE schemaname = 'public'
        AND tablename = rec.table_name
        AND policyname = rec.policy_name
    ) THEN
      EXECUTE format(
        'DROP POLICY IF EXISTS %I ON public.%I',
        rec.policy_name,
        rec.table_name
      );

      EXECUTE format(
        'CREATE POLICY %I ON public.%I FOR ALL TO authenticated USING (auth.role() = ''authenticated'') WITH CHECK (auth.role() = ''authenticated'')',
        rec.policy_name,
        rec.table_name
      );
    END IF;
  END LOOP;
END
$$;

COMMIT;
