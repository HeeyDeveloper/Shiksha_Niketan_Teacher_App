-- Second-pass Performance Advisor fixes
-- Focused on remaining RLS initplan warnings, duplicate permissive policies,
-- and a small second wave of safe FK indexes.

-- ---------------------------------------------------------------------------
-- Exact policy rewrites where original intent is clear
-- ---------------------------------------------------------------------------

-- OTP verifications: keep service-role-only behavior, but cache auth.role().
DROP POLICY IF EXISTS "Service Role only" ON public.otp_verifications;
CREATE POLICY "Service Role only" ON public.otp_verifications
FOR ALL
USING ((select auth.role()) = 'service_role')
WITH CHECK ((select auth.role()) = 'service_role');

-- Salary advances
DROP POLICY IF EXISTS "advances_self_read" ON public.salary_advances;
DROP POLICY IF EXISTS "advances_self_insert" ON public.salary_advances;
DROP POLICY IF EXISTS "advances_admin_all" ON public.salary_advances;
DROP POLICY IF EXISTS "salary_advances_select" ON public.salary_advances;
DROP POLICY IF EXISTS "salary_advances_insert" ON public.salary_advances;
DROP POLICY IF EXISTS "salary_advances_update" ON public.salary_advances;
DROP POLICY IF EXISTS "salary_advances_delete" ON public.salary_advances;

