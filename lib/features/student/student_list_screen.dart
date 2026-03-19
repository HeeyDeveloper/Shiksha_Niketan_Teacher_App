// ignore_for_file: deprecated_member_use, use_build_context_synchronously, curly_braces_in_flow_control_structures, unawaited_futures, unused_field, unused_import

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:rxdart/rxdart.dart';
import '../../data/services/whatsapp_service.dart';
import '../../core/constants/school_constants.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../data/repositories/audit_log_repository.dart';
import '../../data/services/access_control_service.dart';

class StudentListScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const StudentListScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<StudentListScreen> createState() => _StudentListScreenState();
}

class _StudentListScreenState extends ConsumerState<StudentListScreen> {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  // Session State
  String? _activeYearId;
  String? _activeYearName;
  List<Map<String, dynamic>> _availableSessions = [];
  
  // Search and Filter State
  final _searchController = TextEditingController();
  String _selectedClass = 'All';
  String _searchQuery = '';
  
  // Cache for student parent data to enable searching by parent details
  final Map<String, Map<String, dynamic>> _studentDetailsCache = {};
  
  // Egress Optimization (Stage 2)
  bool _isLoadingItems = false;
  List<Map<String, dynamic>> _items = [];
  int _page = 0;
  final int _pageSize = 50;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _fetchSessions();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await _fetchPage(0, force: true);
  }

  Future<void> _fetchPage(int page, {bool force = false}) async {
    if (_activeYearId == null) return;
    if (page == 0) {
      if (mounted) setState(() => _isLoadingItems = true);
    }

    try {
      final res = await _supabase.rpc('rpc_get_student_list', params: {
        'p_academic_year_id': _activeYearId,
        'p_class_name': _selectedClass,
        'p_search_query': _searchQuery,
        'p_limit': _pageSize,
        'p_offset': page * _pageSize,
      });

      final newItems = List<Map<String, dynamic>>.from(res as List);

      if (mounted) {
        setState(() {
          if (page == 0) _items = newItems;
          else _items.addAll(newItems);
          _page = page;
        });
      }
    } catch (e) {
      debugPrint('Error fetching students: $e');
    } finally {
      if (mounted && page == 0) setState(() => _isLoadingItems = false);
    }
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      _searchQuery = query;
      _fetchPage(0);
    });
  }

  Future<void> _fetchSessions() async {
    try {
      final years = await _supabase
          .from('academic_years')
          .select()
          .order('start_date', ascending: false);
      
      if (mounted) {
        setState(() {
          var fetchedSessions = List<Map<String, dynamic>>.from(years);
          
          // Move active session to top
          int activeIndex = fetchedSessions.indexWhere((y) => y['is_active'] == true);
          if (activeIndex > 0) {
            final activeSession = fetchedSessions.removeAt(activeIndex);
            fetchedSessions.insert(0, activeSession);
          }
          
          _availableSessions = fetchedSessions;
          
          if (_availableSessions.isNotEmpty) {
            // The first one is now guaranteed to be the active one if it exists
            final active = _availableSessions.first;
            _activeYearId = active['id'].toString();
            _activeYearName = active['year_name'];
            _fetchPage(0);
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching sessions: $e');
    }
  }

  bool _isLoading = false;

  bool get _canEditStudents => _access.currentUserCanEdit('Students');
  bool get _canDeleteStudents => _access.currentUserCanDelete('Students');

  Future<void> _sendBulkReminders() async {
    if (!_canEditStudents) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E110C),
        title: Text('Confirm Bulk Reminder', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        content: Text(
          _selectedClass == 'All'
              ? 'This will send WhatsApp fee reminders to ALL students in the school who have an outstanding balance. Continue?'
              : 'This will send WhatsApp fee reminders to all students in Class $_selectedClass who have an outstanding balance. Continue?',
          style: GoogleFonts.outfit(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF2A23A)),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Send All', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isLoading = true);

    try {
      final query = _supabase
          .from('student_academic_records')
          .select('student_id')
          .eq('academic_year_id', _activeYearId!)
          .or('status.neq.inactive,status.is.null');
          
      if (_selectedClass != 'All') {
        query.eq('class_name', _selectedClass);
      }

      final records = await query;

      if (records.isEmpty) return;

      int sentCount = 0;
      final ws = WhatsAppService();

      for (var rec in records) {
        final studentId = rec['student_id'];
        
        // 1. Check invoices for this student
        final invoices = await _supabase
            .from('fee_invoices')
            .select('due_amount, month_year')
            .eq('student_id', studentId)
            .gt('due_amount', 0);

        if (invoices.isEmpty) continue;

        double totalDue = 0;
        String latestMonth = 'Pending';
        for (var inv in invoices) {
          totalDue += (inv['due_amount'] as num).toDouble();
          latestMonth = DateFormat('MMMM yyyy').format(DateTime.parse(inv['month_year']));
        }

        if (totalDue <= 0) continue;

        // 2. Fetch student profile (phone)
        final student = await _supabase
            .from('students')
            .select('full_name, contact_no')
            .eq('id', studentId)
            .single();

        final phone = student['contact_no'];
        if (phone == null || phone.toString().isEmpty) continue;

        // 3. Dispatch WA — use fee_statement_notification (no DOCUMENT header required for bulk)
        await ws.sendFeeStatement(
          studentId: studentId,
          dueAmount: '₹${totalDue.toStringAsFixed(0)}',
          monthLabel: latestMonth,
          toPhone: phone.toString(),
        );
        sentCount++;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Bulk reminders sent to $sentCount parents ✓'),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Bulk reminder error: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _addStudent() async {
    if (!_canEditStudents) return;
    final nameController = TextEditingController();
    final admissionController = TextEditingController();

    // Fetch all student admission numbers for the current year prefix to find gaps
    bool isGapFilling = false;
    
    // Determine the year prefix from the active session name (e.g., "2026-27" -> 2026)
    String yearPrefix = '2026'; // Default fallback
    if (_activeYearName != null && _activeYearName!.length >= 4) {
      final match = RegExp(r'^(\d{4})').firstMatch(_activeYearName!);
      if (match != null) yearPrefix = match.group(1)!;
    }
    
    int prefixInt = int.tryParse(yearPrefix) ?? 2026;
    int baseNo = prefixInt * 10000; // e.g., 20260000
    int maxNoFound = baseNo;

    try {
      final students = await _supabase
          .from('students')
          .select('full_name, admission_no')
          .ilike('admission_no', '$yearPrefix%');
      
      final existingNos = (students as List)
          .map((s) {
            String clean = s['admission_no']?.toString().trim() ?? '';
            int? val = int.tryParse(clean.replaceAll(RegExp(r'[^0-9]'), ''));
            if (val != null) {
               debugPrint('F35 Debug Trace: Found ADM $val for student ${s['full_name']}');
            }
            return val;
          })
          .whereType<int>()
          .toSet();
      
      debugPrint('F35 Debug Summary: Prefix $yearPrefix | All Found: $existingNos');
      
      int nextNo = baseNo + 1; // Starts at e.g. 20260001
      while (existingNos.contains(nextNo)) {
        nextNo++;
      }
      debugPrint('F35 Debug Final: Suggested Next -> $nextNo');
      admissionController.text = nextNo.toString();
      
      if (existingNos.isNotEmpty) {
        maxNoFound = existingNos.reduce((a, b) => a > b ? a : b);
        isGapFilling = nextNo < maxNoFound;
      }
    } catch (e) {
      admissionController.text = '${yearPrefix}0001';
    }
    final fatherController = TextEditingController(); 
    final motherController = TextEditingController();
    final phoneController = TextEditingController(); // WhatsApp Number
    final emailController = TextEditingController();
    final transportOverrideController = TextEditingController();
    final previousBalanceController = TextEditingController(text: '0');
    final discountController = TextEditingController(text: '0');
    final dobController = TextEditingController();
    final addressController = TextEditingController();
    String? selectedGender;
    
    List<String> dynamicClasses = List.from(SchoolConstants.defaultClasses);
    List<Map<String, dynamic>> transportLocations = [];
    List<Map<String, dynamic>> inventoryMaterials = [];
    List<Map<String, dynamic>> globalItems = [];
    List<Map<String, dynamic>> allClassConfigs = [];
    // Custom categories: each entry = {category: {...}, items: [...]}
    List<Map<String, dynamic>> feeCategories = [];
    // Extra per-class charges from class_fee_extras table
    List<Map<String, dynamic>> allClassFeeExtras = [];

    try {
      final results = await Future.wait([
        _supabase.from('class_fee_config').select('class_name, book_charge, registration_charge, admission_fee, annual_charge, readmission_charge, monthly_tuition'),
        _supabase.from('transport_locations').select().neq('status', 'inactive'),
        _supabase.from('materials').select().eq('status', 'In Stock'),
        _supabase.from('global_items').select().neq('status', 'inactive'),
        _supabase.from('fee_categories').select().eq('status', 'active'),
        _supabase.from('class_fee_extras').select().neq('status', 'inactive'),
      ]);

      allClassConfigs = List<Map<String, dynamic>>.from(results[0] as List);
      final uniqueClasses = allClassConfigs.map((e) => e['class_name'] as String).where((c) => !c.startsWith('SIZE: ')).toSet();
      for (var c in uniqueClasses) {
        if (!dynamicClasses.contains(c)) dynamicClasses.add(c);
      }
      transportLocations = List<Map<String, dynamic>>.from(results[1] as List);
      inventoryMaterials = List<Map<String, dynamic>>.from(results[2] as List);
      globalItems = List<Map<String, dynamic>>.from(results[3] as List);
      allClassFeeExtras = List<Map<String, dynamic>>.from(results[5] as List);

      final cats = List<Map<String, dynamic>>.from(results[4] as List);
      for (var cat in cats) {
        final items = await _supabase.from('fee_category_items').select().eq('category_id', cat['id']).eq('status', 'active');
        feeCategories.add({'category': cat, 'items': List<Map<String, dynamic>>.from(items as List)});
      }
    } catch (_) {}

    String selectedClass = dynamicClasses.contains('Nursery') ? 'Nursery' : (dynamicClasses.isNotEmpty ? dynamicClasses.first : 'Nursery');

    Map<String, dynamic> getClassConfig(String cls) {
      try { return allClassConfigs.firstWhere((c) => c['class_name'] == cls); } catch (_) { return {}; }
    }

    double bookCharge = (getClassConfig(selectedClass)['book_charge'] as num? ?? 0).toDouble();
    double registrationCharge = (getClassConfig(selectedClass)['registration_charge'] as num? ?? 0).toDouble();
    double admissionFee = (getClassConfig(selectedClass)['admission_fee'] as num? ?? 0).toDouble();
    double monthlyTuition = (getClassConfig(selectedClass)['monthly_tuition'] as num? ?? 0).toDouble();

    final List<Map<String, dynamic>> customCharges = []; // admin-added one-offs

    // Custom category item selections: itemId -> bool
    Map<String, bool> categoryItemSelections = {};
    for (var catEntry in feeCategories) {
      for (var item in catEntry['items'] as List<Map<String, dynamic>>) {
        categoryItemSelections[item['id']] = item['auto_assign'] == true;
      }
    }

    // Extra class fee selections: extraId -> bool (all selected by default)
    Map<String, bool> classFeeExtraSelections = {
      for (var e in allClassFeeExtras) e['id'].toString(): true,
    };
    
    String selectedYearlyChargeType = 'annual'; // 'annual' or 'readmission'

    String? selectedTransportId;
    bool isTransportApplicable = false;
    Map<String, bool> inventorySelections = { for (var m in inventoryMaterials) m['material_id']: false };
    Map<String, TextEditingController> inventoryQtyCtrls = { for (var m in inventoryMaterials) m['material_id']: TextEditingController(text: '1') };
    bool assignAsPending = false;
    DateTime selectedEnrollmentDate = DateTime.now();

    Map<String, bool> globalItemSelections = {
      for (var item in globalItems.where((i) => i['auto_assign'] == true)) item['id']: true
    };

    final primaryColor = Theme.of(context).colorScheme.primary;


    int currentStep = 1;
    const totalSteps = 4;
    bool isEnrolling = false;

    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
  

          // Helper to go to next step
          void nextStep() {
            if (currentStep < totalSteps) {
              setDialogState(() => currentStep++);
            }
          }

          // Helper to go to previous step
          void prevStep() {
            if (currentStep > 1) {
              setDialogState(() => currentStep--);
            }
          }

          Widget buildHeader() {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('New Admission', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 20)),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: primaryColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text('Step $currentStep of $totalSteps', style: GoogleFonts.outfit(fontSize: 12, color: primaryColor, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.white54, size: 20),
                          onPressed: () => Navigator.pop(context),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: currentStep / totalSteps,
                  backgroundColor: Colors.white.withValues(alpha: 0.05),
                  color: primaryColor,
                  borderRadius: BorderRadius.circular(20),
                ),
                const SizedBox(height: 16),
              ],
            );
          }

          bool isAlreadyTaken = false;
          bool isCheckingAvailability = false;

          Widget buildStep1() {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildDialogField(nameController, 'Full Name', Icons.person_outline),
                const SizedBox(height: 12),
                _buildDialogField(fatherController, 'Father\'s Name', Icons.family_restroom_outlined),
                const SizedBox(height: 12),
                _buildDialogField(motherController, 'Mother\'s Name', Icons.family_restroom_outlined),
                const SizedBox(height: 12),
                _buildDialogField(
                  phoneController, 
                  'Parent WhatsApp #', 
                  Icons.phone_android_rounded,
                  isPhone: true,
                  onChanged: (v) async {
                    if (v.length >= 10) {
                      final existing = await _supabase.from('parents').select().eq('phone_number', v.trim()).maybeSingle();
                      if (existing != null && mounted) {
                        setDialogState(() {
                          fatherController.text = existing['father_name'] ?? existing['parent_name'] ?? '';
                          motherController.text = existing['mother_name'] ?? '';
                          emailController.text = existing['email'] ?? '';
                        });
                      }
                    }
                  }
                ),
                const SizedBox(height: 16),
                _buildDialogField(
                  admissionController, 
                  'Admission Number', 
                  Icons.badge_outlined,
                  onChanged: (v) async {
                    if (v.isEmpty) return;
                    setDialogState(() => isCheckingAvailability = true);
                    try {
                      final existing = await _supabase.from('students').select('id').eq('admission_no', v.trim()).maybeSingle();
                      setDialogState(() {
                        isAlreadyTaken = existing != null;
                        isCheckingAvailability = false;
                      });
                    } catch (_) {
                      setDialogState(() => isCheckingAvailability = false);
                    }
                  },
                ),
                if (isCheckingAvailability)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 12),
                    child: Text('Checking availability...', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10)),
                  )
                else if (isAlreadyTaken)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 12),
                    child: Text('⚠️ This number is already assigned to another student.', style: GoogleFonts.outfit(color: Colors.redAccent, fontSize: 10, fontWeight: FontWeight.bold)),
                  )
                else if (admissionController.text == (maxNoFound + 1).toString())
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 12),
                    child: Text('✓ Sequence continues from last student.', style: GoogleFonts.outfit(color: Colors.greenAccent, fontSize: 10)),
                  )
                else if (isGapFilling && int.tryParse(admissionController.text) != null && int.tryParse(admissionController.text)! < maxNoFound)
                  Padding(
                    padding: const EdgeInsets.only(top: 4, left: 12),
                    child: Text('ℹ️ Gap-filling mode: Reclaiming missing number in sequence.', style: GoogleFonts.outfit(color: Colors.blueAccent, fontSize: 10)),
                  ),
                const SizedBox(height: 16),
                _buildDialogField(fatherController, 'Parent Name', Icons.family_restroom_outlined),
                const SizedBox(height: 16),
                _buildDialogField(phoneController, 'Parent WhatsApp #', Icons.phone_android_rounded, isPhone: true),
                const SizedBox(height: 16),
                _buildDialogField(emailController, 'Parent Email (Optional)', Icons.email_outlined),
                const SizedBox(height: 16),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: DateTime.now().subtract(const Duration(days: 365 * 4)),
                      firstDate: DateTime(2000),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) {
                      setDialogState(() => dobController.text = DateFormat('yyyy-MM-dd').format(picked));
                    }
                  },
                  child: IgnorePointer(
                    child: _buildDialogField(dobController, 'Date of Birth', Icons.calendar_today_outlined),
                  ),
                ),
                const SizedBox(height: 16),
                _buildDialogField(addressController, 'Address', Icons.home_outlined),
              ],
            );
          }

          Widget buildStep2() {
            return Column(
              children: [
                DropdownButtonFormField<String>(
                  initialValue: selectedGender,
                  items: ['Male', 'Female', 'Other'].map((g) => DropdownMenuItem(value: g, child: Text(g))).toList(),
                  onChanged: (v) => setDialogState(() => selectedGender = v),
                  decoration: InputDecoration(
                    labelText: 'Gender',
                    prefixIcon: const Icon(Icons.person_outline),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: selectedClass,
                  items: dynamicClasses.map((c) => DropdownMenuItem(value: c, child: Text(c, style: GoogleFonts.outfit()))).toList(),
                  onChanged: (v) {
                    setDialogState(() {
                      selectedClass = v!;
                      final cfg = getClassConfig(selectedClass);
                      bookCharge = (cfg['book_charge'] as num? ?? 0).toDouble();
                      registrationCharge = (cfg['registration_charge'] as num? ?? 0).toDouble();
                      admissionFee = (cfg['admission_fee'] as num? ?? 0).toDouble();
                      monthlyTuition = (cfg['monthly_tuition'] as num? ?? 0).toDouble();
                    });
                  },
                  decoration: InputDecoration(
                    labelText: 'Class Assignment',
                    labelStyle: GoogleFonts.outfit(fontSize: 14),
                    prefixIcon: Icon(Icons.class_outlined, color: primaryColor),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
                  ),
                  leading: Icon(Icons.calendar_today_rounded, color: primaryColor),
                  title: Text('Enrollment Date', style: GoogleFonts.outfit(fontSize: 14, color: Colors.white70)),
                  subtitle: Text(
                    "${selectedEnrollmentDate.day}/${selectedEnrollmentDate.month}/${selectedEnrollmentDate.year}",
                    style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: selectedEnrollmentDate,
                      firstDate: DateTime(DateTime.now().year - 1),
                      lastDate: DateTime(DateTime.now().year + 1),
                    );
                    if (picked != null) {
                      setDialogState(() => selectedEnrollmentDate = picked);
                    }
                  },
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                  color: Colors.orange.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.orange.withValues(alpha: 0.1)),
                ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Yearly Charge Type', style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.orange)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: RadioListTile<String>(
                              title: Text('Annual', style: GoogleFonts.outfit(fontSize: 13)),
                              value: 'annual',
                              groupValue: selectedYearlyChargeType,
                              onChanged: (v) => setDialogState(() => selectedYearlyChargeType = v!),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            ),
                          ),
                          Expanded(
                            child: RadioListTile<String>(
                              title: Text('Re-adm', style: GoogleFonts.outfit(fontSize: 13)),
                              value: 'readmission',
                              groupValue: selectedYearlyChargeType,
                              onChanged: (v) => setDialogState(() => selectedYearlyChargeType = v!),
                              contentPadding: EdgeInsets.zero,
                              dense: true,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          Widget buildStep3() {
            final classExtras = allClassFeeExtras.where((e) => e['class_name'] == selectedClass).toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // TRANSPORT SECTION
                Text('Transportation', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14, color: primaryColor)),
                const SizedBox(height: 8),
                SwitchListTile(
                  title: Text('Apply Transport', style: GoogleFonts.outfit(fontSize: 14)),
                  value: isTransportApplicable,
                  onChanged: (v) => setDialogState(() => isTransportApplicable = v),
                  contentPadding: EdgeInsets.zero,
                ),
                if (isTransportApplicable) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: selectedTransportId,
                    hint: Text('Select Location', style: GoogleFonts.outfit(fontSize: 14)),
                    items: transportLocations.map((l) => DropdownMenuItem(value: l['id'].toString(), child: Text('${l['location_name']} (₹${l['monthly_fee']})', style: GoogleFonts.outfit()))).toList(),
                    onChanged: (v) => setDialogState(() => selectedTransportId = v),
                    decoration: InputDecoration(
                      labelText: 'Location',
                      prefixIcon: const Icon(Icons.location_on_outlined, size: 20),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  _buildDialogField(transportOverrideController, 'Override Fee (Optional)', Icons.edit_note_rounded, isPhone: true),
                ],
                const SizedBox(height: 24),

                // INVENTORY & EXTRAS
                    Text('Inventory & Extra Charges', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14, color: primaryColor)),
                
                if (classExtras.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('Class Extras', style: GoogleFonts.outfit(fontSize: 11, color: Colors.deepOrange, fontWeight: FontWeight.bold)),
                  ...classExtras.map((e) => CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text('${e['charge_name']} (₹${e['amount']})', style: GoogleFonts.outfit(fontSize: 13)),
                    value: classFeeExtraSelections[e['id'].toString()] ?? true,
                    onChanged: (v) => setDialogState(() => classFeeExtraSelections[e['id'].toString()] = v ?? true),
                  )),
                ],

                if (feeCategories.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text('Additional Categories', style: GoogleFonts.outfit(fontSize: 11, color: primaryColor, fontWeight: FontWeight.bold)),
                  ...feeCategories.map((catEntry) {
                    final cat = catEntry['category'] as Map<String, dynamic>;
                    final items = catEntry['items'] as List<Map<String, dynamic>>;
                    if (items.isEmpty) return const SizedBox.shrink();
                    return ExpansionTile(
                      title: Text(cat['name'], style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600)),
                      tilePadding: EdgeInsets.zero,
                      children: items.map((item) => CheckboxListTile(
                        dense: true,
                        title: Text('${item['item_name']} (₹${item['amount']})', style: GoogleFonts.outfit(fontSize: 12)),
                        value: categoryItemSelections[item['id']] ?? false,
                        onChanged: (v) => setDialogState(() => categoryItemSelections[item['id']] = v ?? false),
                      )).toList(),
                    );
                  }),
                ],
                
                const SizedBox(height: 16),
                Text('Accessories Distribution', style: GoogleFonts.outfit(fontSize: 11, color: primaryColor, fontWeight: FontWeight.bold)),
                ...inventoryMaterials.map((item) {
                  final matId = item['material_id'];
                  return Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: CheckboxListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text('${item['material_name']} (₹${item['unit_price']})', style: GoogleFonts.outfit(fontSize: 13)),
                              value: inventorySelections[matId],
                              onChanged: (v) => setDialogState(() => inventorySelections[matId] = v ?? false),
                              controlAffinity: ListTileControlAffinity.leading,
                            ),
                          ),
                          if (inventorySelections[matId] == true)
                            Expanded(
                              flex: 1,
                                child: TextField(
                                  controller: inventoryQtyCtrls[matId],
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(labelText: 'Qty', isDense: true, labelStyle: TextStyle(color: Colors.white70)),
                                  style: const TextStyle(fontSize: 13, color: Colors.white),
                                ),
                            ),
                        ],
                      );
                }),
              ],
            );
          }

          Widget buildSummaryRow(String label, double amount) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 4.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(label, style: GoogleFonts.outfit(fontSize: 13, color: Colors.white70)),
                  Text('₹${amount.toStringAsFixed(1)}', style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.bold)),
                ],
              ),
            );
          }

          Widget buildStep4() {
            final discount = double.tryParse(discountController.text) ?? 0;
            double subtotal = 0;
            subtotal += monthlyTuition + bookCharge + registrationCharge + admissionFee;
            final cfg = getClassConfig(selectedClass);
            subtotal += selectedYearlyChargeType == 'readmission' 
                ? (cfg['readmission_charge'] as num? ?? 0).toDouble()
                : (cfg['annual_charge'] as num? ?? 0).toDouble();
            subtotal += double.tryParse(previousBalanceController.text) ?? 0;
            for (var c in customCharges) {
              subtotal += (c['price'] as num).toDouble();
            }
            for (var catEntry in feeCategories) {
              for (var item in catEntry['items'] as List<Map<String, dynamic>>) {
                if (categoryItemSelections[item['id']] == true) subtotal += (item['amount'] as num).toDouble();
              }
            }
            final classExtras = allClassFeeExtras.where((e) => e['class_name'] == selectedClass).toList();
            for (var e in classExtras) {
              if (classFeeExtraSelections[e['id'].toString()] == true) subtotal += (e['amount'] as num).toDouble();
            }
            for (var item in inventoryMaterials) {
              final matId = item['material_id'];
              if (inventorySelections[matId] == true) {
                final qty = int.tryParse(inventoryQtyCtrls[matId]?.text ?? '1') ?? 1;
                subtotal += (item['unit_price'] as num).toDouble() * qty;
              }
            }
            for (var item in globalItems) {
              if (globalItemSelections[item['id']] == true) subtotal += (item['price'] as num).toDouble();
            }

            final finalTotal = subtotal - discount;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Final Financial Review', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: primaryColor)),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                  ),
                  child: Column(
                    children: [
                      buildSummaryRow('Academic Charges', subtotal - (double.tryParse(previousBalanceController.text) ?? 0)),
                      buildSummaryRow('Legacy Balance', double.tryParse(previousBalanceController.text) ?? 0),
                      const Divider(height: 24),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Subtotal', style: GoogleFonts.outfit(fontSize: 14)),
                          Text('₹${subtotal.toStringAsFixed(1)}', style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      _buildDialogField(discountController, 'Apply Discount (₹)', Icons.discount_outlined, isPhone: true),
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.green.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('NET PAYABLE', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.green)),
                            Text('₹${finalTotal.toStringAsFixed(1)}', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 22, color: Colors.white)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                _buildDialogField(previousBalanceController, 'Previous/Legacy Balance', Icons.history_rounded, isPhone: true),
                const SizedBox(height: 16),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('Mark Distribution as Pending', style: GoogleFonts.outfit(fontSize: 13, color: Colors.orangeAccent)),
                  value: assignAsPending,
                  onChanged: (v) => setDialogState(() => assignAsPending = v),
                ),
              ],
            );
          }

          return AlertDialog(
            backgroundColor: const Color(0xFF1E110C),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 10),
            title: buildHeader(),
            content: SizedBox(
              width: MediaQuery.of(context).size.width,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (currentStep == 1) buildStep1(),
                    if (currentStep == 2) buildStep2(),
                    if (currentStep == 3) buildStep3(),
                    if (currentStep == 4) buildStep4(),
                  ],
                ),
              ),
            ),
            actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            actions: [
              if (currentStep > 1)
                TextButton(
                  onPressed: prevStep,
                  child: Text('Back', style: GoogleFonts.outfit(color: Colors.grey, fontWeight: FontWeight.bold)),
                ),
              if (currentStep == 1)
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold)),
                ),
              if (currentStep < totalSteps)
                ElevatedButton(
                  onPressed: () {
                    if (currentStep == 1) {
                      if (nameController.text.isEmpty || phoneController.text.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please fill Name and Phone #')));
                        return;
                      }
                      if (isAlreadyTaken) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Admission Number is already taken!'), backgroundColor: Colors.redAccent));
                        return;
                      }
                      if (isCheckingAvailability) {
                        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Verifying admission number availability...')));
                        return;
                      }
                    }
                    nextStep();
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    minimumSize: const Size(100, 45),
                  ),
                  child: Text('Next Step', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
                ),
              if (currentStep == totalSteps)
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.green,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    minimumSize: const Size(120, 45),
                  ),
                onPressed: isEnrolling 
                  ? null 
                  : () async {
                      if (phoneController.text.isEmpty || nameController.text.isEmpty) return;
                      
                      setDialogState(() => isEnrolling = true);
                      
                      try {
                        final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
                        final ayId = activeYear['id'];

                        // 1. Duplicate Check
                        final existingStudent = await _supabase.from('students').select().eq('admission_no', admissionController.text).maybeSingle();
                        if (existingStudent != null) {
                          if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Admission Number is already registered!'), backgroundColor: Colors.orange));
                          setDialogState(() => isEnrolling = false);
                          return;
                        }

                        // 2. Parent Logic - Match by Phone Number
                        final existingParent = await _supabase.from('parents').select().eq('phone_number', phoneController.text).maybeSingle();
                        String parentId;
                        if (existingParent != null) {
                          parentId = existingParent['id'];
                          // Optionally update names if they were blank
                          await _supabase.from('parents').update({
                            if ((existingParent['father_name'] ?? '').isEmpty) 'father_name': fatherController.text,
                            if ((existingParent['mother_name'] ?? '').isEmpty) 'mother_name': motherController.text,
                          }).eq('id', parentId);
                        } else {
                          final newParent = await _supabase.from('parents').insert({
                            'parent_name': fatherController.text,
                            'father_name': fatherController.text,
                            'mother_name': motherController.text,
                            'phone_number': phoneController.text,
                            'email': emailController.text.isEmpty ? null : emailController.text,
                          }).select().single();
                          parentId = newParent['id'];
                        }

                        // 3. Create Student with New Fields
                        final studentResponse = await _supabase.from('students').insert({
                          'full_name': nameController.text,
                          'admission_no': admissionController.text,
                          'father_name': fatherController.text,
                          'mother_name': motherController.text,
                          'contact_no': phoneController.text,
                          'parent_id': parentId,
                          'current_balance': 0,
                          'is_transport_applicable': isTransportApplicable,
                          'transport_location_id': selectedTransportId,
                          'transport_fee_override': transportOverrideController.text.isEmpty ? null : double.tryParse(transportOverrideController.text),
                          'annual_charge_applied': true, // Apply once during creation
                          'annual_charge_year_id': ayId,
                          'enrollment_date': selectedEnrollmentDate.toIso8601String().split('T')[0],
                          'dob': dobController.text.isEmpty ? null : dobController.text,
                          'gender': selectedGender,
                          'address': addressController.text.isEmpty ? null : addressController.text,
                        }).select().single();

                        final studentId = studentResponse['id'];

                        // 4. Academic Record
                        await _supabase.from('student_academic_records').insert({
                          'student_id': studentId,
                          'academic_year_id': ayId,
                          'class_name': selectedClass,
                          'section': 'A',
                          'status': 'active',
                        });

                        // 5. Generate Initial Charge Invoices
                        final List<Map<String, dynamic>> initialChargesParams = [];
                        
                        final classFee = await _supabase.from('class_fee_config')
                            .select('annual_charge, readmission_charge, book_charge, registration_charge, admission_fee, monthly_tuition')
                            .eq('academic_year_id', ayId)
                            .eq('class_name', selectedClass)
                            .maybeSingle();

                        if (classFee != null) {
                          final yearlyAmount = (selectedYearlyChargeType == 'readmission' 
                              ? (classFee['readmission_charge'] as num? ?? 0)
                              : (classFee['annual_charge'] as num? ?? 0)).toDouble();
                          
                          if (yearlyAmount > 0) {
                            initialChargesParams.add({
                              'student_id': studentId, 
                              'academic_year_id': ayId, 
                              'amount': yearlyAmount, 
                              'fee_type': selectedYearlyChargeType, 
                              'remarks': selectedYearlyChargeType == 'readmission' ? 'Re-admission Charge' : 'One-time Annual Charge'
                            });
                          }
                          if ((classFee['book_charge'] as num? ?? 0) > 0) {
                            initialChargesParams.add({'student_id': studentId, 'academic_year_id': ayId, 'amount': (classFee['book_charge'] as num).toDouble(), 'fee_type': 'books', 'remarks': 'Book Charge for $selectedClass'});
                          }
                          if ((classFee['registration_charge'] as num? ?? 0) > 0) {
                            initialChargesParams.add({'student_id': studentId, 'academic_year_id': ayId, 'amount': (classFee['registration_charge'] as num).toDouble(), 'fee_type': 'registration', 'remarks': 'Registration Charge'});
                          }
                          if ((classFee['admission_fee'] as num? ?? 0) > 0) {
                            initialChargesParams.add({'student_id': studentId, 'academic_year_id': ayId, 'amount': (classFee['admission_fee'] as num).toDouble(), 'fee_type': 'admission', 'remarks': 'Admission Fee'});
                          }
                          if ((classFee['monthly_tuition'] as num? ?? 0) > 0) {
                            initialChargesParams.add({
                              'student_id': studentId, 
                              'academic_year_id': ayId, 
                              'amount': (classFee['monthly_tuition'] as num).toDouble(), 
                              'fee_type': 'tuition', 
                              'remarks': 'Tuition Fee for ${DateFormat('MMMM yyyy').format(selectedEnrollmentDate)}'
                            });
                          }
                        }

                        // Inventory Material Allocations
                        final adminId = _supabase.auth.currentUser!.id;
                        List<Map<String, dynamic>> allocationsToInsert = [];
                        List<Map<String, dynamic>> materialsToUpdate = [];

                        for (var item in inventoryMaterials) {
                          final matId = item['material_id'];
                          if (inventorySelections[matId] == true) {
                            final qty = int.tryParse(inventoryQtyCtrls[matId]?.text ?? '1') ?? 1;
                            final price = (item['unit_price'] as num).toDouble();
                            final total = price * qty;
                            
                            initialChargesParams.add({
                              'student_id': studentId, 
                              'academic_year_id': ayId, 
                              'amount': total, 
                              'fee_type': 'inventory_material', 
                              'remarks': '${item['material_name']} x $qty',
                            });

                            allocationsToInsert.add({
                              'student_id': studentId,
                              'material_id': matId,
                              'quantity': qty,
                              'unit_price': price,
                              'total_price': total,
                              'payment_status': 'Unpaid',
                              'delivery_status': assignAsPending ? 'Pending' : 'Delivered',
                              'allocated_at': DateTime.now().toIso8601String(),
                              'delivered_at': assignAsPending ? null : DateTime.now().toIso8601String(),
                            });

                            if (!assignAsPending) {
                              materialsToUpdate.add({
                                'material_id': matId,
                                'deduct_qty': qty,
                                'current_qty': item['quantity_available'] as int,
                              });
                            }
                          }
                        }

                        // Batch insert allocations and handle transactions
                        if (allocationsToInsert.isNotEmpty) {
                          final insertedAllocations = await _supabase.from('student_material_allocations').insert(allocationsToInsert).select('allocation_id, material_id, quantity');
                          
                          if (!assignAsPending) {
                            for (var update in materialsToUpdate) {
                              final matId = update['material_id'];
                              final deductQty = update['deduct_qty'];
                              final currentQty = update['current_qty'];
                              final updatedQty = currentQty - deductQty;
                              
                              // Update material stock
                              await _supabase.from('materials').update({'quantity_available': updatedQty}).eq('material_id', matId);
                              
                              // Find corresponding allocation ID for logging
                              final allocId = (insertedAllocations as List).firstWhere((a) => a['material_id'] == matId)['allocation_id'];
                              
                              // Log Transaction
                              await _supabase.from('material_transactions').insert({
                                'material_id': matId,
                                'action_type': 'Deduct',
                                'quantity': deductQty,
                                'previous_quantity': currentQty,
                                'updated_quantity': updatedQty,
                                'notes': 'Allocated on Student Admission to ${nameController.text}',
                                'reference_id': allocId,
                                'performed_by': adminId,
                              });
                            }
                          }
                        }

                        // Other Charges (Global, Category, Custom, Extra, Transport, Legacy, Discount)
                        for (var item in globalItems) {
                          if (globalItemSelections[item['id']] == true) {
                            initialChargesParams.add({'student_id': studentId, 'academic_year_id': ayId, 'amount': (item['price'] as num).toDouble(), 'fee_type': item['item_name'].toString().toLowerCase(), 'remarks': 'Auto-assigned: ${item['item_name']}'});
                          }
                        }
                        for (var catEntry in feeCategories) {
                          for (var item in catEntry['items'] as List<Map<String, dynamic>>) {
                            if (categoryItemSelections[item['id']] == true) {
                              initialChargesParams.add({'student_id': studentId, 'academic_year_id': ayId, 'amount': (item['amount'] as num).toDouble(), 'fee_type': 'category_item', 'remarks': '${(catEntry['category'] as Map)['name']}: ${item['item_name']}'});
                            }
                          }
                        }
                        for (var charge in customCharges) {
                          initialChargesParams.add({'student_id': studentId, 'academic_year_id': ayId, 'amount': (charge['price'] as num).toDouble(), 'fee_type': 'custom', 'remarks': charge['name']});
                        }
                        for (var extra in allClassFeeExtras) {
                          if (classFeeExtraSelections[extra['id'].toString()] == true && extra['class_name'] == selectedClass) {
                            initialChargesParams.add({
                              'student_id': studentId, 
                              'academic_year_id': ayId, 
                              'amount': (extra['amount'] as num).toDouble(), 
                              'fee_type': 'extra_charge', 
                              'remarks': '${extra['charge_name']} (${extra['charge_type'] == 'monthly' ? 'Monthly' : 'One-Time'})'
                            });
                          }
                        }
                        if (isTransportApplicable && selectedTransportId != null) {
                          final override = double.tryParse(transportOverrideController.text);
                          double transportAmount = 0;
                          String locationName = 'Unknown';
                          if (override != null) {
                            transportAmount = override;
                            locationName = 'Custom';
                          } else {
                            final loc = transportLocations.firstWhere((l) => l['id'].toString() == selectedTransportId, orElse: () => {});
                            transportAmount = (loc['monthly_fee'] as num? ?? 0).toDouble();
                            locationName = loc['location_name'] ?? 'Assigned Area';
                          }
                          if (transportAmount > 0) {
                            initialChargesParams.add({
                              'student_id': studentId,
                              'academic_year_id': ayId,
                              'amount': transportAmount,
                              'fee_type': 'transport',
                              'remarks': 'Monthly Transport Fee for ${DateFormat('MMMM yyyy').format(selectedEnrollmentDate)} ($locationName)'
                            });
                          }
                        }
                        final prevBal = double.tryParse(previousBalanceController.text) ?? 0;
                        if (prevBal > 0) {
                             initialChargesParams.add({'student_id': studentId, 'academic_year_id': ayId, 'amount': prevBal, 'fee_type': 'legacy_balance', 'remarks': 'Previous School Balance'});
                        }
                        final discountAmount = double.tryParse(discountController.text) ?? 0;
                        if (discountAmount > 0) {
                          initialChargesParams.add({'student_id': studentId, 'academic_year_id': ayId, 'amount': -discountAmount, 'fee_type': 'discount', 'remarks': 'Admission Discount Applied'});
                        }

                        if (initialChargesParams.isEmpty) {
                          final proceed = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('No Fees Applied'),
                              content: const Text('No initial charges were found. Continue?'),
                              actions: [
                                TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Enroll Anyway')),
                              ],
                            ),
                          );
                          if (proceed != true) {
                            setDialogState(() => isEnrolling = false);
                            return;
                          }
                        }

                        // 6. Batch Insert Invoices
                        if (initialChargesParams.isNotEmpty) {
                          final monthYear = "${selectedEnrollmentDate.year}-${selectedEnrollmentDate.month.toString().padLeft(2, '0')}-01";
                          double totalInitial = 0;
                          final List<Map<String, dynamic>> invoicesToInsert = [];

                          for (final charge in initialChargesParams) {
                            final amt = charge['amount'] as double;
                            totalInitial += amt;
                            invoicesToInsert.add({
                              'student_id': studentId,
                              'academic_year_id': ayId,
                              'month_year': charge['fee_type'] == 'legacy_balance' ? '2026-01-01' : monthYear,
                              'total_amount': amt,
                              'due_amount': amt,
                              'status': 'unpaid',
                              'fee_type': charge['fee_type'],
                              'remarks': charge['remarks'],
                            });
                          }
                          
                          await _supabase.from('fee_invoices').insert(invoicesToInsert);

                          // Update Student Balance
                          await _supabase.from('students').update({'current_balance': totalInitial}).eq('id', studentId);
                          
                          // 7. Non-blocking Notification
                          unawaited(WhatsAppService().sendEnrollmentUpdate(
                            studentId: studentId,
                            admissionNo: admissionController.text.trim(),
                            className: selectedClass,
                            academicYear: "2026-27", // Simplified or dynamic
                            enrollmentDate: DateFormat('dd MMM yyyy').format(selectedEnrollmentDate),
                          ).catchError((e) {
                            debugPrint('WhatsApp Notification Error: $e');
                            return false;
                          }));

                          // 8. Audit Log
                          await AuditLogRepository().logAction(
                            actionType: 'STUDENT_ENROLLED',
                            moduleName: 'STUDENT_LIST',
                            recordId: studentId,
                            reason: 'New admission: ${nameController.text} (ADM: ${admissionController.text})',
                          );
                        }

                        if (context.mounted) {
                          Navigator.pop(context);
                        }
                      } catch (e) {
                        debugPrint('Enrollment Error: $e');
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: ${e.toString()}')));
                        }
                        setDialogState(() => isEnrolling = false);
                      }
                    },
                  child: isEnrolling 
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    : Text('Enroll Student', style: GoogleFonts.outfit(color: Colors.white)),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDialogField(TextEditingController controller, String label, IconData icon, {bool isPhone = false, Function(String)? onChanged}) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: isPhone ? TextInputType.phone : TextInputType.text,
      style: GoogleFonts.outfit(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.outfit(fontSize: 14),
        prefixIcon: Icon(icon, color: Theme.of(context).colorScheme.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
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
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.groups_rounded, color: Colors.white70, size: 20),
                  const SizedBox(width: 12),
                  // Session Selector
                  Expanded(
                    child: Container(
                      height: 48, // Fixed height to prevent squashing
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white10),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          value: _activeYearId,
                          isExpanded: true,
                          dropdownColor: const Color(0xFF1E110C),
                          hint: Text('Loading...', style: GoogleFonts.outfit(color: Colors.white24, fontSize: 13)),
                          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white24, size: 18),
                          style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                          items: _availableSessions.map((y) => DropdownMenuItem(
                            value: y['id'].toString(),
                            child: Text('Session ${y['year_name']}'),
                          )).toList(),
                          onChanged: (id) {
                            if (id != null) {
                              final session = _availableSessions.firstWhere((y) => y['id'].toString() == id);
                              setState(() {
                                _activeYearId = id;
                                _activeYearName = session['year_name'];
                                _fetchPage(0);
                              });
                            }
                          },
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  // Bulk Reminder Button
                  if (_canEditStudents)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: IconButton(
                        onPressed: _isLoading ? null : _sendBulkReminders,
                        icon: const Icon(Icons.notification_add_rounded, color: Colors.white, size: 20),
                        tooltip: 'Bulk Reminder',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  // Add Student Button
                  if (_canEditStudents)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: IconButton(
                        onPressed: _addStudent,
                        icon: const Icon(Icons.person_add_rounded, color: Colors.white, size: 20),
                        tooltip: 'Enroll New Student',
                        style: IconButton.styleFrom(
                          backgroundColor: Colors.white.withValues(alpha: 0.15),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: _selectedClass,
                        dropdownColor: const Color(0xFF7B2D0C),
                        icon: const Icon(Icons.filter_list_rounded, color: Colors.white, size: 18),
                        style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        items: ['All', ...SchoolConstants.defaultClasses].map((c) => DropdownMenuItem(
                          value: c,
                          child: Text(c),
                        )).toList(),
                        onChanged: (v) {
                          setState(() => _selectedClass = v!);
                          _fetchPage(0);
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                style: GoogleFonts.outfit(color: Colors.white, fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'Search by Name or Admission No...',
                  hintStyle: GoogleFonts.outfit(color: Colors.white60, fontSize: 14),
                  prefixIcon: const Icon(Icons.search_rounded, color: Colors.white, size: 20),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.1),
                  contentPadding: const EdgeInsets.symmetric(vertical: 0),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _activeYearId == null 
            ? const Center(child: CircularProgressIndicator())
            : _isLoadingItems && _items.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _refresh,
                  child: _items.isEmpty
                    ? _buildEmptyState()
                    : ListView.builder(
                        padding: const EdgeInsets.all(20),
                        itemCount: _items.length + (_items.length >= _pageSize ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == _items.length) {
                            return Center(
                              child: TextButton(
                                onPressed: () => _fetchPage(_page + 1),
                                child: Text('Load More Students', style: GoogleFonts.outfit(color: primaryColor)),
                              ),
                            );
                          }
                          final rec = _items[index];
                          return _StudentCard(
                            rec: rec, 
                            primaryColor: primaryColor,
                            onShowID: _showStudentID,
                            onDelete: _canDeleteStudents ? _confirmDelete : null,
                          );
                        },
                      ),
                ),
        ),
      ],
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.person_off_rounded, size: 64, color: Colors.white10),
          const SizedBox(height: 16),
          Text('No students found', style: GoogleFonts.outfit(color: Colors.white24)),
          const SizedBox(height: 24),
          if (_canEditStudents)
            ElevatedButton.icon(
              onPressed: _addStudent,
              icon: const Icon(Icons.add),
              label: Text('Enroll Student', style: GoogleFonts.outfit()),
            ),
        ],
      ),
    );
  }
  


  void _confirmDelete(BuildContext context, Map<String, dynamic> student) {
    if (!_canDeleteStudents) return;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E110C),
        title: Text('Delete Student', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold)),
        content: Text(
          'Are you sure you want to permanently delete ${student['full_name']} from the database? This action cannot be undone and will delete all related records.',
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
                final studentId = student['id'];
                
                // 1. Get the parent_id for cleanup
                final studentData = await Supabase.instance.client
                    .from('students')
                    .select('parent_id')
                    .eq('id', studentId)
                    .maybeSingle();
                final String? parentId = studentData?['parent_id'];

                // 2. Delete dependent records first to handle potential FK constraints
                await Supabase.instance.client.from('student_academic_records').delete().eq('student_id', studentId);
                await Supabase.instance.client.from('fee_invoices').delete().eq('student_id', studentId);
                await Supabase.instance.client.from('fee_payments').delete().eq('student_id', studentId);
                await Supabase.instance.client.from('student_material_allocations').delete().eq('student_id', studentId);
                
                // 3. Finally delete the student
                await Supabase.instance.client.from('students').delete().eq('id', studentId);
                
                // 4. Cleanup Parent if no other children exist
                if (parentId != null) {
                  final otherKids = await Supabase.instance.client
                      .from('students')
                      .select('id')
                      .eq('parent_id', parentId)
                      .maybeSingle();

                  if (otherKids == null) {
                    await Supabase.instance.client.from('parents').delete().eq('id', parentId);
                  }
                }

                // Audit Log
                await AuditLogRepository().logAction(
                  actionType: 'DELETE',
                  moduleName: 'STUDENT_LIST',
                  recordId: studentId,
                  reason: 'Deleted student: ${student['full_name']} and all associated records.',
                );
                
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('${student['full_name']} and all related records deleted.'), backgroundColor: Colors.red),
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
              width: 220,
              height: 220,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: QrImageView(
                data: (student['admission_no']?.toString().isNotEmpty == true) 
                    ? student['admission_no'].toString() 
                    : (student['full_name'] ?? 'Unknown Student'),
                version: QrVersions.auto,
                size: 200.0,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              student['full_name'] ?? 'Unknown Name', 
              style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)
            ),
            Text(
              'ID NO: ${student['admission_no'] ?? 'Pending'}', 
              style: GoogleFonts.outfit(color: Colors.white54, fontSize: 14)
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('Close', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white70)),
          ),
        ],
      ),
    );
  }
}

