// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/repositories/event_repository.dart';

class EventManagementDialog extends StatefulWidget {
  final Map<String, dynamic>? event;
  const EventManagementDialog({super.key, this.event});

  @override
  State<EventManagementDialog> createState() => _EventManagementDialogState();
}

class _EventManagementDialogState extends State<EventManagementDialog> {
  final _eventRepo = EventRepository();
  final _formKey = GlobalKey<FormState>();
  
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _descController = TextEditingController();
  final TextEditingController _locationController = TextEditingController();
  final TextEditingController _startDateController = TextEditingController();
  final TextEditingController _endDateController = TextEditingController();
  final TextEditingController _startTimeController = TextEditingController();
  final TextEditingController _endTimeController = TextEditingController();
  final TextEditingController _notifTitleController = TextEditingController();
  final TextEditingController _notifMessageController = TextEditingController();
  
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now();
  TimeOfDay _startTime = const TimeOfDay(hour: 8, minute: 0);
  TimeOfDay _endTime = const TimeOfDay(hour: 10, minute: 0);
  
  String? _selectedTypeId;
  String _visibilityScope = 'All Users';
  String _currentStatus = 'Scheduled';
  bool _isHoliday = false;
  bool _reminderEnabled = true;
  List<int> _reminderDays = [1, 7];
  
  String _recurrenceType = 'none';
  int _recurrenceInterval = 1;
  DateTime? _recurrenceEndDate;
  final TextEditingController _recurrenceEndDateController = TextEditingController();

  List<Map<String, dynamic>> _eventTypes = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.event?['event_name'] ?? '';
    _descController.text = widget.event?['description'] ?? '';
    _locationController.text = widget.event?['location'] ?? '';
    
    if (widget.event != null) {
      _startDate = DateTime.tryParse(widget.event!['start_date'] ?? '') ?? DateTime.now();
      _endDate = DateTime.tryParse(widget.event!['end_date'] ?? '') ?? _startDate;
      
      final startTimeStr = widget.event!['start_time'] as String?;
      if (startTimeStr != null && startTimeStr.contains(':')) {
        _startTime = _parseTimeOfDay(startTimeStr);
      }
      
      final endTimeStr = widget.event!['end_time'] as String?;
      if (endTimeStr != null && endTimeStr.contains(':')) {
        _endTime = _parseTimeOfDay(endTimeStr);
      }

      _selectedTypeId = widget.event!['event_type_id'];
      _visibilityScope = widget.event!['visibility_scope'] ?? 'All Users';
      _isHoliday = widget.event!['is_holiday'] ?? false;
      _currentStatus = widget.event!['event_status'] ?? 'Scheduled';
      _reminderEnabled = widget.event!['reminder_enabled'] ?? true;
      _reminderDays = List<int>.from(widget.event!['reminder_days'] ?? [1, 7]);
      
      _recurrenceType = widget.event!['recurrence_type'] ?? 'none';
      _recurrenceInterval = widget.event!['recurrence_interval'] ?? 1;
      final recEnd = widget.event!['recurrence_end_date'] as String?;
      if (recEnd != null) {
        _recurrenceEndDate = DateTime.tryParse(recEnd);
        _recurrenceEndDateController.text = DateFormat('yyyy-MM-dd').format(_recurrenceEndDate!);
      }
    }

    _startDateController.text = DateFormat('yyyy-MM-dd').format(_startDate);
    _endDateController.text = DateFormat('yyyy-MM-dd').format(_endDate);
    _startTimeController.text = _formatTimeOfDay(_startTime);
    _endTimeController.text = _formatTimeOfDay(_endTime);
    
    _notifTitleController.text = widget.event?['notification_title_template'] ?? 'Upcoming Event Reminder';
    _notifMessageController.text = widget.event?['reminder_message_template'] ?? 'Reminder: The event "{event_name}" will take place on {event_date}. Please make necessary preparations.';
    
