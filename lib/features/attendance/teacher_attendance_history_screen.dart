import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class TeacherAttendanceHistoryScreen extends StatefulWidget {
  const TeacherAttendanceHistoryScreen({super.key});

  @override
  State<TeacherAttendanceHistoryScreen> createState() => _TeacherAttendanceHistoryScreenState();
}

class _TeacherAttendanceHistoryScreenState extends State<TeacherAttendanceHistoryScreen> {
  final _supabase = Supabase.instance.client;
  DateTime _selectedDate = DateTime.now();
  bool _isMonthFilter = true;

  @override
  Widget build(BuildContext context) {
    final user = _supabase.auth.currentUser;
    if (user == null) return const Scaffold(body: Center(child: Text('User not logged in')));
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('My Attendance History', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: Icon(_isMonthFilter ? Icons.calendar_month : Icons.calendar_today),
            onPressed: () => setState(() => _isMonthFilter = !_isMonthFilter),
            tooltip: _isMonthFilter ? 'Switch to Day View' : 'Switch to Month View',
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(primaryColor),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _getAttendanceStream(user.id),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (!snapshot.hasData || snapshot.data!.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.history_toggle_off, size: 64, color: Colors.grey.shade300),
                        const SizedBox(height: 16),
                        Text('No records found for this period', style: GoogleFonts.outfit(color: Colors.grey)),
                      ],
                    ),
                  );
                }

                final records = snapshot.data!;
                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: records.length,
                  itemBuilder: (context, index) {
                    final rec = records[index];
                    return _buildAttendanceCard(rec, primaryColor);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      color: primaryColor.withOpacity(0.05),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            _isMonthFilter 
                ? DateFormat('MMMM yyyy').format(_selectedDate)
                : DateFormat('dd MMM yyyy').format(_selectedDate),
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          ElevatedButton.icon(
            onPressed: () => _isMonthFilter ? _selectMonth() : _selectDate(),
            icon: const Icon(Icons.tune, size: 18),
            label: Text(_isMonthFilter ? 'Change Month' : 'Change Date'),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  void _selectDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
    );
    if (picked != null) setState(() => _selectedDate = picked);
  }

  void _selectMonth() async {
    // Simple month picker using showDatePicker (only month/year logic)
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime.now(),
      initialDatePickerMode: DatePickerMode.year,
    );
    if (picked != null) setState(() => _selectedDate = DateTime(picked.year, picked.month, 1));
  }

  Stream<List<Map<String, dynamic>>> _getAttendanceStream(String userId) {
    var query = _supabase.from('attendance').stream(primaryKey: ['id']).eq('user_id', userId);
    
    // Flutter Supabase Streams handle filtering via .eq but for complex range 
    // we use standard stream and filter in logic if needed, 
    // or just fetch list since history doesn't update every second.
    // However, the requested feature is "see their own login and logout time".
    
    // For specific date/month logic, we'll convert to a Future and map to stream 
    // or just use standard Stream and filter locally for simplicity in this demo.
    return _supabase
        .from('attendance')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId)
        .order('date', ascending: false)
        .map((list) {
          return list.where((item) {
            final date = DateTime.parse(item['date']).toLocal();
            if (_isMonthFilter) {
              return date.year == _selectedDate.year && date.month == _selectedDate.month;
            } else {
              return date.year == _selectedDate.year && 
                     date.month == _selectedDate.month && 
                     date.day == _selectedDate.day;
            }
          }).toList();
        });
  }

  String _formatTime(dynamic time, String backupDate) {
    if (time == null) return '--:--';
    final timeStr = time.toString();
    if (timeStr.contains('T')) {
      // It's a timestamp
      return DateFormat('dd MMM, hh:mm a').format(DateTime.parse(timeStr).toLocal());
    }
    // It's a time string, combine with the record's date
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

  Widget _buildAttendanceCard(Map<String, dynamic> rec, Color primaryColor) {
    final dateStr = rec['date'].toString();
    final date = DateTime.parse(dateStr);
    final checkIn = _formatTime(rec['check_in'], dateStr);
    final checkOut = _formatTime(rec['check_out'], dateStr);
    final hours = _formatHours(rec['worked_hours']);
    final status = rec['status']?.toString().toUpperCase() ?? 'ABSENT';
    final isSandwich = rec['is_sandwich_applied'] == true;
    
    // Check for existing correction
    final correctionStatus = rec['correction_status']?.toString().toUpperCase();
    
    Color statusColor = Colors.red;
    if (status == 'PRESENT') statusColor = Colors.green;
    if (status == 'LATE') statusColor = Colors.orange;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade100),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.02), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(DateFormat('EEEE, MMM dd').format(date), style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: statusColor.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                child: Text(status, style: GoogleFonts.outfit(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold)),
              ),
            ],
          ),
          if (isSandwich) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
              child: Row(
                children: [
                  Icon(Icons.info_outline, size: 14, color: Colors.blue.shade700),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'This date is being counted under Extended Holiday Rule.',
                      style: GoogleFonts.outfit(fontSize: 11, color: Colors.blue.shade700, fontWeight: FontWeight.w500),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const Divider(height: 24),
          Row(
            children: [
              _buildTimeColumn('LOGIN', checkIn, Icons.login_rounded, Colors.green),
              const Spacer(),
              _buildTimeColumn('LOGOUT', checkOut, Icons.logout_rounded, Colors.redAccent),
              const Spacer(),
              _buildTimeColumn('HOURS', hours, Icons.timer_outlined, Colors.blue),
            ],
          ),
          const Divider(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              if (correctionStatus != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _getCorrectionColor(correctionStatus).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'CORRECTION: $correctionStatus',
                    style: GoogleFonts.outfit(fontSize: 10, fontWeight: FontWeight.bold, color: _getCorrectionColor(correctionStatus)),
                  ),
                )
              else
                const SizedBox(),
              TextButton.icon(
                onPressed: () => _showCorrectionDialog(rec),
                icon: const Icon(Icons.edit_note_rounded, size: 18),
                label: Text('Request Correction', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold)),
                style: TextButton.styleFrom(
                  foregroundColor: primaryColor,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Color _getCorrectionColor(String status) {
    switch (status) {
      case 'PENDING': return Colors.orange;
      case 'APPROVED': return Colors.green;
      case 'REJECTED': return Colors.red;
      default: return Colors.grey;
    }
  }

  void _showCorrectionDialog(Map<String, dynamic> rec) {
    final reasonController = TextEditingController();
    final primaryColor = Theme.of(context).colorScheme.primary;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Attendance Correction', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Date: ${rec['date']}', style: GoogleFonts.outfit(fontWeight: FontWeight.w500)),
            const SizedBox(height: 16),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Reason for correction...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: primaryColor, width: 2),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (reasonController.text.isEmpty) return;
              final user = _supabase.auth.currentUser;
              if (user == null) return;

              await _supabase.from('attendance_corrections').insert({
                'user_id': user.id,
                'attendance_id': rec['id'],
                'request_date': rec['date'],
                'reason': reasonController.text,
                'original_status': rec['status'],
                'requested_status': rec['status'] == 'absent' ? 'present' : 'absent', // Toggle or specify
                'status': 'pending',
              });

              // Mark attendance as having a pending correction
              await _supabase.from('attendance').update({
                'correction_status': 'pending'
              }).eq('id', rec['id']);

              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Correction request submitted!')),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }

  Widget _buildTimeColumn(String label, String time, IconData icon, Color color) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(label, style: GoogleFonts.outfit(fontSize: 10, color: Colors.grey, fontWeight: FontWeight.bold)),
          ],
        ),
        const SizedBox(height: 4),
        Text(time, style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold)),
      ],
    );
  }
}
