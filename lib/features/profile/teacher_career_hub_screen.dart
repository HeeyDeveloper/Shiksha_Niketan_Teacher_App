// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../core/utils/responsive_util.dart';

class TeacherCareerHubScreen extends ConsumerWidget {
  const TeacherCareerHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {


    return Scaffold(
      appBar: AppBar(
        title: Text('Career & Resignation', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Career Portal',
              style: GoogleFonts.outfit(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Manage your professional records, performance, and institutional transitions.',
              style: GoogleFonts.outfit(
                fontSize: 14,
                color: Colors.white38,
              ),
            ),
            const SizedBox(height: 32),
            LayoutBuilder(
              builder: (context, constraints) {
                final crossAxisCount = ResponsiveUtil.adaptiveGridCount(
                  constraints.maxWidth,
                  minTileWidth: 240,
                  minCount: 1,
                  maxCount: 2,
                );
                final childAspectRatio = ResponsiveUtil.adaptiveCardAspectRatio(
                  constraints.maxWidth,
                  crossAxisCount: crossAxisCount,
                  minHeight: crossAxisCount == 1 ? 120 : 180,
                  maxRatio: 2.0,
                );
                return GridView.count(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  crossAxisCount: crossAxisCount,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: childAspectRatio,
                  children: [
                    _CareerCard(
                      title: 'Performance',
                      subtitle: 'Ratings & Reviews',
                      icon: Icons.star_rounded,
                      color: Colors.amber,
                      onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.myPerformance),
                    ),
                    _CareerCard(
                      title: 'Documents',
                      subtitle: 'Salary & Slips',
                      icon: Icons.folder_shared_rounded,
                      color: Colors.blueAccent,
                      onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.myDocuments),
                    ),
                    _CareerCard(
                      title: 'Salary Growth',
                      subtitle: 'History & Projections',
                      icon: Icons.trending_up_rounded,
                      color: Colors.greenAccent,
                      onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.salaryGrowth),
                    ),
                    _CareerCard(
                      title: 'Resignation',
                      subtitle: 'Portal & Tracker',
                      icon: Icons.exit_to_app_rounded,
                      color: Colors.orangeAccent,
                      onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.submitResignation),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _CareerCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _CareerCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF160D0B),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.1), // Fixed lint
                borderRadius: BorderRadius.circular(12), // Standardized radius
              ),
              child: Icon(icon, color: color, size: 28),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.outfit(
                    color: Colors.white38,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
