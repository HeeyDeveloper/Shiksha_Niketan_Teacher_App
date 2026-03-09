class StudentMaterialAllocation {
  final String id;
  final String studentId;
  final String materialId;
  final int quantity;
  final double unitPrice;
  final double totalPrice;
  final String paymentStatus;
  final String deliveryStatus;
  final DateTime allocatedAt;
  final DateTime? deliveredAt;

  // Joined fields
  final String? studentName;
  final String? className;
  final String? materialName;
  final bool? isSet;

  StudentMaterialAllocation({
    required this.id,
    required this.studentId,
    required this.materialId,
    required this.quantity,
    required this.unitPrice,
    required this.totalPrice,
    required this.paymentStatus,
    required this.deliveryStatus,
    required this.allocatedAt,
    this.deliveredAt,
    this.studentName,
    this.className,
    this.materialName,
    this.isSet,
  });

  factory StudentMaterialAllocation.fromJson(Map<String, dynamic> json) {
    return StudentMaterialAllocation(
      id: json['allocation_id'] as String,
      studentId: json['student_id'] as String,
      materialId: json['material_id'] as String,
      quantity: json['quantity'] as int,
      unitPrice: (json['unit_price'] as num).toDouble(),
      totalPrice: (json['total_price'] as num).toDouble(),
      paymentStatus: json['payment_status'] as String,
      deliveryStatus: json['delivery_status'] as String,
      allocatedAt: DateTime.parse(json['allocated_at'] as String),
      deliveredAt: json['delivered_at'] != null ? DateTime.parse(json['delivered_at'] as String) : null,
      studentName: json['students']?['full_name'] as String?,
      className: (json['students']?['student_academic_records'] as List?)?.isNotEmpty == true 
          ? json['students']['student_academic_records'][0]['class_name'] as String?
          : null,
      materialName: json['materials']?['material_name'] as String?,
      isSet: json['materials']?['is_set'] as bool?,
    );
  }
}
