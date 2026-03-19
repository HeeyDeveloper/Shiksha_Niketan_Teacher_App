import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../core/navigation/view_arguments_provider.dart';

class NotificationScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const NotificationScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends ConsumerState<NotificationScreen> {
  final _supabase = Supabase.instance.client;
  late final String? _userId;
  late final Stream<List<Map<String, dynamic>>>? _notificationsStream;
  Future<List>? _broadcastsFuture;

  static const _headerGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
  );

  @override
  void initState() {
    super.initState();
    _userId = _supabase.auth.currentUser?.id;
    _notificationsStream = _userId == null
        ? null
        : _supabase
            .from('notifications')
            .stream(primaryKey: ['id'])
            .eq('user_id', _userId!)
            .order('created_at', ascending: false)
            .limit(30)
            .asBroadcastStream();
    if (_userId != null) {
      _broadcastsFuture = _loadBroadcasts(_userId!);
    }
    _markAllAsRead();
  }

  Future<void> _markAllAsRead() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId != null) {
      try {
        await _supabase.from('notifications')
            .update({'is_read': true})
            .eq('user_id', userId)
            .eq('is_read', false);
      } catch (e) {
        debugPrint('Mark-as-read error: $e');
      }
    }
  }

  Future<void> _deleteAllAlerts() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF2A0E04),
        title: Text('Delete All Alerts', style: GoogleFonts.outfit(color: Colors.white)),
        content: Text('Are you sure you want to permanently delete all alerts?', 
            style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete', style: GoogleFonts.outfit(color: Colors.redAccent)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        // Delete personal notifications
        await _supabase.from('notifications').delete().eq('user_id', userId);
        
        // Delete broadcast receipts (this hides the broadcast from the user's view)
        await _supabase.from('broadcast_receipts').delete().eq('staff_id', userId);
        
        if (mounted) {
          setState(() {
            _broadcastsFuture = _loadBroadcasts(userId);
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('All alerts deleted')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error deleting alerts: $e')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Integrated Back Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: const BoxDecoration(
            gradient: _headerGradient,
          ),
          child: SafeArea(
            bottom: false,
            child: Row(
              children: [
                IconButton(
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  onPressed: () => ref.read(appNavigationProvider.notifier).goBack(),
                ),
                Expanded(
                  child: Text(
                    'Campus Alerts', 
                    style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white),
                  ),
                ),
                TextButton(
                  onPressed: _deleteAllAlerts,
                  child: Text('Delete all', style: GoogleFonts.outfit(color: Colors.black, fontSize: 12, fontWeight: FontWeight.bold)),
                ),
                TextButton(
                  onPressed: () async {
                    final userId = _supabase.auth.currentUser?.id;
                    if (userId != null) {
                      await _supabase.from('notifications').update({'is_read': true}).eq('user_id', userId);
                    }
                  },
                  child: Text('Mark all read', style: GoogleFonts.outfit(color: Colors.black, fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: _userId == null
              ? const Center(child: Text('Please login to see notifications', style: TextStyle(color: Colors.white38)))
              : StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _notificationsStream,
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                    final notifications = (snapshot.data ?? []);

                    // Also load broadcast messages as notifications
                    return FutureBuilder<List>(
                      future: _broadcastsFuture,
                      builder: (context, bcastSnap) {
                        final broadcasts = bcastSnap.data ?? [];
                        final allItems = [
                          ...broadcasts.map((b) => <String, dynamic>{
                            ...Map<String, dynamic>.from(b),
                            '_is_broadcast': true,
                            'title': '[Broadcast] ${b['broadcast_messages']?['title'] ?? 'Alert'}',
                            'type': 'broadcast',
                            'is_read': b['is_read'] == true,
                          }),
                          ...notifications,
                        ]..sort((a, b) =>
                            (b['created_at'] ?? '').compareTo(a['created_at'] ?? ''));

                        if (allItems.isEmpty) {
                          return Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                            const Icon(Icons.notifications_none_rounded, size: 64, color: Color(0xFFF2A23A)),
                            const SizedBox(height: 16),
                            Text('No alerts yet!', style: GoogleFonts.outfit(color: Colors.white38)),
                          ]));
                        }

                        return ListView.builder(
                          padding: const EdgeInsets.all(20),
                          itemCount: allItems.length,
                          itemBuilder: (context, index) => _buildNotificationTile(allItems[index], _userId!, context),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }

  Future<List> _loadBroadcasts(String userId) async {
    try {
      // Get broadcasts this user hasn't read yet via broadcast_receipts
      final receipts = await _supabase
          .from('broadcast_receipts')
          .select('broadcast_id, is_read, broadcast_messages(*)')
          .eq('staff_id', userId)
          .order('delivered_at', ascending: false);
      return receipts;
    } catch (e) {
      return [];
    }
  }

  Widget _buildNotificationTile(Map<String, dynamic> n, String userId, BuildContext context) {
    final bool isRead = n['is_read'] == true;
    final bool isBroadcast = n['_is_broadcast'] == true;
    final String type = n['type'] ?? 'info';
    final createdAt = n['created_at'] != null
        ? DateFormat('dd MMM, hh:mm a').format(DateTime.parse(n['created_at']).toLocal())
        : '';

    Color accentColor = _typeColor(type);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isRead
              ? [const Color(0xFF2A0E04), const Color(0xFF3A1204)]
              : [const Color(0xFF3A1204), const Color(0xFF4B230D)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isRead ? Colors.white10 : accentColor.withValues(alpha: 0.4)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        leading: Container(
          width: 42, height: 42,
          decoration: BoxDecoration(
            color: accentColor.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(12),
            image: const DecorationImage(
              image: AssetImage('assets/logo1.jpg'),
              fit: BoxFit.cover,
            ),
          ),
        ),
        title: Row(children: [
          if (!isRead)
            Container(
              width: 8, height: 8,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(color: accentColor, shape: BoxShape.circle),
            ),
          Expanded(child: Text(n['title'] ?? 'Alert',
              style: GoogleFonts.outfit(
                  fontWeight: isRead ? FontWeight.normal : FontWeight.bold,
                  color: Colors.white, fontSize: 14))),
        ]),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 4),
          Text(isBroadcast
              ? (n['broadcast_messages']?['message'] ?? n['message'] ?? '')
              : (n['message'] ?? ''),
              style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12), maxLines: 2, overflow: TextOverflow.ellipsis),
          if (isBroadcast && n['broadcast_messages']?['attachment_url'] != null) ...[
            const SizedBox(height: 8),
            _buildAttachmentView(n['broadcast_messages'], context),
          ],
          const SizedBox(height: 4),
          Text(createdAt, style: GoogleFonts.outfit(color: Colors.white24, fontSize: 11)),
        ]),
        onTap: () async {
          if (!isRead && !isBroadcast) {
            await _supabase.from('notifications').update({'is_read': true}).eq('id', n['id']);
          }
          if (isBroadcast) {
            await _supabase.from('broadcast_receipts')
                .update({'is_read': true, 'read_at': DateTime.now().toIso8601String()})
                .eq('broadcast_id', n['broadcast_id'])
                .eq('staff_id', userId);
          }
          if (context.mounted) {
            final type = n['type'] ?? '';
            final title = (n['title'] ?? '').toLowerCase();
            
            try {
              final profile = await _supabase.from('profiles').select('role').eq('id', userId).single();
              final role = profile['role'];
              if (!context.mounted) return;

              ViewId? targetView;
              
              if (type == 'leave' || title.contains('leave')) {
                targetView = (role == 'admin') ? ViewId.adminLeaveManagement : ViewId.leaveHistory;
              } else if (type == 'attendance_correction' || title.contains('correction')) {
                targetView = (role == 'admin') ? ViewId.attendanceCorrectionReview : ViewId.myAttendance;
              } else if (type == 'salary_alert' || title.contains('salary')) {
                targetView = (role == 'admin') ? ViewId.financeInsights : ViewId.myDocuments;
              } else if (type == 'attendance_alert' || title.contains('attendance')) {
                targetView = (role == 'admin') ? ViewId.attendanceIntelligence : ViewId.myAttendance;
              } else if (type == 'advance_status' || type == 'advance_request' || title.contains('advance')) {
                if (role == 'admin') {
                  ref.read(viewArgumentsProvider.notifier).setArguments('staffFinances', {'initialIndex': 1});
                  targetView = ViewId.staffFinances;
                } else {
                  targetView = ViewId.advanceSalary;
                }
              } else if (type == 'fee_reminder' || type == 'fee' || title.contains('fee')) {
                if (role == 'admin') targetView = ViewId.feeManagement;
              } else if (type == 'academic' || title.contains('session') || title.contains('academic')) {
                targetView = (role == 'admin') ? ViewId.academicYears : null;
              } else if (title.contains('calendar') || title.contains('holiday') || title.contains('event') || title.contains('reminder')) {
                ref.read(viewArgumentsProvider.notifier).setArguments('calendar', {'initialIndex': 2});
                targetView = ViewId.calendar;
              } else if (type == 'penalty_appeal_submission' || type == 'penalty_appeal_update' || title.contains('penalty') || title.contains('appeal')) {
                if (role == 'admin') {
                  ref.read(viewArgumentsProvider.notifier).setArguments('staffFinances', {'initialIndex': 2});
                  targetView = ViewId.staffFinances;
                } else {
                  targetView = ViewId.deductionsAppeals;
                }
              }

              if (targetView != null) {
                ref.read(appNavigationProvider.notifier).navigateTo(targetView);
              }
            } catch (e) {
              debugPrint('Navigation error: $e');
            }
          }
        },
      ),
    );
  }

  Color _typeColor(String type) => switch (type) {
    'salary_alert'   => const Color(0xFFF2A23A),
    'attendance_alert' => Colors.blueAccent,
    'leave'          => Colors.purpleAccent,
    'advance_status' => Colors.tealAccent,
    'advance_request'=> Colors.orange,
    'fee_reminder'   => Colors.redAccent,
    'broadcast'      => const Color(0xFFE38FA2),
    _                => Colors.white54,
  };

  Widget _buildAttachmentView(Map<String, dynamic> b, BuildContext context) {
    final url = b['attachment_url'];
    final name = b['attachment_name'] ?? 'File';
    final type = (b['attachment_type'] ?? '').toString().toLowerCase();
    final isImage = type == 'jpg' || type == 'jpeg' || type == 'png';

    return GestureDetector(
      onTap: () async {
        final uri = Uri.parse(url);
        if (await canLaunchUrl(uri)) {
          await launchUrl(uri);
        }
      },
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isImage)
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.network(
                  url,
                  width: 32,
                  height: 32,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(Icons.image_rounded, size: 20, color: Colors.white38),
                ),
              )
            else
              const Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFF2A23A), size: 24),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                name,
                style: GoogleFonts.outfit(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.open_in_new_rounded, size: 14, color: Colors.white38),
          ],
        ),
      ),
    );
  }
}
