// ignore_for_file: non_constant_identifier_names, unawaited_futures

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:flutter/services.dart';
import 'package:csv/csv.dart';
import '../../data/services/export_service.dart';
import '../../core/utils/responsive_util.dart';

enum _ExportScope { selectedStaff, allStaff }

class AttendancePerformanceReport extends StatefulWidget {
  final bool showAppBar;
  const AttendancePerformanceReport({super.key, this.showAppBar = true});

  @override
  State<AttendancePerformanceReport> createState() => _AttendancePerformanceReportState();
}

class _AttendancePerformanceReportState extends State<AttendancePerformanceReport> {
  final _supabase = Supabase.instance.client;
  String? _selectedTeacherId;
  DateTimeRange? _dateRange;
  
  List<Map<String, dynamic>> _teachers = [];
  Map<String, double> _metrics = {'percentage': 0, 'late': 0, 'leave': 0, 'absent': 0, 'approved_paid': 0};
  Map<String, String> _paidLeaves = {}; // leave_type -> salary_deduction_rule
  List<FlSpot> _trendSpots = [];
  List<Map<String, dynamic>> _attendanceRecords = [];
  bool _isLoading = false;
  _ExportScope _exportScope = _ExportScope.selectedStaff;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    await _loadTeachers();
    await _loadPolicies();
  }

  Future<void> _loadPolicies() async {
    try {
      final policies = await _supabase.from('leave_policy_configuration').select('leave_type, salary_deduction_rule');
      setState(() {
        _paidLeaves = {
          for (var p in policies) 
            p['leave_type'] as String: p['salary_deduction_rule'] as String
        };
      });
    } catch (e) {
      debugPrint('Error loading policies: $e');
    }
  }

  Future<void> _loadTeachers() async {
    final data = await _supabase.from('profiles').select('id, full_name, employee_id').neq('role', 'admin').order('full_name');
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
          .lte('date', endSearch.toIso8601String().split('T')[0])
          .order('date', ascending: false);
      final records = List<Map<String, dynamic>>.from(attendance);
      final metrics = _buildMetrics(records);
      final spots = _buildTrendSpots(records, now);

      setState(() {
        _metrics = metrics;
        _trendSpots = spots;
        _attendanceRecords = records;
      });
    } catch (e) {
      debugPrint('Error calculating metrics: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Map<String, double> _buildMetrics(List<Map<String, dynamic>> attendance) {
    double present = 0;
    double late = 0;
    double halfDay = 0;
    double absent = 0;
    double approvedPaid = 0;

    for (final a in attendance) {
      final status = a['status'];
      final leaveType = a['leave_type'];
      final isPaid = leaveType != null && _paidLeaves[leaveType] == 'paid';

      if (status == 'present') {
        present++;
      } else if (status == 'late') {
        present++;
        late++;
      } else if (status == 'half_day') {
        halfDay++;
      } else if (status == 'absent') {
        if (isPaid) {
          present++;
          approvedPaid++;
        } else {
          absent++;
        }
      }
    }

    final totalPossible = attendance.length.toDouble();
    final score = totalPossible > 0 ? ((present + (halfDay * 0.5)) / totalPossible) * 100 : 0.0;

    return {
      'percentage': score,
      'late': late,
      'leave': halfDay,
      'absent': absent,
      'approved_paid': approvedPaid,
    };
  }

  List<FlSpot> _buildTrendSpots(List<Map<String, dynamic>> attendance, DateTime referenceDate) {
    final spots = <FlSpot>[];
    for (int i = 5; i >= 0; i--) {
      final monthDate = DateTime(referenceDate.year, referenceDate.month - i, 1);
      final monthStr = DateFormat('yyyy-MM').format(monthDate);
      final count = attendance.where((a) => (a['date'] as String).startsWith(monthStr) && a['status'] == 'absent').length;
      spots.add(FlSpot((5 - i).toDouble(), count.toDouble()));
    }
    return spots;
  }

  String _behaviorLabel(double score) => score > 85 ? 'Excellent' : 'Average';

  String _reportPeriodLabel() {
    if (_dateRange == null) return 'All Time';
    return '${DateFormat('yyyy-MM-dd').format(_dateRange!.start)} to ${DateFormat('yyyy-MM-dd').format(_dateRange!.end)}';
  }

  String _formatExportTime(dynamic value) {
    if (value == null) return '-';
    try {
      return DateFormat('HH:mm').format(DateTime.parse(value.toString()).toLocal());
    } catch (_) {
      return value.toString();
    }
  }

  String _formatExportHours(dynamic value) {
    if (value == null) return '0.0';
    if (value is num) return value.toStringAsFixed(1);
    return value.toString();
  }

  Future<List<Map<String, dynamic>>> _fetchAttendanceForUsers(List<String> userIds) async {
    if (userIds.isEmpty) return const [];

    final now = DateTime.now();
    final startSearch = _dateRange?.start ?? DateTime(now.year, 1, 1);
    final endSearch = _dateRange?.end ?? now;

    final data = await _supabase
        .from('attendance')
        .select('user_id, date, status, check_in, check_out, worked_hours, leave_type, remarks')
        .inFilter('user_id', userIds)
        .gte('date', startSearch.toIso8601String().split('T')[0])
        .lte('date', endSearch.toIso8601String().split('T')[0])
        .order('date', ascending: false);

    return List<Map<String, dynamic>>.from(data);
  }

  Future<Map<String, dynamic>> _buildAllStaffExportData() async {
    final teachers = _teachers.isNotEmpty
        ? List<Map<String, dynamic>>.from(_teachers)
        : List<Map<String, dynamic>>.from(
            await _supabase.from('profiles').select('id, full_name, employee_id').neq('role', 'admin').order('full_name'),
          );

    final teacherIds = teachers.map((t) => t['id'] as String).toList();
    final attendance = await _fetchAttendanceForUsers(teacherIds);
    final recordsByUser = <String, List<Map<String, dynamic>>>{};
    for (final record in attendance) {
      final userId = record['user_id']?.toString();
      if (userId == null || userId.isEmpty) continue;
      recordsByUser.putIfAbsent(userId, () => []).add(record);
    }

    final summaryRows = <Map<String, dynamic>>[];
    for (final teacher in teachers) {
      final teacherId = teacher['id']?.toString() ?? '';
      final List<Map<String, dynamic>> records =
          recordsByUser[teacherId] ?? const <Map<String, dynamic>>[];
      final metrics = _buildMetrics(records);
      summaryRows.add({
        'full_name': teacher['full_name'] ?? '-',
        'employee_id': teacher['employee_id'] ?? '-',
        'metrics': metrics,
      });
    }

    final teacherById = <String, Map<String, dynamic>>{
      for (final teacher in teachers) (teacher['id'] as String): teacher,
    };
    final detailedRows = attendance.map((record) {
      final teacher = teacherById[record['user_id']] ?? const {};
      return {
        'full_name': teacher['full_name'] ?? '-',
        'employee_id': teacher['employee_id'] ?? '-',
        ...record,
      };
    }).toList();

    return {
      'teachers': teachers,
      'summaryRows': summaryRows,
      'detailedRows': detailedRows,
    };
  }

  Future<void> _exportToCSV() async {
    if (_selectedTeacherId == null || _attendanceRecords.isEmpty) return;
    
    final teacher = _teachers.firstWhere((t) => t['id'] == _selectedTeacherId);
    final List<List<dynamic>> rows = [
      ['Attendance Performance Report - Shiksha Niketan'],
      ['Teacher', teacher['full_name'], 'Staff ID', teacher['employee_id']],
      ['Report Period', _dateRange == null ? 'All Time' : '${DateFormat('yyyy-MM-dd').format(_dateRange!.start)} to ${DateFormat('yyyy-MM-dd').format(_dateRange!.end)}'],
      ['Generated On', DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())],
      [],
      ['SUMMARY METRICS'],
      ['Attendance Rank (Percentage)', '${_metrics['percentage']!.toStringAsFixed(1)}%'],
      ['Late Entries', _metrics['late']!.toInt()],
      ['Half Days', _metrics['leave']!.toInt()],
      ['Total Absences (Unpaid)', _metrics['absent']!.toInt()],
      ['Approved Leaves (Paid)', _metrics['approved_paid']!.toInt()],
      ['Behavior Assessment', _behaviorLabel(_metrics['percentage']!)],
      ['Absenteeism Trend (Last 6 Months)', _trendSpots.reversed.map((s) => s.y.toInt()).join(' -> ')],
      [],
      ['DETAILED ATTENDANCE LOG'],
      ['Date', 'Status', 'In Time', 'Out Time', 'Hrs', 'Remarks'],
    ];

    for (var record in _attendanceRecords) {
      rows.add([
        record['date'],
        (record['status'] as String).toUpperCase(),
        _formatExportTime(record['check_in']),
        _formatExportTime(record['check_out']),
        _formatExportHours(record['worked_hours']),
        record['remarks'] ?? '-',
      ]);
    }

    String csvData = const ListToCsvConverter().convert(rows);
    await ExportService().downloadFile(
      filename: "Attendance_Report_${teacher['employee_id']}_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv",
      bytes: Uint8List.fromList(csvData.codeUnits),
      extension: 'csv',
    );
  }

  Future<void> _exportToPDF() async {
    if (_selectedTeacherId == null || _attendanceRecords.isEmpty) return;
    
    final teacher = _teachers.firstWhere((t) => t['id'] == _selectedTeacherId);
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Attendance Performance Report', style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold)),
                  pw.Text('Shiksha Niketan', style: pw.TextStyle(fontSize: 14, color: PdfColors.grey700)),
                ],
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Staff Member: ${teacher['full_name']}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    pw.Text('Employee ID: ${teacher['employee_id']}'),
                    pw.Text('Period: ${_reportPeriodLabel()}'),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('Attendance Rank', style: pw.TextStyle(color: PdfColors.orange, fontWeight: pw.FontWeight.bold)),
                    pw.Text('${_metrics['percentage']!.toStringAsFixed(1)}%', style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: PdfColors.orange)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 30),
            pw.Text('SUMMARY METRICS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14)),
            pw.Divider(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                _pdfMetricItem('Late Entries', _metrics['late']!.toInt().toString()),
                _pdfMetricItem('Half Days', _metrics['leave']!.toInt().toString()),
                _pdfMetricItem('Total Absences', _metrics['absent']!.toInt().toString()),
                _pdfMetricItem('Behavior', _behaviorLabel(_metrics['percentage']!)),
              ],
            ),
            pw.SizedBox(height: 30),
            pw.Text('ABSENTEEISM TREND (LAST 6 MONTHS)', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14)),
            pw.Divider(),
            pw.Text('Monthly Absences (Current to 6 Months Ago): ${_trendSpots.reversed.map((s) => s.y.toInt()).join(' -> ')}'),
            pw.SizedBox(height: 30),
            pw.Text('DETAILED ATTENDANCE LOG', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 14)),
            pw.Divider(),
            pw.TableHelper.fromTextArray(
              context: context,
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.brown),
              cellAlignment: pw.Alignment.centerLeft,
              headerAlignment: pw.Alignment.centerLeft,
              data: <List<String>>[
                <String>['Date', 'Status', 'In Time', 'Out Time', 'Hrs'],
                ..._attendanceRecords.map((r) {
                  return [
                    r['date'],
                    (r['status'] as String).toUpperCase(),
                    _formatExportTime(r['check_in']),
                    _formatExportTime(r['check_out']),
                    _formatExportHours(r['worked_hours']),
                  ];
                }),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.Footer(
              padding: const pw.EdgeInsets.only(top: 20),
              trailing: pw.Text('Generated by Shiksha Niketan ERP on ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
            ),
          ];
        },
      ),
    );

    final pdfBytes = await pdf.save();
    await ExportService().downloadFile(
      filename: "Attendance_Report_${teacher['employee_id']}_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf",
      bytes: pdfBytes,
      extension: 'pdf',
    );
  }

  Future<void> _exportAllToCSV() async {
    final payload = await _buildAllStaffExportData();
    final summaryRows = List<Map<String, dynamic>>.from(payload['summaryRows'] as List);
    final detailedRows = List<Map<String, dynamic>>.from(payload['detailedRows'] as List);

    final rows = <List<dynamic>>[
      ['Attendance Performance Report - Shiksha Niketan'],
      ['Scope', 'All Staff', 'Report Period', _reportPeriodLabel()],
      ['Generated On', DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())],
      [],
      ['STAFF SUMMARY'],
      ['Staff Member', 'Employee ID', 'Attendance %', 'Late Entries', 'Half Days', 'Approved Leaves (Paid)', 'Absences', 'Behavior'],
    ];

    for (final row in summaryRows) {
      final metrics = Map<String, double>.from(row['metrics'] as Map);
      rows.add([
        row['full_name'],
        row['employee_id'],
        '${metrics['percentage']!.toStringAsFixed(1)}%',
        metrics['late']!.toInt(),
        metrics['leave']!.toInt(),
        metrics['approved_paid']!.toInt(),
        metrics['absent']!.toInt(),
        _behaviorLabel(metrics['percentage']!),
      ]);
    }

    rows.addAll([
      [],
      ['DETAILED ATTENDANCE LOG'],
      ['Staff Member', 'Employee ID', 'Date', 'Status', 'In Time', 'Out Time', 'Hrs', 'Remarks'],
    ]);

    for (final row in detailedRows) {
      rows.add([
        row['full_name'],
        row['employee_id'],
        row['date'],
        (row['status'] as String?)?.toUpperCase() ?? '-',
        _formatExportTime(row['check_in']),
        _formatExportTime(row['check_out']),
        _formatExportHours(row['worked_hours']),
        row['remarks'] ?? '-',
      ]);
    }

    final csvData = const ListToCsvConverter().convert(rows);
    await ExportService().downloadFile(
      filename: 'Attendance_Report_All_Staff_${DateFormat('yyyyMMdd').format(DateTime.now())}.csv',
      bytes: Uint8List.fromList(csvData.codeUnits),
      extension: 'csv',
    );
  }

  Future<void> _exportAllToPDF() async {
    final payload = await _buildAllStaffExportData();
    final summaryRows = List<Map<String, dynamic>>.from(payload['summaryRows'] as List);
    final detailedRows = List<Map<String, dynamic>>.from(payload['detailedRows'] as List);
    final pdf = pw.Document();

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape,
        margin: const pw.EdgeInsets.all(24),
        build: (pw.Context context) {
          return [
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Attendance Performance Report - All Staff',
                      style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
                  pw.Text('Shiksha Niketan', style: pw.TextStyle(fontSize: 13, color: PdfColors.grey700)),
                ],
              ),
            ),
            pw.Text('Period: ${_reportPeriodLabel()}'),
            pw.Text('Generated On: ${DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now())}'),
            pw.SizedBox(height: 18),
            pw.Text('STAFF SUMMARY', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
            pw.Divider(),
            pw.TableHelper.fromTextArray(
              context: context,
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.brown),
              cellAlignment: pw.Alignment.centerLeft,
              headerAlignment: pw.Alignment.centerLeft,
              data: <List<String>>[
                <String>['Staff Member', 'Employee ID', 'Attendance %', 'Late', 'Half Days', 'Approved Paid', 'Absences', 'Behavior'],
                ...summaryRows.map((row) {
                  final metrics = Map<String, double>.from(row['metrics'] as Map);
                  return [
                    row['full_name']?.toString() ?? '-',
                    row['employee_id']?.toString() ?? '-',
                    '${metrics['percentage']!.toStringAsFixed(1)}%',
                    metrics['late']!.toInt().toString(),
                    metrics['leave']!.toInt().toString(),
                    metrics['approved_paid']!.toInt().toString(),
                    metrics['absent']!.toInt().toString(),
                    _behaviorLabel(metrics['percentage']!),
                  ];
                }),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.Text('DETAILED ATTENDANCE LOG', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 13)),
            pw.Divider(),
            pw.TableHelper.fromTextArray(
              context: context,
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.brown),
              cellAlignment: pw.Alignment.centerLeft,
              headerAlignment: pw.Alignment.centerLeft,
              data: <List<String>>[
                <String>['Staff Member', 'Employee ID', 'Date', 'Status', 'In Time', 'Out Time', 'Hrs', 'Remarks'],
                ...detailedRows.map((row) => [
                      row['full_name']?.toString() ?? '-',
                      row['employee_id']?.toString() ?? '-',
                      row['date']?.toString() ?? '-',
                      (row['status'] as String?)?.toUpperCase() ?? '-',
                      _formatExportTime(row['check_in']),
                      _formatExportTime(row['check_out']),
                      _formatExportHours(row['worked_hours']),
                      row['remarks']?.toString() ?? '-',
                    ]),
              ],
            ),
          ];
        },
      ),
    );

    final pdfBytes = await pdf.save();
    await ExportService().downloadFile(
      filename: 'Attendance_Report_All_Staff_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf',
      bytes: pdfBytes,
      extension: 'pdf',
    );
  }

  pw.Widget _pdfMetricItem(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey)),
        pw.Text(value, style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        _buildFilters(primaryColor),
        Expanded(
          child: _isLoading 
            ? const Center(child: CircularProgressIndicator())
            : _selectedTeacherId == null 
              ? _buildEmptyState(primaryColor) 
              : _buildReport(primaryColor),
        ),
      ],
    );
  }

  Widget _buildFilters(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
        ),
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
        ),
      ),
      child: Column(
        children: [
          DropdownButtonFormField<String>(
            initialValue: _selectedTeacherId,
            hint: Text('Select Teacher', style: GoogleFonts.outfit(color: Colors.white70)),
            dropdownColor: const Color(0xFF2A1B16),
            style: GoogleFonts.outfit(color: Colors.white, fontSize: 16),
            iconEnabledColor: const Color(0xFFF2C94C),
            items: _teachers.map((t) => DropdownMenuItem(value: t['id'] as String, child: Text(t['full_name'] ?? '-'))).toList(),
            onChanged: (v) {
              setState(() => _selectedTeacherId = v);
              _calculateMetrics();
            },
            decoration: InputDecoration(
              filled: true,
              fillColor: Colors.black.withValues(alpha: 0.3),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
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
                  style: OutlinedButton.styleFrom(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
                ),
              ),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildEmptyState(Color primaryColor) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          SizedBox(
            height: 260,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.assessment_outlined, size: 64, color: Colors.grey.shade300),
                  const SizedBox(height: 16),
                  Text('Select a staff member to view deep insights', style: GoogleFonts.outfit(color: Colors.grey)),
                  const SizedBox(height: 8),
                  Text(
                    'You can still export an all-staff report from below.',
                    style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13),
                  ),
                ],
              ),
            ),
          ),
          _buildExportSection(primaryColor),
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
          _buildExportSection(primaryColor),
        ],
      ),
    );
  }

  Widget _buildExportSection(Color primaryColor) {
    final canExportSelected = _selectedTeacherId != null && _attendanceRecords.isNotEmpty;
    final canExportAll = _teachers.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Export Scope',
          style: GoogleFonts.outfit(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            ChoiceChip(
              label: Text('Selected Staff', style: GoogleFonts.outfit()),
              selected: _exportScope == _ExportScope.selectedStaff,
              onSelected: (_) => setState(() => _exportScope = _ExportScope.selectedStaff),
              selectedColor: primaryColor.withValues(alpha: 0.2),
              labelStyle: GoogleFonts.outfit(
                color: _exportScope == _ExportScope.selectedStaff ? primaryColor : Colors.white70,
                fontWeight: FontWeight.w600,
              ),
              backgroundColor: Colors.white.withValues(alpha: 0.04),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
            ChoiceChip(
              label: Text('All Staff', style: GoogleFonts.outfit()),
              selected: _exportScope == _ExportScope.allStaff,
              onSelected: (_) => setState(() => _exportScope = _ExportScope.allStaff),
              selectedColor: primaryColor.withValues(alpha: 0.2),
              labelStyle: GoogleFonts.outfit(
                color: _exportScope == _ExportScope.allStaff ? primaryColor : Colors.white70,
                fontWeight: FontWeight.w600,
              ),
              backgroundColor: Colors.white.withValues(alpha: 0.04),
              side: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_exportScope == _ExportScope.selectedStaff && !canExportSelected)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'Select a staff member with attendance data to use selected-staff export.',
              style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12),
            ),
          ),
        if (_exportScope == _ExportScope.allStaff && !canExportAll)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'No staff records are available to export yet.',
              style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12),
            ),
          ),
        _buildExportButtons(
          canExportSelected: canExportSelected,
          canExportAll: canExportAll,
        ),
      ],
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
            color: Colors.white.withValues(alpha: 0.5),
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
                  belowBarData: BarAreaData(show: true, color: primaryColor.withValues(alpha: 0.1)),
                )
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDetailsGrid() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = ResponsiveUtil.adaptiveGridCount(
          constraints.maxWidth,
          minTileWidth: 220,
          minCount: 1,
          maxCount: 5,
        );
        final childAspectRatio = ResponsiveUtil.adaptiveCardAspectRatio(
          constraints.maxWidth,
          crossAxisCount: crossAxisCount,
          minHeight: crossAxisCount == 1 ? 90 : 100,
          maxRatio: 3.4,
        );

        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 16,
          crossAxisSpacing: 16,
          childAspectRatio: childAspectRatio,
          children: [
            _DetailItem('Late Entries', '${_metrics['late']!.toInt()}', Colors.orange),
            _DetailItem('Half Days', '${_metrics['leave']!.toInt()}', Colors.blue),
            _DetailItem('Approve CL/Paid', '${_metrics['approved_paid']!.toInt()}', Colors.teal),
            _DetailItem('Total Absences', '${_metrics['absent']!.toInt()}', Colors.red),
            _DetailItem('Behavior', _metrics['percentage']! > 85 ? 'Excellent' : 'Average', Colors.green),
          ],
        );
      },
    );
  }

  Widget _DetailItem(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.outfit(
                fontSize: 14,
                color: Colors.grey,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Align(
              alignment: Alignment.centerRight,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  maxLines: 1,
                  style: GoogleFonts.outfit(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: color,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExportButtons({
    required bool canExportSelected,
    required bool canExportAll,
  }) {
    final exportingSelected = _exportScope == _ExportScope.selectedStaff;
    final enableExport = exportingSelected ? canExportSelected : canExportAll;

    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: enableExport
                ? () => exportingSelected ? _exportToPDF() : _exportAllToPDF()
                : null,
            icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
            label: Text(
              exportingSelected ? 'Export PDF' : 'Export All PDF',
              style: const TextStyle(color: Colors.white),
            ),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: enableExport
                ? () => exportingSelected ? _exportToCSV() : _exportAllToCSV()
                : null,
            icon: const Icon(Icons.table_view_rounded, color: Colors.white),
            label: Text(
              exportingSelected ? 'Export Excel' : 'Export All Excel',
              style: const TextStyle(color: Colors.white),
            ),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.green, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
          ),
        ),
      ],
    );
  }
}
