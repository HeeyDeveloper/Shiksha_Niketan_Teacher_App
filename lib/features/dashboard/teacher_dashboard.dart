import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/navigation/app_navigation_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/utils/stream_resilience.dart';
import 'package:google_fonts/google_fonts.dart';
import 'dart:async';
import '../../data/services/quote_service.dart';
import '../../data/services/movement_service.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/services/access_control_service.dart';
import './widgets/upcoming_events_widget.dart';

class TeacherDashboard extends ConsumerStatefulWidget {
  const TeacherDashboard({super.key});

  @override
  ConsumerState<TeacherDashboard> createState() => _TeacherDashboardState();
}

class _TeacherDashboardState extends ConsumerState<TeacherDashboard> {
  final _supabase = Supabase.instance.client;
  final _leaveRepo = LeaveRepository();
  final _quoteService = QuoteService();
  
  Stream<List<Map<String, dynamic>>>? _profileStream;
  String _dailyQuote = "A Good Day for Learning!";
  int _unreadNotificationsCount = 0;
  StreamSubscription? _notificationSubscription;

  @override
  void initState() {
    super.initState();
    _fetchDailyQuote();
    _initStreams();
    _initNotificationListener();
    _checkCredit();
    MovementService().startTracking();
  }

  Future<void> _fetchDailyQuote() async {
    final quote = await _quoteService.getDailyQuote();
    if (mounted) {
      setState(() => _dailyQuote = quote);
    }
  }

  void _initStreams() {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    _profileStream = StreamResilience.resilientStream(
      () => _supabase
          .from('profiles')
          .stream(primaryKey: ['id'])
          .eq('id', user.id),
      debugLabel: 'TeacherDashProfile',
    );
  }

