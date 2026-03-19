-- Priority Performance Advisor fixes
-- Safe, rerunnable cleanup for the highest-impact policy and index issues.

-- ---------------------------------------------------------------------------
-- RLS policy cleanup: config/reference tables
-- ---------------------------------------------------------------------------

DROP POLICY IF EXISTS "app_settings_read_authenticated" ON public.app_settings;
DROP POLICY IF EXISTS "app_settings_admin_all" ON public.app_settings;
DROP POLICY IF EXISTS "app_settings_admin_insert" ON public.app_settings;
DROP POLICY IF EXISTS "app_settings_admin_update" ON public.app_settings;
DROP POLICY IF EXISTS "app_settings_admin_delete" ON public.app_settings;

CREATE POLICY "app_settings_read_authenticated" ON public.app_settings
FOR SELECT TO authenticated USING (true);
CREATE POLICY "app_settings_admin_insert" ON public.app_settings
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "app_settings_admin_update" ON public.app_settings
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "app_settings_admin_delete" ON public.app_settings
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "attendance_rating_rules_read_authenticated" ON public.attendance_rating_rules;
DROP POLICY IF EXISTS "attendance_rating_rules_admin_all" ON public.attendance_rating_rules;
DROP POLICY IF EXISTS "Admins manage attendance rules" ON public.attendance_rating_rules;
DROP POLICY IF EXISTS "Everyone can view attendance rules" ON public.attendance_rating_rules;
DROP POLICY IF EXISTS "attendance_rating_rules_admin_insert" ON public.attendance_rating_rules;
DROP POLICY IF EXISTS "attendance_rating_rules_admin_update" ON public.attendance_rating_rules;
DROP POLICY IF EXISTS "attendance_rating_rules_admin_delete" ON public.attendance_rating_rules;

CREATE POLICY "attendance_rating_rules_read_authenticated" ON public.attendance_rating_rules
FOR SELECT TO authenticated USING (true);
CREATE POLICY "attendance_rating_rules_admin_insert" ON public.attendance_rating_rules
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "attendance_rating_rules_admin_update" ON public.attendance_rating_rules
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "attendance_rating_rules_admin_delete" ON public.attendance_rating_rules
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "Authenticated users can view settings" ON public.system_settings;
DROP POLICY IF EXISTS "Admins can manage settings" ON public.system_settings;
DROP POLICY IF EXISTS "Allow select for authenticated users" ON public.system_settings;
DROP POLICY IF EXISTS "Allow all for admins" ON public.system_settings;
DROP POLICY IF EXISTS "system_settings_admin_insert" ON public.system_settings;
DROP POLICY IF EXISTS "system_settings_admin_update" ON public.system_settings;
DROP POLICY IF EXISTS "system_settings_admin_delete" ON public.system_settings;

CREATE POLICY "Allow select for authenticated users" ON public.system_settings
FOR SELECT TO authenticated USING (true);
CREATE POLICY "system_settings_admin_insert" ON public.system_settings
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "system_settings_admin_update" ON public.system_settings
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "system_settings_admin_delete" ON public.system_settings
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "read_all" ON public.transport_locations;
DROP POLICY IF EXISTS "admin_all" ON public.transport_locations;
DROP POLICY IF EXISTS "transport_locations_admin_insert" ON public.transport_locations;
DROP POLICY IF EXISTS "transport_locations_admin_update" ON public.transport_locations;
DROP POLICY IF EXISTS "transport_locations_admin_delete" ON public.transport_locations;

CREATE POLICY "read_all" ON public.transport_locations
FOR SELECT USING (true);
CREATE POLICY "transport_locations_admin_insert" ON public.transport_locations
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "transport_locations_admin_update" ON public.transport_locations
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "transport_locations_admin_delete" ON public.transport_locations
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "read_all" ON public.uniform_sizes;
DROP POLICY IF EXISTS "admin_all" ON public.uniform_sizes;
DROP POLICY IF EXISTS "uniform_sizes_admin_insert" ON public.uniform_sizes;
DROP POLICY IF EXISTS "uniform_sizes_admin_update" ON public.uniform_sizes;
DROP POLICY IF EXISTS "uniform_sizes_admin_delete" ON public.uniform_sizes;

