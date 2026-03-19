// ignore_for_file: use_build_context_synchronously, unawaited_futures

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/navigation/app_navigation_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/services/notification_service.dart';
import '../../data/repositories/attendance_repository.dart';
import 'package:intl/intl.dart';

class AdminAttendanceCorrectionReviewScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const AdminAttendanceCorrectionReviewScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<AdminAttendanceCorrectionReviewScreen> createState() => _AdminAttendanceCorrectionReviewScreenState();
}

class _AdminAttendanceCorrectionReviewScreenState extends ConsumerState<AdminAttendanceCorrectionReviewScreen> {
  final _supabase = Supabase.instance.client;
  final _attendanceRepo = AttendanceRepository();
  late Stream<List<Map<String, dynamic>>> _correctionsStream;
  final Map<String, Map<String, dynamic>> _profilesById = {};
  final Set<String> _pendingProfileIds = {};
  StreamSubscription<List<Map<String, dynamic>>>? _correctionsSubscription;

  @override
  void initState() {
    super.initState();
    _setupStream();
  }

  void _setupStream() {
    _correctionsStream = _supabase
        .from('attendance_corrections')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .asBroadcastStream();
    _correctionsSubscription?.cancel();
    _correctionsSubscription = _correctionsStream.listen((requests) {
      unawaited(_primeProfiles(requests));
    });
  }

  void _refreshData() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _correctionsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _primeProfiles(List<Map<String, dynamic>> requests) async {
    final missingIds = requests
        .map((request) => request['user_id']?.toString())
        .whereType<String>()
        .where((id) => id.isNotEmpty && !_profilesById.containsKey(id) && !_pendingProfileIds.contains(id))
        .toSet()
        .toList();

    if (missingIds.isEmpty) return;

    _pendingProfileIds.addAll(missingIds);
    try {
      final profiles = await _supabase
          .from('profiles')
          .select('id, full_name')
          .inFilter('id', missingIds);

      if (!mounted) return;
      setState(() {
        for (final profile in profiles) {
          final id = profile['id']?.toString();
          if (id != null && id.isNotEmpty) {
            _profilesById[id] = Map<String, dynamic>.from(profile);
          }
        }
      });
    } catch (e) {
      debugPrint('Error preloading correction profiles: $e');
    } finally {
      _pendingProfileIds.removeAll(missingIds);
    }
  }

