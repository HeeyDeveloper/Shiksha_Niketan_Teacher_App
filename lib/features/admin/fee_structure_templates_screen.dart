import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:async';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/school_constants.dart';

class FeeStructureTemplatesScreen extends StatefulWidget {
  final bool showAppBar;
  const FeeStructureTemplatesScreen({super.key, this.showAppBar = true});

  @override
  State<FeeStructureTemplatesScreen> createState() => _FeeStructureTemplatesScreenState();
}

class _FeeStructureTemplatesScreenState extends State<FeeStructureTemplatesScreen> {
  final _supabase = Supabase.instance.client;
  String _selectedClass = 'All';
  bool _isApplyingAll = false;

  final List<String> _allClasses = ['All', ...SchoolConstants.defaultClasses];

  // Cache for Apply All FAB (populated when data loads)
  List<Map<String, dynamic>> _cachedTemplates = [];
  Map<String, Map<String, dynamic>> _cachedFeeConfigs = {};
  Map<String, int> _cachedStudentCounts = {};
  String _cachedAyId = '';

  // ── Data Loaders ────────────────────────────────────────────────────────────

  Future<Map<String, dynamic>?> _getActiveYear() async {
    try {
      return await _supabase.from('academic_years').select('id, year_name').eq('is_active', true).single();
    } catch (_) {
      return null;
    }
  }

  Future<List<Map<String, dynamic>>> _loadTemplates(String academicYearId) async {
    final data = await _supabase
        .from('fee_structure_templates')
        .select()
        .eq('academic_year_id', academicYearId)
        .eq('is_active', true)
        .order('class_name');
    return List<Map<String, dynamic>>.from(data);
  }

  Future<Map<String, Map<String, dynamic>>> _loadFeeConfigs(String academicYearId) async {
    final data = await _supabase
        .from('class_fee_config')
        .select()
        .eq('academic_year_id', academicYearId)
        .neq('status', 'inactive');
    final Map<String, Map<String, dynamic>> map = {};
    for (var c in data) {
      map[c['class_name']] = c;
    }
    return map;
  }

  Future<Map<String, int>> _loadStudentCounts(String academicYearId) async {
    final data = await _supabase
        .from('student_academic_records')
        .select('class_name')
        .eq('academic_year_id', academicYearId)
        .eq('status', 'active');
    final Map<String, int> counts = {};
    for (var r in data) {
      final cn = r['class_name'] as String;
      counts[cn] = (counts[cn] ?? 0) + 1;
    }
    return counts;
  }

  // ── Apply Template to Students ───────────────────────────────────────────────

