import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class StaffActivityHistoryScreen extends StatefulWidget {
  final bool showAppBar;
  const StaffActivityHistoryScreen({super.key, this.showAppBar = true});

  @override
  State<StaffActivityHistoryScreen> createState() => _StaffActivityHistoryScreenState();
}

class _StaffActivityHistoryScreenState extends State<StaffActivityHistoryScreen> with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  late TabController _tabController;
  String? _selectedUserId;
  List<Map<String, dynamic>> _staff = const [];
  bool _isLoadingStaff = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadStaff();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadStaff() async {
    try {
      final data = await _supabase
          .from('profiles')
          .select('id, full_name, email, role')
          .neq('role', 'admin')
          .order('full_name', ascending: true);
      if (!mounted) return;
      setState(() {
        _staff = List<Map<String, dynamic>>.from(data);
        _isLoadingStaff = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoadingStaff = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load staff: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xFF4A148C), Color(0xFFAD1457)],
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.manage_search_rounded, color: Colors.white70),
                  const SizedBox(width: 12),
                  Text(
                    'Staff Activity History',
                    style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _isLoadingStaff
                  ? const LinearProgressIndicator()
                  : DropdownButtonFormField<String>(
                      initialValue: _selectedUserId,
                      decoration: InputDecoration(
                        labelText: 'Select Staff',
                        labelStyle: GoogleFonts.outfit(color: Colors.white70),
                        filled: true,
                        fillColor: Colors.white12,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                      ),
                      dropdownColor: const Color(0xFF160D0B),
                      iconEnabledColor: Colors.white70,
                      items: _staff
                          .map(
                            (s) => DropdownMenuItem(
                              value: s['id'] as String,
                              child: Text(
                                '${s['full_name'] ?? 'Staff'} (${s['role']})',
                                style: GoogleFonts.outfit(fontSize: 13),
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        setState(() => _selectedUserId = val);
                      },
                    ),
              const SizedBox(height: 16),
              TabBar(
                controller: _tabController,
                indicatorColor: Colors.white,
                labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold),
                unselectedLabelStyle: GoogleFonts.outfit(fontWeight: FontWeight.normal),
                tabs: const [
                  Tab(text: 'Actions', icon: Icon(Icons.history_rounded, size: 20)),
                  Tab(text: 'Logins', icon: Icon(Icons.login_rounded, size: 20)),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: _selectedUserId == null
              ? Center(
                  child: Text(
                    'Select a staff member to view their recent activity.',
                    style: GoogleFonts.outfit(color: Colors.white60),
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _ActivityList(userId: _selectedUserId!),
                    _LoginHistoryList(userId: _selectedUserId!),
                  ],
                ),
        ),
      ],
    );
  }
}

class _LoginHistoryList extends StatelessWidget {
  final String userId;
  const _LoginHistoryList({required this.userId});

  @override
  Widget build(BuildContext context) {
    final supabase = Supabase.instance.client;
    final formatter = DateFormat('dd MMM yyyy • hh:mm a');

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: supabase
          .from('user_login_history')
          .stream(primaryKey: ['id'])
          .eq('user_id', userId)
          .order('login_at', ascending: false)
          .limit(5),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final records = snapshot.data ?? [];
        if (records.isEmpty) {
          return Center(
            child: Text(
              'No login history found for this staff member.',
              style: GoogleFonts.outfit(color: Colors.white60),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: records.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final record = records[index];
            final tsStr = record['login_at']?.toString();
            DateTime? ts;
            if (tsStr != null) {
              ts = DateTime.tryParse(tsStr);
            }
            final tsLabel = ts != null ? formatter.format(ts.toLocal()) : 'Unknown time';
            final device = (record['device_label'] as String?) ?? 'Unknown Device';
            final platform = (record['platform'] as String?) ?? 'unknown';

            IconData platformIcon = Icons.devices;
            if (platform.contains('android')) platformIcon = Icons.android;
            if (platform.contains('ios') || platform.contains('macos')) platformIcon = Icons.apple;
            if (platform.contains('windows')) platformIcon = Icons.window;

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF160D0B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(platformIcon, color: Colors.white70, size: 20),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          device,
                          style: GoogleFonts.outfit(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Authenticated via ${record['auth_method'] ?? 'unknown'}',
                          style: GoogleFonts.outfit(fontSize: 12, color: Colors.white38),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    tsLabel,
                    style: GoogleFonts.outfit(fontSize: 11, color: Colors.white54),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}
class _ActivityList extends StatelessWidget {
  final String userId;
  const _ActivityList({required this.userId});

  @override
  Widget build(BuildContext context) {
    final supabase = Supabase.instance.client;
    final formatter = DateFormat('dd MMM yyyy • hh:mm a');

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: supabase
          .from('audit_logs')
          .stream(primaryKey: ['id'])
          .eq('user_id', userId)
          .order('timestamp', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final logs = snapshot.data ?? [];
        if (logs.isEmpty) {
          return Center(
            child: Text(
              'No recent actions recorded for this staff member.',
              style: GoogleFonts.outfit(color: Colors.white60),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(20),
          itemCount: logs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final log = logs[index];
            final tsStr = log['timestamp']?.toString();
            DateTime? ts;
            if (tsStr != null) {
              ts = DateTime.tryParse(tsStr);
            }
            final tsLabel = ts != null ? formatter.format(ts.toLocal()) : 'Unknown time';
            final module = (log['module_name'] as String?) ?? 'UNKNOWN_MODULE';
            final action = (log['action_type'] as String?) ?? 'ACTION';
            final reason = (log['reason'] as String?) ?? '';

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF160D0B),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: Colors.white10,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          action.toUpperCase(),
                          style: GoogleFonts.outfit(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: Colors.orangeAccent,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          module.replaceAll('_', ' '),
                          style: GoogleFonts.outfit(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        tsLabel,
                        style: GoogleFonts.outfit(fontSize: 11, color: Colors.white54),
                      ),
                    ],
                  ),
                  if (reason.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      reason,
                      style: GoogleFonts.outfit(fontSize: 12, color: Colors.white70),
                    ),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }
}

