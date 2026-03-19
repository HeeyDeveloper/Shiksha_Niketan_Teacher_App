import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/access_control_service.dart';

class AdminEmergencyOverrideScreen extends StatefulWidget {
  final bool showAppBar;
  const AdminEmergencyOverrideScreen({super.key, this.showAppBar = true});

  @override
  State<AdminEmergencyOverrideScreen> createState() => _AdminEmergencyOverrideScreenState();
}

class _AdminEmergencyOverrideScreenState extends State<AdminEmergencyOverrideScreen> {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  bool _sandwichRule = true;
  bool _dataFreeze = false;
  DateTime? _frozenUntil;
  bool _isLoading = true;

  bool get _canEditStaffIntel => _access.currentUserCanEdit('Staff Intel');

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    try {
      final sandwichRes = await _supabase.from('system_settings').select().eq('id', 'sandwich_rule_config').maybeSingle();
      final freezeRes = await _supabase.from('system_settings').select().eq('id', 'attendance_freeze_config').maybeSingle();

      if (!mounted) return;
      setState(() {
        if (sandwichRes != null) {
          _sandwichRule = sandwichRes['value']['enabled'] ?? true;
        }
        if (freezeRes != null && freezeRes['value']['frozen_until'] != null) {
          _frozenUntil = DateTime.parse(freezeRes['value']['frozen_until']);
          _dataFreeze = true;
        }
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading settings: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSandwichRule(bool enabled) async {
    if (!_canEditStaffIntel) return;
    await _supabase.from('system_settings').upsert({
      'id': 'sandwich_rule_config',
      'value': {'enabled': enabled},
      'updated_at': DateTime.now().toIso8601String(),
    });
    if (!mounted) return;
    setState(() => _sandwichRule = enabled);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Sandwich Rule ${enabled ? 'Enabled' : 'Disabled'} Globally')),
    );
  }

  Future<void> _saveFreezeDate(DateTime? date) async {
    if (!_canEditStaffIntel) return;
    await _supabase.from('system_settings').upsert({
      'id': 'attendance_freeze_config',
      'value': {'frozen_until': date?.toIso8601String()},
      'updated_at': DateTime.now().toIso8601String(),
    });
    if (!mounted) return;
    setState(() {
      _frozenUntil = date;
      _dataFreeze = date != null;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(date != null ? 'Attendance Frozen Until ${DateFormat('dd MMM').format(date)}' : 'Attendance Freeze Lifted')),
    );
  }

  // New method to handle updates for the new UI
  Future<void> _updateOverride(String settingId, bool value) async {
    if (!_canEditStaffIntel) return;
    if (settingId == 'sandwich_rule_enabled') {
      await _saveSandwichRule(value);
    } else if (settingId == 'attendance_data_freeze') {
      if (value) {
        // If enabling freeze, prompt for date
        final picked = await showDatePicker(
          context: context,
          initialDate: _frozenUntil ?? DateTime.now(),
          firstDate: DateTime(2024),
          lastDate: DateTime.now(),
        );
        if (picked != null) {
          await _saveFreezeDate(picked);
        } else {
          // User cancelled date selection, so don't enable freeze UI
          if (mounted) setState(() => _dataFreeze = false);
        }
      } else {
        // If disabling freeze, clear the date
        await _saveFreezeDate(null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Center(child: CircularProgressIndicator());

    return SingleChildScrollView(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFF8E2DE2), Color(0xFF4A00E0)],
              ),
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(20),
                bottomRight: Radius.circular(20),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.gavel_rounded, color: Colors.white70),
                    const SizedBox(width: 12),
                    Text(
                      'Global Governance Controls',
                      style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                const SizedBox(height: 32),
                Text(
                  'System Overrides',
                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  'Enforce or suspend institutional attendance mandates, sandwich rules, and data integrity freezes across the ecosystem.',
                  style: GoogleFonts.outfit(color: Colors.white60, fontSize: 13, height: 1.6),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              children: [
                _buildOverrideCard(
                  title: 'Sandwich Rule Enforcement',
                  subtitle: 'Automatically marks weekends/holidays as UNPAID if staff is absent on both preceding and succeeding workdays.',
                  icon: Icons.layers_outlined,
                  value: _sandwichRule,
                  onChanged: _canEditStaffIntel ? (v) => _updateOverride('sandwich_rule_enabled', v) : null,
                ),
                const SizedBox(height: 16),
                _buildOverrideCard(
                  title: 'Attendance Data Freeze',
                  subtitle: _dataFreeze && _frozenUntil != null 
                    ? 'Records frozen up to ${DateFormat('dd MMM yyyy').format(_frozenUntil!)}' 
                    : 'Suspends all attendance corrections and logging for past dates to preserve historical audit integrity.',
                  icon: Icons.ac_unit_rounded,
                  value: _dataFreeze,
                  onChanged: _canEditStaffIntel ? (v) => _updateOverride('attendance_data_freeze', v) : null,
                ),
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
    required bool value,
    required ValueChanged<bool>? onChanged,
    VoidCallback? onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF1C1311),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(10)),
          child: Icon(icon, color: Colors.blueAccent),
        ),
        title: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white)),
        subtitle: Text(subtitle, style: GoogleFonts.outfit(fontSize: 12, color: Colors.white60)),
        trailing: Switch.adaptive(
          value: value,
          onChanged: onChanged,
          activeThumbColor: Colors.blueAccent,
        ),
      ),
    );
  }
}
