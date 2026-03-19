import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../data/repositories/leave_repository.dart';
import '../../../core/utils/responsive_util.dart';

class LeaveManagementDialog extends StatefulWidget {
  final DateTime date;
  final List<Map<String, dynamic>> leaves;

  const LeaveManagementDialog({
    super.key,
    required this.date,
    required this.leaves,
  });

  @override
  State<LeaveManagementDialog> createState() => _LeaveManagementDialogState();
}

class _LeaveManagementDialogState extends State<LeaveManagementDialog> {
  final _leaveRepo = LeaveRepository();
  bool _isDeleting = false;
  Map<String, String> _userNames = {};

  @override
  void initState() {
    super.initState();
    _fetchUserNames();
  }

  Future<void> _fetchUserNames() async {
    final userIds = widget.leaves.map((l) => l['user_id'] as String).toSet().toList();
    if (userIds.isEmpty) return;

    try {
      final res = await Supabase.instance.client
          .from('profiles')
          .select('id, full_name')
          .inFilter('id', userIds);
      
      final Map<String, String> names = {};
      for (var row in (res as List)) {
        names[row['id']] = row['full_name'];
      }
      
      if (mounted) setState(() => _userNames = names);
    } catch (e) {
      debugPrint('Error fetching user names: $e');
    }
  }

  void _onDelete(String leaveId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF160D0B),
        title: Text('Confirm Deletion', style: GoogleFonts.outfit(color: Colors.white)),
        content: Text('Are you sure you want to delete this leave request? Attendance logs and balances will be reverted.', 
          style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('CANCEL')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true), 
            child: const Text('DELETE', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    setState(() => _isDeleting = true);
    try {
      await _leaveRepo.deleteLeaveRequest(leaveId, Supabase.instance.client.auth.currentUser!.id);
      if (mounted) {
        Navigator.pop(context); // Close management dialog
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Leave request deleted successfully'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        String msg = e.toString();
        if (msg.contains('Exception:')) msg = msg.split('Exception:').last.trim();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $msg'), 
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF160D0B),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
      title: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Manage Leaves',
                  style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  DateFormat('dd MMMM yyyy').format(widget.date),
                  style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: const Icon(Icons.close, color: Colors.white38),
          ),
        ],
      ),
      content: SizedBox(
        width: ResponsiveUtil.dialogMaxWidth(context, preferred: 400),
        child: _isDeleting 
            ? const SizedBox(height: 100, child: Center(child: CircularProgressIndicator(color: Color(0xFFF2A23A))))
            : widget.leaves.isEmpty 
                ? Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text('No leaves found for this date.', style: GoogleFonts.outfit(color: Colors.white38)),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: widget.leaves.length,
                    itemBuilder: (ctx, i) {
                      final l = widget.leaves[i];
                      final name = _userNames[l['user_id']] ?? 'Loading...';
                      final type = (l['leave_type'] as String).toUpperCase();
                      
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(name, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF2A23A).withValues(alpha: 0.2),
                                          borderRadius: BorderRadius.circular(4),
                                        ),
                                        child: Text(type, style: GoogleFonts.outfit(color: const Color(0xFFF2A23A), fontSize: 10, fontWeight: FontWeight.bold)),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          l['reason'] ?? 'No reason provided',
                                          style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () => _onDelete(l['id']),
                              icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                              tooltip: 'Delete Leave',
                            ),
                          ],
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}
