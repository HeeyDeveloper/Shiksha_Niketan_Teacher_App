// ignore_for_file: unused_field

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../data/services/whatsapp_service.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_fonts/google_fonts.dart';
import '../../core/utils/stream_resilience.dart';
import '../../data/services/access_control_service.dart';

/// Admin Broadcast Composer Screen
/// Create broadcasts with title, message, audience, priority, and optional schedule
class BroadcastScreen extends ConsumerStatefulWidget {
  const BroadcastScreen({super.key});

  @override
  ConsumerState<BroadcastScreen> createState() => _BroadcastScreenState();
}

class _BroadcastScreenState extends ConsumerState<BroadcastScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  late TabController _tabController;
  final _composeKey = GlobalKey<_ComposeTabState>();

  static const _headerGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
  );
  static const _cardGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _cleanupOldBroadcasts();
  }

  Future<void> _cleanupOldBroadcasts() async {
    if (!AccessControlService().currentUserCanDelete('Broadcast')) return;
    try {
      final fifteenDaysAgo = DateTime.now().subtract(const Duration(days: 15)).toIso8601String();
      
      // Delete old broadcast messages
      // Note: Foreign keys in broadcast_receipts should ideally be ON DELETE CASCADE
      await _supabase.from('broadcast_messages')
          .delete()
          .lt('created_at', fifteenDaysAgo);
          
      debugPrint('Cleanup: Old broadcasts deleted');
    } catch (e) {
      debugPrint('Cleanup error: $e');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: const Color(0xFF1A0800),
          child: TabBar(
            controller: _tabController,
            indicatorColor: const Color(0xFFF2A23A),
            labelColor: const Color(0xFFF2A23A),
            unselectedLabelColor: Colors.white60,
            tabs: const [Tab(text: 'Compose'), Tab(text: 'History')],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _ComposeTab(key: _composeKey, cardGradient: _cardGradient),
              _HistoryTab(cardGradient: _cardGradient),
            ],
          ),
        ),
      ],
    );
  }
}

class _ComposeTab extends StatefulWidget {
  final LinearGradient cardGradient;
  const _ComposeTab({super.key, required this.cardGradient});

  @override
  State<_ComposeTab> createState() => _ComposeTabState();
}

class _ComposeTabState extends State<_ComposeTab> {
  final _supabase = Supabase.instance.client;
  final _titleCtrl   = TextEditingController();
  final _messageCtrl = TextEditingController();
  final _closureDateCtrl = TextEditingController(); 
  final _resumeDateCtrl  = TextEditingController();
  String _targetType = 'staff';
  String _priority   = 'normal';
  bool _isLoading    = false;
  final _whatsappService = WhatsAppService();
  PlatformFile? _pickedFile;
  int _defaultExpiryDays = 7;

  bool get _canEditBroadcast => AccessControlService().currentUserCanEdit('Broadcast');

  @override
  void initState() {
    super.initState();
    _loadExpiryConfig();
  }

  Future<void> _loadExpiryConfig() async {
    try {
      final data = await _supabase.from('system_settings').select().eq('id', 'broadcast_expiry_config').maybeSingle();
      if (data != null && data['value'] != null) {
        setState(() => _defaultExpiryDays = data['value']['default_days'] ?? 7);
      }
    } catch (_) {}
  }

