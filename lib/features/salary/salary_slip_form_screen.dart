// ignore_for_file: deprecated_member_use, unnecessary_cast, unused_import

import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:open_filex/open_filex.dart';
import 'package:shiksha_niketan/data/services/salary/salary_providers.dart';
import 'package:shiksha_niketan/core/utils/result.dart';
import 'package:shiksha_niketan/data/models/domain/salary_domain.dart';
import '../../data/repositories/salary_slip_repository.dart';
import '../../data/repositories/salary_repository.dart';
import '../../data/repositories/audit_log_repository.dart';
import '../../data/services/pdf_service.dart';
import '../../data/services/school_settings_service.dart';
import '../../data/services/whatsapp_service.dart';
import '../../data/services/notification_service.dart';
import '../../data/services/access_control_service.dart';

class SalarySlipFormScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const SalarySlipFormScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<SalarySlipFormScreen> createState() => _SalarySlipFormScreenState();
}

class _SalarySlipFormScreenState extends ConsumerState<SalarySlipFormScreen> {
  final _supabase = Supabase.instance.client;
  final _repository = SalarySlipRepository();
  final _pdfService = PdfService();
  final _whatsappService = WhatsAppService();
  final _access = AccessControlService();

  String? _selectedTeacherId;
  String? _selectedTeacherName;
  bool _isLocked = false;        // Salary finalized/locked flag

  final DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  // End date is today if we're in the current month, otherwise end of that month
  DateTime get _endDate {
    final now = DateTime.now();
    if (_startDate.year == now.year && _startDate.month == now.month) {
      return DateTime(now.year, now.month, now.day); // today
    }
    return DateTime(_startDate.year, _startDate.month + 1, 0); // last day of month
  }

  // Salary type
  String _salaryType = 'monthly'; // monthly, daily, hourly

  final _basicSalaryController    = TextEditingController(text: '0');
  final _referredStudentsController= TextEditingController(text: '0');
  final _workingDaysController    = TextEditingController(text: '30');
  final _paidLeavesController     = TextEditingController(text: '0');
  final _unpaidLeavesController   = TextEditingController(text: '0');
  final _advanceMoneyController   = TextEditingController(text: '0');
  final _bonusController          = TextEditingController(text: '0');
  final _miscellaneousController  = TextEditingController(text: '0');

  List<SalaryLineItem> _additionalDeductions = [];
  bool _isLoading = false;

  // --- History Tab State ---
  String? _historyTeacherId;
  String? _historyAcademicYearId;
  int? _historyMonth; // 1-12
  List<Map<String, dynamic>> _academicYears = [];
  List<SalarySlipModel> _historySlips = [];
  bool _isHistoryLoading = false;
  late final Stream<List<Map<String, dynamic>>> _teachersStream;

  // Calculated
  double _incentiveAmount = 0;
  double _leaveDeduction  = 0;
  double _totalEarnings   = 0;
  double _totalDeductions = 0;
  double _netPay          = 0;

  bool get _canEditStaffFinances => _access.currentUserCanEdit('Staff Finances');
  bool get _canDeleteStaffFinances => _access.currentUserCanDelete('Staff Finances');

