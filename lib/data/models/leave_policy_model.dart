class LeavePolicyModel {
  final String leaveType;
  final String displayName;
  final bool isLimited;
  final double academicYearLimit;
  final double monthlyAccrualAmount;
  final int accrualEligibilityMinDays;
  final double maxCarryForward;
  final String salaryDeductionRule; // paid, unpaid
  final int documentationRequiredDays;
  final String reversalBehavior; // credit_back, no_reversion
  final int minLeadHours;
  final int maxHolidaysForAccrual;
  final bool isActive;

  LeavePolicyModel({
    required this.leaveType,
    required this.displayName,
    required this.isLimited,
    required this.academicYearLimit,
    required this.monthlyAccrualAmount,
    required this.accrualEligibilityMinDays,
    required this.maxCarryForward,
    required this.salaryDeductionRule,
    required this.documentationRequiredDays,
    required this.reversalBehavior,
    required this.minLeadHours,
    required this.maxHolidaysForAccrual,
    required this.isActive,
  });

  factory LeavePolicyModel.fromJson(Map<String, dynamic> json) {
    // Ultimate defensive parsing for all fields
    T safeNum<T extends num>(dynamic val, T fallback) {
      if (val == null) return fallback;
      if (val is T) return val;
      if (val is num) return (T == int ? val.toInt() : val.toDouble()) as T;
      return (T == int ? int.tryParse(val.toString()) : double.tryParse(val.toString())) as T? ?? fallback;
    }

    bool safeBool(dynamic val, bool fallback) {
      if (val == null) return fallback;
      if (val is bool) return val;
      if (val is String) return val.toLowerCase() == 'true';
      if (val is num) return val != 0;
      return fallback;
    }

    return LeavePolicyModel(
      leaveType: json['leave_type']?.toString() ?? '',
      displayName: json['display_name']?.toString() ?? 'Unnamed Policy',
      isLimited: safeBool(json['is_limited'], true),
      academicYearLimit: safeNum<double>(json['academic_year_limit'], 0.0),
      monthlyAccrualAmount: safeNum<double>(json['monthly_accrual_amount'], 0.0),
      accrualEligibilityMinDays: safeNum<int>(json['accrual_eligibility_min_days'], 0),
      maxCarryForward: safeNum<double>(json['max_carry_forward'], 0.0),
      salaryDeductionRule: json['salary_deduction_rule']?.toString() ?? 'unpaid',
      documentationRequiredDays: safeNum<int>(json['documentation_required_days'], 0),
      reversalBehavior: json['reversal_behavior']?.toString() ?? 'credit_back',
      minLeadHours: safeNum<int>(json['min_lead_hours'], 0),
      maxHolidaysForAccrual: safeNum<int>(json['max_holidays_for_accrual'], 4),
      isActive: safeBool(json['is_active'], true),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'leave_type': leaveType,
      'display_name': displayName,
      'is_limited': isLimited,
      'academic_year_limit': academicYearLimit,
      'monthly_accrual_amount': monthlyAccrualAmount,
      'accrual_eligibility_min_days': accrualEligibilityMinDays,
      'max_carry_forward': maxCarryForward,
      'salary_deduction_rule': salaryDeductionRule,
      'documentation_required_days': documentationRequiredDays,
      'reversal_behavior': reversalBehavior,
      'min_lead_hours': minLeadHours,
      'max_holidays_for_accrual': maxHolidaysForAccrual,
      'is_active': isActive,
    };
  }
}