    _loadEventTypes();
  }

  TimeOfDay _parseTimeOfDay(String timeStr) {
    try {
      final parts = timeStr.split(':');
      if (parts.length >= 2) {
        final hour = int.tryParse(parts[0]) ?? 0;
        final minute = int.tryParse(parts[1]) ?? 0;
        return TimeOfDay(hour: hour, minute: minute);
      }
    } catch (_) {}
    return const TimeOfDay(hour: 0, minute: 0);
  }

  String _formatTimeOfDay(TimeOfDay tod) {
    final now = DateTime.now();
    final dt = DateTime(now.year, now.month, now.day, tod.hour, tod.minute);
    return DateFormat('HH:mm').format(dt);
  }

  Future<void> _loadEventTypes() async {
    try {
      final types = await _eventRepo.getEventTypes();
      setState(() {
        _eventTypes = types;
        if (_selectedTypeId == null && types.isNotEmpty) {
          _selectedTypeId = types.first['id'];
        }
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descController.dispose();
    _locationController.dispose();
    _startDateController.dispose();
    _endDateController.dispose();
    _startTimeController.dispose();
    _endTimeController.dispose();
    _recurrenceEndDateController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const AlertDialog(
        backgroundColor: Color(0xFF3A1204),
        content: Center(child: CircularProgressIndicator(color: Color(0xFFF2A23A))),
      );
    }

    return AlertDialog(
      backgroundColor: const Color(0xFF3A1204),
      title: Text(
        widget.event == null ? 'Create Event' : 'Edit Event',
        style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
      ),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildTextField(_nameController, 'Event Name', Icons.event),
              const SizedBox(height: 12),
              _buildTypeDropdown(),
              const SizedBox(height: 12),
              _buildTextField(_locationController, 'Location', Icons.location_on),
              const SizedBox(height: 12),
              _buildTextField(_descController, 'Description', Icons.description, maxLines: 2),
              const SizedBox(height: 16),
              
              // Date and Time Row
              Row(
                children: [
                  Expanded(child: _buildDateRangePicker()),
                  const SizedBox(width: 12),
                  Expanded(child: _buildVisibilityDropdown()),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(child: _buildTimePicker('Start Time', _startTimeController, (t) => _startTime = t)),
                  const SizedBox(width: 12),
                  Expanded(child: _buildTimePicker('End Time', _endTimeController, (t) => _endTime = t)),
                ],
              ),
              const SizedBox(height: 20),
              
              // Recurrence Section
              _buildRecurrenceSection(),
              const SizedBox(height: 12),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Mark as Holiday', style: GoogleFonts.outfit(color: Colors.white70)),
                  Switch(
                    value: _isHoliday,
                    activeThumbColor: Colors.redAccent,
                    onChanged: (v) => setState(() => _isHoliday = v),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildReminderSection(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () { if (context.mounted) Navigator.pop(context); }, child: const Text('Cancel')),
        ElevatedButton(
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF2A23A)),
          onPressed: _saveEvent,
          child: Text(widget.event == null ? 'Create' : 'Save', style: const TextStyle(color: Colors.black)),
        ),
      ],
    );
  }

  Widget _buildRecurrenceSection() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.repeat, color: Color(0xFFF2A23A), size: 16),
              const SizedBox(width: 8),
              Text('RECURRENCE', style: GoogleFonts.outfit(color: const Color(0xFFF2A23A), fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1)),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _recurrenceType,
            dropdownColor: const Color(0xFF3A1204),
            style: const TextStyle(color: Colors.white, fontSize: 13),
            items: ['none', 'daily', 'weekly', 'monthly'].map((v) => DropdownMenuItem(
              value: v,
              child: Text(v.toUpperCase(), style: const TextStyle(color: Colors.white)),
            )).toList(),
            onChanged: (v) => setState(() => _recurrenceType = v!),
            decoration: const InputDecoration(labelText: 'Type', labelStyle: TextStyle(color: Colors.white54), isDense: true),
          ),
          if (_recurrenceType != 'none') ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextFormField(
                    initialValue: _recurrenceInterval.toString(),
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(labelText: 'Every (X days/weeks)', labelStyle: TextStyle(color: Colors.white54), isDense: true),
                    onChanged: (v) => _recurrenceInterval = int.tryParse(v) ?? 1,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextFormField(
                    controller: _recurrenceEndDateController,
                    readOnly: true,
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                    decoration: const InputDecoration(labelText: 'End Date', labelStyle: TextStyle(color: Colors.white54), isDense: true),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _recurrenceEndDate ?? DateTime.now().add(const Duration(days: 30)),
                        firstDate: DateTime.now(),
                        lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
                      );
                      if (d != null) {
                        setState(() {
                          _recurrenceEndDate = d;
                          _recurrenceEndDateController.text = DateFormat('yyyy-MM-dd').format(d);
                        });
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, IconData icon, {int maxLines = 1}) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white54),
        prefixIcon: Icon(icon, color: Colors.white54),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: Colors.white12)),
      ),
      validator: (v) => v == null || v.isEmpty ? 'Required' : null,
    );
  }

  Widget _buildTypeDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _selectedTypeId,
      dropdownColor: const Color(0xFF3A1204),
      items: _eventTypes.map((t) => DropdownMenuItem(
        value: t['id'] as String,
        child: Row(
          children: [
            Icon(Icons.circle, color: _hexToColor(t['color']), size: 12),
            const SizedBox(width: 8),
            Text(t['name'] as String, style: const TextStyle(color: Colors.white)),
          ],
        ),
      )).toList(),
      onChanged: (v) => setState(() => _selectedTypeId = v),
      decoration: InputDecoration(
        labelText: 'Event Type',
        labelStyle: const TextStyle(color: Colors.white54),
        prefixIcon: const Icon(Icons.category, color: Colors.white54),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }

  Widget _buildVisibilityDropdown() {
    return DropdownButtonFormField<String>(
      initialValue: _visibilityScope,
      dropdownColor: const Color(0xFF3A1204),
      items: ['All Users', 'Staff Only', 'Admin Only'].map((v) => DropdownMenuItem(
        value: v,
        child: Text(v, style: const TextStyle(color: Colors.white, fontSize: 13)),
      )).toList(),
      onChanged: (v) => setState(() => _visibilityScope = v!),
      decoration: InputDecoration(
        labelText: 'Visibility',
        labelStyle: const TextStyle(color: Colors.white54),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }

  Widget _buildDateRangePicker() {
    final rangeText = _startDate.year == _endDate.year && _startDate.month == _endDate.month && _startDate.day == _endDate.day
        ? _startDateController.text
        : '${_startDateController.text} to ${_endDateController.text}';

    return TextFormField(
      controller: TextEditingController(text: rangeText),
      readOnly: true,
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: InputDecoration(
        labelText: 'Date Range',
        labelStyle: const TextStyle(color: Colors.white54),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
        suffixIcon: const Icon(Icons.date_range, color: Colors.white54, size: 20),
      ),
      onTap: () async {
        final initialRange = DateTimeRange(start: _startDate, end: _endDate);
        final d = await showDateRangePicker(
          context: context,
          initialDateRange: initialRange,
          firstDate: DateTime.now().subtract(const Duration(days: 365)),
          lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
          builder: (context, child) {
            return Theme(
              data: Theme.of(context).copyWith(
                colorScheme: const ColorScheme.dark(
                  primary: Color(0xFFF2A23A),
                  onPrimary: Colors.black,
                  surface: Color(0xFF3A1204),
                  onSurface: Colors.white,
                ),
              ),
              child: child!,
            );
          },
        );
        if (d != null) {
          setState(() {
            _startDate = d.start;
            _endDate = d.end;
            _startDateController.text = DateFormat('yyyy-MM-dd').format(d.start);
            _endDateController.text = DateFormat('yyyy-MM-dd').format(d.end);
          });
        }
      },
    );
  }

  Widget _buildTimePicker(String label, TextEditingController controller, Function(TimeOfDay) onSelected) {
    return TextFormField(
      controller: controller,
      readOnly: true,
      style: const TextStyle(color: Colors.white, fontSize: 13),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white54),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
      ),
      onTap: () async {
        final t = await showTimePicker(
          context: context,
          initialTime: _startTime,
        );
        if (t != null) {
          setState(() {
            onSelected(t);
            controller.text = _formatTimeOfDay(t);
          });
        }
      },
    );
  }

  Widget _buildReminderSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Enable Reminders', style: GoogleFonts.outfit(color: Colors.white70)),
            Switch(
              value: _reminderEnabled,
              activeThumbColor: const Color(0xFFF2A23A),
              onChanged: (v) => setState(() => _reminderEnabled = v),
            ),
          ],
        ),
        if (_reminderEnabled) ...[
          const SizedBox(height: 8),
          Text('Notify before:', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
          Wrap(
            spacing: 8,
            children: [1, 3, 5, 7].map((d) {
              final isSelected = _reminderDays.contains(d);
              return FilterChip(
                label: Text('$d d', style: TextStyle(color: isSelected ? Colors.black : Colors.white)),
                selected: isSelected,
                selectedColor: const Color(0xFFF2A23A),
                checkmarkColor: Colors.black,
                backgroundColor: Colors.white10,
                onSelected: (selected) {
                  setState(() {
                    if (selected) {
                      _reminderDays.add(d);
                    } else {
                      _reminderDays.remove(d);
                    }
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          _buildTextField(_notifTitleController, 'Notification Title', Icons.title),
          const SizedBox(height: 12),
          _buildTextField(_notifMessageController, 'Reminder Message Template', Icons.message, maxLines: 2),
          const SizedBox(height: 4),
          Text(
            'Variables: {event_name}, {event_date}, {location}',
            style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, fontStyle: FontStyle.italic),
          ),
        ],
      ],
    );
  }

  Color _hexToColor(String? hex) {
    if (hex == null || hex.isEmpty) return Colors.grey;
    final buffer = StringBuffer();
    if (hex.length == 6 || hex.length == 7) buffer.write('ff');
    buffer.write(hex.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
  }

  Future<void> _saveEvent() async {
    if (!_formKey.currentState!.validate()) return;
    
    final startTimeStr = '${_startTime.hour.toString().padLeft(2, '0')}:${_startTime.minute.toString().padLeft(2, '0')}';
    final endTimeStr = '${_endTime.hour.toString().padLeft(2, '0')}:${_endTime.minute.toString().padLeft(2, '0')}';

    if (!mounted) return;

    // Conflict Detection
    final conflicts = await _eventRepo.checkConflicts(
      _startDateController.text,
      _endDateController.text,
      startTimeStr,
      endTimeStr,
      excludeId: widget.event?['id'],
    );

    if (conflicts.isNotEmpty) {
      final override = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: const Color(0xFF3A1204),
          title: Text('Schedule Conflict', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Text('Another event ("${conflicts.first['event_name']}") is already scheduled at this time. Do you want to override and save anyway?', 
            style: GoogleFonts.outfit(color: Colors.white70)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.orangeAccent),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Override', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      );
      if (override != true) return;
    }

    final eventData = {
      'event_name': _nameController.text.trim(),
      'event_type_id': _selectedTypeId,
      'description': _descController.text.trim(),
      'start_date': _startDateController.text,
      'end_date': _endDateController.text,
      'start_time': startTimeStr,
      'end_time': endTimeStr,
      'location': _locationController.text.trim(),
      'visibility_scope': _visibilityScope,
      'is_holiday': _isHoliday,
      'reminder_enabled': _reminderEnabled,
      'reminder_days': _reminderDays,
      'notification_title_template': _notifTitleController.text.trim(),
      'reminder_message_template': _notifMessageController.text.trim(),
      'event_status': _currentStatus,
      'recurrence_type': _recurrenceType,
      'recurrence_interval': _recurrenceInterval,
      'recurrence_end_date': _recurrenceEndDate != null ? DateFormat('yyyy-MM-dd').format(_recurrenceEndDate!) : null,
    };

    try {
      if (widget.event == null) {
        await _eventRepo.createEvent(eventData);
      } else {
        await _eventRepo.updateEvent(widget.event!['id'], eventData);
      }
      if (context.mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
  }
}