CREATE POLICY "read_all" ON public.uniform_sizes
FOR SELECT USING (true);
CREATE POLICY "uniform_sizes_admin_insert" ON public.uniform_sizes
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "uniform_sizes_admin_update" ON public.uniform_sizes
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "uniform_sizes_admin_delete" ON public.uniform_sizes
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- ---------------------------------------------------------------------------
-- RLS policy cleanup: core user / operational tables
-- ---------------------------------------------------------------------------

DROP POLICY IF EXISTS "Public profiles are viewable by everyone." ON public.profiles;
DROP POLICY IF EXISTS "Profiles viewable by authenticated users" ON public.profiles;
DROP POLICY IF EXISTS "profiles_self_read" ON public.profiles;
DROP POLICY IF EXISTS "profiles_admin_all" ON public.profiles;
DROP POLICY IF EXISTS "Admins can update all profiles." ON public.profiles;
DROP POLICY IF EXISTS "Users can update own profile." ON public.profiles;
DROP POLICY IF EXISTS "profiles_self_update" ON public.profiles;
DROP POLICY IF EXISTS "profiles_select_authenticated" ON public.profiles;
DROP POLICY IF EXISTS "profiles_select_self_or_admin" ON public.profiles;
DROP POLICY IF EXISTS "profiles_update_self_or_admin" ON public.profiles;

