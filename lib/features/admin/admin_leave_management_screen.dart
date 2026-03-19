// ignore_for_file: use_build_context_synchronously

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/navigation/app_navigation_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/models/leave_model.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/services/access_control_service.dart';
import 'package:url_launcher/url_launcher.dart';

class AdminLeaveManagementScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const AdminLeaveManagementScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<AdminLeaveManagementScreen> createState() => _AdminLeaveManagementScreenState();
}

class _AdminLeaveManagementScreenState extends ConsumerState<AdminLeaveManagementScreen> {
  final _leaveRepo = LeaveRepository();
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  final Set<String> _selectedLeaveIds = {};
  final Map<String, Map<String, dynamic>> _profilesById = {};
  final Set<String> _pendingProfileIds = {};
  bool _isSelectionMode = false;

  late final Stream<List<Map<String, dynamic>>> _leaveRequestsStream;
  StreamSubscription<List<Map<String, dynamic>>>? _leaveRequestsSubscription;

  bool get _canEditStaffIntel => _access.currentUserCanEdit('Staff Intel');
  bool get _canDeleteStaffIntel => _access.currentUserCanDelete('Staff Intel');

  @override
  void initState() {
    super.initState();
    _leaveRequestsStream = _supabase
        .from('leave_requests')
        .stream(primaryKey: ['id'])
        .asBroadcastStream();
    _leaveRequestsSubscription = _leaveRequestsStream.listen((leaves) {
      unawaited(_primeProfiles(leaves));
    });
  }

  @override
  void dispose() {
    _leaveRequestsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _primeProfiles(List<Map<String, dynamic>> leaves) async {
    final missingIds = leaves
        .map((leave) => leave['user_id']?.toString())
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
      debugPrint('Error preloading leave profiles: $e');
    } finally {
      _pendingProfileIds.removeAll(missingIds);
    }
  }

