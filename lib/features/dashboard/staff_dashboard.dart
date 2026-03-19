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
import '../../data/services/offline_cache_service.dart';
import '../../core/utils/responsive_util.dart';
import './widgets/upcoming_events_widget.dart';
import '../../widgets/shared/safe_responsive_wrapper.dart';

class StaffDashboard extends ConsumerStatefulWidget {
  const StaffDashboard({super.key});

  @override
  ConsumerState<StaffDashboard> createState() => _StaffDashboardState();
}

class _StaffDashboardState extends ConsumerState<StaffDashboard> {
  bool get isDark => Theme.of(context).brightness == Brightness.dark;
  final _supabase = Supabase.instance.client;
  final _leaveRepo = LeaveRepository();
  final _quoteService = QuoteService();
  
  late final Stream<List<Map<String, dynamic>>> _profileStream;
  late final Stream<bool> _offlineStream;
  Stream<List<Map<String, dynamic>>>? _leaveBalancesStream;
  String? _activeYearId;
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
    _offlineStream = Stream.periodic(const Duration(seconds: 10))
        .asyncMap((_) => OfflineCacheService().isOnline())
        .asBroadcastStream();

    if (user == null) {
      _profileStream = Stream<List<Map<String, dynamic>>>.value(const <Map<String, dynamic>>[]);
      _leaveBalancesStream = Stream<List<Map<String, dynamic>>>.value(const <Map<String, dynamic>>[]);
      return;
    }

    _profileStream = StreamResilience.resilientStream(
      () => _supabase
          .from('profiles')
          .stream(primaryKey: ['id'])
          .eq('id', user.id),
      debugLabel: 'StaffDashProfile',
    ).asBroadcastStream();

