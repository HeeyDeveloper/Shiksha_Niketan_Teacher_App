import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import './teacher_management_screen.dart';
import './shift_management_screen.dart';
import './admin_emergency_override_screen.dart';
import './leave_master_dashboard_screen.dart';

class StaffMasterDirectoryScreen extends StatefulWidget {
  const StaffMasterDirectoryScreen({super.key});

  @override
  State<StaffMasterDirectoryScreen> createState() => _StaffMasterDirectoryScreenState();
}

class _StaffMasterDirectoryScreenState extends State<StaffMasterDirectoryScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Staff Intel',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
          unselectedLabelStyle: GoogleFonts.outfit(fontWeight: FontWeight.w500, fontSize: 13),
          indicatorColor: primaryColor,
          indicatorWeight: 3,
          dividerColor: Colors.transparent,
          tabs: const [
            Tab(text: 'Staff Records', icon: Icon(Icons.people_alt_rounded, size: 20)),
            Tab(text: 'Shift Management', icon: Icon(Icons.timer_rounded, size: 20)),
            Tab(text: 'System Overrides', icon: Icon(Icons.gavel_rounded, size: 20)),
            Tab(text: 'Leave Console', icon: Icon(Icons.admin_panel_settings_rounded, size: 20)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          TeacherManagementScreen(showAppBar: false),
          ShiftManagementScreen(showAppBar: false),
          AdminEmergencyOverrideScreen(showAppBar: false),
          LeaveMasterDashboardScreen(showAppBar: false),
        ],
      ),
    );
  }
}
