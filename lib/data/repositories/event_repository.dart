import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/utils/stream_resilience.dart';

class EventRepository {
  final _supabase = Supabase.instance.client;

  Future<List<Map<String, dynamic>>> getEventTypes() async {
    final response = await _supabase
        .from('event_types')
        .select()
        .order('name');
    return List<Map<String, dynamic>>.from(response);
  }

  Future<List<Map<String, dynamic>>> getEvents({DateTime? start, DateTime? end}) async {
    var query = _supabase.from('campus_events').select('*, event_types(*)');
    
    if (start != null) {
      query = query.gte('end_date', start.toIso8601String().split('T')[0]);
    }
    if (end != null) {
      query = query.lte('start_date', end.toIso8601String().split('T')[0]);
    }

    // Also fetch recurring events that might have ended after the start date
    // or are still active. Note: Complex recurrence filtering is done on the client side
    // to keep the query simple and efficient.
    
    final response = await query.order('start_date').order('start_time');
    return List<Map<String, dynamic>>.from(response);
  }

  // Check for conflicts
  Future<List<Map<String, dynamic>>> checkConflicts(
    String startDate, 
    String endDate, 
    String startTime, 
    String endTime, 
    {String? excludeId}
  ) async {
    var query = _supabase.from('campus_events').select()
        .eq('event_status', 'Scheduled')
        .lte('start_date', endDate)
        .gte('end_date', startDate)
        .lt('start_time', endTime)
        .gt('end_time', startTime);

    if (excludeId != null) {
      query = query.neq('id', excludeId);
    }

    final response = await query;
    return List<Map<String, dynamic>>.from(response);
  }

  // RSVP Management
  Future<void> updateRSVP(String eventId, String status) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return;

    await _supabase.from('event_rsvps').upsert({
      'event_id': eventId,
      'user_id': user.id,
      'status': status,
      'responded_at': DateTime.now().toIso8601String(),
    }, onConflict: 'event_id,user_id');
  }

  Future<Map<String, dynamic>?> getUserRSVP(String eventId) async {
    final user = _supabase.auth.currentUser;
    if (user == null) return null;

    final response = await _supabase.from('event_rsvps')
        .select()
        .eq('event_id', eventId)
        .eq('user_id', user.id)
        .maybeSingle();
    return response;
  }

  Future<Map<String, int>> getRSVPStats(String eventId) async {
    final response = await _supabase.from('event_rsvps')
        .select('status')
        .eq('event_id', eventId);
    
    final stats = {'confirmed': 0, 'declined': 0, 'pending': 0};
    for (final r in response) {
      final status = r['status'] as String;
      if (stats.containsKey(status)) {
        stats[status] = stats[status]! + 1;
      }
    }
    return stats;
  }

  Stream<List<Map<String, dynamic>>> watchEvents() {
    return StreamResilience.resilientStream(
      () => _supabase
          .from('campus_events')
          .stream(primaryKey: ['id'])
          .order('start_date')
          .order('start_time')
          .map((data) => List<Map<String, dynamic>>.from(data)),
      debugLabel: 'Events',
    );
  }

  Future<void> createEvent(Map<String, dynamic> eventData) async {
    final user = _supabase.auth.currentUser;
    if (user != null) {
      eventData['created_by'] = user.id;
    }
    await _supabase.from('campus_events').insert(eventData);
  }

  Future<void> updateEvent(String id, Map<String, dynamic> eventData) async {
    await _supabase.from('campus_events').update(eventData).eq('id', id);
  }

  Future<void> deleteEvent(String id) async {
    await _supabase.from('campus_events').delete().eq('id', id);
  }

  Future<void> duplicateEvent(String id) async {
    final event = await _supabase.from('campus_events').select().eq('id', id).single();
    final Map<String, dynamic> newEvent = Map.from(event);
    newEvent.remove('id');
    newEvent.remove('created_at');
    newEvent.remove('updated_at');
    newEvent['event_name'] = '${newEvent['event_name']} (Copy)';
    await createEvent(newEvent);
  }

  Future<void> cancelEvent(String id) async {
    await _supabase.from('campus_events').update({'event_status': 'Cancelled'}).eq('id', id);
  }

  Future<void> deleteAllEvents() async {
    await _supabase.from('campus_events').delete().neq('id', '00000000-0000-0000-0000-000000000000'); // Standard way to delete all rows in Supabase
  }
}
