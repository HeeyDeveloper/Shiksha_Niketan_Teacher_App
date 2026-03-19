import 'package:supabase_flutter/supabase_flutter.dart';

class EmployeeInfo {
  final String id;
  final String? employeeId;
  final String firstName;
  final String lastName;
  final String position;

  EmployeeInfo({
    required this.id,
    this.employeeId,
    required this.firstName,
    required this.lastName,
    required this.position,
  });

  Map<String, dynamic> toJson() => {
    'employee_id': id,
    'employee_id_assigned': employeeId,
    'first_name': firstName,
    'last_name': lastName,
    'position': position,
  };
}

class PayPeriod {
  final DateTime startDate;
  final DateTime endDate;

  PayPeriod({required this.startDate, required this.endDate});

  Map<String, dynamic> toJson() => {
    'start_date': startDate.toIso8601String().split('T')[0],
    'end_date': endDate.toIso8601String().split('T')[0],
  };
}

class SalaryLineItem {
  final String category;
  final double amount;

  SalaryLineItem({required this.category, required this.amount});

  Map<String, dynamic> toJson() => {
    'category': category,
    'amount': amount,
  };
}

class SalaryTotals {
  final double totalEarnings;
  final double totalDeductions;
  final double netPay;

  SalaryTotals({
    required this.totalEarnings,
    required this.totalDeductions,
    required this.netPay,
  });

  Map<String, dynamic> toJson() => {
    'total_earnings': totalEarnings,
    'total_deductions': totalDeductions,
    'net_pay': netPay,
  };
}

class SalarySlipModel {
  final String? id;
  final String? academicYearId; // New field
  final EmployeeInfo employee;
  final PayPeriod payPeriod;
  final List<SalaryLineItem> earnings;
  final List<SalaryLineItem> deductions;
  final SalaryTotals totals;
  final String currency;
  final DateTime generatedAt;

  SalarySlipModel({
    this.id,
    this.academicYearId,
    required this.employee,
    required this.payPeriod,
    required this.earnings,
    required this.deductions,
    required this.totals,
    this.currency = 'INR',
    required this.generatedAt,
  });

  Map<String, dynamic> toJson() => {
    if (id != null) 'salary_slip_id': id,
    if (academicYearId != null) 'academic_year_id': academicYearId,
    'employee': employee.toJson(),
    'pay_period': payPeriod.toJson(),
    'earnings': earnings.map((e) => e.toJson()).toList(),
    'deductions': deductions.map((e) => e.toJson()).toList(),
    'totals': totals.toJson(),
    'currency': currency,
    'generated_at': generatedAt.toIso8601String(),
  };

  factory SalarySlipModel.fromDb(Map<String, dynamic> slip, List earnings, List deductions) {
    // Handling joins from Supabase
    final profile = slip['profiles'] ?? {};
    return SalarySlipModel(
      id: slip['id'],
      academicYearId: slip['academic_year_id'],
      employee: EmployeeInfo(
        id: slip['employee_id'],
        employeeId: profile['employee_id'],
        firstName: profile['first_name'] ?? profile['full_name']?.split(' ')[0] ?? 'N/A',
        lastName: profile['last_name'] ?? (profile['full_name']?.contains(' ') == true ? profile['full_name']?.split(' ')[1] : '') ?? '',
        position: profile['position'] ?? profile['role'] ?? 'Staff',
      ),
      payPeriod: PayPeriod(
        startDate: DateTime.parse(slip['start_date']),
        endDate: DateTime.parse(slip['end_date']),
      ),
      earnings: earnings.map((e) => SalaryLineItem(category: e['category'], amount: (e['amount'] as num).toDouble())).toList(),
      deductions: deductions.map((d) => SalaryLineItem(category: d['category'], amount: (d['amount'] as num).toDouble())).toList(),
      totals: SalaryTotals(
        totalEarnings: (slip['total_earnings'] as num).toDouble(),
        totalDeductions: (slip['total_deductions'] as num).toDouble(),
        netPay: (slip['net_pay'] as num).toDouble(),
      ),
      generatedAt: DateTime.parse(slip['created_at']),
    );
  }

  static SalarySlipModel calculate({
    required EmployeeInfo employee,
    required DateTime startDate,
    required DateTime endDate,
    required double basicSalary,
    required int referredStudents,
    required double bonus,
    required double advanceMoney,
    required double miscellaneous,
    required double leaveDeductionAmount,
    List<SalaryLineItem>? additionalDeductions,
  }) {
    final incentiveAmount = referredStudents * 500.0;
    
    final earnings = [
      SalaryLineItem(category: 'Basic Salary', amount: basicSalary),
      if (incentiveAmount > 0) SalaryLineItem(category: 'Incentive (Ref. Students)', amount: incentiveAmount),
      if (bonus > 0) SalaryLineItem(category: 'Bonus', amount: bonus),
    ];

    final deductions = [
      if (advanceMoney > 0) SalaryLineItem(category: 'Advance Money Recovery', amount: advanceMoney),
      if (leaveDeductionAmount > 0) SalaryLineItem(category: 'Leave/Absent Deduction', amount: leaveDeductionAmount),
      if (miscellaneous > 0) SalaryLineItem(category: 'Miscellaneous', amount: miscellaneous),
    ];

    if (additionalDeductions != null) {
      for (var item in additionalDeductions) {
        if (item.category.toLowerCase().contains('addition') || item.category.toLowerCase().contains('refund')) {
          earnings.add(item);
        } else {
          deductions.add(item);
        }
      }
    }

    final totalEarnings = earnings.fold(0.0, (sum, item) => sum + item.amount);
    final totalDeductions = deductions.fold(0.0, (sum, item) => sum + item.amount);
    final netPay = totalEarnings - totalDeductions;

    return SalarySlipModel(
      employee: employee,
      payPeriod: PayPeriod(startDate: startDate, endDate: endDate),
      earnings: earnings,
      deductions: deductions,
      totals: SalaryTotals(
        totalEarnings: totalEarnings,
        totalDeductions: totalDeductions,
        netPay: netPay,
      ),
      generatedAt: DateTime.now(),
    );
  }
}

