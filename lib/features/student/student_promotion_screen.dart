import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../core/constants/school_constants.dart';
import '../../core/utils/stream_resilience.dart';
import '../../data/services/whatsapp_service.dart';
import '../../data/services/access_control_service.dart';


class StudentPromotionScreen extends StatefulWidget {
  final bool showAppBar;
  const StudentPromotionScreen({super.key, this.showAppBar = true});

  @override
  State<StudentPromotionScreen> createState() => _StudentPromotionScreenState();
}

class _StudentPromotionScreenState extends State<StudentPromotionScreen> {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  String? _fromYearId;
  String? _toYearId;
  String? _selectedClass;
  String? _targetClass;
  List<Map<String, dynamic>> _students = [];
  final List<String> _selectedStudentIds = [];
  bool _isLoading = false;
  final String _selectedYearlyCharge = 'readmission'; // Default to re-admission for promotion
  final List<String> _dynamicClasses = List.from(SchoolConstants.defaultClasses);
  final Map<String, bool> _selectedExtraIds = {};

  bool get _canEditStudents => _access.currentUserCanEdit('Students');
  



  @override
  void initState() {
    super.initState();
    _fetchDynamicClasses();
  }

  Future<void> _fetchDynamicClasses() async {
    try {
      final results = await Future.wait([
        _supabase.from('class_fee_config').select('class_name'),
        _supabase.from('class_fee_extras').select().neq('status', 'inactive'),
      ]);

      final configs = results[0] as List;
      final uniqueClasses = configs.map((e) => e['class_name'] as String).where((c) => !c.startsWith('SIZE: ')).toSet();
      
      final extras = List<Map<String, dynamic>>.from(results[1] as List)
          .where((e) => e['item_name'] != null && e['amount'] != null)
          .toList();
      
      setState(() {
        for (var c in uniqueClasses) {
          if (!_dynamicClasses.contains(c)) _dynamicClasses.add(c);
        }
        for (var e in extras) {
          _selectedExtraIds[e['id'].toString()] = false; // Unselected by default
        }
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final body = Column(
        children: [
          Container(
            padding: const EdgeInsets.all(24),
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
                _buildYearDropdowns(),
                const SizedBox(height: 16),
                _buildClassDropdowns(),
              ],
            ),
          ),
          Expanded(
            child: _students.isEmpty
                ? _buildEmptyState()
                : _buildStudentList(),
          ),
        ],
      );

    return Scaffold(
      appBar: widget.showAppBar 
          ? AppBar(title: Text('Student Promotion', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)))
          : null,
      body: body,
      bottomNavigationBar: _selectedStudentIds.isNotEmpty
          ? _buildPromotionBar(primaryColor)
          : null,
    );
  }

