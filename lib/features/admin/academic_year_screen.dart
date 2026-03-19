import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/school_settings_service.dart';
import '../../data/services/access_control_service.dart';

class AcademicYearScreen extends StatefulWidget {
  const AcademicYearScreen({super.key});

  @override
  State<AcademicYearScreen> createState() => _AcademicYearScreenState();
}

class _AcademicYearScreenState extends State<AcademicYearScreen> {
  final _supabase = Supabase.instance.client;
  final _settingsService = SchoolSettingsService();
  final _access = AccessControlService();
  SchoolSettingsModel? _schoolSettings;
  bool _isSettingsLoading = true;

  bool get _canEditAcademicYears => _access.currentUserCanEdit('Acad Years');
  bool get _canDeleteAcademicYears => _access.currentUserCanDelete('Acad Years');

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final settings = await _settingsService.fetchSettings();
      setState(() {
        _schoolSettings = settings;
        _isSettingsLoading = false;
      });
    } catch (e) {
      setState(() => _isSettingsLoading = false);
    }
  }

  Future<void> _updateStartMonth(int month) async {
    if (!_canEditAcademicYears) return;
    if (_schoolSettings == null) return;
    try {
      final newSettings = SchoolSettingsModel(
        id: _schoolSettings!.id,
        schoolName: _schoolSettings!.schoolName,
        address: _schoolSettings!.address,
        email: _schoolSettings!.email,
        phone: _schoolSettings!.phone,
        website: _schoolSettings!.website,
        logoUrl: _schoolSettings!.logoUrl,
        academicStartMonth: month,
      );
      await _settingsService.updateSettings(newSettings);
      setState(() => _schoolSettings = newSettings);
      if (mounted) {
          if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Start month updated successfully')));
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to update: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _toggleActive(String id, bool currentState) async {
    if (!_canEditAcademicYears) return;
    await _supabase.from('academic_years').update({'is_active': false}).neq('id', id);
    await _supabase.from('academic_years').update({'is_active': !currentState}).eq('id', id);
    if (mounted) {
      setState(() {});
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Set current successfully'), backgroundColor: Colors.green),
        );
      }
    }
  }

  Future<void> _deleteYear(Map<String, dynamic> year) async {
    if (!_canDeleteAcademicYears) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Delete Session?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Text(
          'This will permanently delete the session "${year['year_name']}" and ALL connected data (Staff Attendance, Salaries, Fees, Holidays, etc.). This action cannot be undone.',
          style: GoogleFonts.outfit(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            child: Text('Delete Everything', style: GoogleFonts.outfit(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        final startDate = year['start_date'];
        final endDate = year['end_date'];

        await _supabase.from('campus_calendar')
            .delete()
            .gte('date', startDate)
            .lte('date', endDate);

        await _supabase.from('academic_years').delete().eq('id', year['id']);

        if (mounted) setState(() {});
      } catch (e) {
        if (mounted) {
          String errorMessage = 'Deletion failed: $e';
          if (e.toString().contains('foreign key constraint') || e.toString().contains('23503')) {
            errorMessage = 'Cannot delete this session because it has linked Salary Slips or Fee Invoices. Please delete those records first to protect financial history.';
          }
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(errorMessage), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Future<void> _addYear() async {
    if (!_canEditAcademicYears) return;
    final nameController = TextEditingController();
    int startYear = DateTime.now().year;
    final startMonth = _schoolSettings?.academicStartMonth ?? 4;

    // Check if we are already past the start month this year
    if (DateTime.now().month >= startMonth) {
       // suggestion is to start from next year if current is already deep
    }

    unawaited(showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) {
          final startDate = DateTime(startYear, startMonth, 1);
          final endDate = DateTime(startYear + 1, startMonth, 1).subtract(const Duration(days: 1));
          
          if (nameController.text.isEmpty) {
            nameController.text = '$startYear - ${startYear + 1}';
          }

          return AlertDialog(
            backgroundColor: Colors.transparent,
            contentPadding: EdgeInsets.zero,
            insetPadding: const EdgeInsets.symmetric(horizontal: 20),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            content: Container(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFF9C3F16),
                    Color(0xFF7B2D0C),
                    Color(0xFF5A1C0B),
                    Color(0xFF3B0F05),
                    Color(0xFF2A0C03),
                  ],
                  stops: [0.0, 0.25, 0.55, 0.80, 1.0],
                ),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Initialize Academic Year', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 20)),
                  const SizedBox(height: 24),
                TextField(
                  controller: nameController,
                  style: GoogleFonts.outfit(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Session Name',
                    labelStyle: GoogleFonts.outfit(color: Colors.white70),
                    hintText: 'e.g., 2026 - 2027',
                    hintStyle: GoogleFonts.outfit(color: Colors.white24),
                    prefixIcon: const Icon(Icons.calendar_month_rounded, color: Colors.white70),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: Colors.white12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Theme.of(context).colorScheme.primary),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Start Year:', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white70)),
                    Theme(
                      data: Theme.of(context).copyWith(canvasColor: const Color(0xFF2A1F19)),
                      child: DropdownButton<int>(
                        value: startYear,
                        dropdownColor: const Color(0xFF2A1F19),
                        style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
                        items: List.generate(10, (i) => DateTime.now().year - 2 + i)
                            .map((y) => DropdownMenuItem(value: y, child: Text(y.toString())))
                            .toList(),
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() {
                              startYear = val;
                              nameController.text = '$startYear - ${startYear + 1}';
                            });
                          }
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(20)),
                  child: Column(
                    children: [
                      _datePreviewRow('Start Connection', startDate),
                      const SizedBox(height: 8),
                      _datePreviewRow('End Conclusion', endDate),
                    ],
                  ),
                ),
                Text(
                  'The period is calculated based on the global Academic Start Month (${DateFormat('MMMM').format(DateTime(2024, startMonth))}).',
                  style: GoogleFonts.outfit(fontSize: 11, color: Colors.white38, fontStyle: FontStyle.italic),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white70))),
                    const SizedBox(width: 12),
                    ElevatedButton(
                      onPressed: () async {
                        await _supabase.from('academic_years').insert({
                          'year_name': nameController.text,
                          'start_date': startDate.toIso8601String(),
                          'end_date': endDate.toIso8601String(),
                          'is_active': false,
                        });
                        if (mounted) {
                          if (context.mounted) Navigator.pop(context);
                          setState(() {});
                        }
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFF2A23A),
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                      ),
                      child: Text('Create Session', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    ),
    ));
  }

  Widget _datePreviewRow(String label, DateTime date) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: GoogleFonts.outfit(fontSize: 12, color: Colors.white70)),
        Text(DateFormat('dd MMM yyyy').format(date), style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text('Academic Calendar', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
              ),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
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
          
          // Global Settings Section
          if (!_isSettingsLoading && _schoolSettings != null)
            _buildGlobalSettingsCard(primaryColor),

          Expanded(
            child: StreamBuilder(
              stream: _supabase.from('academic_years').stream(primaryKey: ['id']),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                final years = (snapshot.data ?? []).toList()
                  ..sort((a, b) {
                    final aActive = a['is_active'] == true;
                    final bActive = b['is_active'] == true;
                    if (aActive && !bActive) return -1;
                    if (!aActive && bActive) return 1;
                    // Fallback to reverse chronological
                    return DateTime.parse(b['start_date']).compareTo(DateTime.parse(a['start_date']));
                  });
                
                if (years.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.calendar_month_rounded, size: 64, color: Colors.black12),
                        const SizedBox(height: 16),
                        Text('No academic sessions defined', style: GoogleFonts.outfit(color: Colors.white24)),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: _canEditAcademicYears ? _addYear : null,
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
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.2),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          )
                        ],
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        leading: CircleAvatar(
                          backgroundColor: (isActive ? Colors.green : Colors.white).withValues(alpha: 0.1),
                          child: Icon(
                            Icons.calendar_today_rounded,
                            color: isActive ? Colors.greenAccent : Colors.white60,
                            size: 20,
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(
                              year['year_name'],
                              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                            ),
                            if (isActive) ...[
                              const SizedBox(width: 8),
                              Chip(
                                backgroundColor: Colors.green.shade100,
                                label: Text('ACTIVE', style: GoogleFonts.outfit(color: Colors.green.shade900, fontWeight: FontWeight.bold, fontSize: 10)),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          '${DateFormat('MMM yyyy').format(DateTime.parse(year['start_date']))} - ${DateFormat('MMM yyyy').format(DateTime.parse(year['end_date']))}',
                          style: GoogleFonts.outfit(color: Colors.white60, fontSize: 12),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_canDeleteAcademicYears)
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: Colors.white38),
                                onPressed: () => _deleteYear(year),
                                tooltip: 'Delete Session & Data',
                              ),
                            Switch(
                              activeThumbColor: Colors.green,
                              value: isActive,
                              onChanged: _canEditAcademicYears ? (val) => _toggleActive(year['id'], isActive) : null,
                            ),
                          ],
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
      floatingActionButton: _canEditAcademicYears
          ? FloatingActionButton.extended(
              onPressed: _addYear,
              backgroundColor: primaryColor,
              icon: const Icon(Icons.calendar_month_rounded, color: Colors.white),
              label: Text('New Session', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
            )
          : null,
    );
  }

  Widget _buildGlobalSettingsCard(Color primaryColor) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.settings_suggest_rounded, color: primaryColor, size: 20),
              const SizedBox(width: 10),
              Text(
                'System Configuration',
                style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Academic Start Month',
                      style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13),
                    ),
                    Text(
                      'Suggests dates during session creation and aligns analytics.',
                      style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: DropdownButton<int>(
                  value: _schoolSettings?.academicStartMonth ?? 4,
                  dropdownColor: const Color(0xFF1A1A1A),
                  style: GoogleFonts.outfit(color: primaryColor, fontWeight: FontWeight.bold),
                  underline: const SizedBox(),
                  items: List.generate(12, (i) => i + 1)
                      .map((m) => DropdownMenuItem(
                            value: m,
                            child: Text(DateFormat('MMMM').format(DateTime(2024, m))),
                          ))
                      .toList(),
                  onChanged: _canEditAcademicYears
                      ? (val) {
                          if (val != null) _updateStartMonth(val);
                        }
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
