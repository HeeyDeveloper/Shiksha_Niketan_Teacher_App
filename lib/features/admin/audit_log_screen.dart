// ignore_for_file: unused_field, unawaited_futures

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/services/pdf_service.dart';
import '../../data/services/export_service.dart';
import '../../core/utils/responsive_util.dart';
import '../../data/services/access_control_service.dart';

class AuditLogScreen extends StatefulWidget {
  final bool showAppBar;
  const AuditLogScreen({super.key, this.showAppBar = true});

  @override
  State<AuditLogScreen> createState() => _AuditLogScreenState();
}

class _AuditLogScreenState extends State<AuditLogScreen> {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  String? _selectedAction;
  String? _selectedModule;
  final List<String> _actions = ['INSERT', 'UPDATE', 'DELETE'];
  List<String> _modules = [];
  int _refreshKey = 0;
  bool _loadingModules = false;

  bool get _canDeleteFinanceInsights =>
      _access.currentUserCanDelete('Finance & Insights');

  @override
  void initState() {
    super.initState();
    _cleanupOldLogs();
  }

  Future<void> _cleanupOldLogs() async {
    if (!_canDeleteFinanceInsights) {
      _fetchModules();
      return;
    }
    try {
      final ninetyDaysAgo = DateTime.now().subtract(const Duration(days: 90)).toIso8601String();
      await _supabase.from('audit_logs')
          .delete()
          .lt('timestamp', ninetyDaysAgo);
      debugPrint('Cleanup: Old audit logs deleted');
    } catch (e) {
      debugPrint('Cleanup error: $e');
    }
    _fetchModules();
  }

