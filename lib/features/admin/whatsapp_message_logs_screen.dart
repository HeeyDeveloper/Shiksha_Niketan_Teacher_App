import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/repositories/hr_lifecycle_repository.dart';

class WhatsAppMessageLogsScreen extends StatefulWidget {
  const WhatsAppMessageLogsScreen({
    super.key,
    this.staffId,
    this.showAppBar = true,
  });

  final String? staffId;
  final bool showAppBar;

  @override
  State<WhatsAppMessageLogsScreen> createState() =>
      _WhatsAppMessageLogsScreenState();
}

class _WhatsAppMessageLogsScreenState extends State<WhatsAppMessageLogsScreen> {
  final _repository = HrLifecycleRepository();

  bool _isLoading = true;
  List<Map<String, dynamic>> _logs = [];
  Map<String, String> _staffNames = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final staff = await _repository.fetchStaffDirectory();
      final logs =
          await _repository.fetchCommunicationLogs(staffId: widget.staffId);
      if (!mounted) return;
      setState(() {
        _staffNames = {
          for (final entry in staff)
            entry['id'].toString(): (entry['full_name'] ?? 'Staff').toString(),
        };
        _logs = logs;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load WhatsApp logs: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _logs.isEmpty
              ? ListView(
                  children: const [
                    SizedBox(height: 160),
                    Center(child: Text('No WhatsApp logs available yet.')),
                  ],
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: _logs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final log = _logs[index];
                    final status = (log['message_status'] ?? 'pending')
                        .toString()
                        .toLowerCase();
                    final color = status == 'sent'
                        ? Colors.green
                        : status == 'failed'
                            ? Colors.redAccent
                            : Colors.orangeAccent;

                    return Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF211410),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _staffNames[log['staff_id']] ?? 'Staff',
                                  style: GoogleFonts.outfit(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  status.toUpperCase(),
                                  style: GoogleFonts.outfit(
                                    color: color,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 11,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          _detailRow(
                            'Action',
                            (log['action'] ?? 'N/A').toString(),
                          ),
                          _detailRow(
                            'Template',
                            (log['template_name'] ?? 'N/A').toString(),
                          ),
                          _detailRow(
                            'Template ID',
                            (log['template_id'] ?? 'N/A').toString(),
                          ),
                          _detailRow(
                            'Provider',
                            (log['provider_name'] ?? 'N/A').toString(),
                          ),
                          _detailRow(
                            'Phone',
                            (log['phone_number'] ?? 'N/A').toString(),
                          ),
                          _detailRow(
                            'Delivered',
                            (log['delivery_timestamp'] ?? log['created_at'] ?? 'N/A')
                                .toString(),
                          ),
                          if ((log['document_url'] ?? '').toString().isNotEmpty)
                            _detailRow(
                              'Document',
                              (log['document_url'] ?? '').toString(),
                            ),
                          if ((log['error_message'] ?? '').toString().isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 8),
                              child: Text(
                                'Error: ${(log['error_message'] ?? '').toString()}',
                                style: GoogleFonts.outfit(
                                  color: Colors.redAccent,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: RichText(
        text: TextSpan(
          style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13),
          children: [
            TextSpan(
              text: '$label: ',
              style: GoogleFonts.outfit(
                color: Colors.white,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }
}
