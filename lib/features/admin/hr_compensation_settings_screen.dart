// ignore_for_file: use_build_context_synchronously, unused_local_variable, unused_field

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class HrCompensationSettingsScreen extends StatefulWidget {
  final bool showAppBar;
  const HrCompensationSettingsScreen({super.key, this.showAppBar = true});

  @override
  State<HrCompensationSettingsScreen> createState() => _HrCompensationSettingsScreenState();
}

class _HrCompensationSettingsScreenState extends State<HrCompensationSettingsScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _supabase = Supabase.instance.client;
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final tabBarView = TabBarView(
      controller: _tabController,
      children: [
        _buildIncrementRulesTab(primaryColor),
        _buildAttendanceRulesTab(primaryColor),
        _buildGeneralSettingsTab(primaryColor),
      ],
    );

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          TabBar(
            controller: _tabController,
            indicatorColor: primaryColor,
            labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold),
            tabs: const [
              Tab(text: 'Increment'),
              Tab(text: 'Attendance'),
              Tab(text: 'General'),
            ],
          ),
          Expanded(child: tabBarView),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _tabController.index == 2 ? _editSetting(null) : _showAddRuleDialog(context),
        backgroundColor: primaryColor,
        mini: true,
        child: const Icon(Icons.add_rounded, color: Colors.white),
      ),
    );
  }

  void _showAddRuleDialog(BuildContext context) {
    final index = _tabController.index;
    final table = index == 0 ? 'performance_increment_rules' : 'attendance_rating_rules';
    final isIncrement = index == 0;
    
    _RuleListView.showFormDialog(context, table: table, isAdd: true);
  }

  Widget _buildIncrementRulesTab(Color primaryColor) {
    return _RuleListView(
      table: 'performance_increment_rules',
      title: 'Salary Increment Rules',
      description: 'Define how much salary increases based on star rating.',
      icon: Icons.star_rounded,
    );
  }

  Widget _buildAttendanceRulesTab(Color primaryColor) {
    return _RuleListView(
      table: 'attendance_rating_rules',
      title: 'Rating Suggestion Rules',
      description: 'Define attendance thresholds for star rating suggestions.',
      icon: Icons.percent_rounded,
    );
  }

  Widget _buildGeneralSettingsTab(Color primaryColor) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _supabase.from('hr_settings').stream(primaryKey: ['id']),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final settings = snapshot.data!;

        if (settings.isEmpty) {
          return _buildEmptyGeneralContent(primaryColor);
        }

        return ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Text('Global Policy Configurations', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 20),
            ...settings.map((s) => _buildEditableGeneralItem(s, primaryColor)),
            const SizedBox(height: 30),
            _buildAddNewGeneralOption(primaryColor),
            const SizedBox(height: 12),
            _buildPredefinedSeedingOption(primaryColor),
          ],
        );
      },
    );
  }

  Widget _buildPredefinedSeedingOption(Color primaryColor) {
    return OutlinedButton.icon(
      onPressed: _seedDefaultSettings,
      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
      label: const Text('Add Predefined Defaults'),
      style: OutlinedButton.styleFrom(
        foregroundColor: primaryColor,
        side: BorderSide(color: primaryColor.withValues(alpha: 0.3)),
        padding: const EdgeInsets.all(16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
      ),
    );
  }

  Widget _buildEmptyGeneralContent(Color primaryColor) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.settings_suggest_outlined, size: 64, color: Colors.white10),
          const SizedBox(height: 20),
          Text('No Global Policies Found', style: GoogleFonts.outfit(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 40),
            child: Text('You can add individual policies or start with our predefined school settings.', 
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13)),
          ),
          const SizedBox(height: 30),
          ElevatedButton.icon(
            onPressed: _seedDefaultSettings,
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('Bring Back Predefined Settings'),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            ),
          ),
          const SizedBox(height: 15),
          TextButton.icon(
            onPressed: () => _editSetting(null),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Custom Policy'),
          ),
        ],
      ),
    );
  }

  Future<void> _seedDefaultSettings() async {
    final defaults = [
      {'key': 'probation_period', 'value': '3 Months'},
      {'key': 'late_arrival_threshold', 'value': '15 Minutes'},
      {'key': 'grace_days_late', 'value': '3 Days/Month'},
      {'key': 'annual_review_cycle', 'value': 'Apr - Mar'},
    ];

    try {
      setState(() => _isLoading = true);
      await _supabase.from('hr_settings').upsert(defaults);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Default policies restored!'), backgroundColor: Colors.green));
      }
    } catch (e) {
       debugPrint('Error seeding: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _buildEditableGeneralItem(Map<String, dynamic> s, Color primaryColor) {
    return Container(
      margin: const EdgeInsets.only(bottom: 15),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: primaryColor.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
          child: Icon(_getIconForKey(s['key']), color: primaryColor, size: 20),
        ),
        title: Text(s['key'].toString().replaceAll('_', ' ').toUpperCase(), style: GoogleFonts.outfit(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.bold)),
        subtitle: Text(s['value'].toString(), style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
        trailing: IconButton(
          icon: const Icon(Icons.edit_note_rounded, color: Colors.amberAccent),
          onPressed: () => _editSetting(s),
        ),
      ),
    );
  }

  Widget _buildAddNewGeneralOption(Color primaryColor) {
    return InkWell(
      onTap: () => _editSetting(null),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          border: Border.all(color: primaryColor.withValues(alpha: 0.3), style: BorderStyle.none),
          borderRadius: BorderRadius.circular(20),
          color: primaryColor.withValues(alpha: 0.05),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_circle_outline_rounded, color: primaryColor, size: 20),
            const SizedBox(width: 10),
            Text('Add New Global Policy', style: GoogleFonts.outfit(color: primaryColor, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  IconData _getIconForKey(String key) {
    if (key.contains('salary')) return Icons.payments_rounded;
    if (key.contains('probation')) return Icons.timer_rounded;
    if (key.contains('late')) return Icons.more_time_rounded;
    if (key.contains('grace')) return Icons.event_available_rounded;
    return Icons.settings_suggest_rounded;
  }

  void _editSetting(Map<String, dynamic>? s) {
    final keyController = TextEditingController(text: s?['key']?.toString() ?? '');
    final valController = TextEditingController(text: s?['value']?.toString() ?? '');

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E24),
        title: Text(s == null ? 'New Policy Setting' : 'Edit Policy', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: keyController,
              readOnly: s != null,
              style: const TextStyle(color: Colors.white),
              decoration: _inputDeco('Setting Key (e.g. probation_months)'),
            ),
            const SizedBox(height: 15),
            TextField(
              controller: valController,
              style: const TextStyle(color: Colors.white),
              decoration: _inputDeco('Setting Value (e.g. 3 Months)'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final data = {'key': keyController.text, 'value': valController.text};
              try {
                if (s == null) {
                  await _supabase.from('hr_settings').insert(data);
                } else {
                  await _supabase.from('hr_settings').update(data).eq('id', s['id']);
                }
                if (mounted) Navigator.pop(context);
              } catch (e) {
                debugPrint('Error: $e');
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDeco(String hint) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(color: Colors.white24, fontSize: 13),
      filled: true,
      fillColor: Colors.black26,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
    );
  }
}

class _RuleListView extends StatelessWidget {
  final String table;
  final String title;
  final String description;
  final IconData icon;

  const _RuleListView({
    required this.table,
    required this.title,
    required this.description,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: Supabase.instance.client.from(table).stream(primaryKey: ['id']),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final data = snapshot.data!;

        return Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(description, style: GoogleFonts.outfit(color: Colors.white70)),
                  const SizedBox(height: 20),
                  ...data.map((item) => GestureDetector(
                    onTap: () => showFormDialog(context, table: table, item: item),
                    child: Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.05),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Row(
                        children: [
                          Icon(icon, color: Colors.amber),
                          const SizedBox(width: 15),
                          Expanded(
                            child: Text(
                              _getRuleLabel(item, table),
                              style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
                            ),
                          ),
                          Text(
                            _getRuleValue(item, table),
                            style: GoogleFonts.outfit(color: Colors.greenAccent, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(width: 10),
                          const Icon(Icons.edit_rounded, color: Colors.white24, size: 16),
                        ],
                      ),
                    ),
                  )),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  static void showFormDialog(BuildContext context, {required String table, Map<String, dynamic>? item, bool isAdd = false}) {
    final isIncrement = table == 'performance_increment_rules';
    final controllers = <String, TextEditingController>{};

    if (isIncrement) {
      controllers['star_rating'] = TextEditingController(text: item?['star_rating']?.toString() ?? '');
      controllers['increment_value'] = TextEditingController(text: item?['increment_value']?.toString() ?? '');
      // mode is handled via dropdown or choice in real app, here we keep simpler
    } else {
      controllers['min_attendance_percentage'] = TextEditingController(text: item?['min_attendance_percentage']?.toString() ?? '');
      controllers['max_attendance_percentage'] = TextEditingController(text: item?['max_attendance_percentage']?.toString() ?? '');
      controllers['suggested_star_rating'] = TextEditingController(text: item?['suggested_star_rating']?.toString() ?? '');
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E24),
        title: Text('${isAdd ? "Add" : "Edit"} ${isIncrement ? "Increment" : "Attendance"} Rule', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: controllers.entries.map((e) => Padding(
              padding: const EdgeInsets.only(bottom: 15),
              child: TextField(
                controller: e.value,
                keyboardType: TextInputType.number,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: e.key.replaceAll('_', ' ').toUpperCase(),
                  labelStyle: const TextStyle(color: Colors.white38),
                  filled: true,
                  fillColor: Colors.black26,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                ),
              ),
            )).toList(),
          ),
        ),
        actions: [
          if (!isAdd) TextButton(
            onPressed: () async {
              await Supabase.instance.client.from(table).delete().eq('id', item!['id']);
              if (context.mounted) Navigator.pop(context);
            },
            child: const Text('Delete', style: TextStyle(color: Colors.redAccent)),
          ),
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary),
            onPressed: () async {
              final data = <String, dynamic>{};
              controllers.forEach((key, controller) {
                if (key == 'star_rating' || key == 'suggested_star_rating') {
                  data[key] = int.tryParse(controller.text) ?? 0;
                } else {
                  data[key] = double.tryParse(controller.text) ?? 0;
                }
              });
              
              if (isIncrement && isAdd) data['increment_mode'] = 'percentage';

              try {
                if (isAdd) {
                  await Supabase.instance.client.from(table).insert(data);
                } else {
                  await Supabase.instance.client.from(table).update(data).eq('id', item!['id']);
                }
                
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Rule ${isAdd ? "added" : "updated"} successfully!'), backgroundColor: Colors.green));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Operation failed: $e'), backgroundColor: Colors.red));
                }
              }
            },
            child: Text(isAdd ? 'Add Rule' : 'Save Changes', style: const TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  String _getRuleLabel(Map<String, dynamic> item, String table) {
    if (table == 'performance_increment_rules') {
      return '${item['star_rating']} Stars';
    } else {
      return '${item['min_attendance_percentage']}% - ${item['max_attendance_percentage']}%';
    }
  }

  String _getRuleValue(Map<String, dynamic> item, String table) {
    if (table == 'performance_increment_rules') {
      final mode = item['increment_mode'] == 'percentage' ? '%' : ' Fixed';
      return '+${item['increment_value']}$mode';
    } else {
      return '${item['suggested_star_rating']} Stars';
    }
  }
}
