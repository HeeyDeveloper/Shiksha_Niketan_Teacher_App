import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/navigation/app_navigation_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/models/leave_model.dart';
import '../../data/models/leave_policy_model.dart';
import '../../data/repositories/leave_repository.dart';

class LeaveApplicationScreen extends ConsumerStatefulWidget {
  const LeaveApplicationScreen({super.key});

  @override
  ConsumerState<LeaveApplicationScreen> createState() => _LeaveApplicationScreenState();
}

class _LeaveApplicationScreenState extends ConsumerState<LeaveApplicationScreen> {
  final _leaveRepo = LeaveRepository();
  final _reasonController = TextEditingController();
  DateTime _startDate = DateTime.now().add(const Duration(days: 1));
  DateTime _endDate = DateTime.now().add(const Duration(days: 1));
  LeaveType _selectedType = LeaveType.casual;
  File? _selectedFile;
  bool _isLoading = false;
  double? _clBalance;
  String _userGender = 'not_set';
  List<LeavePolicyModel> _activePolicies = [];
  bool _isHalfDay = false;
  String _halfDayPeriod = 'first_half'; // Default to first half

  @override
  void initState() {
    super.initState();
    _loadActivePolicies();
    _fetchCLBalance();
    _fetchUserGender();
  }

  Future<void> _fetchUserGender() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;
      final profile = await Supabase.instance.client.from('profiles').select('gender').eq('id', userId).single();
      if (mounted) {
        setState(() => _userGender = profile['gender'] ?? 'not_set');
      }
    } catch (_) {}
  }

  Future<void> _loadActivePolicies() async {
    try {
      final policies = await _leaveRepo.getLeavePolicies();
      if (mounted) {
        setState(() {
          _activePolicies = policies;
          // Ensure the default selected type is one of the active ones
          if (_activePolicies.isNotEmpty) {
             final hasCasual = _activePolicies.any((p) => p.leaveType == 'casual');
             if (hasCasual) {
                _selectedType = LeaveType.casual;
             } else {
                final firstTypeStr = _activePolicies.first.leaveType;
                _selectedType = LeaveType.values.firstWhere(
                  (e) => e.toString().split('.').last == firstTypeStr,
                  orElse: () => LeaveType.casual,
                );
             }
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _fetchCLBalance() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;
      
      final activeYear = await Supabase.instance.client.from('academic_years').select('id').eq('is_active', true).maybeSingle();
      if (activeYear == null) return;

      final balance = await _leaveRepo.getLeaveBalance(userId, activeYear['id'], 'casual');
      if (mounted) {
        setState(() => _clBalance = balance?.currentBalance);
      }
    } catch (_) {}
  }

  Future<void> _submitRequest() async {
    if (_reasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please provide a reason')));
      return;
    }

    final requestedDays = _endDate.difference(_startDate).inDays + 1.0;
    if (_selectedType == LeaveType.casual && _clBalance != null && requestedDays > _clBalance!) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Insufficient CL balance. Available: $_clBalance, Requested: $requestedDays'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    if ((_selectedType == LeaveType.maternity || _selectedType == LeaveType.paternity) && _selectedFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Document proof is required for Maternity/Paternity leave.'),
        backgroundColor: Colors.red,
      ));
      return;
    }

    setState(() => _isLoading = true);
    try {
      String? documentUrl;
      if (_selectedFile != null) {
        documentUrl = await _leaveRepo.uploadLeaveDocument(_selectedFile!);
      }

      final userId = Supabase.instance.client.auth.currentUser!.id;
      final leave = LeaveRequestModel(
        userId: userId,
        leaveType: _selectedType,
        startDate: _startDate,
        endDate: _endDate,
        reason: _reasonController.text.trim(),
        documentUrl: documentUrl,
        isHalfDay: _isHalfDay,
        halfDayPeriod: _isHalfDay ? _halfDayPeriod : null,
      );

      await _leaveRepo.applyForLeave(leave);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Leave request submitted successfully'), backgroundColor: Colors.green));
        ref.read(appNavigationProvider.notifier).goBack();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _selectDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
        if (_isHalfDay) _endDate = _startDate; // Sync for half-day
      });
    }
  }

  Future<void> _selectSingleDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _startDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
    );

    if (picked != null) {
      setState(() {
        _startDate = picked;
        _endDate = picked;
      });
    }
  }

  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
    );

    if (result != null && result.files.single.path != null) {
      setState(() {
        _selectedFile = File(result.files.single.path!);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final requestedDays = _isHalfDay ? 0.5 : (_endDate.difference(_startDate).inDays + 1.0);

    return Column(
      children: [
        // Integrated Back Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.05))),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => ref.read(appNavigationProvider.notifier).goBack(),
              ),
              const SizedBox(width: 8),
              Text(
                'Apply for Leave', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Leave Parameters', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: primaryColor)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _isHalfDay ? '0.5 Day' : '${requestedDays.toInt()} ${requestedDays == 1 ? "Day" : "Days"}',
                    style: GoogleFonts.outfit(color: primaryColor, fontWeight: FontWeight.bold, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('Half Day Leave', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.w500)),
              subtitle: Text('Apply for only half a day (0.5 balance deduction)', style: GoogleFonts.outfit(fontSize: 12)),
              value: _isHalfDay,
              activeThumbColor: primaryColor,
              onChanged: (val) {
                setState(() {
                  _isHalfDay = val;
                  if (_isHalfDay) {
                    _endDate = _startDate;
                    _halfDayPeriod = 'first_half';
                  }
                });
              },
            ),
            if (_isHalfDay) ...[
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: primaryColor.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: primaryColor.withValues(alpha: 0.2)),
                ),
                child: Row(
                  children: [
                    Text('Select Period:', style: GoogleFonts.outfit(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold)),
                    const SizedBox(width: 16),
                    Expanded(
                      child: SegmentedButton<String>(
                        segments: const [
                          ButtonSegment<String>(
                            value: 'first_half',
                            label: Text('1st Half', style: TextStyle(fontSize: 12)),
                            icon: Icon(Icons.wb_sunny_outlined, size: 16),
                          ),
                          ButtonSegment<String>(
                            value: 'second_half',
                            label: Text('2nd Half', style: TextStyle(fontSize: 12)),
                            icon: Icon(Icons.nights_stay_outlined, size: 16),
                          ),
                        ],
                        selected: {_halfDayPeriod},
                        onSelectionChanged: (Set<String> newSelection) {
                          setState(() {
                            _halfDayPeriod = newSelection.first;
                          });
                        },
                        style: ButtonStyle(
                          backgroundColor: WidgetStateProperty.resolveWith<Color>((Set<WidgetState> states) {
                            if (states.contains(WidgetState.selected)) return primaryColor.withValues(alpha: 0.3);
                            return Colors.transparent;
                          }),
                          foregroundColor: WidgetStateProperty.resolveWith<Color>((Set<WidgetState> states) {
                            if (states.contains(WidgetState.selected)) return primaryColor;
                            return Colors.white70;
                          }),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const Divider(),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(_isHalfDay ? 'Date' : 'Duration'),
              subtitle: Text(_isHalfDay 
                  ? DateFormat('dd MMM yyyy').format(_startDate)
                  : '${DateFormat('dd MMM').format(_startDate)} to ${DateFormat('dd MMM yyyy').format(_endDate)}'),
              trailing: const Icon(Icons.calendar_month_outlined),
              onTap: _isHalfDay ? _selectSingleDate : _selectDateRange,
            ),
            const Divider(),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Leave Type'),
                if (_selectedType == LeaveType.casual && _clBalance != null)
                   Text(
                     'Remaining CL: ${_clBalance!.toInt()}',
                     style: GoogleFonts.outfit(
                       color: _clBalance! < requestedDays ? Colors.red : Colors.green,
                       fontWeight: FontWeight.bold,
                       fontSize: 12,
                     ),
                   ),
              ],
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<LeaveType>(
              initialValue: _selectedType,
              items: _activePolicies.where((p) {
                if (_userGender == 'male' && p.leaveType == 'maternity') return false;
                if (_userGender == 'female' && p.leaveType == 'paternity') return false;
                return true;
              }).map<DropdownMenuItem<LeaveType>>((p) {
                final type = LeaveType.values.firstWhere(
                  (e) => e.toString().split('.').last == p.leaveType,
                  orElse: () => LeaveType.other,
                );
                String label = p.displayName.toUpperCase();
                if (p.leaveType == 'unpaid_emergency') label = "UNPAID / EMERGENCY LEAVE";
                return DropdownMenuItem<LeaveType>(value: type, child: Text(label));
              }).toList(),
              onChanged: (v) => setState(() => _selectedType = v!),
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            if (_selectedType == LeaveType.unpaid_emergency) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.redAccent.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Note: This leave is unpaid and will result in a salary deduction even if approved by the administration.',
                        style: GoogleFonts.outfit(color: Colors.redAccent, fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (_selectedType == LeaveType.maternity || _selectedType == LeaveType.paternity) ...[
              const SizedBox(height: 24),
              Text('Document Proof (Required)', 
                style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 12),
              InkWell(
                onTap: _pickFile,
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.upload_file_rounded, color: primaryColor),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _selectedFile != null ? _selectedFile!.path.split('/').last.split('\\').last : 'Upload proof document (PDF/Image)',
                          style: GoogleFonts.outfit(color: _selectedFile != null ? Colors.white : Colors.white38, fontSize: 13),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (_selectedFile != null)
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.redAccent, size: 18),
                          onPressed: () => setState(() => _selectedFile = null),
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            const Text('Reason for Leave'),
            const SizedBox(height: 8),
            TextField(
              controller: _reasonController,
              maxLines: 4,
              decoration: InputDecoration(
                hintText: 'Describe the necessity for this leave...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 48),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submitRequest,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: _isLoading 
                    ? const CircularProgressIndicator(color: Colors.white)
                    : const Text('SUBMIT LEAVE REQUEST'),
              ),
            ),
          ],
            ),
          ),
        ),
      ],
    );
  }
}
