import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../data/repositories/leave_repository.dart';
import '../../../data/models/leave_model.dart';
import '../../../data/repositories/attendance_repository.dart';
import '../../../data/services/access_control_service.dart';

class BulkLeaveApplyView extends StatefulWidget {
  const BulkLeaveApplyView({super.key});

  @override
  State<BulkLeaveApplyView> createState() => _BulkLeaveApplyViewState();
}

class _BulkLeaveApplyViewState extends State<BulkLeaveApplyView> {
  final _supabase = Supabase.instance.client;
  final _leaveRepo = LeaveRepository();
  final _attendanceRepo = AttendanceRepository();
  final _access = AccessControlService();
  
  DateTime _start = DateTime.now();
  DateTime _end = DateTime.now();
  
  List<Map<String, dynamic>> _allStaff = [];
  final Set<String> _selectedStaffIds = {};
  Map<String, double> _clBalances = {};
  bool _applyToAll = false;
  
  LeaveType _selectedLeaveType = LeaveType.casual;
  bool _isHalfDay = false;
  String _halfDayPeriod = 'first_half';
  final _reasonController = TextEditingController();
  
  bool _isLoading = true;
  bool _isSaving = false;
  
  List<String> _warnings = [];

  bool get _canEditStaffIntel => _access.currentUserCanEdit('Staff Intel');

  @override
  void initState() {
    super.initState();
    _fetchStaffAndBalances();
  }

