import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';

class BillingSettingsScreen extends StatefulWidget {
  const BillingSettingsScreen({super.key});

  @override
  State<BillingSettingsScreen> createState() => _BillingSettingsScreenState();
}

class _BillingSettingsScreenState extends State<BillingSettingsScreen> {
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  bool _isSaving = false;

  bool _autoCharges = true;
  bool _autoReminders = true;
  final _templateController = TextEditingController();
  final _lateFeeController = TextEditingController(text: '50');
  List<int> _reminderDays = [1, 25];
  int _broadcastExpiryDays = 7;
  int _lateFeeDay = 10;
  int _generationDay = 1;
  TimeOfDay _generationTime = const TimeOfDay(hour: 0, minute: 0);

  @override
  void initState() {
    super.initState();
    _loadSettings();
  }

  @override
  void dispose() {
    _templateController.dispose();
    _lateFeeController.dispose();
    super.dispose();
  }

  Future<void> _loadSettings() async {
    try {
      final data = await _supabase.from('system_settings').select().eq('id', 'billing_config').maybeSingle();
      if (data != null && data['value'] != null) {
        final config = data['value'] as Map<String, dynamic>;
        setState(() {
          _autoCharges = config['auto_monthly_charges'] ?? true;
          _autoReminders = config['auto_reminders'] ?? true;
          _templateController.text = config['reminder_template'] ?? '';
          _reminderDays = List<int>.from(config['reminder_days'] ?? [1, 25]);
          _generationDay = config['generation_day'] ?? 1;
          final timeStr = config['generation_time'] ?? '00:00';
          final parts = timeStr.split(':');
          if (parts.length == 2) {
            _generationTime = TimeOfDay(
              hour: int.tryParse(parts[0]) ?? 0,
              minute: int.tryParse(parts[1]) ?? 0,
            );
          }
        });
      }

      final broadcastData = await _supabase.from('system_settings').select().eq('id', 'broadcast_expiry_config').maybeSingle();
      if (broadcastData != null && broadcastData['value'] != null) {
        final bConfig = broadcastData['value'] as Map<String, dynamic>;
        setState(() {
          _broadcastExpiryDays = bConfig['default_days'] ?? 7;
        });
      }

      final lateFeeData = await _supabase.from('system_settings').select().eq('id', 'late_fee_config').maybeSingle();
      if (lateFeeData != null && lateFeeData['value'] != null) {
        final lfConfig = lateFeeData['value'] as Map<String, dynamic>;
        setState(() {
          _lateFeeController.text = (lfConfig['amount'] ?? 50).toString();
          _lateFeeDay = lfConfig['day_of_month'] ?? 10;
        });
      }
    } catch (e) {
      debugPrint('Error loading billing settings: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveSettings() async {
    try {
      setState(() => _isSaving = true);
      await _supabase.from('system_settings').upsert({
        'id': 'billing_config',
        'value': {
          'auto_monthly_charges': _autoCharges,
          'auto_reminders': _autoReminders,
          'reminder_template': _templateController.text,
          'reminder_days': _reminderDays,
          'generation_day': _generationDay,
          'generation_time': '${_generationTime.hour.toString().padLeft(2, '0')}:${_generationTime.minute.toString().padLeft(2, '0')}',
        },
        'updated_at': DateTime.now().toIso8601String(),
      });

      await _supabase.from('system_settings').upsert({
        'id': 'broadcast_expiry_config',
        'value': {'default_days': _broadcastExpiryDays},
        'updated_at': DateTime.now().toIso8601String(),
      });

      await _supabase.from('system_settings').upsert({
        'id': 'late_fee_config',
        'value': {
          'amount': double.tryParse(_lateFeeController.text) ?? 50.0,
          'day_of_month': _lateFeeDay,
        },
        'updated_at': DateTime.now().toIso8601String(),
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Settings saved successfully!'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error saving settings: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _triggerManualReminder() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Manual Trigger', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: const Text('Send fee reminders to all parents with outstanding balance immediately?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Send Now')),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _supabase.rpc('rpc_send_fee_reminders', params: {'type': 'manual'});
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Reminder broadcast initiated!'), backgroundColor: Colors.blue),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Trigger failed: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Future<void> _triggerManualBilling() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Generate Monthly Bills', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: const Text('This will generate/update monthly fee invoices for all active students for the current month. Proceed?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Generate Now')),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await _supabase.functions.invoke('generate-monthly-fees', body: {'forceRun': true});
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Monthly billing process initiated!'), backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Generation failed: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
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
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildSectionHeader('Automated Logic'),
                _buildToggleTile(
                  'Auto-generate Monthly Fee',
                  'Creates debit entries on the ${ _generationDay == 1 ? "1st" : _generationDay == 2 ? "2nd" : _generationDay == 3 ? "3rd" : "${_generationDay}th"} of every month at ${_generationTime.format(context)}.',
                  _autoCharges,
                  (v) => setState(() => _autoCharges = v),
                ),
                if (_autoCharges) ...[
                   Padding(
                    padding: const EdgeInsets.only(left: 12, bottom: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildGenerationDayPicker(),
                        const SizedBox(height: 12),
                        _buildGenerationTimePicker(),
                      ],
                    ),
                  ),
                ],
                _buildToggleTile(
                  'Enable Auto-Reminders',
                  'Sends WhatsApp summaries on scheduled days.',
                  _autoReminders,
                  (v) => setState(() => _autoReminders = v),
                ),
                const SizedBox(height: 32),
                _buildSectionHeader('Late Fee (Fine) Configuration'),
                _buildLateFeePicker(),
                const SizedBox(height: 32),
                _buildSectionHeader('Reminder Schedule'),
                _buildScheduleSelector(),
                const SizedBox(height: 32),
                _buildSectionHeader('Notification Template'),
                const SizedBox(height: 12),
                TextField(
                  controller: _templateController,
                  maxLines: 12,
                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    hintText: 'Enter template text...',
                    helperText: 'Placeholders: [Parent Name], [Student Name], [Monthly Debit], [Monthly Credit], [Previous Dues], [Outstanding]',
                    helperStyle: const TextStyle(color: Colors.white38, fontSize: 10),
                  ),
                ),
                const SizedBox(height: 48),
                _buildSectionHeader('Broadcast Policy'),
                _buildBroadcastExpirySelector(),
                const SizedBox(height: 32),
                SizedBox(
                  width: double.infinity,
                  height: 56,
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : _saveSettings,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.greenAccent,
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    icon: _isSaving 
                      ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black))
                      : const Icon(Icons.save_rounded),
                    label: Text('SAVE ALL SETTINGS', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 40),
                Center(
                  child: Column(
                    children: [
                      ElevatedButton.icon(
                        onPressed: _triggerManualBilling,
                        icon: const Icon(Icons.receipt_long_rounded),
                        label: const Text('GENERATE MONTHLY BILLS NOW'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.greenAccent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          minimumSize: const Size(300, 56),
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        onPressed: _triggerManualReminder,
                        icon: const Icon(Icons.send_rounded),
                        label: const Text('TRIGGER MANUAL REMINDER NOW'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.orangeAccent,
                          foregroundColor: Colors.black,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          minimumSize: const Size(300, 56),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 60),
              ],
            ),
          ),
        ),
      );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Text(
        title.toUpperCase(),
        style: GoogleFonts.outfit(color: Theme.of(context).primaryColor, fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 1),
      ),
    );
  }

  Widget _buildToggleTile(String title, String subtitle, bool value, ValueChanged<bool> onChanged) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: SwitchListTile(
        title: Text(title, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        subtitle: Text(subtitle, style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12)),
        value: value,
        onChanged: onChanged,
        activeThumbColor: Colors.greenAccent,
      ),
    );
  }

  Widget _buildScheduleSelector() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [
            Color(0xFFF2A23A),
            Color(0xFFE38FA2),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Selected Reminder Days', style: GoogleFonts.outfit(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: [1, 10, 15, 20, 25, 28, 30].map((day) {
              final isSelected = _reminderDays.contains(day);
              return FilterChip(
                label: Text(
                  day.toString(),
                  style: GoogleFonts.outfit(
                    color: isSelected ? const Color(0xFFFBE4C7) : Colors.white70,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  ),
                ),
                selected: isSelected,
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _reminderDays.add(day);
                    } else if (_reminderDays.length > 1) {
                      _reminderDays.remove(day);
                    }
                  });
                },
                backgroundColor: const Color(0xFF140B0A),
                selectedColor: const Color(0xFF140B0A),
                checkmarkColor: Colors.blueAccent, // Change to blue for visibility
                showCheckmark: isSelected, // Only show checkmark if selected
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: const BorderSide(color: Colors.transparent), // Remove border
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildBroadcastExpirySelector() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Message Auto-Deletion Period',
            style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(height: 4),
          Text(
            'Broadcast messages and their attachments will be permanently removed after this many days.',
            style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11),
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [3, 7, 10, 15, 30].map((days) {
              final isSelected = _broadcastExpiryDays == days;
              return ChoiceChip(
                label: Text('$days DAYS', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 11)),
                selected: isSelected,
                onSelected: (val) {
                  if (val) setState(() => _broadcastExpiryDays = days);
                },
                backgroundColor: Colors.white.withValues(alpha: 0.05),
                selectedColor: Colors.orangeAccent,
                labelStyle: TextStyle(color: isSelected ? Colors.black : Colors.white70),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildLateFeePicker() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.money_off_csred_rounded, color: Colors.redAccent, size: 20),
              const SizedBox(width: 12),
              Text('Monthly Late Fee Amount', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _lateFeeController,
            keyboardType: TextInputType.number,
            style: GoogleFonts.outfit(color: Colors.white),
            decoration: InputDecoration(
              prefixText: '₹ ',
              prefixStyle: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.05),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Apply after which day of the month?',
            style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [5, 10, 15].map((day) {
              final isSelected = _lateFeeDay == day;
              return ChoiceChip(
                label: Text('AFTER THE ${day}TH', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 10)),
                selected: isSelected,
                onSelected: (val) {
                  if (val) setState(() => _lateFeeDay = day);
                },
                backgroundColor: Colors.white.withValues(alpha: 0.05),
                selectedColor: Colors.redAccent,
                labelStyle: TextStyle(color: isSelected ? Colors.white : Colors.white70),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildGenerationDayPicker() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SELECT GENERATION DAY',
            style: GoogleFonts.outfit(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [1, 5, 10, 15, 20, 25, 28].map((day) {
              final isSelected = _generationDay == day;
              return ChoiceChip(
                label: Text(
                  day == 1 ? '1ST' : day == 28 ? '28TH' : '${day}TH', 
                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 10)
                ),
                selected: isSelected,
                onSelected: (val) {
                  if (val) setState(() => _generationDay = day);
                },
                backgroundColor: Colors.white.withValues(alpha: 0.05),
                selectedColor: Colors.greenAccent,
                labelStyle: TextStyle(color: isSelected ? Colors.black : Colors.white70),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }

  Widget _buildGenerationTimePicker() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'SELECT GENERATION TIME',
            style: GoogleFonts.outfit(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1),
          ),
          const SizedBox(height: 16),
          InkWell(
            onTap: () async {
              final picked = await showTimePicker(
                context: context,
                initialTime: _generationTime,
                builder: (context, child) {
                  return Theme(
                    data: Theme.of(context).copyWith(
                      colorScheme: const ColorScheme.dark(
                        primary: Colors.greenAccent,
                        onPrimary: Colors.black,
                        surface: Color(0xFF2A0C03),
                        onSurface: Colors.white,
                      ),
                    ),
                    child: child!,
                  );
                },
              );
              if (picked != null) {
                setState(() => _generationTime = picked);
              }
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.access_time_rounded, color: Colors.greenAccent, size: 20),
                  const SizedBox(width: 12),
                  Text(
                    _generationTime.format(context),
                    style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
                  ),
                  const SizedBox(width: 12),
                  const Icon(Icons.edit_rounded, color: Colors.white38, size: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
