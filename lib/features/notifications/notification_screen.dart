import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../admin/admin_leave_management_screen.dart';
import '../attendance/leave_status_screen.dart';

class NotificationScreen extends StatefulWidget {
  const NotificationScreen({super.key});

  @override
  State<NotificationScreen> createState() => _NotificationScreenState();
}

class _NotificationScreenState extends State<NotificationScreen> {
  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _markAllAsRead();
  }

  Future<void> _markAllAsRead() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId != null) {
      try {
        await _supabase.from('notifications').update({'is_read': true}).eq('user_id', userId).eq('is_read', false);
      } catch (e) {
        debugPrint('Error marking notifications as read: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final userId = _supabase.auth.currentUser?.id;

    return Scaffold(
      appBar: AppBar(
        title: Text('Campus Alerts', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        actions: [
          TextButton(
            onPressed: () async {
              if (userId != null) {
                await _supabase.from('notifications').update({'is_read': true}).eq('user_id', userId);
              }
            },
            child: const Text('Mark all as read', style: TextStyle(color: Colors.white70, fontSize: 12)),
          ),
        ],
      ),
      body: userId == null 
        ? const Center(child: Text('Please login to see notifications'))
          : StreamBuilder<List<Map<String, dynamic>>>(
            stream: _supabase.from('notifications').stream(primaryKey: ['id']).eq('user_id', userId),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final notifications = (snapshot.data ?? [])
                ..sort((a, b) => (b['created_at'] ?? '').compareTo(a['created_at'] ?? ''));
              
              if (notifications.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.notifications_none_rounded, size: 64, color: Colors.white10),
                      const SizedBox(height: 16),
                      Text('No alerts yet!', style: GoogleFonts.outfit(color: Colors.white24)),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: notifications.length,
                itemBuilder: (context, index) {
                  final n = notifications[index];
                  final bool isRead = n['is_read'] ?? false;
                  
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: isRead ? const Color(0xFF160D0B) : primaryColor.withOpacity(0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: isRead ? Colors.white.withOpacity(0.05) : primaryColor.withOpacity(0.2)),
                    ),
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: isRead ? Colors.white10 : primaryColor.withOpacity(0.1),
                        child: Icon(
                          _getIcon(n['type'] ?? 'info'), 
                          color: isRead ? Colors.white38 : primaryColor,
                          size: 20,
                        ),
                      ),
                      title: Text(n['title'] ?? 'Alert', 
                        style: GoogleFonts.outfit(fontWeight: isRead ? FontWeight.normal : FontWeight.bold, color: Colors.white)),
                      subtitle: Text(n['message'] ?? '', 
                        style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12)),
                      onTap: () async {
                        if (!isRead) {
                          await _supabase.from('notifications').update({'is_read': true}).eq('id', n['id']);
                        }
                        
                        // Navigation Logic based on Type or Keywords
                        if (context.mounted) {
                          final type = n['type'] ?? '';
                          final title = (n['title'] ?? '').toLowerCase();
                          final message = (n['message'] ?? '').toLowerCase();

                          if (type == 'leave' || title.contains('leave') || message.contains('leave')) {
                            // Fetch user role to decide navigation destination
                            try {
                              final profile = await _supabase.from('profiles').select('role').eq('id', userId).single();
                              if (context.mounted) {
                                if (profile['role'] == 'admin') {
                                  Navigator.push(context, MaterialPageRoute(builder: (_) => const AdminLeaveManagementScreen()));
                                } else {
                                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LeaveStatusScreen()));
                                }
                              }
                            } catch (e) {
                              debugPrint('Error navigating from notification: $e');
                            }
                          }
                        }
                      },
                    ),
                  );
                },
              );
            },
          ),
    );
  }

  IconData _getIcon(String type) {
    switch (type) {
      case 'salary': return Icons.payments_rounded;
      case 'fee': return Icons.receipt_long_rounded;
      case 'attendance': return Icons.fact_check_rounded;
      case 'academic': return Icons.school_rounded;
      case 'leave': return Icons.event_busy_rounded;
      default: return Icons.notifications_active_rounded;
    }
  }
}
