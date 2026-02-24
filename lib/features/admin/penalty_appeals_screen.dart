import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/whatsapp_service.dart';

class PenaltyAppealsScreen extends StatefulWidget {
  const PenaltyAppealsScreen({super.key});

  @override
  State<PenaltyAppealsScreen> createState() => _PenaltyAppealsScreenState();
}

class _PenaltyAppealsScreenState extends State<PenaltyAppealsScreen> {
  final _supabase = Supabase.instance.client;

  Future<void> _handleAppeal(Map<String, dynamic> appeal, String decision) async {
    final responseController = TextEditingController();
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${decision.toUpperCase()} Appeal'),
        content: TextField(
          controller: responseController,
          decoration: const InputDecoration(labelText: 'Admin Response/Reason'),
          maxLines: 2,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final reason = responseController.text;
              Navigator.pop(context);
              await _processDecision(appeal, decision, reason);
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }

  Future<void> _processDecision(Map<String, dynamic> appeal, String decision, String reason) async {
    try {
      await _supabase.from('penalty_appeals').update({
        'status': decision,
        'admin_response': reason,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', appeal['id']);

      if (decision == 'approved') {
        // Find next month's salary record to add adjustment
        final DateTime currentMonth = DateTime.parse(appeal['created_at']);
        final nextMonth = DateTime(currentMonth.year, currentMonth.month + 1, 1);
        final nextMonthStr = DateFormat('yyyy-MM-01').format(nextMonth);

        // Fetch or create next month salary record
        final salary = await _supabase.from('salaries')
            .select()
            .eq('user_id', appeal['user_id'])
            .eq('month_year', nextMonthStr)
            .maybeSingle();

        if (salary != null) {
          final double currentAdj = (salary['adjustment_amount'] as num?)?.toDouble() ?? 0.0;
          await _supabase.from('salaries').update({
            'adjustment_amount': currentAdj + (appeal['amount'] as num).toDouble(),
            'adjustment_remarks': 'Refund for approved appeal: ${appeal['id']}',
          }).eq('id', salary['id']);
        } else {
          // If next month record doesn't exist, it will be picked up during its derivation
          // But we should probably look for the active academic year
          final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
          await _supabase.from('salaries').insert({
            'user_id': appeal['user_id'],
            'academic_year_id': activeYear['id'],
            'month_year': nextMonthStr,
            'net_salary': 0, // Base will be calculated later
            'adjustment_amount': (appeal['amount'] as num).toDouble(),
            'adjustment_remarks': 'Refund for approved appeal: ${appeal['id']}',
            'status': 'pending'
          });
        }
      }

      // Rule 6: WhatsApp Notification
      final teacherName = appeal['profiles']['full_name'];
      final message = decision == 'approved' 
          ? 'Hello $teacherName, your appeal for the ₹${appeal['amount']} penalty has been APPROVED. The amount will be added to your next month\'s salary.'
          : 'Hello $teacherName, your appeal for the ₹${appeal['amount']} penalty has been REJECTED. Reason: $reason';
      
      await WhatsAppService().sendNotification(
        userId: appeal['user_id'],
        message: 'Rule 6 APPEAL DECISION: $message',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Appeal $decision'), backgroundColor: decision == 'approved' ? Colors.green : Colors.red));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Penalty Appeals', style: GoogleFonts.outfit(fontWeight: FontWeight.bold))),
      body: StreamBuilder(
        stream: _supabase.from('penalty_appeals').stream(primaryKey: ['id']).order('created_at', ascending: false),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final appeals = snapshot.data as List<Map<String, dynamic>>;

          if (appeals.isEmpty) {
            return Center(child: Text('No appeals found', style: GoogleFonts.outfit(color: Colors.white24)));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: appeals.length,
            itemBuilder: (context, index) {
              final appeal = appeals[index];
              return FutureBuilder(
                future: _supabase.from('profiles').select('full_name').eq('id', appeal['user_id']).single(),
                builder: (context, profileSnap) {
                  final name = profileSnap.hasData ? profileSnap.data!['full_name'] : 'Loading...';
                  final enrichedAppeal = {...appeal, 'profiles': profileSnap.hasData ? profileSnap.data : {'full_name': '...'}};
                  
                  return Card(
                    color: const Color(0xFF160D0B),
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
                              _buildStatusBadge(appeal['status']),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Text('Penalty: ₹${appeal['amount']} (${appeal['penalty_type']})', style: const TextStyle(color: Colors.white70)),
                          const SizedBox(height: 4),
                          Text('Reason: ${appeal['appeal_reason']}', style: const TextStyle(color: Colors.white38, fontSize: 12)),
                          if (appeal['status'] == 'pending') ...[
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                TextButton(onPressed: () => _handleAppeal(enrichedAppeal, 'rejected'), child: const Text('REJECT', style: TextStyle(color: Colors.red))),
                                const SizedBox(width: 8),
                                ElevatedButton(
                                  onPressed: () => _handleAppeal(enrichedAppeal, 'approved'),
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                                  child: const Text('APPROVE', style: TextStyle(color: Colors.white)),
                                ),
                              ],
                            )
                          ] else if (appeal['admin_response'] != null) ...[
                            const SizedBox(height: 8),
                            const Divider(color: Colors.white10),
                            Text('Admin Note: ${appeal['admin_response']}', style: const TextStyle(color: Colors.white54, fontSize: 11, fontStyle: FontStyle.italic)),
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

  Widget _buildStatusBadge(String? status) {
    Color color = Colors.orange;
    if (status == 'approved') color = Colors.green;
    if (status == 'rejected') color = Colors.red;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: color)),
      child: Text(status?.toUpperCase() ?? 'PENDING', style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}