  Future<void> _pickFile() async {
    if (!_canEditBroadcast) return;
    try {
      // Feature: Media Header Alignment - Enforce PDF for all broadcast types
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );
      if (result != null) {
        setState(() => _pickedFile = result.files.first);
      }
    } catch (e) {
      debugPrint('File picker error: $e');
    }
  }

  void _removeFile() {
    if (!_canEditBroadcast) return;
    setState(() => _pickedFile = null);
  }

  Future<String?> _uploadAttachment() async {
    if (_pickedFile == null) return null;
    
    final fileName = '${DateTime.now().millisecondsSinceEpoch}_${_pickedFile!.name}';
    final path = 'broadcasts/$fileName';

    try {
      if (kIsWeb) {
        await StreamResilience.resilientAsync(
          () => _supabase.storage.from('broadcast_files').uploadBinary(path, _pickedFile!.bytes!),
          debugLabel: 'BroadcastUploadWeb',
        );
      } else {
        final file = File(_pickedFile!.path!);
        await StreamResilience.resilientAsync(
          () => _supabase.storage.from('broadcast_files').upload(path, file),
          debugLabel: 'BroadcastUploadDevice',
        );
      }
      return _supabase.storage.from('broadcast_files').getPublicUrl(path);
    } catch (e) {
      debugPrint('Upload error: $e');
      return null;
    }
  }

  Future<void> _sendBroadcast() async {
    if (!_canEditBroadcast) return;
    if (_titleCtrl.text.isEmpty || _messageCtrl.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill title and message')));
      return;
    }
    if (_targetType == 'parent' && (_closureDateCtrl.text.isEmpty || _resumeDateCtrl.text.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill closure and resume dates for parents')));
      return;
    }

    // Feature: Media Header Alignment
    // Broadcast templates now require a DOCUMENT header (PDF only).
    if (_pickedFile == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please attach a PDF document. Broadcast templates require a media header (PDF).'), backgroundColor: Colors.redAccent));
      return;
    }
    if (_pickedFile!.extension?.toLowerCase() != 'pdf') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Only PDF attachments are supported. Please remove the current file and pick a PDF.'), backgroundColor: Colors.redAccent));
      return;
    }
    setState(() => _isLoading = true);

    try {
      final broadcastTitle = _titleCtrl.text.trim();
      final broadcastMsg = _messageCtrl.text.trim();

      // 1. Insert broadcast
      final dbInsertRole = _targetType == 'staff' ? 'accountant' : _targetType;
      
      String? attachmentUrl;
      if (_pickedFile != null) {
        attachmentUrl = await _uploadAttachment();
      }

      final broadcast = await _supabase.from('broadcast_messages').insert({
        'title': broadcastTitle,
        'message': broadcastMsg,
        'target_type': dbInsertRole,
        'priority': _priority,
        'created_by': _supabase.auth.currentUser?.id,
        'attachment_url': attachmentUrl,
        'attachment_name': _pickedFile?.name,
        'attachment_type': _pickedFile?.extension,
        'attachment_size': _pickedFile?.size,
        'expiry_days': _defaultExpiryDays,
      }).select().single();

      // 2. Collect all targets
      final List<Map<String, dynamic>> targets = [];
      final currentUserId = _supabase.auth.currentUser?.id;
      
      // -- Fetch Staff (Profiles) --
      if (_targetType == 'staff') {
        final staffData = await _supabase.from('profiles')
            .select('id, phone, role')
            .neq('role', 'admin');
            
        for (var s in staffData) {
          if (s['id'] == currentUserId) continue; // Skip self
          targets.add({
            'userId': s['id'],
            'phone': s['phone'],
            'role': s['role'],
            'type': 'staff',
          });
        }
      }

      // -- Fetch Parents --
      if (_targetType == 'parent_closure' || _targetType == 'parent_gen') {
        final parentData = await _supabase.from('parents').select('id, phone_number, parent_name');
        for (var p in parentData) {
          targets.add({
            'userId': p['id'],
            'phone': p['phone_number'],
            'name': p['parent_name'] ?? 'Parent',
            'role': 'parent',
            'type': 'parent',
          });
        }
      }

      // 3. Process Broadcast (Receipts, In-app Notifications, WhatsApp)
      if (targets.isNotEmpty) {
        // A. Batch Receipts & Notifications
        final staffTargets = targets.where((t) => t['type'] == 'staff').toList();
        
        if (staffTargets.isNotEmpty) {
          await _supabase.from('broadcast_receipts').insert(
            staffTargets.map((s) => {
              'broadcast_id': broadcast['id'],
              'staff_id': s['userId'],
            }).toList(),
          );
        }

        // B. Push Notifications (Only for Staff/Teachers who exist in the 'profiles' table)
        final notificationTargets = targets.where((t) => t['type'] == 'staff').toList();
        if (notificationTargets.isNotEmpty) {
          await _supabase.from('notifications').insert(
            notificationTargets.map((t) => {
              'user_id': t['userId'],
              'title': broadcastTitle,
              'message': broadcastMsg,
              'type': 'broadcast',
            }).toList(),
          );
        }

        // C. WhatsApp Dispatch
        for (var t in targets) {
          final phone = t['phone'];
          if (phone == null || phone.toString().isEmpty) continue;

          // Template Logic: 
          // Staff: system_alert_notification (1 param)
          // Parent: system_alert_notification_parent (2 params)
          final String combinedMessage = "*$broadcastTitle*: $broadcastMsg";

          try {
            if (_targetType == 'parent_closure') {
              await _whatsappService.sendClosureAlert(
                closureDate: _closureDateCtrl.text.trim(),
                reason: broadcastMsg,
                resumeDate: _resumeDateCtrl.text.trim(),
                toPhone: phone.toString(),
                attachmentUrl: attachmentUrl,
                attachmentType: _pickedFile?.extension,
              );
            } else if (_targetType == 'parent_gen') {
              final isPdf = _pickedFile?.extension?.toLowerCase() == 'pdf';
              await _whatsappService.sendSystemAnnouncement(
                schoolName: 'Shiksha Niketan',
                headerText: broadcastTitle,
                message: broadcastMsg,
                toPhone: phone.toString(),
                pdfUrl: isPdf ? attachmentUrl : null,
                imageUrl: !isPdf ? attachmentUrl : null,
              );
            } else {
              // Staff or other
              await _whatsappService.sendNotification(
                toPhone: phone.toString(),
                message: combinedMessage,
                action: 'system_alert_notification',
                attachmentUrl: attachmentUrl,
                attachmentType: _pickedFile?.extension,
              );
            }
          } catch (e) {
            debugPrint("WA Dispatch error for ${t['userId']}: $e");
          }
        }
      }

      _titleCtrl.clear();
      _messageCtrl.clear();
      _closureDateCtrl.clear();
      _resumeDateCtrl.clear();
      setState(() { 
        _targetType = 'staff'; 
        _priority = 'normal'; 
        _pickedFile = null;
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Broadcast sent to ${targets.length} recipients ✓'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Title
        _inputField(controller: _titleCtrl, label: 'Broadcast Title', icon: Icons.title_rounded),
        const SizedBox(height: 16),

        // Message
        Container(
          decoration: BoxDecoration(
            gradient: widget.cardGradient,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white12),
          ),
          child: TextField(
            controller: _messageCtrl,
            maxLines: 8, // Slightly more space for message
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Message Body',
              labelStyle: const TextStyle(color: Colors.white54),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.all(16),
              prefixIcon: const Padding(
                padding: EdgeInsets.only(left: 12, top: 12),
                child: Icon(Icons.message_rounded, color: Color(0xFFF2A23A)),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Audience
        _buildLabel('Target Audience'),
        _buildSegmented(
          ['staff', 'parent_closure', 'parent_gen'],
          _targetType,
          _canEditBroadcast ? (v) => setState(() => _targetType = v) : null,
        ),
        const SizedBox(height: 16),

        // Template specific fields for parents
        if (_targetType == 'parent_closure') ...[
          _inputField(controller: _closureDateCtrl, label: 'Date(s) of Closure', icon: Icons.calendar_today_rounded),
          const SizedBox(height: 16),
          _inputField(controller: _resumeDateCtrl, label: 'Classes Resume On', icon: Icons.event_available_rounded),
          const SizedBox(height: 16),
        ],

        // Priority
        _buildLabel('Message Priority'),
        _buildSegmented(
          ['normal', 'high', 'urgent'],
          _priority,
          _canEditBroadcast ? (v) => setState(() => _priority = v) : null,
        ),
        const SizedBox(height: 24),

        // Attachment Section
        _buildLabel('Attachment Upload (Optional)'),
        _buildAttachmentSelector(),
        const SizedBox(height: 32),

        // Send Button
        SizedBox(
          width: double.infinity, height: 56,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFF2A23A),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: (!_canEditBroadcast || _isLoading) ? null : _sendBroadcast,
            icon: _isLoading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                : const Icon(Icons.send_rounded, color: Colors.black),
            label: Text('Send Broadcast', style: GoogleFonts.outfit(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        ),
        const SizedBox(height: 24),
        Center(child: Text('⚠ Broadcasts auto-delete after $_defaultExpiryDays days (configurable)',
            style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11))),
      ]),
    );
  }

  Widget _inputField({required TextEditingController controller, required String label, required IconData icon}) {
    return Container(
      decoration: BoxDecoration(
        gradient: widget.cardGradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: TextField(
        controller: controller,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white54),
          prefixIcon: Icon(icon, color: const Color(0xFFF2A23A)),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        ),
      ),
    );
  }

  Widget _buildLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(text, style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
  );

  Widget _buildSegmented(List<String> options, String selected, Function(String)? onSelect) {
    return Container(
      decoration: BoxDecoration(gradient: widget.cardGradient, borderRadius: BorderRadius.circular(20)),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: options.map((opt) {
          final isSelected = opt == selected;
          final label = switch (opt) {
            'staff' => 'Staff',
            'parent_closure' => 'Closure',
            'parent_gen' => 'Parent General',
            _ => opt[0].toUpperCase() + opt.substring(1),
          };
          return Expanded(child: GestureDetector(
            onTap: onSelect == null ? null : () => onSelect(opt),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: isSelected ? const Color(0xFFF2A23A) : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Text(label,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(
                          color: isSelected ? Colors.black : Colors.white54,
                          fontSize: 13,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal)),
                ),
              ),
            ),
          ));
        }).toList(),
      ),
    );
  }
  Widget _buildAttachmentSelector() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: widget.cardGradient,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        children: [
          if (_pickedFile != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  Icon(
                    _pickedFile!.extension?.toLowerCase() == 'pdf' 
                      ? Icons.picture_as_pdf_rounded 
                      : Icons.image_rounded,
                    color: const Color(0xFFF2A23A),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _pickedFile!.name,
                          style: GoogleFonts.outfit(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          '${(_pickedFile!.size / 1024).toStringAsFixed(1)} KB',
                          style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, color: Colors.redAccent, size: 20),
                    onPressed: _canEditBroadcast ? _removeFile : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          SizedBox(
            width: double.infinity,
            child: TextButton.icon(
              onPressed: _canEditBroadcast ? _pickFile : null,
              icon: Icon(_pickedFile == null ? Icons.add_circle_outline_rounded : Icons.edit_note_rounded, color: const Color(0xFFF2A23A)),
              label: Text(
                _pickedFile == null ? 'Upload Attachment (PDF Only)' : 'Replace Attachment',
                style: GoogleFonts.outfit(color: const Color(0xFFF2A23A), fontWeight: FontWeight.w600),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: Colors.white12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _HistoryTab extends StatelessWidget {
  final LinearGradient cardGradient;
  const _HistoryTab({required this.cardGradient});

  Future<void> _deleteBroadcast(BuildContext context, String id) async {
    if (!AccessControlService().currentUserCanDelete('Broadcast')) return;
    unawaited(showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF2A0E04),
        title: Text('Delete Broadcast', style: GoogleFonts.outfit(color: Colors.white)),
        content: Text('Are you sure you want to delete this broadcast?', style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () {
            Navigator.pop(ctx, true);
            _executeDeleteBroadcast(id);
          }, child: const Text('Delete', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    ));
  }

  Future<void> _executeDeleteBroadcast(String id) async {
    if (!AccessControlService().currentUserCanDelete('Broadcast')) return;
    try {
      await Supabase.instance.client.from('broadcast_messages').delete().eq('id', id);
    } catch (e) {
      debugPrint('Delete error: $e');
    }
  }

  Future<void> _deleteAllBroadcasts(BuildContext context) async {
    if (!AccessControlService().currentUserCanDelete('Broadcast')) return;
    unawaited(showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF2A0E04),
        title: Text('Delete All Broadcasts', style: GoogleFonts.outfit(color: Colors.white)),
        content: Text('Are you sure you want to delete all broadcast history?', style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () {
            Navigator.pop(ctx, true);
            _executeDeleteAllBroadcasts();
          }, child: const Text('Delete All', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    ));
  }

  Future<void> _executeDeleteAllBroadcasts() async {
    if (!AccessControlService().currentUserCanDelete('Broadcast')) return;
    try {
      await Supabase.instance.client.from('broadcast_messages').delete().neq('id', '00000000-0000-0000-0000-000000000000');
    } catch (e) {
      debugPrint('Delete all error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final supabase = Supabase.instance.client;
    final canDeleteBroadcast = AccessControlService().currentUserCanDelete('Broadcast');

    return StreamBuilder(
      stream: supabase.from('broadcast_messages').stream(primaryKey: ['id']).order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final msgs = snapshot.data as List;
        if (msgs.isEmpty) {
          return Center(child: Text('No broadcasts sent yet.', style: GoogleFonts.outfit(color: Colors.white38)));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(20),
          itemCount: msgs.length + 1,
          itemBuilder: (context, i) {
            if (i == 0) {
              return Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  children: [
                    Text('History', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 14)),
                    const Spacer(),
                    if (canDeleteBroadcast)
                      TextButton.icon(
                        onPressed: () => _deleteAllBroadcasts(context),
                        icon: const Icon(Icons.delete_sweep_rounded, size: 18, color: Colors.redAccent),
                        label: Text('Delete All', style: GoogleFonts.outfit(color: Colors.redAccent, fontSize: 12)),
                      ),
                  ],
                ),
              );
            }
            final m = msgs[i - 1];
            final created = DateFormat('dd MMM yyyy, hh:mm a')
                .format(DateTime.parse(m['created_at']).toLocal());
            final priority = m['priority'] ?? 'normal';
            final Color priorityColor = switch (priority) {
              'urgent' => Colors.red,
              'high'   => Colors.orange,
              _        => Colors.green,
            };
            final attachmentUrl = m['attachment_url'];
            final attachmentName = m['attachment_name'];
            final attachmentType = m['attachment_type'];

            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: cardGradient,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Expanded(child: Text(m['title'] ?? '',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                        color: priorityColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20)),
                    child: Text(priority.toUpperCase(),
                        style: GoogleFonts.outfit(color: priorityColor, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  if (canDeleteBroadcast)
                    GestureDetector(
                      onTap: () => _deleteBroadcast(context, m['id']),
                      child: const Icon(Icons.delete_outline_rounded, color: Colors.white38, size: 20),
                    ),
                ]),
                const SizedBox(height: 8),
                Text(m['message'] ?? '', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
                
                if (attachmentUrl != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          attachmentType?.toString().toLowerCase() == 'pdf' 
                            ? Icons.picture_as_pdf_rounded 
                            : Icons.image_rounded,
                          color: const Color(0xFFF2A23A),
                          size: 16,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            attachmentName ?? 'Attachment',
                            style: GoogleFonts.outfit(color: Colors.white60, fontSize: 11),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const Icon(Icons.download_rounded, color: Colors.white38, size: 16),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: 12),
                Row(children: [
                  const Icon(Icons.group_outlined, size: 14, color: Colors.white38),
                  const SizedBox(width: 4),
                  Text(
                    m['target_type'] == 'accountant' 
                      ? 'staff' 
                      : (m['target_type'] == 'parent_closure' 
                        ? 'closure' 
                        : (m['target_type'] == 'parent_gen' ? 'general' : (m['target_type'] ?? 'all'))), 
                    style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11)
                  ),
                  const Spacer(),
                  Text(created, style: GoogleFonts.outfit(color: Colors.white24, fontSize: 11)),
                ]),
              ]),
            );
          },
        );
      },
    );
  }
}