  Future<int> _applyTemplate({
    required String className,
    required Map<String, dynamic> template,
    required Map<String, dynamic>? feeConfig,
    required String academicYearId,
  }) async {
    if (feeConfig == null) return 0;

    // Fetch all active students in this class
    final students = await _supabase
        .from('student_academic_records')
        .select('student_id')
        .eq('academic_year_id', academicYearId)
        .eq('class_name', className)
        .eq('status', 'active');

    if (students.isEmpty) return 0;

    final now = DateTime.now();
    final monthStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-01';

    int applied = 0;

    for (var rec in students) {
      final studentId = rec['student_id'] as String;

      // Build fee heads to create invoices for
      final List<Map<String, dynamic>> invoicesToInsert = [];

      if (template['apply_tuition'] == true) {
        final amount = (feeConfig['monthly_tuition'] as num?)?.toDouble() ?? 0;
        if (amount > 0) {
          invoicesToInsert.add({
            'student_id': studentId,
            'academic_year_id': academicYearId,
            'month_year': monthStr,
            'fee_type': 'tuition',
            'total_amount': amount,
            'paid_amount': 0,
            'due_amount': amount,
            'status': 'unpaid',
            'remarks': 'Auto-applied from class template',
          });
        }
      }

      if (template['apply_annual'] == true) {
        final amount = (feeConfig['annual_charge'] as num?)?.toDouble() ?? 0;
        if (amount > 0) {
          invoicesToInsert.add({
            'student_id': studentId,
            'academic_year_id': academicYearId,
            'month_year': monthStr,
            'fee_type': 'annual',
            'total_amount': amount,
            'paid_amount': 0,
            'due_amount': amount,
            'status': 'unpaid',
            'remarks': 'Auto-applied from class template',
          });
        }
      }

      if (template['apply_books'] == true) {
        final amount = (feeConfig['book_charge'] as num?)?.toDouble() ?? 0;
        if (amount > 0) {
          invoicesToInsert.add({
            'student_id': studentId,
            'academic_year_id': academicYearId,
            'month_year': monthStr,
            'fee_type': 'book',
            'total_amount': amount,
            'paid_amount': 0,
            'due_amount': amount,
            'status': 'unpaid',
            'remarks': 'Auto-applied from class template',
          });
        }
      }

      if (template['apply_registration'] == true) {
        final amount = (feeConfig['registration_charge'] as num?)?.toDouble() ?? 0;
        if (amount > 0) {
          invoicesToInsert.add({
            'student_id': studentId,
            'academic_year_id': academicYearId,
            'month_year': monthStr,
            'fee_type': 'registration',
            'total_amount': amount,
            'paid_amount': 0,
            'due_amount': amount,
            'status': 'unpaid',
            'remarks': 'Auto-applied from class template',
          });
        }
      }

      if (template['apply_admission'] == true) {
        final amount = (feeConfig['admission_fee'] as num?)?.toDouble() ?? 0;
        if (amount > 0) {
          invoicesToInsert.add({
            'student_id': studentId,
            'academic_year_id': academicYearId,
            'month_year': monthStr,
            'fee_type': 'admission',
            'total_amount': amount,
            'paid_amount': 0,
            'due_amount': amount,
            'status': 'unpaid',
            'remarks': 'Auto-applied from class template',
          });
        }
      }

      if (invoicesToInsert.isNotEmpty) {
        // Use upsert — ignores conflicts so existing invoices aren't duplicated
        try {
          await _supabase.from('fee_invoices').upsert(
            invoicesToInsert,
            onConflict: 'student_id,month_year,academic_year_id',
            ignoreDuplicates: true,
          );
          applied++;
        } catch (_) {}
      }
    }

    // Update the template's tracking fields
    await _supabase.from('fee_structure_templates').update({
      'last_applied_at': DateTime.now().toIso8601String(),
      'applied_to_student_count': applied,
    }).eq('id', template['id']);

    return applied;
  }

  // ── Create / Edit Template Bottom Sheet ─────────────────────────────────────

