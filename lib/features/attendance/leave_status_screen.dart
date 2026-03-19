// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../data/repositories/leave_repository.dart';

class LeaveStatusScreen extends StatefulWidget {
  const LeaveStatusScreen({super.key});

  @override
  State<LeaveStatusScreen> createState() => _LeaveStatusScreenState();
}

class _LeaveStatusScreenState extends State<LeaveStatusScreen> {
  final _supabase = Supabase.instance.client;
  final _leaveRepo = LeaveRepository();
  bool _isProcessing = false;
  late final String? _userId;
  late final Stream<List<Map<String, dynamic>>>? _myLeavesStream;

  @override
  void initState() {
    super.initState();
    _userId = _supabase.auth.currentUser?.id;
    _myLeavesStream = _userId == null
        ? null
        : _supabase
            .from('leave_requests')
            .stream(primaryKey: ['id'])
            .eq('user_id', _userId!)
            .asBroadcastStream();
  }

  Future<void> _cancelLeave(String leaveId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF160D0B),
        title: Text('Cancel Leave Request?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        content: Text('Are you sure you want to cancel this pending leave request?', style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('NO', style: GoogleFonts.outfit(color: Colors.white38)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: Text('CANCEL REQUEST', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isProcessing = true);
      try {
        await _leaveRepo.cancelLeaveRequest(leaveId);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Leave request cancelled successfully.')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: ${e.toString()}')),
          );
        }
      } finally {
        if (mounted) setState(() => _isProcessing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('My Leave Requests', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        elevation: 0,
      ),
      body: _userId == null 
          ? const Center(child: Text('User not logged in'))
          : StreamBuilder<List<Map<String, dynamic>>>(
              stream: _myLeavesStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }

                final myLeaves = (snapshot.data ?? [])
                  ..sort((a, b) => (b['applied_at'] ?? '').compareTo(a['applied_at'] ?? ''));
                
                if (myLeaves.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.event_busy_rounded, size: 64, color: Colors.white10),
                        const SizedBox(height: 16),
                        Text('No leave applications found', style: GoogleFonts.outfit(color: Colors.white24)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: myLeaves.length,
                  itemBuilder: (context, index) {
                    final data = myLeaves[index];
                    // Convert map data back to model for the helper methods if needed, 
                    // or just use map keys directly. Direct usage is simpler for streams.
                    final status = data['status'] ?? 'pending';
                    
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
                                Text(
                                  data['leave_type'].toString().toUpperCase(),
                                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: primaryColor),
                                ),
                                _buildStatusBadge(status),
                              ],
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                const Icon(Icons.calendar_today_outlined, size: 14, color: Colors.white54),
                                const SizedBox(width: 8),
                                Text(
                                  '${data['start_date']} to ${data['end_date']}',
                                  style: GoogleFonts.outfit(fontSize: 14, color: Colors.white70),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Reason: ${data['reason']}',
                              style: GoogleFonts.outfit(fontSize: 13, color: Colors.white54),
                            ),
                            if (data['admin_remarks'] != null && data['admin_remarks'].toString().isNotEmpty) ...[
                              const Divider(color: Colors.white10, height: 24),
                              Text(
                                'Admin Remarks:',
                                style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.orangeAccent),
                              ),
                              const SizedBox(height: 4),
                                Text(
                                  data['admin_remarks'],
                                  style: GoogleFonts.outfit(fontSize: 12, fontStyle: FontStyle.italic, color: Colors.white60),
                                ),
                              ],
                              if (data['document_url'] != null) ...[
                                const Divider(color: Colors.white10, height: 24),
                                Row(
                                  children: [
                                    Text(
                                      'Attachment:',
                                      style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueAccent),
                                    ),
                                    const SizedBox(width: 12),
                                    TextButton.icon(
                                      onPressed: () async {
                                        final path = data['document_url'].toString();
                                        String urlToLaunch = path;
                                        if (!path.startsWith('http')) {
                                          final signedUrl = await _leaveRepo.getSignedUrl(path);
                                          if (signedUrl.isNotEmpty) {
                                            urlToLaunch = signedUrl;
                                          } else {
                                            if (!mounted) return;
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
                                      icon: const Icon(Icons.description_outlined, size: 16, color: Colors.blueAccent),
                                      label: Text(
                                        'VIEW PROOF',
                                        style: GoogleFonts.outfit(color: Colors.blueAccent, fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                      style: TextButton.styleFrom(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                                        side: BorderSide(color: Colors.blueAccent.withValues(alpha: 0.2)),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                              if (status == 'pending') ...[
                                const Divider(color: Colors.white10, height: 24),
                                SizedBox(
                                  width: double.infinity,
                                  child: TextButton.icon(
                                    onPressed: _isProcessing ? null : () => _cancelLeave(data['id']),
                                    icon: const Icon(Icons.cancel_outlined, size: 16, color: Colors.redAccent),
                                    label: Text(
                                      'CANCEL REQUEST',
                                      style: GoogleFonts.outfit(
                                        color: Colors.redAccent,
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                        letterSpacing: 1,
                                      ),
                                    ),
                                    style: TextButton.styleFrom(
                                      padding: const EdgeInsets.symmetric(vertical: 12),
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(8),
                                        side: BorderSide(color: Colors.redAccent.withValues(alpha: 0.2)),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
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
      case 'approved':
        color = Colors.green;
        break;
      case 'rejected':
        color = Colors.red;
        break;
      case 'cancelled':
        color = Colors.white24;
        break;
      default:
        color = Colors.orange;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