CREATE POLICY "profiles_select_self_or_admin" ON public.profiles
FOR SELECT TO authenticated
USING (
  id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "profiles_update_self_or_admin" ON public.profiles
FOR UPDATE TO authenticated
USING (
  id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
)
WITH CHECK (
  id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);

DROP POLICY IF EXISTS "Users can view own notifications" ON public.notifications;
DROP POLICY IF EXISTS "Admins can manage notifications" ON public.notifications;
DROP POLICY IF EXISTS "notif_self_read" ON public.notifications;
DROP POLICY IF EXISTS "notif_self_update" ON public.notifications;
DROP POLICY IF EXISTS "notif_self_delete" ON public.notifications;
DROP POLICY IF EXISTS "notif_admin_insert" ON public.notifications;
DROP POLICY IF EXISTS "Allow authenticated access" ON public.notifications;
DROP POLICY IF EXISTS "notifications_select" ON public.notifications;
DROP POLICY IF EXISTS "notifications_update" ON public.notifications;
DROP POLICY IF EXISTS "notifications_delete" ON public.notifications;
DROP POLICY IF EXISTS "notifications_insert_admin" ON public.notifications;

CREATE POLICY "notifications_select" ON public.notifications
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "notifications_update" ON public.notifications
FOR UPDATE TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
)
WITH CHECK (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "notifications_delete" ON public.notifications
FOR DELETE TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "notifications_insert_admin" ON public.notifications
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "Admins can view all attendance." ON public.attendance;
DROP POLICY IF EXISTS "Teachers can view own attendance." ON public.attendance;
DROP POLICY IF EXISTS "Teachers can insert own attendance." ON public.attendance;
DROP POLICY IF EXISTS "Teachers can update own attendance check-out." ON public.attendance;
DROP POLICY IF EXISTS "Admins can manage all attendance" ON public.attendance;
DROP POLICY IF EXISTS "Admins can update attendance records" ON public.attendance;
DROP POLICY IF EXISTS "Admins can delete attendance" ON public.attendance;
DROP POLICY IF EXISTS "attendance_self_read" ON public.attendance;
DROP POLICY IF EXISTS "attendance_self_insert" ON public.attendance;
DROP POLICY IF EXISTS "attendance_admin_all" ON public.attendance;
DROP POLICY IF EXISTS "attendance_select" ON public.attendance;
DROP POLICY IF EXISTS "attendance_insert" ON public.attendance;
DROP POLICY IF EXISTS "attendance_update" ON public.attendance;
DROP POLICY IF EXISTS "attendance_delete_admin" ON public.attendance;

CREATE POLICY "attendance_select" ON public.attendance
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "attendance_insert" ON public.attendance
FOR INSERT TO authenticated
WITH CHECK (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "attendance_update" ON public.attendance
FOR UPDATE TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
)
WITH CHECK (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "attendance_delete_admin" ON public.attendance
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "Users can view own leaves" ON public.leave_requests;
DROP POLICY IF EXISTS "Users can apply for leaves" ON public.leave_requests;
DROP POLICY IF EXISTS "Users can cancel own pending leaves" ON public.leave_requests;
DROP POLICY IF EXISTS "Admins can view all leaves" ON public.leave_requests;
DROP POLICY IF EXISTS "Admins can update leaves" ON public.leave_requests;
DROP POLICY IF EXISTS "leave_self_rw" ON public.leave_requests;
DROP POLICY IF EXISTS "leave_requests_select" ON public.leave_requests;
DROP POLICY IF EXISTS "leave_requests_insert" ON public.leave_requests;
DROP POLICY IF EXISTS "leave_requests_update" ON public.leave_requests;
DROP POLICY IF EXISTS "leave_requests_delete" ON public.leave_requests;

CREATE POLICY "leave_requests_select" ON public.leave_requests
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "leave_requests_insert" ON public.leave_requests
FOR INSERT TO authenticated
WITH CHECK (user_id = (select auth.uid()));
CREATE POLICY "leave_requests_update" ON public.leave_requests
FOR UPDATE TO authenticated
USING (
  (
    user_id = (select auth.uid())
    AND status = 'pending'
  )
  OR (select public.current_user_role()) = 'admin'
)
WITH CHECK (
  (
    user_id = (select auth.uid())
    AND status IN ('pending', 'cancelled')
  )
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "leave_requests_delete" ON public.leave_requests
FOR DELETE TO authenticated
USING (
  (
    user_id = (select auth.uid())
    AND status = 'pending'
  )
  OR (select public.current_user_role()) = 'admin'
);

DROP POLICY IF EXISTS "Users can view own balances" ON public.leave_balances;
DROP POLICY IF EXISTS "Users can initialize own balances" ON public.leave_balances;
DROP POLICY IF EXISTS "Users can update own accruals" ON public.leave_balances;
DROP POLICY IF EXISTS "Admins can view all balances" ON public.leave_balances;
DROP POLICY IF EXISTS "Admins can manage balances" ON public.leave_balances;
DROP POLICY IF EXISTS "lb_self_read" ON public.leave_balances;
DROP POLICY IF EXISTS "leave_balances_select" ON public.leave_balances;
DROP POLICY IF EXISTS "leave_balances_insert" ON public.leave_balances;
DROP POLICY IF EXISTS "leave_balances_update" ON public.leave_balances;
DROP POLICY IF EXISTS "leave_balances_delete_admin" ON public.leave_balances;

CREATE POLICY "leave_balances_select" ON public.leave_balances
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "leave_balances_insert" ON public.leave_balances
FOR INSERT TO authenticated
WITH CHECK (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "leave_balances_update" ON public.leave_balances
FOR UPDATE TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
)
WITH CHECK (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "leave_balances_delete_admin" ON public.leave_balances
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "Users can view own transactions" ON public.leave_transactions;
DROP POLICY IF EXISTS "Users can record own initialization" ON public.leave_transactions;
DROP POLICY IF EXISTS "Admins can view all transactions" ON public.leave_transactions;
DROP POLICY IF EXISTS "Admins can manage transactions" ON public.leave_transactions;
DROP POLICY IF EXISTS "leave_transactions_select" ON public.leave_transactions;
DROP POLICY IF EXISTS "leave_transactions_insert" ON public.leave_transactions;
DROP POLICY IF EXISTS "leave_transactions_update_admin" ON public.leave_transactions;
DROP POLICY IF EXISTS "leave_transactions_delete_admin" ON public.leave_transactions;

CREATE POLICY "leave_transactions_select" ON public.leave_transactions
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.leave_balances lb
    WHERE lb.id = leave_transactions.balance_id
      AND (
        lb.user_id = (select auth.uid())
        OR (select public.current_user_role()) = 'admin'
      )
  )
);
CREATE POLICY "leave_transactions_insert" ON public.leave_transactions
FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM public.leave_balances lb
    WHERE lb.id = leave_transactions.balance_id
      AND (
        lb.user_id = (select auth.uid())
        OR (select public.current_user_role()) = 'admin'
      )
  )
);
CREATE POLICY "leave_transactions_update_admin" ON public.leave_transactions
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "leave_transactions_delete_admin" ON public.leave_transactions
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "Users can view own salaries" ON public.salaries;
DROP POLICY IF EXISTS "Admins can manage salaries" ON public.salaries;
DROP POLICY IF EXISTS "salaries_self_read" ON public.salaries;
DROP POLICY IF EXISTS "salaries_admin_all" ON public.salaries;
DROP POLICY IF EXISTS "Allow authenticated access" ON public.salaries;
DROP POLICY IF EXISTS "salaries_select" ON public.salaries;
DROP POLICY IF EXISTS "salaries_admin_insert" ON public.salaries;
DROP POLICY IF EXISTS "salaries_admin_update" ON public.salaries;
DROP POLICY IF EXISTS "salaries_admin_delete" ON public.salaries;