class _StudentCard extends ConsumerWidget {
  final Map<String, dynamic> rec;
  final Color primaryColor;
  final Function(BuildContext, Map<String, dynamic>) onShowID;
  final Function(BuildContext, Map<String, dynamic>)? onDelete;

  const _StudentCard({
    required this.rec,
    required this.primaryColor,
    required this.onShowID,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = rec['student'] as Map<String, dynamic>?;
    if (s == null) return const SizedBox();
    
    final totalPaid = (rec['total_paid'] as num? ?? 0).toDouble();
    final netBalance = (rec['net_balance'] as num? ?? 0).toDouble();
    void openProfile() {
      ref.read(appNavigationProvider.notifier).navigateTo(
        ViewId.studentProfile,
        arguments: {'studentId': s['id'], 'studentName': s['full_name']},
      );
    }
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompactMobile = constraints.maxWidth < 430;

          if (!isCompactMobile) {
            return ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
              leading: CircleAvatar(
                radius: 24,
                backgroundColor: primaryColor.withValues(alpha: 0.1),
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
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '₹${totalPaid.toStringAsFixed(0)}',
                        style: GoogleFonts.outfit(
                          color: Colors.greenAccent,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'PAID',
                        style: GoogleFonts.outfit(color: Colors.white24, fontSize: 8, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '₹${netBalance.toStringAsFixed(0)}',
                        style: GoogleFonts.outfit(
                          color: netBalance > 0 ? Colors.redAccent : Colors.greenAccent,
                          fontWeight: FontWeight.w900,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'NET BALANCE',
                        style: GoogleFonts.outfit(color: Colors.white24, fontSize: 8, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                      ),
                    ],
                  ),
                  const SizedBox(width: 12),
                  IconButton(
                    icon: Icon(Icons.qr_code_2_rounded, color: primaryColor.withValues(alpha: 0.6)),
                    onPressed: () => onShowID(context, s),
                  ),
                  if (onDelete != null)
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                      onPressed: () => onDelete!(context, s),
                    ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.white12),
                ],
              ),
              onTap: openProfile,
            );
          }

