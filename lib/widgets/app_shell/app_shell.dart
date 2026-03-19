import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../core/navigation/view_registry.dart';
import '../../data/services/auth_service.dart';
import '../../data/services/access_control_service.dart';
import '../../widgets/shared/safe_responsive_wrapper.dart';
import '../../widgets/shared/responsive_viewport_frame.dart';

class AppShell extends ConsumerStatefulWidget {
  final String role;
  const AppShell({super.key, required this.role});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  /// LRU Cache to manage views in the IndexedStack.
  /// We keep a maximum of 5 unique views alive at once to optimize memory.
  final List<ViewState> _activeViewCache = [];
  static const int _maxCacheSize = 5;
  late final VoidCallback _permissionsRefreshListener;

  @override
  void initState() {
    super.initState();
    // Initialize cache with current state
    final initialNav = ref.read(appNavigationProvider);
    _updateCache(initialNav.currentViewState);
    _permissionsRefreshListener = _onPermissionsChanged;
    AccessControlService()
        .permissionsVersionListenable
        .addListener(_permissionsRefreshListener);
    unawaited(AccessControlService().startPermissionSync(role: widget.role));
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.role != widget.role) {
      unawaited(AccessControlService().startPermissionSync(role: widget.role));
    }
  }

  @override
  void dispose() {
    AccessControlService()
        .permissionsVersionListenable
        .removeListener(_permissionsRefreshListener);
    unawaited(AccessControlService().stopPermissionSync());
    super.dispose();
  }

  void _updateCache(ViewState state) {
    if (!mounted) return;
    
    final existingIndex = _activeViewCache.indexOf(state);
    if (existingIndex != -1) {
      // Update LRU: move to end
      final foundState = _activeViewCache.removeAt(existingIndex);
      setState(() {
        _activeViewCache.add(foundState);
      });
    } else {
      // Check if we need to prune the cache
      setState(() {
        if (_activeViewCache.length >= _maxCacheSize) {
          _activeViewCache.removeAt(0);
        }
        _activeViewCache.add(state);
      });
    }
  }

  void _onPermissionsChanged() {
    if (!mounted) return;
    setState(() {});
    unawaited(_ensureCurrentViewStillAllowed());
  }

  Future<void> _ensureCurrentViewStillAllowed() async {
    final currentView = ref.read(appNavigationProvider).currentViewState;
    final result = await evaluateRolePermissionForView(currentView);
    if (!mounted || result.allowed) return;
    final redirectTo = result.redirectTo ?? ViewId.dashboard;
    ref.read(appNavigationProvider.notifier).navigateTo(
      redirectTo,
      clearHistory: true,
    );
  }

  int _getViewIndex(ViewState state) {
    return _activeViewCache.indexOf(state);
  }

  String _getViewTitle(ViewId viewId) {
    final isStaff = widget.role.toLowerCase() != 'admin';
    switch (viewId) {
      case ViewId.dashboard:
        if (!isStaff) return 'Shiksha Niketan';
        final acs = AccessControlService();
        if (acs.hasPermission(widget.role, UserPermission.manageFinances)) return 'Financial Hub';
        if (acs.hasPermission(widget.role, UserPermission.manageInventory)) return 'Logistics Hub';
        if (widget.role.toLowerCase() == 'teacher') return 'Instructor Portal';
        return 'Staff Portal';
      case ViewId.attendanceIntelligence:
        return 'Attendance Intelligence';
      case ViewId.staffIntel:
        return 'Staff Intelligence';
      case ViewId.students:
        return 'Student Records';
      case ViewId.academicYears:
        return 'Academic Year Management';
      case ViewId.financeInsights:
        return 'Financial Insights';
      case ViewId.broadcast:
        return 'Broadcast Center';
      case ViewId.staffAlerts:
        return 'Staff Alerts';
      case ViewId.pendingDistribution:
        return 'Pending Distribution';
      case ViewId.assetCharges:
        return 'Asset & Charges';
      case ViewId.chargesPanel:
        return 'Charges Panel';
      case ViewId.calendar:
        return 'Campus Calendar';
      case ViewId.exportData:
        return 'Export Center';
      case ViewId.adminSettings:
        return 'Admin Settings';
      case ViewId.staffFinances:
        return 'Staff Finances';
      case ViewId.markPresence:
        return 'Attendance Portal';
      case ViewId.myDocuments:
        return 'My Documents';
      case ViewId.personalInfo:
        return 'My Profile';
      case ViewId.leavePortal:
        return 'Leave Portal';
      case ViewId.addEditMaterial:
        return 'Material Management';
      case ViewId.inventoryTransactions:
        return 'Inventory History';
      case ViewId.inventoryDashboard:
        return 'Inventory Dashboard';
      case ViewId.materialsList:
        return 'Inventory List';
      case ViewId.studentProfile:
        return 'Student Profile';
      case ViewId.feeHistory:
        return 'Fee History';
      case ViewId.staffActivityHistory:
        return 'Security Audit';
      case ViewId.studentPromotion:
        return 'Student Promotion';
      case ViewId.hrCompensation:
        return 'HR Compensation';
      case ViewId.feeManagement:
        return 'Fee Management';
      case ViewId.expense:
        return 'Expense Management';
      case ViewId.salaryGrowth:
        return 'Salary Growth';
      case ViewId.myPerformance:
        return 'Performance';
      case ViewId.advanceSalary:
        return 'Advances';
      case ViewId.deductionsAppeals:
        return 'Salary Appeals';
      case ViewId.attendanceCorrectionReview:
        return 'Attendance Review';
      case ViewId.adminAttendanceEditor:
        return 'Attendance Editor';
      case ViewId.leaveHistory:
        return 'Leave History';
      case ViewId.myAttendance:
        return 'My Attendance';
      case ViewId.salaryPreview:
        return 'Salary Preview';
      case ViewId.adminLeaveManagement:
        return 'Leave Management';
      case ViewId.rolePermissions:
        return 'Role Permissions';
      case ViewId.hrManagement:
        return 'HR Management';
      case ViewId.hrSettings:
        return 'HR Settings';
      case ViewId.whatsappLogs:
        return 'WhatsApp Logs';
      case ViewId.staffRegistration:
        return 'Staff Registration';
      case ViewId.billingSettings:
        return 'Billing & Automation';
      case ViewId.leaveApplication:
        return 'Leave Application';
      case ViewId.forgotPassword:
        return 'Reset Password';
      case ViewId.submitResignation:
        return 'Submit Resignation';
      case ViewId.adminResignationManagement:
        return 'Resignation Management';
      case ViewId.submitPurchaseRequest:
        return 'Staff Purchase Request';
      case ViewId.myPurchaseRequests:
        return 'My Requests';
      case ViewId.careerHub:
        return 'Career & Resignation';
      case ViewId.shiftSwap:
        return 'Shift Swap Management';
    }
  }

  @override
  Widget build(BuildContext context) {
    // Listen to navigation changes and update LRU cache outside of build
    ref.listen<AppNavigationState>(appNavigationProvider, (previous, next) {
      if (previous?.currentViewState != next.currentViewState) {
        _updateCache(next.currentViewState);
      }
    });

    final navState = ref.watch(appNavigationProvider);
    final currentIndex = _getViewIndex(navState.currentViewState);
    final notifier = ref.read(appNavigationProvider.notifier);

    final isStaff = widget.role.toLowerCase() != 'admin';
    final acs = AccessControlService();

    final shell = Scaffold(
      backgroundColor: const Color(0xFF0F0A09),
      appBar: AppBar(
        title: Text(
          _getViewTitle(navState.currentViewState.viewId),
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.bold, 
            fontSize: 18,
            color: const Color(0xFFF9A825),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        backgroundColor: const Color(0xFF160D0B),
        iconTheme: const IconThemeData(color: Color(0xFFF9A825)),
        leading: navState.stack.length > 1 
          ? IconButton(
              icon: const Icon(Icons.arrow_back),
              onPressed: () => notifier.goBack(),
            )
          : Builder(builder: (context) => IconButton(
              icon: const Icon(Icons.menu),
              onPressed: () => Scaffold.of(context).openDrawer(),
            )),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white, size: 20),
            onPressed: () async => await AuthService().signOut(),
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: const Color(0xFF160D0B),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [const Color(0xFFF9A825), const Color(0xFF3E2723)],
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                   Text(
                    'Shiksha Niketan',
                    style: GoogleFonts.outfit(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  // Add Student Button
                  Padding(
                    padding: const EdgeInsets.only(top: 4.0),
                    child: Text(
                      isStaff ? 'Faculty Member' : 'Administrator',
                      style: GoogleFonts.outfit(color: Colors.white70, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
            _buildDrawerTile(Icons.dashboard, 'Dashboard', ViewId.dashboard),
            if (isStaff) ...[
              const Divider(color: Colors.white10),
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 12, bottom: 8),
                child: Text('My Personnel Tools', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
              _buildDrawerTile(Icons.badge_rounded, 'Personal Info', ViewId.personalInfo),
              _buildDrawerTile(Icons.exit_to_app_rounded, 'Career Hub', ViewId.careerHub),
              _buildDrawerTile(Icons.folder_shared_rounded, 'My Documents', ViewId.myDocuments),
              _buildDrawerTile(Icons.star_rounded, 'My Performance', ViewId.myPerformance),
              
              const Divider(color: Colors.white10),
              Padding(
                padding: const EdgeInsets.only(left: 16, top: 12, bottom: 8),
                child: Text('Financial Tracking', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12, fontWeight: FontWeight.bold)),
              ),
              _buildDrawerTile(Icons.price_check_rounded, 'Salary Preview', ViewId.salaryPreview),
              _buildDrawerTile(Icons.request_page_rounded, 'Advance Salary', ViewId.advanceSalary),
              _buildDrawerTile(Icons.money_off_rounded, 'Deductions & Appeals', ViewId.deductionsAppeals),
              _buildDrawerTile(Icons.trending_up_rounded, 'Salary Growth', ViewId.salaryGrowth),
            ],

            // Extra modules permitted via DP
            if (isStaff) ...[
              if (acs.canView(widget.role, 'Staff Finances'))
                _buildDrawerTile(Icons.payments, 'Staff Finances', ViewId.staffFinances),
              if (acs.canView(widget.role, 'Attendance IQ'))
                _buildDrawerTile(Icons.insights, 'Attendance IQ', ViewId.attendanceIntelligence),
              if (acs.canView(widget.role, 'Staff Intel'))
                _buildDrawerTile(Icons.badge, 'Staff Intel', ViewId.staffIntel),
              if (acs.canView(widget.role, 'Students'))
                _buildDrawerTile(Icons.school, 'Students', ViewId.students),
              if (acs.canView(widget.role, 'Finance & Insights'))
                _buildDrawerTile(Icons.pie_chart, 'Finance & Insights', ViewId.financeInsights),
              if (acs.canView(widget.role, 'Asset & Charges'))
                _buildDrawerTile(Icons.inventory_2, 'Asset & Charges', ViewId.assetCharges),
              if (acs.canView(widget.role, 'Acad Years'))
                _buildDrawerTile(Icons.history_edu, 'Acad Years', ViewId.academicYears),
              if (acs.canView(widget.role, 'Broadcast'))
                _buildDrawerTile(Icons.campaign, 'Broadcast', ViewId.broadcast),
            ],

            if (!isStaff) ...[
              _buildDrawerTile(Icons.payments, 'Staff Finances', ViewId.staffFinances),
              _buildDrawerTile(Icons.insights, 'Attendance IQ', ViewId.attendanceIntelligence),
              _buildDrawerTile(Icons.badge, 'Staff Intel', ViewId.staffIntel),
              _buildDrawerTile(Icons.school, 'Students', ViewId.students),
            ],
            const Divider(color: Colors.white10),
            _buildDrawerTile(Icons.event_note, 'Calendar', ViewId.calendar),
            _buildDrawerTile(Icons.settings, 'Settings', isStaff ? ViewId.personalInfo : ViewId.adminSettings),
          ],
        ),
      ),
      body: ResponsiveViewportFrame(
        fillHeight: true,
        child: IndexedStack(
          index: currentIndex == -1 ? 0 : currentIndex,
          children: _activeViewCache
              .map((state) => Container(
                    key: ValueKey(state),
                    child: ViewRegistry.getViewFromState(state, ref, widget.role),
                  ))
              .toList(),
        ),
      ),
      bottomNavigationBar: widget.role == 'admin' 
        ? BottomNavigationBar(
            currentIndex: navState.currentViewState.viewId == ViewId.dashboard ? 0 : 1,
            onTap: (i) {
              if (i == 0) {
                notifier.navigateTo(ViewId.dashboard, clearHistory: true);
              } else {
                notifier.navigateTo(ViewId.adminSettings);
              }
            },
            items: const [
              BottomNavigationBarItem(icon: Icon(Icons.dashboard), label: 'Home'),
              BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'Admin'),
            ],
          )
        : null,
    );

    return SafeResponsiveWrapper(
      desktop: shell,
      // For now, tablet and mobile will share the desktop view until Step 5
      tablet: shell,
      mobile: shell,
    );
  }

  Widget _buildDrawerTile(IconData icon, String title, ViewId viewId) {
    return ListTile(
      dense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      horizontalTitleGap: 8,
      minLeadingWidth: 20,
      visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
      leading: Icon(icon, color: Colors.white70, size: 20),
      title: Text(
        title,
        style: GoogleFonts.outfit(color: Colors.white),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () {
        Navigator.pop(context); // Close drawer
        ref.read(appNavigationProvider.notifier).navigateTo(viewId, clearHistory: viewId == ViewId.dashboard);
      },
    );
  }
}
