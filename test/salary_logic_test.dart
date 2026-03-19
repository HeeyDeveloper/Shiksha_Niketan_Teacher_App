import 'package:flutter_test/flutter_test.dart';
import 'package:shiksha_niketan/data/services/salary/salary_calculator.dart';
import 'package:shiksha_niketan/data/services/salary/penalty_engine.dart';
import 'package:shiksha_niketan/data/services/salary/eligibility_engine.dart';

void main() {
  group('SalaryCalculator Tests', () {
    final calculator = SalaryCalculator();
    final start = DateTime(2024, 3, 1);
    final end = DateTime(2024, 3, 31);

    test('Full month calculation for fixed salary', () {
      final result = calculator.calculateProratedBase(
        basicSalary: 30000,
        daysInMonth: 31,
        salaryType: 'fixed',
        startOfMonth: start,
        endOfMonth: end,
      );
      expect(result, 30000);
    });

    test('Mid-month join (15th)', () {
      final result = calculator.calculateProratedBase(
        basicSalary: 31000,
        daysInMonth: 31,
        salaryType: 'fixed',
        startOfMonth: start,
        endOfMonth: end,
        dateOfJoining: DateTime(2024, 3, 15),
      );
      // 31 - 15 + 1 = 17 payable days
      expect(result.round(), ((31000 / 31) * 17).round());
    });

    test('Mid-month resignation (LWD on 10th)', () {
      final result = calculator.calculateProratedBase(
        basicSalary: 31000,
        daysInMonth: 31,
        salaryType: 'fixed',
        startOfMonth: start,
        endOfMonth: end,
        lastWorkingDay: DateTime(2024, 3, 10),
      );
      expect(result.round(), ((31000 / 31) * 10).round());
    });

    test('Zero working days (Resigned before month start)', () {
      final result = calculator.calculateProratedBase(
        basicSalary: 31000,
        daysInMonth: 31,
        salaryType: 'fixed',
        startOfMonth: start,
        endOfMonth: end,
        lastWorkingDay: DateTime(2024, 2, 28),
      );
      expect(result, 0);
    });
  });

  group('PenaltyEngine Tests', () {
    final penalty = PenaltyEngine();

    test('Rule: 3 Late Marks = 1 Day Deduction', () {
      final lateDed = penalty.calculateLateDeductions(
        lateDays: 3,
        perDayRate: 1000,
        latePenaltyAmount: 50,
        salaryType: 'fixed',
      );
      expect(lateDed, 1000);
    });

    test('2 Late Marks = Penalty per mark only', () {
      final lateDed = penalty.calculateLateDeductions(
        lateDays: 2,
        perDayRate: 1000,
        latePenaltyAmount: 50,
        salaryType: 'fixed',
      );
      expect(lateDed, 100);
    });

    test('Phone Violations Stacking', () {
      final result = penalty.calculatePhoneDeductions(2);
      expect(result, 100);
    });

    test('Absent Deductions (1 absent + 1 half day)', () {
      final result = penalty.calculateAbsentDeductions(
        absentDays: 1,
        halfDays: 1,
        perDayRate: 1000,
      );
      expect(result, 1500);
    });
  });

  group('EligibilityEngine Tests', () {
    final eligibility = EligibilityEngine();
    final joiningDate = DateTime(2023, 1, 1);

    test('364 days service -> Not eligible for holiday pay', () {
      // Joining Jan 1, 2023. Dec 30, 2023 is 363 days later. 
      // Diff = (Dec 30 - Jan 1) = 363 days.
      final holidayDate = DateTime(2023, 12, 30); 
      final result = eligibility.isEligibleForHolidayPay(joiningDate, holidayDate);
      expect(result, false);
    });

    test('Sunday is always paid regardless of tenure (Rule 3)', () {
      final sunday = DateTime(2023, 1, 1); // Sunday
      final result = eligibility.isEligibleForHolidayPay(joiningDate, sunday);
      expect(result, true);
    });

    test('Deduction for ineligible holiday', () {
      final result = eligibility.calculateHolidayIneligibilityDeductions(
        joiningDate: DateTime(2024, 1, 1),
        holidayDates: ['2024-01-02'], // Tuesday
        perDayRate: 1000,
      );
      expect(result, 1000);
    });
  });
}