CREATE POLICY "salary_advances_select" ON public.salary_advances
FOR SELECT TO authenticated
USING (
  teacher_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "salary_advances_insert" ON public.salary_advances
FOR INSERT TO authenticated
WITH CHECK (
  teacher_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "salary_advances_update" ON public.salary_advances
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "salary_advances_delete" ON public.salary_advances
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- Penalty appeals
DROP POLICY IF EXISTS "penalty_appeals_self_read" ON public.penalty_appeals;
DROP POLICY IF EXISTS "penalty_appeals_self_insert" ON public.penalty_appeals;
DROP POLICY IF EXISTS "penalty_appeals_admin_all" ON public.penalty_appeals;
DROP POLICY IF EXISTS "penalty_appeals_select" ON public.penalty_appeals;
DROP POLICY IF EXISTS "penalty_appeals_insert" ON public.penalty_appeals;
DROP POLICY IF EXISTS "penalty_appeals_update" ON public.penalty_appeals;
DROP POLICY IF EXISTS "penalty_appeals_delete" ON public.penalty_appeals;

CREATE POLICY "penalty_appeals_select" ON public.penalty_appeals
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "penalty_appeals_insert" ON public.penalty_appeals
FOR INSERT TO authenticated
WITH CHECK (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "penalty_appeals_update" ON public.penalty_appeals
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "penalty_appeals_delete" ON public.penalty_appeals
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- Event RSVPs
DROP POLICY IF EXISTS "Users can manage their own RSVPs" ON public.event_rsvps;
DROP POLICY IF EXISTS "Admins can view all RSVPs" ON public.event_rsvps;
DROP POLICY IF EXISTS "event_rsvps_select" ON public.event_rsvps;
DROP POLICY IF EXISTS "event_rsvps_insert" ON public.event_rsvps;
DROP POLICY IF EXISTS "event_rsvps_update" ON public.event_rsvps;
DROP POLICY IF EXISTS "event_rsvps_delete" ON public.event_rsvps;

CREATE POLICY "event_rsvps_select" ON public.event_rsvps
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "event_rsvps_insert" ON public.event_rsvps
FOR INSERT TO authenticated
WITH CHECK (user_id = (select auth.uid()));
CREATE POLICY "event_rsvps_update" ON public.event_rsvps
FOR UPDATE TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
)
WITH CHECK (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "event_rsvps_delete" ON public.event_rsvps
FOR DELETE TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);

-- Attendance corrections
DROP POLICY IF EXISTS "Users can view own corrections" ON public.attendance_corrections;
DROP POLICY IF EXISTS "Users can submit own corrections" ON public.attendance_corrections;
DROP POLICY IF EXISTS "Admins can manage all corrections" ON public.attendance_corrections;
DROP POLICY IF EXISTS "attendance_corrections_select" ON public.attendance_corrections;
DROP POLICY IF EXISTS "attendance_corrections_insert" ON public.attendance_corrections;
DROP POLICY IF EXISTS "attendance_corrections_update" ON public.attendance_corrections;
DROP POLICY IF EXISTS "attendance_corrections_delete" ON public.attendance_corrections;

CREATE POLICY "attendance_corrections_select" ON public.attendance_corrections
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "attendance_corrections_insert" ON public.attendance_corrections
FOR INSERT TO authenticated
WITH CHECK (user_id = (select auth.uid()));
CREATE POLICY "attendance_corrections_update" ON public.attendance_corrections
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "attendance_corrections_delete" ON public.attendance_corrections
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- Materials
DROP POLICY IF EXISTS "Admins can manage materials" ON public.materials;
DROP POLICY IF EXISTS "Authenticated users can view materials" ON public.materials;
DROP POLICY IF EXISTS "materials_select_authenticated" ON public.materials;
DROP POLICY IF EXISTS "materials_admin_insert" ON public.materials;
DROP POLICY IF EXISTS "materials_admin_update" ON public.materials;
DROP POLICY IF EXISTS "materials_admin_delete" ON public.materials;

CREATE POLICY "materials_select_authenticated" ON public.materials
FOR SELECT TO authenticated USING (true);
CREATE POLICY "materials_admin_insert" ON public.materials
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "materials_admin_update" ON public.materials
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "materials_admin_delete" ON public.materials
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- Material transactions
DROP POLICY IF EXISTS "Admins can manage transactions" ON public.material_transactions;
DROP POLICY IF EXISTS "Admins can view transactions" ON public.material_transactions;
DROP POLICY IF EXISTS "material_transactions_select_admin" ON public.material_transactions;
DROP POLICY IF EXISTS "material_transactions_insert_admin" ON public.material_transactions;
DROP POLICY IF EXISTS "material_transactions_update_admin" ON public.material_transactions;
DROP POLICY IF EXISTS "material_transactions_delete_admin" ON public.material_transactions;

CREATE POLICY "material_transactions_select_admin" ON public.material_transactions
FOR SELECT TO authenticated
USING ((select public.current_user_role()) = 'admin');
CREATE POLICY "material_transactions_insert_admin" ON public.material_transactions
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "material_transactions_update_admin" ON public.material_transactions
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "material_transactions_delete_admin" ON public.material_transactions
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- Student material allocations: consolidate the duplicate SELECT path.
DROP POLICY IF EXISTS "Admins can manage allocations" ON public.student_material_allocations;
DROP POLICY IF EXISTS "Users can view own allocations" ON public.student_material_allocations;
DROP POLICY IF EXISTS "student_material_allocations_select_admin" ON public.student_material_allocations;
DROP POLICY IF EXISTS "student_material_allocations_insert_admin" ON public.student_material_allocations;
DROP POLICY IF EXISTS "student_material_allocations_update_admin" ON public.student_material_allocations;
DROP POLICY IF EXISTS "student_material_allocations_delete_admin" ON public.student_material_allocations;

CREATE POLICY "student_material_allocations_select_admin" ON public.student_material_allocations
FOR SELECT TO authenticated
USING ((select public.current_user_role()) = 'admin');
CREATE POLICY "student_material_allocations_insert_admin" ON public.student_material_allocations
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "student_material_allocations_update_admin" ON public.student_material_allocations
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "student_material_allocations_delete_admin" ON public.student_material_allocations
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- Broadcast receipts
DROP POLICY IF EXISTS "receipt_self_read" ON public.broadcast_receipts;
DROP POLICY IF EXISTS "receipt_self_update" ON public.broadcast_receipts;
DROP POLICY IF EXISTS "receipt_self_delete" ON public.broadcast_receipts;
DROP POLICY IF EXISTS "receipt_admin_all" ON public.broadcast_receipts;
DROP POLICY IF EXISTS "broadcast_receipts_select" ON public.broadcast_receipts;
DROP POLICY IF EXISTS "broadcast_receipts_insert" ON public.broadcast_receipts;
DROP POLICY IF EXISTS "broadcast_receipts_update" ON public.broadcast_receipts;
DROP POLICY IF EXISTS "broadcast_receipts_delete" ON public.broadcast_receipts;

CREATE POLICY "broadcast_receipts_select" ON public.broadcast_receipts
FOR SELECT TO authenticated
USING (
  staff_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "broadcast_receipts_insert" ON public.broadcast_receipts
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "broadcast_receipts_update" ON public.broadcast_receipts
FOR UPDATE TO authenticated
USING (
  staff_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
)
WITH CHECK (
  staff_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "broadcast_receipts_delete" ON public.broadcast_receipts
FOR DELETE TO authenticated
USING (
  staff_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);

-- Audit logs
DROP POLICY IF EXISTS "Allow authenticated access" ON public.audit_logs;
DROP POLICY IF EXISTS "auditlog_admin_read" ON public.audit_logs;
DROP POLICY IF EXISTS "auditlog_insert_all" ON public.audit_logs;
DROP POLICY IF EXISTS "audit_logs_select_admin" ON public.audit_logs;
DROP POLICY IF EXISTS "audit_logs_insert_authenticated" ON public.audit_logs;

CREATE POLICY "audit_logs_select_admin" ON public.audit_logs
FOR SELECT TO authenticated
USING ((select public.current_user_role()) = 'admin');
CREATE POLICY "audit_logs_insert_authenticated" ON public.audit_logs
FOR INSERT TO authenticated
WITH CHECK ((select auth.uid()) IS NOT NULL);

-- Resignations
DROP POLICY IF EXISTS "Staff can view own resignations" ON public.resignations;
DROP POLICY IF EXISTS "Staff can insert own resignations" ON public.resignations;
DROP POLICY IF EXISTS "Admins can view all resignations" ON public.resignations;
DROP POLICY IF EXISTS "Admins can update resignations" ON public.resignations;
DROP POLICY IF EXISTS "resignations_select" ON public.resignations;
DROP POLICY IF EXISTS "resignations_insert" ON public.resignations;
DROP POLICY IF EXISTS "resignations_update" ON public.resignations;

CREATE POLICY "resignations_select" ON public.resignations
FOR SELECT TO authenticated
USING (
  user_id = (select auth.uid())
  OR (select public.current_user_role()) = 'admin'
);
CREATE POLICY "resignations_insert" ON public.resignations
FOR INSERT TO authenticated
WITH CHECK (user_id = (select auth.uid()));
CREATE POLICY "resignations_update" ON public.resignations
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');

-- Leave policy configuration
DROP POLICY IF EXISTS "Admins can manage leave policies" ON public.leave_policy_configuration;
DROP POLICY IF EXISTS "Everyone can view leave policies" ON public.leave_policy_configuration;
DROP POLICY IF EXISTS "leave_policy_configuration_select" ON public.leave_policy_configuration;
DROP POLICY IF EXISTS "leave_policy_configuration_insert" ON public.leave_policy_configuration;
DROP POLICY IF EXISTS "leave_policy_configuration_update" ON public.leave_policy_configuration;
DROP POLICY IF EXISTS "leave_policy_configuration_delete" ON public.leave_policy_configuration;

CREATE POLICY "leave_policy_configuration_select" ON public.leave_policy_configuration
FOR SELECT TO authenticated USING (true);
CREATE POLICY "leave_policy_configuration_insert" ON public.leave_policy_configuration
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "leave_policy_configuration_update" ON public.leave_policy_configuration
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "leave_policy_configuration_delete" ON public.leave_policy_configuration
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- Fee structure templates
DROP POLICY IF EXISTS "Admins can manage fee templates." ON public.fee_structure_templates;
DROP POLICY IF EXISTS "fee_structure_templates_select_admin" ON public.fee_structure_templates;
DROP POLICY IF EXISTS "fee_structure_templates_insert_admin" ON public.fee_structure_templates;
DROP POLICY IF EXISTS "fee_structure_templates_update_admin" ON public.fee_structure_templates;
DROP POLICY IF EXISTS "fee_structure_templates_delete_admin" ON public.fee_structure_templates;

CREATE POLICY "fee_structure_templates_select_admin" ON public.fee_structure_templates
FOR SELECT TO authenticated
USING ((select public.current_user_role()) = 'admin');
CREATE POLICY "fee_structure_templates_insert_admin" ON public.fee_structure_templates
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "fee_structure_templates_update_admin" ON public.fee_structure_templates
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "fee_structure_templates_delete_admin" ON public.fee_structure_templates
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- Academic years
DROP POLICY IF EXISTS "Admins can manage years" ON public.academic_years;
CREATE POLICY "Admins can manage years" ON public.academic_years
FOR ALL TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');

-- Students
DROP POLICY IF EXISTS "Students are viewable by all logged-in users" ON public.students;
DROP POLICY IF EXISTS "Admins can insert students" ON public.students;
DROP POLICY IF EXISTS "Admins can update students" ON public.students;
DROP POLICY IF EXISTS "Allow Select for All" ON public.students;
DROP POLICY IF EXISTS "students_select_all" ON public.students;
DROP POLICY IF EXISTS "students_insert_admin" ON public.students;
DROP POLICY IF EXISTS "students_update_admin" ON public.students;
DROP POLICY IF EXISTS "students_delete_admin" ON public.students;

CREATE POLICY "students_select_all" ON public.students
FOR SELECT USING (true);
CREATE POLICY "students_insert_admin" ON public.students
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "students_update_admin" ON public.students
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "students_delete_admin" ON public.students
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- Parents
DROP POLICY IF EXISTS "Admin full access on parents" ON public.parents;
DROP POLICY IF EXISTS "parents_admin_all" ON public.parents;
DROP POLICY IF EXISTS "parents_read" ON public.parents;
DROP POLICY IF EXISTS "Allow Select for All" ON public.parents;
DROP POLICY IF EXISTS "parents_select_all" ON public.parents;
DROP POLICY IF EXISTS "parents_insert_admin" ON public.parents;
DROP POLICY IF EXISTS "parents_update_admin" ON public.parents;
DROP POLICY IF EXISTS "parents_delete_admin" ON public.parents;

CREATE POLICY "parents_select_all" ON public.parents
FOR SELECT USING (true);
CREATE POLICY "parents_insert_admin" ON public.parents
FOR INSERT TO authenticated
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "parents_update_admin" ON public.parents
FOR UPDATE TO authenticated
USING ((select public.current_user_role()) = 'admin')
WITH CHECK ((select public.current_user_role()) = 'admin');
CREATE POLICY "parents_delete_admin" ON public.parents
FOR DELETE TO authenticated
USING ((select public.current_user_role()) = 'admin');

-- ---------------------------------------------------------------------------
-- Small additional rewrites with no schema knowledge needed
-- ---------------------------------------------------------------------------

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name = 'role_permissions'
  ) THEN
    EXECUTE 'DROP POLICY IF EXISTS "Admins can insert role_permissions" ON public.role_permissions';
    EXECUTE 'DROP POLICY IF EXISTS "Admins can update role_permissions" ON public.role_permissions';
    EXECUTE 'DROP POLICY IF EXISTS "Admins can delete role_permissions" ON public.role_permissions';

    EXECUTE 'CREATE POLICY "Admins can insert role_permissions" ON public.role_permissions
      FOR INSERT TO authenticated
      WITH CHECK ((select public.current_user_role()) = ''admin'')';
    EXECUTE 'CREATE POLICY "Admins can update role_permissions" ON public.role_permissions
      FOR UPDATE TO authenticated
      USING ((select public.current_user_role()) = ''admin'')
      WITH CHECK ((select public.current_user_role()) = ''admin'')';
    EXECUTE 'CREATE POLICY "Admins can delete role_permissions" ON public.role_permissions
      FOR DELETE TO authenticated
      USING ((select public.current_user_role()) = ''admin'')';
  END IF;
END
$$;

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM information_schema.tables
    WHERE table_schema = 'public'
      AND table_name = 'staff_documents'
  ) THEN
    EXECUTE 'DROP POLICY IF EXISTS "Enable delete for admins" ON public.staff_documents';
    EXECUTE 'CREATE POLICY "Enable delete for admins" ON public.staff_documents
      FOR DELETE TO authenticated
      USING ((select public.current_user_role()) = ''admin'')';
  END IF;
END
$$;

-- ---------------------------------------------------------------------------
-- Second-wave FK indexes
-- ---------------------------------------------------------------------------

CREATE INDEX IF NOT EXISTS idx_broadcast_receipts_broadcast_id ON public.broadcast_receipts(broadcast_id);
CREATE INDEX IF NOT EXISTS idx_calendar_academic_year_id ON public.calendar(academic_year_id);
CREATE INDEX IF NOT EXISTS idx_expenses_academic_year_id ON public.expenses(academic_year_id);
CREATE INDEX IF NOT EXISTS idx_expenses_category_id ON public.expenses(category_id);
CREATE INDEX IF NOT EXISTS idx_expenses_created_by ON public.expenses(created_by);
CREATE INDEX IF NOT EXISTS idx_resignations_reviewed_by ON public.resignations(reviewed_by);
CREATE INDEX IF NOT EXISTS idx_salary_advances_approved_by ON public.salary_advances(approved_by);
CREATE INDEX IF NOT EXISTS idx_student_academic_records_student_id ON public.student_academic_records(student_id);
CREATE INDEX IF NOT EXISTS idx_student_academic_records_academic_year_id ON public.student_academic_records(academic_year_id);
CREATE INDEX IF NOT EXISTS idx_teacher_shift_assignments_user_id ON public.teacher_shift_assignments(user_id);
CREATE INDEX IF NOT EXISTS idx_teacher_shift_assignments_shift_id ON public.teacher_shift_assignments(shift_id);
