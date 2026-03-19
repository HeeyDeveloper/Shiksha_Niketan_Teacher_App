import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'dart:async';
import '../../data/services/whatsapp_service.dart';
import '../../data/services/notification_service.dart';
import '../../data/services/access_control_service.dart';

class PenaltyAppealsScreen extends StatefulWidget {
  final bool showAppBar;
  const PenaltyAppealsScreen({super.key, this.showAppBar = true});

  @override
  State<PenaltyAppealsScreen> createState() => _PenaltyAppealsScreenState();
}

class _PenaltyAppealsScreenState extends State<PenaltyAppealsScreen> {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  final Map<String, Map<String, dynamic>> _profilesById = {};
  final Set<String> _pendingProfileIds = {};
  late final Stream<List<Map<String, dynamic>>> _appealsStream;
  StreamSubscription<List<Map<String, dynamic>>>? _appealsSubscription;

  bool get _canEditStaffFinances =>
      _access.currentUserCanEdit('Staff Finances');

  @override
  void initState() {
    super.initState();
    _appealsStream = _supabase
        .from('penalty_appeals')
        .stream(primaryKey: ['id'])
        .order('created_at', ascending: false)
        .asBroadcastStream();
    _appealsSubscription = _appealsStream.listen((appeals) {
      unawaited(_primeProfiles(appeals));
    });
  }

  @override
  void dispose() {
    _appealsSubscription?.cancel();
    super.dispose();
  }

  Future<void> _primeProfiles(List<Map<String, dynamic>> appeals) async {
    final missingIds = appeals
        .map((appeal) => appeal['user_id']?.toString())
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
      debugPrint('Error preloading appeal profiles: $e');
    } finally {
      _pendingProfileIds.removeAll(missingIds);
    }
  }

  Future<void> _handleAppeal(Map<String, dynamic> appeal, String decision) async {
    if (!_canEditStaffFinances) return;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _AppealDecisionDialog(
        decision: decision,
        requestedAmount: (appeal['amount'] as num).toDouble(),
      ),
    );
    
    if (result != null && mounted) {
      await _processDecision(
        appeal, 
        decision, 
        result['reason'] as String, 
        result['approvedAmount'] as double? ?? (appeal['amount'] as num).toDouble()
      );
    }
  }

  Future<void> _processDecision(Map<String, dynamic> appeal, String decision, String reason, double approvedAmount) async {
    if (!_canEditStaffFinances) return;
    try {
      await _supabase.from('penalty_appeals').update({
        'status': decision,
        'admin_response': reason,
        'approved_amount': decision == 'approved' ? approvedAmount : 0,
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
            'adjustment_amount': currentAdj + approvedAmount,
            'adjustment_remarks': 'Refund: Approved Appeal (${appeal['penalty_type']})',
          }).eq('id', salary['id']);
        } else {
          final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
          if (activeYear != null) {
            await _supabase.from('salaries').insert({
              'user_id': appeal['user_id'],
              'academic_year_id': activeYear['id'],
              'month_year': nextMonthStr,
              'net_salary': 0,
              'adjustment_amount': approvedAmount,
              'adjustment_remarks': 'Refund: Approved Appeal (${appeal['penalty_type']})',
              'status': 'pending'
            });
          }
        }
      }

      // Rule 6: WhatsApp Notification
      final teacherName = appeal['profiles']['full_name'];
      final requestedAmount = (appeal['amount'] as num).toDouble();
      
      String message;
      if (decision == 'approved') {
        if (approvedAmount < requestedAmount) {
          message = 'Hello $teacherName, your appeal for the ₹$requestedAmount penalty has been PARTIALLY APPROVED for ₹$approvedAmount. The amount will be added to your next month\'s salary. Note: $reason';
        } else {
          message = 'Hello $teacherName, your appeal for the ₹$requestedAmount penalty has been FULLY APPROVED. ₹$approvedAmount will be added to your next month\'s salary.';
        }
      } else {
        message = 'Hello $teacherName, your appeal for the ₹$requestedAmount penalty has been REJECTED. Reason: $reason';
      }
      
      await WhatsAppService().sendNotification(
        userId: appeal['user_id'],
        message: 'Rule 6 APPEAL DECISION: $message',
      );

      // In-app Notification
      await NotificationService().notifyUser(
        userId: appeal['user_id'],
        title: 'Penalty Appeal ${decision.toUpperCase()}',
        message: message,
        type: 'penalty_appeal_decision',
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
    final body = StreamBuilder(
      stream: _appealsStream,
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
            final profile = _profilesById[appeal['user_id']?.toString()];
            final name = profile?['full_name'] ?? 'Loading...';
            final enrichedAppeal = {...appeal, 'profiles': profile ?? {'full_name': '...'}};
            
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
                    if (appeal['status'] == 'pending' && _canEditStaffFinances) ...[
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

    if (!widget.showAppBar) return body;

    return Scaffold(
      appBar: AppBar(title: Text('Penalty Appeals', style: GoogleFonts.outfit(fontWeight: FontWeight.bold))),
      body: body,
    );
  }

  Widget _buildStatusBadge(String? status) {
    Color color = Colors.orange;
    if (status == 'approved') color = Colors.green;
    if (status == 'rejected') color = Colors.red;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8), border: Border.all(color: color)),
      child: Text(status?.toUpperCase() ?? 'PENDING', style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }
}

class _AppealDecisionDialog extends StatefulWidget {
  final String decision;
  final double requestedAmount;

  const _AppealDecisionDialog({required this.decision, required this.requestedAmount});

  @override
  State<_AppealDecisionDialog> createState() => _AppealDecisionDialogState();
}

class _AppealDecisionDialogState extends State<_AppealDecisionDialog> {
  late final TextEditingController _responseController;
  late final TextEditingController _amountController;
  final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _responseController = TextEditingController();
    _amountController = TextEditingController(text: widget.requestedAmount.toString());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _responseController.dispose();
    _amountController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isApproved = widget.decision == 'approved';
    
    return AlertDialog(
      backgroundColor: const Color(0xFF2A1C18),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Colors.white10)),
      title: Text('${widget.decision.toUpperCase()} Appeal', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isApproved) ...[
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                labelText: 'Approved Amount (₹)',
                labelStyle: const TextStyle(color: Colors.white54),
                enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.green)),
                helperText: 'Requested: ₹${widget.requestedAmount}',
                helperStyle: const TextStyle(color: Colors.white38, fontSize: 10),
              ),
            ),
            const SizedBox(height: 16),
          ],
          TextField(
            controller: _responseController,
            focusNode: _focusNode,
            autofocus: true,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Admin Response/Reason',
              labelStyle: const TextStyle(color: Colors.white54),
              enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white24)),
              focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Theme.of(context).primaryColor)),
            ),
            maxLines: 2,
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white54))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: isApproved ? Colors.green : Colors.red,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onPressed: () => Navigator.pop(context, {
            'reason': _responseController.text,
            'approvedAmount': double.tryParse(_amountController.text) ?? widget.requestedAmount,
          }),
          child: Text('Submit', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      ],
    );
  }
}
