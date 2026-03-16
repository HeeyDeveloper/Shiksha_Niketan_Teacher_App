import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';

class MySalaryHistoryScreen extends StatefulWidget {
  const MySalaryHistoryScreen({super.key});

  @override
  State<MySalaryHistoryScreen> createState() => _MySalaryHistoryScreenState();
}

class _MySalaryHistoryScreenState extends State<MySalaryHistoryScreen> {
  final _supabase = Supabase.instance.client;

  @override
  Widget build(BuildContext context) {
    final userId = _supabase.auth.currentUser?.id;

    return Scaffold(
      backgroundColor: const Color(0xFF0F0F12),
      appBar: AppBar(
        title: Text('Salary History', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _supabase.from('staff_salary_history')
            .stream(primaryKey: ['id'])
            .eq('staff_id', userId!)
            .order('created_at', ascending: false),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final history = snapshot.data!;

          if (history.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                   Icon(Icons.history_rounded, size: 64, color: Colors.white24),
                  const SizedBox(height: 16),
                  Text('No salary updates yet', style: GoogleFonts.outfit(color: Colors.white54)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: history.length,
            itemBuilder: (context, index) {
              final item = history[index];
              return Container(
                margin: const EdgeInsets.only(bottom: 20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Column(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(color: Colors.greenAccent, shape: BoxShape.circle),
                        ),
                        if (index != history.length - 1)
                          Container(width: 2, height: 100, color: Colors.white12),
                      ],
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(color: Colors.white12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              DateFormat('dd MMM yyyy').format(DateTime.parse(item['created_at'])),
                              style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12),
                            ),
                            const SizedBox(height: 8),
                            Text(item['increment_reason'] ?? 'Salary Adjustment', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 16),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                _salaryDetail('Previous', '₹${(item['previous_salary'] as num).toStringAsFixed(0)}'),
                                _salaryDetail('Increment', '+₹${(item['increment_amount'] as num).toStringAsFixed(0)}', isPositive: true),
                                _salaryDetail('New Basic', '₹${(item['new_salary'] as num).toStringAsFixed(0)}', isBold: true),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _salaryDetail(String label, String value, {bool isPositive = false, bool isBold = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GoogleFonts.outfit(color: Colors.white54, fontSize: 10)),
        Text(
          value,
          style: GoogleFonts.outfit(
            color: isPositive ? Colors.greenAccent : Colors.white,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            fontSize: isBold ? 14 : 12,
          ),
        ),
      ],
    );
  }
}
