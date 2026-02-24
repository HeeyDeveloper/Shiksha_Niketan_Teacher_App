import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/school_constants.dart';
import 'fee_payment_history_screen.dart';

class StudentListScreen extends StatefulWidget {
  const StudentListScreen({super.key});

  @override
  State<StudentListScreen> createState() => _StudentListScreenState();
}

class _StudentListScreenState extends State<StudentListScreen> {
  final _supabase = Supabase.instance.client;
  String? _activeYearId;
  String? _activeYearName;

  @override
  void initState() {
    super.initState();
    _fetchActiveYear();
  }

  Future<void> _fetchActiveYear() async {
    try {
      final year = await _supabase.from('academic_years').select().eq('is_active', true).single();
      if (mounted) {
        setState(() {
          _activeYearId = year['id'].toString();
          _activeYearName = year['year_name'];
        });
      }
    } catch (_) {}
  }

  Future<void> _addStudent() async {
    final nameController = TextEditingController();
    final admissionController = TextEditingController();
    final fatherController = TextEditingController(); // This will be Parent Name
    final phoneController = TextEditingController(); // WhatsApp Number
    final emailController = TextEditingController();
    
    List<String> dynamicClasses = List.from(SchoolConstants.defaultClasses);
    try {
      final existingCharges = await _supabase.from('charges_panel').select('class_name');
      final uniqueClasses = existingCharges.map((e) => e['class_name'] as String).toSet();
      for (var c in uniqueClasses) {
        if (!dynamicClasses.contains(c)) dynamicClasses.add(c);
      }
    } catch (_) {}

    String selectedClass = dynamicClasses.first;
    String selectedSize = SchoolConstants.uniformSizes.first;
    final primaryColor = Theme.of(context).colorScheme.primary;

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('New Student Enrollment', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _buildDialogField(nameController, 'Full Name', Icons.person_outline),
              const SizedBox(height: 16),
              _buildDialogField(admissionController, 'Admission Number', Icons.badge_outlined),
              const SizedBox(height: 16),
              _buildDialogField(fatherController, 'Parent Name', Icons.family_restroom_outlined),
              const SizedBox(height: 16),
              _buildDialogField(phoneController, 'Parent WhatsApp #', Icons.phone_android_rounded, isPhone: true),
              const SizedBox(height: 16),
              _buildDialogField(emailController, 'Parent Email (Optional)', Icons.email_outlined),
              const SizedBox(height: 16),
              StatefulBuilder(
                builder: (context, setDialogState) => DropdownButtonFormField<String>(
                  value: selectedClass,
                  items: dynamicClasses.map((c) => DropdownMenuItem(value: c, child: Text(c, style: GoogleFonts.outfit()))).toList(),
                  onChanged: (v) => setDialogState(() => selectedClass = v!),
                  decoration: InputDecoration(
                    labelText: 'Class Assignment',
                    labelStyle: GoogleFonts.outfit(fontSize: 14),
                    prefixIcon: Icon(Icons.class_outlined, color: primaryColor),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),

            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              if (phoneController.text.isEmpty || nameController.text.isEmpty) return;
              try {
                final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
                
                // 1. Check for Duplicate Admission Number
                final existingStudent = await _supabase.from('students').select().eq('admission_no', admissionController.text).maybeSingle();
                if (existingStudent != null) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Admission Number "${admissionController.text}" is already registered!'), backgroundColor: Colors.orange),
                    );
                  }
                  return;
                }

                // 2. Handle Parent (Create or Fetch)
                final existingParent = await _supabase.from('parents').select().eq('phone_number', phoneController.text).maybeSingle();
                String parentId;
                
                if (existingParent != null) {
                  parentId = existingParent['id'];
                } else {
                  final newParent = await _supabase.from('parents').insert({
                    'parent_name': fatherController.text,
                    'phone_number': phoneController.text,
                    'email': emailController.text.isEmpty ? null : emailController.text,
                  }).select().single();
                  parentId = newParent['id'];
                }

                // 2. Insert Student
                final studentResponse = await _supabase.from('students').insert({
                  'full_name': nameController.text,
                  'admission_no': admissionController.text,
                  'father_name': fatherController.text, // Kept for legacy compatibility
                  'contact_no': phoneController.text,
                  'parent_id': parentId,
                  'current_balance': 0, // Initial balance
                }).select().single();

                await _supabase.from('student_academic_records').insert({
                  'student_id': studentResponse['id'],
                  'academic_year_id': activeYear['id'],
                  'class_name': selectedClass,
                  'section': 'A',
                });

                if (mounted) Navigator.pop(context);
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: ${e.toString()}')),
                  );
                }
              }
            },
            child: Text('Enroll Student', style: GoogleFonts.outfit(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogField(TextEditingController controller, String label, IconData icon, {bool isPhone = false}) {
    return TextField(
      controller: controller,
      keyboardType: isPhone ? TextInputType.phone : TextInputType.text,
      style: GoogleFonts.outfit(color: Colors.black),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.outfit(fontSize: 14),
        prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Student Directory', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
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
                const Icon(Icons.groups_rounded, color: Colors.white70),
                const SizedBox(width: 12),
                Text(
                  'Academic Year ${_activeYearName ?? "Loading..."}',
                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
          Expanded(
            child: _activeYearId == null 
              ? const Center(child: CircularProgressIndicator())
              : StreamBuilder(
                  stream: _supabase.from('student_academic_records').stream(primaryKey: ['id']).eq('academic_year_id', _activeYearId!),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                    final records = snapshot.data as List<Map<String, dynamic>>;
                    if (records.isEmpty) {
                      return Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.person_off_rounded, size: 64, color: Colors.white10),
                            const SizedBox(height: 16),
                            Text('No students in current session', style: GoogleFonts.outfit(color: Colors.white24)),
                            const SizedBox(height: 24),
                            ElevatedButton.icon(
                              onPressed: _addStudent,
                              icon: const Icon(Icons.add),
                              label: Text('Enroll Student', style: GoogleFonts.outfit()),
                            ),
                          ],
                        ),
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.all(20),
                      itemCount: records.length,
                      itemBuilder: (context, index) {
                        final rec = records[index];
                        return _StudentCard(rec: rec, primaryColor: primaryColor);
                      },
                    );
                  },
                ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addStudent,
        backgroundColor: primaryColor,
        icon: const Icon(Icons.add, color: Colors.white),
        label: Text('New Student', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }
}

class _StudentCard extends StatelessWidget {
  final Map<String, dynamic> rec;
  final Color primaryColor;

  const _StudentCard({required this.rec, required this.primaryColor});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: Supabase.instance.client.from('students').select().eq('id', rec['student_id']).single(),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        final s = snapshot.data!;
        
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF160D0B),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withOpacity(0.05)),
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            leading: CircleAvatar(
              radius: 24,
              backgroundColor: primaryColor.withOpacity(0.1),
              child: Text(
                s['full_name']?[0] ?? 'S',
                style: GoogleFonts.outfit(color: primaryColor, fontWeight: FontWeight.bold),
              ),
            ),
            title: Text(
              s['full_name'] ?? 'No Name',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
            ),
            subtitle: Text(
              'CL: ${rec['class_name']} | ADM: ${s['admission_no']}',
              style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: Icon(Icons.qr_code_2_rounded, color: primaryColor.withOpacity(0.6)),
                  onPressed: () => _showStudentID(context, s),
                ),
                Icon(Icons.chevron_right_rounded, color: Colors.white12),
              ],
            ),
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => FeePaymentHistoryScreen(
                    studentId: s['id'],
                    studentName: s['full_name'],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  void _showStudentID(BuildContext context, Map<String, dynamic> student) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1A1210),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Digital Identity Card', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: QrImageView(
                data: student['admission_no'] ?? '',
                version: QrVersions.auto,
                size: 200.0,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 24),
            Text(student['full_name'] ?? '', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold)),
            Text('ID NO: ${student['admission_no']}', style: GoogleFonts.outfit(color: Colors.black38, fontSize: 14)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Close', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }
}
