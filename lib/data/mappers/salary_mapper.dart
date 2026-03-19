import '../models/domain/salary_domain.dart';
import '../models/dto/salary_dto.dart';

class SalaryMapper {
  static SalaryRecord fromDto(SalaryDto dto) {
    final meta = dto.metadata;
    
    return SalaryRecord(
      userId: dto.userId,
      basicSalary: (meta['calculated_base_rate'] as num?)?.toDouble() ?? 0, // Fallback if needed
      calculatedBase: dto.baseSalary,
      deductions: dto.deductions,
      netSalary: dto.netSalary,
      monthYear: dto.monthYear,
      status: _parseStatus(dto.status),
      metrics: SalaryMetrics(
        daysInMonth: (meta['days_in_month'] as num?)?.toInt() ?? 30,
        payableDays: (meta['payable_days'] as num?)?.toInt() ?? 30,
        presentDays: (meta['present_days'] as num?)?.toInt() ?? 0,
        lateDays: (meta['late_days'] as num?)?.toInt() ?? 0,
        halfDays: (meta['half_days'] as num?)?.toInt() ?? 0,
        absentDays: (meta['absent_days'] as num?)?.toInt() ?? 0,
        sandwichDays: (meta['sandwich_days'] as num?)?.toInt() ?? 0,
        phoneViolations: (meta['phone_violations'] as num?)?.toInt() ?? 0,
        totalWorkedHours: (meta['total_hours'] as num?)?.toDouble() ?? 0,
        isEligibleForHolidayPay: meta['holiday_ineligibility_deductions'] == 0,
        ineligibleHolidayCount: (meta['ineligible_holiday_count'] as num?)?.toInt() ?? 0,
      ),
    );
  }

  static SalaryDto toDto(SalaryRecord domain, {String? id, String? academicYearId}) {
    return SalaryDto(
      id: id,
      userId: domain.userId,
      academicYearId: academicYearId,
      monthYear: domain.monthYear,
      baseSalary: domain.calculatedBase,
      deductions: domain.deductions,
      netSalary: domain.netSalary,
      status: domain.status.name,
      metadata: {
        'days_in_month': domain.metrics.daysInMonth,
        'payable_days': domain.metrics.payableDays,
        'present_days': domain.metrics.presentDays,
        'late_days': domain.metrics.lateDays,
        'half_days': domain.metrics.halfDays,
        'absent_days': domain.metrics.absentDays,
        'sandwich_days': domain.metrics.sandwichDays,
        'phone_violations': domain.metrics.phoneViolations,
        'total_hours': domain.metrics.totalWorkedHours,
        'ineligible_holiday_count': domain.metrics.ineligibleHolidayCount,
        'calculated_base_rate': domain.basicSalary,
      },
    );
  }

  static SalaryStatus _parseStatus(String status) {
    return SalaryStatus.values.firstWhere(
      (e) => e.name == status.toLowerCase(),
      orElse: () => SalaryStatus.pending,
    );
  }
}
