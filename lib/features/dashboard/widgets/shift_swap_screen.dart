// ignore_for_file: use_build_context_synchronously, unawaited_futures

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../data/repositories/shift_swap_repository.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../data/services/access_control_service.dart';

class ShiftSwapScreen extends StatefulWidget {
  final bool isAdmin;
  final bool showAppBar;
  const ShiftSwapScreen({super.key, this.isAdmin = false, this.showAppBar = true});

  @override
  State<ShiftSwapScreen> createState() => _ShiftSwapScreenState();
}

class _ShiftSwapScreenState extends State<ShiftSwapScreen> {
  final _repository = ShiftSwapRepository();
  final _access = AccessControlService();
  bool _isLoading = true;
  List<Map<String, dynamic>> _requests = [];

  bool get _canEditStaffIntel =>
      widget.isAdmin && _access.currentUserCanEdit('Staff Intel');

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      if (widget.isAdmin) {
        _requests = await _repository.getAllPendingRequests();
      } else {
        final userId = Supabase.instance.client.auth.currentUser?.id;
        if (userId != null) {
          _requests = await _repository.getMyRequests(userId);
        }
      }
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error loading swap requests: $e')),
      );
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _showRequestDialog() async {
    final reasonController = TextEditingController();
    DateTime targetDate = DateTime.now().add(const Duration(days: 1));

    await showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Request Shift Swap', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Target Date'),
                subtitle: Text(DateFormat('yyyy-MM-dd').format(targetDate)),
                trailing: const Icon(Icons.calendar_today),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: targetDate,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 30)),
                  );
                  if (picked != null) {
                    setDialogState(() => targetDate = picked);
                  }
                },
              ),
              TextField(
                controller: reasonController,
                decoration: const InputDecoration(labelText: 'Reason for Swap'),
                maxLines: 3,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final userId = Supabase.instance.client.auth.currentUser?.id;
                if (userId != null) {
                  await _repository.requestSwap(
                    requesterId: userId,
                    targetDate: targetDate,
                    reason: reasonController.text.trim(),
                  );
                  Navigator.pop(context);
                  _loadData();
                }
              },
              child: const Text('Submit Request'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.showAppBar 
        ? AppBar(
            title: Text(widget.isAdmin ? 'Manage Shift Swaps' : 'My Shift Swaps', style: GoogleFonts.outfit()),
            actions: [
              if (!widget.isAdmin)
                IconButton(
                  icon: const Icon(Icons.add_circle_outline),
                  onPressed: _showRequestDialog,
                ),
            ],
          )
        : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _requests.isEmpty
              ? Center(child: Text('No swap requests found.', style: GoogleFonts.outfit()))
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: _requests.length,
                  itemBuilder: (context, index) {
                    final req = _requests[index];
                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      child: ListTile(
                        title: Text(
                          widget.isAdmin ? (req['profiles']?['full_name'] ?? 'Staff') : 'Target Date: ${req['target_date']}',
                          style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (widget.isAdmin) Text('Date: ${req['target_date']}'),
                            Text('Reason: ${req['reason']}'),
                            Text('Status: ${req['status']}', style: TextStyle(
                              color: req['status'] == 'approved' ? Colors.green : req['status'] == 'rejected' ? Colors.red : Colors.orange,
                              fontWeight: FontWeight.bold,
                            )),
                            if (req['admin_remarks'] != null) Text('Remarks: ${req['admin_remarks']}'),
                          ],
                        ),
                        trailing: widget.isAdmin && req['status'] == 'pending' && _canEditStaffIntel
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    icon: const Icon(Icons.check_circle, color: Colors.green),
                                    onPressed: () => _handleStatusChange(req['id'].toString(), 'approved'),
                                  ),
                                  IconButton(
                                    icon: const Icon(Icons.cancel, color: Colors.red),
                                    onPressed: () => _handleStatusChange(req['id'].toString(), 'rejected'),
                                  ),
                                ],
                              )
                            : null,
                      ),
                    );
                  },
                ),
    );
  }

  Future<void> _handleStatusChange(String requestId, String status) async {
    if (!_canEditStaffIntel) return;
    final remarksController = TextEditingController();
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Admin Remarks (Optional)'),
        content: TextField(controller: remarksController, decoration: const InputDecoration(hintText: 'Enter remarks...')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Skip')),
          ElevatedButton(
            onPressed: () async {
              await _repository.updateRequestStatus(
                requestId: requestId,
                status: status,
                adminRemarks: remarksController.text.trim(),
              );
              Navigator.pop(context);
              _loadData();
            },
            child: const Text('Submit'),
          ),
        ],
      ),
    );
  }
}