  Future<void> _fetchStaffAndBalances() async {
    try {
      final res = await _supabase.from('profiles').select('id, full_name, department').neq('role', 'admin');
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
      
      final List<Map<String, dynamic>> staffList = (res as List).map((e) => e as Map<String, dynamic>).toList();
      final Map<String, double> balances = {};

      if (activeYear != null) {
        for (var s in staffList) {
          final b = await _leaveRepo.getLeaveBalance(s['id'], activeYear['id'], 'casual');
          balances[s['id']] = b?.currentBalance ?? 0.0;
        }
      }

      setState(() {
        _allStaff = staffList;
        _clBalances = balances;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _checkConflicts() async {
    final List<String> warn = [];
    DateTime current = _start;
    while (current.isBefore(_end) || current.isAtSameMomentAs(_end)) {
      if (await _attendanceRepo.isHoliday(current)) {
        warn.add("${DateFormat('dd MMM').format(current)} is a Holiday/Sunday.");
      }
      current = current.add(const Duration(days: 1));
    }
    if (mounted) setState(() => _warnings = warn);
  }

  void _onApply() async {
    if (!_canEditStaffIntel) return;
    if (!_applyToAll && _selectedStaffIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select at least one staff member.')));
      return;
    }
    if (_reasonController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please provide a reason.')));
      return;
    }

    final requestedDays = _isHalfDay ? 0.5 : (_end.difference(_start).inDays + 1.0);
    
    if (_selectedLeaveType == LeaveType.casual) {
       final targetIds = _applyToAll 
          ? _allStaff.map((e) => e['id'] as String).toList()
          : _selectedStaffIds.toList();
          
       List<String> insufficient = [];
       for (var id in targetIds) {
         if ((_clBalances[id] ?? 0.0) < requestedDays) {
           final staff = _allStaff.firstWhere((s) => s['id'] == id);
           insufficient.add(staff['full_name']);
         }
       }

       if (insufficient.isNotEmpty) {
         ScaffoldMessenger.of(context).showSnackBar(SnackBar(
           content: Text('Insufficient CL balance for: ${insufficient.join(", ")}. Requested: $requestedDays days.'),
           backgroundColor: Colors.red,
         ));
         return;
       }
    }

    setState(() => _isSaving = true);
    try {
      final List<String> targetIds = _applyToAll 
          ? _allStaff.map((e) => e['id'] as String).toList()
          : _selectedStaffIds.toList();

      final summary = await _leaveRepo.applyBulkLeave(
        userIds: targetIds,
        leaveType: _selectedLeaveType,
        startDate: _start,
        endDate: _end,
        reason: _reasonController.text,
        adminId: _supabase.auth.currentUser!.id,
        isHalfDay: _isHalfDay,
        halfDayPeriod: _halfDayPeriod,
      );

      if (mounted) {
        setState(() => _isSaving = false);
        _showSummaryDialog(summary);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
  }

  void _showSummaryDialog(Map<String, List<String>> summary) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF160D0B),
        title: Text('Bulk Application Summary', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (summary['successful']!.isNotEmpty)
              _summaryItem('Successful', summary['successful']!, Colors.green),
            if (summary['failed_duplicate']!.isNotEmpty)
              _summaryItem('Failed (Duplicate)', summary['failed_duplicate']!, Colors.orange),
            if (summary['failed_insufficient']!.isNotEmpty)
              _summaryItem('Failed (No Balance)', summary['failed_insufficient']!, Colors.redAccent),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Done', style: GoogleFonts.outfit(color: const Color(0xFFF2A23A))),
          ),
        ],
      ),
    );
  }

  Widget _summaryItem(String label, List<String> names, Color color) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$label (${names.length})', style: GoogleFonts.outfit(color: color, fontWeight: FontWeight.bold, fontSize: 13)),
          Text(names.join(', '), style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator(color: Color(0xFFF2A23A)));
    final requestedDays = _isHalfDay ? 0.5 : (_end.difference(_start).inDays + 1.0);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoCard(requestedDays),
          const SizedBox(height: 24),
          _buildDateSelectors(),
          const SizedBox(height: 16),
          _buildHalfDaySwitch(),
          const SizedBox(height: 16),
          if (_warnings.isNotEmpty) _buildWarningBar(),
          const SizedBox(height: 24),
          _buildStaffSelection(requestedDays),
          const SizedBox(height: 24),
          _buildFormFields(),
          const SizedBox(height: 40),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF2A23A),
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 18),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              onPressed: (!_canEditStaffIntel || _isSaving) ? null : _onApply,
              child: _isSaving
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
                  : Text('APPLY BULK LEAVE', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard(double days) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(colors: [Color(0xFF3A1204), Color(0xFF4B230D)]),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF2A23A).withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.info_outline_rounded, color: Color(0xFFF2A23A), size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Bulk Leave Engine', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                Text('Apply leaves to multiple staff members simultaneously. System will automatically validate balances and prevent duplicates.',
                    style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(12)),
            child: Text(_isHalfDay ? '0.5 DAY' : '${days.toInt()} DAYS', style: GoogleFonts.outfit(color: const Color(0xFFF2A23A), fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildDateSelectors() {
    return Row(
      children: [
        Expanded(
          child: _datePickerTile('Start Date', _start, (d) {
            setState(() {
              _start = d;
              if (_end.isBefore(_start)) _end = _start;
            });
            _checkConflicts();
          }),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _datePickerTile('End Date', _end, (d) {
            setState(() {
              _end = d;
              if (_start.isAfter(_end)) _start = _end;
            });
            _checkConflicts();
          }),
        ),
      ],
    );
  }

  Widget _datePickerTile(String label, DateTime date, Function(DateTime) onPicked) {
    return InkWell(
      onTap: !_canEditStaffIntel ? null : () async {
        final d = await showDatePicker(
          context: context,
          initialDate: date,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
        );
        if (d != null) onPicked(d);
      },
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(16)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label.toUpperCase(), style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.calendar_today, color: Color(0xFFF2A23A), size: 16),
                const SizedBox(width: 8),
                Text(DateFormat('dd MMM yyyy').format(date), style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w600)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWarningBar() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.amber.withValues(alpha: 0.3))),
      child: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(_warnings.join(' '), style: GoogleFonts.outfit(color: Colors.amber[100], fontSize: 12))),
        ],
      ),
    );
  }

  Widget _buildStaffSelection(double requestedDays) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('SELECT STAFF MEMBERS', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1)),
            TextButton(
              onPressed: !_canEditStaffIntel ? null : () => setState(() {
                _applyToAll = !_applyToAll;
                if (_applyToAll) _selectedStaffIds.clear();
              }),
              child: Text(_applyToAll ? 'CUSTOM SELECT' : 'SELECT ALL', style: GoogleFonts.outfit(color: const Color(0xFFF2A23A), fontSize: 12)),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 300,
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.03), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white12)),
          child: ListView.separated(
            padding: const EdgeInsets.all(8),
            itemCount: _allStaff.length,
            separatorBuilder: (_, __) => const Divider(color: Colors.white10, height: 1),
            itemBuilder: (_, i) {
              final s = _allStaff[i];
              final id = s['id'] as String;
              final bool isSelected = _applyToAll || _selectedStaffIds.contains(id);
              final balance = _clBalances[id] ?? 0.0;
              final bool isLowBalance = _selectedLeaveType == LeaveType.casual && balance < requestedDays;

              return CheckboxListTile(
                enabled: !_applyToAll && _canEditStaffIntel,
                title: Text(s['full_name'] ?? 'Unknown', style: GoogleFonts.outfit(color: isLowBalance ? Colors.redAccent : Colors.white, fontSize: 15, fontWeight: FontWeight.w500)),
                subtitle: Text('${s['department'] ?? 'No Dept'} • CL: ${balance.toInt()}', style: GoogleFonts.outfit(color: isLowBalance ? Colors.redAccent.withValues(alpha: 0.6) : Colors.white38, fontSize: 12)),
                value: isSelected,
                onChanged: (_applyToAll || !_canEditStaffIntel) ? null : (val) {
                  setState(() {
                    if (val == true) {
                      _selectedStaffIds.add(id);
                    } else {
                      _selectedStaffIds.remove(id);
                    }
                  });
                },
                activeColor: const Color(0xFFF2A23A),
                checkboxShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFormFields() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 1,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('LEAVE TYPE', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              DropdownButtonFormField<LeaveType>(
                initialValue: _selectedLeaveType,
                dropdownColor: const Color(0xFF160D0B),
                style: GoogleFonts.outfit(color: Colors.white),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
                items: LeaveType.values.map((t) => DropdownMenuItem(
                  value: t,
                  child: Text(t.toString().split('.').last.toUpperCase()),
                )).toList(),
                onChanged: !_canEditStaffIntel ? null : (val) => setState(() => _selectedLeaveType = val!),
              ),
            ],
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
          flex: 2,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('REASON', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              TextField(
                controller: _reasonController,
                enabled: _canEditStaffIntel,
                maxLines: 1,
                style: GoogleFonts.outfit(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Enter reason for leave...',
                  hintStyle: GoogleFonts.outfit(color: Colors.white24, fontSize: 14),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildHalfDaySwitch() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(16)),
      child: Column(
        children: [
          SwitchListTile(
            title: Text('HALF DAY LEAVE', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold)),
            subtitle: Text('Apply 0.5 days each', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
            value: _isHalfDay,
            activeThumbColor: const Color(0xFFF2A23A),
            onChanged: !_canEditStaffIntel ? null : (val) {
              setState(() {
                _isHalfDay = val;
                if (_isHalfDay) _end = _start;
              });
              _checkConflicts();
            },
          ),
          if (_isHalfDay) ...[
            const Divider(color: Colors.white10, height: 24),
            Row(
              children: [
                Text('PERIOD', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold)),
                const SizedBox(width: 16),
                Expanded(
                  child: SegmentedButton<String>(
                    style: SegmentedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      selectedForegroundColor: Colors.black,
                      selectedBackgroundColor: const Color(0xFFF2A23A),
                      foregroundColor: Colors.white70,
                      side: const BorderSide(color: Colors.white24),
                    ),
                    segments: const [
                      ButtonSegment(value: 'first_half', label: Text('1st Half')),
                      ButtonSegment(value: 'second_half', label: Text('2nd Half')),
                    ],
                    selected: {_halfDayPeriod},
                    onSelectionChanged: !_canEditStaffIntel ? null : (Set<String> newSelection) {
                      setState(() {
                        _halfDayPeriod = newSelection.first;
                      });
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}
