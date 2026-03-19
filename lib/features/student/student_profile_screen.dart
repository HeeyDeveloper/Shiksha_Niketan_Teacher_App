import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../core/utils/stream_resilience.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../data/repositories/audit_log_repository.dart';
import '../../data/services/access_control_service.dart';
import 'fee_payment_history_screen.dart';

class StudentProfileScreen extends ConsumerStatefulWidget {
  final String studentId;
  final String studentName;

  const StudentProfileScreen({
    super.key,
    required this.studentId,
    required this.studentName,
  });

  @override
  ConsumerState<StudentProfileScreen> createState() => _StudentProfileScreenState();
}

class _StudentProfileScreenState extends ConsumerState<StudentProfileScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();

  bool get _canEditStudents => _access.currentUserCanEdit('Students');
  bool get _canDeleteStudents => _access.currentUserCanDelete('Students');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        // Integrated Custom AppBar Replacement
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
              Expanded(
                child: Text(
                  widget.studentName, 
                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (_canEditStudents)
                IconButton(
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => _showEditProfileDialog(),
                  tooltip: 'Edit Profile',
                ),
              if (_canDeleteStudents)
                IconButton(
                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                  onPressed: () => _confirmDelete(),
                  tooltip: 'Delete Student',
                ),
            ],
          ),
        ),
        // TabBar integrated into the Column
        Container(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14),
            unselectedLabelStyle: GoogleFonts.outfit(fontWeight: FontWeight.normal, fontSize: 14),
            labelColor: primaryColor,
            unselectedLabelColor: Colors.white38,
            indicatorColor: primaryColor,
            indicatorWeight: 3,
            tabs: const [
              Tab(text: 'Overview', icon: Icon(Icons.person_outline_rounded, size: 20)),
              Tab(text: 'Parent Info', icon: Icon(Icons.family_restroom_rounded, size: 20)),
              Tab(text: 'Academic', icon: Icon(Icons.school_outlined, size: 20)),
              Tab(text: 'Billing & Ledger', icon: Icon(Icons.account_balance_wallet_outlined, size: 20)),
            ],
          ),
        ),
        Expanded(
          child: FutureBuilder<Map<String, dynamic>>(
            future: _fetchFullStudentData(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError || !snapshot.hasData) {
                return Center(child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 48),
                    const SizedBox(height: 16),
                    Text('Error loading profile: ${snapshot.error}', style: GoogleFonts.outfit(color: Colors.white70)),
                  ],
                ));
              }

              final data = snapshot.data!;
              final student = data['student'] as Map<String, dynamic>;
              final parent = data['parent'] as Map<String, dynamic>?;
              final List<dynamic> academicRecords = data['academic'] as List<dynamic>;

              return TabBarView(
                controller: _tabController,
                children: [
                  _buildOverviewTab(student, primaryColor),
                  _buildParentTab(parent, primaryColor),
                  _buildAcademicTab(academicRecords, primaryColor),
                  FeePaymentHistoryScreen(
                    studentId: widget.studentId,
                    studentName: widget.studentName,
                    showAppBar: false,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Future<Map<String, dynamic>> _fetchFullStudentData() async {
    return StreamResilience.resilientAsync(() async {
      final studentRes = await _supabase
          .from('students')
          .select('id, full_name, admission_no, father_name, mother_name, contact_no, parent_id, dob, gender, address, is_transport_applicable, transport_location_id, transport_fee_override')
          .eq('id', widget.studentId)
          .single();
      
      Map<String, dynamic>? parentRes;
      if (studentRes['parent_id'] != null) {
        parentRes = await _supabase
            .from('parents')
            .select('id, parent_name, father_name, mother_name, phone_number, email')
            .eq('id', studentRes['parent_id'])
            .maybeSingle();
      }

      final academicRes = await _supabase
          .from('student_academic_records')
          .select('id, class_name, section, academic_years(year_name)')
          .eq('student_id', widget.studentId)
          .order('created_at', ascending: false);

      return {
        'student': studentRes,
        'parent': parentRes,
        'academic': academicRes,
      };
    }, debugLabel: 'StudentProfileFetch');
  }

  Widget _buildOverviewTab(Map<String, dynamic> student, Color primaryColor) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoSection('Personal Details', [
            _infoTile(Icons.badge_outlined, 'Admission No', student['admission_no'] ?? 'N/A'),
            _infoTile(Icons.calendar_today_outlined, 'Date of Birth', student['dob'] ?? 'Not specified'),
            _infoTile(Icons.person_outline, 'Gender', student['gender'] ?? 'Not specified'),
            _infoTile(Icons.home_outlined, 'Address', student['address'] ?? 'No address provided'),
          ], primaryColor),
          const SizedBox(height: 24),
          _buildInfoSection('Transport Status', [
            _infoTile(
              Icons.directions_bus_outlined, 
              'School Transport', 
              (student['is_transport_applicable'] ?? false) ? 'Active' : 'Inactive',
              trailing: (student['is_transport_applicable'] ?? false) 
                  ? Text('₹${student['transport_fee_override'] ?? "Standard"}', style: GoogleFonts.outfit(color: primaryColor, fontWeight: FontWeight.bold))
                  : null
            ),
          ], primaryColor),
        ],
      ),
    );
  }

  Widget _buildParentTab(Map<String, dynamic>? parent, Color primaryColor) {
    if (parent == null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.family_restroom_rounded, size: 64, color: Colors.white10),
            const SizedBox(height: 16),
            Text('No parent linked to this student', style: GoogleFonts.outfit(color: Colors.white38)),
          ],
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildInfoSection('Primary Contact', [
            _infoTile(Icons.person_rounded, 'Father\'s Name', parent['father_name'] ?? parent['parent_name'] ?? 'N/A'),
            _infoTile(Icons.person_rounded, 'Mother\'s Name', parent['mother_name'] ?? 'N/A'),
            _infoTile(Icons.phone_android_rounded, 'Phone Number', parent['phone_number'] ?? 'N/A'),
            _infoTile(Icons.email_outlined, 'Email Address', parent['email'] ?? 'N/A'),
          ], primaryColor),
          const SizedBox(height: 32),
          ElevatedButton.icon(
            onPressed: () {
              ref.read(appNavigationProvider.notifier).navigateTo(
                ViewId.staffIntel, // Navigating to Staff/Parent Master as a proxy for Parent Profile
                arguments: {'initialSearchQuery': parent['phone_number']?.toString()},
              );
            },
            icon: const Icon(Icons.manage_accounts_rounded),
            label: const Text('View Linked Parent Profile'),
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor.withValues(alpha: 0.1),
              foregroundColor: primaryColor,
              minimumSize: const Size(double.infinity, 56),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAcademicTab(List<dynamic> records, Color primaryColor) {
    if (records.isEmpty) return const Center(child: Text('No academic records found.'));
    
    return ListView.builder(
      padding: const EdgeInsets.all(24),
      itemCount: records.length,
      itemBuilder: (context, index) {
        final rec = records[index];
        final isCurrent = index == 0;
        return Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: isCurrent ? primaryColor.withValues(alpha: 0.05) : const Color(0xFF160D0B),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: isCurrent ? primaryColor.withValues(alpha: 0.2) : Colors.white.withValues(alpha: 0.05)),
          ),
          child: Row(
            children: [
              const Icon(Icons.school, size: 18, color: Colors.white24),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Session ${rec['academic_years']?['year_name'] ?? 'N/A'}',
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: isCurrent ? primaryColor : Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text('Class: ${rec['class_name']} | Section: ${rec['section'] ?? 'A'}', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 13)),
                  ],
                ),
              ),
              if (isCurrent)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: primaryColor.withValues(alpha: 0.2), borderRadius: BorderRadius.circular(20)),
                  child: Text('CURRENT', style: GoogleFonts.outfit(color: primaryColor, fontSize: 10, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoSection(String title, List<Widget> children, Color primaryColor) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold, color: primaryColor, letterSpacing: 1.2)),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF160D0B),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _infoTile(IconData icon, String label, String value, {Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.white38),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: GoogleFonts.outfit(color: Colors.white24, fontSize: 12)),
                Text(value, style: GoogleFonts.outfit(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Future<void> _showEditProfileDialog() async {
    if (!_canEditStudents) return;
    final studentRes = await _supabase
        .from('students')
        .select('full_name, father_name, mother_name, contact_no, transport_fee_override, dob, address, is_transport_applicable, gender, transport_location_id, parent_id')
        .eq('id', widget.studentId)
        .single();
    
    final nameController = TextEditingController(text: studentRes['full_name']);
    final fatherController = TextEditingController(text: studentRes['father_name']);
    final motherController = TextEditingController(text: studentRes['mother_name']);
    final phoneController = TextEditingController(text: studentRes['contact_no']);
    final transportOverrideController = TextEditingController(text: studentRes['transport_fee_override']?.toString() ?? '');
    final dobController = TextEditingController(text: studentRes['dob'] ?? '');
    final addressController = TextEditingController(text: studentRes['address'] ?? '');
    
    List<Map<String, dynamic>> transportLocations = [];
    final locationsRes = await _supabase.from('transport_locations').select('id, location_name').neq('status', 'inactive');
    transportLocations = List<Map<String, dynamic>>.from(locationsRes as List);

    bool isTransportApplicable = studentRes['is_transport_applicable'] ?? false;
    String? selectedGender = studentRes['gender'];
    String? selectedTransportId = studentRes['transport_location_id']?.toString();
    
    if (selectedTransportId != null && !transportLocations.any((l) => l['id'].toString() == selectedTransportId)) {
      selectedTransportId = null;
    }

    if (!mounted) return;
    unawaited(showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Edit Profile', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Full Name', prefixIcon: Icon(Icons.person_outline))),
              const SizedBox(height: 12),
              TextField(controller: fatherController, decoration: const InputDecoration(labelText: 'Father\'s Name', prefixIcon: Icon(Icons.family_restroom_outlined))),
              const SizedBox(height: 12),
              TextField(controller: motherController, decoration: const InputDecoration(labelText: 'Mother\'s Name', prefixIcon: Icon(Icons.family_restroom_outlined))),
              const SizedBox(height: 12),
              TextField(controller: phoneController, decoration: const InputDecoration(labelText: 'WhatsApp #', prefixIcon: Icon(Icons.phone_android_rounded))),
              const SizedBox(height: 12),
              
              StatefulBuilder(builder: (context, setDialogState) => Column(
                children: [
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateTime.tryParse(dobController.text) ?? DateTime.now().subtract(const Duration(days: 365 * 4)),
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now(),
                      );
                      if (picked != null) {
                        setDialogState(() => dobController.text = DateFormat('yyyy-MM-dd').format(picked));
                      }
                    },
                    child: IgnorePointer(
                      child: TextField(controller: dobController, decoration: const InputDecoration(labelText: 'Date of Birth', prefixIcon: Icon(Icons.calendar_today_outlined))),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: ['Male', 'Female', 'Other'].contains(selectedGender) ? selectedGender : null,
                    items: ['Male', 'Female', 'Other'].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                    onChanged: (v) => setDialogState(() => selectedGender = v),
                    decoration: const InputDecoration(labelText: 'Gender', prefixIcon: Icon(Icons.person_outline)),
                  ),
                  const SizedBox(height: 12),
                  TextField(controller: addressController, decoration: const InputDecoration(labelText: 'Address', prefixIcon: Icon(Icons.home_outlined))),
                  
                  const SizedBox(height: 24),
                  const Divider(),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(Icons.directions_bus_outlined, size: 20, color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 12),
                      Text('Transportation', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                      const Spacer(),
                      Switch(
                        value: isTransportApplicable,
                        onChanged: (v) => setDialogState(() => isTransportApplicable = v),
                      ),
                    ],
                  ),
                  if (isTransportApplicable) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedTransportId,
                      items: transportLocations.map((l) => DropdownMenuItem(value: l['id'].toString(), child: Text(l['location_name']))).toList(),
                      onChanged: (v) => setDialogState(() => selectedTransportId = v),
                      decoration: const InputDecoration(labelText: 'Service Area'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: transportOverrideController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Override Fee (Optional)', hintText: 'Standard Fee used if empty'),
                    ),
                  ],
                ],
              )),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: () async {
              try {
                final parentId = studentRes['parent_id'];
                
                // 1. Update Student Table
                  final studentUpdates = {
                    'full_name': nameController.text,
                    'father_name': fatherController.text,
                    'mother_name': motherController.text,
                    'contact_no': phoneController.text,
                    'dob': dobController.text.isEmpty ? null : dobController.text,
                    'gender': selectedGender,
                    'address': addressController.text.isEmpty ? null : addressController.text,
                    'is_transport_applicable': isTransportApplicable,
                    'transport_location_id': selectedTransportId,
                    'transport_fee_override': transportOverrideController.text.isEmpty ? null : double.tryParse(transportOverrideController.text),
                  };
                  await _supabase.from('students').update(studentUpdates).eq('id', widget.studentId);
                  
                  // Log the update
                  await AuditLogRepository().logAction(
                    actionType: 'UPDATE_STUDENT',
                    moduleName: 'STUDENT_PROFILE',
                    recordId: widget.studentId,
                    oldValue: studentRes,
                    newValue: studentUpdates,
                    reason: 'Admin updated student profile details',
                  );
                
                // 2. Update Parent Table if linked
                if (parentId != null) {
                  await _supabase.from('parents').update({
                    'father_name': fatherController.text,
                    'mother_name': motherController.text,
                    'phone_number': phoneController.text,
                  }).eq('id', parentId);
                }
                
                if (context.mounted) {
                  Navigator.pop(context);
                  setState(() {}); // Refresh the view
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile updated successfully!')));
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Update failed: $e')));
                }
              }
            },
            child: const Text('Save Changes'),
          ),
        ],
      ),
    ));
  }

  void _confirmDelete() {
    if (!_canDeleteStudents) return;
    unawaited(showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E110C),
        title: Text('Delete Student', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold)),
        content: Text(
          'Are you sure you want to permanently delete ${widget.studentName} from the database? This action cannot be undone and will delete all related records.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              try {
                // 1. Get the parent_id for cleanup
                final studentData = await _supabase
                    .from('students')
                    .select('parent_id')
                    .eq('id', widget.studentId)
                    .maybeSingle();
                final String? parentId = studentData?['parent_id'];

                // 2. Delete dependent records first to handle potential FK constraints
                await _supabase.from('student_academic_records').delete().eq('student_id', widget.studentId);
                await _supabase.from('fee_invoices').delete().eq('student_id', widget.studentId);
                await _supabase.from('fee_payments').delete().eq('student_id', widget.studentId);
                await _supabase.from('student_material_allocations').delete().eq('student_id', widget.studentId);
                
                // 3. Finally delete the student
                await _supabase.from('students').delete().eq('id', widget.studentId);

                // Log the deletion
                await AuditLogRepository().logAction(
                  actionType: 'DELETE_STUDENT',
                  moduleName: 'STUDENT_PROFILE',
                  recordId: widget.studentId,
                  oldValue: studentData,
                  reason: 'Admin deleted student record',
                );
                
                // 4. Cleanup Parent if no other children exist
                if (parentId != null) {
                  final otherKids = await _supabase
                      .from('students')
                      .select('id')
                      .eq('parent_id', parentId)
                      .limit(1)
                      .maybeSingle();

                  if (otherKids == null) {
                    await _supabase.from('parents').delete().eq('id', parentId);
                  }
                }
                
                if (context.mounted) {
                  Navigator.pop(context); // Close dialog
                  ref.read(appNavigationProvider.notifier).goBack(); // Go back to student list
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('${widget.studentName} and all related records deleted.'), backgroundColor: Colors.red),
                  );
                }
              } catch (e) {
                debugPrint('Error deleting student: $e');
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Delete failed: $e'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            child: const Text('Delete Student', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    ));
  }
}