          Widget metricBox({
            required String label,
            required String amount,
            required Color amountColor,
          }) {
            return Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        color: Colors.white24,
                        fontSize: 9,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      amount,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.outfit(
                        color: amountColor,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          Widget metaChip(String text) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withValues(alpha: 0.04)),
              ),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.outfit(
                  color: Colors.white60,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            );
          }

          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: openProfile,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: primaryColor.withValues(alpha: 0.1),
                        child: Text(
                          s['full_name']?[0] ?? 'S',
                          style: GoogleFonts.outfit(color: primaryColor, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s['full_name'] ?? 'No Name',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.outfit(
                                fontWeight: FontWeight.bold,
                                fontSize: 20,
                                color: Colors.white,
                                height: 1.15,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                metaChip('Class ${rec['class_name'] ?? '--'}'),
                                metaChip('ADM: ${s['admission_no'] ?? '--'}'),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            icon: Icon(Icons.qr_code_2_rounded, color: primaryColor.withValues(alpha: 0.72)),
                            onPressed: () => onShowID(context, s),
                          ),
                          if (onDelete != null)
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                              icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                              onPressed: () => onDelete!(context, s),
                            ),
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(Icons.chevron_right_rounded, color: Colors.white12),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      metricBox(
                        label: 'PAID',
                        amount: '₹${totalPaid.toStringAsFixed(0)}',
                        amountColor: Colors.greenAccent,
                      ),
                      const SizedBox(width: 10),
                      metricBox(
                        label: 'NET BALANCE',
                        amount: '₹${netBalance.toStringAsFixed(0)}',
                        amountColor: netBalance > 0 ? Colors.redAccent : Colors.greenAccent,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
