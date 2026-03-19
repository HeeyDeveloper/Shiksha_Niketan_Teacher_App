class PenaltyEngine {
  /// Calculates deductions for late marks and phone violations.
  double calculateLateDeductions({
    required int lateDays,
    required double perDayRate,
    required double latePenaltyAmount,
    required String salaryType,
  }) {
    if (salaryType != 'fixed') return 0; // Penalties usually apply to fixed salary

    // Rule: 3 Lates = 1 Absent Day deduction.
    final int groupsOfThree = lateDays ~/ 3;
    final int remainingLates = lateDays % 3;

    final double groupDeductions = groupsOfThree * perDayRate;
    final double individualDeductions = remainingLates * latePenaltyAmount;

    return groupDeductions + individualDeductions;
  }

  double calculatePhoneDeductions(int violationCount) {
    return violationCount * 50.0; // Rule 6 Default
  }

  double calculateAbsentDeductions({
    required int absentDays,
    required double halfDays,
    required double perDayRate,
  }) {
    return (absentDays + (halfDays * 0.5)) * perDayRate;
  }
}
