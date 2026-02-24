import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/services/pdf_service.dart';
import '../../data/services/export_service.dart';

class AuditLogScreen extends StatelessWidget {
  const AuditLogScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final _supabase = Supabase.instance.client;

    return Scaffold(
      appBar: AppBar(
        title: Text('Security & Audit', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            decoration: BoxDecoration(
              color: primaryColor,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(24),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.security_rounded, color: Colors.white70),
                const SizedBox(width: 12),
                Text(
                  'Institutional Transaction Logs',
                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                ),
                const Spacer(),
                Row(
                  children: [
                    IconButton(
                      onPressed: () => _exportAuditReport(context),
                      icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
                    ),
                    IconButton(
                      onPressed: () => _exportAuditCsv(context),
                      icon: const Icon(Icons.file_download_rounded, color: Colors.white),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder(
              stream: _supabase
                  .from('audit_logs')
                  .stream(primaryKey: ['id']),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final logs = List<Map<String, dynamic>>.from(snapshot.data!);
                
                // Manual sort because .order() isn't supported on streams
                logs.sort((a, b) => b['timestamp'].compareTo(a['timestamp']));
                
                if (logs.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.history_rounded, size: 64, color: Colors.black12),
                        const SizedBox(height: 16),
                        Text('No audit logs recorded', style: GoogleFonts.outfit(color: Colors.black26)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: logs.length,
                  itemBuilder: (context, index) {
                    final log = logs[index];
                    final date = DateTime.parse(log['timestamp']).toLocal();
                    final actionColor = _getActionColor(log['action_type']);
                    
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFF160D0B),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withOpacity(0.05)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: actionColor.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    log['action_type'].toUpperCase(),
                                    style: GoogleFonts.outfit(color: actionColor, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                                  ),
                                ),
                                Text(
                                  DateFormat('dd MMM, hh:mm a').format(date),
                                  style: GoogleFonts.outfit(color: Colors.white24, fontSize: 12, fontWeight: FontWeight.bold),
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),
                            Row(
                              children: [
                                Icon(Icons.data_object_rounded, color: primaryColor.withOpacity(0.4), size: 16),
                                const SizedBox(width: 8),
                                Text(
                                  'Module: ${log['module_name']}',
                                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white70),
                                ),
                              ],
                            ),
                            if (log['reason'] != null) ...[
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.05),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  log['reason'],
                                  style: GoogleFonts.outfit(fontSize: 13, color: Colors.white54, height: 1.4),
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
          ),
        ],
      ),
    );
  }

  Future<void> _exportAuditReport(BuildContext context) async {
    try {
      final data = await Supabase.instance.client.from('audit_logs').select().order('timestamp', ascending: false);
      final List<Map<String, dynamic>> logs = List<Map<String, dynamic>>.from(data);
      final mappedLogs = logs.map((l) => {
        ...l,
        'created_at': l['timestamp'],
      }).toList();

      final file = await PdfService().generateAuditReport(logs: mappedLogs);
      await Share.shareXFiles([XFile(file.path)], text: 'Institutional Audit Report');
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Future<void> _exportAuditCsv(BuildContext context) async {
    try {
      final data = await Supabase.instance.client.from('audit_logs').select().order('timestamp', ascending: false);
      final logs = List<Map<String, dynamic>>.from(data);
      
      final headers = ['Timestamp', 'Module', 'Action', 'Reason'];
      final rows = logs.map((l) => [
        l['timestamp'],
        l['module_name'],
        l['action_type'],
        l['reason'] ?? 'N/A',
      ]).toList();

      await ExportService().exportToCsv(filename: 'Audit_Log', headers: headers, rows: rows);
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e')));
    }
  }

  Color _getActionColor(String action) {
    switch (action.toUpperCase()) {
      case 'INSERT': return Colors.green;
      case 'UPDATE': return Colors.orange;
      case 'DELETE': return Colors.red;
      default: return Colors.blue;
    }
  }
}