CREATE POLICY "salaries_select" ON public.salaries
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "salaries_admin_insert" ON public.salaries
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "salaries_admin_update" ON public.salaries
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "salaries_admin_delete" ON public.salaries
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "salary_slips_self_read" ON public.salary_slips;
DROP POLICY IF EXISTS "salary_slips_admin_all" ON public.salary_slips;
DROP POLICY IF EXISTS "salary_slips_select" ON public.salary_slips;
DROP POLICY IF EXISTS "salary_slips_admin_insert" ON public.salary_slips;
DROP POLICY IF EXISTS "salary_slips_admin_update" ON public.salary_slips;
DROP POLICY IF EXISTS "salary_slips_admin_delete" ON public.salary_slips;

CREATE POLICY "salary_slips_select" ON public.salary_slips
FOR SELECT TO authenticated
USING (
  employee_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "salary_slips_admin_insert" ON public.salary_slips
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "salary_slips_admin_update" ON public.salary_slips
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "salary_slips_admin_delete" ON public.salary_slips
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "additional_deductions_self_read" ON public.salary_additional_deductions;
DROP POLICY IF EXISTS "additional_deductions_admin_all" ON public.salary_additional_deductions;
DROP POLICY IF EXISTS "additional_deductions_select" ON public.salary_additional_deductions;
DROP POLICY IF EXISTS "additional_deductions_admin_insert" ON public.salary_additional_deductions;
DROP POLICY IF EXISTS "additional_deductions_admin_update" ON public.salary_additional_deductions;
DROP POLICY IF EXISTS "additional_deductions_admin_delete" ON public.salary_additional_deductions;

CREATE POLICY "additional_deductions_select" ON public.salary_additional_deductions
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.salary_slips s
    WHERE s.id = salary_additional_deductions.salary_slip_id
      AND (
        s.employee_id = (select auth.uid())
        OR (select public.current_user_role()) = 'admin'
      )
  )
);
CREATE POLICY "additional_deductions_admin_insert" ON public.salary_additional_deductions
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "additional_deductions_admin_update" ON public.salary_additional_deductions
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "additional_deductions_admin_delete" ON public.salary_additional_deductions
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "earnings_read" ON public.salary_earnings;
DROP POLICY IF EXISTS "earnings_admin_all" ON public.salary_earnings;
DROP POLICY IF EXISTS "salary_earnings_select" ON public.salary_earnings;
DROP POLICY IF EXISTS "salary_earnings_admin_insert" ON public.salary_earnings;
DROP POLICY IF EXISTS "salary_earnings_admin_update" ON public.salary_earnings;
DROP POLICY IF EXISTS "salary_earnings_admin_delete" ON public.salary_earnings;

