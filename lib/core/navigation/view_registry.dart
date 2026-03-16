import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'app_navigation_provider.dart';
import 'view_arguments_provider.dart';

// Admin Views
import '../../features/dashboard/admin_dashboard.dart';
import '../../features/admin/staff_finances_master_screen.dart';
import '../../features/admin/attendance_intelligence_center_screen.dart';
import '../../features/admin/staff_master_directory_screen.dart';
import '../../features/admin/student_master_dashboard_screen.dart';
import '../../features/admin/academic_year_screen.dart';
import '../../features/admin/finance_insights_center_master_screen.dart';
import '../../features/admin/broadcast_screen.dart';
import '../../features/notifications/notification_screen.dart';
import '../../features/admin/asset_charges_center_master_screen.dart';
import '../../features/calendar/calendar_screen.dart';
import '../../features/admin/data_export_screen.dart';
import '../../features/admin/admin_settings_screen.dart';
import '../../features/admin/billing_settings_screen.dart';
import '../../features/admin/role_permissions_screen.dart';
import '../../features/admin/hr_management_screen.dart';
import '../../features/admin/hr_settings_screen.dart';
import '../../features/admin/whatsapp_message_logs_screen.dart';
import '../../features/admin/hr_compensation_settings_screen.dart';
import '../../features/fee/fee_management_screen.dart';
import '../../features/admin/charges_panel_screen.dart';
import '../../features/admin/inventory/materials_list_screen.dart';
import '../../features/admin/inventory/pending_distribution_screen.dart';
import '../../features/admin/inventory/inventory_transactions_screen.dart';
import '../../features/student/student_list_screen.dart';
import '../../features/attendance/leave_application_screen.dart';
import '../../features/admin/admin_attendance_correction_review_screen.dart';
import '../../features/auth/forgot_password_screen.dart';
import '../../features/admin/admin_attendance_reports_screen.dart';
import '../../features/admin/financial_report_screen.dart';
import '../../features/admin/admin_emergency_override_screen.dart';
import '../../features/admin/staff_activity_history_screen.dart';
import '../../features/admin/staff_registration_screen.dart';
import '../../features/admin/admin_attendance_editor_screen.dart';
import '../../features/student/student_profile_screen.dart';
import '../../features/student/fee_payment_history_screen.dart';
import '../../features/student/student_promotion_screen.dart';
import '../../features/admin/inventory/inventory_dashboard_screen.dart';
import '../../features/admin/inventory/add_edit_material_screen.dart';
import '../../features/admin/admin_leave_management_screen.dart';
import '../../features/attendance/attendance_screen.dart';
import '../../features/salary/teacher_salary_slips_screen.dart';
import '../../features/profile/teacher_profile_screen.dart';
import '../../features/profile/submit_resignation_screen.dart';
import '../../features/admin/admin_resignation_management_screen.dart';
import '../../features/inventory/purchase_request_form_screen.dart';
import '../../features/inventory/my_purchase_requests_screen.dart';
import '../../features/profile/teacher_career_hub_screen.dart';

// Teacher Views
import '../../features/dashboard/teacher_dashboard.dart';
import '../../features/attendance/leave_portal_screen.dart';
import '../../features/attendance/leave_status_screen.dart';
import '../../features/attendance/teacher_attendance_history_screen.dart';
import '../../features/salary/salary_preview_screen.dart';
import '../../features/salary/salary_advances_screen.dart';
import '../../features/salary/penalty_appeals_staff_screen.dart';
import '../../features/profile/my_performance_screen.dart';
import '../../features/salary/my_salary_history_screen.dart';