  Future<void> _processCorrection(
      Map<String, dynamic> correction, String newStatus, String? remarks,
      {String? loginTime, String? logoutTime}) async {
    final bool isApproved = newStatus == 'approved';

    try {
      // 1. Update Correction Request
      await _supabase.from('attendance_corrections').update({
        'status': newStatus,
        'admin_remarks': remarks,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', correction['id']);

      if (isApproved) {
        // 2. Update actual Attendance Record with adjusted times
        final updateData = <String, dynamic>{
          'status': correction['requested_status'],
          'correction_status': 'approved',
        };
        if (loginTime != null && loginTime.isNotEmpty) {
          final dateStr = correction['request_date']; // Expect "YYYY-MM-DD"
          try {
            final dt = DateTime.parse('${dateStr}T$loginTime:00');
            updateData['check_in'] = dt.toUtc().toIso8601String();
          } catch (e) {
            debugPrint('Error parsing login time: $e');
          }
        }
        if (logoutTime != null && logoutTime.isNotEmpty) {
          final dateStr = correction['request_date'];
          try {
            final dt = DateTime.parse('${dateStr}T$logoutTime:00');
            updateData['check_out'] = dt.toUtc().toIso8601String();
          } catch (e) {
            debugPrint('Error parsing logout time: $e');
          }
        }
        await _supabase.from('attendance').update(updateData).eq('id', correction['attendance_id']);
      } else {
        await _supabase.from('attendance').update({
          'correction_status': 'rejected',
        }).eq('id', correction['attendance_id']);
      }

      // 3. Notify Teacher
      await NotificationService().notifyUser(
        userId: correction['user_id'],
        title: 'Attendance Correction ${newStatus.toUpperCase()}',
        message: 'Your correction request for ${correction['request_date']} has been $newStatus. ${remarks != null && remarks.isNotEmpty ? "Remarks: $remarks" : ""}',
        type: 'attendance_correction_decision',
      );

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Correction $newStatus successfully'), backgroundColor: isApproved ? Colors.green : Colors.red),
      );
      _refreshData();
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  Future<void> _selectTime(BuildContext context, TimeOfDay initialTime, Function(String) onTimeSelected) async {
    final TimeOfDay? picked = await showTimePicker(
      context: context,
      initialTime: initialTime,
      builder: (context, child) {
        return Theme(
          data: ThemeData.dark().copyWith(
            colorScheme: ColorScheme.dark(
              primary: Theme.of(context).colorScheme.primary,
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      final formattedTime = '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
      onTimeSelected(formattedTime);
    }
  }

  void _showActionDialog(Map<String, dynamic> correction, bool approve) {
    final remarksController = TextEditingController();
    
    String? currentLoginTime;
    String? currentLogoutTime;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setStateBuilder) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1A1210),
            title: Text(
              approve ? 'Approve & Adjust Correction' : 'Reject Correction',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (approve) ...[
                    Text('Adjust the final Log In and Log Out times before approving. Leave blank to keep existing data.', style: GoogleFonts.outfit(fontSize: 12, color: Colors.white60)),
                    const SizedBox(height: 16),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Adjust Log In Time', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
                      subtitle: Text(currentLoginTime ?? 'Not set', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
                      trailing: const Icon(Icons.access_time_rounded, color: Colors.white54),
                      onTap: () {
                        _selectTime(context, TimeOfDay.now(), (selectedTime) {
                          setStateBuilder(() => currentLoginTime = selectedTime);
                        });
                      },
                    ),
                    const Divider(color: Colors.white12),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Adjust Log Out Time', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
                      subtitle: Text(currentLogoutTime ?? 'Not set', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
                      trailing: const Icon(Icons.access_time_rounded, color: Colors.white54),
                      onTap: () {
                        _selectTime(context, TimeOfDay.now(), (selectedTime) {
                          setStateBuilder(() => currentLogoutTime = selectedTime);
                        });
                      },
                    ),
                    const SizedBox(height: 16),
                  ],
                  TextField(
                    controller: remarksController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Admin remarks...',
                      hintStyle: const TextStyle(color: Colors.white54),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
              ElevatedButton(
                onPressed: () {
                  _processCorrection(
                    correction,
                    approve ? 'approved' : 'rejected',
                    remarksController.text,
                    loginTime: approve ? currentLoginTime : null,
                    logoutTime: approve ? currentLogoutTime : null,
                  );
                  Navigator.pop(context);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: approve ? Colors.green.withValues(alpha: 0.2) : Colors.red.withValues(alpha: 0.2),
                  foregroundColor: approve ? Colors.greenAccent : Colors.redAccent,
                  elevation: 0,
                  side: BorderSide(color: approve ? Colors.green.withValues(alpha: 0.5) : Colors.red.withValues(alpha: 0.5)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                child: Text(approve ? 'Approve' : 'Reject'),
              ),
            ],
          );
        }
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
                'Attendance Corrections', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: _correctionsStream,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
                  final requests = snapshot.data ?? [];

                  if (requests.isEmpty) {
                    return Center(child: Text('No correction requests found', style: GoogleFonts.outfit(color: Colors.grey)));
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: requests.length,
                    itemBuilder: (context, index) {
                      final req = requests[index];
                      final status = req['status']?.toString().toUpperCase() ?? 'PENDING';
                      final name = _profilesById[req['user_id']?.toString()]?['full_name'] ?? 'Loading...';

                      return Card(
                        margin: const EdgeInsets.only(bottom: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(name, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16)),
                                  _buildStatusChip(status),
                                ],
                              ),
                              const SizedBox(height: 12),
                              _DetailRow(label: 'Date', value: req['request_date']),
                              _DetailRow(label: 'Reason', value: req['reason']),
                              _DetailRow(label: 'Original', value: req['original_status'].toString().toUpperCase()),
                              _DetailRow(label: 'Requested', value: req['requested_status'].toString().toUpperCase()),
                              
                              if (status == 'PENDING') ...[
                                const Divider(height: 32),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed: () => _showActionDialog(req, false),
                                        style: OutlinedButton.styleFrom(foregroundColor: Colors.red, side: const BorderSide(color: Colors.red)),
                                        child: const Text('Reject'),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: () => _showActionDialog(req, true),
                                        style: ElevatedButton.styleFrom(backgroundColor: Colors.green, foregroundColor: Colors.white),
                                        child: const Text('Approve'),
                                      ),
                                    ),
                                  ],
                                ),
                              ] else if (req['admin_remarks'] != null) ...[
                                const Divider(height: 24),
                                Text('Remarks: ${req['admin_remarks']}', style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic)),
                              ],
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              Positioned(
                right: 16,
                bottom: 16,
                child: _buildManualEntryFab(),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildManualEntryFab() {
    return FloatingActionButton.extended(
      onPressed: _showManualEntryDialog,
      backgroundColor: Colors.orangeAccent,
      icon: const Icon(Icons.add_task_rounded, color: Colors.black),
      label: Text('Manual Entry', style: GoogleFonts.outfit(color: Colors.black, fontWeight: FontWeight.bold)),
    );
  }

  void _showManualEntryDialog() async {
    final profilesRes = await _supabase.from('profiles').select('id, full_name').neq('role', 'admin');
    final teachers = List<Map<String, dynamic>>.from(profilesRes as List);
    
    if (!mounted) return;

    String? selectedTeacherId;
    DateTime selectedDate = DateTime.now();
    String selectedStatus = 'present';
    final reasonController = TextEditingController();
    DateTime? checkIn;
    DateTime? checkOut;
    bool isProcessing = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isPresentOrHalf = selectedStatus == 'present' || selectedStatus == 'half_day';
          
          return AlertDialog(
            backgroundColor: const Color(0xFF1A1210),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
            title: Text('Manual Attendance Entry', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    dropdownColor: const Color(0xFF241512),
                    initialValue: selectedTeacherId,
                    hint: Text('Select Staff', style: GoogleFonts.outfit(color: Colors.white38)),
                    items: teachers.map((t) => DropdownMenuItem(value: t['id'] as String, child: Text(t['full_name'] ?? 'Unknown', style: GoogleFonts.outfit(color: Colors.white)))).toList(),
                    onChanged: (v) => setDialogState(() => selectedTeacherId = v),
                    decoration: _inputDecoration('Staff Member', Icons.person_outline),
                  ),
                  const SizedBox(height: 16),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: selectedDate,
                        firstDate: DateTime(2024),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) setDialogState(() => selectedDate = picked);
                    },
                    child: _displayField('Date', DateFormat('dd MMM yyyy').format(selectedDate), Icons.calendar_today_rounded),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    dropdownColor: const Color(0xFF241512),
                    initialValue: selectedStatus,
                    items: ['present', 'absent', 'half_day', 'late'].map((s) => DropdownMenuItem(value: s, child: Text(s.toUpperCase(), style: GoogleFonts.outfit(color: Colors.white)))).toList(),
                    onChanged: (v) => setDialogState(() => selectedStatus = v!),
                    decoration: _inputDecoration('Status', Icons.check_circle_outline),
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
                                  checkIn = DateTime(selectedDate.year, selectedDate.month, selectedDate.day, picked.hour, picked.minute);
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
                                  checkOut = DateTime(selectedDate.year, selectedDate.month, selectedDate.day, picked.hour, picked.minute);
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
                    decoration: _inputDecoration('Reason/Remarks', Icons.edit_note_rounded),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: isProcessing ? null : () => Navigator.pop(ctx), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: Colors.orangeAccent, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                onPressed: isProcessing ? null : () async {
                  if (selectedTeacherId == null || reasonController.text.isEmpty) {
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select staff and provide a reason.')));
                    return;
                  }

                  setDialogState(() => isProcessing = true);
                  try {
                    await _attendanceRepo.updateAttendanceRecord(
                      userId: selectedTeacherId!,
                      date: DateFormat('yyyy-MM-dd').format(selectedDate),
                      newStatus: selectedStatus,
                      reason: reasonController.text,
                      manualCheckIn: checkIn,
                      manualCheckOut: checkOut,
                    );
                    if (context.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Attendance updated successfully.'), backgroundColor: Colors.green));
                      _refreshData();
                    }
                  } catch (e) {
                    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
                  } finally {
                    setDialogState(() => isProcessing = false);
                  }
                },
                child: isProcessing 
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text('SAVE RECORD', style: GoogleFonts.outfit(color: Colors.black, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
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

  Widget _displayField(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.orangeAccent, size: 20),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10)),
              Text(value, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            ],
          ),
        ],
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

  Widget _buildStatusChip(String status) {
    Color color = Colors.orange;
    if (status == 'APPROVED') color = Colors.green;
    if (status == 'REJECTED') color = Colors.red;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
      child: Text(status, style: GoogleFonts.outfit(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          SizedBox(width: 80, child: Text('$label:', style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey))),
          Expanded(child: Text(value, style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w500))),
        ],
      ),
    );
  }
}
