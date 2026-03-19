class EligibilityEngine {
  /// Checks if the staff is eligible for holiday pay (365 days rule).
  bool isEligibleForHolidayPay(DateTime? joiningDate, DateTime referenceDate) {
    if (joiningDate == null) return false;
    
    // Sundays are always eligible regardless of joining date
    if (referenceDate.weekday == DateTime.sunday) return true;

    final difference = referenceDate.difference(joiningDate).inDays;
    return difference >= 365;
  }

  /// Calculates deductions for holidays the staff is not eligible for.
  double calculateHolidayIneligibilityDeductions({
    required List<String> holidayDates,
    required DateTime? joiningDate,
    required double perDayRate,
  }) {
    if (joiningDate == null) return 0;

    double deductions = 0;
    for (var hDateStr in holidayDates) {
      final hDate = DateTime.parse(hDateStr.contains('T') ? hDateStr : '${hDateStr}T00:00:00');
      
      // Sundays are exempt from the 365 day rule
      if (hDate.weekday == DateTime.sunday) continue;

      if (!isEligibleForHolidayPay(joiningDate, hDate)) {
        deductions += perDayRate;
      }
    }
    return deductions;
  }

  int countIneligibleHolidays({
    required List<String> holidayDates,
    required DateTime? joiningDate,
  }) {
    if (joiningDate == null) return 0;
    int count = 0;
    for (var hDateStr in holidayDates) {
      final hDate = DateTime.parse(hDateStr.contains('T') ? hDateStr : '${hDateStr}T00:00:00');
      if (hDate.weekday == DateTime.sunday) continue;
      if (!isEligibleForHolidayPay(joiningDate, hDate)) count++;
    }
    return count;
  }
}
