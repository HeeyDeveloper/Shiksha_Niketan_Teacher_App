import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'real_time_attendance_board.dart';
import 'admin_attendance_reports_screen.dart';
import 'admin_attendance_correction_review_screen.dart';
import 'attendance_performance_report_screen.dart';

class AttendanceIntelligenceCenterScreen extends StatefulWidget {
  const AttendanceIntelligenceCenterScreen({super.key});

  @override
  State<AttendanceIntelligenceCenterScreen> createState() => _AttendanceIntelligenceCenterScreenState();
}

class _AttendanceIntelligenceCenterScreenState extends State<AttendanceIntelligenceCenterScreen> with SingleTickerProviderStateMixin {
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
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF2A120D),
            Color(0xFF1A0F0B),
          ],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          surfaceTintColor: Colors.transparent,
          title: Text(
            'Attendance Intelligence',
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.orangeAccent),
          ),
          iconTheme: const IconThemeData(color: Colors.orangeAccent),
          bottom: TabBar(
            controller: _tabController,
            isScrollable: true,
            indicatorColor: Colors.orangeAccent,
            labelColor: Colors.orangeAccent,
            unselectedLabelColor: Colors.white38,
            labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
            unselectedLabelStyle: GoogleFonts.outfit(fontWeight: FontWeight.w500, fontSize: 13),
            tabs: const [
              Tab(text: 'Live Board', icon: Icon(Icons.live_tv_rounded, size: 20)),
              Tab(text: 'Attendance Logs', icon: Icon(Icons.history_rounded, size: 20)),
              Tab(text: 'Corrections', icon: Icon(Icons.edit_calendar_rounded, size: 20)),
              Tab(text: 'Perf Reports', icon: Icon(Icons.analytics_rounded, size: 20)),
            ],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: const [
            RealTimeAttendanceBoard(showAppBar: false),
            AdminAttendanceReportsScreen(showAppBar: false),
            AdminAttendanceCorrectionReviewScreen(showAppBar: false),
            AttendancePerformanceReport(showAppBar: false),
          ],
        ),
      ),
    );
  }
}
