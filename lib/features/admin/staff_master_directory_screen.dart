import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/navigation/app_navigation_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import './teacher_management_screen.dart';
import './shift_management_screen.dart';
import './admin_emergency_override_screen.dart';
import './leave_master_dashboard_screen.dart';
import './performance_review_screen.dart';
import './staff_activity_history_screen.dart';
import './admin_resignation_management_screen.dart';

class StaffMasterDirectoryScreen extends ConsumerStatefulWidget {
  const StaffMasterDirectoryScreen({super.key});

  @override
  ConsumerState<StaffMasterDirectoryScreen> createState() => _StaffMasterDirectoryScreenState();
}

class _StaffMasterDirectoryScreenState extends ConsumerState<StaffMasterDirectoryScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 7, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        // Integrated Back Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.05))),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => ref.read(appNavigationProvider.notifier).goBack(),
              ),
              const SizedBox(width: 8),
              Text(
                'Staff Intelligence Hub', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
        ),
        Container(
          color: Colors.transparent,
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
            unselectedLabelStyle: GoogleFonts.outfit(fontWeight: FontWeight.w500, fontSize: 13),
            indicatorColor: primaryColor,
            indicatorWeight: 3,
            dividerColor: Colors.transparent,
            tabs: const [
              Tab(text: 'Staff Records', icon: Icon(Icons.people_alt_rounded, size: 20)),
              Tab(text: 'Performance', icon: Icon(Icons.assessment_rounded, size: 20)),
              Tab(text: 'Shift Management', icon: Icon(Icons.timer_rounded, size: 20)),
              Tab(text: 'Governance', icon: Icon(Icons.gavel_rounded, size: 20)),
              Tab(text: 'Leave Console', icon: Icon(Icons.admin_panel_settings_rounded, size: 20)),
              Tab(text: 'Resignations', icon: Icon(Icons.exit_to_app_rounded, size: 20)),
              Tab(text: 'Activity Log', icon: Icon(Icons.manage_search_rounded, size: 20)),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: const [
              TeacherManagementScreen(showAppBar: false),
              PerformanceReviewScreen(showAppBar: false),
              ShiftManagementScreen(showAppBar: false),
              AdminEmergencyOverrideScreen(showAppBar: false),
              LeaveMasterDashboardScreen(showAppBar: false),
              AdminResignationManagementScreen(showAppBar: false),
              StaffActivityHistoryScreen(showAppBar: false),
            ],
          ),
        ),
      ],
    );
  }
}
