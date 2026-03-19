import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/repositories/resignation_repository.dart';
import '../../data/models/resignation_model.dart';
import '../../data/services/access_control_service.dart';
import '../../core/navigation/app_navigation_provider.dart';

class AdminResignationManagementScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const AdminResignationManagementScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<AdminResignationManagementScreen> createState() => _AdminResignationManagementScreenState();
}

class _AdminResignationManagementScreenState extends ConsumerState<AdminResignationManagementScreen> {
  final _resignationRepo = ResignationRepository();
  final _access = AccessControlService();
  List<ResignationModel> _resignations = [];
  bool _isLoading = true;

  bool get _canEditStaffIntel => _access.currentUserCanEdit('Staff Intel');

  @override
  void initState() {
    super.initState();
    _fetchResignations();
  }

  Future<void> _fetchResignations() async {
    setState(() => _isLoading = true);
    try {
      final list = await _resignationRepo.getAllResignations();
      setState(() {
        _resignations = list;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e')),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _handleStatusUpdate(ResignationModel resignation, ResignationStatus status) async {
    if (!_canEditStaffIntel) return;
    final notesController = TextEditingController();
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A1A),
        title: Text(
          '${status == ResignationStatus.approved ? 'Approve' : 'Reject'} Resignation',
          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Are you sure you want to ${status.name} the resignation of ${resignation.staffName}?',
              style: GoogleFonts.outfit(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: notesController,
              maxLines: 3,
              style: GoogleFonts.outfit(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Add review notes (optional)...',
                hintStyle: GoogleFonts.outfit(color: Colors.white24),
                filled: true,
                fillColor: Colors.white.withValues(alpha: 0.05),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white54)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: status == ResignationStatus.approved ? Colors.green : Colors.red,
            ),
            child: Text(
              status == ResignationStatus.approved ? 'Approve' : 'Reject',
              style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _resignationRepo.updateResignationStatus(
          resignationId: resignation.id,
          status: status,
          notes: notesController.text,
        );
        unawaited(_fetchResignations());
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Update failed: $e')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: widget.showAppBar
          ? AppBar(
              title: Text('Resignation Management', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
              leading: IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => ref.read(appNavigationProvider.notifier).goBack(),
              ),
            )
          : null,
      body: _resignations.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.exit_to_app_rounded, size: 64, color: Colors.white24),
                  const SizedBox(height: 16),
                  Text(
                    'No resignation requests found',
                    style: GoogleFonts.outfit(color: Colors.white38, fontSize: 16),
                  ),
                ],
              ),
            )
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _resignations.length,
              itemBuilder: (context, index) {
                final r = _resignations[index];
                Color statusColor;
                switch (r.status) {
                  case ResignationStatus.approved:
                    statusColor = Colors.green;
                    break;
                  case ResignationStatus.rejected:
                    statusColor = Colors.red;
                    break;
                  default:
                    statusColor = Colors.orange;
                }

                return Card(
                  color: const Color(0xFF160D0B),
                  margin: const EdgeInsets.only(bottom: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            CircleAvatar(
                              backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
                              child: Text(
                                r.staffName?.substring(0, 1).toUpperCase() ?? 'S',
                                style: GoogleFonts.outfit(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    r.staffName ?? 'Staff Member',
                                    style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                                  ),
                                  Text(
                                    'Submitted: ${DateFormat('dd MMM yyyy').format(r.createdAt)}',
                                    style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: statusColor.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                r.status.name.toUpperCase(),
                                style: GoogleFonts.outfit(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Last Working Day: ${DateFormat('dd MMM yyyy').format(r.lastWorkingDay)}',
                          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Reason: ${r.reason}',
                          style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13),
                        ),
                        if (r.reviewNotes != null && r.reviewNotes!.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.03),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'Note: ${r.reviewNotes}',
                              style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12, fontStyle: FontStyle.italic),
                            ),
                          ),
                        ],
                        if (r.status == ResignationStatus.pending && _canEditStaffIntel) ...[
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton(
                                  onPressed: () => _handleStatusUpdate(r, ResignationStatus.rejected),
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
                                  onPressed: () => _handleStatusUpdate(r, ResignationStatus.approved),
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
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
