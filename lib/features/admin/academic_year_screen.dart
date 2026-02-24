import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class AcademicYearScreen extends StatefulWidget {
  const AcademicYearScreen({super.key});

  @override
  State<AcademicYearScreen> createState() => _AcademicYearScreenState();
}

class _AcademicYearScreenState extends State<AcademicYearScreen> {
  final _supabase = Supabase.instance.client;

  Future<void> _toggleActive(String id, bool currentState) async {
    await _supabase.from('academic_years').update({'is_active': false}).neq('id', id);
    await _supabase.from('academic_years').update({'is_active': !currentState}).eq('id', id);
    if (mounted) setState(() {});
  }

  Future<void> _addYear() async {
    final nameController = TextEditingController();
    DateTime startDate = DateTime.now();
    DateTime endDate = DateTime.now().add(const Duration(days: 365));

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Initialize Academic Year', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameController,
              style: GoogleFonts.outfit(color: Colors.black),
              decoration: InputDecoration(
                labelText: 'Session Name',
                hintText: 'e.g., 2025-26',
                prefixIcon: const Icon(Icons.calendar_month_rounded),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'System will automatically calculate the 12-month instructional period from today.',
              style: GoogleFonts.outfit(fontSize: 12, color: Colors.black38),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey))),
          ElevatedButton(
            onPressed: () async {
              await _supabase.from('academic_years').insert({
                'year_name': nameController.text,
                'start_date': startDate.toIso8601String(),
                'end_date': endDate.toIso8601String(),
                'is_active': false,
              });
              if (mounted) {
                Navigator.pop(context);
                setState(() {});
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('Create Session', style: GoogleFonts.outfit(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Academic Calendar', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            decoration: BoxDecoration(
              color: primaryColor,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(24),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.event_note_rounded, color: Colors.white70),
                const SizedBox(width: 12),
                Text(
                  'Institutional Session Management',
                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder(
              stream: _supabase.from('academic_years').stream(primaryKey: ['id']),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final years = snapshot.data ?? [];
                if (years.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.calendar_month_rounded, size: 64, color: Colors.black12),
                        const SizedBox(height: 16),
                        Text('No academic sessions defined', style: GoogleFonts.outfit(color: Colors.black26)),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: _addYear,
                          icon: const Icon(Icons.add),
                          label: Text('Create First Session', style: GoogleFonts.outfit()),
                        ),
                      ],
                    ),
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: years.length,
                  itemBuilder: (context, index) {
                    final year = years[index];
                    final isActive = year['is_active'] == true;
                    
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.02),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          )
                        ],
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        leading: CircleAvatar(
                          backgroundColor: (isActive ? Colors.green : Colors.grey).withOpacity(0.1),
                          child: Icon(
                            Icons.calendar_today_rounded,
                            color: isActive ? Colors.green : Colors.grey,
                            size: 20,
                          ),
                        ),
                        title: Text(
                          year['year_name'],
                          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        subtitle: Text(
                          '${DateFormat('MMM yyyy').format(DateTime.parse(year['start_date']))} - ${DateFormat('MMM yyyy').format(DateTime.parse(year['end_date']))}',
                          style: GoogleFonts.outfit(color: Colors.black38, fontSize: 12),
                        ),
                        trailing: Switch(
                          activeColor: Colors.green,
                          value: isActive,
                          onChanged: (val) => _toggleActive(year['id'], isActive),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addYear,
        backgroundColor: primaryColor,
        icon: const Icon(Icons.calendar_month_rounded, color: Colors.white),
        label: Text('New Session', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }
}
