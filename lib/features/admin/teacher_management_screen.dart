import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import '../../data/repositories/audit_log_repository.dart';
import './admin_attendance_editor_screen.dart';

class TeacherManagementScreen extends ConsumerStatefulWidget {
  const TeacherManagementScreen({super.key});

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

  Future<void> _createTeacher() async {
    final supabase = Supabase.instance.client;
    try {
      // Fetch next Employee ID
      final profiles = await supabase.from('profiles').select('employee_id');
      int nextNum = 100;
      if (profiles.isNotEmpty) {
        final nums = profiles
            .map((p) => (p['employee_id'] as String?)?.replaceAll('SN', ''))
            .where((s) => s != null && int.tryParse(s) != null)
            .map((s) => int.parse(s!))
            .toList();
        if (nums.isNotEmpty) {
          nextNum = nums.reduce((a, b) => a > b ? a : b) + 1;
        }
      }
      final employeeId = 'SN$nextNum';

      // We still use registration logic as defined in rule 6 (likely through StaffRegistrationScreen)
      // but for this direct portal creation, we show a note or implement a light version.
      // This button currently shows a snackbar by default in the codebase, let's keep that but update the logic if it were functional.
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Auto-calculating next ID: $employeeId. Please use HR Gateway for full account initialization.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      debugPrint('Error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Staff Directory', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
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
              decoration: InputDecoration(
                hintText: 'Search by name, role, or ID...',
                prefixIcon: const Icon(Icons.search_rounded),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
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
                  final shiftId = (t['assigned_shift_id'] ?? '').toString().toLowerCase();
                  return name.contains(_searchQuery) || role.contains(_searchQuery) || empId.contains(_searchQuery) || shiftId.contains(_searchQuery);
                }).toList();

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
                          radius: 24,
                          backgroundColor: (isAdmin ? primaryColor : Colors.blue).withOpacity(0.1),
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
                        title: Text(
                          t['full_name'] ?? 'Staff Member',
                          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        subtitle: Row(
                          children: [
                            Text(
                              role,
                              style: GoogleFonts.outfit(
                                color: isAdmin ? primaryColor : Colors.black38,
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1,
                              ),
                            ),
                            if (t['employee_id'] != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: primaryColor.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  t['employee_id'],
                                  style: GoogleFonts.outfit(
                                    color: primaryColor,
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        trailing: Icon(Icons.chevron_right_rounded, color: Colors.grey.shade300),
                        onTap: () => _showEditTeacherDialog(t),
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
        onPressed: _showAddTeacherDialog,
        backgroundColor: primaryColor,
        icon: const Icon(Icons.person_add_rounded, color: Colors.white),
        label: Text('Official Onboarding', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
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
              value: _selectedRole,
              items: ['admin', 'teacher', 'accountant'].map((r) => DropdownMenuItem(value: r, child: Text(r.toUpperCase(), style: GoogleFonts.outfit(fontSize: 14)))).toList(),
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
              Navigator.pop(context);
              _createTeacher();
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
    String selectedRole = teacher['role']?.toString() ?? 'teacher';
    String salaryType = teacher['salary_type']?.toString() ?? 'fixed';
    String? selectedShiftId = teacher['assigned_shift_id'];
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
                    final picker = ImagePicker();
                    final image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
                    if (image != null) {
                      setDialogState(() => newImageFile = File(image.path));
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
                ],
                DropdownButtonFormField<String>(
                  value: ['admin', 'teacher', 'accountant'].contains(selectedRole.toLowerCase()) 
                      ? selectedRole.toLowerCase() 
                      : 'teacher',
                  items: ['admin', 'teacher', 'accountant'].map((r) => DropdownMenuItem(value: r, child: Text(r.toUpperCase()))).toList(),
                  onChanged: (v) => setDialogState(() => selectedRole = v!),
                  decoration: InputDecoration(
                    labelText: 'Role',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
                const SizedBox(height: 16),
                if (selectedRole != 'admin') ...[
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: salaryType,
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
                        return DropdownButtonFormField<String>(
                          value: selectedShiftId,
                          items: [
                            const DropdownMenuItem(value: null, child: Text('No Specific Shift')),
                            ...shifts.map((s) => DropdownMenuItem(value: s['id'], child: Text(s['name'])))
                          ],
                          onChanged: (v) => setDialogState(() => selectedShiftId = v),
                          decoration: InputDecoration(
                            labelText: 'Assigned Shift',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        );
                      }
                    ),
                ],
                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => AdminAttendanceEditorScreen(
                              userId: teacher['id'],
                              userName: teacher['full_name'] ?? 'Staff Member',
                            ),
                          ),
                        );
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
                    'salary_type': salaryType,
                    'avatar_url': avatarUrl,
                    'assigned_shift_id': selectedShiftId,
                    'employee_id': empIdController.text.trim(),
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
}
