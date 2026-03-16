import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../core/navigation/view_registry.dart';
import '../../main.dart';
import '../../data/services/auth_service.dart';
import '../../data/services/access_control_service.dart';

class AppShell extends ConsumerStatefulWidget {
  final String role;
  const AppShell({super.key, required this.role});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  // Map ViewId to its index in the IndexedStack
  final Map<ViewId, int> _viewIndexMap = {};
  final List<Widget> _viewStack = [];

  int _getOrAddViewIndex(ViewId viewId) {
    if (_viewIndexMap.containsKey(viewId)) {
      return _viewIndexMap[viewId]!;
    }
    
    final index = _viewIndexMap.length;
    _viewIndexMap[viewId] = index;
    return index;
  }

  String _getViewTitle(ViewId viewId) {
    final isStaff = widget.role.toLowerCase() != 'admin';
    switch (viewId) {
      case ViewId.dashboard:
        return isStaff ? 'Instructor Portal' : 'Shiksha Niketan';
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
    }
  }

  @override
  Widget build(BuildContext context) {
    final isStaff = widget.role.toLowerCase() != 'admin';
    final acs = AccessControlService();
    final navState = ref.watch(appNavigationProvider);
    final currentIndex = _getOrAddViewIndex(navState.currentView);
    final notifier = ref.read(appNavigationProvider.notifier);

    return Scaffold(
      backgroundColor: const Color(0xFF1A0F0B),
      appBar: AppBar(
        title: Text(
          _getViewTitle(navState.currentView),
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        leading: navState.history.isNotEmpty 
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
            icon: Icon(MyApp.of(context).isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
            onPressed: () => MyApp.of(context).toggleTheme(),
            tooltip: 'Toggle Theme',
          ),
          IconButton(
            icon: const Icon(Icons.logout, color: Colors.white, size: 20),
            onPressed: () async => await AuthService().signOut(),
          ),
        ],
      ),
      drawer: Drawer(
        backgroundColor: const Color(0xFF1A0F0B),
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            DrawerHeader(
              decoration: const BoxDecoration(
                gradient: LinearGradient(colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)]),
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
              ...[
                if (acs.canView(widget.role, 'Attendance IQ'))
                  _buildDrawerTile(Icons.insights, 'Attendance IQ', ViewId.attendanceIntelligence),
                if (acs.canView(widget.role, 'Staff Intel'))
                  _buildDrawerTile(Icons.badge, 'Staff Intel', ViewId.staffIntel),
                if (acs.canView(widget.role, 'Students'))
                  _buildDrawerTile(Icons.school, 'Students', ViewId.students),
              ]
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
      body: IndexedStack(
        index: currentIndex,
        children: _viewIndexMap.keys.map((viewId) => ViewRegistry.getView(viewId, ref, widget.role)).toList(),
      ),
      bottomNavigationBar: widget.role == 'admin' 
        ? BottomNavigationBar(
            currentIndex: navState.currentView == ViewId.dashboard ? 0 : 1,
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
  }

  Widget _buildDrawerTile(IconData icon, String title, ViewId viewId) {
    return ListTile(
      leading: Icon(icon, color: Colors.white70),
      title: Text(title, style: GoogleFonts.outfit(color: Colors.white)),
      onTap: () {
        Navigator.pop(context); // Close drawer
        ref.read(appNavigationProvider.notifier).navigateTo(viewId, clearHistory: viewId == ViewId.dashboard);
      },
    );
  }
}
