import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../admin/teacher_management_screen.dart';
import '../admin/academic_year_screen.dart';
import '../admin/shift_management_screen.dart';
import '../admin/charges_panel_screen.dart';
import '../admin/audit_log_screen.dart';
import '../student/student_list_screen.dart';
import '../fee/fee_management_screen.dart';
import '../expense/expense_screen.dart';
import '../salary/salary_summary_screen.dart';
import '../salary/salary_slip_form_screen.dart';
import '../admin/financial_report_screen.dart';
import '../admin/staff_registration_screen.dart';
import '../admin/uniform_management_screen.dart';
import '../../data/services/parent_import_service.dart';
import '../student/student_promotion_screen.dart';
import '../notifications/notification_screen.dart';
import '../calendar/calendar_screen.dart';
import '../admin/admin_leave_management_screen.dart';
import '../admin/penalty_appeals_screen.dart';
import '../admin/admin_attendance_reports_screen.dart';
import '../admin/admin_emergency_override_screen.dart';
import '../admin/admin_attendance_correction_review_screen.dart';
import '../admin/admin_leave_balance_management_screen.dart';
import '../admin/real_time_attendance_board.dart';
import '../admin/attendance_performance_report_screen.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../widgets/blinking_badge.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final _attendanceRepo = AttendanceRepository();
  final _supabase = Supabase.instance.client;
  bool _isCleaning = false;

  @override
  void initState() {
    super.initState();
    _cleanupAttendance();
  }

  Future<void> _cleanupAttendance() async {
    setState(() => _isCleaning = true);
    try {
      await _attendanceRepo.autoProcessNightlyAbsents();
    } catch (_) {}
    if (mounted) setState(() => _isCleaning = false);
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final userId = _supabase.auth.currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Shiksha Niketan (Admin Panel)',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          if (_isCleaning)
            const Center(child: SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _supabase.from('notifications')
                .stream(primaryKey: ['id'])
                .eq('user_id', userId ?? ''),
            builder: (context, snapshot) {
              final unreadCount = snapshot.hasData 
                  ? snapshot.data!.where((n) => n['is_read'] == false).length 
                  : 0;
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.notifications_active_outlined),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationScreen())),
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          '$unreadCount',
                          style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            }
          ),
          Container(
            margin: const EdgeInsets.only(right: 12),
            child: CircleAvatar(
              backgroundColor: Colors.white24,
              child: IconButton(
                icon: const Icon(Icons.logout, color: Colors.white, size: 20),
                onPressed: () async => await _supabase.auth.signOut(),
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AdminHeaderSection(),
            const SizedBox(height: 32),
            _buildStatCards(),
            const SizedBox(height: 48),
            Text(
              'Operations & Strategy',
              style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: primaryColor),
            ),
            const SizedBox(height: 16),
            _MenuGrid(),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCards() {
    return Row(
      children: const [
        Expanded(child: _StatCard(title: 'Attendance', value: '94%', icon: Icons.trending_up, trend: '+2% from yesterday')),
        SizedBox(width: 16),
        Expanded(child: _StatCard(title: 'Collection', value: '₹4.2L', icon: Icons.account_balance_wallet, trend: 'This Month')),
      ],
    );
  }
}

class _AdminHeaderSection extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'A Good Day for Learning!',
          style: GoogleFonts.outfit(
            color: Colors.white70,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Welcome Admin!',
          style: GoogleFonts.outfit(
            color: Colors.white,
            fontSize: 28,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Institutional Operations Manager',
          style: GoogleFonts.outfit(
            color: Colors.white70,
            fontSize: 13,
          ),
        ),
      ],
    );
  }
}

