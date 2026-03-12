import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/export_service.dart';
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
  String? _selectedTeacherId;
  DateTime _selectedDate = DateTime.now();
  String _filterType = 'MONTH'; // DAY, MONTH, YEAR
  bool _isExporting = false;
  Stream<List<Map<String, dynamic>>>? _attendanceStream;
  Stream<List<Map<String, dynamic>>>? _teacherStream;
  final Map<String, String> _teacherNames = {};

  @override
  void initState() {
    super.initState();
    _attendanceStream = _getAttendanceStream();
    _teacherStream = _supabase.from('profiles').stream(primaryKey: ['id']).eq('role', 'teacher');
  }

  void _refreshStream() {
    setState(() {
      _attendanceStream = _getAttendanceStream();
    });
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        _buildFilterSection(),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            key: ValueKey('attendance_stream_${_selectedTeacherId}_${_filterType}_${_selectedDate.toIso8601String()}'),
            stream: _attendanceStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: Colors.orangeAccent));
              }
              final records = snapshot.data ?? [];
              
              if (records.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.event_busy_rounded, size: 64, color: Colors.white.withOpacity(0.05)),
                      const SizedBox(height: 16),
                      Text('No attendance records found.', 
                        style: GoogleFonts.outfit(color: Colors.white24)),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: records.length,
                itemBuilder: (context, index) {
                  final rec = records[index];
                  return _buildRecordCard(rec);
                },
              );
            },
          ),
        ),
      ],
    );

    if (!widget.showAppBar) return body;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF3A1204),
            Color(0xFF4B230D),
          ],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: Text('Attendance Reports', 
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.orangeAccent)),
          iconTheme: const IconThemeData(color: Colors.orangeAccent),
          actions: [
            IconButton(
              icon: _isExporting
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.orangeAccent, strokeWidth: 2))
                  : const Icon(Icons.file_download_rounded, color: Colors.orangeAccent),
              onPressed: _isExporting ? null : _exportData,
              tooltip: 'Export CSV',
            ),
          ],
        ),
        body: body,
      ),
    );
  }

  Widget _buildFilterSection() {
    return Container(
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: Column(
        children: [
          // Teacher Selector
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _teacherStream,
            builder: (context, snapshot) {
              final teachers = snapshot.data ?? [];
              // Cache teacher names for cards
              for (var t in teachers) {
                if (t['id'] != null && t['full_name'] != null) {
                  _teacherNames[t['id']] = t['full_name'];
                }
              }
              return DropdownButtonFormField<String>(
                dropdownColor: const Color(0xFF160D0B),
                initialValue: _selectedTeacherId,
                style: GoogleFonts.outfit(color: Colors.white),
                decoration: _inputDecoration('Select Teacher', Icons.person_outline),
                items: [
                  DropdownMenuItem(value: null, child: Text('All Teachers', style: GoogleFonts.outfit())),
                  ...teachers.map((t) => DropdownMenuItem(
                    value: t['id'], 
                    child: Text(t['full_name'] ?? 'Unknown', style: GoogleFonts.outfit())
                  ))
                ],
                onChanged: (v) {
                  setState(() {
                    _selectedTeacherId = v;
                    _refreshStream();
                  });
                },
              );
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
                      _refreshStream();
                    });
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
                      color: Colors.white.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white.withOpacity(0.1)),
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
      fillColor: Colors.white.withOpacity(0.02),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.white.withOpacity(0.1))),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.white.withOpacity(0.1))),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.orangeAccent)),
    );
  }

  Widget _buildRecordCard(Map<String, dynamic> rec) {
    final rawStatus = rec['status']?.toString().toUpperCase() ?? 'PENDING';
    final String? leaveType = rec['leave_type'];
    final String? remarks = rec['remarks'];
    
    String status = rawStatus;
    Color statusColor = status == 'PRESENT' ? Colors.greenAccent : (status == 'HALF_DAY' ? Colors.orangeAccent : Colors.redAccent);

    if (leaveType != null && (status == 'ABSENT' || status == 'HALF_DAY')) {
      bool isFirst = remarks?.contains('first_half') == true;
      bool isSecond = remarks?.contains('second_half') == true;
      String prefix = isFirst ? '1ST HALF ' : (isSecond ? '2ND HALF ' : '');

      if (leaveType == 'casual') {
        status = prefix + 'ON_LEAVE';
        statusColor = Colors.lightBlueAccent;
      } else {
        status = prefix + 'UNPAID APPROVED LEAVE';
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
        color: Colors.white.withOpacity(0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: ExpansionTile(
        iconColor: Colors.orangeAccent,
        collapsedIconColor: Colors.white38,
        leading: CircleAvatar(
          backgroundColor: Colors.orangeAccent.withOpacity(0.1), 
          child: Text(name.isNotEmpty ? name[0] : '?', style: const TextStyle(color: Colors.orangeAccent))
        ),
        title: Text(name, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
        subtitle: Row(
          children: [
            Text('${rec['date']} | $status', 
              style: GoogleFonts.outfit(color: statusColor.withOpacity(0.7), fontSize: 12, fontWeight: FontWeight.w500)),
            if (isOverride) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.orangeAccent.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: Colors.orangeAccent.withOpacity(0.3)),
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
                      onPressed: () => _showOverrideDialog(rec, name),
                      icon: const Icon(Icons.edit_note_rounded, color: Colors.orangeAccent, size: 18),
                      label: Text('MARK ATTENDANCE', style: GoogleFonts.outfit(color: Colors.orangeAccent, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: () => _confirmDelete(rec),
                      icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 18),
                      label: Text('DELETE', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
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

  Stream<List<Map<String, dynamic>>> _getAttendanceStream() async* {
    final profilesRes = await _supabase.from('profiles').select('id, full_name').neq('role', 'admin');
    final profilesList = profilesRes as List;
    final nonAdminIds = profilesList.map((e) => e['id'] as String).toSet();
    
    // Predopulate names
    for (var p in profilesList) {
      if (p['id'] != null && p['full_name'] != null) {
        _teacherNames[p['id']] = p['full_name'];
      }
    }

    // We fetch and filter locally to handle the dynamic filtering efficiently
    yield* _supabase
        .from('attendance')
        .stream(primaryKey: ['id'])
        .order('date', ascending: false)
        .map((list) {
          return list.where((item) {
            if (!nonAdminIds.contains(item['user_id'])) return false;
            final date = DateTime.parse(item['date']);
            bool matchesTeacher = _selectedTeacherId == null || item['user_id'] == _selectedTeacherId;
            bool matchesPeriod = false;
            
            if (_filterType == 'DAY') {
              matchesPeriod = date.year == _selectedDate.year && date.month == _selectedDate.month && date.day == _selectedDate.day;
            } else if (_filterType == 'MONTH') {
              matchesPeriod = date.year == _selectedDate.year && date.month == _selectedDate.month;
            } else {
              matchesPeriod = date.year == _selectedDate.year;
            }
            
            return matchesTeacher && matchesPeriod;
          }).toList();
        });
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
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF160D0B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withOpacity(0.1))),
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
        final profile = await _supabase.from('profiles').select('full_name').eq('id', r['user_id']).single();
        
        String status = r['status']?.toString().toUpperCase() ?? 'ABSENT';
        final String? leaveType = r['leave_type'];
        if (status == 'ABSENT' && leaveType != null) {
          status = leaveType == 'casual' ? 'ON_LEAVE' : 'UNPAID APPROVED LEAVE';
        }

        rows.add([
          r['date'],
          profile['full_name'],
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
    final profilesRes = await _supabase.from('profiles').select('id').neq('role', 'admin');
    final nonAdminIds = (profilesRes as List).map((e) => e['id'] as String).toSet();

    // Re-implement stream filter logic for future fetching
    final data = await _supabase.from('attendance').select().order('date', ascending: false);
    return data.where((item) {
        if (!nonAdminIds.contains(item['user_id'])) return false;
        final date = DateTime.parse(item['date']);
        bool matchesTeacher = _selectedTeacherId == null || item['user_id'] == _selectedTeacherId;
        bool matchesPeriod = false;
        if (_filterType == 'DAY') {
          matchesPeriod = date.year == _selectedDate.year && date.month == _selectedDate.month && date.day == _selectedDate.day;
        } else if (_filterType == 'MONTH') {
          matchesPeriod = date.year == _selectedDate.year && date.month == _selectedDate.month;
        } else {
          matchesPeriod = date.year == _selectedDate.year;
        }
        return matchesTeacher && matchesPeriod;
    }).toList();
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
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withOpacity(0.1))),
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
                      decoration: BoxDecoration(color: Colors.red.withOpacity(0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.red.withOpacity(0.3))),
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
                      decoration: BoxDecoration(color: Colors.blue.withOpacity(0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.blue.withOpacity(0.3))),
                      child: Row(children: [
                        const Icon(Icons.info_outline_rounded, color: Colors.blueAccent, size: 20),
                        const SizedBox(width: 8),
                        Expanded(child: Text('Leave Warning: Approved leave (${leave['reason']}). Reason is mandatory.', style: GoogleFonts.outfit(color: Colors.blueAccent, fontSize: 11, fontWeight: FontWeight.bold))),
                      ]),
                    ),
                  
                  DropdownButtonFormField<String>(
                    dropdownColor: const Color(0xFF241512),
                    value: selectedStatus,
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
                    if (mounted) {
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
        color: Colors.white.withOpacity(0.02),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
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
