import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/models/leave_model.dart';
import '../../data/repositories/leave_repository.dart';

class AdminLeaveManagementScreen extends StatefulWidget {
  const AdminLeaveManagementScreen({super.key});

  @override
  State<AdminLeaveManagementScreen> createState() => _AdminLeaveManagementScreenState();
}

class _AdminLeaveManagementScreenState extends State<AdminLeaveManagementScreen> {
  final _leaveRepo = LeaveRepository();
  final _supabase = Supabase.instance.client;
  final Set<String> _selectedLeaveIds = {};
  bool _isSelectionMode = false;

  Future<void> _handleAction(String leaveId, LeaveStatus status) async {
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
                fillColor: Colors.white.withOpacity(0.05),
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
                fillColor: Colors.white.withOpacity(0.05),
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
    return Scaffold(
      appBar: AppBar(
        title: Text(_isSelectionMode ? '${_selectedLeaveIds.length} Selected' : 'Leave Management', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        elevation: 0,
        actions: [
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
      bottomNavigationBar: _selectedLeaveIds.isEmpty ? null : SafeArea(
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
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _supabase
            .from('leave_requests')
            .stream(primaryKey: ['id']),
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

              return FutureBuilder<Map<String, dynamic>>(
                future: _supabase.from('profiles').select('full_name').eq('id', userId).single(),
                builder: (context, profileSnapshot) {
                  final fullName = profileSnapshot.data?['full_name'] ?? 'Loading...';
                  
                  return Card(
                    margin: const EdgeInsets.only(bottom: 16),
                    color: const Color(0xFF231815),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
                                  if (status == 'pending')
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
                          _InfoRow(icon: Icons.calendar_today_rounded, text: '${leave['start_date']} to ${leave['end_date']}'),
                          const SizedBox(height: 4),
                          _InfoRow(icon: Icons.category_rounded, text: 'Type: ${leave['leave_type'].toString().toUpperCase()}'),
                          const SizedBox(height: 12),
                          Text('Reason:', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
                          Text(leave['reason'] ?? 'No reason provided', style: GoogleFonts.outfit(color: Colors.white, fontSize: 14)),
                          
                          if (status == 'pending') ...[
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
                          ] else if (leave['admin_remarks'] != null) ...[
                            const Divider(color: Colors.white10, height: 24),
                            Text('Admin Remarks:', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
                            Text(leave['admin_remarks'], style: GoogleFonts.outfit(color: Colors.white70, fontSize: 14, fontStyle: FontStyle.italic)),
                          ],
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color;
    switch (status) {
      case 'approved': color = Colors.green; break;
      case 'rejected': color = Colors.red; break;
      default: color = Colors.orange;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(12)),
      child: Text(status.toUpperCase(), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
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