class _MenuGrid extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = constraints.maxWidth > 1200 ? 6 : constraints.maxWidth > 800 ? 4 : 3;
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.1,
          children: [
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: Supabase.instance.client.from('leave_requests').stream(primaryKey: ['id']).eq('status', 'pending'),
              builder: (context, snapshot) {
                final pendingCount = snapshot.hasData ? snapshot.data!.length : 0;
                return Stack(
                  children: [
                    Positioned.fill(
                      child: _MenuTile(
                        title: 'Leave Requests', 
                        icon: Icons.event_available_rounded, 
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminLeaveManagementScreen())),
                      ),
                    ),
                    if (pendingCount > 0)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(10)),
                          child: Text('$pendingCount', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                        ),
                      ),
                  ],
                );
              }
            ),
            StreamBuilder<List<Map<String, dynamic>>>(
              stream: Supabase.instance.client.from('notifications')
                  .stream(primaryKey: ['id'])
                  .eq('user_id', Supabase.instance.client.auth.currentUser?.id ?? ''),
              builder: (context, snapshot) {
                final hasUnread = snapshot.hasData && 
                    snapshot.data!.any((n) => n['is_read'] == false);
                return Stack(
                  children: [
                    Positioned.fill(
                      child: _MenuTile(
                        title: 'Staff Alerts', 
                        icon: Icons.mail_rounded, 
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationScreen())),
                      ),
                    ),
                    if (hasUnread)
                      const Positioned(
                        top: 8,
                        right: 8,
                        child: BlinkingBadge(),
                      ),
                  ],
                );
              }
            ),
            _MenuTile(title: 'Staff Dir.', icon: Icons.people_alt_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeacherManagementScreen()))),
            _MenuTile(title: 'New Staff', icon: Icons.person_add_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffRegistrationScreen()))),
            _MenuTile(title: 'Students', icon: Icons.school_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StudentListScreen()))),
            _MenuTile(title: 'Shifts', icon: Icons.timer_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShiftManagementScreen()))),
            _MenuTile(title: 'Billing', icon: Icons.receipt_long_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FeeManagementScreen()))),
            _MenuTile(title: 'Fee Config', icon: Icons.tune_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChargesPanelScreen()))),
            _MenuTile(title: 'Expenses', icon: Icons.account_balance_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ExpenseScreen()))),
            _MenuTile(title: 'Payroll', icon: Icons.payments_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SalarySummaryScreen()))),
            _MenuTile(title: 'Gen Slips', icon: Icons.summarize_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SalarySlipFormScreen()))),
            _MenuTile(title: 'Analytics', icon: Icons.analytics_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const FinancialReportScreen()))),
            _MenuTile(title: 'Calendar', icon: Icons.event_note_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalendarScreen()))),
            _MenuTile(title: 'Audit Logs', icon: Icons.security_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AuditLogScreen()))),
            _MenuTile(title: 'Promotion', icon: Icons.auto_graph_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StudentPromotionScreen()))),
            _MenuTile(title: 'Appeals', icon: Icons.gavel_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PenaltyAppealsScreen()))),
            _MenuTile(title: 'Attend Logs', icon: Icons.history_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAttendanceReportsScreen()))),
            _MenuTile(title: 'Corrections', icon: Icons.edit_calendar_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminAttendanceCorrectionReviewScreen()))),
            _MenuTile(title: 'Override', icon: Icons.emergency_share_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminEmergencyOverrideScreen()))),
            _MenuTile(title: 'Acad Years', icon: Icons.history_edu_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AcademicYearScreen()))),
            _MenuTile(title: 'Live Board', icon: Icons.live_tv_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RealTimeAttendanceBoard()))),
            _MenuTile(title: 'Perf Reports', icon: Icons.analytics_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendancePerformanceReport()))),
            _MenuTile(title: 'Leave Bals', icon: Icons.account_balance_wallet_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminLeaveBalanceManagementScreen()))),
            _MenuTile(title: 'Uniforms', icon: Icons.checkroom_rounded, onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const UniformManagementScreen()))),
            _MenuTile(title: 'Import Parents', icon: Icons.file_upload_rounded, onTap: () async {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  backgroundColor: const Color(0xFF1A1210),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  title: Text('Parent Data Import', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Download a blank template to fill parent details or upload a completed CSV file.', 
                        style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
                      const SizedBox(height: 24),
                      _DialogAction(
                        icon: Icons.download_rounded,
                        label: 'Get CSV Template',
                        onTap: () async {
                          Navigator.pop(context);
                          await ParentImportService().downloadTemplate();
                        },
                      ),
                      const SizedBox(height: 12),
                      _DialogAction(
                        icon: Icons.upload_file_rounded,
                        label: 'Upload Filled CSV',
                        onTap: () async {
                          Navigator.pop(context);
                          final count = await ParentImportService().importParentsFromCsv();
                          if (count > 0 && context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Successfully imported $count parents!'), backgroundColor: Colors.green));
                          }
                        },
                      ),
                    ],
                  ),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey))),
                  ],
                ),
              );
            }),
          ],
    );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final String trend;

  const _StatCard({required this.title, required this.value, required this.icon, required this.trend});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.white, size: 20),
          const SizedBox(height: 12),
          Text(value, style: GoogleFonts.outfit(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          Text(title, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 8),
          Text(trend, style: GoogleFonts.outfit(color: Colors.white.withOpacity(0.5), fontSize: 10)),
        ],
      ),
    );
  }
}

class _MenuTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  const _MenuTile({required this.title, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: const Color(0xFF231815),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withOpacity(0.05)),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: primaryColor, size: 24),
            const SizedBox(height: 8),
            Text(title, textAlign: TextAlign.center, style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.white)),
          ],
        ),
      ),
    );
  }
}

class _DialogAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _DialogAction({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Row(
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
            const SizedBox(width: 12),
            Text(label, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
            const Spacer(),
            const Icon(Icons.chevron_right_rounded, color: Colors.white24),
          ],
        ),
      ),
    );
  }
}
