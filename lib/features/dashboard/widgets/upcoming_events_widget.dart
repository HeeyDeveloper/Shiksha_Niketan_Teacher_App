import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/navigation/app_navigation_provider.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../data/repositories/event_repository.dart';
import '../../calendar/calendar_screen.dart';

class UpcomingEventsWidget extends ConsumerStatefulWidget {
  final String userRole;
  const UpcomingEventsWidget({super.key, required this.userRole});

  @override
  ConsumerState<UpcomingEventsWidget> createState() => _UpcomingEventsWidgetState();
}

class _UpcomingEventsWidgetState extends ConsumerState<UpcomingEventsWidget> {
  final _eventRepo = EventRepository();
  List<Map<String, dynamic>> _eventTypes = [];
  Stream<List<Map<String, dynamic>>>? _eventStream;
  List<Map<String, dynamic>>? _fallbackEvents;
  bool _hasStreamError = false;

  @override
  void initState() {
    super.initState();
    _fetchTypes();
  }

  Future<void> _fetchTypes() async {
    try {
      final types = await _eventRepo.getEventTypes();
      if (mounted) {
        setState(() {
          _eventTypes = types;
          _initStream();
        });
      }
    } catch (_) {
      // Logic handled via build method states
    }
  }

  void _initStream() {
    setState(() {
      _hasStreamError = false;
      _eventStream = _eventRepo.watchEvents();
    });
  }

  Future<void> _fetchManualFallback() async {
    try {
      final events = await _eventRepo.getEvents();
      if (mounted) {
        setState(() {
          _fallbackEvents = events;
          _hasStreamError = true;
        });
      }
    } catch (e) {
      debugPrint('Fallback fetch failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_eventStream == null) {
      return const SizedBox(height: 100, child: Center(child: CircularProgressIndicator(color: Color(0xFFF2A23A))));
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _eventStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          // If stream fails, try to load via manual fallback if not already done
          if (!_hasStreamError && _fallbackEvents == null) {
            _fetchManualFallback();
          }

          if (_fallbackEvents != null) {
            return _buildEventsContent(_fallbackEvents!, isFallback: true);
          }

          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.red.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.red.withValues(alpha: 0.2)),
            ),
            child: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.redAccent, size: 20),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Realtime sync issue. Tap to retry.',
                    style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.refresh, color: Color(0xFFF2A23A)),
                  onPressed: _initStream,
                ),
              ],
            ),
          );
        }

        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const SizedBox(height: 100, child: Center(child: CircularProgressIndicator(color: Color(0xFFF2A23A))));
        }

        final events = snapshot.data ?? [];
        return _buildEventsContent(events);
      },
    );
  }

  Widget _buildEventsContent(List<Map<String, dynamic>> events, {bool isFallback = false}) {
    final now = DateTime.now();
        final todayStr = DateFormat('yyyy-MM-dd').format(now);

        final filtered = events.where((e) {
          final startDate = e['start_date'] as String?;
          final endDate = e['end_date'] as String?;
          final endTime = e['end_time'] as String?;
          
          if (startDate == null) return false;
          
          // Hide past events (those that have already ended)
          try {
            // If no end_time provided, assume end of day (23:59:59)
            final eventEndDt = DateTime.parse('${endDate ?? startDate} ${endTime ?? "23:59:59"}');
            if (eventEndDt.isBefore(now)) return false;
          } catch (_) {
            // Fallback to simple date check if parsing fails
            if (startDate.compareTo(todayStr) < 0) return false;
          }

          final scope = e['visibility_scope'] ?? 'All Users';
          final role = widget.userRole.toLowerCase();
          
          if (role == 'admin') return true;
          if (scope == 'Admin Only') return false;
          if (scope == 'Staff Only') return true;
          return scope == 'All Users';
        }).take(5).toList();

        if (filtered.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              children: [
                const Icon(Icons.event_available, color: Colors.white24, size: 40),
                const SizedBox(height: 12),
                Text('No upcoming events', style: GoogleFonts.outfit(color: Colors.white38)),
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('UPCOMING EVENTS', style: GoogleFonts.outfit(color: const Color(0xFFF2A23A), fontWeight: FontWeight.bold, letterSpacing: 1.2, fontSize: 13)),
                  TextButton(
                    onPressed: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.calendar),
                    child: Text('View All', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
                  ),
                ],
              ),
            ),
            ...filtered.map((e) => GestureDetector(
              onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.calendar),
              child: _buildEventCard(e),
            )),
          ],
        );
  }

  Widget _buildEventCard(Map<String, dynamic> event) {
    final startDate = DateTime.parse(event['start_date']);
    final isSingleDay = event['start_date'] == event['end_date'];
    
    // Efficiently find color from pre-fetched types
    final typeId = event['event_type_id'];
    final type = _eventTypes.firstWhere((t) => t['id'] == typeId, orElse: () => {});
    final typeColorStr = type['color'] ?? '#F2A23A';
    final typeColor = _hexToColor(typeColorStr);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: typeColor.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Container(
            width: 50,
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: typeColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              children: [
                Text('${startDate.day}', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                Text(DateFormat('MMM').format(startDate).toUpperCase(), style: GoogleFonts.outfit(color: typeColor, fontSize: 10, fontWeight: FontWeight.bold)),
              ],
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(event['event_name'], style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 4),
                Text(
                  '${isSingleDay ? '' : '${DateFormat('MMM dd').format(startDate)} - ${DateFormat('MMM dd').format(DateTime.parse(event['end_date']))} | '}${event['start_time']} - ${event['end_time']}',
                  style: GoogleFonts.outfit(color: Colors.white54, fontSize: 11),
                ),
                if (event['location'] != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text('📍 ${event['location']}', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10)),
                  ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: Colors.white24, size: 20),
        ],
      ),
    );
  }

  Color _hexToColor(String? hex) {
    if (hex == null || hex.isEmpty) return Colors.grey;
    final buffer = StringBuffer();
    if (hex.length == 6 || hex.length == 7) buffer.write('ff');
    buffer.write(hex.replaceFirst('#', ''));
    return Color(int.parse(buffer.toString(), radix: 16));
  }
}
