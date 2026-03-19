class SalaryCalculator {
  /// Calculates the payable days and base salary based on joining/resignation dates.
  double calculateProratedBase({
    required double basicSalary,
    required String salaryType,
    required int daysInMonth,
    required DateTime startOfMonth,
    required DateTime endOfMonth,
    DateTime? dateOfJoining,
    DateTime? lastWorkingDay,
  }) {
    int payableDaysInMonth = daysInMonth;

    // Prorate for joining date (New Feature addition for robustness)
    if (dateOfJoining != null) {
      if (dateOfJoining.isAfter(endOfMonth)) {
        payableDaysInMonth = 0;
      } else if (dateOfJoining.isAfter(startOfMonth)) {
        // Example: Joins on 10th. Payable = 30 - 10 + 1 = 21 days.
        payableDaysInMonth = daysInMonth - dateOfJoining.day + 1;
      }
    }

    // Prorate for resignation (LWD)
    if (lastWorkingDay != null) {
      if (lastWorkingDay.isBefore(startOfMonth)) {
        payableDaysInMonth = 0;
      } else if (lastWorkingDay.isBefore(endOfMonth)) {
        // If they joined mid-month and left mid-month, we take the overlap
        if (dateOfJoining != null && dateOfJoining.isAfter(startOfMonth)) {
           payableDaysInMonth = lastWorkingDay.day - dateOfJoining.day + 1;
        } else {
           payableDaysInMonth = lastWorkingDay.day;
        }
      }
    }

    if (payableDaysInMonth < 0) payableDaysInMonth = 0;
    if (payableDaysInMonth > daysInMonth) payableDaysInMonth = daysInMonth;

    if (salaryType == 'fixed' && payableDaysInMonth < daysInMonth) {
      return (basicSalary / daysInMonth) * payableDaysInMonth;
    }

    return basicSalary;
  }

  /// Helper to get the payable day count for metadata
  int calculatePayableDays({
    required int daysInMonth,
    required DateTime startOfMonth,
    required DateTime endOfMonth,
    DateTime? dateOfJoining,
    DateTime? lastWorkingDay,
  }) {
    int payableDays = daysInMonth;
    if (dateOfJoining != null) {
      if (dateOfJoining.isAfter(endOfMonth)) return 0;
      if (dateOfJoining.isAfter(startOfMonth)) {
        payableDays = daysInMonth - dateOfJoining.day + 1;
      }
    }
    if (lastWorkingDay != null) {
      if (lastWorkingDay.isBefore(startOfMonth)) return 0;
      if (lastWorkingDay.isBefore(endOfMonth)) {
        if (dateOfJoining != null && dateOfJoining.isAfter(startOfMonth)) {
          payableDays = lastWorkingDay.day - dateOfJoining.day + 1;
        } else {
          payableDays = lastWorkingDay.day;
        }
      }
    }
    return payableDays < 0 ? 0 : (payableDays > daysInMonth ? daysInMonth : payableDays);
  }
}
