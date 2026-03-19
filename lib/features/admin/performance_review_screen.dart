// ignore_for_file: curly_braces_in_flow_control_structures, unawaited_futures

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../data/services/access_control_service.dart';
import './performance_analytics_screen.dart';

class PerformanceReviewScreen extends StatefulWidget {
  final bool showAppBar;
  const PerformanceReviewScreen({super.key, this.showAppBar = true});

  @override
  State<PerformanceReviewScreen> createState() => _PerformanceReviewScreenState();
}

class _PerformanceReviewScreenState extends State<PerformanceReviewScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  bool _isLoading = false;
  List<Map<String, dynamic>> _teachers = [];
  List<Map<String, dynamic>> _academicYears = [];
  List<Map<String, dynamic>> _reviews = [];
  int _rating = 0;
  int _maxStars = 5;
  final _notesController = TextEditingController();
  
  String? _selectedTeacherId;
  String? _selectedYearId;
  Map<String, dynamic> _attendanceStats = {'percentage': 0.0, 'lateCount': 0};
  Map<String, String> _paidLeaves = {}; // leave_type -> salary_deduction_rule
  String _suggestedRatingLabel = '';

  bool get _canEditStaffIntel => _access.currentUserCanEdit('Staff Intel');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadInitialData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      final teachersData = await _supabase.from('profiles').select('id, full_name, employee_id, basic_salary').neq('role', 'admin').order('full_name');
      final yearsData = await _supabase.from('academic_years').select('id, year_name, start_date, end_date').order('start_date', ascending: false);
      
      // Fetch max stars from rules
      final rulesRes = await _supabase.from('performance_increment_rules').select('star_rating');
      int maxFromRules = 5;
      if (rulesRes.isNotEmpty) {
        maxFromRules = rulesRes.map((r) => r['star_rating'] as int).reduce((a, b) => a > b ? a : b);
      }
      
      // Fetch leave policies
      final policies = await _supabase.from('leave_policy_configuration').select('leave_type, salary_deduction_rule');
      final paidMap = {
        for (var p in policies) 
          p['leave_type'] as String: p['salary_deduction_rule'] as String
      };

      setState(() {
        _teachers = List<Map<String, dynamic>>.from(teachersData);
        _academicYears = List<Map<String, dynamic>>.from(yearsData);
        _maxStars = maxFromRules;
        _paidLeaves = paidMap;
        if (_academicYears.isNotEmpty) {
          _selectedYearId = _academicYears.first['id'];
        }
      });
      _loadReviews();
    } catch (e) {
      debugPrint('Error loading initial data: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchAttendanceStats(String teacherId, String yearId) async {
    try {
      final year = _academicYears.firstWhere((y) => y['id'] == yearId);
      final startDate = year['start_date'];
      final endDate = year['end_date'];

      final attendance = await _supabase.from('attendance')
          .select('status, leave_type')
          .eq('user_id', teacherId)
          .gte('date', startDate)
          .lte('date', endDate);

      int total = attendance.length;
      int present = attendance.where((a) {
        final status = a['status'];
        final lType = a['leave_type'];
        // Count as present if: status is 'present', 'late', or if it's an 'absent' marked with a 'paid' leave type
        if (status == 'present' || status == 'late') return true;
        if (status == 'absent' && lType != null && _paidLeaves[lType] == 'paid') return true;
        return false;
      }).length;
      int lateCount = attendance.where((a) => a['status'] == 'late').length;
      double percentage = total > 0 ? (present / total) * 100 : 0.0;

      // Suggest Rating based on thresholds
      int suggested = 1;
      final rules = await _supabase.from('attendance_rating_rules').select().order('min_attendance_percentage', ascending: false);
      for (var rule in rules) {
        if (percentage >= rule['min_attendance_percentage']) {
          suggested = rule['suggested_star_rating'];
          break;
        }
      }

      // Late Penalty Logic
      if (lateCount > 30) {
        suggested -= 2;
      } else if (lateCount > 15) suggested -= 1;
      if (suggested < 1) suggested = 1;

      setState(() {
        _attendanceStats = {'percentage': percentage, 'lateCount': lateCount};
        _rating = suggested; // Auto-suggest
        _suggestedRatingLabel = 'Suggestion: $suggested Stars (Based on ${percentage.toStringAsFixed(1)}% Attendance & $lateCount Lates)';
      });
    } catch (e) {
      debugPrint('Error fetching stats: $e');
    }
  }

  Future<void> _loadReviews() async {
    if (_selectedYearId == null) return;
    try {
      final data = await _supabase
          .from('performance_reviews')
          .select('*, profiles!user_id(full_name, employee_id)')
          .eq('academic_year_id', _selectedYearId!);
      setState(() => _reviews = List<Map<String, dynamic>>.from(data));
    } catch (e) {
      debugPrint('Error loading reviews: $e');
    }
  }

  Future<void> _submitReview() async {
    if (!_canEditStaffIntel) return;
    if (_selectedTeacherId == null || _selectedYearId == null || _rating == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select teacher, year and rating')));
      return;
    }

    setState(() => _isLoading = true);
    try {
      final teacher = _teachers.firstWhere((t) => t['id'] == _selectedTeacherId);
      final prevSalary = (teacher['basic_salary'] ?? 0) as num;

      // Fetch rule
      final ruleRes = await _supabase.from('performance_increment_rules').select().eq('star_rating', _rating).maybeSingle();
      
      double incAmount = 0;
      String incType = 'percentage';
      double incValue = 0;

      if (ruleRes != null) {
        incType = ruleRes['increment_mode'];
        incValue = (ruleRes['increment_value'] as num).toDouble();
        incAmount = incType == 'percentage' ? (prevSalary * incValue / 100) : incValue;
      }

      final newSalary = prevSalary + incAmount;

      // 1. Save Review with Salary Details
      final reviewRes = await _supabase.from('performance_reviews').upsert({
        'user_id': _selectedTeacherId,
        'academic_year_id': _selectedYearId,
        'rating': _rating,
        'notes': _notesController.text,
        'reviewed_by': _supabase.auth.currentUser?.id,
        'reviewed_at': DateTime.now().toIso8601String(),
        'previous_salary': prevSalary,
        'increment_type': incType,
        'increment_value': incValue,
        'increment_amount': incAmount,
        'new_salary': newSalary,
        'increment_applied': true,
      }).select().single();

      // 2. Add to Salary History
      await _supabase.from('staff_salary_history').insert({
        'staff_id': _selectedTeacherId,
        'academic_year_id': _selectedYearId,
        'previous_salary': prevSalary,
        'increment_amount': incAmount,
        'new_salary': newSalary,
        'increment_reason': 'Annual Performance Review (Rating: $_rating)',
        'review_reference_id': reviewRes['id'],
      });

      // 3. Update Profile Basic Salary
      await _supabase.from('profiles').update({'basic_salary': newSalary}).eq('id', _selectedTeacherId!);

      _notesController.clear();
      _rating = 0;
      _selectedTeacherId = null;
      _suggestedRatingLabel = '';
      
      await _loadReviews();
      await _loadInitialData(); // Refresh teachers list with new salaries
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Review & Increment applied successfully!'), backgroundColor: Colors.green));
      }
    } catch (e) {
      debugPrint('Error submitting review: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Submission failed: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final reviewContent = SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildReviewForm(primaryColor),
          const SizedBox(height: 30),
          Text(
            'Past Performance Records',
            style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white),
          ),
          const SizedBox(height: 15),
          _buildReviewsList(),
        ],
      ),
    );

    final tabs = [
      const Tab(text: 'Review Form'),
      const Tab(text: 'Power Analytics'),
    ];

    final children = [
      reviewContent,
      const PerformanceAnalyticsScreen(showAppBar: false),
    ];

    return Column(
      children: [
        TabBar(
          controller: _tabController,
          indicatorColor: primaryColor,
          labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: tabs,
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: children,
          ),
        ),
      ],
    );
  }

  Widget _buildReviewForm(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('New Performance Review', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: primaryColor)),
          const SizedBox(height: 20),
          DropdownButtonFormField<String>(
            initialValue: _selectedTeacherId,
            dropdownColor: const Color(0xFF1E1E24),
            style: const TextStyle(color: Colors.white),
            decoration: _inputDecoration('Select Staff member'),
            items: _teachers.map((t) => DropdownMenuItem(value: t['id'] as String, child: Text(t['full_name']))).toList(),
            onChanged: !_canEditStaffIntel ? null : (v) {
              setState(() => _selectedTeacherId = v);
              if (v != null && _selectedYearId != null) _fetchAttendanceStats(v, _selectedYearId!);
            },
          ),
          const SizedBox(height: 15),
          DropdownButtonFormField<String>(
            initialValue: _selectedYearId,
            dropdownColor: const Color(0xFF1E1E24),
            style: const TextStyle(color: Colors.white),
            decoration: _inputDecoration('Academic Year'),
            items: _academicYears.map((y) => DropdownMenuItem(value: y['id'] as String, child: Text(y['year_name']))).toList(),
            onChanged: !_canEditStaffIntel ? null : (v) {
              setState(() => _selectedYearId = v);
              _loadReviews();
              if (_selectedTeacherId != null && v != null) _fetchAttendanceStats(_selectedTeacherId!, v);
            },
          ),
          const SizedBox(height: 20),
          if (_selectedTeacherId != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.blue.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _statItem('Attendance', '${_attendanceStats['percentage'].toStringAsFixed(1)}%'),
                  _statItem('Lates', '${_attendanceStats['lateCount']}'),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Center(child: Text(_suggestedRatingLabel, style: GoogleFonts.outfit(color: Colors.amber, fontSize: 11, fontWeight: FontWeight.w600))),
            const SizedBox(height: 10),
          ],
          Text('Manual Rating Override', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12)),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: List.generate(_maxStars, (index) => IconButton(
              icon: Icon(
                index < _rating ? Icons.star_rounded : Icons.star_outline_rounded,
                color: index < _rating ? Colors.amber : Colors.white24,
                size: 32,
              ),
              onPressed: _canEditStaffIntel ? () => setState(() => _rating = index + 1) : null,
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(),
              padding: const EdgeInsets.all(4),
            )),
          ),
          const SizedBox(height: 15),
          TextField(
            controller: _notesController,
            enabled: _canEditStaffIntel,
            maxLines: 3,
            style: const TextStyle(color: Colors.white),
            decoration: _inputDecoration('Performance Notes / Annual Review Summary'),
          ),
          const SizedBox(height: 20),
          _buildIncrementPreview(primaryColor),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryColor,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: (!_canEditStaffIntel || _isLoading) ? null : _submitReview,
              child: _isLoading 
                  ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                  : Text('Finalize Review & Apply Increment', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statItem(String label, String value) {
    return Column(
      children: [
        Text(label, style: GoogleFonts.outfit(color: Colors.white54, fontSize: 10)),
        Text(value, style: GoogleFonts.outfit(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildIncrementPreview(Color primaryColor) {
    if (_selectedTeacherId == null || _rating == 0) return const SizedBox();
    
    final teacher = _teachers.firstWhere((t) => t['id'] == _selectedTeacherId);
    final basicSalary = (teacher['basic_salary'] ?? 0) as num;
    
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _supabase.from('performance_increment_rules').select().eq('star_rating', _rating),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.isEmpty) return const SizedBox();
        final rule = snapshot.data!.first;
        final mode = rule['increment_mode'];
        final val = rule['increment_value'] as num;
        
        double amount = mode == 'percentage' ? (basicSalary * val / 100) : val.toDouble();
        double newSalary = basicSalary + amount;

        return Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.green.withValues(alpha: 0.2))),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Current Salary', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
                  Text('₹${basicSalary.toStringAsFixed(0)}', style: GoogleFonts.outfit(color: Colors.white)),
                ],
              ),
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Increment (${mode == 'percentage' ? '$val%' : 'Fixed'})', style: GoogleFonts.outfit(color: Colors.greenAccent, fontSize: 12, fontWeight: FontWeight.bold)),
                  Text('+ ₹${amount.toStringAsFixed(0)}', style: GoogleFonts.outfit(color: Colors.greenAccent, fontWeight: FontWeight.bold)),
                ],
              ),
              const Divider(color: Colors.white10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('New Salary', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
                  Text('₹${newSalary.toStringAsFixed(0)}', style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildReviewsList() {
    if (_reviews.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.02), borderRadius: BorderRadius.circular(20)),
        child: Center(child: Text('No reviews for this academic year.', style: GoogleFonts.outfit(color: Colors.white38))),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: _reviews.length,
      itemBuilder: (context, index) {
        final r = _reviews[index];
        final profile = r['profiles'] as Map<String, dynamic>;
        final rating = r['rating'] as int;
        
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(profile['full_name'] ?? 'Unknown Staff', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
                  Row(
                    children: List.generate(5, (i) => Icon(
                      i < rating ? Icons.star_rounded : Icons.star_outline_rounded,
                      color: i < rating ? Colors.amber : Colors.white10,
                      size: 16,
                    )),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(r['notes'] ?? 'No notes provided', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
              const SizedBox(height: 10),
              Text(
                'Reviewed at: ${DateFormat('dd MMM yyyy').format(DateTime.parse(r['reviewed_at']))}',
                style: GoogleFonts.outfit(color: Colors.white24, fontSize: 11),
              ),
            ],
          ),
        );
      },
    );
  }

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white38),
      filled: true,
      fillColor: Colors.black26,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    );
  }
}
