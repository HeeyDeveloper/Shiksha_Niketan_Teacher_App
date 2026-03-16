import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/material_model.dart';
import '../models/material_transaction_model.dart';
import '../models/student_material_allocation_model.dart';
import '../../core/utils/stream_resilience.dart';

class InventoryRepository {
  final _supabase = Supabase.instance.client;

  // ---------------------------------------------------------------------------
  // Dashboard & KPIs
  // ---------------------------------------------------------------------------
  Future<Map<String, dynamic>> getInventoryKPIs() async {
    final res = await _supabase.from('materials').select('status, quantity_available, unit_price, category');
    
    int totalItems = res.length;
    int inStock = 0;
    int lowStock = 0;
    int outOfStock = 0;
    double totalValue = 0;
    Map<String, int> categoryBreakdown = {};

    for (var m in res) {
      final status = m['status'] as String;
      final qty = m['quantity_available'] as int;
      final price = (m['unit_price'] as num).toDouble();
      final category = m['category'] as String?;
      
      if (status == 'In Stock') inStock++;
      if (status == 'Low Stock') lowStock++;
      if (status == 'Out of Stock') outOfStock++;
      
      totalValue += (qty * price);

      if (category != null && category.isNotEmpty) {
        categoryBreakdown[category] = (categoryBreakdown[category] ?? 0) + qty;
      }
    }

    return {
      'totalMaterials': totalItems,
      'inStock': inStock,
      'lowStock': lowStock,
      'outOfStock': outOfStock,
      'totalValue': totalValue,
      'categoryBreakdown': categoryBreakdown,
    };
  }

  // ---------------------------------------------------------------------------
  // Materials CRUD
  // ---------------------------------------------------------------------------
  Future<List<Material>> getMaterials({String? category, String? status}) async {
    Map<String, Object> filters = {};
    if (category != null && category != 'All') {
      filters['category'] = category;
    }
    if (status != null && status != 'All') {
      filters['status'] = status;
    }
    
    final res = await _supabase.from('materials').select().match(filters).eq('is_active', true).order('material_name');
    return (res as List).map((m) => Material.fromJson(m)).toList();
  }

  Stream<List<Material>> getMaterialsStream() {
    return StreamResilience.resilientStream(
      () => _supabase
          .from('materials')
          .stream(primaryKey: ['material_id'])
          .eq('is_active', true)
          .order('material_name')
          .map((data) => data.map((m) => Material.fromJson(m)).toList()),
      debugLabel: 'Materials',
    );
  }

  Future<List<String>> getUniqueCategories() async {
    final res = await _supabase.from('materials').select('category');
    final Set<String> categories = {};
    for (var m in res) {
      if (m['category'] != null) {
        categories.add(m['category'].toString());
      }
    }
    return categories.toList()..sort();
  }

  Future<void> addMaterial(Map<String, dynamic> data, String adminId) async {
    final qty = data['quantity_available'] as int;
    // 1. Insert Material
    final res = await _supabase.from('materials').insert(data).select().single();
    final newId = res['material_id'];

    // 2. Log initial stock
    if (qty > 0) {
      await _supabase.from('material_transactions').insert({
        'material_id': newId,
        'action_type': 'Add',
        'quantity': qty,
        'previous_quantity': 0,
        'updated_quantity': qty,
        'notes': 'Initial Stock',
        'performed_by': adminId,
      });
    }
  }

  Future<void> updateMaterial(String materialId, Map<String, dynamic> data) async {
    await _supabase.from('materials').update(data).eq('material_id', materialId);
  }

  Future<void> adjustStock(String materialId, int currentQty, int adjustQty, String actionType, String reason, String adminId) async {
    final updatedQty = actionType == 'Add' ? (currentQty + adjustQty) : (currentQty - adjustQty);
    if (updatedQty < 0) throw Exception('Cannot reduce stock below 0.');

    // 1. Update Material Qty
    await _supabase.from('materials').update({
      'quantity_available': updatedQty
    }).eq('material_id', materialId);

    // 2. Log Transaction
    await _supabase.from('material_transactions').insert({
      'material_id': materialId,
      'action_type': actionType,
      'quantity': adjustQty,
      'previous_quantity': currentQty,
      'updated_quantity': updatedQty,
      'notes': reason,
      'performed_by': adminId,
    });
  }

  Future<void> deleteMaterial(String materialId) async {
    // Soft delete by marking as inactive
    await _supabase.from('materials').update({'is_active': false}).eq('material_id', materialId);
  }

  // ---------------------------------------------------------------------------
  // Allocations & Pending Distribution
  // ---------------------------------------------------------------------------
  Future<List<StudentMaterialAllocation>> getPendingDistributions() async {
    final res = await _supabase.from('student_material_allocations').select(
      '*, students(full_name, student_academic_records(class_name)), materials(material_name, is_set)'
    ).eq('delivery_status', 'Pending').order('allocated_at', ascending: false);

    return (res as List).map((a) => StudentMaterialAllocation.fromJson(a)).toList();
  }

  Stream<List<StudentMaterialAllocation>> getPendingDistributionsStream() {
    return StreamResilience.resilientStream(
      () => _supabase
          .from('student_material_allocations')
          .stream(primaryKey: ['allocation_id'])
          .eq('delivery_status', 'Pending')
          .asyncMap((_) => getPendingDistributions()),
      debugLabel: 'PendingDistributions',
    );
  }

  Future<void> markAsDelivered(String allocationId, String materialId, int quantity, String adminId) async {
    // Check if stock is available now
    final matRes = await _supabase.from('materials').select('quantity_available').eq('material_id', materialId).single();
    final currentQty = matRes['quantity_available'] as int;

    if (currentQty < quantity) {
      throw Exception('Not enough stock available to deliver this item pending order.');
    }

    // 1. Update allocation status
    await _supabase.from('student_material_allocations').update({
      'delivery_status': 'Delivered',
      'delivered_at': DateTime.now().toIso8601String(),
    }).eq('allocation_id', allocationId);

    // 2. Deduct Stock
    final updatedQty = currentQty - quantity;
    await _supabase.from('materials').update({'quantity_available': updatedQty}).eq('material_id', materialId);

    // 3. Log Transaction
    await _supabase.from('material_transactions').insert({
      'material_id': materialId,
      'action_type': 'Deliver',
      'quantity': quantity,
      'previous_quantity': currentQty,
      'updated_quantity': updatedQty,
      'notes': 'Delivered pending backorder',
      'reference_id': allocationId,
      'performed_by': adminId,
    });
  }

  // ---------------------------------------------------------------------------
  // Transactions Ledger
  // ---------------------------------------------------------------------------
  Future<List<MaterialTransaction>> getTransactions() async {
    final res = await _supabase.from('material_transactions').select(
      '*, materials(material_name)'
    ).order('created_at', ascending: false).limit(200);

    return (res as List).map((t) => MaterialTransaction.fromJson(t)).toList();
  }

  Stream<List<MaterialTransaction>> getTransactionsStream() {
    return StreamResilience.resilientStream(
      () => _supabase
          .from('material_transactions')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false)
          .limit(200)
          .asyncMap((_) => getTransactions()),
      debugLabel: 'InventoryTransactions',
    );
  }

  Future<void> deleteAllTransactions() async {
    await _supabase.from('material_transactions').delete().neq('id', '00000000-0000-0000-0000-000000000000');
  }
}
