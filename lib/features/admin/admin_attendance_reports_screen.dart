import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/export_service.dart';
import '../../data/repositories/audit_log_repository.dart';

class AdminAttendanceReportsScreen extends StatefulWidget {
  const AdminAttendanceReportsScreen({super.key});

  @override
  State<AdminAttendanceReportsScreen> createState() => _AdminAttendanceReportsScreenState();
}

class _AdminAttendanceReportsScreenState extends State<AdminAttendanceReportsScreen> {
  final _supabase = Supabase.instance.client;
  String? _selectedTeacherId;
  DateTime _selectedDate = DateTime.now();
  String _filterType = 'MONTH'; // DAY, MONTH, YEAR
  bool _isExporting = false;

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Attendance Reports', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.file_download_rounded),
            onPressed: _exportData,
            tooltip: 'Export CSV',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterSection(primaryColor),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _getAttendanceStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final records = snapshot.data ?? [];
                
                if (records.isEmpty) {
                  return Center(child: Text('No attendance records found.', style: GoogleFonts.outfit(color: Colors.grey)));
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: records.length,
                  itemBuilder: (context, index) {
                    final rec = records[index];
                    return _buildRecordCard(rec, primaryColor);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterSection(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(16),
      color: primaryColor.withOpacity(0.05),
      child: Column(
        children: [
          // Teacher Selector
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _supabase.from('profiles').stream(primaryKey: ['id']).eq('role', 'teacher'),
            builder: (context, snapshot) {
              final teachers = snapshot.data ?? [];
              return DropdownButtonFormField<String>(
                value: _selectedTeacherId,
                decoration: InputDecoration(
                  labelText: 'Select Teacher',
                  prefixIcon: const Icon(Icons.person_outline),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
                items: [
                  const DropdownMenuItem(value: null, child: Text('All Teachers')),
                  ...teachers.map((t) => DropdownMenuItem(value: t['id'], child: Text(t['full_name'] ?? 'Unknown')))
                ],
                onChanged: (v) => setState(() => _selectedTeacherId = v),
              );
            },
          ),
          const SizedBox(height: 12),
          // Period Type & Selector
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _filterType,
                  decoration: InputDecoration(
                    labelText: 'Filter By',
                    filled: true,
                    fillColor: Colors.white,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                  items: ['DAY', 'MONTH', 'YEAR'].map((f) => DropdownMenuItem(value: f, child: Text(f))).toList(),
                  onChanged: (v) => setState(() => _filterType = v!),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _selectPeriod,
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  child: Text(_getFormattedPeriod()),
                ),
              ),
            ],
          ),
        ],
      ),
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
    if (picked != null) setState(() => _selectedDate = picked);
  }

  Stream<List<Map<String, dynamic>>> _getAttendanceStream() {
    // We fetch and filter locally to handle the dynamic filtering efficiently
    return _supabase
        .from('attendance')
        .stream(primaryKey: ['id'])
        .order('date', ascending: false)
        .map((list) {
          return list.where((item) {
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

  Widget _buildRecordCard(Map<String, dynamic> rec, Color primaryColor) {
    return FutureBuilder(
      future: _supabase.from('profiles').select('full_name').eq('id', rec['user_id']).single(),
      builder: (context, profileSnap) {
        final name = profileSnap.hasData ? profileSnap.data!['full_name'] : 'Loading...';
        final dateStr = rec['date'].toString();
        final checkIn = _formatTime(rec['check_in'], dateStr);
        final checkOut = _formatTime(rec['check_out'], dateStr);

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: ExpansionTile(
            leading: CircleAvatar(backgroundColor: primaryColor.withOpacity(0.1), child: Text(name[0], style: TextStyle(color: primaryColor))),
            title: Text(name, style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
            subtitle: Text('${rec['date']} | ${rec['status'].toUpperCase()}', style: const TextStyle(fontSize: 12)),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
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
                    const Divider(height: 32),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: () => _confirmDelete(rec),
                          icon: const Icon(Icons.delete_outline, color: Colors.red),
                          label: const Text('DELETE', style: TextStyle(color: Colors.red)),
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
    );
  }

  Widget _infoItem(String label, String value) {
    return Column(
      children: [
        Text(label, style: const TextStyle(color: Colors.grey, fontSize: 10, fontWeight: FontWeight.bold)),
        const SizedBox(height: 4),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
      ],
    );
  }

  void _confirmDelete(Map<String, dynamic> rec) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Attendance?'),
        content: const Text('This will remove the record from both Admin and Teacher portals. This action cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              await _supabase.from('attendance').delete().eq('id', rec['id']);
              await AuditLogRepository().logAction(
                actionType: 'DELETE',
                moduleName: 'ATTENDANCE_REPORT',
                recordId: rec['id'].toString(),
                reason: 'Admin deleted attendance record for ${rec['date']}',
              );
            },
            child: const Text('DELETE', style: TextStyle(color: Colors.red)),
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
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No data to export')));
        return;
      }

      final headers = ['Date', 'Teacher', 'Login', 'Logout', 'Status', 'Hours'];
      final rows = <List<dynamic>>[];

      for (var r in records) {
        final profile = await _supabase.from('profiles').select('full_name').eq('id', r['user_id']).single();
        rows.add([
          r['date'],
          profile['full_name'],
          r['check_in'],
          r['check_out'],
          r['status'],
          r['worked_hours']
        ]);
      }

      await ExportService().exportToCsv(
        filename: 'Attendance_Report_${DateFormat('yyyyMMdd').format(DateTime.now())}',
        headers: headers,
        rows: rows,
      );
    } catch (e) {
      debugPrint('Export Error: $e');
    } finally {
      setState(() => _isExporting = false);
    }
  }

  Future<List<Map<String, dynamic>>> _getFilteredRecords() async {
    // Re-implement stream filter logic for future fetching
    final data = await _supabase.from('attendance').select().order('date', ascending: false);
    return data.where((item) {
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
}
