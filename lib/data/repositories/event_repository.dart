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
      // Find events that intersect with the given range (start, end)
      // or simply fetch all if no specific start/end provided for filtering.
      // But usually this is used for "all events in a month"
      query = query.gte('end_date', start.toIso8601String().split('T')[0]);
    }
    if (end != null) {
      query = query.lte('start_date', end.toIso8601String().split('T')[0]);
    }

    final response = await query.order('start_date').order('start_time');
    return List<Map<String, dynamic>>.from(response);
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