  Widget _buildYearDropdowns() {
    return StreamBuilder(
      stream: (_supabase.from('academic_years').stream(primaryKey: ['id']) as Stream).appResilientStream(debugLabel: 'AcademicYearsPromotion'),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        final years = snapshot.data!;
        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                dropdownColor: const Color(0xFF2A0C03),
                style: const TextStyle(color: Colors.white, fontSize: 11),
                initialValue: _fromYearId,
                items: List<DropdownMenuItem<String>>.from(years.map((y) => DropdownMenuItem(value: y['id'].toString(), child: Text(y['year_name'], style: const TextStyle(color: Colors.white, fontSize: 11))))),
                onChanged: (v) => setState(() { _fromYearId = v; _fetchStudents(); }),
                decoration: _dropdownDecoration('From Year'),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: const Icon(Icons.arrow_forward_rounded, color: Colors.white70, size: 14),
            ),
            Expanded(
              child: DropdownButtonFormField<String>(
                dropdownColor: const Color(0xFF2A0C03),
                style: const TextStyle(color: Colors.white, fontSize: 11),
                initialValue: _toYearId,
                items: List<DropdownMenuItem<String>>.from(years.map((y) => DropdownMenuItem(value: y['id'].toString(), child: Text(y['year_name'], style: const TextStyle(color: Colors.white, fontSize: 11))))),
                onChanged: (v) => setState(() => _toYearId = v),
                decoration: _dropdownDecoration('To Year'),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildClassDropdowns() {
    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            dropdownColor: const Color(0xFF2A0C03),
            style: const TextStyle(color: Colors.white, fontSize: 11),
            initialValue: _selectedClass,
            items: _dynamicClasses.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(color: Colors.white, fontSize: 11)))).toList(),
            onChanged: (v) => setState(() { _selectedClass = v; _fetchStudents(); }),
            decoration: _dropdownDecoration('From Class'),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: DropdownButtonFormField<String>(
            dropdownColor: const Color(0xFF2A0C03),
            style: const TextStyle(color: Colors.white, fontSize: 11),
            initialValue: _targetClass,
            items: _dynamicClasses.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(color: Colors.white, fontSize: 11)))).toList(),
            onChanged: (v) => setState(() => _targetClass = v),
            decoration: _dropdownDecoration('To Class'),
          ),
        ),
      ],
    );
  }

  InputDecoration _dropdownDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70, fontSize: 10),
      filled: true,
      fillColor: Colors.black.withValues(alpha: 0.1),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    );
  }

  Future<void> _fetchStudents() async {
    if (_fromYearId == null || _selectedClass == null) return;
    
    setState(() => _isLoading = true);
    try {
      final data = await _supabase
          .from('student_academic_records')
          .select('*, students(*, parents(*))')
          .eq('academic_year_id', _fromYearId!)
          .eq('class_name', _selectedClass!);

      
      setState(() {
        _students = List<Map<String, dynamic>>.from(data);
        _isLoading = false;
        _selectedStudentIds.clear();
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.school_outlined, size: 64, color: Colors.white12),
          const SizedBox(height: 16),
          Text(_isLoading ? 'Searching students...' : 'Select criteria to filter students', 
            style: GoogleFonts.outfit(color: Colors.white24)),
        ],
      ),
    );
  }

  Widget _buildStudentList() {
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
      children: [
        // Select All Header
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Checkbox(
                  value: _students.isNotEmpty && _selectedStudentIds.length == _students.length,
                  onChanged: !_canEditStudents ? null : (v) {
                    setState(() {
                      if (v == true) {
                        _selectedStudentIds.addAll(_students.map((s) => s['students']['id'].toString()));
                      } else {
                        _selectedStudentIds.clear();
                      }
                    });
                  },
                  activeColor: Theme.of(context).colorScheme.primary,
                  checkColor: Colors.black,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Select All Students', 
                  style: GoogleFonts.outfit(color: Colors.white70, fontWeight: FontWeight.bold, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text('${_selectedStudentIds.length} Selected', 
                style: GoogleFonts.outfit(color: Theme.of(context).colorScheme.primary, fontSize: 11),
              ),
            ],
          ),
        ),
        ...List.generate(_students.length, (index) {
          final record = _students[index];
          final student = record['students'];
          final isSelected = _selectedStudentIds.contains(student['id'].toString());

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF160D0B),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isSelected ? Theme.of(context).colorScheme.primary : Colors.white.withValues(alpha: 0.05)),
          ),
          child: CheckboxListTile(
	            value: isSelected,
	            onChanged: !_canEditStudents ? null : (v) {
	              setState(() {
	                if (v == true) {
                  _selectedStudentIds.add(student['id'].toString());
                } else {
                  _selectedStudentIds.remove(student['id'].toString());
                }
              });
            },
            title: Text(student['full_name'], style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
            subtitle: Text('ID: ${student['admission_no']}', style: GoogleFonts.outfit(fontSize: 12, color: Colors.white38)),
            activeColor: Theme.of(context).colorScheme.primary,
            checkColor: Colors.black,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        );
      }),
      ],
    );
  }

  Widget _buildPromotionBar(Color primaryColor) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Color(0xFF160D0B),
          border: Border(top: BorderSide(color: Colors.white12)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 12),
            ElevatedButton(
	              onPressed: (!_canEditStudents || _toYearId == null || _targetClass == null)
	                  ? null
	                  : _promoteStudents,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                foregroundColor: Colors.black,
                minimumSize: const Size(double.infinity, 56),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              ),
              child: Text('PROMOTE ${_selectedStudentIds.length} STUDENTS TO $_targetClass', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

	  Future<void> _promoteStudents() async {
	    if (!_canEditStudents) return;
	    setState(() => _isLoading = true);
    final whatsappService = WhatsAppService();
    int successCount = 0;

    try {
      final classFee = await _supabase.from('class_fee_config')
          .select('annual_charge, readmission_charge, book_charge, monthly_tuition')
          .eq('academic_year_id', _toYearId!)
          .eq('class_name', _targetClass!)
          .maybeSingle();

      int startMonth = 4; // Default to April
      try {
        final settings = await _supabase.from('school_settings').select('value').eq('id', 'academic_start_month').maybeSingle();
        if (settings != null) startMonth = int.tryParse(settings['value'].toString()) ?? 4;
      } catch (_) {}

      final ayId = _toYearId!;
      final yearlyChargeType = _selectedYearlyCharge;
      final yearlyAmount = yearlyChargeType == 'readmission' 
          ? (classFee?['readmission_charge'] as num? ?? 0).toDouble()
          : yearlyChargeType == 'annual' 
              ? (classFee?['annual_charge'] as num? ?? 0).toDouble()
              : 0.0;
      
      final bookAmount = (classFee?['book_charge'] as num? ?? 0).toDouble();
      final tuitionAmount = (classFee?['monthly_tuition'] as num? ?? 0).toDouble();

      final yearData = await _supabase.from('academic_years').select('year_name').eq('id', ayId).single();
      final yearName = yearData['year_name'].toString();
      final yearParts = yearName.split('-');
      final startYear = yearParts[0].trim();
      final monthYear = "$startYear-${startMonth.toString().padLeft(2, '0')}-01";

      for (final studentId in _selectedStudentIds) {
        final record = _students.firstWhere((s) => s['students']['id'].toString() == studentId);
        final student = record['students'];
        
        // 1. Create Academic Record
        await _supabase.from('student_academic_records').insert({
          'student_id': studentId,
          'academic_year_id': _toYearId,
          'class_name': _targetClass,
          'section': 'A',
          'status': 'active',
        });

        // 3. Generate Invoices
        final List<Map<String, dynamic>> invoices = [];
        
        if (yearlyAmount > 0 && yearlyChargeType != 'none') {
          invoices.add({
            'student_id': studentId,
            'academic_year_id': ayId,
            'month_year': monthYear,
            'total_amount': yearlyAmount,
            'due_amount': yearlyAmount,
            'status': 'unpaid',
            'fee_type': yearlyChargeType,
            'remarks': yearlyChargeType == 'readmission' ? 'Re-admission Charge' : 'One-time Annual Charge',
          });
        }

        if (bookAmount > 0) {
          invoices.add({
            'student_id': studentId,
            'academic_year_id': ayId,
            'month_year': monthYear,
            'total_amount': bookAmount,
            'due_amount': bookAmount,
            'status': 'unpaid',
            'fee_type': 'books',
            'remarks': 'Book Charge for $_targetClass',
          });
        }

        if (tuitionAmount > 0) {
          invoices.add({
            'student_id': studentId,
            'academic_year_id': ayId,
            'month_year': monthYear,
            'total_amount': tuitionAmount,
            'due_amount': tuitionAmount,
            'status': 'unpaid',
            'fee_type': 'tuition',
            'remarks': 'Tuition Fee for ${DateFormat('MMMM yyyy').format(DateTime.parse(monthYear))}',
          });
        }

        if (invoices.isNotEmpty) {
          await _supabase.from('fee_invoices').insert(invoices);
        }

        // 4. Send WhatsApp Notification
        try {
          final dynamic rawParent = student['parents'];
          final Map<String, dynamic>? parentMap = (rawParent is List && rawParent.isNotEmpty) 
              ? rawParent[0] as Map<String, dynamic>
              : (rawParent is Map<String, dynamic> ? rawParent : null);
          
          final parentPhone = parentMap != null ? parentMap['phone_number'] : student['contact_no'];
          if (parentPhone != null) {
            // Calculate fee details for the promotion template
            final newCharges = invoices.map((inv) => '${inv['remarks'] ?? 'Fee'}: \u20b9${inv['total_amount']}').join(', ');
            final totalCharge = invoices.fold<double>(0, (sum, inv) => sum + ((inv['total_amount'] as num?)?.toDouble() ?? 0));

            await whatsappService.sendStudentPromotionAlert(
              studentId: student['id'],
              studentName: student['full_name'],
              academicYear: yearName,
              className: _targetClass ?? '',
              feeDetails: newCharges.isNotEmpty ? newCharges : 'New session charges will be applied.',
              totalAmount: '\u20b9${totalCharge.toStringAsFixed(0)}',
              toPhone: parentPhone.toString(),
            );
          }
        } catch (_) {}
        
        successCount++;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Successfully promoted $successCount students to $_targetClass!'), backgroundColor: Colors.green)
        );
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

}
