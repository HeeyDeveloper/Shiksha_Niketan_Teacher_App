import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:fl_chart/fl_chart.dart';

class PerformanceAnalyticsScreen extends StatefulWidget {
  final bool showAppBar;
  const PerformanceAnalyticsScreen({super.key, this.showAppBar = true});

  @override
  State<PerformanceAnalyticsScreen> createState() => _PerformanceAnalyticsScreenState();
}

class _PerformanceAnalyticsScreenState extends State<PerformanceAnalyticsScreen> {
  final _supabase = Supabase.instance.client;

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildQuickStats(),
          const SizedBox(height: 32),
          _buildRatingDistribution(primaryColor),
          const SizedBox(height: 32),
          _buildTopPerformers(primaryColor),
        ],
      ),
    );
  }

  Widget _buildQuickStats() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _supabase.from('performance_reviews').select(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        final reviews = snapshot.data!;
        
        double avgRating = reviews.isEmpty ? 0 : reviews.map((r) => r['rating'] as int).reduce((a, b) => a + b) / reviews.length;
        double totalIncrements = reviews.fold(0.0, (sum, r) => sum + (r['increment_amount'] as num).toDouble());

        return Row(
          children: [
            Expanded(child: _statCard('Avg Rating', avgRating.toStringAsFixed(1), Icons.star_rounded, Colors.amber)),
            const SizedBox(width: 16),
            Expanded(child: _statCard('Total Increments', '₹${(totalIncrements / 1000).toStringAsFixed(1)}K', Icons.trending_up_rounded, Colors.greenAccent)),
          ],
        );
      },
    );
  }

  Widget _statCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color),
          const SizedBox(height: 12),
          Text(value, style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
          Text(title, style: GoogleFonts.outfit(fontSize: 12, color: Colors.white54)),
        ],
      ),
    );
  }

  Widget _buildRatingDistribution(Color primaryColor) {
    return Container(
      height: 300,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Rating Distribution', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 24),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _supabase.from('performance_reviews').select('rating'),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final ratings = snapshot.data!.map((r) => r['rating'] as int).toList();
                
                Map<int, int> counts = {1: 0, 2: 0, 3: 0, 4: 0, 5: 0};
                for (var r in ratings) {
                  counts[r] = (counts[r] ?? 0) + 1;
                }

                return BarChart(
                  BarChartData(
                    alignment: BarChartAlignment.spaceAround,
                    maxY: counts.values.isEmpty ? 10 : (counts.values.reduce((a, b) => a > b ? a : b).toDouble() + 1),
                    barGroups: counts.entries.map((e) => BarChartGroupData(
                      x: e.key,
                      barRods: [
                        BarChartRodData(
                          toY: e.value.toDouble(),
                          color: primaryColor,
                          width: 20,
                          borderRadius: BorderRadius.circular(4),
                        )
                      ],
                    )).toList(),
                    titlesData: FlTitlesData(
                      leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (value, meta) => Text('${value.toInt()} ★', style: const TextStyle(color: Colors.white54, fontSize: 10)),
                        ),
                      ),
                    ),
                    gridData: FlGridData(show: false),
                    borderData: FlBorderData(show: false),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopPerformers(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Staff Performance Overview', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 16),
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _supabase.from('performance_reviews').select('*, profiles(full_name, employee_id)').order('rating', ascending: false).limit(5),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const SizedBox();
              final staff = snapshot.data!;

              return ListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: staff.length,
                itemBuilder: (context, index) {
                  final s = staff[index];
                  final profile = s['profiles'] as Map<String, dynamic>;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(profile['full_name'] ?? 'Unknown', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    subtitle: Text('Rating: ${s['rating']} Stars', style: const TextStyle(color: Colors.white54, fontSize: 12)),
                    trailing: Icon(Icons.star_rounded, color: Colors.amber, size: 20),
                  );
                },
              );
            },
          ),
        ],
      ),
    );
  }
}
