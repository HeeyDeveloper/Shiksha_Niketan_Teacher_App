import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../student/student_list_screen.dart';
import '../admin/parent_management_screen.dart';
import '../student/student_promotion_screen.dart';

import '../fee/fee_management_screen.dart';

class StudentMasterDashboardScreen extends StatefulWidget {
  const StudentMasterDashboardScreen({super.key});

  @override
  State<StudentMasterDashboardScreen> createState() => _StudentMasterDashboardScreenState();
}

class _StudentMasterDashboardScreenState extends State<StudentMasterDashboardScreen> with SingleTickerProviderStateMixin {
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
        title: Text('Students', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold),
          unselectedLabelStyle: GoogleFonts.outfit(fontWeight: FontWeight.normal),
          tabs: const [
            Tab(text: 'Directory', icon: Icon(Icons.groups_rounded)),
            Tab(text: 'Parents', icon: Icon(Icons.family_restroom_rounded)),
            Tab(text: 'Promotions', icon: Icon(Icons.auto_graph_rounded)),
            Tab(text: 'Financials', icon: Icon(Icons.account_balance_wallet_rounded)),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          StudentListScreen(showAppBar: false),
          ParentManagementScreen(showAppBar: false),
          StudentPromotionScreen(showAppBar: false),
          FeeManagementScreen(showAppBar: false),
        ],
      ),
    );
  }
}
