import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';

class RealTimeAttendanceBoard extends StatefulWidget {
  const RealTimeAttendanceBoard({super.key});

  @override
  State<RealTimeAttendanceBoard> createState() => _RealTimeAttendanceBoardState();
}

class _RealTimeAttendanceBoardState extends State<RealTimeAttendanceBoard> {
  final _supabase = Supabase.instance.client;
  final _today = DateTime.now().toIso8601String().split('T')[0];

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Live Status Board', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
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
      body: StreamBuilder<List<Map<String, dynamic>>>(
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
      ),
    );
  }

  Widget _buildBoard(List<Map<String, dynamic>> profiles, List<Map<String, dynamic>> attendance, List<Map<String, dynamic>> leaves, Color primaryColor) {
    final List<Map<String, dynamic>> present = [];
    final List<Map<String, dynamic>> late = [];
    final List<Map<String, dynamic>> onLeave = [];
    final List<Map<String, dynamic>> absent = [];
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
          late.add(profile);
        } else if (status == 'absent') {
          absent.add(profile);
        } else {
          present.add(profile); // Default to present if status unknown
        }
      }
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          _buildStatGrid(present.length, late.length, onLeave.length, absent.length, notLoggedIn.length),
          const SizedBox(height: 32),
          _buildCategoryList('Present', present, Colors.green),
          _buildCategoryList('Late', late, Colors.orange),
          _buildCategoryList('On Leave', onLeave, Colors.blue),
          _buildCategoryList('Absent', absent, Colors.red),
          _buildCategoryList('Not Logged In', notLoggedIn, Colors.grey),
        ],
      ),
    );
  }

  Widget _buildStatGrid(int p, int l, int lv, int a, int n) {
    return GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      mainAxisSpacing: 12,
      crossAxisSpacing: 12,
      childAspectRatio: 1.5,
      children: [
        _StatItem('Present', p, Colors.green),
        _StatItem('Late', l, Colors.orange),
        _StatItem('On Leave', lv, Colors.blue),
        _StatItem('Absent', a, Colors.red),
        _StatItem('Pending', n, Colors.grey),
      ],
    );
  }

  Widget _StatItem(String label, int value, Color color) {
    return Container(
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('$value', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: color)),
          Text(label, style: GoogleFonts.outfit(fontSize: 10, color: color.withOpacity(0.8))),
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
              title: Text(profile['full_name'] ?? 'Staff Member', style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w500)),
              subtitle: Text(profile['employee_id'] ?? '-', style: GoogleFonts.outfit(fontSize: 10, color: Colors.black38)),
            );
          },
        ),
        const SizedBox(height: 16),
      ],
    );
  }
}