    unawaited(_initLeaveBalanceStream(user.id));
  }

  Future<void> _initLeaveBalanceStream(String userId) async {
    try {
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      _activeYearId = activeYear['id']?.toString();
      _leaveBalancesStream = StreamResilience.resilientStream(
        () => _supabase
            .from('leave_balances')
            .stream(primaryKey: ['id'])
            .eq('user_id', userId),
        debugLabel: 'StaffDashLeaveBalances',
      ).asBroadcastStream();
      if (mounted) {
        setState(() {});
      }
    } catch (_) {
      _leaveBalancesStream = Stream<List<Map<String, dynamic>>>.value(const <Map<String, dynamic>>[]);
      if (mounted) {
        setState(() {});
      }
    }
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
      debugLabel: 'StaffDashNotifications',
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
    return _buildDashboardContent(context);
  }

  Widget _buildDashboardContent(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _profileStream,
      builder: (context, profileSnapshot) {
        final profile = profileSnapshot.hasData && profileSnapshot.data!.isNotEmpty ? profileSnapshot.data!.first : null;
        final role = profile?['role'] ?? 'teacher';

        final desktopContent = _buildDashboardList(context, profile, role, 5, 3.2);
        final tabletContent = _buildDashboardList(context, profile, role, 3, 2.8);
        final mobileContent = _buildDashboardList(context, profile, role, 2, 2.4, isMobile: true);

        return SafeResponsiveWrapper(
          desktop: desktopContent,
          tablet: tabletContent,
          mobile: mobileContent,
        );
      },
    );
  }

  Widget _buildDashboardList(
    BuildContext context, 
    Map<String, dynamic>? profile, 
    String role, 
    int gridCount, 
    double aspectRatio, 
    {bool isMobile = false}
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final compact = ResponsiveUtil.isCompactWidth(width);
        final ultraCompact = ResponsiveUtil.isUltraCompactWidth(width);
        final horizontalPadding = ultraCompact ? 12.0 : (compact ? 16.0 : 24.0);
        final effectiveGridCount = ResponsiveUtil.adaptiveGridCount(
          width - (horizontalPadding * 2),
          minTileWidth: ultraCompact ? 120 : (isMobile ? 150 : 180),
          minCount: 1,
          maxCount: gridCount,
        );
        final effectiveAspectRatio = ResponsiveUtil.adaptiveCardAspectRatio(
          width - (horizontalPadding * 2),
          crossAxisCount: effectiveGridCount,
          spacing: 16,
          minHeight: ultraCompact ? 88 : 100,
          minRatio: 1.0,
          maxRatio: aspectRatio,
        );

        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              StreamBuilder<bool>(
                stream: _offlineStream,
                initialData: true,
                builder: (context, snapshot) {
                  final isOnline = snapshot.data ?? true;
                  if (isOnline) return const SizedBox.shrink();
                  return Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                    color: Colors.orange.withValues(alpha: 0.8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.wifi_off_rounded, size: 14, color: Colors.white),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Offline Mode - Using Cached Data',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.outfit(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
              Container(
                width: double.infinity,
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  isMobile ? (ultraCompact ? 12 : 16) : 32,
                  horizontalPadding,
                  isMobile ? (ultraCompact ? 16 : 24) : 40,
                ),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: isDark 
                      ? [const Color(0xFFF9A825), const Color(0xFF3E2723)]
                      : [const Color(0xFFF9A825), const Color(0xFFE65100)],
                  ),
                  borderRadius: const BorderRadius.only(
                    bottomLeft: Radius.circular(24),
                    bottomRight: Radius.circular(24),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildWelcomeText(profile),
                    SizedBox(height: ultraCompact ? 16 : 24),
                    UpcomingEventsWidget(userRole: 'staff'),
                    SizedBox(height: ultraCompact ? 16 : 24),
                    if (isMobile || width < 720)
                      Column(
                        children: [
                          profile == null
                              ? _buildShiftCard('Loading...', '---')
                              : _buildShiftStatus(profile),
                          const SizedBox(height: 12),
                          _buildLeaveBalanceCard(),
                        ],
                      )
                    else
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
                padding: EdgeInsets.all(horizontalPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _getHeaderTitle(role),
                      style: GoogleFonts.outfit(
                        fontSize: compact ? 18 : 20,
                        fontWeight: FontWeight.bold,
                        color: Theme.of(context).primaryColor,
                      ),
                    ),
                    const SizedBox(height: 20),
                    GridView.count(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      crossAxisCount: effectiveGridCount,
                      mainAxisSpacing: 16,
                      crossAxisSpacing: 16,
                      childAspectRatio: effectiveAspectRatio,
                      children: _buildGridItems(role, context),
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

  List<Widget> _buildGridItems(String role, BuildContext context) {
    final acs = AccessControlService();
    final List<Widget> items = [
      _StaffHoverMenuCard(
        title: 'Mark My Presence',
        icon: Icons.location_on_rounded,
        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.markPresence),
      ),
      _StaffHoverMenuCard(
        title: 'Leave Portal',
        icon: Icons.account_balance_wallet_rounded,
        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.leavePortal),
      ),
      _StaffHoverMenuCard(
        title: 'Leave History',
        icon: Icons.history_edu_rounded,
        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.leaveHistory),
      ),
      _StaffHoverMenuCard(
        title: 'Staff Alerts',
        icon: Icons.mail_rounded,
        badgeCount: _unreadNotificationsCount,
        badgeColor: Colors.redAccent,
        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.staffAlerts),
      ),
      _StaffHoverMenuCard(
        title: 'My Attendance',
        icon: Icons.history_rounded,
        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.myAttendance),
      ),
    ];

    // Finance Permissions
    if (acs.hasPermission(role, UserPermission.manageFinances)) {
      items.addAll([
        _StaffHoverMenuCard(
          title: 'Fee Management',
          icon: Icons.account_balance_rounded,
          onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.feeManagement),
        ),
        _StaffHoverMenuCard(
          title: 'Staff Finances',
          icon: Icons.payments_rounded,
          onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.staffFinances),
        ),
      ]);
    }

    // Inventory Permissions
    if (acs.hasPermission(role, UserPermission.manageInventory)) {
      items.addAll([
        _StaffHoverMenuCard(
          title: 'Inventory Center',
          icon: Icons.inventory_2_rounded,
          onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.inventoryDashboard),
        ),
      ]);
    }

    // Request Tools (Universal for Staff)
    items.addAll([
      _StaffHoverMenuCard(
        title: 'Request Supplies',
        icon: Icons.shopping_basket_outlined,
        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.submitPurchaseRequest),
      ),
      _StaffHoverMenuCard(
        title: 'My Requests',
        icon: Icons.reorder_rounded,
        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.myPurchaseRequests),
      ),
      _StaffHoverMenuCard(
        title: 'Shift Swap',
        icon: Icons.swap_horiz_rounded,
        description: 'Request a shift change',
        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.shiftSwap),
      ),
    ]);

    // Role-Specific Academic Tools
    if (acs.canView(role, 'Students')) {
      items.add(
        _StaffHoverMenuCard(
          title: 'Students',
          icon: Icons.school_rounded,
          onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.students),
        ),
      );
    }

    if (acs.canView(role, 'Finance & Insights')) {
      items.add(
        _StaffHoverMenuCard(
          title: 'Finance & Insights',
          icon: Icons.pie_chart_rounded,
          onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.financeInsights),
        ),
      );
    }
    
    return items;
  }

  String _getHeaderTitle(String role) {
    final acs = AccessControlService();
    if (acs.hasPermission(role, UserPermission.manageFinances)) return 'Financial Tools';
    if (acs.hasPermission(role, UserPermission.manageInventory)) return 'Logistics Tools';
    if (role.toLowerCase() == 'teacher') return 'Academic Tools';
    return 'Staff Tools';
  }

  Widget _buildWelcomeText(Map<String, dynamic>? profile) {
    final user = Supabase.instance.client.auth.currentUser;
    final displayName = profile?['full_name'] ?? user?.email?.split('@')[0].toUpperCase() ?? 'TEACHER';
    final employeeId = profile?['employee_id'];
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = ResponsiveUtil.isCompactWidth(constraints.maxWidth);
        final ultraCompact = ResponsiveUtil.isUltraCompactWidth(constraints.maxWidth);
        final avatarUrl = profile?['avatar_url']?.toString();
        final avatar = avatarUrl != null && avatarUrl.isNotEmpty
            ? CircleAvatar(
                radius: compact ? 18 : 20,
                backgroundImage: NetworkImage(avatarUrl),
                backgroundColor: Colors.white24,
              )
            : CircleAvatar(
                radius: compact ? 18 : 20,
                backgroundColor: Theme.of(context).primaryColor,
                child: Text(
                  displayName.isNotEmpty ? displayName[0].toUpperCase() : '?',
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: compact ? 14 : 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _dailyQuote,
              style: GoogleFonts.outfit(
                color: Colors.white70,
                fontSize: compact ? 14 : 16,
              ),
              maxLines: ultraCompact ? 4 : 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            if (ultraCompact)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  avatar,
                  const SizedBox(height: 8),
                  Text(
                    'Welcome, $displayName${employeeId != null ? " ($employeeId)" : ""}',
                    style: GoogleFonts.outfit(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  avatar,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Welcome, $displayName${employeeId != null ? " ($employeeId)" : ""}',
                      style: GoogleFonts.outfit(
                        color: Colors.white,
                        fontSize: compact ? 20 : 24,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
          ],
        );
      },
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = ResponsiveUtil.isCompactWidth(constraints.maxWidth);
        return Container(
          padding: EdgeInsets.symmetric(horizontal: compact ? 12 : 16, vertical: compact ? 16 : 20),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            boxShadow: [
              if (!isDark) BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4)),
            ],
          ),
          child: Row(
            children: [
              Icon(Icons.timer_rounded, color: Colors.white, size: compact ? 20 : 24),
              SizedBox(width: compact ? 8 : 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.outfit(color: Colors.white70, fontSize: compact ? 9 : 10),
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.outfit(
                        color: Colors.white,
                        fontSize: compact ? 11 : 12,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: compact ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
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

  Widget _buildLeaveBalanceCard() {
    final user = _supabase.auth.currentUser;
    if (user == null) return const SizedBox.shrink();
    if (_leaveBalancesStream == null || _activeYearId == null) {
      return const SizedBox.shrink();
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _leaveBalancesStream,
      builder: (context, snapshot) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final allBalData = snapshot.data ?? [];
        final balData = allBalData.isEmpty ? null : allBalData.firstWhere(
          (b) => b['academic_year_id']?.toString() == _activeYearId && b['leave_type'] == 'casual',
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
              color: Colors.white.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
              boxShadow: [
                if (!isDark) BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, 4)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'CL Balance',
                        style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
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
}

class _StaffHoverMenuCard extends StatefulWidget {
  final String title;
  final String? description;
  final IconData icon;
  final int badgeCount;
  final Color badgeColor;
  final VoidCallback onTap;

  const _StaffHoverMenuCard({
    required this.title,
    this.description,
    required this.icon,
    this.badgeCount = 0,
    this.badgeColor = Colors.red,
    required this.onTap,
  });

  @override
  State<_StaffHoverMenuCard> createState() => _StaffHoverMenuCardState();
}

class _StaffHoverMenuCardState extends State<_StaffHoverMenuCard> with SingleTickerProviderStateMixin {
  bool get isDark => Theme.of(context).brightness == Brightness.dark;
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final compact = constraints.maxWidth < 180 || constraints.maxHeight < 80;
        final ultraCompact = constraints.maxWidth < 140 || constraints.maxHeight < 52;
        final hideDescription = constraints.maxHeight < 44 || constraints.maxWidth < 115;

        final baseGradient = isDark
            ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF160D0B), Color(0xFF0F0A09)])
            : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFAF3E0), Color(0xFFF5E6CC)]);

        final hoverGradient = isDark
            ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A120D), Color(0xFF160D0B)])
            : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF5E6CC), Color(0xFFEEDCBB)]);

        const brandGold = Color(0xFFF9A825);
        final defaultBorder = isDark ? Colors.white12 : Colors.black12;
        final hoverBorder = brandGold.withValues(alpha: 0.6);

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
                transform: Matrix4.identity()..setTranslationRaw(0.0, _isHovering ? -4.0 : 0.0, 0.0),
                padding: EdgeInsets.symmetric(
                  horizontal: ultraCompact ? 8 : 16,
                  vertical: ultraCompact ? 4 : 8,
                ),
                decoration: BoxDecoration(
                  gradient: _isHovering ? hoverGradient : baseGradient,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _isHovering ? hoverBorder : defaultBorder, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: _isHovering ? 25 : 20,
                      offset: Offset(0, _isHovering ? 12 : 8),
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
                            padding: EdgeInsets.all(ultraCompact ? 5 : (compact ? 8 : 10)),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [const Color(0xFFF9A825).withValues(alpha: 0.15), Colors.transparent],
                                stops: const [0.0, 1.0],
                              ),
                            ),
                            child: Icon(widget.icon, color: const Color(0xFFF9A825), size: ultraCompact ? 16 : (compact ? 22 : 28)),
                          ),
                        ),
                        SizedBox(width: ultraCompact ? 6 : (compact ? 10 : 14)),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: ultraCompact ? MainAxisAlignment.start : MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.title,
                                style: GoogleFonts.outfit(
                                  fontSize: ultraCompact ? 11 : 13,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFFF5F5F5),
                                  letterSpacing: 0.3,
                                  height: ultraCompact ? 0.95 : null,
                                ),
                                maxLines: ultraCompact ? 2 : (compact ? 2 : 1),
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (widget.description != null && !hideDescription) ...[
                                SizedBox(height: ultraCompact ? 1 : 2),
                                Text(
                                  widget.description!,
                                  style: GoogleFonts.outfit(
                                    fontSize: ultraCompact ? 9 : 11,
                                    color: Colors.white.withValues(alpha: 0.6),
                                    height: ultraCompact ? 0.95 : 1.2,
                                  ),
                                  maxLines: ultraCompact ? 1 : (compact ? 1 : 2),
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
                          padding: EdgeInsets.symmetric(horizontal: ultraCompact ? 6 : 8, vertical: ultraCompact ? 3 : 4),
                          decoration: BoxDecoration(
                            color: widget.badgeColor,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: widget.badgeColor.withValues(alpha: 0.4),
                                blurRadius: 4,
                                spreadRadius: 1,
                              )
                            ],
                          ),
                          child: Text(
                            '${widget.badgeCount}',
                            style: TextStyle(color: Colors.white, fontSize: ultraCompact ? 9 : 10, fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
