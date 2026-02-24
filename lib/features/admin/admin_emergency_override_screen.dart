import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class AdminEmergencyOverrideScreen extends StatefulWidget {
  const AdminEmergencyOverrideScreen({super.key});

  @override
  State<AdminEmergencyOverrideScreen> createState() => _AdminEmergencyOverrideScreenState();
}

class _AdminEmergencyOverrideScreenState extends State<AdminEmergencyOverrideScreen> {
  final _supabase = Supabase.instance.client;
  bool _sandwichEnabled = true;
  DateTime? _frozenUntil;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final sandwichRes = await _supabase.from('system_settings').select().eq('id', 'sandwich_rule_config').maybeSingle();
      final freezeRes = await _supabase.from('system_settings').select().eq('id', 'attendance_freeze_config').maybeSingle();

      setState(() {
        if (sandwichRes != null) {
          _sandwichEnabled = sandwichRes['value']['enabled'] ?? true;
        }
        if (freezeRes != null && freezeRes['value']['frozen_until'] != null) {
          _frozenUntil = DateTime.parse(freezeRes['value']['frozen_until']);
        }
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading settings: $e');
      setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSandwichRule(bool enabled) async {
    await _supabase.from('system_settings').upsert({
      'id': 'sandwich_rule_config',
      'value': {'enabled': enabled},
      'updated_at': DateTime.now().toIso8601String(),
    });
    setState(() => _sandwichEnabled = enabled);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Sandwich Rule ${enabled ? 'Enabled' : 'Disabled'} Globally')),
    );
  }

  Future<void> _saveFreezeDate(DateTime? date) async {
    await _supabase.from('system_settings').upsert({
      'id': 'attendance_freeze_config',
      'value': {'frozen_until': date?.toIso8601String()},
      'updated_at': DateTime.now().toIso8601String(),
    });
    setState(() => _frozenUntil = date);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Attendance Freeze Updated')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(
        title: Text('Emergency Override Mode', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          _buildInfoCard(
            'Emergency Control',
            'Use these settings to temporarily override standard system rules during special circumstances.',
            Icons.warning_amber_rounded,
            Colors.orange,
          ),
          const SizedBox(height: 24),
          
          // Sandwich Rule Toggle
          _buildOverrideCard(
            title: 'Extended Holiday Sandwich Rule',
            subtitle: 'When enabled, holidays between absences are counted as absent.',
            icon: Icons.layers_outlined,
            trailing: Switch.adaptive(
              value: _sandwichEnabled,
              onChanged: _saveSandwichRule,
              activeColor: primaryColor,
            ),
          ),
          
          const SizedBox(height: 16),
          
          // Attendance Freeze
          _buildOverrideCard(
            title: 'Attendance Data Freeze',
            subtitle: 'Lock editing/corrections for all dates on or before selected date.',
            icon: Icons.ac_unit_rounded,
            trailing: TextButton(
              onPressed: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _frozenUntil ?? DateTime.now(),
                  firstDate: DateTime(2024),
                  lastDate: DateTime.now(),
                );
                if (picked != null) _saveFreezeDate(picked);
              },
              child: Text(
                _frozenUntil == null ? 'Set Date' : DateFormat('dd MMM yyyy').format(_frozenUntil!),
                style: TextStyle(color: primaryColor, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          
          if (_frozenUntil != null)
            Padding(
              padding: const EdgeInsets.only(top: 8, left: 16),
              child: TextButton(
                onPressed: () => _saveFreezeDate(null),
                child: const Text('Clear Freeze', style: TextStyle(color: Colors.red, fontSize: 12)),
              ),
            ),

          const SizedBox(height: 32),
          Text(
            'LOGGING & TRANSPARENCY',
            style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.grey, letterSpacing: 1.2),
          ),
          const SizedBox(height: 12),
          _buildOverrideCard(
            title: 'Override Audit Logs',
            subtitle: 'All override actions are logged with timestamp and admin ID.',
            icon: Icons.assignment_turned_in_outlined,
            trailing: Icon(Icons.chevron_right, color: Colors.grey.shade400),
            onTap: () {
              // Navigate to audit logs if desired
            },
          ),
        ],
      ),
    );
  }

  Widget _buildInfoCard(String title, String desc, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 32),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: color)),
                const SizedBox(height: 4),
                Text(desc, style: GoogleFonts.outfit(fontSize: 13, color: color.withOpacity(0.8))),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverrideCard({
    required String title,
    required String subtitle,
    required IconData icon,
    required Widget trailing,
    VoidCallback? onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.03), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: Colors.black87),
        ),
        title: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 15)),
        subtitle: Text(subtitle, style: GoogleFonts.outfit(fontSize: 12, color: Colors.grey)),
        trailing: trailing,
      ),
    );
  }
}