CREATE POLICY "salary_earnings_select" ON public.salary_earnings
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.salary_slips s
    WHERE s.id = salary_earnings.salary_slip_id
      AND (
        s.employee_id = (select auth.uid())
        OR (select public.current_user_role()) = 'admin'
      )
  )
);
CREATE POLICY "salary_earnings_admin_insert" ON public.salary_earnings
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "salary_earnings_admin_update" ON public.salary_earnings
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "salary_earnings_admin_delete" ON public.salary_earnings
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "deductions_read" ON public.salary_deductions;
DROP POLICY IF EXISTS "deductions_admin_all" ON public.salary_deductions;
DROP POLICY IF EXISTS "salary_deductions_select" ON public.salary_deductions;
DROP POLICY IF EXISTS "salary_deductions_admin_insert" ON public.salary_deductions;
DROP POLICY IF EXISTS "salary_deductions_admin_update" ON public.salary_deductions;
DROP POLICY IF EXISTS "salary_deductions_admin_delete" ON public.salary_deductions;

CREATE POLICY "salary_deductions_select" ON public.salary_deductions
FOR SELECT TO authenticated
USING (
  EXISTS (
    SELECT 1
    FROM public.salary_slips s
    WHERE s.id = salary_deductions.salary_slip_id
      AND (
        s.employee_id = (select auth.uid())
        OR (select public.current_user_role()) = 'admin'
      )
  )
);
CREATE POLICY "salary_deductions_admin_insert" ON public.salary_deductions
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "salary_deductions_admin_update" ON public.salary_deductions
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "salary_deductions_admin_delete" ON public.salary_deductions
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "user_login_history_self_read" ON public.user_login_history;
DROP POLICY IF EXISTS "user_login_history_admin_read" ON public.user_login_history;
DROP POLICY IF EXISTS "user_login_history_self_insert" ON public.user_login_history;
DROP POLICY IF EXISTS "user_login_history_select" ON public.user_login_history;
DROP POLICY IF EXISTS "user_login_history_insert" ON public.user_login_history;

CREATE POLICY "user_login_history_select" ON public.user_login_history
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "user_login_history_insert" ON public.user_login_history
FOR INSERT TO authenticated
WITH CHECK (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);

DROP POLICY IF EXISTS "Users can view their own requests" ON public.purchase_requests;
DROP POLICY IF EXISTS "Users can create their own requests" ON public.purchase_requests;
DROP POLICY IF EXISTS "Admins can view all requests" ON public.purchase_requests;
DROP POLICY IF EXISTS "Admins can update all requests" ON public.purchase_requests;
DROP POLICY IF EXISTS "purchase_requests_select" ON public.purchase_requests;
DROP POLICY IF EXISTS "purchase_requests_insert" ON public.purchase_requests;
DROP POLICY IF EXISTS "purchase_requests_update" ON public.purchase_requests;

CREATE POLICY "purchase_requests_select" ON public.purchase_requests
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "purchase_requests_insert" ON public.purchase_requests
FOR INSERT TO authenticated
WITH CHECK (user_id = (select auth.uid()));
CREATE POLICY "purchase_requests_update" ON public.purchase_requests
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');

