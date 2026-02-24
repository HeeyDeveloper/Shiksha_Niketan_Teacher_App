import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../attendance/attendance_screen.dart';
import '../salary/salary_summary_screen.dart';
import '../salary/salary_preview_screen.dart';
import '../salary/teacher_salary_slips_screen.dart';
import '../notifications/notification_screen.dart';
import '../attendance/teacher_attendance_history_screen.dart';
import '../profile/teacher_profile_screen.dart';
import '../attendance/leave_application_screen.dart';
import '../attendance/leave_status_screen.dart';
import '../attendance/leave_portal_screen.dart';
import '../../data/services/movement_service.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/models/leave_balance_model.dart';
import '../../widgets/blinking_badge.dart';

class TeacherDashboard extends StatefulWidget {
  const TeacherDashboard({super.key});

  @override
  State<TeacherDashboard> createState() => _TeacherDashboardState();
}

class _TeacherDashboardState extends State<TeacherDashboard> {
  String? _fullName;
  String? _employeeId;
  final _supabase = Supabase.instance.client;
  final _leaveRepo = LeaveRepository();
  LeaveBalanceModel? _clBalance;

  @override
  void initState() {
    super.initState();
    _loadTeacherData();
    _loadLeaveBalance();
    MovementService().startTracking();
  }

  Future<void> _loadLeaveBalance() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      final yearId = activeYear['id'];
      
      await _leaveRepo.checkAndCreditMonthlyCL(user.id, yearId);
      final balance = await _leaveRepo.getLeaveBalance(user.id, yearId, 'casual');
      if (mounted) setState(() => _clBalance = balance);
    } catch (_) {}
  }

  Future<void> _loadTeacherData() async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    try {
      final data = await _supabase
          .from('profiles')
          .select('full_name, employee_id')
          .eq('id', user.id)
          .single();
      
      if (mounted) {
        setState(() {
          _fullName = data['full_name'];
          _employeeId = data['employee_id'];
        });
      }
    } catch (e) {
      debugPrint('Error loading data: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final userId = _supabase.auth.currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Instructor Portal',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _supabase.from('notifications')
                .stream(primaryKey: ['id'])
                .eq('user_id', userId ?? ''),
            builder: (context, snapshot) {
              final unreadNotifications = snapshot.hasData 
                  ? snapshot.data!.where((n) => n['is_read'] == false).toList()
                  : [];
              final unreadCount = unreadNotifications.length;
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
                onPressed: () async {
                  MovementService().stopTracking();
                  await _supabase.auth.signOut();
                },
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Section
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 32, 24, 40),
              decoration: BoxDecoration(
                color: primaryColor,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(32),
                  bottomRight: Radius.circular(32),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildWelcomeText(),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(child: _buildShiftStatus()),
                      const SizedBox(width: 12),
                      Expanded(child: _buildLeaveBalanceCard()),
                    ],
                  ),
                ],
              ),
            ),

            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'My Academic Tools',
                    style: GoogleFonts.outfit(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: primaryColor,
                    ),
                  ),
                  const SizedBox(height: 20),
                  
                  // Menu Grid
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final crossAxisCount = constraints.maxWidth > 1200 ? 6 : constraints.maxWidth > 800 ? 4 : 3;
                      return GridView.count(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisCount: crossAxisCount,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 1.0,
                        children: [
                          _TeacherMenuTile(
                            title: 'Mark My Presence',
                            icon: Icons.location_on_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendanceScreen())),
                          ),
                          _TeacherMenuTile(
                            title: 'My Documents',
                            icon: Icons.folder_shared_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeacherSalarySlipsScreen())),
                          ),
                          _TeacherMenuTile(
                            title: 'Personal Info',
                            icon: Icons.badge_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeacherProfileScreen())),
                          ),
                          _TeacherMenuTile(
                            title: 'Leave Portal',
                            icon: Icons.account_balance_wallet_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LeavePortalScreen())),
                          ),
                          _TeacherMenuTile(
                            title: 'Leave History',
                            icon: Icons.history_edu_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LeaveStatusScreen())),
                          ),
                          StreamBuilder<List<Map<String, dynamic>>>(
                            stream: _supabase.from('notifications')
                                .stream(primaryKey: ['id'])
                                .eq('user_id', userId ?? ''),
                            builder: (context, snapshot) {
                              final hasUnread = snapshot.hasData && 
                                  snapshot.data!.any((n) => n['is_read'] == false);
                              return Stack(
                                children: [
                                  Positioned.fill(
                                    child: _TeacherMenuTile(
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
                          _TeacherMenuTile(
                            title: 'My Attendance',
                            icon: Icons.history_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TeacherAttendanceHistoryScreen())),
                          ),
                          _TeacherMenuTile(
                            title: 'Salary Preview',
                            icon: Icons.price_check_rounded,
                            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SalaryPreviewScreen())),
                          ),
                        ],
                      );
                    }
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWelcomeText() {
    final user = Supabase.instance.client.auth.currentUser;
    final displayName = _fullName ?? user?.email?.split('@')[0].toUpperCase() ?? 'TEACHER';
    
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
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                'Welcome, $displayName${_employeeId != null ? " ($_employeeId)" : ""}',
                style: GoogleFonts.outfit(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildShiftStatus() {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.15),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: Row(
        children: [
          const Icon(Icons.timer_rounded, color: Colors.white, size: 28),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Assigned Shift',
                  style: GoogleFonts.outfit(color: Colors.white70, fontSize: 11),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  '07:30 AM - 02:00 PM',
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaveBalanceCard() {
    final now = DateTime.now();
    final monthKey = "${now.year}-${now.month.toString().padLeft(2, '0')}";
    final accrualStatus = _clBalance?.monthlyAccruals[monthKey] ?? 'pending';
    final isEligible = accrualStatus == 'credited';

    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LeavePortalScreen())),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(0.05)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('CL Balance', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
                Icon(
                  isEligible ? Icons.check_circle : Icons.error_outline,
                  color: isEligible ? Colors.greenAccent : Colors.orangeAccent,
                  size: 14,
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              '${_clBalance?.currentBalance ?? 0}',
              style: GoogleFonts.outfit(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TeacherMenuTile extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  const _TeacherMenuTile({
    required this.title,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF160D0B),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: primaryColor.withOpacity(0.1)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.2),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: primaryColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: primaryColor, size: 24),
            ),
            Expanded(
              child: Center(
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white.withOpacity(0.9),
                    letterSpacing: 0.5,
                    height: 1.0,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
