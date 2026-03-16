import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../core/navigation/app_navigation_provider.dart';

class AdminAttendanceEditorScreen extends ConsumerStatefulWidget {
  final String userId;
  final String userName;

  const AdminAttendanceEditorScreen({
    super.key,
    required this.userId,
    required this.userName,
  });

  @override
  ConsumerState<AdminAttendanceEditorScreen> createState() => _AdminAttendanceEditorScreenState();
}

class _AdminAttendanceEditorScreenState extends ConsumerState<AdminAttendanceEditorScreen> {
  final _attendanceRepo = AttendanceRepository();
  DateTime _selectedDate = DateTime.now();
  String _status = 'present';
  final _reasonController = TextEditingController();
  bool _isSubmitting = false;

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        // Integrated Back Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.05))),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => ref.read(appNavigationProvider.notifier).goBack(),
              ),
              const SizedBox(width: 8),
              Text(
                'Attendance Override', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: primaryColor.withValues(alpha: 0.1)),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    backgroundColor: primaryColor,
                    child: Text(widget.userName[0], style: const TextStyle(color: Colors.white)),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(widget.userName, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18)),
                        Text('Rule 6 Manual Correction', style: GoogleFonts.outfit(color: Colors.black38, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            Text('Date of Modification', style: GoogleFonts.outfit(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 8),
            InkWell(
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _selectedDate,
                  firstDate: DateTime(2024),
                  lastDate: DateTime.now(),
                );
                if (date != null) setState(() => _selectedDate = date);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.calendar_today_rounded, size: 18, color: Colors.black54),
                    const SizedBox(width: 12),
                    Text(DateFormat('EEEE, dd MMMM yyyy').format(_selectedDate)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Corrected Status', style: GoogleFonts.outfit(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _status,
              items: ['present', 'absent', 'half_day', 'late'].map((s) => DropdownMenuItem(
                value: s,
                child: Text(s.replaceAll('_', ' ').toUpperCase(), style: GoogleFonts.outfit(fontSize: 14)),
              )).toList(),
              onChanged: (v) => setState(() => _status = v!),
              decoration: InputDecoration(
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
            const SizedBox(height: 24),
            Text('Correction Reason (Required for Audit)', style: GoogleFonts.outfit(fontWeight: FontWeight.w600, fontSize: 14)),
            const SizedBox(height: 8),
            TextField(
              controller: _reasonController,
              maxLines: 3,
              decoration: InputDecoration(
                hintText: 'Explain why this record is being modified...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _isSubmitting ? null : _submitCorrection,
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  elevation: 0,
                ),
                child: _isSubmitting
                    ? const CircularProgressIndicator(color: Colors.white)
                    : Text('COMMIT STATUS OVERRIDE', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, letterSpacing: 1)),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '⚠ Any change made here will be logged permanently in the Security Audit Trail and a WhatsApp notification will be sent to the teacher.',
              textAlign: TextAlign.center,
              style: GoogleFonts.outfit(fontSize: 11, color: Colors.redAccent, height: 1.5),
            ),
          ],
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _submitCorrection() async {
    if (_reasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please provide a reason for modification.')));
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      await _attendanceRepo.updateAttendanceRecord(
        userId: widget.userId,
        date: DateFormat('yyyy-MM-dd').format(_selectedDate),
        newStatus: _status,
        reason: _reasonController.text.trim(),
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Attendance record updated and logged.'), backgroundColor: Colors.green));
        ref.read(appNavigationProvider.notifier).goBack();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Commit failed: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}
