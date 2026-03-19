import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/navigation/app_navigation_provider.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../data/repositories/event_repository.dart';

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

      try {
        final eventEndDt = DateTime.parse('${endDate ?? startDate} ${endTime ?? "23:59:59"}');
        if (eventEndDt.isBefore(now)) return false;
      } catch (_) {
        if (startDate.compareTo(todayStr) < 0) return false;
      }

      final scope = e['visibility_scope'] ?? 'All Users';
      final role = widget.userRole.toLowerCase();

      if (role == 'admin') return true;
      if (scope == 'Admin Only') return false;
      if (scope == 'Staff Only') return true;
      return scope == 'All Users';
    }).take(5).toList();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isTiny = constraints.maxWidth < 140;

        if (filtered.isEmpty) {
          return Container(
            padding: EdgeInsets.all(isTiny ? 16 : 24),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: Colors.white10),
            ),
            child: Column(
              children: [
                Icon(Icons.event_available, color: Colors.white24, size: isTiny ? 32 : 40),
                SizedBox(height: isTiny ? 8 : 12),
                Text(
                  'No upcoming events',
                  style: GoogleFonts.outfit(color: Colors.white38),
                  maxLines: isTiny ? 3 : 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: isTiny
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'UPCOMING EVENTS',
                          style: GoogleFonts.outfit(
                            color: const Color(0xFFF2A23A),
                            fontWeight: FontWeight.bold,
                            letterSpacing: 1.2,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 4),
                        TextButton(
                          onPressed: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.calendar),
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: Size.zero, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                          child: Text('View All', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
                        ),
                      ],
                    )
                  : Row(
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
      },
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

    return LayoutBuilder(
      builder: (context, constraints) {
        final isTiny = constraints.maxWidth < 160;
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: EdgeInsets.all(isTiny ? 12 : 16),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: typeColor.withValues(alpha: 0.2)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: isTiny ? 40 : 50,
                padding: EdgeInsets.symmetric(vertical: isTiny ? 6 : 8),
                decoration: BoxDecoration(
                  color: typeColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text('${startDate.day}', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: isTiny ? 16 : 18)),
                    Text(DateFormat('MMM').format(startDate).toUpperCase(), style: GoogleFonts.outfit(color: typeColor, fontSize: isTiny ? 9 : 10, fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
              SizedBox(width: isTiny ? 10 : 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      event['event_name'],
                      style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: isTiny ? 13 : 14),
                      maxLines: isTiny ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${isSingleDay ? '' : '${DateFormat('MMM dd').format(startDate)} - ${DateFormat('MMM dd').format(DateTime.parse(event['end_date']))} | '}${event['start_time']} - ${event['end_time']}',
                      style: GoogleFonts.outfit(color: Colors.white54, fontSize: isTiny ? 10 : 11),
                      maxLines: isTiny ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (event['location'] != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '📍 ${event['location']}',
                          style: GoogleFonts.outfit(color: Colors.white38, fontSize: isTiny ? 9 : 10),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                ),
              ),
              if (!isTiny) Icon(Icons.chevron_right, color: Colors.white24, size: 20),
            ],
          ),
        );
      },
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