  Future<void> _fetchModules() async {
    setState(() => _loadingModules = true);
    try {
      final data = await _supabase.from('audit_logs').select('module_name');
      final modules = (data as List)
          .map((l) => l['module_name'].toString())
          .toSet()
          .toList()
          ..sort();
      if (mounted) {
        setState(() {
          _modules = modules;
          _loadingModules = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching modules: $e');
      if (mounted) setState(() => _loadingModules = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final body = Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.security_rounded, color: Colors.white70),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Institutional Transaction Logs',
                      style: GoogleFonts.outfit(
                        color: Colors.white, 
                        fontSize: ResponsiveUtil.isMobile(context) ? 14 : 16, 
                        fontWeight: FontWeight.w500
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Download PDF',
                        onPressed: () => _exportAuditReport(context),
                        icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white, size: 20),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Download CSV',
                        onPressed: () => _exportAuditCsv(context),
                        icon: const Icon(Icons.file_download_rounded, color: Colors.white, size: 20),
                      ),
                      if (_canDeleteFinanceInsights)
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'Clear All Logs',
                          onPressed: () => _clearAllLogs(context),
                          icon: const Icon(Icons.delete_sweep_rounded, color: Colors.redAccent, size: 20),
                        ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _filterChip(null, 'All Actions', isAction: true),
                    ..._actions.map((a) => _filterChip(a, a.toUpperCase(), isAction: true)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              if (_modules.isNotEmpty) ...[
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _filterChip(null, 'All Modules', isAction: false),
                      ..._modules.map((m) => _filterChip(m, m.replaceAll('_', ' '), isAction: false)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Center(
                child: Text('⚠ Audit logs auto-delete after 3 months',
                  style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10)),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder(
            key: ValueKey('audit_stream_$_refreshKey'),
            stream: _supabase.from('audit_logs')
                .stream(primaryKey: ['id'])
                .order('timestamp', ascending: false)
                .limit(50),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator(color: Colors.orangeAccent));
              
              var logs = List<Map<String, dynamic>>.from(snapshot.data!);
              
              // Client-side filtering
              if (_selectedAction != null) {
                logs = logs.where((l) => l['action_type'].toString().toUpperCase() == _selectedAction).toList();
              }
              if (_selectedModule != null) {
                logs = logs.where((l) => l['module_name'].toString() == _selectedModule).toList();
              }
              
              // Manual sort because .order() isn't supported on streams
              logs.sort((a, b) => b['timestamp'].compareTo(a['timestamp']));
              
              if (logs.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.history_rounded, size: 64, color: Colors.white10),
                      const SizedBox(height: 16),
                      Text(
                        _selectedAction == null 
                          ? 'No audit logs recorded' 
                          : 'No $_selectedAction activities found', 
                        style: GoogleFonts.outfit(color: Colors.white24)
                      ),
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
                      border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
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
                                  color: actionColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  log['action_type'].toUpperCase(),
                                  style: GoogleFonts.outfit(color: actionColor, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 0.5),
                                ),
                              ),
                              Row(
                                children: [
                                  Text(
                                    DateFormat('dd MMM, hh:mm a').format(date),
                                    style: GoogleFonts.outfit(color: Colors.white24, fontSize: 12, fontWeight: FontWeight.bold),
                                  ),
                                  const SizedBox(width: 12),
                                  if (_canDeleteFinanceInsights)
                                    IconButton(
                                      constraints: const BoxConstraints(),
                                      padding: EdgeInsets.zero,
                                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 18),
                                      onPressed: () => _confirmDeleteLog(context, log),
                                    ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Row(
                            children: [
                              Icon(Icons.data_object_rounded, color: Colors.orangeAccent.withValues(alpha: 0.4), size: 16),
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
                                color: Colors.white.withValues(alpha: 0.05),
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
    );

    if (!widget.showAppBar) {
      return Container(
        color: const Color(0xFF0F0806),
        child: body,
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0F0806),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text('Security & Audit', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.orangeAccent)),
        iconTheme: const IconThemeData(color: Colors.orangeAccent),
        actions: [
          if (_canDeleteFinanceInsights)
            TextButton.icon(
              onPressed: () => _clearAllLogs(context),
              icon: const Icon(Icons.delete_sweep_rounded, color: Colors.redAccent, size: 20),
              label: Text('Clear All', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold)),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: body,
    );
  }

  Widget _filterChip(String? value, String label, {required bool isAction}) {
    bool isSelected = isAction ? (_selectedAction == value) : (_selectedModule == value);
    return GestureDetector(
      onTap: () => setState(() {
        if (isAction) {
          _selectedAction = value;
        } else {
          _selectedModule = value;
        }
      }),
      child: Container(
        margin: const EdgeInsets.only(right: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.white.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
        ),
        child: Text(
          label,
          style: GoogleFonts.outfit(
            color: isSelected ? Colors.orange[900] : Colors.white70,
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }

  Future<void> _clearAllLogs(BuildContext context) async {
    if (!_canDeleteFinanceInsights) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF160D0B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: const BorderSide(color: Colors.redAccent, width: 2)),
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
            const SizedBox(width: 12),
            Text('CRITICAL: Clear All?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Text('This will permanently delete EVERY audit log entry in the system. This action is irreversible and affects institutional records.', 
          style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false), 
            child: Text('ABORT', style: GoogleFonts.outfit(color: Colors.white38))
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent, 
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text('ERASE EVERYTHING', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final now = DateTime.now().toUtc().toIso8601String();
        await _supabase.from('audit_logs').delete().lte('timestamp', now);
        
        setState(() => _refreshKey++);
        
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('All audit logs have been cleared.'), backgroundColor: Colors.orangeAccent)
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Clear failed: $e'), backgroundColor: Colors.red));
        }
      }
    }
  }

  Future<void> _confirmDeleteLog(BuildContext context, Map<String, dynamic> log) async {
    if (!_canDeleteFinanceInsights) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF160D0B),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24), side: BorderSide(color: Colors.white.withValues(alpha: 0.1))),
        title: Text('Delete Audit Entry?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text('This action will permanently remove this entry from the security logs. It cannot be undone.', 
          style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false), 
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38))
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.redAccent, 
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))
            ),
            onPressed: () => Navigator.pop(context, true),
            child: Text('DELETE', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _supabase.from('audit_logs').delete().eq('id', log['id']);
        setState(() => _refreshKey++);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Audit log entry deleted successfully.'), backgroundColor: Colors.green)
          );
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red)
          );
        }
      }
    }
  }

  Future<void> _exportAuditReport(BuildContext context) async {
    try {
      var query = _supabase.from('audit_logs').select();
      if (_selectedAction != null) {
        query = query.eq('action_type', _selectedAction!);
      }
      
      final data = await query.order('timestamp', ascending: false);
      final List<Map<String, dynamic>> logs = List<Map<String, dynamic>>.from(data);
      final mappedLogs = logs.map((l) => {
        ...l,
        'created_at': l['timestamp'],
      }).toList();

      final file = await PdfService().generateAuditReport(logs: mappedLogs);
      
      final bytes = await file.readAsBytes();
      final String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Audit PDF',
        fileName: 'Audit_Report_${_selectedAction ?? 'All'}_${DateFormat('yyyyMMdd').format(DateTime.now())}.pdf',
        type: FileType.custom,
        allowedExtensions: ['pdf'],
        bytes: bytes,
      );

      if (outputFile != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Report saved to: $outputFile'), backgroundColor: Colors.green)
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _exportAuditCsv(BuildContext context) async {
    try {
      var query = _supabase.from('audit_logs').select();
      if (_selectedAction != null) {
        query = query.eq('action_type', _selectedAction!);
      }
      
      final data = await query.order('timestamp', ascending: false);
      final logs = List<Map<String, dynamic>>.from(data);
      
      final headers = ['Timestamp', 'Module', 'Action', 'Reason'];
      final rows = logs.map((l) => [
        l['timestamp'],
        l['module_name'],
        l['action_type'],
        l['reason'] ?? 'N/A',
      ]).toList();

      final result = await ExportService().exportToCsv(
        filename: 'Audit_Log_${_selectedAction ?? 'All'}_${DateFormat('yyyyMMdd').format(DateTime.now())}', 
        headers: headers, 
        rows: rows
      );

      if (result != null && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('CSV saved to: $result'), backgroundColor: Colors.green)
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e'), backgroundColor: Colors.red));
      }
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
