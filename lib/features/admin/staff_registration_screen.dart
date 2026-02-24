import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';

class StaffRegistrationScreen extends StatefulWidget {
  const StaffRegistrationScreen({super.key});

  @override
  State<StaffRegistrationScreen> createState() => _StaffRegistrationScreenState();
}

class _StaffRegistrationScreenState extends State<StaffRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  String _selectedRole = 'teacher';
  String _salaryType = 'fixed';
  String? _selectedShiftId;
  bool _isLoading = false;
  File? _imageFile;
  final ImagePicker _picker = ImagePicker();

  Future<void> _pickImage() async {
    final XFile? image = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
    if (image != null) {
      setState(() {
        _imageFile = File(image.path);
      });
    }
  }

  Future<void> _registerStaff() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    final supabase = Supabase.instance.client;
    
    try {
      final response = await supabase.auth.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
        data: {'full_name': _nameController.text.trim()},
      );

      if (response.user != null) {
        String? avatarUrl;
        if (_imageFile != null) {
          final fileExt = _imageFile!.path.split('.').last;
          final fileName = '${response.user!.id}.$fileExt';
          final filePath = 'avatars/$fileName';
          
          await supabase.storage.from('profiles').upload(
            filePath,
            _imageFile!,
            fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
          );
          
          avatarUrl = supabase.storage.from('profiles').getPublicUrl(filePath);
        }

        // 1. Fetch next Employee ID automatically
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

        await supabase.from('profiles').upsert({
          'id': response.user!.id,
          'full_name': _nameController.text.trim(),
          'role': _selectedRole,
          'email': _emailController.text.trim(),
          'salary_type': _salaryType,
          'avatar_url': avatarUrl,
          'employee_id': employeeId,
          'assigned_shift_id': _selectedShiftId,
        });

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Staff account initialized for ${_emailController.text.trim()}!', style: GoogleFonts.outfit()),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
          Navigator.pop(context);
        }
      }
    } catch (e) {
      if (mounted) {
        String errorMessage = e.toString();
        if (errorMessage.contains('Bucket not found')) {
          errorMessage = 'Bucket "profiles" not found. Please create a bucket named "profiles" in your Supabase Storage dashboard and set it to Public.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Auth/Upload Error: $errorMessage'), backgroundColor: Colors.red, duration: const Duration(seconds: 5)),
        );
      }
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Official Registration', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
              decoration: BoxDecoration(
                color: primaryColor,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.person_add_rounded, color: Colors.white70),
                      const SizedBox(width: 12),
                      Text(
                        'HR Onboarding Gateway',
                        style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Create Staff Credentials',
                    style: GoogleFonts.outfit(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Establish a professional identity for new educators and administrators within the Shiksha Niketan ecosystem.',
                    style: GoogleFonts.outfit(color: Colors.white60, fontSize: 13, height: 1.6),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Form(
                key: _formKey,
                child: Column(
                  children: [
                    GestureDetector(
                      onTap: _pickImage,
                      child: Stack(
                        children: [
                          Container(
                            width: 100,
                            height: 100,
                            decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              shape: BoxShape.circle,
                              image: _imageFile != null 
                                ? DecorationImage(image: FileImage(_imageFile!), fit: BoxFit.cover)
                                : null,
                            ),
                            child: _imageFile == null 
                              ? Icon(Icons.add_a_photo_outlined, color: primaryColor, size: 32)
                              : null,
                          ),
                          if (_imageFile != null)
                            Positioned(
                              right: 0,
                              bottom: 0,
                              child: Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(color: primaryColor, shape: BoxShape.circle),
                                child: const Icon(Icons.edit, color: Colors.white, size: 16),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 32),
                    _buildInputCard([
                      _buildTextField(_nameController, 'Official Full Name', Icons.person_outline_rounded),
                      const SizedBox(height: 16),
                      _buildTextField(_emailController, 'Professional Email Address', Icons.email_outlined),
                      const SizedBox(height: 16),
                      _buildTextField(_passwordController, 'Temporary Access Key', Icons.lock_outline_rounded, obscure: true),
                    ]),
                    const SizedBox(height: 24),
                    _buildInputCard([
                      _buildDropdown('Designated Role', _selectedRole, ['teacher', 'admin', 'accountant'], (v) => setState(() => _selectedRole = v!)),
                      const SizedBox(height: 16),
                      _buildDropdown('Compensation Model', _salaryType, ['fixed', 'per_day', 'per_hour'], (v) => setState(() => _salaryType = v!)),
                      const SizedBox(height: 16),
                      StreamBuilder<List<Map<String, dynamic>>>(
                        stream: Supabase.instance.client.from('shifts').stream(primaryKey: ['id']),
                        builder: (context, snapshot) {
                          final shifts = snapshot.data ?? [];
                          return DropdownButtonFormField<String>(
                            value: _selectedShiftId,
                            items: [
                              const DropdownMenuItem(value: null, child: Text('No Specific Shift')),
                              ...shifts.map((s) => DropdownMenuItem(value: s['id'], child: Text(s['name'])))
                            ],
                            onChanged: (v) => setState(() => _selectedShiftId = v),
                            decoration: InputDecoration(
                              labelText: 'Assigned Shift',
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          );
                        }
                      ),
                    ]),
                    const SizedBox(height: 48),
                    SizedBox(
                      width: double.infinity,
                      height: 60,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _registerStaff,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryColor,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          elevation: 0,
                        ),
                        child: _isLoading 
                          ? const CircularProgressIndicator(color: Colors.white) 
                          : Text('INITIALIZE STAFF ACCOUNT', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, letterSpacing: 1)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInputCard(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.02),
            blurRadius: 10,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, IconData icon, {bool obscure = false}) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      style: GoogleFonts.outfit(fontSize: 15, color: Colors.black),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: Colors.grey.shade200)),
      ),
      validator: (v) => v!.isEmpty ? 'Information required' : null,
    );
  }

  Widget _buildDropdown(String label, String value, List<String> items, Function(String?) onChanged) {
    return DropdownButtonFormField<String>(
      value: value,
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
