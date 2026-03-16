import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/services/access_control_service.dart';
import '../../core/navigation/view_arguments_provider.dart';
import '../../core/navigation/app_navigation_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:intl/intl.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../../data/repositories/audit_log_repository.dart';
import './admin_attendance_editor_screen.dart';
import './staff_registration_screen.dart';

class TeacherManagementScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const TeacherManagementScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<TeacherManagementScreen> createState() => _TeacherManagementScreenState();
}

class _TeacherManagementScreenState extends ConsumerState<TeacherManagementScreen> {
  final _emailController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _searchController = TextEditingController();
  String _selectedRole = 'teacher';
  String _searchQuery = '';

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final content = Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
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
              stops: [0.0, 0.25, 0.55, 0.8, 1.0],
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: Row(
            children: [
              const Icon(Icons.badge_rounded, color: Colors.white70),
              const SizedBox(width: 12),
              Text(
                'Institutional Human Resources',
                style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
          child: TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _searchQuery = value.toLowerCase()),
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Search by name, role, or ID...',
              hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.3)),
              prefixIcon: Icon(Icons.search_rounded, color: primaryColor.withValues(alpha: 0.7)),
              filled: true,
              fillColor: const Color(0xFF160D0B),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: primaryColor.withValues(alpha: 0.1)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide(color: primaryColor.withValues(alpha: 0.3)),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 0),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder(
            stream: Supabase.instance.client.from('profiles').stream(primaryKey: ['id']),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final teachers = snapshot.data!.where((t) {
                final name = (t['full_name'] ?? '').toString().toLowerCase();
                final role = (t['role'] ?? '').toString().toLowerCase();
                final empId = (t['employee_id'] ?? '').toString().toLowerCase();
                final shiftId = (t['weekday_shift_id'] ?? t['assigned_shift_id'] ?? '').toString().toLowerCase();
                return name.contains(_searchQuery) || role.contains(_searchQuery) || empId.contains(_searchQuery) || shiftId.contains(_searchQuery);
              }).toList();

              teachers.sort((a, b) {
                final aRole = (a['role'] ?? '').toString().toLowerCase();
                final bRole = (b['role'] ?? '').toString().toLowerCase();
                final aName = (a['full_name'] ?? '').toString().toLowerCase();
                final bName = (b['full_name'] ?? '').toString().toLowerCase();

                if (aRole == 'admin' && bRole != 'admin') return -1;
                if (aRole != 'admin' && bRole == 'admin') return 1;
                return aName.compareTo(bName);
              });

              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: teachers.length,
                itemBuilder: (context, index) {
                  final t = teachers[index];
                  final role = t['role'].toString().toUpperCase();
                  final isAdmin = role == 'ADMIN';
                  
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          const Color(0xFF1C1311),
                          const Color(0xFF160D0B),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: primaryColor.withValues(alpha: 0.05)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 8,
                          offset: const Offset(0, 4),
                        )
                      ],
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      leading: Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: (isAdmin ? primaryColor : Colors.blue).withValues(alpha: 0.2), width: 1.5),
                        ),
                        child: CircleAvatar(
                          radius: 24,
                          backgroundColor: (isAdmin ? primaryColor : Colors.blue).withValues(alpha: 0.1),
                          backgroundImage: t['avatar_url'] != null 
                            ? NetworkImage(t['avatar_url']) 
                            : null,
                          child: t['avatar_url'] == null 
                            ? Icon(
                                isAdmin ? Icons.admin_panel_settings_rounded : Icons.person_rounded,
                                color: isAdmin ? primaryColor : Colors.blue,
                              )
                            : null,
                        ),
                      ),
                      title: Text(
                        t['full_name'] ?? 'Staff Member',
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.bold, 
                          fontSize: 16,
                          color: Colors.white.withValues(alpha: 0.95),
                        ),
                      ),
                      subtitle: Row(
                        children: [
                          Text(
                            role,
                            style: GoogleFonts.outfit(
                              color: isAdmin ? primaryColor : Colors.white60,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 1,
                            ),
                          ),
                          if (t['department'] != null) ...[
                            const SizedBox(width: 8),
                            Text(
                              '•',
                              style: TextStyle(color: Colors.white24, fontSize: 10),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              t['department'].toString().toUpperCase(),
                              style: GoogleFonts.outfit(
                                color: Colors.white38,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          if (!isAdmin && t['employee_id'] != null) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: primaryColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(color: primaryColor.withValues(alpha: 0.15)),
                              ),
                              child: Text(
                                t['employee_id'],
                                style: GoogleFonts.outfit(
                                  color: primaryColor.withValues(alpha: 0.9),
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      trailing: Icon(Icons.chevron_right_rounded, color: Colors.white.withValues(alpha: 0.2)),
                      onTap: () => _showEditTeacherDialog(t),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );

    return Stack(
      children: [
        content,
        Positioned(
          right: 20,
          bottom: 20,
          child: FloatingActionButton.extended(
            onPressed: _showAddTeacherDialog,
            backgroundColor: primaryColor,
            icon: const Icon(Icons.person_add_rounded, color: Colors.white),
            label: Text('Official Onboarding', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ),
      ],
    );
  }

  void _showAddTeacherDialog() {
    final primaryColor = Theme.of(context).colorScheme.primary;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('New Staff Onboarding', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Full Name',
                prefixIcon: Icon(Icons.person_outline_rounded, color: primaryColor),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _emailController,
              decoration: InputDecoration(
                labelText: 'Institutional Email',
                prefixIcon: Icon(Icons.email_outlined, color: primaryColor),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _phoneController,
              decoration: InputDecoration(
                labelText: 'WhatsApp Number (+91...)',
                prefixIcon: Icon(Icons.phone_android_rounded, color: primaryColor),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            const Card(
              color: Colors.blueGrey,
              child: Padding(
                padding: EdgeInsets.all(8.0),
                child: Text('Note: Employee ID will be automatically assigned sequentially (SN100, SN101...).', 
                  style: TextStyle(color: Colors.white, fontSize: 11)),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _selectedRole,
              items: AccessControlService().getAllowedRoles().map((r) => DropdownMenuItem(value: r, child: Text(r.toUpperCase(), style: GoogleFonts.outfit(fontSize: 14)))).toList(),
              onChanged: (v) => setState(() => _selectedRole = v!),
              decoration: InputDecoration(
                labelText: 'Assigned Role',
                prefixIcon: Icon(Icons.work_outline_rounded, color: primaryColor),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey))),
          ElevatedButton(
            onPressed: () {
              final name  = _nameController.text.trim();
              final email = _emailController.text.trim();
              final role  = _selectedRole;
              
              ref.read(viewArgumentsProvider.notifier).setArguments('staffRegistration', {
                'initialName': name.isNotEmpty ? name : null,
                'initialEmail': email.isNotEmpty ? email : null,
                'initialRole': role.isNotEmpty ? role : null,
              });
              
              Navigator.pop(context);
              ref.read(appNavigationProvider.notifier).navigateTo(ViewId.staffRegistration);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('Register Staff', style: GoogleFonts.outfit(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  void _showEditTeacherDialog(Map<String, dynamic> teacher) {
    final nameController = TextEditingController(text: teacher['full_name'] ?? '');
    final phoneController = TextEditingController(text: teacher['phone'] ?? '');
    final empIdController = TextEditingController(text: teacher['employee_id'] ?? '');
    final salaryController = TextEditingController(text: (teacher['basic_salary'] ?? 0).toString());
    String selectedRole = teacher['role']?.toString() ?? 'teacher';
    String selectedGender = teacher['gender']?.toString() ?? 'not_set';
    String salaryType = teacher['salary_type']?.toString() ?? 'fixed';
    String? weekdayShiftId = teacher['weekday_shift_id'] ?? teacher['assigned_shift_id'];
    String? saturdayShiftId = teacher['saturday_shift_id'];
    String? holidayWorkingShiftId = teacher['holiday_working_shift_id'];
    String? shiftEffectiveFrom = teacher['shift_effective_from'];
    String selectedDepartment = teacher['department']?.toString() ?? 'Academic';
    DateTime? joiningDate = teacher['date_of_joining'] != null ? DateTime.parse(teacher['date_of_joining']) : null;
    String? currentAvatarUrl = teacher['avatar_url'];
    File? newImageFile;
    bool isUpdating = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Row(
            children: [
              Text('Edit Staff Profile', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
              const Spacer(),
              if (selectedRole != 'admin')
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                  onPressed: isUpdating ? null : () => _confirmDeleteTeacher(teacher['id']),
                ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () async {
                    if (!kIsWeb && Platform.isWindows) {
                      final result = await FilePicker.platform.pickFiles(
                        type: FileType.image,
                        allowMultiple: false,
                      );
                      if (result != null && result.files.single.path != null) {
                        setDialogState(() => newImageFile = File(result.files.single.path!));
                      }
                    } else {
                      final picker = ImagePicker();
                      final image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
                      if (image != null) {
                        setDialogState(() => newImageFile = File(image.path));
                      }
                    }
                  },
                  child: CircleAvatar(
                    radius: 40,
                    backgroundColor: Colors.grey.shade100,
                    backgroundImage: newImageFile != null 
                        ? FileImage(newImageFile!) as ImageProvider
                        : (currentAvatarUrl != null ? NetworkImage(currentAvatarUrl) : null),
                    child: (newImageFile == null && currentAvatarUrl == null)
                        ? Icon(Icons.add_a_photo_outlined, color: Theme.of(context).colorScheme.primary)
                        : null,
                  ),
                ),
                const SizedBox(height: 24),
                TextField(
                  controller: nameController,
                  decoration: InputDecoration(
                    labelText: 'Full Name',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),
                if (selectedRole != 'admin') ...[
                  TextField(
                    controller: phoneController,
                    decoration: InputDecoration(
                      labelText: 'WhatsApp Number',
                      prefixIcon: const Icon(Icons.phone_android_rounded, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: empIdController,
                    decoration: InputDecoration(
                      labelText: 'Employee ID',
                      hintText: 'e.g. SN101',
                      prefixIcon: const Icon(Icons.badge_outlined, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: salaryController,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: 'Basic Salary (Monthly)',
                      prefixIcon: const Icon(Icons.currency_rupee_rounded, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                DropdownButtonFormField<String>(
                  initialValue: ['admin', 'teacher', 'accountant'].contains(selectedRole.toLowerCase()) 
                      ? selectedRole.toLowerCase() 
                      : 'teacher',
                  items: (selectedRole == 'admin' ? ['admin', ...AccessControlService().getAllowedRoles()] : AccessControlService().getAllowedRoles()).map((r) => DropdownMenuItem(value: r, child: Text(r.toUpperCase(), style: GoogleFonts.outfit(fontSize: 14)))).toList(),
                  onChanged: selectedRole == 'admin' ? null : (v) => setDialogState(() => selectedRole = v!),
                  decoration: InputDecoration(
                    labelText: 'Role',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),
                _buildDropdown('Gender', selectedGender, ['not_set', 'male', 'female', 'other'], (v) => setDialogState(() => selectedGender = v!)),
                const SizedBox(height: 16),
                _buildDropdown('Department', selectedDepartment, ['Academic', 'Administrative', 'Accounts', 'IT & Support', 'Security & Maintenance', 'Sports & PE'], (v) => setDialogState(() => selectedDepartment = v!)),
                const SizedBox(height: 16),
                if (selectedRole != 'admin') ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: salaryType,
                    items: ['fixed', 'per_day', 'per_hour'].map((r) => DropdownMenuItem(value: r, child: Text(r.replaceAll('_', ' ').toUpperCase()))).toList(),
                    onChanged: (v) => setDialogState(() => salaryType = v!),
                      decoration: InputDecoration(
                        labelText: 'Salary Type',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 16),
                    StreamBuilder<List<Map<String, dynamic>>>(
                      stream: Supabase.instance.client.from('shifts').stream(primaryKey: ['id']),
                      builder: (context, snapshot) {
                        final shifts = snapshot.data ?? [];
                        
                        return Column(
                          children: [
                            DropdownButtonFormField<String>(
                              initialValue: (weekdayShiftId != null && shifts.any((s) => s['id'] == weekdayShiftId)) ? weekdayShiftId : null,
                              items: [
                                const DropdownMenuItem(value: null, child: Text('No Weekday Shift')),
                                ...shifts.map((s) => DropdownMenuItem(value: s['id'], child: Text(s['name'])))
                              ],
                              onChanged: (v) => setDialogState(() => weekdayShiftId = v),
                              decoration: InputDecoration(
                                labelText: 'Weekday Shift (Mon-Fri)',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<String>(
                              initialValue: (saturdayShiftId != null && shifts.any((s) => s['id'] == saturdayShiftId)) ? saturdayShiftId : null,
                              items: [
                                const DropdownMenuItem(value: null, child: Text('Fallback to Weekday')),
                                ...shifts.map((s) => DropdownMenuItem(value: s['id'], child: Text(s['name'])))
                              ],
                              onChanged: (v) => setDialogState(() => saturdayShiftId = v),
                              decoration: InputDecoration(
                                labelText: 'Saturday Shift',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                helperText: 'If not set, Weekday shift timing applies.',
                                helperStyle: GoogleFonts.outfit(fontSize: 10),
                              ),
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<String>(
                              initialValue: (holidayWorkingShiftId != null && shifts.any((s) => s['id'] == holidayWorkingShiftId)) ? holidayWorkingShiftId : null,
                              items: [
                                const DropdownMenuItem(value: null, child: Text('Fallback to Weekday')),
                                ...shifts.map((s) => DropdownMenuItem(value: s['id'], child: Text(s['name'])))
                              ],
                              onChanged: (v) => setDialogState(() => holidayWorkingShiftId = v),
                              decoration: InputDecoration(
                                labelText: 'Holiday Working Shift',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                helperText: 'Applied when Holidays/Sundays are marked Working.',
                                helperStyle: GoogleFonts.outfit(fontSize: 10),
                              ),
                            ),
                            const SizedBox(height: 16),
                            ListTile(
                              title: Text('Shift Effective From', style: GoogleFonts.outfit(fontSize: 14)),
                              subtitle: Text(shiftEffectiveFrom ?? 'Select Date', style: GoogleFonts.outfit(fontSize: 12)),
                              trailing: const Icon(Icons.calendar_today_rounded, size: 18),
                              dense: true,
                              shape: RoundedRectangleBorder(
                                side: BorderSide(color: Colors.grey.shade300),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: shiftEffectiveFrom != null ? DateTime.parse(shiftEffectiveFrom!) : DateTime.now(),
                                  firstDate: DateTime(2024),
                                  lastDate: DateTime(2030),
                                );
                                if (picked != null) {
                                  setDialogState(() => shiftEffectiveFrom = picked.toIso8601String().split('T')[0]);
                                }
                              },
                            ),
                            const SizedBox(height: 16),
                            _buildDialogJoiningDateTile(setDialogState, joiningDate, (newDate) => joiningDate = newDate),
                          ],
                        );
                      }
                    ),
                ],
                  if (selectedRole != 'admin') ...[
                    const SizedBox(height: 24),
                    const Divider(),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: () {
                          ref.read(viewArgumentsProvider.notifier).setArguments('adminAttendanceEditor', {
                            'userId': teacher['id'],
                            'userName': teacher['full_name'] ?? 'Staff Member',
                          });
                          Navigator.pop(context); // Close edit dialog
                          ref.read(appNavigationProvider.notifier).navigateTo(ViewId.adminAttendanceEditor);
                        },
                        icon: const Icon(Icons.edit_calendar_rounded, size: 18),
                        label: const Text('CORRECT ATTENDANCE RECORD'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.primary,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          actions: [
            TextButton(
              onPressed: isUpdating ? null : () => Navigator.pop(context),
              child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: isUpdating ? null : () async {
                setDialogState(() => isUpdating = true);
                try {
                  final supabase = Supabase.instance.client;
                  String? avatarUrl = currentAvatarUrl;

                  if (newImageFile != null) {
                    final fileExt = newImageFile!.path.split('.').last;
                    final fileName = '${teacher['id']}.$fileExt';
                    final filePath = 'avatars/$fileName';
                    
                    await supabase.storage.from('profiles').upload(
                      filePath,
                      newImageFile!,
                      fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
                    );
                    
                    avatarUrl = supabase.storage.from('profiles').getPublicUrl(filePath);
                  }

                  await supabase.from('profiles').update({
                    'full_name': nameController.text.trim(),
                    'phone': phoneController.text.trim(),
                    'role': selectedRole,
                    'gender': selectedGender,
                    'salary_type': salaryType,
                    'avatar_url': avatarUrl,
                    'weekday_shift_id': weekdayShiftId,
                    'saturday_shift_id': saturdayShiftId,
                    'holiday_working_shift_id': holidayWorkingShiftId,
                    'shift_effective_from': shiftEffectiveFrom,
                    'date_of_joining': joiningDate?.toIso8601String().split('T')[0],
                    'employee_id': selectedRole == 'admin' ? null : empIdController.text.trim(),
                    'basic_salary': double.tryParse(salaryController.text.trim()) ?? 0,
                    'department': selectedDepartment,
                  }).eq('id', teacher['id']);

                  // Rule 6: Audit Log
                  await AuditLogRepository().logAction(
                    actionType: 'UPDATE',
                    moduleName: 'STAFF_MANAGEMENT',
                    recordId: teacher['id'],
                    oldValue: {
                      'full_name': teacher['full_name'],
                      'role': teacher['role'],
                      'salary_type': teacher['salary_type'],
                    },
                    newValue: {
                      'full_name': nameController.text.trim(),
                      'role': selectedRole,
                      'salary_type': salaryType,
                      'weekday_shift_id': weekdayShiftId,
                      'saturday_shift_id': saturdayShiftId,
                      'holiday_working_shift_id': holidayWorkingShiftId,
                      'shift_effective_from': shiftEffectiveFrom,
                    },
                    reason: 'Admin updated staff profile for Rule 6 compliance.',
                  );

                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Profile updated successfully'), backgroundColor: Colors.green),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    String errorMessage = e.toString();
                    if (errorMessage.contains('Bucket not found')) {
                      errorMessage = 'Bucket "profiles" not found. Please create a bucket named "profiles" in your Supabase Storage dashboard and set it to Public.';
                    }
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Update failed: $errorMessage'), backgroundColor: Colors.red, duration: const Duration(seconds: 5)),
                    );
                  }
                } finally {
                  setDialogState(() => isUpdating = false);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: isUpdating 
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text('Save Changes', style: GoogleFonts.outfit(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmDeleteTeacher(String profileId) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Remove Staff Member?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Text('This will remove the teacher\'s profile from the directory. Note: Their login credentials will remain active unless deactivated from Supabase Auth.', style: GoogleFonts.outfit(fontSize: 13)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Keep', style: GoogleFonts.outfit(color: Colors.grey))),
          ElevatedButton(
            onPressed: () async {
              try {
                await Supabase.instance.client.from('profiles').delete().eq('id', profileId);
                
                // Rule 6: Audit Log
                await AuditLogRepository().logAction(
                  actionType: 'DELETE',
                  moduleName: 'STAFF_MANAGEMENT',
                  recordId: profileId,
                  reason: 'Admin removed staff member from directory.',
                );

                if (mounted) {
                  Navigator.pop(context); // Close confirm
                  Navigator.pop(context); // Close edit dialog
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Staff member removed successfully'), backgroundColor: Colors.orange));
                }
              } catch (e) {
                if (mounted) {
                   ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error removing: $e'), backgroundColor: Colors.red));
                }
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            child: Text('Delete Permanent', style: GoogleFonts.outfit(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogJoiningDateTile(StateSetter setDialogState, DateTime? joiningDate, Function(DateTime) onUpdate) {
    final bool isEligible = joiningDate == null || 
        DateTime.now().difference(joiningDate).inDays >= 365;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          title: Text('Date of Joining', style: GoogleFonts.outfit(fontSize: 14)),
          subtitle: Text(joiningDate != null ? DateFormat('yyyy-MM-dd').format(joiningDate) : 'Select Date', style: GoogleFonts.outfit(fontSize: 12)),
          trailing: const Icon(Icons.calendar_month_rounded, size: 18),
          dense: true,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
          ),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: joiningDate ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime.now(),
            );
            if (picked != null) {
              setDialogState(() => onUpdate(picked));
            }
          },
        ),
        if (joiningDate != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: isEligible ? Colors.green.withValues(alpha: 0.1) : Colors.orange.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: isEligible ? Colors.green.withValues(alpha: 0.3) : Colors.orange.withValues(alpha: 0.3)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isEligible ? Icons.check_circle_rounded : Icons.info_rounded,
                  size: 14,
                  color: isEligible ? Colors.green : Colors.orange,
                ),
                const SizedBox(width: 8),
                Text(
                  isEligible ? 'Paid Holiday Eligible' : 'Holiday Pay Restriction Active (< 1 Year)',
                  style: GoogleFonts.outfit(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isEligible ? Colors.green : Colors.orange,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildDropdown(String label, String value, List<String> items, Function(String?) onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      items: items.map((r) => DropdownMenuItem(value: r, child: Text(r.toUpperCase(), style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.bold)))).toList(),
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
      ),
    );
  }
}
