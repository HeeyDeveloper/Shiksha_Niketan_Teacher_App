import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'financial_report_screen.dart';
import '../salary/salary_cost_dashboard.dart';
import '../expense/expense_screen.dart';
import 'audit_log_screen.dart';

class FinanceInsightsCenterMasterScreen extends StatefulWidget {
  const FinanceInsightsCenterMasterScreen({super.key});

  @override
  State<FinanceInsightsCenterMasterScreen> createState() => _FinanceInsightsCenterMasterScreenState();
}

class _FinanceInsightsCenterMasterScreenState extends State<FinanceInsightsCenterMasterScreen> with SingleTickerProviderStateMixin {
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
    return Scaffold(
      backgroundColor: const Color(0xFF0F0F12),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Finance & Insights Center',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          indicatorColor: Colors.orangeAccent,
          labelColor: Colors.orangeAccent,
          unselectedLabelColor: Colors.white38,
          labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
          unselectedLabelStyle: GoogleFonts.outfit(fontSize: 13),
          tabs: const [
            Tab(text: 'FINANCIAL ANALYTICS'),
            Tab(text: 'PAYROLL COST'),
            Tab(text: 'EXPENSES'),
            Tab(text: 'AUDIT LOGS'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          FinancialReportScreen(showAppBar: false),
          SalaryCostDashboard(showAppBar: false),
          ExpenseScreen(showAppBar: false),
          AuditLogScreen(showAppBar: false),
        ],
      ),
    );
  }
}