  // ── Gradients ──────────────────────────────────────────────────────────────
  static const _headerGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
  );
  static const _cardGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
  );

  @override
  void initState() {
    super.initState();
    _teachersStream = _supabase
        .from('profiles')
        .stream(primaryKey: ['id'])
        .neq('role', 'admin')
        .asBroadcastStream();
    for (final c in [_basicSalaryController, _referredStudentsController,
        _unpaidLeavesController,
        _advanceMoneyController, _bonusController, _miscellaneousController]) {
      c.addListener(_calculateResults);
    }
    _workingDaysController.addListener(_onWorkingDaysChanged);
    _fetchAcademicYears();
  }

  Future<void> _fetchAcademicYears() async {
    try {
      final data = await _supabase.from('academic_years').select('id, start_date, end_date, is_active').order('start_date', ascending: false);
      if (!mounted) return;
      setState(() {
        _academicYears = List<Map<String, dynamic>>.from(data);
        if (_academicYears.isNotEmpty) {
          // Default to the ACTIVE year if found, else fallback to the first (most recent)
          final activeYear = _academicYears.firstWhere(
            (y) => y['is_active'] == true,
            orElse: () => _academicYears.first,
          );
          _historyAcademicYearId = activeYear['id'].toString();
        }
      });
    } catch (e) {
      debugPrint('Error fetching academic years: $e');
    }
  }

  Future<void> _fetchHistory() async {
    if (_historyTeacherId == null || _historyAcademicYearId == null) {
       ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select both Teacher and Academic Year')));
       return;
    }

    setState(() => _isHistoryLoading = true);
    try {
      final selectedYear = _academicYears.firstWhere(
        (y) => y['id']?.toString() == _historyAcademicYearId,
      );
      final startRange = selectedYear['start_date'];
      final endRange = selectedYear['end_date'];

      var slips = await _repository.fetchSlipsByYear(_historyTeacherId!, startRange, endRange);
      
      if (_historyMonth != null) {
        slips = slips.where((s) => s.payPeriod.startDate.month == _historyMonth).toList();
      }

      setState(() => _historySlips = slips);
    } catch (e) {
      debugPrint('Error fetching history: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('History fetch failed: $e')));
    } finally {
      if (mounted) setState(() => _isHistoryLoading = false);
    }
  }

  String _academicYearLabel(Map<String, dynamic> year) {
    final explicitLabel = (year['year_name'] ?? year['name'] ?? '').toString().trim();
    if (explicitLabel.isNotEmpty && explicitLabel.toLowerCase() != 'null') {
      return explicitLabel;
    }

    final startRaw = year['start_date']?.toString();
    final endRaw = year['end_date']?.toString();
    if (startRaw == null || endRaw == null) {
      return 'Academic Year';
    }

    try {
      final start = DateTime.parse(startRaw);
      final end = DateTime.parse(endRaw);
      return '${start.year}-${end.year}';
    } catch (_) {
      return '$startRaw - $endRaw';
    }
  }

  @override
  void dispose() {
    _workingDaysController.removeListener(_onWorkingDaysChanged);
    for (final c in [_basicSalaryController, _referredStudentsController,
        _workingDaysController, _paidLeavesController, _unpaidLeavesController,
        _advanceMoneyController, _bonusController, _miscellaneousController]) {
      c.dispose();
    }
    super.dispose();
  }

  // State for raw un-prorated base salary
  double _profileBaseSalary = 0.0;
  int _daysInMonth = 30;

  void _calculateResults() {
    final workingDays= int.tryParse(_workingDaysController.text) ?? 1;
    
    // ONLY OVERRIDE the calculation if the user hasn't manually typed a completely different custom basic salary
    // For simplicity, we just use the controller text unless it's way off, but the safest way
    // is to always respect the controller if the user edits it. 
    // To implement "if admin changes 30 to 10, auto recalculate 10 days of salary", we WILL overwrite the controller
    // but we must carefully avoid loopbacks. 
    
    // Let's use the explicit value in the controller for all math so the user's explicit edits are always what we save.
    final basic      = double.tryParse(_basicSalaryController.text) ?? 0;
    final referred   = int.tryParse(_referredStudentsController.text) ?? 0;
    
    final unpaid     = double.tryParse(_unpaidLeavesController.text) ?? 0.0;
    final advance    = double.tryParse(_advanceMoneyController.text) ?? 0;
    final bonus      = double.tryParse(_bonusController.text) ?? 0;
    final misc       = double.tryParse(_miscellaneousController.text) ?? 0;

    _incentiveAmount = referred * 500.0;
    
    // Daily rate for leave deduction is always based on the explicit basic salary / explicit working days
    final daily      = workingDays > 0 ? basic / workingDays : 0.0;
    _leaveDeduction  = daily * unpaid;

    double additionalEarningsTotal = 0;
    double additionalDeductionsTotal = 0;
    
    for (var d in _additionalDeductions) { 
      if (d.category.toLowerCase().contains('addition') || d.category.toLowerCase().contains('refund')) {
        additionalEarningsTotal += d.amount;
      } else {
        additionalDeductionsTotal += d.amount;
      }
    }

    _totalEarnings   = basic + _incentiveAmount + bonus + additionalEarningsTotal;
    _totalDeductions = advance + misc + _leaveDeduction + additionalDeductionsTotal;
    _netPay          = _totalEarnings - _totalDeductions;

    if (mounted) setState(() {});
  }
  
  void _onWorkingDaysChanged() {
      // ONLY trigger when working days changes explicitly.
      final workingDays= int.tryParse(_workingDaysController.text) ?? 1;
      if (workingDays < _daysInMonth && _daysInMonth > 0) {
         double proratedBasic = (_profileBaseSalary / _daysInMonth) * workingDays;
         _basicSalaryController.text = proratedBasic.toStringAsFixed(0);
      } else {
         _basicSalaryController.text = _profileBaseSalary.toStringAsFixed(0);
      }
      // ONLY trigger a direct internal calculate without setting state continuously if needed, 
      // but since calculateResults does setState, we let it run.
      _calculateResults();
  }

  /// Auto-populate fields when a teacher is selected
  Future<void> _onTeacherSelected(String teacherId, List teachers) async {
    final teacherProfile = teachers.firstWhere((t) => t['id'] == teacherId);
    
    setState(() {
      _selectedTeacherId = teacherId;
      _selectedTeacherName = teacherProfile['full_name'];
      _isLoading = true;
      _isLocked = false;
      _additionalDeductions = [];
      
      // Clear previous inputs to avoid stale data display
      _basicSalaryController.text = '0';
      _paidLeavesController.text = '0';
      _unpaidLeavesController.text = '0';
      _workingDaysController.text = '30';
      _advanceMoneyController.text = '0';
      _bonusController.text = '0';
      _miscellaneousController.text = '0';
    });

    try {
      final startStr = DateFormat('yyyy-MM-dd').format(_startDate);
      final endStr = DateFormat('yyyy-MM-dd').format(_endDate);

      // --- Check for Approved Resignation (LWD) ---
      DateTime? lwd;
      try {
        final res = await _supabase
            .from('resignations')
            .select('last_working_day')
            .eq('user_id', teacherId)
            .eq('status', 'approved')
            .order('created_at', ascending: false)
            .limit(1)
            .maybeSingle();
        if (res != null) {
          lwd = DateTime.parse(res['last_working_day']);
        }
      } catch (e) {
        debugPrint('LWD fetch failed: $e');
      }

      // 1. Get Profile Data (From the already fetched list)
      double profileBasic = (teacherProfile['basic_salary'] as num?)?.toDouble() ?? 
                            (teacherProfile['base_salary'] as num?)?.toDouble() ?? 
                            (teacherProfile['salary'] as num?)?.toDouble() ?? 0.0;
      _profileBaseSalary = profileBasic;
      
      // If still 0, try a quick fresh fetch
      if (_profileBaseSalary == 0) {
        try {
          final fresh = await _supabase.from('profiles')
              .select('basic_salary, base_salary, salary')
              .eq('id', teacherId)
              .maybeSingle();
          if (fresh != null) {
            _profileBaseSalary = (fresh['basic_salary'] as num?)?.toDouble() ?? 
                                 (fresh['base_salary'] as num?)?.toDouble() ?? 
                                 (fresh['salary'] as num?)?.toDouble() ?? 0.0;
          }
        } catch (_) {}
      }

      if (_profileBaseSalary == 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Note: No basic salary found for $_selectedTeacherName in database.'),
            backgroundColor: Colors.orange,
          ),
        );
      }

      // 2. Check for existing Salary Slip for this teacher/month
      try {
        final existingSlip = await _supabase.from('salary_slips')
            .select('id, basic_salary, start_date, employee_id, salary_earnings(id, category, amount), salary_deductions(id, category, amount)')
            .eq('employee_id', teacherId)
            .eq('start_date', startStr)
            .maybeSingle();

        if (existingSlip != null) {
          _isLocked = true; // Block edits for already generated slips
          
          _basicSalaryController.text = (existingSlip['basic_salary'] as num?)?.toStringAsFixed(0) ?? _profileBaseSalary.toStringAsFixed(0);
        }
      } catch (e) {
        debugPrint('Existing slip check failed: $e');
      }

      if (_isLocked) {
        setState(() => _isLoading = false);
        return;
      }


      double attendanceAbsences = 0;
      int paidLeavesCount = 0; // Legacy display only
      Map<String, dynamic>? savedMeta;

      try {
        final salaryService = ref.read(salaryServiceProvider);
        final result = await salaryService.generateMonthlySalary(teacherId, _startDate.year, _startDate.month);
        
        if (result is Success<SalaryRecord>) {
          final record = (result as Success<SalaryRecord>).data;
          final metrics = record.metrics;
          
          attendanceAbsences = metrics.absentDays + (metrics.halfDays * 0.5) + (metrics.lateDays ~/ 3);
          
          final salaryRow = await _supabase.from('salaries')
              .select('metadata, deductions, adjustment_amount, adjustment_remarks')
              .eq('user_id', teacherId)
              .eq('month_year', startStr)
              .maybeSingle();

          if (salaryRow != null && salaryRow['metadata'] != null) {
            savedMeta = salaryRow['metadata'] as Map<String, dynamic>;
            
            final latePenaltyApplied = (savedMeta['late_penalty_applied'] as num?)?.toDouble() ?? 0.0;
            if (latePenaltyApplied > 0.01) {
               _additionalDeductions.add(SalaryLineItem(
                category: 'Late Penalty (Remaining Lates: ${metrics.lateDays % 3})',
                amount: latePenaltyApplied,
              ));
            }
            
            final phoneViolations = metrics.phoneViolations;
            if (phoneViolations > 0) {
              _additionalDeductions.add(SalaryLineItem(
                category: 'Phone Usage Penalty ($phoneViolations)',
                amount: (savedMeta['phone_penalty_applied'] as num?)?.toDouble() ?? (phoneViolations * 50.0),
              ));
            }

            final ineligibleHolidays = metrics.ineligibleHolidayCount;
            if (ineligibleHolidays > 0) {
              _additionalDeductions.add(SalaryLineItem(
                category: 'Holiday Ineligibility ($ineligibleHolidays)',
                amount: (savedMeta['holiday_ineligibility_deductions'] as num?)?.toDouble() ?? 0.0,
              ));
            }

            final adj = (salaryRow['adjustment_amount'] as num?)?.toDouble() ?? 0;
            if (adj != 0) {
                _additionalDeductions.add(SalaryLineItem(
                  category: adj < 0 ? 'Adjustment (Deduction)' : 'Adjustment (Addition)',
                  amount: adj.abs(),
                ));
            }

            // --- Load Custom Draft Items ---
            final draftEarnings = (savedMeta['draft_earnings_list'] as List?)?.cast<Map<String, dynamic>>();
            if (draftEarnings != null) {
              for (var e in draftEarnings) {
                final cat = e['category'] as String;
                final amt = (e['amount'] as num).toDouble();
                if (['Basic Salary', 'Incentive (Ref. Students)', 'Bonus', 'Adjustment (Addition)'].contains(cat)) continue;
                _additionalDeductions.add(SalaryLineItem(category: cat, amount: amt));
              }
            }

            final draftDeductions = (savedMeta['draft_deductions_list'] as List?)?.cast<Map<String, dynamic>>();
            if (draftDeductions != null) {
              for (var d in draftDeductions) {
                final cat = d['category'] as String;
                final amt = (d['amount'] as num).toDouble();
                if (['Advance Money Recovery', 'Leave/Absent Deduction', 'Miscellaneous', 'Adjustment (Deduction)', 
                     'Phone Usage Penalty', 'Holiday Ineligibility', 'Late Penalty'].any((s) => cat.startsWith(s))) {
                  continue;
                }
                _additionalDeductions.add(SalaryLineItem(category: cat, amount: amt));
              }
            }
          }
        }
      } catch (e) {
        debugPrint('Authoritative salary fetch failed: $e');
      }


      // ── Determine Payable Working Days (Prorating for Mid-Month/Resignation) ──
      _daysInMonth = DateTime(_startDate.year, _startDate.month + 1, 0).day;
      int payableDays = _daysInMonth;
      
      final now = DateTime.now();
      if (_startDate.year == now.year && _startDate.month == now.month) {
        payableDays = now.day;
      }

      // Respect Last Working Day if it falls within or before this month
      if (lwd != null) {
        if (lwd.isBefore(_startDate)) {
          payableDays = 0;
        } else if (lwd.isBefore(_endDate)) {
          payableDays = lwd.day;
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Note: This staff has resigned. LWD: ${DateFormat('dd MMM').format(lwd)}. Pay capped at $payableDays days.'),
                backgroundColor: Colors.blueAccent,
              ),
            );
          }
        }
      }

      // Auto-fill values (Totally automatic based on authoritative repo now)
      _paidLeavesController.text = paidLeavesCount.toString();
      _unpaidLeavesController.text = attendanceAbsences.toString();
      
      // Update the base salary directly from what we found in the profile
      // This ensures it shows up even if working days don't change
      if (payableDays < _daysInMonth && _daysInMonth > 0) {
        double prorated = (_profileBaseSalary / _daysInMonth) * payableDays;
        _basicSalaryController.text = prorated.toStringAsFixed(0);
      } else {
        _basicSalaryController.text = _profileBaseSalary.toStringAsFixed(0);
      }

      // Set working days LAST
      _workingDaysController.text = payableDays.toString();

          // --- Load Draft Overrides into Controllers ---
          if (savedMeta?['draft_bonus'] != null) {
            _bonusController.text = (savedMeta!['draft_bonus'] as num).toStringAsFixed(0);
          }
          if (savedMeta?['draft_misc'] != null) {
            _miscellaneousController.text = (savedMeta!['draft_misc'] as num).toStringAsFixed(0);
          }
          if (savedMeta?['draft_advance_recovery'] != null) {
            _advanceMoneyController.text = (savedMeta!['draft_advance_recovery'] as num).toStringAsFixed(0);
          } else {
            // Fallback to fresh advance fetch if no draft override exists
            double totalAdvance = 0;
            try {
              final res = await _supabase
                  .from('salary_advances')
                  .select('id, amount, status, deducted_at, requested_at')
                  .eq('teacher_id', teacherId);
              
              final allAdvances = res as List;
              for (var adv in allAdvances) {
                final status = (adv['status'] ?? '').toString().toLowerCase();
                final deductedAt = adv['deducted_at'];
                final amt = (adv['amount'] as num?)?.toDouble() ?? 0.0;
                
                if (status == 'approved' && deductedAt == null && amt > 0) {
                  totalAdvance += amt;
                }
              }
              _advanceMoneyController.text = totalAdvance.toStringAsFixed(0);
            } catch (e) {
              debugPrint('Advances fetch failed: $e');
            }
          }

      try {
        final penalties = await _supabase
            .from('penalty_appeals')
            .select('id, amount, penalty_type')
            .eq('user_id', teacherId)
            .eq('status', 'approved')
            .gte('created_at', startStr)
            .lte('created_at', endStr);

        if ((penalties as List).isNotEmpty) {
          for (var p in penalties) {
            final amt = (p['amount'] as num).toDouble();
            _additionalDeductions.add(SalaryLineItem(
              category: 'Penalty: ${p['penalty_type'] ?? 'Staff Charge'}',
              amount: amt,
            ));
          }
        }
      } catch (e) {
        debugPrint('Penalty appeals fetch failed: $e');
      }

      // 4. Removed legacy custom table read since it's merged in metadata above.
      // Explicitly trigger the working days logic so the new profile base salary is calculated immediately,
      // even if the working days text string is identical to what it was before.
      _onWorkingDaysChanged();

    } catch (e) {
      debugPrint('Auto-fetch failed: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
      _calculateResults();
    }
  }

  Future<void> _submit() async {
    if (!_canEditStaffFinances) return;
    if (_selectedTeacherId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a teacher')));
      return;
    }
    if (_isLocked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Cannot generate duplicate salary. Please delete the existing slip from the History tab first.'), 
          backgroundColor: Colors.redAccent
        ),
      );
      return;
    }
    

    setState(() => _isLoading = true);
    try {
      final teacherData = await _supabase
          .from('profiles')
          .select('id, employee_id, first_name, last_name, full_name, position, role')
          .eq('id', _selectedTeacherId!)
          .single();
      
      final slip = SalarySlipModel.calculate(
        employee: EmployeeInfo(
          id: _selectedTeacherId!,
          employeeId: teacherData['employee_id'],
          firstName: teacherData['first_name'] ?? teacherData['full_name']?.split(' ')[0] ?? 'N/A',
          lastName: teacherData['last_name'] ?? (teacherData['full_name']?.contains(' ') == true ? teacherData['full_name']?.split(' ').sublist(1).join(' ') : '') ?? '',
          position: teacherData['position'] ?? teacherData['role'] ?? 'Staff',
        ),
        startDate:       _startDate,
        endDate:         _endDate,
        basicSalary:     double.tryParse(_basicSalaryController.text) ?? 0,
        referredStudents:int.tryParse(_referredStudentsController.text) ?? 0,
        bonus:           double.tryParse(_bonusController.text) ?? 0,
        advanceMoney:    double.tryParse(_advanceMoneyController.text) ?? 0,
        leaveDeductionAmount: _leaveDeduction,
        miscellaneous:   double.tryParse(_miscellaneousController.text) ?? 0,
        additionalDeductions: _additionalDeductions,
      );

      // Save / update salary record
      final slipId = await _repository.saveSalarySlip(slip);

      // ── Generate and Upload PDF ──────────────────────────────
      try {
        final settings = await _supabase.from('school_settings').select('school_name, address, email, phone, logo_url, registration_no').single();
        final school = SchoolSettingsModel.fromJson(settings);
        final file = await _pdfService.generateSalarySlip(
          slip: SalarySlipModel(
            id: slipId,
            employee: slip.employee,
            payPeriod: slip.payPeriod,
            earnings: slip.earnings,
            deductions: slip.deductions,
            totals: slip.totals,
            currency: slip.currency,
            generatedAt: slip.generatedAt,
          ), 
          school: school,
        );
        
        // Upload to Storage
        final fileName = "slip_${slipId}_${DateTime.now().millisecondsSinceEpoch}.pdf";
        await _supabase.storage.from('salary-slips').upload(fileName, file);
        
        // Update database with filename (storage path) instead of public URL
        await _repository.updatePdfUrl(slipId, fileName);

        final monthStr = DateFormat('MMMM yyyy').format(slip.payPeriod.startDate);

        // ── Push Notification Alert ─────────────────────────────
        try {
          await NotificationService().notifyUser(
            userId: _selectedTeacherId!,
            title: 'Salary Slip Generated',
            message: 'Your salary slip for $monthStr has been generated. Net Pay: ₹${slip.totals.netPay.toStringAsFixed(2)}',
            type: 'salary_alert',
          );
        } catch (e) {
          debugPrint('Push Notification Error: $e');
        }

        // ── Auto-WhatsApp Alert ──────────────────────────────────
        debugPrint('Attempting WhatsApp auto-send for $monthStr...');
        try {
          // Generate a signed URL for WhatsApp sharing (valid for 24 hours)
          final signedPdfUrl = await _repository.getSignedUrl(fileName);
          
          await _whatsappService.sendSalaryAlert(
            userId: _selectedTeacherId!,
            salaryId: slipId,
            teacherName: _selectedTeacherName ?? "Teacher",
            month: monthStr,
            amount: slip.totals.netPay.toStringAsFixed(2),
            pdfUrl: signedPdfUrl,
          );
          debugPrint('WhatsApp auto-send completed successfully.');
        } catch (waErr) {
          debugPrint('WhatsApp Auto-Flow Error: $waErr');
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Salary saved, but WhatsApp failed: $waErr'),
                backgroundColor: Colors.orange,
                duration: const Duration(seconds: 10),
                action: SnackBarAction(
                  label: 'Dismiss',
                  textColor: Colors.white,
                  onPressed: () {},
                ),
              ),
            );
          }
        }
      } catch (pdfErr) {
        debugPrint('PDF/WhatsApp Error: $pdfErr');
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('PDF Generation failed: $pdfErr'), backgroundColor: Colors.red),
          );
        }
      }

      // ── Auto-mark/Partially deduct approved advances ──────────
      double remainingAmountToRecover = double.tryParse(_advanceMoneyController.text) ?? 0;
      if (remainingAmountToRecover > 0 && _selectedTeacherId != null) {
        // Fetch all approved advances for this teacher, ordered by oldest first
        final advances = await _supabase
            .from('salary_advances')
            .select('id, amount, status, deducted_at, requested_at')
            .eq('teacher_id', _selectedTeacherId!)
            .eq('status', 'approved')
            .order('requested_at', ascending: true);

        for (var adv in (advances as List)) {
          if (remainingAmountToRecover <= 0) break;

          double advAmount = (adv['amount'] as num).toDouble();
          String advId = adv['id'];

          if (remainingAmountToRecover >= advAmount) {
            // Fully recover this advance
            await _supabase
                .from('salary_advances')
                .update({
                  'status': 'deducted', 
                  'deducted_at': DateTime.now().toIso8601String(),
                  'amount': 0 // Set amount to 0 when fully deducted for consistency
                })
                .eq('id', advId);
            remainingAmountToRecover -= advAmount;
          } else {
            // Partially recover this advance
            await _supabase
                .from('salary_advances')
                .update({
                  'amount': advAmount - remainingAmountToRecover
                  // Status remains 'approved' because it's not fully deducted
                })
                .eq('id', advId);
            remainingAmountToRecover = 0;
          }
        }
      }

      // ── Update penalty_appeals to 'deducted' ──────────────────
      if (_selectedTeacherId != null) {
        try {
          // Identify which items in _additionalDeductions came from penalties
          // We can just update ALL 'approved' penalties for this teacher/month
          await _supabase
              .from('penalty_appeals')
              .update({'status': 'deducted'})
              .eq('user_id', _selectedTeacherId!)
              .eq('status', 'approved')
              .gte('created_at', DateFormat('yyyy-MM-dd').format(_startDate))
              .lte('created_at', DateFormat('yyyy-MM-dd').format(_endDate));
          debugPrint('Penalties marked as deducted.');
        } catch (penErr) {
          debugPrint('Error marking penalties as deducted: $penErr');
        }
      }

      // Log edit in audit_logs
      final recoveredAmount = double.tryParse(_advanceMoneyController.text) ?? 0;
      await AuditLogRepository().logAction(
        actionType: 'salary_slip_saved',
        moduleName: 'SALARY_SYSTEM',
        recordId: slipId,
        reason: 'Saved slip for $_selectedTeacherName | Net: ₹${_netPay.toStringAsFixed(2)}'
            '${recoveredAmount > 0 ? " | Advance deducted: ₹$recoveredAmount" : ""}',
      );



      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Salary Slip Saved Successfully!'), backgroundColor: Colors.green));
        _showExportDialog(slip, slipId);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _saveDraft() async {
    if (!_canEditStaffFinances) return;
    if (_selectedTeacherId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a teacher')));
      return;
    }
    
    setState(() => _isLoading = true);
    try {
      final monthYearStr = DateTime(_startDate.year, _startDate.month, 1).toIso8601String().split('T')[0];
      
      // 1. Pre-calculate slip data for detailed line item storage
      final teacherData = await _supabase
          .from('profiles')
          .select('id, employee_id, first_name, last_name, full_name, position, role')
          .eq('id', _selectedTeacherId!)
          .single();
      final slip = SalarySlipModel.calculate(
        employee: EmployeeInfo(
          id: _selectedTeacherId!,
          employeeId: teacherData['employee_id'],
          firstName: teacherData['first_name'] ?? teacherData['full_name']?.split(' ')[0] ?? 'N/A',
          lastName: teacherData['last_name'] ?? (teacherData['full_name']?.contains(' ') == true ? teacherData['full_name']?.split(' ').sublist(1).join(' ') : '') ?? '',
          position: teacherData['position'] ?? teacherData['role'] ?? 'Staff',
        ),
        startDate:       _startDate,
        endDate:         _endDate,
        basicSalary:     double.tryParse(_basicSalaryController.text) ?? 0,
        referredStudents:int.tryParse(_referredStudentsController.text) ?? 0,
        bonus:           double.tryParse(_bonusController.text) ?? 0,
        advanceMoney:    double.tryParse(_advanceMoneyController.text) ?? 0,
        leaveDeductionAmount: _leaveDeduction,
        miscellaneous:   double.tryParse(_miscellaneousController.text) ?? 0,
        additionalDeductions: _additionalDeductions,
      );

      // 2. Save values to salaries metadata for staff preview via SalaryService
      final salaryService = ref.read(salaryServiceProvider);
      await salaryService.saveSalaryDraft(
        userId: _selectedTeacherId!,
        monthYearStr: monthYearStr,
        baseSalary: double.tryParse(_basicSalaryController.text) ?? 0,
        bonus: double.tryParse(_bonusController.text) ?? 0,
        miscellaneous: double.tryParse(_miscellaneousController.text) ?? 0,
        advanceRecovery: double.tryParse(_advanceMoneyController.text) ?? 0,
        totalDeductions: _totalDeductions,
        netSalary: _netPay,
        earnings: slip.earnings.map((e) => e.toJson()).toList(),
        deductions: slip.deductions.map((d) => d.toJson()).toList(),
      );

      // 3. Generate and download (Open) PDF automatically


      final settings = await _supabase.from('school_settings').select().single();
      final school = SchoolSettingsModel.fromJson(settings);
      final file = await _pdfService.generateSalarySlip(slip: slip, school: school);
      
      // Auto-open/download
      await OpenFilex.open(file.path);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Draft saved! Staff can now preview this in their portal.'), backgroundColor: Colors.blue));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Draft save failed: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showExportDialog(SalarySlipModel slip, String slipId) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF3A1204),
        title: Text('Slip Generated', style: GoogleFonts.outfit(color: Colors.white)),
        content: Text('Salary slip generated and sent to WhatsApp successfully!',
            style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF2A23A)),
            onPressed: () async {
              Navigator.pop(ctx);
              final settings = await _supabase.from('school_settings').select().single();
              final school = SchoolSettingsModel.fromJson(settings);
              
              final file = await _pdfService.generateSalarySlip(
                slip: slip,
                school: school,
              );

              if (!kIsWeb && (Platform.isWindows || Platform.isAndroid)) {
                await OpenFilex.open(file.path);
              } else {
                await Share.shareXFiles([XFile(file.path)], text: 'Salary Slip - ${slip.employee.firstName}');
              }
            },
            icon: Icon((!kIsWeb && (Platform.isWindows || Platform.isAndroid)) ? Icons.open_in_new : Icons.picture_as_pdf, color: Colors.black),
            label: Text((!kIsWeb && (Platform.isWindows || Platform.isAndroid)) ? 'Open PDF' : 'Download PDF', style: const TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  void _addAdditionalDeduction() {
    if (!_canEditStaffFinances) return;
    final catController = TextEditingController();
    final amtController = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF3A1204),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Add Deduction', style: GoogleFonts.outfit(color: Colors.white)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: catController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Category', labelStyle: TextStyle(color: Colors.white54))),
          TextField(controller: amtController,
              style: const TextStyle(color: Colors.white),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount', labelStyle: TextStyle(color: Colors.white54))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF2A23A)),
            onPressed: () {
              if (catController.text.isNotEmpty && amtController.text.isNotEmpty) {
                setState(() => _additionalDeductions.add(SalaryLineItem(
                  category: catController.text,
                  amount: double.parse(amtController.text),
                )));
                _calculateResults();
                Navigator.pop(ctx);
              }
            },
            child: const Text('Add', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  void _editAdditionalDeduction(SalaryLineItem item) {
    if (_isLocked || !_canEditStaffFinances) return;
    final catController = TextEditingController(text: item.category);
    final amtController = TextEditingController(text: item.amount.toStringAsFixed(2));
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF3A1204),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Edit Deduction', style: GoogleFonts.outfit(color: Colors.white)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: catController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(labelText: 'Category', labelStyle: TextStyle(color: Colors.white54))),
          TextField(controller: amtController,
              style: const TextStyle(color: Colors.white),
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: 'Amount', labelStyle: TextStyle(color: Colors.white54))),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF2A23A)),
            onPressed: () {
              if (catController.text.isNotEmpty && amtController.text.isNotEmpty) {
                final newAmt = double.tryParse(amtController.text) ?? 0;
                setState(() {
                  final index = _additionalDeductions.indexOf(item);
                  if (index != -1) {
                    _additionalDeductions[index] = SalaryLineItem(
                      category: catController.text,
                      amount: newAmt,
                    );
                  }
                });
                _calculateResults();
                Navigator.pop(ctx);
              }
            },
            child: const Text('Update', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final monthHeading = DateFormat('MMMM yyyy').format(_startDate).toUpperCase();

    final body = Column(
      children: [
        if (!widget.showAppBar)
          TabBar(
            indicatorColor: const Color(0xFFF2A23A),
            labelColor: const Color(0xFFF2A23A),
            unselectedLabelColor: Colors.white38,
            labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
            unselectedLabelStyle: GoogleFonts.outfit(fontSize: 13),
            tabs: const [
              Tab(text: 'GENERATE NEW'),
              Tab(text: 'HISTORY / OLD SLIPS'),
            ],
          ),
        Expanded(
          child: TabBarView(
            children: [
              _buildGenerateTab(monthHeading),
              _buildHistoryTab(),
            ],
          ),
        ),
      ],
    );

    return DefaultTabController(
      length: 2,
      child: widget.showAppBar 
        ? Scaffold(
            backgroundColor: const Color(0xFF1A0800),
            appBar: AppBar(
              flexibleSpace: Container(decoration: const BoxDecoration(gradient: _headerGradient)),
              title: Text('Salary Management', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
              iconTheme: const IconThemeData(color: Colors.white),
              actions: _isLocked
                  ? [Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Chip(
                        label: const Text('LOCKED', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                        backgroundColor: Colors.red.shade700,
                      ))]
                  : null,
              bottom: TabBar(
                indicatorColor: Colors.black,
                labelColor: Colors.black,
                unselectedLabelColor: Colors.black54,
                labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
                unselectedLabelStyle: GoogleFonts.outfit(fontSize: 13),
                tabs: const [
                  Tab(text: 'GENERATE NEW'),
                  Tab(text: 'HISTORY / OLD SLIPS'),
                ],
              ),
            ),
            body: body,
          )
        : Container(
            color: const Color(0xFF1A0800),
            child: body,
          ),
    );
  }

  Widget _buildGenerateTab(String monthHeading) {
    return _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Month heading
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(gradient: _headerGradient, borderRadius: BorderRadius.circular(20)),
                  child: Text('PAYSLIP FOR $monthHeading',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white)),
                ),
                const SizedBox(height: 20),

                if (_isLocked)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: Colors.redAccent.withValues(alpha: 0.5)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(children: [
                          const Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 20),
                          const SizedBox(width: 8),
                          Text('ALREADY GENERATED',
                              style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 13)),
                        ]),
                        const SizedBox(height: 6),
                        Text(
                          'A salary slip for this teacher and month already exists. To regenerate it, you must first delete the existing record from the "HISTORY / OLD SLIPS" tab.',
                          style: GoogleFonts.outfit(color: Colors.white, fontSize: 12, height: 1.4),
                        ),
                      ],
                    ),
                  ),

                // Teacher selection
                _buildTeacherDropdown(),
                const SizedBox(height: 16),

                // Salary type
                _buildSectionHeader('SALARY TYPE'),
                _buildCard(child: Row(children: [
                  for (final t in ['monthly', 'daily', 'hourly'])
                    Expanded(child: RadioListTile<String>(
                      dense: true,
                      title: Text(t[0].toUpperCase() + t.substring(1),
                          style: GoogleFonts.outfit(color: Colors.white, fontSize: 13)),
                      value: t,
                      groupValue: _salaryType,
                      activeColor: const Color(0xFFF2A23A),
                      onChanged: _isLocked ? null : (v) => setState(() => _salaryType = v!),
                    )),
                ])),
                const SizedBox(height: 16),

                _buildSectionHeader('ATTENDANCE'),
                _buildCard(child: _buildRow([
                  _buildField(_workingDaysController, 'Work Days', isInt: true),
                  _buildField(_paidLeavesController, 'Paid Leaves', isInt: true),
                  _buildField(_unpaidLeavesController, 'Unpaid Leaves', isInt: true),
                ])),
                const SizedBox(height: 16),

                _buildSectionHeader('EARNINGS'),
                _buildCard(child: Column(children: [
                  _buildRow([
                    _buildField(_basicSalaryController, 'Base Salary'),
                    _buildField(_referredStudentsController, 'Referred Students', isInt: true),
                  ]),
                  _buildRow([
                    _buildField(_bonusController, 'Bonus / Incentive'),
                  ]),
                  _buildStaticValue('Referral Incentive', '₹${_incentiveAmount.toStringAsFixed(2)}'),
                  // --- Additional Earnings (Refunds/Additions) ---
                  ..._additionalDeductions.where((d) => 
                    d.category.toLowerCase().contains('addition') || 
                    d.category.toLowerCase().contains('refund')
                  ).map((d) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text(d.category, style: const TextStyle(color: Colors.white38, fontSize: 13)),
                      Text('₹${d.amount.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.greenAccent)),
                    ]),
                  )),
                ])),
                const SizedBox(height: 16),

                _buildSectionHeader('DEDUCTIONS'),
                _buildCard(child: Column(children: [
                  _buildRow([
                    _buildField(_advanceMoneyController, 'Advance Recovery'),
                    _buildField(_miscellaneousController, 'Miscellaneous'),
                  ]),
                  _buildStaticValue('Leave Deduction', '₹${_leaveDeduction.toStringAsFixed(2)}'),
                  // --- Additional Deductions (Penalties/Charges) ---
                  ..._additionalDeductions.where((d) => 
                    !d.category.toLowerCase().contains('addition') && 
                    !d.category.toLowerCase().contains('refund')
                  ).map((d) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text(d.category, style: const TextStyle(color: Colors.white38, fontSize: 13)),
                      Text('₹${d.amount.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.redAccent)),
                    ]),
                  )),
                ])),
                const SizedBox(height: 8),
                _buildAdditionalDeductions(),

                const Divider(height: 40, color: Colors.white12),
                _buildSummaryRow('TOTAL EARNINGS', _totalEarnings),
                _buildSummaryRow('TOTAL DEDUCTIONS', _totalDeductions),
                const SizedBox(height: 10),

                // NET PAY box
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    gradient: _headerGradient,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: const Color(0xFFF2A23A).withValues(alpha: 0.3), blurRadius: 15)],
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('NET PAY', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white)),
                      Text('₹${_netPay.toStringAsFixed(2)}',
                          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 22, color: Colors.white)),
                    ],
                  ),
                ),
                const SizedBox(height: 32),

                if (!_isLocked && _canEditStaffFinances)
                  Column(
                    children: [
                      SizedBox(
                        width: double.infinity, height: 50,
                        child: OutlinedButton.icon(
                          onPressed: _isLoading ? null : _saveDraft,
                          icon: const Icon(Icons.save_rounded, color: Color(0xFFF2A23A)),
                          label: Text('SAVE DRAFT & PREVIEW',
                              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFFF2A23A))),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFF2A23A)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity, height: 56,
                        child: ElevatedButton.icon(
                          onPressed: _isLoading ? null : () {
                            showDialog(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Finalize Salary?'),
                                content: const Text('This will lock the record, generate the final PDF, and send it to the staff via WhatsApp immediately. Are you sure?'),
                                actions: [
                                  TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
                                  ElevatedButton(
                                    onPressed: () {
                                      Navigator.pop(context);
                                      _submit();
                                    },
                                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                                    child: const Text('Finalize & Send'),
                                  ),
                                ],
                              ),
                            );
                          },
                          icon: const Icon(Icons.send_to_mobile_rounded, color: Colors.black),
                          label: Text('FINALIZE & SEND WHATSAPP',
                              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.black, fontSize: 15)),
                          style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFF2A23A),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
  }

  Widget _buildSectionHeader(String title) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        ShaderMask(
          shaderCallback: (b) => _headerGradient.createShader(b),
          child: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13, color: Colors.white)),
        ),
        if (!_isLocked && _canEditStaffFinances)
          Row(
            children: [
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: Color(0xFFF2A23A), size: 18),
                onPressed: () {
                  FocusScope.of(context).unfocus(); // Drops keyboard
                  _calculateResults(); // Forces a manual sync of everything
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Section updated & recalculated'), duration: Duration(seconds: 1)),
                  );
                },
                tooltip: 'Update & Recalculate',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(Icons.save_rounded, color: Colors.blueAccent, size: 18),
                onPressed: () {
                  FocusScope.of(context).unfocus();
                  _saveDraft();
                },
                tooltip: 'Save Category/Draft',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          )
      ],
    ),
  );

  Widget _buildCard({required Widget child}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      gradient: _cardGradient,
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: Colors.white10),
    ),
    child: child,
  );

  Widget _buildField(TextEditingController controller, String label, {bool isInt = false}) =>
      Expanded(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: TextField(
          controller: controller,
          enabled: !_isLocked && _canEditStaffFinances,
          keyboardType: TextInputType.number,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            labelText: label,
            labelStyle: const TextStyle(color: Colors.white38, fontSize: 12),
            border: const OutlineInputBorder(),
            enabledBorder: OutlineInputBorder(borderSide: BorderSide(color: Colors.white12)),
          ),
        ),
      ));

  Widget _buildRow(List<Widget> children) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Row(children: children),
  );

  Widget _buildStaticValue(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: const TextStyle(color: Colors.white38, fontSize: 13)),
      Text(value, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFFF2A23A))),
    ]),
  );

  Widget _buildAdditionalDeductions() => Column(children: [
    ..._additionalDeductions.map((d) {
      final isAddition = d.category.toLowerCase().contains('addition') || d.category.toLowerCase().contains('refund');
      return ListTile(
        dense: true,
        title: Text(d.category, style: const TextStyle(color: Colors.white, fontSize: 13)),
        subtitle: Text(
          '₹${d.amount.toStringAsFixed(2)}', 
          style: TextStyle(color: isAddition ? Colors.greenAccent : Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 12)
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!_isLocked && _canEditStaffFinances) ...[
              IconButton(
                icon: const Icon(Icons.edit_outlined, color: Colors.white54, size: 18),
                onPressed: () => _editAdditionalDeduction(d),
                tooltip: 'Edit',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 12),
              IconButton(
                icon: const Icon(Icons.delete_outline_rounded, color: Colors.white54, size: 18),
                onPressed: () => setState(() {
                  _additionalDeductions.remove(d);
                  _calculateResults();
                }),
                tooltip: 'Delete',
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ],
        ),
      );
    }),
    if (!_isLocked && _canEditStaffFinances)
      TextButton.icon(
        onPressed: _addAdditionalDeduction,
        icon: const Icon(Icons.add, color: Color(0xFFF2A23A)),
        label: Text('Add Custom Deduction', style: GoogleFonts.outfit(color: const Color(0xFFF2A23A))),
      ),
  ]);

  Widget _buildHistoryTab() {
    return Column(
      children: [
        // --- Filters Card ---
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: _cardGradient,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            children: [
              _buildTeacherDropdown(isHistory: true),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _historyAcademicYearId,
                      dropdownColor: const Color(0xFF3A1204),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: _buildInputDecoration('Academic Year'),
                      items: _academicYears.map((y) => DropdownMenuItem(
                        value: y['id'].toString(),
                        child: Text(
                          _academicYearLabel(y),
                          style: const TextStyle(color: Colors.white),
                        ),
                      )).toList(),
                      onChanged: (v) => setState(() => _historyAcademicYearId = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: _historyMonth,
                      dropdownColor: const Color(0xFF3A1204),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: _buildInputDecoration('Month (Optional)'),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('All Months', style: TextStyle(color: Colors.white))),
                        ...List.generate(12, (index) => DropdownMenuItem(
                          value: index + 1,
                          child: Text(DateFormat('MMMM').format(DateTime(2024, index + 1)), style: const TextStyle(color: Colors.white)),
                        )),
                      ],
                      onChanged: (v) => setState(() => _historyMonth = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isHistoryLoading ? null : _fetchHistory,
                  icon: const Icon(Icons.search, size: 18),
                  label: const Text('SEARCH PREVIOUS SLIPS'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFF2A23A),
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                ),
              ),
            ],
          ),
        ),

        // --- Results ---
        Expanded(
          child: _isHistoryLoading 
            ? const Center(child: CircularProgressIndicator())
            : _historySlips.isEmpty 
              ? Center(child: Text('No slips found for selected filters', style: GoogleFonts.outfit(color: Colors.white24)))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _historySlips.length,
                  itemBuilder: (context, index) {
                    final slip = _historySlips[index];
                    return _buildHistoryCard(slip);
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildHistoryCard(SalarySlipModel slip) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                DateFormat('MMMM yyyy').format(slip.payPeriod.startDate).toUpperCase(),
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white),
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.green.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
                    child: Text('GENERATED', style: GoogleFonts.outfit(color: Colors.green, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                  if (_canDeleteStaffFinances) ...[
                    const SizedBox(width: 8),
                    IconButton(
                      icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                      onPressed: () => _deleteSlip(slip),
                      tooltip: 'Delete Salary Slip',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                    ),
                  ],
                ],
              ),
            ],
          ),
          const Divider(height: 24, color: Colors.white10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildHistoryStat('EARNINGS', '₹${slip.totals.totalEarnings.toStringAsFixed(0)}'),
              _buildHistoryStat('DEDUCTIONS', '₹${slip.totals.totalDeductions.toStringAsFixed(0)}'),
              _buildHistoryStat('NET PAY', '₹${slip.totals.netPay.toStringAsFixed(0)}', isHighlight: true),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => unawaited(_openSlipPdf(slip)),
                  icon: const Icon(Icons.remove_red_eye_outlined, size: 16),
                  label: const Text('VIEW'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white24),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => unawaited(_openSlipPdf(slip, isDownload: true)),
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('DOWNLOAD'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: Colors.black,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _deleteSlip(SalarySlipModel slip) async {
    if (!_canDeleteStaffFinances) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF160D0B),
        title: Text('Delete Salary Slip?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          'Are you sure you want to completely remove the salary slip for ${slip.employee.firstName} (${DateFormat('MMMM yyyy').format(slip.payPeriod.startDate)})? This cannot be undone.',
          style: GoogleFonts.outfit(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            child: const Text('Delete Permanently'),
          ),
        ],
      ),
    );

    if (ok == true) {
      setState(() => _isHistoryLoading = true);
      try {
        await _repository.deleteSalarySlip(slip.id!);
        if (mounted) {
           ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Salary slip deleted successfully.')));
           unawaited(_fetchHistory()); // Refresh the list
        }
      } catch (e) {
        debugPrint('Delete failed: $e');
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e')));
      } finally {
        if (mounted) setState(() => _isHistoryLoading = false);
      }
    }
  }

  Widget _buildHistoryStat(String label, String value, {bool isHighlight = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GoogleFonts.outfit(fontSize: 10, color: Colors.white38)),
        Text(value, style: GoogleFonts.outfit(
          fontSize: 14, 
          fontWeight: FontWeight.bold, 
          color: isHighlight ? const Color(0xFFF2A23A) : Colors.white
        )),
      ],
    );
  }

  Future<void> _openSlipPdf(SalarySlipModel slip, {bool isDownload = false}) async {
     setState(() => _isHistoryLoading = true);
     try {
        final settings = await _supabase.from('school_settings').select().single();
        final school = SchoolSettingsModel.fromJson(settings);
        
        final file = await _pdfService.generateSalarySlip(
          slip: slip,
          school: school,
        );

        if (isDownload) {
           if (!kIsWeb && (Platform.isWindows || Platform.isAndroid)) {
              await OpenFilex.open(file.path);
           } else {
              await Share.shareXFiles([XFile(file.path)], text: 'Salary Slip - ${slip.employee.firstName}');
           }
        } else {
           await OpenFilex.open(file.path);
        }
     } catch (e) {
        debugPrint('PDF View failed: $e');
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not open PDF: $e')));
     } finally {
        if (mounted) setState(() => _isHistoryLoading = false);
     }
  }

  InputDecoration _buildInputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white54, fontSize: 11),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(20)),
      enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(20),
          borderSide: const BorderSide(color: Colors.white24)),
    );
  }

  Widget _buildTeacherDropdown({bool isHistory = false}) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _teachersStream,
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final teachers = snapshot.data!;
        
        final initialValue = isHistory ? _historyTeacherId : _selectedTeacherId;
        
        return DropdownButtonFormField<String>(
          initialValue: initialValue,
          dropdownColor: const Color(0xFF3A1204),
          style: const TextStyle(color: Colors.white),
          decoration: _buildInputDecoration(isHistory ? 'Select Staff' : 'Select Teacher'),
          items: teachers.map((t) => DropdownMenuItem(
              value: t['id'].toString(),
              child: Text(t['full_name'] ?? 'Unknown', style: const TextStyle(color: Colors.white)))).toList(),
          onChanged: (v) {
            if (v != null) {
               if (isHistory) {
                  setState(() => _historyTeacherId = v);
               } else {
                  _onTeacherSelected(v, teachers);
               }
            }
          },
        );
      },
    );
  }

  Widget _buildSummaryRow(String label, double amount) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: GoogleFonts.outfit(fontSize: 14, color: Colors.white70)),
      Text('₹${amount.toStringAsFixed(2)}',
          style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold, color: Colors.white)),
    ]),
  );
}