DROP POLICY IF EXISTS "Staff can view own swap requests" ON public.shift_swap_requests;
DROP POLICY IF EXISTS "Staff can create swap requests" ON public.shift_swap_requests;
DROP POLICY IF EXISTS "Admins can view all swap requests" ON public.shift_swap_requests;
DROP POLICY IF EXISTS "Admins can update swap requests" ON public.shift_swap_requests;
DROP POLICY IF EXISTS "shift_swap_requests_select" ON public.shift_swap_requests;
DROP POLICY IF EXISTS "shift_swap_requests_insert" ON public.shift_swap_requests;
DROP POLICY IF EXISTS "shift_swap_requests_update" ON public.shift_swap_requests;

CREATE POLICY "shift_swap_requests_select" ON public.shift_swap_requests
FOR SELECT TO authenticated
USING (
  requester_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "shift_swap_requests_insert" ON public.shift_swap_requests
FOR INSERT TO authenticated
WITH CHECK (requester_id = (select auth.uid()));
CREATE POLICY "shift_swap_requests_update" ON public.shift_swap_requests
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');

-- ---------------------------------------------------------------------------
-- Index cleanup and high-value FK indexes
-- ---------------------------------------------------------------------------

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.campus_calendar'::regclass
      AND conname = 'unique_date'
  ) THEN
    ALTER TABLE public.campus_calendar DROP CONSTRAINT unique_date;
  ELSE
    DROP INDEX IF EXISTS public.unique_date;
  END IF;
END
$$;
DROP INDEX IF EXISTS public.idx_user_login_history_user_id_login_at;

CREATE INDEX IF NOT EXISTS idx_attendance_academic_year_id ON public.attendance(academic_year_id);
CREATE INDEX IF NOT EXISTS idx_attendance_admin_id ON public.attendance(admin_id);
CREATE INDEX IF NOT EXISTS idx_attendance_modified_by ON public.attendance(modified_by);
CREATE INDEX IF NOT EXISTS idx_leave_requests_reviewed_by ON public.leave_requests(reviewed_by);
CREATE INDEX IF NOT EXISTS idx_leave_requests_applied_by_admin ON public.leave_requests(applied_by_admin);
CREATE INDEX IF NOT EXISTS idx_leave_balances_academic_year_id ON public.leave_balances(academic_year_id);
CREATE INDEX IF NOT EXISTS idx_leave_transactions_admin_id ON public.leave_transactions(admin_id);
CREATE INDEX IF NOT EXISTS idx_leave_transactions_balance_id ON public.leave_transactions(balance_id);
CREATE INDEX IF NOT EXISTS idx_salaries_academic_year_id ON public.salaries(academic_year_id);
CREATE INDEX IF NOT EXISTS idx_salary_slips_academic_year_id ON public.salary_slips(academic_year_id);
CREATE INDEX IF NOT EXISTS idx_fee_invoices_academic_year_id ON public.fee_invoices(academic_year_id);
CREATE INDEX IF NOT EXISTS idx_purchase_requests_user_id ON public.purchase_requests(user_id);
CREATE INDEX IF NOT EXISTS idx_purchase_requests_material_id ON public.purchase_requests(material_id);
CREATE INDEX IF NOT EXISTS idx_shift_swap_requests_requester_id ON public.shift_swap_requests(requester_id);
CREATE INDEX IF NOT EXISTS idx_shift_swap_requests_reviewed_by ON public.shift_swap_requests(reviewed_by);
CREATE INDEX IF NOT EXISTS idx_student_material_allocations_student_id ON public.student_material_allocations(student_id);
CREATE INDEX IF NOT EXISTS idx_student_material_allocations_material_id ON public.student_material_allocations(material_id);
CREATE INDEX IF NOT EXISTS idx_event_rsvps_user_id ON public.event_rsvps(user_id);
CREATE INDEX IF NOT EXISTS idx_material_transactions_material_id ON public.material_transactions(material_id);
CREATE INDEX IF NOT EXISTS idx_material_transactions_performed_by ON public.material_transactions(performed_by);
