import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../data/services/access_control_service.dart';

/// Salary Advances Management Screen
/// Staff: request advance salary
/// Admin (via Appeal tab): approve / reject
class SalaryAdvancesScreen extends StatefulWidget {
  final bool isAdmin;
  final bool showAppBar;
  const SalaryAdvancesScreen({super.key, this.isAdmin = false, this.showAppBar = true});

  @override
  State<SalaryAdvancesScreen> createState() => _SalaryAdvancesScreenState();
}

class _SalaryAdvancesScreenState extends State<SalaryAdvancesScreen> {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  bool _isLoading = false;

  bool get _canEditStaffFinances => _access.currentUserCanEdit('Staff Finances');

  static const _headerGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
  );

  @override
  Widget build(BuildContext context) {
    final userId = _supabase.auth.currentUser?.id;

    final body = StreamBuilder(
      stream: widget.isAdmin
        ? _supabase.from('salary_advances').stream(primaryKey: ['id'])
            .order('requested_at', ascending: false)
        : _supabase.from('salary_advances').stream(primaryKey: ['id'])
            .eq('teacher_id', userId ?? '')
            .order('requested_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(child: Text('Error: ${snapshot.error}', style: GoogleFonts.outfit(color: Colors.redAccent)));
        }
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final advances = snapshot.data as List;
        if (advances.isEmpty) {
          return Center(
            child: Text('No advance requests yet.', style: GoogleFonts.outfit(color: Colors.white38)),
          );
        }
        return ListView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: advances.length,
          itemBuilder: (context, i) {
            final a = advances[i];
            return _AdvanceCard(
              advance: a,
              isAdmin: widget.isAdmin,
              isLoading: _isLoading,
              onApprove: _canEditStaffFinances ? () => _handleApproveReject(a['id'], 'approved') : null,
              onReject:  _canEditStaffFinances ? () => _handleApproveReject(a['id'], 'rejected') : null,
            );
          },
        );
      },
    );

    if (!widget.showAppBar) return body;

    return Scaffold(
      backgroundColor: const Color(0xFF1A0800),
      appBar: AppBar(
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: _headerGradient)),
        title: Text(
          widget.isAdmin ? 'Advance Requests' : 'My Advance Requests',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: body,
      floatingActionButton: widget.isAdmin || !_canEditStaffFinances ? null : FloatingActionButton.extended(
        backgroundColor: const Color(0xFFF2A23A),
        onPressed: _isLoading ? null : _showRequestDialog,
        icon: const Icon(Icons.add, color: Colors.black),
        label: Text('Request Advance', style: GoogleFonts.outfit(color: Colors.black, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Future<void> _handleApproveReject(String advanceId, String status) async {
    if (!_canEditStaffFinances) return;
    setState(() => _isLoading = true);
    try {
      await _supabase.from('salary_advances').update({
        'status': status,
        'approved_at': DateTime.now().toIso8601String(),
        'approved_by': _supabase.auth.currentUser?.id,
      }).eq('id', advanceId);

      // Notify the teacher
      final advance = await _supabase.from('salary_advances').select('teacher_id, amount').eq('id', advanceId).single();
      await _supabase.from('notifications').insert({
        'user_id': advance['teacher_id'],
        'title': status == 'approved' ? 'Advance Request Approved' : 'Advance Request Rejected',
        'message': status == 'approved'
          ? 'Your advance of ₹${advance['amount']} has been approved. It will be deducted from next month\'s salary.'
          : 'Your advance request of ₹${advance['amount']} was rejected. Contact admin for details.',
        'type': 'advance_status',
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Advance ${status == 'approved' ? 'approved' : 'rejected'} successfully'),
            backgroundColor: status == 'approved' ? Colors.green : Colors.red,
          ),
        );
      }
    } catch (e) {
      debugPrint('Error updating advance status: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Action failed: ${e.toString()}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showRequestDialog() {
    if (!_canEditStaffFinances) return;
    final amtCtrl = TextEditingController();
    final reasonCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF3A1204),
        title: Text('Request Advance Salary', style: GoogleFonts.outfit(color: Colors.white)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: amtCtrl,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Amount (₹)',
              labelStyle: const TextStyle(color: Colors.white54),
              prefixIcon: const Icon(Icons.currency_rupee, color: Color(0xFFF2A23A)),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: reasonCtrl,
            maxLines: 3,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Reason',
              labelStyle: const TextStyle(color: Colors.white54),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF2A23A)),
            onPressed: () async {
              final amount = double.tryParse(amtCtrl.text);
              if (amount == null || amount <= 0) return;
              Navigator.pop(ctx);
              await _supabase.from('salary_advances').insert({
                'teacher_id': _supabase.auth.currentUser?.id,
                'amount': amount,
                'reason': reasonCtrl.text,
                'status': 'pending',
              });
              // Notify admin
              final admin = await _supabase.from('profiles').select('id').eq('role', 'admin').limit(1).maybeSingle();
              if (admin != null) {
                await _supabase.from('notifications').insert({
                  'user_id': admin['id'],
                  'title': 'New Advance Request',
                  'message': 'A staff member has requested an advance of ₹$amount. Review in Advance tab.',
                  'type': 'advance_request',
                });
              }
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Request submitted. Pending admin approval.'), backgroundColor: Colors.green));
              }
            },
            child: const Text('Submit', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }
}

class _AdvanceCard extends StatelessWidget {
  final Map<String, dynamic> advance;
  final bool isAdmin;
  final bool isLoading;
  final VoidCallback? onApprove;
  final VoidCallback? onReject;

  const _AdvanceCard({
    required this.advance,
    required this.isAdmin,
    required this.isLoading,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final status = advance['status'] as String;
    final Color statusColor = switch (status) {
      'approved' => Colors.green,
      'rejected' => Colors.red,
      'deducted' => Colors.grey,
      _ => Colors.orange,
    };
    final amount = (advance['amount'] as num).toDouble();
    final date = DateFormat('dd MMM yyyy').format(DateTime.parse(advance['requested_at']));

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('₹${amount.toStringAsFixed(0)}',
              style: GoogleFonts.outfit(fontSize: 22, fontWeight: FontWeight.bold, color: const Color(0xFFF2A23A))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(color: statusColor.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
            child: Text(status.toUpperCase(),
                style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold, color: statusColor)),
          ),
        ]),
        const SizedBox(height: 8),
        Text(advance['reason'] ?? 'No reason given', style: GoogleFonts.outfit(color: Colors.white70)),
        const SizedBox(height: 4),
        Text('Requested: $date', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12)),
        if (isAdmin && status == 'pending' && onApprove != null && onReject != null) ...[
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: OutlinedButton(
              style: OutlinedButton.styleFrom(side: const BorderSide(color: Colors.red)),
              onPressed: isLoading ? null : onReject,
              child: const Text('Reject', style: TextStyle(color: Colors.red)),
            )),
            const SizedBox(width: 12),
            Expanded(child: ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
              onPressed: isLoading ? null : onApprove,
              child: const Text('Approve', style: TextStyle(color: Colors.white)),
            )),
          ]),
        ],
      ]),
    );
  }
}
