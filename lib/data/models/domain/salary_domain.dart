class SalaryRecord {
  final String userId;
  final double basicSalary;
  final double calculatedBase;
  final double deductions;
  final double netSalary;
  final String monthYear;
  final SalaryStatus status;
  final SalaryMetrics metrics;

  SalaryRecord({
    required this.userId,
    required this.basicSalary,
    required this.calculatedBase,
    required this.deductions,
    required this.netSalary,
    required this.monthYear,
    required this.status,
    required this.metrics,
  });
}

enum SalaryStatus {
  pending,
  approved,
  paid,
  rejected
}

class SalaryMetrics {
  final int daysInMonth;
  final int payableDays;
  final int presentDays;
  final int lateDays;
  final int halfDays;
  final int absentDays;
  final int sandwichDays;
  final int phoneViolations;
  final double totalWorkedHours;
  final bool isEligibleForHolidayPay;
  final int ineligibleHolidayCount;

  SalaryMetrics({
    required this.daysInMonth,
    required this.payableDays,
    required this.presentDays,
    required this.lateDays,
    required this.halfDays,
    required this.absentDays,
    required this.sandwichDays,
    required this.phoneViolations,
    required this.totalWorkedHours,
    required this.isEligibleForHolidayPay,
    required this.ineligibleHolidayCount,
  });
}
