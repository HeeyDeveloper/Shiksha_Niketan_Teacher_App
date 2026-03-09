class MaterialTransaction {
  final String id;
  final String materialId;
  final String actionType;
  final int quantity;
  final int previousQuantity;
  final int updatedQuantity;
  final String? referenceId; // Student or Admin UUID
  final String? notes;
  final String? performedBy;
  final DateTime createdAt;

  // Additional relations if joined
  final String? materialName;
  final String? performedByName;

  MaterialTransaction({
    required this.id,
    required this.materialId,
    required this.actionType,
    required this.quantity,
    required this.previousQuantity,
    required this.updatedQuantity,
    this.referenceId,
    this.notes,
    this.performedBy,
    required this.createdAt,
    this.materialName,
    this.performedByName,
  });

  factory MaterialTransaction.fromJson(Map<String, dynamic> json) {
    return MaterialTransaction(
      id: json['transaction_id'] as String,
      materialId: json['material_id'] as String,
      actionType: json['action_type'] as String,
      quantity: json['quantity'] as int,
      previousQuantity: json['previous_quantity'] as int,
      updatedQuantity: json['updated_quantity'] as int,
      referenceId: json['reference_id'] as String?,
      notes: json['notes'] as String?,
      performedBy: json['performed_by'] as String?,
      createdAt: DateTime.parse(json['created_at'] as String),
      materialName: json['materials']?['material_name'] as String?,
      performedByName: json['profiles']?['full_name'] as String?,
    );
  }
}