class ViewRegistry {
  static Widget getView(ViewId viewId, WidgetRef ref, String role) {
    switch (viewId) {
      case ViewId.dashboard:
        return role == 'admin' ? const AdminDashboard() : const TeacherDashboard(); 
        
      case ViewId.attendanceIntelligence:
        return const AttendanceIntelligenceCenterScreen();
      case ViewId.staffIntel:
        return const StaffMasterDirectoryScreen();
      case ViewId.students:
        return const StudentMasterDashboardScreen();
      case ViewId.academicYears:
        return AcademicYearScreen();
      case ViewId.financeInsights:
        return const FinanceInsightsCenterMasterScreen();
      case ViewId.broadcast:
        return const BroadcastScreen();
      case ViewId.staffAlerts:
        return const NotificationScreen();
      case ViewId.assetCharges:
        return const AssetChargesCenterMasterScreen();
      case ViewId.materialsList:
        return const MaterialsListScreen();
      case ViewId.pendingDistribution:
        return const PendingDistributionScreen();
      case ViewId.inventoryTransactions:
        return const InventoryTransactionsScreen();
      case ViewId.calendar:
        return CalendarScreen();
      case ViewId.exportData:
        return const DataExportScreen();
      case ViewId.adminSettings:
        return const AdminSettingsScreen();
      case ViewId.staffFinances:
        return const StaffFinancesMasterScreen();
      case ViewId.billingSettings:
        return const BillingSettingsScreen();
      case ViewId.rolePermissions:
        return const RolePermissionsScreen();
      case ViewId.hrManagement:
        return const HrManagementScreen();
      case ViewId.hrSettings:
        return const HrSettingsScreen();
      case ViewId.whatsappLogs:
        return const WhatsAppMessageLogsScreen();
      case ViewId.hrCompensation:
        return const HrCompensationSettingsScreen();
      case ViewId.feeManagement:
        return const FeeManagementScreen();
      case ViewId.chargesPanel:
        return const ChargesPanelScreen();

      // Teacher Views
      case ViewId.markPresence:
        return const AttendanceScreen();
      case ViewId.myDocuments:
        return const TeacherSalarySlipsScreen();
      case ViewId.leavePortal:
        return const LeavePortalScreen();
      case ViewId.leaveHistory:
        return const LeaveStatusScreen();
      case ViewId.myAttendance:
        return const TeacherAttendanceHistoryScreen();
      case ViewId.salaryPreview:
        return const SalaryPreviewScreen();
      case ViewId.advanceSalary:
        return const SalaryAdvancesScreen();
      case ViewId.deductionsAppeals:
        return const PenaltyAppealsStaffScreen();
      case ViewId.myPerformance:
        return const MyPerformanceScreen();
      case ViewId.salaryGrowth:
        return const MySalaryHistoryScreen();
      case ViewId.personalInfo:
        return const TeacherProfileScreen();
      case ViewId.staffRegistration:
        final args = ref.watch(viewArgumentsProvider)['staffRegistration'] ?? {};
        return StaffRegistrationScreen(
          initialName: args['initialName'],
          initialEmail: args['initialEmail'],
          initialRole: args['initialRole'],
        );
      case ViewId.adminAttendanceEditor:
        final args = ref.watch(viewArgumentsProvider)['adminAttendanceEditor'] ?? {};
        return AdminAttendanceEditorScreen(
          userId: args['userId'] ?? '',
          userName: args['userName'] ?? 'Staff Member',
        );
      case ViewId.studentProfile:
        final args = ref.watch(viewArgumentsProvider)['studentProfile'] ?? {};
        return StudentProfileScreen(
          studentId: args['studentId'] ?? '',
          studentName: args['studentName'] ?? 'Student',
        );
      case ViewId.feeHistory:
        final args = ref.watch(viewArgumentsProvider)['feeHistory'] ?? {};
        return FeePaymentHistoryScreen(
          studentId: args['studentId'] ?? '',
          studentName: args['studentName'] ?? 'Student',
        );
      case ViewId.studentPromotion:
        return const StudentPromotionScreen();
      case ViewId.inventoryDashboard:
        return const InventoryDashboardScreen(showAppBar: false);
      case ViewId.addEditMaterial:
        final args = ref.watch(viewArgumentsProvider)['addEditMaterial'] ?? {};
        return AddEditMaterialScreen(
          material: args['material'],
        );
      case ViewId.leaveApplication:
        return const LeaveApplicationScreen();
      case ViewId.adminLeaveManagement:
        return const AdminLeaveManagementScreen(showAppBar: false);
      case ViewId.attendanceCorrectionReview:
        return const AdminAttendanceCorrectionReviewScreen(showAppBar: false);
      case ViewId.forgotPassword:
        return const ForgotPasswordScreen();
      case ViewId.staffActivityHistory:
        return const StaffActivityHistoryScreen();
      case ViewId.expense:
        return const FinanceInsightsCenterMasterScreen(); 
      case ViewId.submitResignation:
        return const SubmitResignationScreen();
      case ViewId.adminResignationManagement:
        return const AdminResignationManagementScreen();
      case ViewId.submitPurchaseRequest:
        return const PurchaseRequestFormScreen();
      case ViewId.myPurchaseRequests:
        return const MyPurchaseRequestsScreen();
      case ViewId.careerHub:
        return const TeacherCareerHubScreen();
    }
  }
}
