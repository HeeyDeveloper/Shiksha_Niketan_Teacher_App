import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/school_constants.dart';

class StudentPromotionScreen extends StatefulWidget {
  const StudentPromotionScreen({super.key});

  @override
  State<StudentPromotionScreen> createState() => _StudentPromotionScreenState();
}

class _StudentPromotionScreenState extends State<StudentPromotionScreen> {
  final _supabase = Supabase.instance.client;
  String? _fromYearId;
  String? _toYearId;
  String? _selectedClass;
  String? _targetClass;
  List<Map<String, dynamic>> _students = [];
  final List<String> _selectedStudentIds = [];
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Student Promotion', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: primaryColor,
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
      ),
      bottomNavigationBar: _selectedStudentIds.isNotEmpty
          ? _buildPromotionBar(primaryColor)
          : null,
    );
  }

  Widget _buildYearDropdowns() {
    return StreamBuilder(
      stream: _supabase.from('academic_years').stream(primaryKey: ['id']),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const SizedBox();
        final years = snapshot.data!;
        return Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _fromYearId,
                items: years.map((y) => DropdownMenuItem(value: y['id'].toString(), child: Text(y['year_name'], style: const TextStyle(fontSize: 12)))).toList(),
                onChanged: (v) => setState(() { _fromYearId = v; _fetchStudents(); }),
                decoration: _dropdownDecoration('From Year'),
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.arrow_forward_rounded, color: Colors.white70, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                value: _toYearId,
                items: years.map((y) => DropdownMenuItem(value: y['id'].toString(), child: Text(y['year_name'], style: const TextStyle(fontSize: 12)))).toList(),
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
            value: _selectedClass,
            items: SchoolConstants.defaultClasses.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12)))).toList(),
            onChanged: (v) => setState(() { _selectedClass = v; _fetchStudents(); }),
            decoration: _dropdownDecoration('From Class'),
          ),
        ),
        const SizedBox(width: 24),
        Expanded(
          child: DropdownButtonFormField<String>(
            value: _targetClass,
            items: SchoolConstants.defaultClasses.map((c) => DropdownMenuItem(value: c, child: Text(c, style: const TextStyle(fontSize: 12)))).toList(),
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
      fillColor: Colors.black.withOpacity(0.1),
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
          .select('*, students(*)')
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
    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: _students.length,
      itemBuilder: (context, index) {
        final record = _students[index];
        final student = record['students'];
        final isSelected = _selectedStudentIds.contains(student['id']);

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF160D0B),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: isSelected ? Theme.of(context).colorScheme.primary : Colors.white.withOpacity(0.05)),
          ),
          child: CheckboxListTile(
            value: isSelected,
            onChanged: (v) {
              setState(() {
                if (v == true) {
                  _selectedStudentIds.add(student['id']);
                } else {
                  _selectedStudentIds.remove(student['id']);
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
      },
    );
  }

  Widget _buildPromotionBar(Color primaryColor) {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.all(20),
        color: const Color(0xFF160D0B),
        child: ElevatedButton(
          onPressed: _toYearId == null || _targetClass == null ? null : _promoteStudents,
          style: ElevatedButton.styleFrom(
            backgroundColor: primaryColor,
            foregroundColor: Colors.black,
            minimumSize: const Size(double.infinity, 56),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
          child: Text('PROMOTE ${_selectedStudentIds.length} STUDENTS TO $_targetClass', 
            style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        ),
      ),
    );
  }

  Future<void> _promoteStudents() async {
    setState(() => _isLoading = true);
    try {
      final List<Map<String, dynamic>> batch = _selectedStudentIds.map((sid) => {
        'student_id': sid,
        'academic_year_id': _toYearId,
        'class_name': _targetClass,
        'section': 'A', // Default
      }).toList();

      await _supabase.from('student_academic_records').insert(batch);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Successfully promoted ${_selectedStudentIds.length} students to $_targetClass!'), backgroundColor: Colors.green)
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
