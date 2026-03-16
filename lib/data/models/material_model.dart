class Material {
  final String id;
  final String name;
  final String category;
  final String? size;
  final bool isSet;
  final double unitPrice;
  final int quantityAvailable;
  final int reorderLevel;
  final String status;
  final bool isActive;

  Material({
    required this.id,
    required this.name,
    required this.category,
    this.size,
    required this.isSet,
    required this.unitPrice,
    required this.quantityAvailable,
    required this.reorderLevel,
    required this.status,
    this.isActive = true,
  });

  factory Material.fromJson(Map<String, dynamic> json) {
    return Material(
      id: json['material_id'] as String,
      name: json['material_name'] as String,
      category: json['category'] as String,
      size: json['size'] as String?,
      isSet: json['is_set'] as bool,
      unitPrice: (json['unit_price'] as num).toDouble(),
      quantityAvailable: json['quantity_available'] as int,
      reorderLevel: json['reorder_level'] as int,
      status: json['status'] as String,
      isActive: json['is_active'] as bool? ?? true,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'material_name': name,
      'category': category,
      'size': size,
      'is_set': isSet,
      'unit_price': unitPrice,
      'quantity_available': quantityAvailable,
      'reorder_level': reorderLevel,
      'is_active': isActive,
    };
  }
}
