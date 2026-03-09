class LeaveBalanceModel {
  final String id;
  final String userId;
  final String academicYearId;
  final String leaveType;
  final double currentBalance;
  final double accumulatedBalance;
  final Map<String, String> monthlyAccruals;
  final DateTime updatedAt;

  LeaveBalanceModel({
    required this.id,
    required this.userId,
    required this.academicYearId,
    required this.leaveType,
    required this.currentBalance,
    required this.accumulatedBalance,
    required this.monthlyAccruals,
    required this.updatedAt,
  });

  factory LeaveBalanceModel.fromJson(Map<String, dynamic> json) {
    return LeaveBalanceModel(
      id: json['id'],
      userId: json['user_id'],
      academicYearId: json['academic_year_id'],
      leaveType: json['leave_type'],
      currentBalance: (json['current_balance'] as num?)?.toDouble() ?? 0.0,
      accumulatedBalance: (json['accumulated_balance'] as num?)?.toDouble() ?? 0.0,
      monthlyAccruals: Map<String, String>.from(json['monthly_accruals'] ?? {}),
      updatedAt: DateTime.parse(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'academic_year_id': academicYearId,
      'leave_type': leaveType,
      'current_balance': currentBalance,
      'accumulated_balance': accumulatedBalance,
      'monthly_accruals': monthlyAccruals,
      'updated_at': updatedAt.toIso8601String(),
    };
  }
}

class LeaveTransactionModel {
  final String id;
  final String balanceId;
  final String type;
  final double amount;
  final String? reason;
  final String? adminId;
  final DateTime createdAt;

  LeaveTransactionModel({
    required this.id,
    required this.balanceId,
    required this.type,
    required this.amount,
    this.reason,
    this.adminId,
    required this.createdAt,
  });

  factory LeaveTransactionModel.fromJson(Map<String, dynamic> json) {
    return LeaveTransactionModel(
      id: json['id'],
      balanceId: json['balance_id'],
      type: json['transaction_type'],
      amount: (json['amount'] as num?)?.toDouble() ?? 0.0,
      reason: json['reason'],
      adminId: json['admin_id'],
      createdAt: DateTime.parse(json['created_at']),
    );
  }
}
