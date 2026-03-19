class SalaryDto {
  final String? id;
  final String userId;
  final String? academicYearId;
  final String monthYear;
  final double baseSalary;
  final double bonus;
  final double deductions;
  final double adjustments;
  final double netSalary;
  final String status;
  final Map<String, dynamic> metadata;
  final DateTime? approvedAt;
  final String? approvedBy;

  SalaryDto({
    this.id,
    required this.userId,
    this.academicYearId,
    required this.monthYear,
    required this.baseSalary,
    this.bonus = 0,
    this.deductions = 0,
    this.adjustments = 0,
    required this.netSalary,
    required this.status,
    this.metadata = const {},
    this.approvedAt,
    this.approvedBy,
  });

  factory SalaryDto.fromSupabase(Map<String, dynamic> map) {
    return SalaryDto(
      id: map['id'],
      userId: map['user_id'],
      academicYearId: map['academic_year_id'],
      monthYear: map['month_year'],
      baseSalary: (map['base_salary'] as num?)?.toDouble() ?? 0,
      bonus: (map['bonus'] as num?)?.toDouble() ?? 0,
      deductions: (map['deductions'] as num?)?.toDouble() ?? 0,
      adjustments: (map['adjustment_amount'] as num?)?.toDouble() ?? 0,
      netSalary: (map['net_salary'] as num?)?.toDouble() ?? 0,
      status: map['status'] ?? 'pending',
      metadata: map['metadata'] is Map ? Map<String, dynamic>.from(map['metadata']) : {},
      approvedAt: map['approved_at'] != null ? DateTime.parse(map['approved_at']) : null,
      approvedBy: map['approved_by'],
    );
  }

  Map<String, dynamic> toSupabase() {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      if (academicYearId != null) 'academic_year_id': academicYearId,
      'month_year': monthYear,
      'base_salary': baseSalary,
      'bonus': bonus,
      'deductions': deductions,
      'adjustment_amount': adjustments,
      'net_salary': netSalary,
      'status': status,
      'metadata': metadata,
      if (approvedAt != null) 'approved_at': approvedAt!.toIso8601String(),
      if (approvedBy != null) 'approved_by': approvedBy,
    };
  }
}
