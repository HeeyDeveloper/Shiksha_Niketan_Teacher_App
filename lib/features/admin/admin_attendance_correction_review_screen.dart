import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class AdminAttendanceCorrectionReviewScreen extends StatefulWidget {
  const AdminAttendanceCorrectionReviewScreen({super.key});

  @override
  State<AdminAttendanceCorrectionReviewScreen> createState() => _AdminAttendanceCorrectionReviewScreenState();
}

class _AdminAttendanceCorrectionReviewScreenState extends State<AdminAttendanceCorrectionReviewScreen> {
  final _supabase = Supabase.instance.client;

  Future<void> _processCorrection(Map<String, dynamic> correction, String newStatus, String? remarks) async {
    final bool isApproved = newStatus == 'approved';
    
    try {
      // 1. Update Correction Request
      await _supabase.from('attendance_corrections').update({
        'status': newStatus,
        'admin_remarks': remarks,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', correction['id']);

      if (isApproved) {
        // 2. Update actual Attendance Record
        await _supabase.from('attendance').update({
          'status': correction['requested_status'],
          'correction_status': 'approved',
        }).eq('id', correction['attendance_id']);
      } else {
        await _supabase.from('attendance').update({
          'correction_status': 'rejected',
        }).eq('id', correction['attendance_id']);
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Correction $newStatus successfully'), backgroundColor: isApproved ? Colors.green : Colors.red),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
      }
    }
  }

  void _showActionDialog(Map<String, dynamic> correction, bool approve) {
    final remarksController = TextEditingController();
    final primaryColor = Theme.of(context).colorScheme.primary;

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(approve ? 'Approve Correction' : 'Reject Correction', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: remarksController,
          decoration: InputDecoration(hintText: 'Admin remarks...', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              _processCorrection(correction, approve ? 'approved' : 'rejected', remarksController.text);
              Navigator.pop(context);
            },
            style: ElevatedButton.styleFrom(backgroundColor: approve ? Colors.green : Colors.red, foregroundColor: Colors.white),
            child: Text(approve ? 'Approve' : 'Reject'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Correction Requests', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _supabase.from('attendance_corrections').stream(primaryKey: ['id']).order('created_at', ascending: false),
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
              
              return FutureBuilder<Map<String, dynamic>>(
                future: _supabase.from('profiles').select('full_name').eq('id', req['user_id']).single(),
                builder: (context, prof) {
                  final name = prof.data?['full_name'] ?? 'Loading...';
                  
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
          );
        },
      ),
    );
  }

  Widget _buildStatusChip(String status) {
    Color color = Colors.orange;
    if (status == 'APPROVED') color = Colors.green;
    if (status == 'REJECTED') color = Colors.red;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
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
