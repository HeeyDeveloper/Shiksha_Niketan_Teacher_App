// ignore_for_file: unused_local_variable

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A universal search delegate that searches across students, staff, and fees.
class UniversalSearchDelegate extends SearchDelegate<String?> {
  final _supabase = Supabase.instance.client;

  UniversalSearchDelegate()
      : super(
          searchFieldLabel: 'Search students, staff, fees...',
          searchFieldStyle: GoogleFonts.outfit(fontSize: 16),
        );

  @override
  ThemeData appBarTheme(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return theme.copyWith(
      appBarTheme: const AppBarTheme(
        backgroundColor: Color(0xFF1A0F0B),
        foregroundColor: Colors.white,
      ),
      inputDecorationTheme: InputDecorationTheme(
        hintStyle: GoogleFonts.outfit(color: Colors.white38),
        border: InputBorder.none,
      ),
    );
  }

  @override
  List<Widget>? buildActions(BuildContext context) {
    return [
      if (query.isNotEmpty)
        IconButton(
          icon: const Icon(Icons.clear),
          onPressed: () => query = '',
        ),
    ];
  }

  @override
  Widget? buildLeading(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.arrow_back),
      onPressed: () => close(context, null),
    );
  }

  @override
  Widget buildResults(BuildContext context) => _buildSearchResults(context);

  @override
  Widget buildSuggestions(BuildContext context) => _buildSearchResults(context);

  Widget _buildSearchResults(BuildContext context) {
    if (query.trim().length < 2) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.search_rounded, size: 64, color: Colors.grey.withValues(alpha: 0.3)),
            const SizedBox(height: 16),
            Text(
              'Type at least 2 characters to search',
              style: GoogleFonts.outfit(color: Colors.grey),
            ),
          ],
        ),
      );
    }

    return FutureBuilder<Map<String, List<Map<String, dynamic>>>>(
      future: _performSearch(query.trim()),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(child: Text('Search error: ${snapshot.error}', style: GoogleFonts.outfit(color: Colors.red)));
        }
        final results = snapshot.data ?? {};
        final staff = results['staff'] ?? [];
        final students = results['students'] ?? [];
        final fees = results['fees'] ?? [];

        if (staff.isEmpty && students.isEmpty && fees.isEmpty) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.search_off_rounded, size: 64, color: Colors.grey.withValues(alpha: 0.3)),
                const SizedBox(height: 16),
                Text('No results for "$query"', style: GoogleFonts.outfit(color: Colors.grey)),
              ],
            ),
          );
        }

        final isDark = Theme.of(context).brightness == Brightness.dark;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (staff.isNotEmpty) ...[
              _sectionHeader('Staff', Icons.badge_rounded, Colors.blueAccent),
              ...staff.map((s) => _resultTile(
                title: s['full_name'] ?? 'Unknown',
                subtitle: '${s['role'] ?? 'staff'} • ${s['employee_id'] ?? ''}',
                icon: Icons.person_rounded,
                color: Colors.blueAccent,
                onTap: () => close(context, null),
              )),
              const SizedBox(height: 16),
            ],
            if (students.isNotEmpty) ...[
              _sectionHeader('Students', Icons.school_rounded, Colors.greenAccent),
              ...students.map((s) => _resultTile(
                title: s['full_name'] ?? 'Unknown',
                subtitle: 'Class ${s['class_name'] ?? ''} • ${s['father_name'] ?? ''}',
                icon: Icons.face_rounded,
                color: Colors.greenAccent,
                onTap: () => close(context, null),
              )),
              const SizedBox(height: 16),
            ],
            if (fees.isNotEmpty) ...[
              _sectionHeader('Fee Records', Icons.receipt_long_rounded, Colors.orangeAccent),
              ...fees.map((f) => _resultTile(
                title: (f['students'] as Map?)?['full_name'] ?? 'Student',
                subtitle: '₹${f['amount_paid'] ?? 0} • ${f['payment_date'] ?? ''}',
                icon: Icons.payments_rounded,
                color: Colors.orangeAccent,
                onTap: () => close(context, null),
              )),
            ],
          ],
        );
      },
    );
  }

  Future<Map<String, List<Map<String, dynamic>>>> _performSearch(String q) async {
    final pattern = '%$q%';
    final results = <String, List<Map<String, dynamic>>>{};

    try {
      // Search staff profiles
      final staff = await _supabase
          .from('profiles')
          .select('full_name, role, employee_id')
          .or('full_name.ilike.$pattern,employee_id.ilike.$pattern')
          .limit(10);
      results['staff'] = List<Map<String, dynamic>>.from(staff);
    } catch (_) {
      results['staff'] = [];
    }

    try {
      // Search students
      final students = await _supabase
          .from('students')
          .select('full_name, class_name, father_name')
          .ilike('full_name', pattern)
          .limit(10);
      results['students'] = List<Map<String, dynamic>>.from(students);
    } catch (_) {
      results['students'] = [];
    }

    try {
      // Search fee payments by student name (via join)
      final fees = await _supabase
          .from('fee_payments')
          .select('amount_paid, payment_date, students(full_name)')
          .ilike('students.full_name', pattern)
          .limit(10);
      results['fees'] = List<Map<String, dynamic>>.from(fees)
          .where((f) => f['students'] != null)
          .toList();
    } catch (_) {
      results['fees'] = [];
    }

    return results;
  }

  Widget _sectionHeader(String title, IconData icon, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 24, 4, 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 14),
          ),
          const SizedBox(width: 10),
          Text(
            title.toUpperCase(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w900,
              fontSize: 11,
              color: Colors.white38,
              letterSpacing: 1.5,
            ),
          ),
          const SizedBox(width: 8),
          const Expanded(child: Divider(color: Colors.white10, thickness: 0.5)),
        ],
      ),
    );
  }

  Widget _resultTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.05),
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(icon, color: color, size: 20),
        ),
        title: Text(
          title, 
          style: GoogleFonts.outfit(
            fontWeight: FontWeight.w600,
            fontSize: 15,
          ),
        ),
        subtitle: Text(
          subtitle, 
          style: GoogleFonts.outfit(
            fontSize: 12,
            color: Colors.white38,
          ),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded, 
          color: Colors.white10,
          size: 20,
        ),
        onTap: onTap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    );
  }
}
