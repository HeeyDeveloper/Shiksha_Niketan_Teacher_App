import 'dart:io';
import 'package:flutter/material.dart';
import '../../data/services/auth_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:intl/intl.dart';
import '../../data/services/access_control_service.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/navigation/app_navigation_provider.dart';

class StaffRegistrationScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  final String? initialName;
  final String? initialEmail;
  final String? initialRole;
  const StaffRegistrationScreen({
    super.key,
    this.showAppBar = true,
    this.initialName,
    this.initialEmail,
    this.initialRole,
  });

  @override
  ConsumerState<StaffRegistrationScreen> createState() => _StaffRegistrationScreenState();
}

class _StaffRegistrationScreenState extends ConsumerState<StaffRegistrationScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _salaryController = TextEditingController(text: '0');
  String _selectedRole = 'teacher';
  String _selectedGender = 'not_set';
  String _salaryType = 'fixed';
  String? _weekdayShiftId;
  String? _saturdayShiftId;
  String? _holidayWorkingShiftId;
  String? _shiftEffectiveFrom;
  DateTime? _joiningDate;
  String _selectedDepartment = 'Academic';
  bool _isLoading = false;
  bool _obscurePassword = true;
  File? _imageFile;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    // Pre-fill from the New Staff Onboarding dialog
    if (widget.initialName != null && widget.initialName!.isNotEmpty) {
      _nameController.text = widget.initialName!;
    }
    if (widget.initialEmail != null && widget.initialEmail!.isNotEmpty) {
      _emailController.text = widget.initialEmail!;
    }
    if (widget.initialRole != null && widget.initialRole!.isNotEmpty) {
      _selectedRole = widget.initialRole!;
    }
  }

  Future<void> _pickImage() async {
    if (!kIsWeb && Platform.isWindows) {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        allowMultiple: false,
      );
      if (result != null && result.files.single.path != null) {
        setState(() {
          _imageFile = File(result.files.single.path!);
        });
      }
    } else {
      final XFile? image = await _picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
      if (image != null) {
        setState(() {
          _imageFile = File(image.path);
        });
      }
    }
  }

  Future<void> _registerStaff() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    final supabase = Supabase.instance.client;
    
    try {
      // Ensure we have a fresh JWT for the Edge Function call.
      // Uses soft refresh first, then hard re-login from stored credentials.
      await AuthService().refreshSessionOrLogin();
      
      final String? jwtToken = supabase.auth.currentSession?.accessToken;
      if (jwtToken == null) throw Exception('No active session. Please log in and try again.');

      String? avatarUrl;
      if (_imageFile != null) {
        final fileExt = _imageFile!.path.split('.').last;
        final tempId = DateTime.now().millisecondsSinceEpoch.toString();
        final fileName = 'temp_$tempId.$fileExt';
        final filePath = 'avatars/$fileName';
        
        await supabase.storage.from('profiles').upload(
          filePath,
          _imageFile!,
          fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
        );
        
        avatarUrl = supabase.storage.from('profiles').getPublicUrl(filePath);
      }

      String? employeeId;
      if (_selectedRole != 'admin') {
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
        employeeId = 'SN$nextNum';
      }

      // Call the dedicated create-staff Edge Function (uses service role internally)
      final response = await supabase.functions.invoke(
        'create-staff',
        body: {
          'email': _emailController.text.trim(),
          'password': _passwordController.text.trim(),
          'full_name': _nameController.text.trim(),
          'role': _selectedRole,
          'gender': _selectedGender,
          'salary_type': _salaryType,
          'basic_salary': double.tryParse(_salaryController.text.trim()) ?? 0,
          'employee_id': employeeId,
          'weekday_shift_id': _weekdayShiftId,
          'saturday_shift_id': _saturdayShiftId,
          'holiday_working_shift_id': _holidayWorkingShiftId,
          'shift_effective_from': _shiftEffectiveFrom,
          'date_of_joining': _joiningDate?.toIso8601String().split('T')[0],
          'department': _selectedDepartment,
          'avatar_url': avatarUrl,
        },
        headers: {
          'Authorization': 'Bearer $jwtToken',
          'apikey': dotenv.env['SUPABASE_ANON_KEY'] ?? '',
        },
      );

      final data = response.data as Map<String, dynamic>?;
      if (data != null && data['success'] != true) {
        throw Exception(data['error'] ?? 'Staff creation failed.');
      }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Staff account created for ${_emailController.text.trim()}!', style: GoogleFonts.outfit()),
              backgroundColor: Colors.green,
              behavior: SnackBarBehavior.floating,
            ),
          );
          ref.read(appNavigationProvider.notifier).goBack();
        }
    } on FunctionException catch (e) {
      if (mounted) {
        String msg = e.details != null ? e.details.toString() : e.reasonPhrase ?? e.toString();
        if (e.status == 401 || msg.contains('Invalid JWT') || msg.contains('expired')) {
          msg = 'Session expired. Tap retry — the app will sign you back in automatically.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Server Error: $msg'), backgroundColor: Colors.red, duration: const Duration(seconds: 6)),
        );
      }
    } catch (e) {
      if (mounted) {
        String errorMessage = e.toString();
        if (errorMessage.contains('Bucket not found')) {
          errorMessage = 'Storage bucket "profiles" not found. Please create it in Supabase Storage.';
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $errorMessage'), backgroundColor: Colors.red, duration: const Duration(seconds: 5)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }



  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final body = SingleChildScrollView(
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
              ),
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
                        _buildTextField(
                          _passwordController, 
                          'Temporary Access Key', 
                          Icons.lock_outline_rounded, 
                          obscure: _obscurePassword,
                          toggleObscure: () => setState(() => _obscurePassword = !_obscurePassword),
                        ),
                        const SizedBox(height: 16),
                        _buildTextField(_salaryController, 'Monthly Basic Salary (₹)', Icons.currency_rupee_rounded, keyboardType: TextInputType.number),
                    ]),
                  const SizedBox(height: 24),
                  _buildInputCard([
                    _buildDropdown('Designated Role', _selectedRole, AccessControlService().getAllowedRoles(), (v) => setState(() => _selectedRole = v!)),
                    const SizedBox(height: 16),
                    _buildDropdown('Compensation Model', _salaryType, ['fixed', 'per_day', 'per_hour'], (v) => setState(() => _salaryType = v!)),
                    const SizedBox(height: 16),
                    _buildDropdown('Gender', _selectedGender, ['not_set', 'male', 'female', 'other'], (v) => setState(() => _selectedGender = v!)),
                    const SizedBox(height: 16),
                    _buildDropdown('Department', _selectedDepartment, ['Academic', 'Administrative', 'Accounts', 'IT & Support', 'Security & Maintenance', 'Sports & PE'], (v) => setState(() => _selectedDepartment = v!)),
                    const SizedBox(height: 16),
                    StreamBuilder<List<Map<String, dynamic>>>(
                      stream: Supabase.instance.client.from('shifts').stream(primaryKey: ['id']),
                      builder: (context, snapshot) {
                        final shifts = snapshot.data ?? [];
                        
                        return Column(
                          children: [
                            DropdownButtonFormField<String>(
                              initialValue: _weekdayShiftId,
                              items: [
                                const DropdownMenuItem(value: null, child: Text('No Weekday Shift')),
                                ...shifts.map((s) => DropdownMenuItem(value: s['id'], child: Text(s['name'])))
                              ],
                              onChanged: (v) => setState(() => _weekdayShiftId = v),
                              decoration: InputDecoration(
                                labelText: 'Weekday Shift (Mon-Fri)',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<String>(
                              initialValue: _saturdayShiftId,
                              items: [
                                const DropdownMenuItem(value: null, child: Text('Fallback to Weekday')),
                                ...shifts.map((s) => DropdownMenuItem(value: s['id'], child: Text(s['name'])))
                              ],
                              onChanged: (v) => setState(() => _saturdayShiftId = v),
                              decoration: InputDecoration(
                                labelText: 'Saturday Shift',
                                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                                helperText: 'If not set, Weekday shift timing applies.',
                                helperStyle: GoogleFonts.outfit(fontSize: 10),
                              ),
                            ),
                            const SizedBox(height: 16),
                            DropdownButtonFormField<String>(
                              initialValue: _holidayWorkingShiftId,
                              items: [
                                const DropdownMenuItem(value: null, child: Text('Fallback to Weekday')),
                                ...shifts.map((s) => DropdownMenuItem(value: s['id'], child: Text(s['name'])))
                              ],
                              onChanged: (v) => setState(() => _holidayWorkingShiftId = v),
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
                              subtitle: Text(_shiftEffectiveFrom ?? 'Select Date', style: GoogleFonts.outfit(fontSize: 12)),
                              trailing: const Icon(Icons.calendar_today_rounded, size: 18),
                              dense: true,
                              shape: RoundedRectangleBorder(
                                side: BorderSide(color: Colors.grey.shade300),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              onTap: () async {
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _shiftEffectiveFrom != null ? DateTime.parse(_shiftEffectiveFrom!) : DateTime.now(),
                                  firstDate: DateTime(2024),
                                  lastDate: DateTime(2030),
                                );
                                if (picked != null) {
                                  setState(() => _shiftEffectiveFrom = picked.toIso8601String().split('T')[0]);
                                }
                              },
                            ),
                            const SizedBox(height: 16),
                            _buildJoiningDateTile(),
                          ],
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
    );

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
                'Staff Registration', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.0, 0.25, 0.55, 0.80, 1.0],
                colors: [
                  Color(0xFF9C3F16),
                  Color(0xFF7B2D0C),
                  Color(0xFF5A1C0B),
                  Color(0xFF3B0F05),
                  Color(0xFF2A0C03),
                ],
              ),
            ),
            child: body,
          ),
        ),
      ],
    );
  }

  Widget _buildInputCard(List<Widget> children) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF1A0A07),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF5A1C0B).withValues(alpha: 0.4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          )
        ],
      ),
      child: Column(children: children),
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, IconData icon, {bool obscure = false, VoidCallback? toggleObscure, TextInputType? keyboardType}) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      style: GoogleFonts.outfit(fontSize: 15, color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.outfit(color: Colors.white54),
        prefixIcon: Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        suffixIcon: toggleObscure != null
            ? IconButton(
                icon: Icon(
                  obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: Colors.white38,
                  size: 20,
                ),
                onPressed: toggleObscure,
              )
            : null,
        filled: true,
        fillColor: const Color(0xFF260E08),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF5A1C0B))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: const Color(0xFF5A1C0B).withValues(alpha: 0.4))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF9C3F16), width: 1.5)),
      ),
      validator: (v) => v!.isEmpty ? 'Information required' : null,
    );
  }

  Widget _buildDropdown(String label, String value, List<String> items, Function(String?) onChanged) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      dropdownColor: const Color(0xFF1A0A07),
      style: GoogleFonts.outfit(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
      items: items.map((r) => DropdownMenuItem(value: r, child: Text(r.toUpperCase(), style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.bold, color: Colors.white)))).toList(),
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.outfit(color: Colors.white54),
        filled: true,
        fillColor: const Color(0xFF260E08),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF5A1C0B))),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: const Color(0xFF5A1C0B).withValues(alpha: 0.4))),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFF9C3F16), width: 1.5)),
      ),
    );
  }

  Widget _buildJoiningDateTile() {
    final bool isEligible = _joiningDate == null || 
        DateTime.now().difference(_joiningDate!).inDays >= 365;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ListTile(
          title: Text('Date of Joining', style: GoogleFonts.outfit(fontSize: 14)),
          subtitle: Text(_joiningDate != null ? DateFormat('yyyy-MM-dd').format(_joiningDate!) : 'Select Date', style: GoogleFonts.outfit(fontSize: 12)),
          trailing: const Icon(Icons.calendar_month_rounded, size: 18),
          dense: true,
          shape: RoundedRectangleBorder(
            side: BorderSide(color: Colors.grey.shade300),
            borderRadius: BorderRadius.circular(12),
          ),
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _joiningDate ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime.now(),
            );
            if (picked != null) {
              setState(() => _joiningDate = picked);
            }
          },
        ),
        if (_joiningDate != null) ...[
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
}
