class PurchaseRequest {
  final String id;
  final String userId;
  final String? userName; // From profiles join
  final String? materialId;
  final String itemName;
  final String? description;
  final int quantity;
  final double estimatedPrice;
  final String status;
  final String? adminNotes;
  final bool isUrgent;
  final bool autoLogExpense;
  final DateTime createdAt;
  final DateTime updatedAt;

  PurchaseRequest({
    required this.id,
    required this.userId,
    this.userName,
    this.materialId,
    required this.itemName,
    this.description,
    required this.quantity,
    required this.estimatedPrice,
    required this.status,
    this.adminNotes,
    this.isUrgent = false,
    this.autoLogExpense = true,
    required this.createdAt,
    required this.updatedAt,
  });

  factory PurchaseRequest.fromJson(Map<String, dynamic> json) {
    return PurchaseRequest(
      id: json['id'],
      userId: json['user_id'],
      userName: json['profiles']?['full_name'],
      materialId: json['material_id'],
      itemName: json['item_name'],
      description: json['description'],
      quantity: json['quantity'] ?? 1,
      estimatedPrice: (json['estimated_price'] as num?)?.toDouble() ?? 0.0,
      status: json['status'],
      adminNotes: json['admin_notes'],
      isUrgent: json['is_urgent'] ?? false,
      autoLogExpense: json['auto_log_expense'] ?? true,
      createdAt: DateTime.parse(json['created_at']),
      updatedAt: DateTime.parse(json['updated_at']),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'user_id': userId,
      'material_id': materialId,
      'item_name': itemName,
      'description': description,
      'quantity': quantity,
      'estimated_price': estimatedPrice,
      'status': status,
      'admin_notes': adminNotes,
      'is_urgent': isUrgent,
      'auto_log_expense': autoLogExpense,
    };
  }
}
