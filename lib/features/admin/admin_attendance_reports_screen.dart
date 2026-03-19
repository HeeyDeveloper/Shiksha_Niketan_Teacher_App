import 'dart:async';
// ignore_for_file: unawaited_futures, use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/export_service.dart';
import '../../data/services/access_control_service.dart';
import '../../data/repositories/audit_log_repository.dart';

import '../../data/repositories/attendance_repository.dart';

class AdminAttendanceReportsScreen extends StatefulWidget {
  final bool showAppBar;
  const AdminAttendanceReportsScreen({super.key, this.showAppBar = true});

  @override
  State<AdminAttendanceReportsScreen> createState() => _AdminAttendanceReportsScreenState();
}

class _AdminAttendanceReportsScreenState extends State<AdminAttendanceReportsScreen> {
  final _supabase = Supabase.instance.client;
  final _attendanceRepo = AttendanceRepository();
  final _access = AccessControlService();
  String? _selectedTeacherId;
  DateTime _selectedDate = DateTime.now();
  String _filterType = 'MONTH'; // DAY, MONTH, YEAR
  bool _isExporting = false;
  bool _isLoading = true;
  Timer? _refreshTimer;
  List<Map<String, dynamic>> _attendanceRecords = const [];
  List<Map<String, dynamic>> _teachers = const [];
  final Map<String, String> _teacherNames = {};

  bool get _canEditAttendance => _access.currentUserCanEdit('Attendance IQ');
  bool get _canDeleteAttendance => _access.currentUserCanDelete('Attendance IQ');

