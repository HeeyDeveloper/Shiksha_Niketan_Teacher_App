import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/purchase_request_model.dart';
import '../../core/utils/stream_resilience.dart';

class PurchaseRequestRepository {
  final _supabase = Supabase.instance.client;

  Future<List<PurchaseRequest>> getMyRequests() async {
    final res = await _supabase
        .from('purchase_requests')
        .select('*, profiles(full_name)')
        .eq('user_id', _supabase.auth.currentUser!.id)
        .order('created_at', ascending: false);
    
    return (res as List).map((r) => PurchaseRequest.fromJson(r)).toList();
  }

  Future<List<PurchaseRequest>> getAllRequests() async {
    final res = await _supabase
        .from('purchase_requests')
        .select('*, profiles(full_name)')
        .order('created_at', ascending: false);
    
    return (res as List).map((r) => PurchaseRequest.fromJson(r)).toList();
  }

  Stream<List<PurchaseRequest>> getAdminRequestsStream() {
    return StreamResilience.resilientStream(
      () => _supabase
          .from('purchase_requests')
          .stream(primaryKey: ['id'])
          .order('created_at', ascending: false)
          .asyncMap((_) => getAllRequests()),
      debugLabel: 'AdminPurchaseRequests',
    );
  }

  Stream<List<PurchaseRequest>> getMyRequestsStream() {
    return StreamResilience.resilientStream(
      () => _supabase
          .from('purchase_requests')
          .stream(primaryKey: ['id'])
          .eq('user_id', _supabase.auth.currentUser!.id)
          .order('created_at', ascending: false)
          .asyncMap((_) => getMyRequests()),
      debugLabel: 'MyPurchaseRequests',
    );
  }

  Future<void> submitRequest(PurchaseRequest request) async {
    await _supabase.from('purchase_requests').insert(request.toJson());
  }

  Future<void> updateRequestStatus(String id, String status, {String? adminNotes}) async {
    final updates = {
      'status': status,
      if (adminNotes != null) 'admin_notes': adminNotes,
    };
    await _supabase.from('purchase_requests').update(updates).eq('id', id);
  }
}