  Future<void> _showTemplateEditor({
    required String className,
    required String academicYearId,
    Map<String, dynamic>? existing,
    Map<String, dynamic>? feeConfig,
  }) async {
    bool applyTuition = existing?['apply_tuition'] ?? true;
    bool applyAnnual = existing?['apply_annual'] ?? false;
    bool applyBooks = existing?['apply_books'] ?? false;
    bool applyRegistration = existing?['apply_registration'] ?? false;
    bool applyAdmission = existing?['apply_admission'] ?? false;
    bool applyTransport = existing?['apply_transport'] ?? false;
    final nameCtrl = TextEditingController(text: existing?['template_name'] ?? 'Standard Template');
    final primaryColor = Theme.of(context).colorScheme.primary;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF1A0F0E),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.only(
            left: 24, right: 24, top: 24,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Handle bar
                Center(
                  child: Container(
                    width: 40, height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // Title
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: primaryColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Icon(Icons.receipt_long_rounded, color: primaryColor, size: 20),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          existing == null ? 'New Template' : 'Edit Template',
                          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                        ),
                        Text(
                          className,
                          style: GoogleFonts.outfit(color: primaryColor, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),

                // Template Name
                TextField(
                  controller: nameCtrl,
                  style: GoogleFonts.outfit(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Template Name',
                    labelStyle: GoogleFonts.outfit(color: Colors.white54),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: BorderSide.none,
                    ),
                    prefixIcon: Icon(Icons.label_outline_rounded, color: Colors.white38),
                  ),
                ),
                const SizedBox(height: 20),

                Text(
                  'FEE HEADS TO INCLUDE',
                  style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2),
                ),
                const SizedBox(height: 12),

                // Toggle rows
                _buildToggleRow(
                  label: 'Monthly Tuition',
                  subtitle: feeConfig != null ? '₹${feeConfig['monthly_tuition'] ?? 0}/month' : 'Not configured',
                  icon: Icons.school_rounded,
                  value: applyTuition,
                  onChanged: (v) => setSheet(() => applyTuition = v),
                  primaryColor: primaryColor,
                ),
                _buildToggleRow(
                  label: 'Annual Charge',
                  subtitle: feeConfig != null ? '₹${feeConfig['annual_charge'] ?? 0}/year' : 'Not configured',
                  icon: Icons.calendar_today_rounded,
                  value: applyAnnual,
                  onChanged: (v) => setSheet(() => applyAnnual = v),
                  primaryColor: primaryColor,
                ),
                _buildToggleRow(
                  label: 'Book Charge',
                  subtitle: feeConfig != null ? '₹${feeConfig['book_charge'] ?? 0}' : 'Not configured',
                  icon: Icons.menu_book_rounded,
                  value: applyBooks,
                  onChanged: (v) => setSheet(() => applyBooks = v),
                  primaryColor: primaryColor,
                ),
                _buildToggleRow(
                  label: 'Registration Fee',
                  subtitle: feeConfig != null ? '₹${feeConfig['registration_charge'] ?? 0}' : 'Not configured',
                  icon: Icons.app_registration_rounded,
                  value: applyRegistration,
                  onChanged: (v) => setSheet(() => applyRegistration = v),
                  primaryColor: primaryColor,
                ),
                _buildToggleRow(
                  label: 'Admission Fee',
                  subtitle: feeConfig != null ? '₹${feeConfig['admission_fee'] ?? 0}' : 'Not configured',
                  icon: Icons.how_to_reg_rounded,
                  value: applyAdmission,
                  onChanged: (v) => setSheet(() => applyAdmission = v),
                  primaryColor: primaryColor,
                ),
                _buildToggleRow(
                  label: 'Transport Fee',
                  subtitle: 'Uses student\'s assigned location',
                  icon: Icons.directions_bus_rounded,
                  value: applyTransport,
                  onChanged: (v) => setSheet(() => applyTransport = v),
                  primaryColor: primaryColor,
                ),

                const SizedBox(height: 24),

                // Save Button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primaryColor,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                    icon: const Icon(Icons.save_rounded, size: 20),
                    label: Text(
                      existing == null ? 'CREATE TEMPLATE' : 'SAVE CHANGES',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.w900, letterSpacing: 1),
                    ),
                    onPressed: () async {
                      final payload = {
                        'academic_year_id': academicYearId,
                        'class_name': className,
                        'template_name': nameCtrl.text.trim().isEmpty ? 'Standard Template' : nameCtrl.text.trim(),
                        'apply_tuition': applyTuition,
                        'apply_annual': applyAnnual,
                        'apply_books': applyBooks,
                        'apply_registration': applyRegistration,
                        'apply_admission': applyAdmission,
                        'apply_transport': applyTransport,
                        'is_active': true,
                      };

                      try {
                        if (existing != null) {
                          await _supabase.from('fee_structure_templates').update(payload).eq('id', existing['id']);
                        } else {
                          await _supabase.from('fee_structure_templates').insert(payload);
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          setState(() {});
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('Template saved for $className!'),
                            backgroundColor: Colors.green,
                          ));
                        }
                      } catch (e) {
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                            content: Text('Error saving template: $e'),
                            backgroundColor: Colors.red,
                          ));
                        }
                      }
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildToggleRow({
    required String label,
    required String subtitle,
    required IconData icon,
    required bool value,
    required ValueChanged<bool> onChanged,
    required Color primaryColor,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: value ? primaryColor.withValues(alpha: 0.08) : Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: value ? primaryColor.withValues(alpha: 0.25) : Colors.white.withValues(alpha: 0.06),
        ),
      ),
      child: SwitchListTile(
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
        secondary: Icon(icon, color: value ? primaryColor : Colors.white38, size: 20),
        title: Text(label, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
        subtitle: Text(subtitle, style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11)),
        value: value,
        thumbColor: WidgetStatePropertyAll(primaryColor),
        onChanged: onChanged,
      ),
    );
  }

  // ── Apply Confirmation & Execution ──────────────────────────────────────────

  Future<void> _confirmAndApply({
    required String className,
    required Map<String, dynamic> template,
    required Map<String, dynamic>? feeConfig,
    required String academicYearId,
    required int studentCount,
  }) async {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: const Color(0xFF1A0F0E),
        title: Row(
          children: [
            Icon(Icons.bolt_rounded, color: primaryColor),
            const SizedBox(width: 8),
            Text('Apply Template', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
          ],
        ),
        content: Text(
          'This will generate fee invoices for $studentCount active students in $className for the current month.\n\nExisting invoices for this month will NOT be duplicated.',
          style: GoogleFonts.outfit(color: Colors.white70, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text('Apply Now', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      setState(() => _isApplyingAll = true);
      final applied = await _applyTemplate(
        className: className,
        template: template,
        feeConfig: feeConfig,
        academicYearId: academicYearId,
      );
      if (mounted) {
        setState(() => _isApplyingAll = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('✅ Applied to $applied students in $className'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isApplyingAll = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

  Future<void> _applyAllTemplates({
    required List<Map<String, dynamic>> templates,
    required Map<String, Map<String, dynamic>> feeConfigs,
    required Map<String, int> studentCounts,
    required String academicYearId,
  }) async {
    if (templates.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No templates configured yet.'),
      ));
      return;
    }

    final primaryColor = Theme.of(context).colorScheme.primary;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: const Color(0xFF1A0F0E),
        title: Row(
          children: [
            Icon(Icons.auto_awesome_rounded, color: primaryColor),
            const SizedBox(width: 8),
            Text('Apply All Templates', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
          ],
        ),
        content: Text(
          'This will apply fee templates for ${templates.length} classes to all their active students for the current month.\n\nExisting invoices will NOT be duplicated.',
          style: GoogleFonts.outfit(color: Colors.white70, height: 1.5),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.black,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            icon: const Icon(Icons.auto_awesome_rounded, size: 18),
            label: Text('Apply All', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _isApplyingAll = true);
    int totalApplied = 0;

    for (final template in templates) {
      final className = template['class_name'] as String;
      final config = feeConfigs[className];
      try {
        final count = await _applyTemplate(
          className: className,
          template: template,
          feeConfig: config,
          academicYearId: academicYearId,
        );
        totalApplied += count;
      } catch (_) {}
    }

    if (mounted) {
      setState(() => _isApplyingAll = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('✅ Applied to $totalApplied students across ${templates.length} classes'),
        backgroundColor: Colors.green,
        duration: const Duration(seconds: 4),
      ));
    }
  }

  // ── UI ───────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final body = FutureBuilder<Map<String, dynamic>?>(
      future: _getActiveYear(),
      builder: (context, yearSnap) {
        if (yearSnap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final activeYear = yearSnap.data;
        if (activeYear == null) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.warning_amber_rounded, size: 56, color: Colors.orangeAccent.withValues(alpha: 0.6)),
                const SizedBox(height: 16),
                Text('No active academic year found.', style: GoogleFonts.outfit(color: Colors.white54)),
                Text('Please set an active year in Academic Years settings.', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12)),
              ],
            ),
          );
        }

        final ayId = activeYear['id'] as String;
        final ayName = activeYear['year_name'] as String;

        return FutureBuilder<List<dynamic>>(
          future: Future.wait([
            _loadTemplates(ayId),
            _loadFeeConfigs(ayId),
            _loadStudentCounts(ayId),
          ]),
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final templates = (snap.data?[0] ?? []) as List<Map<String, dynamic>>;
            final feeConfigs = (snap.data?[1] ?? {}) as Map<String, Map<String, dynamic>>;
            final studentCounts = (snap.data?[2] ?? {}) as Map<String, int>;

            // Cache for FAB
            _cachedTemplates = templates;
            _cachedFeeConfigs = feeConfigs;
            _cachedStudentCounts = studentCounts;
            _cachedAyId = ayId;

            // Map templates by class name
            final Map<String, Map<String, dynamic>> templateByClass = {
              for (var t in templates) t['class_name'] as String: t,
            };

            // Filter displayed classes
            final displayedClasses = _selectedClass == 'All'
                ? SchoolConstants.defaultClasses
                : [_selectedClass];

            return Column(
              children: [
                // ── Header banner ──────────────────────────────────────────
                Container(
                  margin: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [primaryColor.withValues(alpha: 0.2), primaryColor.withValues(alpha: 0.05)],
                    ),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: primaryColor.withValues(alpha: 0.2)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.auto_awesome_rounded, color: primaryColor, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Academic Year: $ayName — ${templates.length} template${templates.length != 1 ? 's' : ''} configured',
                          style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),

                // ── Class filter chips ─────────────────────────────────────
                SizedBox(
                  height: 56,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    itemCount: _allClasses.length,
                    itemBuilder: (context, i) {
                      final cls = _allClasses[i];
                      final selected = _selectedClass == cls;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FilterChip(
                          label: Text(cls, style: GoogleFonts.outfit(
                            fontSize: 12,
                            fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                            color: selected ? Colors.black : Colors.white70,
                          )),
                          selected: selected,
                          selectedColor: primaryColor,
                          backgroundColor: const Color(0xFF2A1810),
                          side: BorderSide(color: selected ? primaryColor : Colors.white12),
                          showCheckmark: false,
                          onSelected: (_) => setState(() => _selectedClass = cls),
                        ),
                      );
                    },
                  ),
                ),

                // ── Class template cards ───────────────────────────────────
                Expanded(
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                    itemCount: displayedClasses.length,
                    itemBuilder: (context, i) {
                      final className = displayedClasses[i];
                      final template = templateByClass[className];
                      final feeConfig = feeConfigs[className];
                      final count = studentCounts[className] ?? 0;
                      final hasTemplate = template != null;

                      return _buildClassCard(
                        className: className,
                        template: template,
                        feeConfig: feeConfig,
                        studentCount: count,
                        hasTemplate: hasTemplate,
                        academicYearId: ayId,
                        primaryColor: primaryColor,
                        feeConfigs: feeConfigs,
                        studentCounts: studentCounts,
                        allTemplates: templates,
                      );
                    },
                  ),
                ),
              ],
            );
          },
        );
      },
    );

    if (!widget.showAppBar) return body;

    return Scaffold(
      appBar: AppBar(
        title: Text('Fee Structure Templates', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: body,
      floatingActionButton: _buildApplyAllFab(primaryColor),
    );
  }

  Widget? _buildApplyAllFab(Color primaryColor) {
    return FloatingActionButton.extended(
      backgroundColor: primaryColor,
      foregroundColor: Colors.black,
      icon: _isApplyingAll
          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.black, strokeWidth: 2))
          : const Icon(Icons.auto_awesome_rounded),
      label: Text(
        _isApplyingAll ? 'Applying...' : 'Apply All Templates',
        style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
      ),
      onPressed: _isApplyingAll ? null : () {
        _applyAllTemplates(
          templates: _cachedTemplates,
          feeConfigs: _cachedFeeConfigs,
          studentCounts: _cachedStudentCounts,
          academicYearId: _cachedAyId,
        );
      },
    );
  }

  Widget _buildClassCard({
    required String className,
    required Map<String, dynamic>? template,
    required Map<String, dynamic>? feeConfig,
    required int studentCount,
    required bool hasTemplate,
    required String academicYearId,
    required Color primaryColor,
    required List<Map<String, dynamic>> allTemplates,
    required Map<String, Map<String, dynamic>> feeConfigs,
    required Map<String, int> studentCounts,
  }) {
    final lastApplied = template?['last_applied_at'] != null
        ? _formatDate(template!['last_applied_at'])
        : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: const Color(0xFF1A0F0E),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasTemplate ? primaryColor.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Card Header ─────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: primaryColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(Icons.class_rounded, color: primaryColor, size: 18),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(className, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                      Text(
                        '$studentCount active student${studentCount != 1 ? 's' : ''}',
                        style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                // Status badge
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: hasTemplate ? Colors.green.withValues(alpha: 0.12) : Colors.white.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: hasTemplate ? Colors.green.withValues(alpha: 0.3) : Colors.white12),
                  ),
                  child: Text(
                    hasTemplate ? '● Active' : '○ No Template',
                    style: GoogleFonts.outfit(
                      color: hasTemplate ? Colors.greenAccent : Colors.white38,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── Fee heads preview (if template exists) ──────────────────────
          if (hasTemplate && feeConfig != null) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: const Divider(color: Colors.white10, height: 1),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (template!['apply_tuition'] == true)
                    _buildFeeChip('Tuition', feeConfig['monthly_tuition'], '/month', primaryColor),
                  if (template['apply_annual'] == true)
                    _buildFeeChip('Annual', feeConfig['annual_charge'], '/year', Colors.blueAccent),
                  if (template['apply_books'] == true)
                    _buildFeeChip('Books', feeConfig['book_charge'], '', Colors.purpleAccent),
                  if (template['apply_registration'] == true)
                    _buildFeeChip('Registration', feeConfig['registration_charge'], '', Colors.orangeAccent),
                  if (template['apply_admission'] == true)
                    _buildFeeChip('Admission', feeConfig['admission_fee'], '', Colors.tealAccent),
                  if (template['apply_transport'] == true)
                    _buildFeeChipSimple('Transport', Colors.cyanAccent),
                ],
              ),
            ),
            if (lastApplied != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  'Last applied: $lastApplied • ${template['applied_to_student_count'] ?? 0} students',
                  style: GoogleFonts.outfit(color: Colors.white24, fontSize: 11),
                ),
              ),
          ] else if (!hasTemplate) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'No template configured. Tap "Create Template" to set up fees for this class.',
                style: GoogleFonts.outfit(color: Colors.white24, fontSize: 12),
              ),
            ),
          ],

          // ── Action buttons ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Row(
              children: [
                // Edit / Create button
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: primaryColor,
                      side: BorderSide(color: primaryColor.withValues(alpha: 0.4)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                    icon: Icon(hasTemplate ? Icons.edit_rounded : Icons.add_rounded, size: 16),
                    label: Text(
                      hasTemplate ? 'Edit Template' : 'Create Template',
                      style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    onPressed: () => _showTemplateEditor(
                      className: className,
                      academicYearId: academicYearId,
                      existing: template,
                      feeConfig: feeConfig,
                    ),
                  ),
                ),
                if (hasTemplate && studentCount > 0) ...[
                  const SizedBox(width: 8),
                  // Apply button
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                      ),
                      icon: const Icon(Icons.bolt_rounded, size: 16),
                      label: Text(
                        'Apply to Class',
                        style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                      onPressed: _isApplyingAll ? null : () => _confirmAndApply(
                        className: className,
                        template: template!,
                        feeConfig: feeConfig,
                        academicYearId: academicYearId,
                        studentCount: studentCount,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeeChip(String label, dynamic amount, String suffix, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Text(
        '$label: ₹${amount ?? 0}$suffix',
        style: GoogleFonts.outfit(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildFeeChipSimple(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Text(
        label,
        style: GoogleFonts.outfit(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }

  String _formatDate(String isoString) {
    try {
      final dt = DateTime.parse(isoString).toLocal();
      return '${dt.day}/${dt.month}/${dt.year}';
    } catch (_) {
      return isoString;
    }
  }
}