  @override
  void initState() {
    super.initState();
    unawaited(_refreshData());
    _startAutoRefresh();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _startAutoRefresh() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!mounted) return;
      unawaited(_refreshData(silent: true));
    });
  }

  void _refreshStream() {
    unawaited(_refreshData());
  }

  Future<void> _refreshData({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() => _isLoading = true);
    }

    try {
      final teachers = await _loadTeachers();
      _teacherNames.clear();
      for (final teacher in teachers) {
        final id = teacher['id']?.toString();
        final name = teacher['full_name']?.toString();
        if (id != null && id.isNotEmpty && name != null && name.isNotEmpty) {
          _teacherNames[id] = name;
        }
      }

      final filteredRecords = await _buildAttendanceRecords(teachers);

      if (!mounted) return;
      setState(() {
        _teachers = teachers;
        _attendanceRecords = filteredRecords;
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Attendance reports refresh error: $e');
      if (mounted && !silent) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<List<Map<String, dynamic>>> _loadTeachers() async {
    final teachersRes = await _supabase
        .from('profiles')
        .select(
          'id, full_name, date_of_joining, created_at, '
          'weekday_shift_id, saturday_shift_id, '
          'holiday_working_shift_id, shift_effective_from',
        )
        .neq('role', 'admin');

    return List<Map<String, dynamic>>.from(teachersRes);
  }

  DateTime _rangeStart() {
    if (_filterType == 'DAY') {
      return DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    }
    if (_filterType == 'MONTH') {
      return DateTime(_selectedDate.year, _selectedDate.month, 1);
    }
    return DateTime(_selectedDate.year, 1, 1);
  }

  DateTime _rangeEnd() {
    if (_filterType == 'DAY') {
      return DateTime(_selectedDate.year, _selectedDate.month, _selectedDate.day);
    }
    if (_filterType == 'MONTH') {
      return DateTime(_selectedDate.year, _selectedDate.month + 1, 0);
    }
    return DateTime(_selectedDate.year, 12, 31);
  }

  Future<List<Map<String, dynamic>>> _buildAttendanceRecords(
    List<Map<String, dynamic>> teachers,
  ) async {
    final relevantTeachers = teachers.where((teacher) {
      final teacherId = teacher['id']?.toString();
      return teacherId != null &&
          teacherId.isNotEmpty &&
          (_selectedTeacherId == null || teacherId == _selectedTeacherId);
    }).toList();

    if (relevantTeachers.isEmpty) {
      return const [];
    }

    final start = _rangeStart();
    final end = _rangeEnd();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final cappedEnd = end.isAfter(today) ? today : end;
    final startStr = DateFormat('yyyy-MM-dd').format(start);
    final endStr = DateFormat('yyyy-MM-dd').format(end);
    final teacherIds = relevantTeachers
        .map((teacher) => teacher['id']?.toString())
        .whereType<String>()
        .toList();

    dynamic attendanceQuery = _supabase
        .from('attendance')
        .select(
          'id, user_id, date, status, check_in, check_out, worked_hours, '
          'leave_type, remarks, is_admin_override, override_reason',
        )
        .gte('date', startStr)
        .lte('date', endStr);
    if (_selectedTeacherId != null) {
      attendanceQuery = attendanceQuery.eq('user_id', _selectedTeacherId!);
    } else {
      attendanceQuery = attendanceQuery.inFilter('user_id', teacherIds);
    }

    final attendanceRes = await attendanceQuery.order('date', ascending: false);
    final attendanceRecords = List<Map<String, dynamic>>.from(attendanceRes);
    final attendanceByKey = <String, Map<String, dynamic>>{
      for (final record in attendanceRecords)
        '${record['user_id']}|${record['date']}': Map<String, dynamic>.from(record),
    };

    dynamic leaveQuery = _supabase
        .from('leave_requests')
        .select('user_id, start_date, end_date, reason, leave_type, is_half_day, half_day_period')
        .eq('status', 'approved')
        .lte('start_date', endStr)
        .gte('end_date', startStr);
    if (_selectedTeacherId != null) {
      leaveQuery = leaveQuery.eq('user_id', _selectedTeacherId!);
    } else {
      leaveQuery = leaveQuery.inFilter('user_id', teacherIds);
    }
    final leaveRes = await leaveQuery;
    final approvedLeaves = List<Map<String, dynamic>>.from(leaveRes);

    final shiftIds = <String>{};
    for (final teacher in relevantTeachers) {
      for (final key in const [
        'assigned_shift_id',
        'weekday_shift_id',
        'saturday_shift_id',
        'holiday_working_shift_id',
      ]) {
        final shiftId = teacher[key]?.toString();
        if (shiftId != null && shiftId.isNotEmpty) {
          shiftIds.add(shiftId);
        }
      }
    }

    final shiftsById = <String, Map<String, dynamic>>{};
    if (shiftIds.isNotEmpty) {
      final shiftsRes = await _supabase
          .from('shifts')
          .select('id, name, start_time, end_time, late_after_time')
          .inFilter('id', shiftIds.toList());
      for (final shift in List<Map<String, dynamic>>.from(shiftsRes)) {
        final shiftId = shift['id']?.toString();
        if (shiftId != null && shiftId.isNotEmpty) {
          shiftsById[shiftId] = shift;
        }
      }
    }

    final calendarRes = await _supabase
        .from('campus_calendar')
        .select('date, day_type')
        .gte('date', startStr)
        .lte('date', endStr);
    final calendarByDate = <String, String>{
      for (final row in List<Map<String, dynamic>>.from(calendarRes))
        row['date'].toString(): row['day_type']?.toString() ?? '',
    };

    final holidayEventRes = await _supabase
        .from('campus_events')
        .select('start_date, end_date')
        .eq('is_holiday', true)
        .lte('start_date', endStr)
        .gte('end_date', startStr);
    final holidayRanges = List<Map<String, dynamic>>.from(holidayEventRes);

    final leaveByKey = <String, Map<String, dynamic>>{};
    for (final leave in approvedLeaves) {
      final userId = leave['user_id']?.toString();
      if (userId == null || userId.isEmpty) continue;

      DateTime current = DateTime.parse(leave['start_date'].toString());
      final leaveEnd = DateTime.parse(leave['end_date'].toString());
      if (current.isBefore(start)) current = start;
      final effectiveEnd = leaveEnd.isAfter(cappedEnd) ? cappedEnd : leaveEnd;

      while (!current.isAfter(effectiveEnd)) {
        final key = '$userId|${DateFormat('yyyy-MM-dd').format(current)}';
        leaveByKey.putIfAbsent(key, () => leave);
        current = current.add(const Duration(days: 1));
      }
    }

    final syntheticRecords = <Map<String, dynamic>>[];
    for (DateTime cursor = start;
        !cursor.isAfter(cappedEnd);
        cursor = cursor.add(const Duration(days: 1))) {
      final dateStr = DateFormat('yyyy-MM-dd').format(cursor);
      if (_isHolidayForDate(cursor, calendarByDate, holidayRanges)) continue;

      for (final teacher in relevantTeachers) {
        final userId = teacher['id']?.toString();
        if (userId == null || userId.isEmpty) continue;
        if (!_wasTeacherActiveOnDate(teacher, cursor)) continue;

        final key = '$userId|$dateStr';
        if (attendanceByKey.containsKey(key)) continue;

        final leave = leaveByKey[key];
        if (leave != null) {
          syntheticRecords.add(_buildSyntheticLeaveRecord(
            userId: userId,
            dateStr: dateStr,
            leave: leave,
          ));
          continue;
        }

        final shift = _resolveShiftForDate(
          teacher: teacher,
          date: cursor,
          shiftsById: shiftsById,
        );
        if (!_hasShiftEnded(shift, cursor, now)) continue;

        syntheticRecords.add({
          'id': null,
          'user_id': userId,
          'date': dateStr,
          'status': 'absent',
          'check_in': null,
          'check_out': null,
          'worked_hours': null,
          'leave_type': null,
          'remarks': 'Auto-computed absent: Shift ended without any attendance mark.',
          'is_admin_override': false,
          'override_reason': null,
          'is_virtual': true,
        });
      }
    }

    final combined = [
      ...attendanceRecords.map((record) => {
            ...record,
            'is_virtual': record['is_virtual'] == true,
          }),
      ...syntheticRecords,
    ];

    combined.sort((a, b) {
      final dateCompare = DateTime.parse(b['date'].toString())
          .compareTo(DateTime.parse(a['date'].toString()));
      if (dateCompare != 0) return dateCompare;

      final nameA = _teacherNames[a['user_id']?.toString()] ?? '';
      final nameB = _teacherNames[b['user_id']?.toString()] ?? '';
      return nameA.compareTo(nameB);
    });

    return combined;
  }

  bool _isHolidayForDate(
    DateTime date,
    Map<String, String> calendarByDate,
    List<Map<String, dynamic>> holidayRanges,
  ) {
    final dateStr = DateFormat('yyyy-MM-dd').format(date);
    final calendarType = calendarByDate[dateStr];
    if (calendarType != null && calendarType.isNotEmpty) {
      return calendarType == 'Holiday';
    }

    for (final event in holidayRanges) {
      final start = DateTime.parse(event['start_date'].toString());
      final end = DateTime.parse(event['end_date'].toString());
      if (!date.isBefore(start) && !date.isAfter(end)) {
        return true;
      }
    }

    return date.weekday == DateTime.sunday;
  }

  bool _wasTeacherActiveOnDate(Map<String, dynamic> teacher, DateTime date) {
    final joinedValue = teacher['date_of_joining']?.toString() ?? teacher['created_at']?.toString();
    if (joinedValue == null || joinedValue.isEmpty) return true;

    final joinedAt = DateTime.tryParse(joinedValue);
    if (joinedAt == null) return true;

    final compareDate = DateTime(date.year, date.month, date.day);
    final compareJoinedAt = DateTime(joinedAt.year, joinedAt.month, joinedAt.day);
    return !compareDate.isBefore(compareJoinedAt);
  }

  Map<String, dynamic>? _resolveShiftForDate({
    required Map<String, dynamic> teacher,
    required DateTime date,
    required Map<String, Map<String, dynamic>> shiftsById,
  }) {
    final weekdayShiftId = teacher['weekday_shift_id']?.toString();
    final assignedShiftId = teacher['assigned_shift_id']?.toString();
    final saturdayShiftId = teacher['saturday_shift_id']?.toString();

    final effectiveFromValue = teacher['shift_effective_from']?.toString();
    if (effectiveFromValue != null && effectiveFromValue.isNotEmpty) {
      final effectiveFrom = DateTime.tryParse(effectiveFromValue);
      if (effectiveFrom != null) {
        final compareDate = DateTime(date.year, date.month, date.day);
        final compareEffective = DateTime(
          effectiveFrom.year,
          effectiveFrom.month,
          effectiveFrom.day,
        );
        if (compareDate.isBefore(compareEffective)) {
          final fallbackShiftId = weekdayShiftId ?? assignedShiftId;
          return fallbackShiftId == null ? null : shiftsById[fallbackShiftId];
        }
      }
    }

    final shiftId = date.weekday == DateTime.saturday
        ? (saturdayShiftId ?? weekdayShiftId ?? assignedShiftId)
        : (weekdayShiftId ?? assignedShiftId);
    if (shiftId == null || shiftId.isEmpty) return null;
    return shiftsById[shiftId];
  }

  bool _hasShiftEnded(
    Map<String, dynamic>? shift,
    DateTime targetDate,
    DateTime now,
  ) {
    if (shift == null) return false;

    final endTimeStr = shift['end_time']?.toString();
    if (endTimeStr == null || endTimeStr.isEmpty) return false;

    final targetDay = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final today = DateTime(now.year, now.month, now.day);
    if (targetDay.isBefore(today)) {
      return true;
    }

    final shiftEnd = _attendanceRepo.parseShiftTime(endTimeStr, targetDate);
    return !now.isBefore(shiftEnd);
  }

  Map<String, dynamic> _buildSyntheticLeaveRecord({
    required String userId,
    required String dateStr,
    required Map<String, dynamic> leave,
  }) {
    final leaveType = leave['leave_type']?.toString();
    final isHalfDay = leave['is_half_day'] == true;
    final halfDayPeriod = leave['half_day_period']?.toString();
    final reason = leave['reason']?.toString().trim();

    String remarks;
    if (isHalfDay) {
      remarks = 'Approved Half-Day Leave (${halfDayPeriod ?? 'partial'} missed)';
    } else {
      remarks = 'Approved Leave';
    }

    if (reason != null && reason.isNotEmpty) {
      remarks = '$remarks: $reason';
    }

    return {
      'id': null,
      'user_id': userId,
      'date': dateStr,
      'status': 'absent',
      'check_in': null,
      'check_out': null,
      'worked_hours': null,
      'leave_type': leaveType,
      'remarks': remarks,
      'is_admin_override': false,
      'override_reason': null,
      'is_virtual': true,
    };
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildFilterSection(),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => _refreshData(),
            child: _isLoading
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: const [
                      SizedBox(
                        height: 320,
                        child: Center(
                          child: CircularProgressIndicator(color: Colors.orangeAccent),
                        ),
                      ),
                    ],
                  )
                : _attendanceRecords.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: [
                          SizedBox(
                            height: 320,
                            child: Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.event_busy_rounded, size: 64, color: Colors.white.withValues(alpha: 0.05)),
                                  const SizedBox(height: 16),
                                  Text('No attendance records found.', style: GoogleFonts.outfit(color: Colors.white24)),
                                ],
                              ),
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        key: ValueKey('attendance_list_${_selectedTeacherId}_${_filterType}_${_selectedDate.toIso8601String()}'),
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.all(20),
                        itemCount: _attendanceRecords.length,
                        itemBuilder: (context, index) {
                          final rec = _attendanceRecords[index];
                          return _buildRecordCard(rec);
                        },
                      ),
          ),
        ),
      ],
    );
  }

  Widget _buildFilterSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        children: [
          // Teacher Selector
          DropdownButtonFormField<String>(
            dropdownColor: const Color(0xFF160D0B),
            initialValue: _selectedTeacherId,
            style: GoogleFonts.outfit(color: Colors.white),
            decoration: _inputDecoration('Select Teacher', Icons.person_outline),
            items: [
              DropdownMenuItem(value: null, child: Text('All Teachers', style: GoogleFonts.outfit())),
              ..._teachers.map((t) => DropdownMenuItem(
                value: t['id'],
                child: Text(t['full_name'] ?? 'Unknown', style: GoogleFonts.outfit()),
              ))
            ],
            onChanged: (v) {
              setState(() {
                _selectedTeacherId = v;
              });
              _refreshStream();
            },
          ),
          const SizedBox(height: 12),
          // Period Type & Selector
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  dropdownColor: const Color(0xFF160D0B),
                  initialValue: _filterType,
                  style: GoogleFonts.outfit(color: Colors.white),
                  decoration: _inputDecoration('Filter By', Icons.filter_list_rounded),
                  items: ['DAY', 'MONTH', 'YEAR'].map((f) => DropdownMenuItem(
                    value: f, 
                    child: Text(f, style: GoogleFonts.outfit())
                  )).toList(),
                  onChanged: (v) {
                    setState(() {
                      _filterType = v!;
                    });
                    _refreshStream();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: InkWell(
                  onTap: _selectPeriod,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      _getFormattedPeriod(),
                      style: GoogleFonts.outfit(color: Colors.orangeAccent, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: _isExporting ? null : _exportData,
            icon: _isExporting 
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
              : const Icon(Icons.description_outlined, size: 18),
            label: Text(_isExporting ? 'EXPORTING...' : 'EXPORT REPORT TO CSV', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.orangeAccent,
              foregroundColor: Colors.black,
              minimumSize: const Size(double.infinity, 45),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration(String label, IconData icon) {
    return InputDecoration(
      labelText: label,
      labelStyle: GoogleFonts.outfit(color: Colors.white38, fontSize: 13),
      prefixIcon: Icon(icon, color: Colors.orangeAccent, size: 20),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.02),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.orangeAccent)),
    );
  }

  Widget _buildRecordCard(Map<String, dynamic> rec) {
    final rawStatus = rec['status']?.toString().toUpperCase() ?? 'PENDING';
    final String? leaveType = rec['leave_type'];
    final String? remarks = rec['remarks'];
    final bool isVirtual = rec['is_virtual'] == true || rec['id'] == null;
    
    String status = rawStatus;
    Color statusColor = status == 'PRESENT' ? Colors.greenAccent : (status == 'HALF_DAY' ? Colors.orangeAccent : Colors.redAccent);

    if (leaveType != null && (status == 'ABSENT' || status == 'HALF_DAY')) {
      bool isFirst = remarks?.contains('first_half') == true;
      bool isSecond = remarks?.contains('second_half') == true;
      String prefix = isFirst ? '1ST HALF ' : (isSecond ? '2ND HALF ' : '');

      if (leaveType == 'casual') {
        status = '${prefix}ON_LEAVE';
        statusColor = Colors.lightBlueAccent;
      } else {
        status = '${prefix}UNPAID APPROVED LEAVE';
        statusColor = Colors.amberAccent;
      }
    }
    final isOverride = rec['is_admin_override'] ?? false;
    final name = _teacherNames[rec['user_id']] ?? 'Loading...';
    final dateStr = rec['date'].toString();
    final checkIn = _formatTime(rec['check_in'], dateStr);
    final checkOut = _formatTime(rec['check_out'], dateStr);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: ExpansionTile(
        iconColor: Colors.orangeAccent,
        collapsedIconColor: Colors.white38,
        leading: CircleAvatar(
          backgroundColor: Colors.orangeAccent.withValues(alpha: 0.1), 
          child: Text(name.isNotEmpty ? name[0] : '?', style: const TextStyle(color: Colors.orangeAccent))
        ),
        title: Text(name, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
        subtitle: Row(
          children: [
            Expanded(
              child: Text('${rec['date']} | $status', 
                style: GoogleFonts.outfit(color: statusColor.withValues(alpha: 0.7), fontSize: 12, fontWeight: FontWeight.w500),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (isOverride) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orangeAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.orangeAccent.withValues(alpha: 0.3)),
                ),
                child: Text('MANUAL OVERRIDE', style: GoogleFonts.outfit(color: Colors.orangeAccent, fontSize: 8, fontWeight: FontWeight.bold)),
              ),
            ],
          ],
        ),
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _infoItem('IN', checkIn),
                    _infoItem('OUT', checkOut),
                    _infoItem('HOURS', _formatHours(rec['worked_hours'])),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(color: Colors.white10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton.icon(
                      onPressed: _canEditAttendance ? () => _showOverrideDialog(rec, name) : null,
                      icon: const Icon(Icons.edit_note_rounded, color: Colors.orangeAccent, size: 18),
                      label: Text('MARK ATTENDANCE', style: GoogleFonts.outfit(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                    if (!isVirtual && _canDeleteAttendance) ...[
                      const SizedBox(width: 8),
                      TextButton.icon(
                        onPressed: () => _confirmDelete(rec),
                        icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18),
                        label: Text('DELETE', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12)),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoItem(String label, String value) {
    return Column(
      children: [
        Text(label, style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
        const SizedBox(height: 6),
        Text(value, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
      ],
    );
  }

  String _getFormattedPeriod() {
    if (_filterType == 'DAY') return DateFormat('dd MMM yyyy').format(_selectedDate);
    if (_filterType == 'MONTH') return DateFormat('MMM yyyy').format(_selectedDate);
    return DateFormat('yyyy').format(_selectedDate);
  }

  void _selectPeriod() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDatePickerMode: _filterType == 'YEAR' ? DatePickerMode.year : DatePickerMode.day,
    );
    if (picked != null) {
      _selectedDate = picked;
      _refreshStream();
    }
  }

  String _formatTime(dynamic time, String backupDate) {
    if (time == null) return '--:--';
    final timeStr = time.toString();
    if (timeStr.contains('T')) {
      return DateFormat('dd MMM, hh:mm a').format(DateTime.parse(timeStr).toLocal());
    }
    try {
      final combined = DateTime.parse('${backupDate}T$timeStr');
      return DateFormat('dd MMM, hh:mm a').format(combined);
    } catch (_) {
      return timeStr.substring(0, 5);
    }
  }

  String _formatHours(dynamic hours) {
    if (hours == null || hours == 0) return '--';
    final double h = double.tryParse(hours.toString()) ?? 0.0;
    if (h == 0) return '--';
    final int wholeHours = h.floor();
    final int minutes = ((h - wholeHours) * 60).round();
    if (wholeHours == 0) return '${minutes}m';
    if (minutes == 0) return '${wholeHours}h';
    return '${wholeHours}h ${minutes}m';
  }

  void _confirmDelete(Map<String, dynamic> rec) {
    if (!_canDeleteAttendance) return;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF160D0B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
        title: Text('Delete Attendance?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text('This will remove the record from both Admin and Teacher portals. This action cannot be undone.', 
          style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext), 
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38))
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent, 
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
            ),
            onPressed: () async {
              try {
                Navigator.pop(dialogContext);
                await _supabase.from('attendance').delete().eq('id', rec['id']);
                await AuditLogRepository().logAction(
                  actionType: 'DELETE',
                  moduleName: 'ATTENDANCE_REPORT',
                  recordId: rec['id'].toString(),
                  reason: 'Admin deleted attendance record for ${rec['date']}',
                );
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Attendance record deleted successfully.'), backgroundColor: Colors.green)
                  );
                  _refreshStream();
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error deleting record: $e'), backgroundColor: Colors.red)
                  );
                }
              }
            },
            child: Text('DELETE', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _exportData() async {
    setState(() => _isExporting = true);
    try {
      final records = await _getFilteredRecords();
      if (records.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No data to export')));
        }
        return;
      }

      final headers = ['Date', 'Teacher', 'Login', 'Logout', 'Status', 'Hours'];
      final rows = <List<dynamic>>[];

      for (var r in records) {
        final teacherName = _teacherNames[r['user_id']?.toString()] ?? 'Unknown';
        String status = r['status']?.toString().toUpperCase() ?? 'ABSENT';
        final String? leaveType = r['leave_type'];
        if (status == 'ABSENT' && leaveType != null) {
          status = leaveType == 'casual' ? 'ON_LEAVE' : 'UNPAID APPROVED LEAVE';
        }

        rows.add([
          r['date'],
          teacherName,
          r['check_in'],
          r['check_out'],
          status,
          r['worked_hours']
        ]);
      }

      final result = await ExportService().exportToCsv(
        filename: 'Attendance_Report_${DateFormat('yyyyMMdd').format(DateTime.now())}',
        headers: headers,
        rows: rows,
      );

      if (result != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Report saved to: $result'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      debugPrint('Export Error: $e');
    } finally {
      setState(() => _isExporting = false);
    }
  }

  Future<List<Map<String, dynamic>>> _getFilteredRecords() async {
    final teachers = _teachers.isNotEmpty ? _teachers : await _loadTeachers();
    return _buildAttendanceRecords(teachers);
  }

  void _showOverrideDialog(Map<String, dynamic> rec, String teacherName) async {
    final dateStr = rec['date'].toString();
    final date = DateTime.parse(dateStr);
    
    // Check Holiday & Leave
    final isHoliday = await _attendanceRepo.isHoliday(date);
    final leave = await _supabase.from('leave_requests')
        .select('id, reason')
        .eq('user_id', rec['user_id'])
        .eq('status', 'approved')
        .lte('start_date', dateStr)
        .gte('end_date', dateStr)
        .maybeSingle();

    if (!mounted) return;
    
    String selectedStatus = rec['status'] ?? 'present';
    final reasonController = TextEditingController(text: rec['override_reason'] ?? '');
    
    // Time handling
    DateTime? checkIn = rec['check_in'] != null ? DateTime.parse(rec['check_in']).toLocal() : null;
    DateTime? checkOut = rec['check_out'] != null ? DateTime.parse(rec['check_out']).toLocal() : null;

    bool isProcessing = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isPresentOrHalf = selectedStatus == 'present' || selectedStatus == 'half_day';
          
          return AlertDialog(
            backgroundColor: const Color(0xFF160D0B),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Mark Attendance', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
                Text('$teacherName | ${rec['date']}', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (isHoliday)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.red.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.red.withValues(alpha: 0.3))),
                      child: Row(children: [
                        const Icon(Icons.warning_amber_rounded, color: Colors.orangeAccent, size: 20),
                        const SizedBox(width: 8),
                        Expanded(child: Text('Holiday Warning: ${rec['date']} is a Holiday/Sunday.', style: GoogleFonts.outfit(color: Colors.orangeAccent, fontSize: 11, fontWeight: FontWeight.bold))),
                      ]),
                    ),
                  if (leave != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.blue.withValues(alpha: 0.3))),
                      child: Row(children: [
                        const Icon(Icons.info_outline_rounded, color: Colors.blueAccent, size: 20),
                        const SizedBox(width: 8),
                        Expanded(child: Text('Leave Warning: Approved leave (${leave['reason']}). Reason is mandatory.', style: GoogleFonts.outfit(color: Colors.blueAccent, fontSize: 11, fontWeight: FontWeight.bold))),
                      ]),
                    ),
                  
                  DropdownButtonFormField<String>(
                    dropdownColor: const Color(0xFF241512),
                    initialValue: selectedStatus,
                    items: ['present', 'absent', 'half_day', 'late'].map((s) => DropdownMenuItem(value: s, child: Text(s.toUpperCase(), style: GoogleFonts.outfit(color: Colors.white)))).toList(),
                    onChanged: (v) => setDialogState(() => selectedStatus = v!),
                    decoration: _inputDecoration('New Status', Icons.check_circle_outline),
                  ),
                  const SizedBox(height: 16),

                  if (isPresentOrHalf) ...[
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(checkIn ?? DateTime.now()));
                              if (picked != null) {
                                setDialogState(() {
                                  checkIn = DateTime(date.year, date.month, date.day, picked.hour, picked.minute);
                                });
                              }
                            },
                            child: _timeField('Check-In', checkIn != null ? DateFormat('hh:mm a').format(checkIn!) : '--:--'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: InkWell(
                            onTap: () async {
                              final picked = await showTimePicker(context: ctx, initialTime: TimeOfDay.fromDateTime(checkOut ?? DateTime.now()));
                              if (picked != null) {
                                setDialogState(() {
                                  checkOut = DateTime(date.year, date.month, date.day, picked.hour, picked.minute);
                                });
                              }
                            },
                            child: _timeField('Check-Out', checkOut != null ? DateFormat('hh:mm a').format(checkOut!) : '--:--'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                  ],

                  TextField(
                    controller: reasonController,
                    maxLines: 2,
                    style: GoogleFonts.outfit(color: Colors.white),
                    decoration: _inputDecoration('Reason for Override', Icons.edit_note_rounded),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: isProcessing ? null : () => Navigator.pop(ctx), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orangeAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: isProcessing ? null : () async {
                  if (reasonController.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please provide a reason for the override.')));
                    return;
                  }

                  setDialogState(() => isProcessing = true);
                  try {
                    await _attendanceRepo.updateAttendanceRecord(
                      userId: rec['user_id'],
                      date: rec['date'],
                      newStatus: selectedStatus,
                      reason: reasonController.text,
                      manualCheckIn: checkIn,
                      manualCheckOut: checkOut,
                    );
                    if (context.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Attendance updated successfully.'), backgroundColor: Colors.green));
                      _refreshStream();
                    }
                  } catch (e) {
                    if (mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
                    }
                  } finally {
                    setDialogState(() => isProcessing = false);
                  }
                },
                child: isProcessing 
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text('UPDATE', style: GoogleFonts.outfit(color: Colors.black, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _timeField(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10)),
          const SizedBox(height: 4),
          Text(value, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
        ],
      ),
    );
  }
}
