import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';

class RealTimeAttendanceBoard extends StatefulWidget {
  final bool showAppBar;
  const RealTimeAttendanceBoard({super.key, this.showAppBar = true});

  @override
  State<RealTimeAttendanceBoard> createState() => _RealTimeAttendanceBoardState();
}

class _RealTimeAttendanceBoardState extends State<RealTimeAttendanceBoard> {
  final _supabase = Supabase.instance.client;
  final _today = DateTime.now().toIso8601String().split('T')[0];

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final body = StreamBuilder<List<Map<String, dynamic>>>(
      stream: _supabase.from('profiles').stream(primaryKey: ['id']),
      builder: (context, profileSnapshot) {
        if (!profileSnapshot.hasData) return const Center(child: CircularProgressIndicator());
        final profiles = profileSnapshot.data!.where((p) => p['role'] == 'teacher').toList();

        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: _supabase.from('attendance').stream(primaryKey: ['id']).eq('date', _today),
          builder: (context, attendanceSnapshot) {
            final attendanceData = attendanceSnapshot.data ?? [];
            
            return StreamBuilder<List<Map<String, dynamic>>>(
              stream: _supabase.from('leave_requests')
                  .stream(primaryKey: ['id'])
                  .eq('status', 'approved'),
              builder: (context, leaveSnapshot) {
                final allApprovedLeaves = leaveSnapshot.data ?? [];
                final leaves = allApprovedLeaves.where((l) {
                  final start = l['start_date'] as String;
                  final end = l['end_date'] as String;
                  return start.compareTo(_today) <= 0 && end.compareTo(_today) >= 0;
                }).toList();
                
                return _buildBoard(profiles, attendanceData, leaves, primaryColor);
              },
            );
          },
        );
      },
    );

    if (!widget.showAppBar) return body;

    return Scaffold(
      backgroundColor: const Color(0xFF1A0F0B),
      appBar: AppBar(
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        title: Text('Live Status Board', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18)),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline_rounded),
            onPressed: () {
              showDialog(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('Status Legend'),
                  content: const Text(
                    'Present: Checked in within shift timing.\n'
                    'Late: Checked in after late threshold.\n'
                    'On Leave: Approved leave request exists for today.\n'
                    'Absent: Marked absent by system or early checkout.\n'
                    'Not Logged In: No activity recorded for today yet.'
                  ),
                  actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Got it'))],
                ),
              );
            },
          )
        ],
      ),
      body: body,
    );
  }

  Widget _buildBoard(List<Map<String, dynamic>> profiles, List<Map<String, dynamic>> attendance, List<Map<String, dynamic>> leaves, Color primaryColor) {
    final List<Map<String, dynamic>> present = [];
    final List<Map<String, dynamic>> lateStaff = [];
    final List<Map<String, dynamic>> onLeave = [];
    final List<Map<String, dynamic>> absentList = [];
    final List<Map<String, dynamic>> notLoggedIn = [];

    for (var profile in profiles) {
      final userId = profile['id'];
      final att = attendance.firstWhere((a) => a['user_id'] == userId, orElse: () => {});
      final leave = leaves.firstWhere((l) => l['user_id'] == userId, orElse: () => {});

      if (leave.isNotEmpty) {
        onLeave.add(profile);
      } else if (att.isEmpty) {
        notLoggedIn.add(profile);
      } else {
        final status = att['status'];
        if (status == 'present') {
          present.add(profile);
        } else if (status == 'late') {
          lateStaff.add(profile);
        } else if (status == 'absent') {
          absentList.add(profile);
        } else {
          present.add(profile); // Default to present if status unknown
        }
      }
    }

    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.topCenter,
          radius: 1.5,
          colors: [Color(0xFF2A120D), Color(0xFF1A0F0B)],
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          children: [
            _buildStatGrid(present.length, lateStaff.length, onLeave.length, absentList.length, notLoggedIn.length),
            const SizedBox(height: 48),
            _buildCategoryList('Present', present, Colors.green),
            _buildCategoryList('Late', lateStaff, Colors.orange),
            _buildCategoryList('On Leave', onLeave, Colors.blue),
            _buildCategoryList('Absent', absentList, Colors.red),
            _buildCategoryList('Pending', notLoggedIn, Colors.grey),
          ],
        ),
      ),
    );
  }

  Widget _buildStatGrid(int p, int l, int lv, int a, int n) {
    return Column(
      children: [
        Row(children: [
          Expanded(child: _StatItem('Present', p, Colors.green, Icons.check_circle_outline)),
          const SizedBox(width: 16),
          Expanded(child: _StatItem('Late', l, Colors.orange, Icons.history_rounded)),
          const SizedBox(width: 16),
          Expanded(child: _StatItem('On Leave', lv, Colors.blue, Icons.event_busy_rounded)),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          Expanded(child: _StatItem('Absent', a, Colors.redAccent, Icons.cancel_outlined)),
          const SizedBox(width: 16),
          Expanded(child: _StatItem('Pending', n, Colors.grey, Icons.hourglass_empty_rounded)),
          const Spacer(flex: 1),
          const SizedBox(width: 16),
        ]),
      ],
    );
  }

  Widget _StatItem(String label, int value, Color color, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Icon(icon, color: color, size: 20),
              Text('$value', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
            ],
          ),
          const SizedBox(height: 8),
          Text(label, style: GoogleFonts.outfit(fontSize: 12, color: color.withOpacity(0.9), fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }

  Widget _buildCategoryList(String title, List<Map<String, dynamic>> items, Color color) {
    if (items.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              Container(width: 4, height: 16, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
              const SizedBox(width: 8),
              Text(title, style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold, color: color)),
              const Spacer(),
              Text('${items.length}', style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey)),
            ],
          ),
        ),
        ListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final profile = items[index];
            return ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                radius: 16,
                backgroundColor: color.withOpacity(0.1),
                backgroundImage: profile['avatar_url'] != null ? NetworkImage(profile['avatar_url']) : null,
                child: profile['avatar_url'] == null ? Icon(Icons.person, size: 16, color: color) : null,
              ),
              title: Text(
                profile['full_name'] ?? 'Staff Member',
                style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white.withOpacity(0.9)),
              ),
              subtitle: Text(
                profile['employee_id'] ?? '-',
                style: GoogleFonts.outfit(fontSize: 11, color: Colors.white38),
              ),
              trailing: const Icon(Icons.chevron_right_rounded, color: Colors.white10, size: 16),
            );
          },
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
