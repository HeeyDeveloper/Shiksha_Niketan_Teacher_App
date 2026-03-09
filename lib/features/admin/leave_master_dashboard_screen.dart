import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import './admin_leave_management_screen.dart';
import './admin_leave_balance_management_screen.dart';
import './leave_policy_configuration_screen.dart';
import './widgets/bulk_leave_apply_view.dart';

class LeaveMasterDashboardScreen extends StatefulWidget {
  final bool showAppBar;
  const LeaveMasterDashboardScreen({super.key, this.showAppBar = true});

  @override
  State<LeaveMasterDashboardScreen> createState() => _LeaveMasterDashboardScreenState();
}

class _LeaveMasterDashboardScreenState extends State<LeaveMasterDashboardScreen> with SingleTickerProviderStateMixin {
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
    final bodyContent = Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment.topCenter,
            radius: 1.5,
            colors: [Color(0xFF2A120D), Color(0xFF1A0F0B)],
          ),
        ),
        child: TabBarView(
          controller: _tabController,
          children: const [
            AdminLeaveManagementScreen(showAppBar: false),
            AdminLeaveBalanceManagementScreen(showAppBar: false),
            LeavePolicyConfigurationScreen(showAppBar: false),
            BulkLeaveApplyView(),
          ],
        ),
      );

    if (!widget.showAppBar) {
      return Column(
        children: [
          TabBar(
            controller: _tabController,
            isScrollable: true,
            indicatorColor: const Color(0xFFF2A23A),
            labelColor: const Color(0xFFF2A23A),
            unselectedLabelColor: Colors.white38,
            indicatorWeight: 3,
            labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
            tabs: const [
              Tab(text: 'REQUESTS', icon: Icon(Icons.event_note_rounded, size: 20)),
              Tab(text: 'BALANCES', icon: Icon(Icons.account_balance_wallet_rounded, size: 20)),
              Tab(text: 'POLICIES', icon: Icon(Icons.admin_panel_settings_rounded, size: 20)),
              Tab(text: 'BULK APPLY', icon: Icon(Icons.group_add_rounded, size: 20)),
            ],
          ),
          Expanded(child: bodyContent),
        ],
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF1A0F0B),
      appBar: AppBar(
        title: Text(
          'Leave Request, Policy & Configuration',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: const Color(0xFFF2A23A),
          labelColor: const Color(0xFFF2A23A),
          unselectedLabelColor: Colors.white38,
          indicatorWeight: 3,
          labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(text: 'REQUESTS', icon: Icon(Icons.event_note_rounded, size: 20)),
            Tab(text: 'BALANCES', icon: Icon(Icons.account_balance_wallet_rounded, size: 20)),
            Tab(text: 'POLICIES', icon: Icon(Icons.admin_panel_settings_rounded, size: 20)),
            Tab(text: 'BULK APPLY', icon: Icon(Icons.group_add_rounded, size: 20)),
          ],
        ),
      ),
      body: bodyContent,
    );
  }
}