class SalarySlipRepository {
  final _supabase = Supabase.instance.client;

  Future<String> saveSalarySlip(SalarySlipModel slip) async {
    // 1. Auto-resolve academic_year_id if not provided
    String? yearId = slip.academicYearId;
    if (yearId == null) {
      try {
        final date = slip.payPeriod.startDate.toIso8601String().split('T')[0];
        final yearRes = await _supabase.from('academic_years')
            .select('id')
            .gte('end_date', date)
            .lte('start_date', date)
            .maybeSingle();
        // Fallback: If no range match, use current active
        if (yearRes != null) {
          yearId = yearRes['id'];
        } else {
          final activeRes = await _supabase.from('academic_years')
              .select('id')
              .eq('is_active', true)
              .maybeSingle();
          yearId = activeRes?['id'];
        }
      } catch (_) {}
    }

    // 2. Save main slip
    final response = await _supabase.from('salary_slips').insert({
      'employee_id': slip.employee.id,
      'academic_year_id': yearId,
      'start_date': slip.payPeriod.startDate.toIso8601String().split('T')[0],
      'end_date': slip.payPeriod.endDate.toIso8601String().split('T')[0],
      'total_earnings': slip.totals.totalEarnings,
      'total_deductions': slip.totals.totalDeductions,
      'net_pay': slip.totals.netPay,
    }).select('id').single();
    
    final slipId = response['id'];

    // 2. Save line items
    if (slip.earnings.isNotEmpty) {
      final earningsInserts = slip.earnings.map((e) => {
        'salary_slip_id': slipId,
        'category': e.category,
        'amount': e.amount,
      }).toList();
      await _supabase.from('salary_earnings').insert(earningsInserts);
    }

    if (slip.deductions.isNotEmpty) {
      final deductionsInserts = slip.deductions.map((d) => {
        'salary_slip_id': slipId,
        'category': d.category,
        'amount': d.amount,
      }).toList();
      await _supabase.from('salary_deductions').insert(deductionsInserts);
    }

    return slipId;
  }

  Future<void> updatePdfUrl(String slipId, String pdfUrl) async {
    await _supabase.from('salary_slips').update({'pdf_url': pdfUrl}).eq('id', slipId);
  }

  Future<List<SalarySlipModel>> fetchSlipsByYear(String teacherId, String startDate, String endDate) async {
    final data = await _supabase
        .from('salary_slips')
        .select('id, employee_id, start_date, end_date, total_earnings, total_deductions, net_pay, created_at, academic_year_id, profiles(id, employee_id, first_name, last_name, full_name, position, role), salary_earnings(id, category, amount), salary_deductions(id, category, amount)')
        .eq('employee_id', teacherId)
        .gte('start_date', startDate)
        .lte('start_date', endDate)
        .order('start_date', ascending: false);

    return (data as List).map((s) => SalarySlipModel.fromDb(
      s, 
      s['salary_earnings'] ?? [], 
      s['salary_deductions'] ?? []
    )).toList();
  }

  Future<List<SalarySlipModel>> fetchAllForTeacher(String teacherId) async {
    final data = await _supabase
        .from('salary_slips')
        .select('id, employee_id, start_date, end_date, total_earnings, total_deductions, net_pay, created_at, academic_year_id, profiles(id, employee_id, first_name, last_name, full_name, position, role), salary_earnings(id, category, amount), salary_deductions(id, category, amount)')
        .eq('employee_id', teacherId)
        .order('start_date', ascending: false);

    return (data as List).map((s) => SalarySlipModel.fromDb(
      s, 
      s['salary_earnings'] ?? [], 
      s['salary_deductions'] ?? []
    )).toList();
  }
  Future<void> deleteSalarySlip(String slipId) async {
    await _supabase.from('salary_slips').delete().eq('id', slipId);
  }

  Future<String> getSignedUrl(String path) async {
    try {
      // If path is a full URL (legacy), just return it
      if (path.startsWith('http')) return path;
      
      return await _supabase.storage
          .from('salary-slips')
          .createSignedUrl(path, 86400); // 24 hours expiry for slips
    } catch (e) {
      return '';
    }
  }
}
