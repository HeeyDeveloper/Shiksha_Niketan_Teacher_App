import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../salary/salary_summary_screen.dart';
import '../salary/salary_advances_screen.dart';
import '../admin/penalty_appeals_screen.dart';
import '../salary/salary_slip_form_screen.dart';

class StaffFinancesMasterScreen extends StatefulWidget {
  final int initialIndex;
  final bool showAppBar;
  const StaffFinancesMasterScreen({super.key, this.initialIndex = 0, this.showAppBar = true});

  @override
  State<StaffFinancesMasterScreen> createState() => _StaffFinancesMasterScreenState();
}

class _StaffFinancesMasterScreenState extends State<StaffFinancesMasterScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      initialIndex: widget.initialIndex,
      child: Scaffold(
        backgroundColor: const Color(0xFF1A0F0B),
        appBar: widget.showAppBar ? AppBar(
          title: Text(
            'Staff Finances',
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
          ),
          bottom: TabBar(
            isScrollable: true,
            indicatorColor: const Color(0xFFF2A23A),
            labelColor: const Color(0xFFF2A23A),
            unselectedLabelColor: Colors.white38,
            labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
            unselectedLabelStyle: GoogleFonts.outfit(fontSize: 13),
            tabs: const [
              Tab(text: 'PAYROLL PROCESSING', icon: Icon(Icons.payments_rounded, size: 20)),
              Tab(text: 'SALARY ADVANCES', icon: Icon(Icons.request_page_rounded, size: 20)),
              Tab(text: 'APPEALS & PENALTIES', icon: Icon(Icons.gavel_rounded, size: 20)),
              Tab(text: 'SALARY SLIPS (GEN)', icon: Icon(Icons.summarize_rounded, size: 20)),
            ],
          ),
        ) : null,
        body: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.topCenter,
              radius: 1.5,
              colors: [Color(0xFF2A120D), Color(0xFF1A0F0B)],
            ),
          ),
          child: const TabBarView(
            children: [
              SalarySummaryScreen(showAppBar: false),
              SalaryAdvancesScreen(isAdmin: true, showAppBar: false),
              PenaltyAppealsScreen(showAppBar: false),
              SalarySlipFormScreen(showAppBar: false),
            ],
          ),
        ),
      ),
    );
  }
}
