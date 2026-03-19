import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../data/repositories/leave_repository.dart';
import '../../../data/models/leave_model.dart';
import '../../../data/repositories/attendance_repository.dart';
import '../../../core/utils/responsive_util.dart';

class BulkLeaveDialog extends StatefulWidget {
  final DateTime startDate;
  final DateTime endDate;

  const BulkLeaveDialog({
    super.key,
    required this.startDate,
    required this.endDate,
  });

  @override
  State<BulkLeaveDialog> createState() => _BulkLeaveDialogState();
}

class _BulkLeaveDialogState extends State<BulkLeaveDialog> {
  final _supabase = Supabase.instance.client;
  final _leaveRepo = LeaveRepository();
  final _attendanceRepo = AttendanceRepository();
  
  late DateTime _start;
  late DateTime _end;
  
  List<Map<String, dynamic>> _allStaff = [];
  final Set<String> _selectedStaffIds = {};
  Map<String, double> _clBalances = {};
  bool _applyToAll = false;
  
  LeaveType _selectedLeaveType = LeaveType.casual;
  final _reasonController = TextEditingController();
  
  bool _isLoading = true;
  bool _isSaving = false;
  
  bool _isHalfDay = false;
  List<String> _warnings = [];

  @override
  void initState() {
    super.initState();
    _start = widget.startDate;
    _end = widget.endDate;
    _fetchStaffAndBalances();
    _checkConflicts();
  }

  Future<void> _fetchStaffAndBalances() async {
    try {
      final res = await _supabase.from('profiles').select('id, full_name').neq('role', 'admin');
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
      debugPrint('Error fetching staff info: $e');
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
    if (!_applyToAll && _selectedStaffIds.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select at least one staff member.')));
      return;
    }
    if (_reasonController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please provide a reason.')));
      return;
    }

    final requestedDays = _isHalfDay ? 0.5 : (_end.difference(_start).inDays + 1.0);
    
    // Check balances locally before calling repo for better UX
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
            onPressed: () {
              Navigator.pop(ctx); // Close summary
              Navigator.pop(context, true); // Close bulk dialog
            },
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
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator(color: Color(0xFFF2A23A)));
    }

    final requestedDays = _isHalfDay ? 0.5 : (_end.difference(_start).inDays + 1.0);

    return AlertDialog(
      backgroundColor: const Color(0xFF160D0B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Apply Bulk Leave', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          Text(
            _isHalfDay 
                ? DateFormat('dd MMM yyyy').format(_start)
                : _start.isAtSameMomentAs(_end) 
                    ? DateFormat('dd MMM yyyy').format(_start)
                    : '${DateFormat('dd MMM').format(_start)} - ${DateFormat('dd MMM yyyy').format(_end)}',
            style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13),
          ),
        ],
      ),
      content: SizedBox(
        width: ResponsiveUtil.dialogMaxWidth(context, preferred: 400),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Warnings
              if (_warnings.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(color: Colors.amber.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.amber.withValues(alpha: 0.3))),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.amber, size: 18),
                          Text('Calendar Alert', style: GoogleFonts.outfit(color: Colors.amber, fontWeight: FontWeight.bold, fontSize: 13)),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(_warnings.join('\n'), style: GoogleFonts.outfit(color: Colors.amber[100], fontSize: 12)),
                    ],
                  ),
                ),

              // Half Day Toggle
              SwitchListTile(
                title: Text('Half Day Leave', style: GoogleFonts.outfit(color: Colors.white, fontSize: 14)),
                subtitle: Text('Apply 0.5 day for each staff', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11)),
                value: _isHalfDay,
                onChanged: (val) {
                  setState(() {
                    _isHalfDay = val;
                    if (_isHalfDay) _end = _start;
                  });
                },
                activeThumbColor: const Color(0xFFF2A23A),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),
              const Divider(color: Colors.white10),
              const SizedBox(height: 8),

              // Staff Selection
              LayoutBuilder(
                builder: (context, constraints) {
                  final compact = ResponsiveUtil.isCompactWidth(constraints.maxWidth);
                  if (compact) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('SELECT STAFF', style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
                        const SizedBox(height: 4),
                        Text(
                          _isHalfDay ? '0.5 Day' : '${requestedDays.toInt()} Days',
                          style: GoogleFonts.outfit(color: const Color(0xFFF2A23A), fontSize: 10, fontWeight: FontWeight.bold),
                        ),
                      ],
                    );
                  }

                  return Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('SELECT STAFF', style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
                      Text(
                        _isHalfDay ? '0.5 Day' : '${requestedDays.toInt()} Days',
                        style: GoogleFonts.outfit(color: const Color(0xFFF2A23A), fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              
              CheckboxListTile(
                title: Text('Apply to All Staff', style: GoogleFonts.outfit(color: Colors.white, fontSize: 14)),
                value: _applyToAll,
                onChanged: (val) => setState(() => _applyToAll = val ?? false),
                activeColor: const Color(0xFFF2A23A),
                contentPadding: EdgeInsets.zero,
                dense: true,
              ),

              const SizedBox(height: 8),
              Container(
                constraints: const BoxConstraints(maxHeight: 200),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: _allStaff.length,
                  itemBuilder: (ctx, i) {
                    final s = _allStaff[i];
                    final isSelected = _applyToAll || _selectedStaffIds.contains(s['id']);
                    final balance = _clBalances[s['id']] ?? 0.0;
                    final bool isLowBalance = _selectedLeaveType == LeaveType.casual && balance < requestedDays;

                    return CheckboxListTile(
                      enabled: !_applyToAll,
                      title: Text(s['full_name'] ?? 'Unknown', style: GoogleFonts.outfit(color: isLowBalance ? Colors.redAccent : Colors.white, fontSize: 14)),
                      subtitle: _selectedLeaveType == LeaveType.casual 
                          ? Text('CL Balance: ${balance.toInt()}', style: GoogleFonts.outfit(color: isLowBalance ? Colors.redAccent.withValues(alpha: 0.6) : Colors.white38, fontSize: 11))
                          : null,
                      value: isSelected,
                      onChanged: _applyToAll ? null : (val) {
                        setState(() {
                          if (val == true) {
                            _selectedStaffIds.add(s['id'] as String);
                          } else {
                            _selectedStaffIds.remove(s['id']);
                          }
                        });
                      },
                      activeColor: const Color(0xFFF2A23A),
                      dense: true,
                    );
                  },
                ),
              ),

              const SizedBox(height: 20),

              // Leave Type
              Text('LEAVE TYPE', style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
              const SizedBox(height: 8),
              DropdownButtonFormField<LeaveType>(
                initialValue: _selectedLeaveType,
                dropdownColor: const Color(0xFF160D0B),
                style: GoogleFonts.outfit(color: Colors.white),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
                items: LeaveType.values.map((t) => DropdownMenuItem(
                  value: t,
                  child: Text(t.toString().split('.').last.toUpperCase()),
                )).toList(),
                onChanged: (val) => setState(() => _selectedLeaveType = val!),
              ),

              const SizedBox(height: 20),

              // Reason
              Text('REASON', style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
              const SizedBox(height: 8),
              TextField(
                controller: _reasonController,
                maxLines: 2,
                style: GoogleFonts.outfit(color: Colors.white),
                decoration: InputDecoration(
                  hintText: 'Admin applied bulk leave...',
                  hintStyle: GoogleFonts.outfit(color: Colors.white24),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.05),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38)),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFF2A23A),
            foregroundColor: Colors.black,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
          ),
          onPressed: _isSaving ? null : _onApply,
          child: _isSaving
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
              : Text('APPLY LEAVE', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}