  Future<void> _checkCredit() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      await _leaveRepo.checkAndCreditMonthlyCL(user.id, activeYear['id']);
    } catch (_) {}
  }

  @override
  void dispose() {
    _notificationSubscription?.cancel();
    super.dispose();
  }

  void _initNotificationListener() {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    _notificationSubscription = StreamResilience.resilientStream(
      () => _supabase
          .from('notifications')
          .stream(primaryKey: ['id'])
          .eq('user_id', userId),
      debugLabel: 'TeacherDashNotifications',
    ).listen((data) {
          if (mounted) {
            setState(() {
              _unreadNotificationsCount = data.where((n) => n['is_read'] == false).length;
            });
          }
        });
  }

  @override
  Widget build(BuildContext context) {
    if (_profileStream == null) _initStreams();
    return _buildDashboardContent(context);
  }

  Widget _buildDashboardContent(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _profileStream,
      builder: (context, profileSnapshot) {
        final profile = profileSnapshot.hasData && profileSnapshot.data!.isNotEmpty ? profileSnapshot.data!.first : null;
        final role = profile?['role'] ?? 'teacher';

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
                // Header Section
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 40),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Color(0xFFF2A23A),
                        Color(0xFFE38FA2),
                      ],
                    ),
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(32),
                      bottomRight: Radius.circular(32),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildWelcomeText(profile),
                      const SizedBox(height: 24),
                      UpcomingEventsWidget(userRole: 'staff'),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          if (profile == null)
                            Expanded(child: _buildShiftCard('Loading...', '---'))
                          else
                            Expanded(child: _buildShiftStatus(profile)),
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
                        color: Theme.of(context).primaryColor,
                      ),
                    ),
                    const SizedBox(height: 20),
                    
                    // Menu Grid
                    LayoutBuilder(
                      builder: (context, constraints) {
                        int crossAxisCount;
                        double childAspectRatio;
                        
                        if (constraints.maxWidth > 1200) {
                          crossAxisCount = 5;
                          childAspectRatio = 3.2; 
                        } else if (constraints.maxWidth > 800) {
                          crossAxisCount = 4;
                          childAspectRatio = 3.0; 
                        } else if (constraints.maxWidth > 600) {
                          crossAxisCount = 3;
                          childAspectRatio = 2.8; 
                        } else {
                          crossAxisCount = 2;
                          childAspectRatio = 2.4; 
                        }

                        final acs = AccessControlService();

                        return GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: crossAxisCount,
                          mainAxisSpacing: 16,
                          crossAxisSpacing: 16,
                          childAspectRatio: childAspectRatio,
                          children: [
                            // 1. Mark My Presence (Attendance IQ)
                            _TeacherHoverMenuCard(
                              title: 'Mark My Presence',
                              icon: Icons.location_on_rounded,
                              onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.markPresence),
                            ),
                            // 2. Leave Portal (Attendance IQ)
                            _TeacherHoverMenuCard(
                              title: 'Leave Portal',
                              icon: Icons.account_balance_wallet_rounded,
                              onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.leavePortal),
                            ),
                            // 3. Leave History (Attendance IQ)
                            _TeacherHoverMenuCard(
                              title: 'Leave History',
                              icon: Icons.history_edu_rounded,
                              onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.leaveHistory),
                            ),
                            // 4. Staff Alerts (Broadcast)
                            _TeacherHoverMenuCard(
                              title: 'Staff Alerts',
                              icon: Icons.mail_rounded,
                              badgeCount: _unreadNotificationsCount,
                              badgeColor: Colors.redAccent,
                              onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.staffAlerts),
                            ),
                            // 5. My Attendance (Attendance IQ)
                            _TeacherHoverMenuCard(
                              title: 'My Attendance',
                              icon: Icons.history_rounded,
                              onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.myAttendance),
                            ),
                            // 6. Request Supplies (Asset & Charges)
                            _TeacherHoverMenuCard(
                              title: 'Request Supplies',
                              icon: Icons.shopping_basket_outlined,
                              onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.submitPurchaseRequest),
                            ),
                            // 7. My Requests (Asset & Charges)
                            _TeacherHoverMenuCard(
                              title: 'My Requests',
                              icon: Icons.reorder_rounded,
                              onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.myPurchaseRequests),
                            ),

                            // Dynamic Extra Modules (Permitted via Admin Settings)
                            if (acs.canView(role, 'Students'))
                              _TeacherHoverMenuCard(
                                title: 'Students',
                                icon: Icons.school_rounded,
                                onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.students),
                              ),
                            if (acs.canView(role, 'Finance & Insights'))
                              _TeacherHoverMenuCard(
                                title: 'Finance & Insights',
                                icon: Icons.pie_chart_rounded,
                                onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.financeInsights),
                              ),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWelcomeText(Map<String, dynamic>? profile) {
    final user = Supabase.instance.client.auth.currentUser;
    final displayName = profile?['full_name'] ?? user?.email?.split('@')[0].toUpperCase() ?? 'TEACHER';
    final employeeId = profile?['employee_id'];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _dailyQuote,
          style: GoogleFonts.outfit(
            color: Colors.white70,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (profile?['avatar_url'] != null && profile!['avatar_url'].toString().isNotEmpty)
              CircleAvatar(
                radius: 20,
                backgroundImage: NetworkImage(profile['avatar_url']),
                backgroundColor: Colors.white24,
              )
            else
              CircleAvatar(
                radius: 20,
                backgroundColor: Theme.of(context).primaryColor,
                child: Text(
                  displayName.isNotEmpty ? displayName[0].toUpperCase() : '?',
                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Welcome, $displayName${employeeId != null ? " ($employeeId)" : ""}',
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

  Widget _buildShiftStatus(Map<String, dynamic>? profile) {
    if (profile == null) return _buildShiftCard('Loading...', '---');
    
    final weekdayShiftId = profile['weekday_shift_id'] ?? profile['assigned_shift_id'];
    if (weekdayShiftId == null) {
      return _buildShiftCard('Not Assigned', 'No shift template');
    }

    return FutureBuilder<Map<String, dynamic>?>(
      future: AttendanceRepository().resolveActiveShift(profile['id'], DateTime.now()),
      builder: (context, snapshot) {
        final shift = snapshot.data;
        final shiftName = shift?['name'] ?? 'Assigned Shift';
        final shiftTimes = shift != null 
            ? "${shift['start_time']} - ${shift['end_time']}" 
            : (snapshot.connectionState == ConnectionState.waiting ? 'Resolving...' : 'Mode: Weekday');

        return _buildShiftCard(shiftName, shiftTimes);
      }
    );
  }

  Widget _buildShiftCard(String title, String subtitle) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      decoration: BoxDecoration(
        color: Colors.white.withAlpha(38), // 0.15 * 255
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withAlpha(25)), // 0.1 * 255
      ),
      child: Row(
        children: [
          const Icon(Icons.timer_rounded, color: Colors.white, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: GoogleFonts.outfit(color: Colors.white70, fontSize: 10),
                  maxLines: 1,
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaveBalanceCard() {
    final user = _supabase.auth.currentUser;
    if (user == null) return const SizedBox.shrink();

    return FutureBuilder<Map<String, dynamic>>(
      future: _supabase.from('academic_years').select('id').eq('is_active', true).single(),
      builder: (context, yearSnapshot) {
        if (!yearSnapshot.hasData) return const SizedBox.shrink();
        final yearId = yearSnapshot.data!['id'];

        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: StreamResilience.resilientStream(
            () => _supabase
                .from('leave_balances')
                .stream(primaryKey: ['id'])
                .eq('user_id', user.id),
            debugLabel: 'TeacherDashLeaveBalances',
          ),
          builder: (context, snapshot) {
            final allBalData = snapshot.data ?? [];
            final balData = allBalData.isEmpty ? null : allBalData.firstWhere(
              (b) => b['academic_year_id'] == yearId && b['leave_type'] == 'casual',
              orElse: () => <String, dynamic>{},
            );

            final currentBalance = balData?['current_balance'] ?? 0;
            final monthlyAccruals = balData?['monthly_accruals'] as Map<String, dynamic>? ?? {};

            final now = DateTime.now();
            final monthKey = "${now.year}-${now.month.toString().padLeft(2, '0')}";
            final accrualStatus = monthlyAccruals[monthKey] ?? 'pending';
            final isEligible = accrualStatus == 'credited';

            return InkWell(
              onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.leavePortal),
              child: Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(25), // 0.1 * 255
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: Colors.white.withAlpha(13)), // 0.05 * 255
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
                      '$currentBalance',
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
        );
      }
    );
  }
}

class _TeacherHoverMenuCard extends StatefulWidget {
  final String title;
  final String? description;
  final IconData icon;
  final bool isPrimary;
  final int badgeCount;
  final Color badgeColor;
  final VoidCallback onTap;

  const _TeacherHoverMenuCard({
    required this.title,
    this.description,
    required this.icon,
    this.isPrimary = false,
    this.badgeCount = 0,
    this.badgeColor = Colors.red,
    required this.onTap,
  });

  @override
  State<_TeacherHoverMenuCard> createState() => _TeacherHoverMenuCardState();
}

class _TeacherHoverMenuCardState extends State<_TeacherHoverMenuCard> with SingleTickerProviderStateMixin {
  bool _isHovering = false;
  late AnimationController _pressController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Gradients
    final baseGradient = widget.isPrimary
        ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF341A13), Color(0xFF3D1F17)])
        : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2B140F), Color(0xFF341A13)]);
            
    final hoverGradient = widget.isPrimary
        ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3D1F17), Color(0xFF47241A)])
        : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF341A13), Color(0xFF3A1C15)]);

    // Borders
    final defaultBorder = widget.isPrimary ? const Color.fromRGBO(255, 170, 0, 0.4) : const Color.fromRGBO(255, 255, 255, 0.05);
    const hoverBorder = Color.fromRGBO(255, 170, 0, 0.4);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: GestureDetector(
        onTapDown: (_) => _pressController.forward(),
        onTapUp: (_) {
          _pressController.reverse();
          widget.onTap();
        },
        onTapCancel: () => _pressController.reverse(),
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            transform: Matrix4.identity()..translate(0.0, _isHovering ? -4.0 : 0.0),
            padding: EdgeInsets.symmetric(horizontal: widget.isPrimary ? 20 : 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: _isHovering ? hoverGradient : baseGradient,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _isHovering ? hoverBorder : defaultBorder, width: 1),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(102), // 0.4 * 255
                  blurRadius: _isHovering ? 25 : 20,
                  offset: Offset(0, _isHovering ? 12 : 8),
                ),
                if (widget.isPrimary)
                  BoxShadow(
                    color: const Color(0xFFFFAA00).withAlpha(_isHovering ? 89 : 64), // 0.35/0.25 * 255
                    blurRadius: 25,
                    spreadRadius: 1,
                  ),
              ],
            ),
            child: Stack(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    AnimatedScale(
                      scale: _isHovering ? 1.05 : 1.0,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        padding: EdgeInsets.all(widget.isPrimary ? 12 : 10),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [Color.fromRGBO(255, 170, 0, 0.25), Colors.transparent],
                            stops: [0.0, 1.0],
                          ),
                        ),
                        child: Icon(widget.icon, color: const Color(0xFFFFAA00), size: widget.isPrimary ? 36 : 28),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: GoogleFonts.outfit(
                              fontSize: widget.isPrimary ? 15 : 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFF5F5F5),
                              letterSpacing: 0.3,
                            ),
                            maxLines: MediaQuery.of(context).size.width < 600 ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (widget.description != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.description!,
                              style: GoogleFonts.outfit(
                                fontSize: 11,
                                color: Colors.white.withAlpha(153), // 0.6 * 255
                                height: 1.2,
                              ),
                              maxLines: MediaQuery.of(context).size.width < 600 ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ]
                        ],
                      ),
                    ),
                  ],
                ),
                if (widget.badgeCount > 0)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: widget.badgeColor,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: widget.badgeColor.withAlpha(102), // 0.4 * 255
                            blurRadius: 4,
                            spreadRadius: 1,
                          )
                        ],
                      ),
                      child: Text(
                        '${widget.badgeCount}',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