  Future<void> _handleAction(String leaveId, LeaveStatus status) async {
    if (!_canEditStaffIntel) return;
    final remarksController = TextEditingController();
    bool isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1A1210),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Text(
              '${status == LeaveStatus.approved ? "Approve" : "Reject"} Leave',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
            ),
            content: TextField(
              controller: remarksController,
              enabled: !isSubmitting,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Add remarks (optional)',
                hintStyle: const TextStyle(color: Colors.white38),
                fillColor: Colors.white.withValues(alpha: 0.05),
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.pop(context),
                child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey)),
              ),
              ElevatedButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        setDialogState(() => isSubmitting = true);
                        try {
                          final adminId = Supabase.instance.client.auth.currentUser!.id;
                          await _leaveRepo.updateLeaveStatus(
                            leaveId: leaveId,
                            status: status,
                            remarks: remarksController.text,
                            adminId: adminId,
                          );
                          if (context.mounted) {
                            Navigator.pop(context);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Leave request ${status.name} successfully'),
                                backgroundColor: status == LeaveStatus.approved ? Colors.green : Colors.red,
                              ),
                            );
                            
                            // Auto-clear notification for this admin
                            try {
                              await _supabase.from('notifications')
                                  .update({'is_read': true})
                                  .eq('user_id', adminId)
                                  .eq('type', 'leave')
                                  .eq('is_read', false);
                            } catch (_) {}
                          }
                        } catch (e) {
                          if (context.mounted) {
                            setDialogState(() => isSubmitting = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Error: ${e.toString()}'), backgroundColor: Colors.red),
                            );
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: status == LeaveStatus.approved ? Colors.green : Colors.red,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: isSubmitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Confirm'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _handleBulkAction(LeaveStatus status) async {
    if (!_canEditStaffIntel) return;
    if (_selectedLeaveIds.isEmpty) return;
    final remarksController = TextEditingController();
    bool isSubmitting = false;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1A1210),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: Text(
              '${status == LeaveStatus.approved ? "Approve" : "Reject"} ${_selectedLeaveIds.length} Requests',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
            ),
            content: TextField(
              controller: remarksController,
              enabled: !isSubmitting,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Add bulk remarks (optional)',
                hintStyle: const TextStyle(color: Colors.white38),
                fillColor: Colors.white.withValues(alpha: 0.05),
                filled: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
            ),
            actions: [
              TextButton(
                onPressed: isSubmitting ? null : () => Navigator.pop(context),
                child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey)),
              ),
              ElevatedButton(
                onPressed: isSubmitting
                    ? null
                    : () async {
                        setDialogState(() => isSubmitting = true);
                        try {
                          final adminId = Supabase.instance.client.auth.currentUser!.id;
                          await _leaveRepo.updateLeavesStatusBulk(
                            leaveIds: _selectedLeaveIds.toList(),
                            status: status,
                            remarks: remarksController.text,
                            adminId: adminId,
                          );
                          if (context.mounted) {
                            final count = _selectedLeaveIds.length;
                            Navigator.pop(context);
                            setState(() {
                              _selectedLeaveIds.clear();
                              _isSelectionMode = false;
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('$count requests ${status.name} successfully'),
                                backgroundColor: status == LeaveStatus.approved ? Colors.green : Colors.red,
                              ),
                            );
                          }
                        } catch (e) {
                          if (context.mounted) {
                            setDialogState(() => isSubmitting = false);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text('Error: ${e.toString()}'), backgroundColor: Colors.red),
                            );
                          }
                        }
                      },
                style: ElevatedButton.styleFrom(
                  backgroundColor: status == LeaveStatus.approved ? Colors.green : Colors.red,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                child: isSubmitting
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Text('Confirm'),
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.showAppBar) return _buildBody(context);
    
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
              Expanded(
                child: Text(
                  _isSelectionMode ? '${_selectedLeaveIds.length} Selected' : 'Leave Management', 
                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              if (_isSelectionMode)
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() {
                    _isSelectionMode = false;
                    _selectedLeaveIds.clear();
                  }),
                ),
            ],
          ),
        ),
        Expanded(
          child: Scaffold(
            backgroundColor: Colors.transparent,
            bottomNavigationBar: (_selectedLeaveIds.isEmpty || !_canEditStaffIntel) ? null : SafeArea(
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF1A1210),
                  boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 10)],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _handleBulkAction(LeaveStatus.rejected),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red,
                          side: const BorderSide(color: Colors.red),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text('Bulk Reject', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _handleBulkAction(LeaveStatus.approved),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text('Bulk Approve', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            body: _buildBody(context),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
        stream: _leaveRequestsStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, color: Colors.red, size: 48),
                  const SizedBox(height: 16),
                  const Text('Error loading leaves', style: TextStyle(color: Colors.redAccent)),
                ],
              ),
            );
          }

          final leaves = (snapshot.data ?? [])
            ..sort((a, b) => (b['applied_at'] ?? '').compareTo(a['applied_at'] ?? ''));
          
          if (leaves.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.event_busy_rounded, size: 64, color: Colors.white10),
                  const SizedBox(height: 16),
                  Text('No leave requests found', style: GoogleFonts.outfit(color: Colors.white24)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: leaves.length,
            itemBuilder: (context, index) {
              final leave = leaves[index];
              final String status = leave['status'] ?? 'pending';
              final String leaveId = leave['id'];
              final String? userId = leave['user_id'];
              
              if (userId == null) return const SizedBox.shrink();
              final fullName = _profilesById[userId]?['full_name'] ?? 'Loading...';
              final bool isHalfDay = leave['is_half_day'] ?? false;
              final dateText = isHalfDay
                  ? leave['start_date']
                  : '${leave['start_date']} to ${leave['end_date']}';

              return Card(
                margin: const EdgeInsets.only(bottom: 16),
                color: const Color(0xFF231815),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              if (status == 'pending' && _canEditStaffIntel)
                                Checkbox(
                                  value: _selectedLeaveIds.contains(leaveId),
                                  onChanged: (val) {
                                    setState(() {
                                      if (val == true) {
                                        _selectedLeaveIds.add(leaveId);
                                        _isSelectionMode = true;
                                      } else {
                                        _selectedLeaveIds.remove(leaveId);
                                        if (_selectedLeaveIds.isEmpty) _isSelectionMode = false;
                                      }
                                    });
                                  },
                                  activeColor: Colors.green,
                                  side: const BorderSide(color: Colors.white38),
                                ),
                              Text(fullName, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white)),
                            ],
                          ),
                          _buildStatusBadge(status),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _InfoRow(icon: Icons.calendar_today_rounded, text: dateText),
                      const SizedBox(height: 4),
                      _InfoRow(
                        icon: Icons.category_rounded,
                        text: 'Type: ${leave['leave_type'].toString().toUpperCase()}${isHalfDay ? " (HALF DAY)" : ""}',
                      ),
                      const SizedBox(height: 12),
                      Text(leave['reason'] ?? 'No reason provided', style: GoogleFonts.outfit(color: Colors.white, fontSize: 14)),
                      if (leave['document_url'] != null) ...[
                        const SizedBox(height: 16),
                        InkWell(
                          onTap: () async {
                            final path = leave['document_url'].toString();
                            String urlToLaunch = path;
                            if (!path.startsWith('http')) {
                              final signedUrl = await _leaveRepo.getSignedUrl(path);
                              if (signedUrl.isNotEmpty) {
                                urlToLaunch = signedUrl;
                              } else {
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Error generating secure link.')),
                                );
                                return;
                              }
                            }

                            final uri = Uri.parse(urlToLaunch);
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            }
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.blue.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: Colors.blue.withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.description_outlined, color: Colors.blue, size: 16),
                                const SizedBox(width: 8),
                                Text('View Document Proof', style: GoogleFonts.outfit(color: Colors.blue, fontSize: 13, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
                      ],
                      if (status == 'pending' && _canEditStaffIntel) ...[
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () => _handleAction(leaveId, LeaveStatus.rejected),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.red,
                                  side: const BorderSide(color: Colors.red),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                child: Text('Reject', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: () => _handleAction(leaveId, LeaveStatus.approved),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: Colors.green,
                                  foregroundColor: Colors.white,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                child: Text('Approve', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        if (leave['admin_remarks'] != null) ...[
                          const Divider(color: Colors.white10, height: 24),
                          Text('Admin Remarks:', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
                          Text(leave['admin_remarks'], style: GoogleFonts.outfit(color: Colors.white70, fontSize: 14, fontStyle: FontStyle.italic)),
                        ],
                        const SizedBox(height: 16),
                        if (_canEditStaffIntel || _canDeleteStaffIntel)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (_canEditStaffIntel)
                                TextButton.icon(
                                  onPressed: () => _handleAction(leaveId, status == 'approved' ? LeaveStatus.rejected : LeaveStatus.approved),
                                  icon: const Icon(Icons.edit_note_rounded, color: Colors.blueAccent, size: 18),
                                  label: Text('Edit Status to ${status == 'approved' ? 'REJECT' : 'APPROVE'}', style: GoogleFonts.outfit(color: Colors.blueAccent, fontSize: 13, fontWeight: FontWeight.bold)),
                                ),
                              if (_canDeleteStaffIntel)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                                  tooltip: 'Delete Record',
                                  onPressed: () => _showDeleteDialog(leaveId, fullName),
                                ),
                            ],
                          ),
                      ],
                    ],
                  ),
                ),
              );
            },
          );
        },
      );
  }

  Widget _buildStatusBadge(String status) {
    Color color;
    switch (status) {
      case 'approved': color = Colors.green; break;
      case 'rejected': color = Colors.red; break;
      case 'cancelled': color = Colors.grey; break;
      default: color = Colors.orange;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
      child: Text(status.toUpperCase(), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  void _showDeleteDialog(String leaveId, String teacherName) {
    if (!_canDeleteStaffIntel) return;
    bool isDeleting = false;
    unawaited(showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF160D0B),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
            title: Text('Delete Leave Record?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
            content: Text('Are you sure you want to completely delete this leave record for $teacherName? If this was previously approved, any deducted balances will be restored and auto-generated attendance records will be removed. This cannot be undone.', 
              style: GoogleFonts.outfit(color: Colors.white70)),
            actions: [
              TextButton(
                onPressed: isDeleting ? null : () => Navigator.pop(ctx), 
                child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38))
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.redAccent, 
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
                ),
                onPressed: isDeleting ? null : () async {
                  setDialogState(() => isDeleting = true);
                  try {
                    await _leaveRepo.deleteLeaveRequest(leaveId, _supabase.auth.currentUser!.id);
                    if (context.mounted) {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Leave record successfully deleted and balances restored.'), backgroundColor: Colors.green)
                      );
                    }
                  } catch (e) {
                    if (mounted) {
                      setDialogState(() => isDeleting = false);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red)
                      );
                    }
                  }
                },
                child: isDeleting 
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text('DELETE', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        }
      )
    ));
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String text;

  const _InfoRow({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 8),
        Text(text, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
      ],
    );
  }
}
