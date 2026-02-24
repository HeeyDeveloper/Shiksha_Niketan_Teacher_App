import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'dart:io';
import 'package:csv/csv.dart';

class AttendancePerformanceReport extends StatefulWidget {
  const AttendancePerformanceReport({super.key});

  @override
  State<AttendancePerformanceReport> createState() => _AttendancePerformanceReportState();
}

class _AttendancePerformanceReportState extends State<AttendancePerformanceReport> {
  final _supabase = Supabase.instance.client;
  String? _selectedTeacherId;
  String _selectedPeriod = 'All Time'; // 'Month', 'Academic Year', 'Custom'
  DateTimeRange? _dateRange;
  
  List<Map<String, dynamic>> _teachers = [];
  Map<String, double> _metrics = {'percentage': 0, 'late': 0, 'leave': 0, 'absent': 0};
  List<FlSpot> _trendSpots = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadTeachers();
  }

  Future<void> _loadTeachers() async {
    final data = await _supabase.from('profiles').select('id, full_name, employee_id').eq('role', 'teacher').order('full_name');
    setState(() => _teachers = List<Map<String, dynamic>>.from(data));
  }

  Future<void> _calculateMetrics() async {
    if (_selectedTeacherId == null) return;
    setState(() => _isLoading = true);

    try {
      final now = DateTime.now();
      final startSearch = _dateRange?.start ?? DateTime(now.year, 1, 1);
      final endSearch = _dateRange?.end ?? now;

      final attendance = await _supabase.from('attendance')
          .select()
          .eq('user_id', _selectedTeacherId!)
          .gte('date', startSearch.toIso8601String().split('T')[0])
          .lte('date', endSearch.toIso8601String().split('T')[0]);

      double present = 0;
      double late = 0;
      double halfDay = 0;
      double absent = 0;

      for (var a in attendance) {
        final status = a['status'];
        if (status == 'present') present++;
        else if (status == 'late') { present++; late++; }
        else if (status == 'half_day') halfDay++;
        else if (status == 'absent') absent++;
      }

      final totalPossible = attendance.length.toDouble();
      final score = totalPossible > 0 ? ((present + (halfDay * 0.5)) / totalPossible) * 100 : 0.0;

      // Calculate Trend (last 6 months)
      List<FlSpot> spots = [];
      for (int i = 5; i >= 0; i--) {
        final monthDate = DateTime(now.year, now.month - i, 1);
        final monthStr = DateFormat('yyyy-MM').format(monthDate);
        final count = attendance.where((a) => (a['date'] as String).startsWith(monthStr) && a['status'] == 'absent').length;
        spots.add(FlSpot((5 - i).toDouble(), count.toDouble()));
      }

      setState(() {
        _metrics = {
          'percentage': score,
          'late': late,
          'leave': halfDay, // Simplified for now
          'absent': absent,
        };
        _trendSpots = spots;
      });
    } catch (e) {
      debugPrint('Error calculating metrics: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _exportToCSV() async {
    if (_selectedTeacherId == null) return;
    
    final teacher = _teachers.firstWhere((t) => t['id'] == _selectedTeacherId);
    final List<List<dynamic>> rows = [
      ['Performance Report - Shiksha Niketan'],
      ['Teacher', teacher['full_name'], 'ID', teacher['employee_id']],
      ['Generated On', DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())],
      [],
      ['Metric', 'Value'],
      ['Attendance %', '${_metrics['percentage']!.toStringAsFixed(1)}%'],
      ['Late Entries', _metrics['late']!.toInt()],
      ['Half Days', _metrics['leave']!.toInt()],
      ['Total Absences', _metrics['absent']!.toInt()],
    ];

    String csvData = const ListToCsvConverter().convert(rows);
    final directory = await getTemporaryDirectory();
    final path = "${directory.path}/Attendance_Report_${teacher['employee_id']}.csv";
    final file = File(path);
    await file.writeAsString(csvData);

    await Share.shareXFiles([XFile(path)], text: 'Attendance Performance Report: ${teacher['full_name']}');
  }

  Future<void> _exportToPDF() async {
    if (_selectedTeacherId == null) return;
    
    final teacher = _teachers.firstWhere((t) => t['id'] == _selectedTeacherId);
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(level: 0, child: pw.Text('Attendance Performance Report', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold))),
              pw.SizedBox(height: 20),
              pw.Text('Staff: ${teacher['full_name']} (${teacher['employee_id']})'),
              pw.Text('Date: ${DateFormat('yyyy-MM-dd').format(DateTime.now())}'),
              pw.SizedBox(height: 40),
              pw.Table.fromTextArray(
                context: context,
                data: <List<String>>[
                  <String>['Summary Metric', 'Value'],
                  <String>['Attendance Persistence', '${_metrics['percentage']!.toStringAsFixed(1)}%'],
                  <String>['Late Arrivals', '${_metrics['late']!.toInt()}'],
                  <String>['Half-Day Instances', '${_metrics['leave']!.toInt()}'],
                  <String>['Total Outages (Absent)', '${_metrics['absent']!.toInt()}'],
                ],
              ),
              pw.SizedBox(height: 40),
              pw.Text('Report generated by Shiksha Niketan Staff Management System.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey)),
            ],
          );
        },
      ),
    );

    final directory = await getTemporaryDirectory();
    final path = "${directory.path}/Attendance_Report_${teacher['employee_id']}.pdf";
    final file = File(path);
    await file.writeAsBytes(await pdf.save());

    await Share.shareXFiles([XFile(path)], text: 'Attendance Performance Report: ${teacher['full_name']}');
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Performance Analytics', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          _buildFilters(primaryColor),
          Expanded(
            child: _isLoading 
              ? const Center(child: CircularProgressIndicator())
              : _selectedTeacherId == null 
                ? _buildEmptyState() 
                : _buildReport(primaryColor),
          ),
        ],
      ),
    );
  }

  Widget _buildFilters(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(20),
      color: primaryColor.withOpacity(0.05),
      child: Column(
        children: [
          DropdownButtonFormField<String>(
            value: _selectedTeacherId,
            hint: const Text('Select Teacher'),
            items: _teachers.map((t) => DropdownMenuItem(value: t['id'] as String, child: Text(t['full_name'] ?? '-'))).toList(),
            onChanged: (v) {
              setState(() => _selectedTeacherId = v);
              _calculateMetrics();
            },
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDateRangePicker(context: context, firstDate: DateTime(2023), lastDate: DateTime.now());
                    if (picked != null) {
                      setState(() => _dateRange = picked);
                      _calculateMetrics();
                    }
                  },
                  icon: const Icon(Icons.date_range_rounded, size: 18),
                  label: Text(_dateRange == null ? 'Set Date Range' : '${DateFormat('MMM dd').format(_dateRange!.start)} - ${DateFormat('MMM dd').format(_dateRange!.end)}'),
                  style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                ),
              ),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.assessment_outlined, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text('Select a staff member to view deep insights', style: GoogleFonts.outfit(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildReport(Color primaryColor) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildScoreCard(primaryColor),
          const SizedBox(height: 24),
          _buildTrendSection(primaryColor),
          const SizedBox(height: 24),
          _buildDetailsGrid(),
          const SizedBox(height: 32),
          _buildExportButtons(primaryColor),
        ],
      ),
    );
  }

  Widget _buildScoreCard(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [primaryColor, primaryColor.withBlue(200)]),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Attendance Rank', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12)),
              Text('${_metrics['percentage']!.toStringAsFixed(1)}%', style: GoogleFonts.outfit(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
            ],
          ),
          const Spacer(),
          Icon(
            _metrics['percentage']! > 90 ? Icons.stars_rounded : Icons.trending_up_rounded,
            color: Colors.white.withOpacity(0.5),
            size: 48,
          )
        ],
      ),
    );
  }

  Widget _buildTrendSection(Color primaryColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Absenteeism Trend (Last 6 Months)', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16)),
        const SizedBox(height: 16),
        Container(
          height: 200,
          padding: const EdgeInsets.only(right: 20, top: 20, bottom: 10),
          child: LineChart(
            LineChartData(
              gridData: const FlGridData(show: false),
              titlesData: const FlTitlesData(show: false),
              borderData: FlBorderData(show: false),
              lineBarsData: [
                LineChartBarData(
                  spots: _trendSpots.isEmpty ? [const FlSpot(0, 0)] : _trendSpots,
                  isCurved: true,
                  color: primaryColor,
                  barWidth: 4,
                  dotData: const FlDotData(show: true),
                  belowBarData: BarAreaData(show: true, color: primaryColor.withOpacity(0.1)),
                )
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailsGrid() {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 2,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 2.5,
      children: [
        _DetailItem('Late Entries', '${_metrics['late']!.toInt()}', Colors.orange),
        _DetailItem('Half Days', '${_metrics['leave']!.toInt()}', Colors.blue),
        _DetailItem('Total Absences', '${_metrics['absent']!.toInt()}', Colors.red),
        _DetailItem('Behavior', _metrics['percentage']! > 85 ? 'Excellent' : 'Average', Colors.green),
      ],
    );
  }

  Widget _DetailItem(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.1)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: GoogleFonts.outfit(fontSize: 10, color: Colors.grey)),
          Text(value, style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }

  Widget _buildExportButtons(Color primaryColor) {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: _exportToPDF,
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
            label: const Text('Export PDF', style: TextStyle(color: Colors.white)),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: _exportToCSV,
            icon: const Icon(Icons.table_view_rounded, color: Colors.white),
            label: const Text('Export Excel', style: TextStyle(color: Colors.white)),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          ),
        ),
      ],
    );
  }
}
