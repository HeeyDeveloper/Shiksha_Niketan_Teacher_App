import 'package:supabase_flutter/supabase_flutter.dart';

class SalarySlipModel {
  final String? id;
  final String employeeId;
  final DateTime startDate;
  final DateTime endDate;
  final double basicSalary;
  final int referredStudents;
  final double incentiveAmount;
  final int totalWorkingDays;
  final int paidLeaves;
  final int unpaidLeaves;
  final double leaveDeductionAmount;
  final double advanceMoney;
  final double miscellaneous;
  final double totalEarnings;
  final double totalDeductions;
  final double netPay;
  final List<AdditionalDeduction>? additionalDeductions;

  SalarySlipModel({
    this.id,
    required this.employeeId,
    required this.startDate,
    required this.endDate,
    required this.basicSalary,
    required this.referredStudents,
    required this.incentiveAmount,
    required this.totalWorkingDays,
    required this.paidLeaves,
    required this.unpaidLeaves,
    required this.leaveDeductionAmount,
    required this.advanceMoney,
    required this.miscellaneous,
    required this.totalEarnings,
    required this.totalDeductions,
    required this.netPay,
    this.additionalDeductions,
  });

  factory SalarySlipModel.calculate({
    required String employeeId,
    required DateTime startDate,
    required DateTime endDate,
    required double basicSalary,
    required int referredStudents,
    required int totalWorkingDays,
    required int paidLeaves,
    required int unpaidLeaves,
    required double advanceMoney,
    required double miscellaneous,
    List<AdditionalDeduction>? additionalDeductions,
  }) {
    final incentiveAmount = referredStudents * 500.0;
    final dailySalary = totalWorkingDays > 0 ? basicSalary / totalWorkingDays : 0.0;
    final leaveDeductionAmount = dailySalary * unpaidLeaves;
    
    final totalEarnings = basicSalary + incentiveAmount;
    
    double additionalTotal = 0;
    if (additionalDeductions != null) {
      for (var d in additionalDeductions) {
        additionalTotal += d.amount;
      }
    }
    
    final totalDeductions = advanceMoney + miscellaneous + leaveDeductionAmount + additionalTotal;
    final netPay = totalEarnings - totalDeductions;

    return SalarySlipModel(
      employeeId: employeeId,
      startDate: startDate,
      endDate: endDate,
      basicSalary: basicSalary,
      referredStudents: referredStudents,
      incentiveAmount: incentiveAmount,
      totalWorkingDays: totalWorkingDays,
      paidLeaves: paidLeaves,
      unpaidLeaves: unpaidLeaves,
      leaveDeductionAmount: leaveDeductionAmount,
      advanceMoney: advanceMoney,
      miscellaneous: miscellaneous,
      totalEarnings: totalEarnings,
      totalDeductions: totalDeductions,
      netPay: netPay,
      additionalDeductions: additionalDeductions,
    );
  }

  Map<String, dynamic> toJson() => {
    'employee_id': employeeId,
    'start_date': startDate.toIso8601String().split('T')[0],
    'end_date': endDate.toIso8601String().split('T')[0],
    'basic_salary': basicSalary,
    'number_of_referred_students': referredStudents,
    'incentive_amount': incentiveAmount,
    'total_working_days': totalWorkingDays,
    'paid_leaves': paidLeaves,
    'unpaid_leaves': unpaidLeaves,
    'leave_deduction_amount': leaveDeductionAmount,
    'advance_money': advanceMoney,
    'miscellaneous': miscellaneous,
    'total_earnings': totalEarnings,
    'total_deductions': totalDeductions,
    'net_pay': netPay,
  };
}

class AdditionalDeduction {
  final String? id;
  final String category;
  final double amount;

  AdditionalDeduction({this.id, required this.category, required this.amount});

  Map<String, dynamic> toJson(String slipId) => {
    'salary_slip_id': slipId,
    'category': category,
    'amount': amount,
  };
}

class SalarySlipRepository {
  final _supabase = Supabase.instance.client;

  Future<void> saveSalarySlip(SalarySlipModel slip) async {
    final response = await _supabase.from('salary_slips').insert(slip.toJson()).select().single();
    final slipId = response['id'];

    if (slip.additionalDeductions != null && slip.additionalDeductions!.isNotEmpty) {
      final inserts = slip.additionalDeductions!.map((d) => d.toJson(slipId)).toList();
      await _supabase.from('salary_additional_deductions').insert(inserts);
    }
  }

  Future<List<Map<String, dynamic>>> getSalarySlips(String employeeId) async {
    final data = await _supabase
        .from('salary_slips')
        .select('*, salary_additional_deductions(*), penalty_appeals(status)')
        .eq('employee_id', employeeId)
        .order('start_date', ascending: false);
    
    return data.map((slip) {
      final appeals = slip['penalty_appeals'] as List?;
      return {
        ...slip,
        'appeal_status': (appeals != null && appeals.isNotEmpty) ? appeals[0]['status'] : null,
      };
    }).toList();
  }
}
