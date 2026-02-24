import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/models/leave_model.dart';
import '../../data/repositories/leave_repository.dart';

class LeaveStatusScreen extends StatefulWidget {
  const LeaveStatusScreen({super.key});

  @override
  State<LeaveStatusScreen> createState() => _LeaveStatusScreenState();
}

class _LeaveStatusScreenState extends State<LeaveStatusScreen> {
  final _supabase = Supabase.instance.client;

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final userId = _supabase.auth.currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: Text('My Leave Requests', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        elevation: 0,
      ),
      body: userId == null 
          ? const Center(child: Text('User not logged in'))
          : StreamBuilder<List<Map<String, dynamic>>>(
              stream: _supabase
                  .from('leave_requests')
                  .stream(primaryKey: ['id'])
                  .eq('user_id', userId),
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
      default:
        color = Colors.orange;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}
