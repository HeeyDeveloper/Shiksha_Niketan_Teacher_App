import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import '../../core/utils/stream_resilience.dart';
import '../../data/repositories/event_repository.dart';
import './event_management_dialog.dart';

class CalendarScreen extends StatefulWidget {
  final int initialIndex;
  const CalendarScreen({super.key, this.initialIndex = 0});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _noteController = TextEditingController();
  final _holidaySearchController = TextEditingController();
  final _eventSearchController = TextEditingController();
  final _eventRepo = EventRepository();
  late TabController _tabController;

  DateTime _focusedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime? _selectedDay;
  DateTime? _rangeStart;
  DateTime? _rangeEnd;
  int? _selectedFilterMonth;
  bool _isFetching = false;
  bool _isAdmin = false;
  
  // Local state for instant UI deletes without stream reloading
  List<Map<String, dynamic>>? _calendarEntries;
  List<Map<String, dynamic>>? _holidayEvents;
  List<Map<String, dynamic>>? _campusEvents;
  bool _isLoadingInitial = true;
  Stream<List<Map<String, dynamic>>>? _leaveStream;

  static const _headerGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
  );
  static const _cardGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this, initialIndex: widget.initialIndex);
    _checkAdmin();
    _fetchInitialData();
    _initStreams();
  }

  void _initStreams() {
    _leaveStream = StreamResilience.resilientStream(
      () => _supabase.from('leave_requests')
          .stream(primaryKey: ['id'])
          .eq('status', 'approved'),
      debugLabel: 'CalendarLeaves',
    );
  }

  Future<void> _fetchInitialData() async {
    try {
      final calendarData = await _supabase.from('campus_calendar').select().order('date', ascending: true);
      final eventData = await _eventRepo.getEvents();
      
      if (mounted) {
        setState(() {
          _calendarEntries = List<Map<String, dynamic>>.from(calendarData);
          _holidayEvents = _calendarEntries!.where((e) => e['day_type'] == 'Holiday').toList();
          _campusEvents = eventData;
          _isLoadingInitial = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoadingInitial = false);
    }
  }

  Future<void> _checkAdmin() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;
      final profile = await _supabase.from('profiles').select('role').eq('id', user.id).single();
      setState(() => _isAdmin = profile['role'] == 'admin');
    } catch (_) {}
  }

  /// Fetches official Indian holidays via iCal feed (more accurate for lunar-based festivals like Holi)
  Future<void> _syncHolidays() async {
    setState(() => _isFetching = true);
    try {
      final year = _focusedMonth.year;
      
      // Use OfficeHolidays iCal feed (standard mirror for Apple/MS holiday data)
      final response = await http.get(Uri.parse('https://www.officeholidays.com/ics/india'));

      if (response.statusCode == 200) {
        final body = response.body;
        final events = body.split('BEGIN:VEVENT');
        int totalSynced = 0;

        for (final event in events) {
          if (!event.contains('SUMMARY')) continue;

          // Parse SUMMARY
          final summaryMatch = RegExp(r'SUMMARY;LANGUAGE=en-us:India: (.*)').firstMatch(event);
          if (summaryMatch == null) continue;
          String name = summaryMatch.group(1)?.trim() ?? 'Holiday';
          
          // Parse Date (DTSTART)
          final dateMatch = RegExp(r'DTSTART;VALUE=DATE:(\d{8})').firstMatch(event);
          if (dateMatch == null) continue;
          final rawDate = dateMatch.group(1)!;
          
          // Filter for selected year
          if (!rawDate.startsWith('$year')) continue;

          final formattedDate = '${rawDate.substring(0, 4)}-${rawDate.substring(4, 6)}-${rawDate.substring(6, 8)}';
          
          // Clean up name (remove " (Regional Holiday)" etc)
          final bool isRegional = name.contains('(Regional Holiday)');
          name = name.replaceAll('(Regional Holiday)', '').trim();

          // Check if this DATE already exists
          final existing = await _supabase
              .from('campus_calendar')
              .select('id, notes, override_by_admin')
              .eq('date', formattedDate)
              .maybeSingle();

          if (existing == null) {
            // New date entry
            await _supabase.from('campus_calendar').insert({
              'date': formattedDate,
              'day_type': 'Holiday',
              'holiday_type': isRegional ? 'Traditional' : 'National',
              'notes': name,
              'override_by_admin': false,
            });
            totalSynced++;
          } else if (existing['override_by_admin'] == false) {
            // Update existing entry if not overridden by admin
            String updatedNotes = existing['notes'] ?? '';
            if (!updatedNotes.contains(name)) {
              updatedNotes = updatedNotes.isEmpty ? name : '$updatedNotes / $name';
            }
            
            await _supabase.from('campus_calendar').update({
              'day_type': 'Holiday',
              'holiday_type': isRegional ? 'Traditional' : 'National',
              'notes': updatedNotes,
            }).eq('id', existing['id']);
            totalSynced++;
          }
        }

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(totalSynced > 0 
              ? 'Synced $totalSynced accurate holidays for $year.' 
              : 'All holidays for $year are up to date.'),
            backgroundColor: Colors.green,
          ));
        }
      } else {
        throw Exception('iCal feed error: ${response.statusCode}');
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Sync failed: $e'), backgroundColor: Colors.red));
      }
    } finally {
      if (mounted) setState(() => _isFetching = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A0800),
      appBar: AppBar(
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: _headerGradient)),
        title: Text('Campus Calendar', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          if (_isAdmin) ...[
            _isFetching
                ? const Padding(padding: EdgeInsets.all(16), child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)))
                : IconButton(
                    icon: const Icon(Icons.sync_rounded, color: Colors.white),
                    tooltip: 'Sync Indian Holidays',
                    onPressed: _syncHolidays,
                  ),
            IconButton(
              icon: const Icon(Icons.add_circle_outline_rounded, color: Colors.white),
              onPressed: () => _showAddDialog(),
            ),
          ],
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: const [Tab(text: 'Calendar'), Tab(text: 'Holidays'), Tab(text: 'Events')],
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(gradient: _cardGradient),
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildCalendarView(),
            _buildHolidayList(),
            _buildEventList(),
          ],
        ),
      ),
    );
  }

  Widget _buildCalendarView() {
    final startOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final endOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 0);
    
    if (_isLoadingInitial || _calendarEntries == null) {
      return const Center(child: CircularProgressIndicator());
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _leaveStream,
      builder: (context, leaveSnapshot) {
        final entries = _calendarEntries!;
        final entryMap = <String, Map<String, dynamic>>{};
        for (final e in entries) { entryMap[e['date'] as String] = e; }
        
        final eventMap = <String, List<Map<String, dynamic>>>{};
        for (final e in (_campusEvents ?? [])) {
          final startStr = e['start_date'] as String;
          final endStr = e['end_date'] as String;
          final start = DateTime.parse(startStr);
          final end = DateTime.parse(endStr);
          
          for (var d = start; d.isBefore(end.add(const Duration(days: 1))); d = d.add(const Duration(days: 1))) {
            final dStr = DateFormat('yyyy-MM-dd').format(d);
            if (!eventMap.containsKey(dStr)) eventMap[dStr] = [];
            eventMap[dStr]!.add(e);
          }
        }

        final leaves = leaveSnapshot.data as List? ?? [];
        final leaveMap = <String, List<Map<String, dynamic>>>{};
        
        final startStr = startOfMonth.toIso8601String().split('T')[0];
        final endStr = endOfMonth.toIso8601String().split('T')[0];

        for (final l in leaves) {
          final leaveStart = l['start_date'] as String;
          final leaveEnd = l['end_date'] as String;

          if (leaveStart.compareTo(endStr) <= 0 && leaveEnd.compareTo(startStr) >= 0) {
            DateTime start = DateTime.parse(leaveStart.contains('T') ? leaveStart : '${leaveStart}T00:00:00');
            DateTime end = DateTime.parse(leaveEnd.contains('T') ? leaveEnd : '${leaveEnd}T00:00:00');
            DateTime current = DateTime.utc(start.year, start.month, start.day);
            final safeEndStr = DateFormat('yyyy-MM-dd').format(end);
            while (true) {
              final dStr = DateFormat('yyyy-MM-dd').format(current);
              if (dStr.compareTo(startStr) >= 0 && dStr.compareTo(endStr) <= 0) {
                if (!leaveMap.containsKey(dStr)) leaveMap[dStr] = [];
                leaveMap[dStr]!.add(l);
              }
              if (dStr == safeEndStr) break;
              current = current.add(const Duration(days: 1));
            }
          }
        }

        return SingleChildScrollView(
          child: Column(children: [
            // Month navigator
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: Colors.white10)),
              ),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                IconButton(
                  icon: const Icon(Icons.chevron_left, color: Colors.white),
                  onPressed: () => setState(() => _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1, 1)),
                ),
                Text(DateFormat('MMMM yyyy').format(_focusedMonth),
                    style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                IconButton(
                  icon: const Icon(Icons.chevron_right, color: Colors.white),
                  onPressed: () => setState(() => _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1, 1)),
                ),
              ]),
            ),

            // Day-of-week headers
            Container(
              color: const Color(0xFF2A0E04),
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: ['S', 'M', 'T', 'W', 'T', 'F', 'S'].map((d) =>
                Expanded(child: Text(d, textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12, fontWeight: FontWeight.bold)))
              ).toList()),
            ),

            // Calendar grid
            _buildMonthGrid(entryMap, leaveMap, eventMap),
            
            const SizedBox(height: 40), // Bottom padding
          ]),
        );
      }
    );
  }

  Widget _buildMonthGrid(Map<String, Map<String, dynamic>> entryMap, Map<String, List<Map<String, dynamic>>> leaveMap, Map<String, List<Map<String, dynamic>>> eventMap) {
    final firstDay = _focusedMonth;
    final daysInMonth = DateTime(firstDay.year, firstDay.month + 1, 0).day;
    final startWeekday = firstDay.weekday % 7; // 0=Sun

    final cells = <Widget>[];
    for (int i = 0; i < startWeekday; i++) {
      cells.add(const SizedBox());
    }

    for (int d = 1; d <= daysInMonth; d++) {
      final date = DateTime(firstDay.year, firstDay.month, d);
      final dateStr = DateFormat('yyyy-MM-dd').format(date);
      final entry = entryMap[dateStr];
      final bool isHoliday = entry != null && entry['day_type'] == 'Holiday';
      final bool hasEvents = eventMap.containsKey(dateStr);
      final bool hasLeaves = leaveMap.containsKey(dateStr);
      final bool isToday = date.year == DateTime.now().year &&
          date.month == DateTime.now().month && date.day == DateTime.now().day;
      final bool isSelected = (_selectedDay != null &&
          _selectedDay!.day == d && _selectedDay!.month == firstDay.month && _selectedDay!.year == firstDay.year);
      
      final bool isInRange = _rangeStart != null && _rangeEnd != null && 
          (date.isAfter(_rangeStart!.subtract(const Duration(milliseconds: 1))) && 
           date.isBefore(_rangeEnd!.add(const Duration(milliseconds: 1))));

      cells.add(GestureDetector(
        onTap: () {
          setState(() {
            if (_rangeStart == null || (_rangeStart != null && _rangeEnd != null)) {
              _rangeStart = date;
              _rangeEnd = null;
              _selectedDay = date;
            } else {
              if (date.isBefore(_rangeStart!)) {
                _rangeStart = date;
                _rangeEnd = null;
                _selectedDay = date;
              } else {
                _rangeEnd = date;
                _selectedDay = null;
              }
            }
          });
        },
        child: Container(
          margin: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: isSelected || isInRange
                ? const Color(0xFFF2A23A)
                : isToday
                    ? const Color(0xFFF2A23A).withValues(alpha: 0.2)
                    : isHoliday
                        ? Colors.red.withValues(alpha: 0.15)
                        : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: isToday && !isSelected ? Border.all(color: const Color(0xFFF2A23A), width: 1.5) : null,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text('$d', style: GoogleFonts.outfit(
                    color: isSelected ? Colors.black : isHoliday ? Colors.redAccent : Colors.white,
                    fontWeight: isToday || isSelected ? FontWeight.bold : FontWeight.normal,
                    fontSize: 13)),
                if (isHoliday)
                  Container(width: 4, height: 4, decoration: const BoxDecoration(color: Colors.redAccent, shape: BoxShape.circle)),
                if (hasEvents)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: eventMap[dateStr]!.take(3).map((e) {
                        final typeColorStr = e['event_types']?['color'] ?? '#F2A23A';
                        return Container(
                          width: 4, height: 4, 
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(color: _hexToColor(typeColorStr), shape: BoxShape.circle),
                        );
                      }).toList(),
                    ),
                  ),
              ]),
              if (hasLeaves)
                Positioned(
                  bottom: 6,
                  child: Container(
                    width: 3,
                    height: 3,
                    decoration: BoxDecoration(
                      color: isSelected ? Colors.black45 : const Color(0xFFF2A23A),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ));
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final double cellHeight = constraints.maxWidth > 800 ? 120 : 70;
        return GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: constraints.maxWidth / (7 * cellHeight),
          children: cells,
        );
      }
    );
  }

  Widget _buildHolidayList() {
    if (_isLoadingInitial || _holidayEvents == null) {
      return const Center(child: CircularProgressIndicator());
    }

    var events = List<Map<String, dynamic>>.from(_holidayEvents!);

    // Filter by Search Text
    if (_holidaySearchController.text.isNotEmpty) {
      final query = _holidaySearchController.text.toLowerCase();
      events = events.where((e) {
        final notes = (e['notes'] as String? ?? '').toLowerCase();
        return notes.contains(query);
      }).toList();
    }

    // Filter by Selected Month
    if (_selectedFilterMonth != null) {
      events = events.where((e) {
        final dStr = e['date'] as String;
        final date = DateTime.parse(dStr.contains('T') ? dStr : '${dStr}T00:00:00');
        return date.month == _selectedFilterMonth;
      }).toList();
    }

    return Column(
      children: [
            // Filter Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                border: const Border(bottom: BorderSide(color: Colors.white10)),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _holidaySearchController,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Search festival...',
                        hintStyle: const TextStyle(color: Colors.white24),
                        prefixIcon: const Icon(Icons.search, color: Color(0xFFF2A23A), size: 18),
                        filled: true,
                        fillColor: Colors.black26,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                      ),
                      onChanged: (v) => setState(() {}),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: Colors.black26,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: DropdownButton<int?>(
                      value: _selectedFilterMonth,
                      underline: const SizedBox(),
                      dropdownColor: const Color(0xFF3A1204),
                      hint: Text('Month', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 13)),
                      icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFFF2A23A)),
                      items: [
                        const DropdownMenuItem(value: null, child: Text('All Months', style: TextStyle(color: Colors.white, fontSize: 13))),
                        ...List.generate(12, (i) => DropdownMenuItem(
                          value: i + 1,
                          child: Text(DateFormat('MMMM').format(DateTime(2024, i + 1)), style: const TextStyle(color: Colors.white, fontSize: 13)),
                        )),
                      ],
                      onChanged: (v) => setState(() => _selectedFilterMonth = v),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: events.isEmpty
                  ? Center(child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      const Icon(Icons.search_off_rounded, size: 64, color: Colors.white10),
                      const SizedBox(height: 16),
                      Text('No holidays match your filters.', style: GoogleFonts.outfit(color: Colors.white38)),
                    ]))
                  : _buildCategorizedHolidayList(events),
            ),
          ],
        );
  }

  Widget _buildCategorizedHolidayList(List<Map<String, dynamic>> events) {
    // Group events by month
    final groupedEvents = <String, List<Map<String, dynamic>>>{};
    for (final e in events) {
      final date = DateTime.parse(e['date']);
      final monthHeader = DateFormat('MMMM yyyy').format(date);
      if (!groupedEvents.containsKey(monthHeader)) {
        groupedEvents[monthHeader] = [];
      }
      groupedEvents[monthHeader]!.add(e);
    }

    final monthHeaders = groupedEvents.keys.toList();

    return ListView.builder(
      padding: const EdgeInsets.all(20),
      itemCount: monthHeaders.length,
      itemBuilder: (context, monthIndex) {
            final month = monthHeaders[monthIndex];
            final monthHolidays = groupedEvents[month]!;

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 8, top: 16, bottom: 12),
                  child: Text(
                    month.toUpperCase(),
                    style: GoogleFonts.outfit(
                      color: const Color(0xFFF2A23A),
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                ...monthHolidays.map((e) {
                  final dStr = e['date'] as String;
                  final date = DateTime.parse(dStr.contains('T') ? dStr : '${dStr}T00:00:00');
                  final type = e['holiday_type'] ?? 'School';
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      gradient: _cardGradient,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: type == 'National' ? Colors.redAccent.withValues(alpha: 0.3) : Colors.white12),
                    ),
                    child: Row(children: [
                      Container(
                        width: 48, height: 48,
                        decoration: BoxDecoration(
                          color: Colors.red.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                          Text('${date.day}', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold, fontSize: 16)),
                          Text(DateFormat('MMM').format(date), style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10)),
                        ]),
                      ),
                      const SizedBox(width: 16),
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(e['notes'] ?? 'Holiday', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.w600)),
                        Text(DateFormat('EEEE').format(date), style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12)),
                      ])),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: type == 'National' ? Colors.red.withValues(alpha: 0.2) : Colors.orange.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(type, style: GoogleFonts.outfit(
                            color: type == 'National' ? Colors.redAccent : Colors.orangeAccent,
                            fontSize: 10, fontWeight: FontWeight.bold)),
                      ),
                      if (_isAdmin)
                        IconButton(
                          icon: const Icon(Icons.delete_outline, color: Colors.white24, size: 18),
                          onPressed: () => _confirmDelete(e),
                        ),
                    ]),
                  );
                }),
              ],
            );
          },
        );
  }

  Future<void> _confirmDelete(Map<String, dynamic> holiday) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF3A1204),
        title: Text('Delete Holiday?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to delete this entry: ${holiday['notes'] ?? 'Holiday'}?', 
          style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false), 
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38))
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        // Optimistic UI update for instant visual feedback
        if (mounted) {
          setState(() {
            _calendarEntries?.removeWhere((ev) => ev['id'] == holiday['id']);
            _holidayEvents?.removeWhere((ev) => ev['id'] == holiday['id']);
          });
        }
        
        await _supabase.from('campus_calendar').delete().eq('id', holiday['id']);
        
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Holiday deleted successfully.'), backgroundColor: Colors.green),
          );
        }
      } catch (e) {
        // Rollback state if network failed
        if (mounted) {
          _fetchInitialData();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  void _showAddDialog() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF3A1204),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 24),
          ListTile(
            leading: const CircleAvatar(backgroundColor: Color(0xFFF2A23A), child: Icon(Icons.calendar_today, color: Colors.black)),
            title: Text('Calendar Entry', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: Text('Holiday or Working Day override', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
            onTap: () {
              Navigator.pop(ctx);
              _showCalendarEntryDialog();
            },
          ),
          ListTile(
            leading: const CircleAvatar(backgroundColor: Colors.blueAccent, child: Icon(Icons.event, color: Colors.white)),
            title: Text('School Event', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
            subtitle: Text('Function, Exam, or Group Activity', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 12)),
            onTap: () async {
              Navigator.pop(ctx);
              final res = await showDialog(context: context, builder: (_) => const EventManagementDialog());
              if (res == true) _fetchInitialData();
            },
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _showCalendarEntryDialog() {
    final startDateCtrl = TextEditingController(text: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    final endDateCtrl = TextEditingController(text: DateFormat('yyyy-MM-dd').format(DateTime.now()));
    String dayType = 'Holiday';
    String holidayType = 'Custom';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          backgroundColor: const Color(0xFF3A1204),
          title: Text('Add Calendar Entry', style: GoogleFonts.outfit(color: Colors.white)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(
              controller: startDateCtrl,
              readOnly: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Start Date (yyyy-MM-dd)',
                labelStyle: TextStyle(color: Colors.white54),
                suffixIcon: Icon(Icons.calendar_today, color: Colors.white54),
              ),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (d != null) setS(() => startDateCtrl.text = DateFormat('yyyy-MM-dd').format(d));
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: endDateCtrl,
              readOnly: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'End Date (yyyy-MM-dd)',
                labelStyle: TextStyle(color: Colors.white54),
                suffixIcon: Icon(Icons.calendar_today, color: Colors.white54),
              ),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (d != null) setS(() => endDateCtrl.text = DateFormat('yyyy-MM-dd').format(d));
              },
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                labelText: 'Note / Name',
                labelStyle: TextStyle(color: Colors.white54),
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              dropdownColor: const Color(0xFF3A1204),
              initialValue: dayType,
              items: ['Holiday', 'Working'].map((v) => DropdownMenuItem(value: v, child: Text(v, style: const TextStyle(color: Colors.white)))).toList(),
              onChanged: (v) => setS(() => dayType = v!),
              decoration: const InputDecoration(labelText: 'Type', labelStyle: TextStyle(color: Colors.white54)),
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF2A23A)),
              onPressed: () async {
                final start = DateTime.tryParse(startDateCtrl.text);
                final end = DateTime.tryParse(endDateCtrl.text) ?? start;
                
                if (start == null) return;
                
                DateTime current = start;
                int count = 0;
                while (current.isBefore(end!) || current.isAtSameMomentAs(end)) {
                  await _supabase.from('campus_calendar').upsert({
                    'date': DateFormat('yyyy-MM-dd').format(current),
                    'day_type': dayType,
                    'holiday_type': holidayType,
                    'notes': _noteController.text,
                    'override_by_admin': true,
                  }, onConflict: 'date');
                  current = current.add(const Duration(days: 1));
                  count++;
                }
                
                _noteController.clear();
                if (ctx.mounted) {
                  Navigator.pop(ctx);
                  _fetchInitialData();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Added $count entries.'), backgroundColor: Colors.green),
                  );
                }
              },
              child: const Text('Add', style: TextStyle(color: Colors.black)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEventList() {
    if (_isLoadingInitial || _campusEvents == null) {
      return const Center(child: CircularProgressIndicator());
    }

    var events = List<Map<String, dynamic>>.from(_campusEvents!);

    if (_eventSearchController.text.isNotEmpty) {
      final q = _eventSearchController.text.toLowerCase();
      events = events.where((e) => (e['event_name'] as String).toLowerCase().contains(q)).toList();
    }

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _eventSearchController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    hintText: 'Search events...',
                    hintStyle: const TextStyle(color: Colors.white38),
                    prefixIcon: const Icon(Icons.search, color: Color(0xFFF2A23A)),
                    filled: true,
                    fillColor: Colors.black26,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              if (_isAdmin && events.isNotEmpty) ...[
                const SizedBox(width: 12),
                IconButton(
                  icon: const Icon(Icons.delete_sweep_rounded, color: Colors.redAccent),
                  tooltip: 'Delete All Events',
                  onPressed: _showBulkDeleteConfirmation,
                ),
              ],
            ],
          ),
        ),
        Expanded(
          child: events.isEmpty
              ? Center(child: Text('No events found', style: GoogleFonts.outfit(color: Colors.white38)))
              : ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: events.length,
                  itemBuilder: (context, index) {
                    final e = events[index];
                    final startDate = DateTime.parse(e['start_date']);
                    final endDate = DateTime.parse(e['end_date']);
                    final typeColor = _hexToColor(e['event_types']?['color']);
                    final status = e['event_status'] ?? 'Scheduled';
                    final isSingleDay = e['start_date'] == e['end_date'];

                    return Card(
                      color: Colors.white.withValues(alpha: 0.05),
                      margin: const EdgeInsets.only(bottom: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: BorderSide(color: typeColor.withValues(alpha: 0.3))),
                      child: ListTile(
                        onTap: () => _showEventOptions(e),
                        leading: SizedBox(
                          width: 45,
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text('${startDate.day}', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                              Text(DateFormat('MMM').format(startDate).toUpperCase(), style: GoogleFonts.outfit(color: typeColor, fontSize: 10, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                        title: Text(e['event_name'], style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
                        subtitle: Text(
                          '${isSingleDay ? '' : '${DateFormat('MMM dd').format(startDate)} - ${DateFormat('MMM dd').format(endDate)} | '}${e['start_time']} - ${e['end_time']}${e['location'] != null ? ' @ ${e['location']}' : ''}',
                          style: GoogleFonts.outfit(color: Colors.white54, fontSize: 11),
                        ),
                        trailing: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(color: _getStatusColor(status).withValues(alpha: 0.2), borderRadius: BorderRadius.circular(8)),
                              child: Text(status, style: TextStyle(color: _getStatusColor(status), fontSize: 9, fontWeight: FontWeight.bold)),
                            ),
                            if (_isAdmin) const Icon(Icons.more_vert, color: Colors.white24, size: 18),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  void _showBulkDeleteConfirmation() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF3A1204),
        title: Text('Delete All Events?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text('This will permanently delete all campus events. This action cannot be undone.', 
          style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx), 
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white38))
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await _eventRepo.deleteAllEvents();
                _fetchInitialData();
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('All events deleted successfully.'), backgroundColor: Colors.green),
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
                  );
                }
              }
            },
            child: Text('Delete All', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  void _showEventOptions(Map<String, dynamic> event) {
    if (!_isAdmin) {
      showModalBottomSheet(
        context: context,
        backgroundColor: const Color(0xFF3A1204),
        builder: (_) => Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(event['event_name'], style: GoogleFonts.outfit(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Text(event['description'] ?? 'No description provided', style: GoogleFonts.outfit(color: Colors.white70)),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Icon(Icons.location_on, color: Color(0xFFF2A23A), size: 16),
                  const SizedBox(width: 8),
                  Text(event['location'] ?? 'Campus', style: const TextStyle(color: Colors.white54)),
                ],
              ),
              const SizedBox(height: 32),
            ],
          ),
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF3A1204),
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          ListTile(
            leading: const Icon(Icons.edit, color: Colors.white),
            title: const Text('Edit Event', style: TextStyle(color: Colors.white)),
            onTap: () async {
              Navigator.pop(ctx);
              final res = await showDialog(context: context, builder: (_) => EventManagementDialog(event: event));
              if (res == true) _fetchInitialData();
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy, color: Colors.white),
            title: const Text('Duplicate Event', style: TextStyle(color: Colors.white)),
            onTap: () async {
              Navigator.pop(ctx);
              await _eventRepo.duplicateEvent(event['id']);
              _fetchInitialData();
            },
          ),
          ListTile(
            leading: const Icon(Icons.cancel_outlined, color: Colors.orange),
            title: const Text('Cancel Event', style: TextStyle(color: Colors.orange)),
            onTap: () async {
              Navigator.pop(ctx);
              await _eventRepo.cancelEvent(event['id']);
              _fetchInitialData();
            },
          ),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('Delete Permanently', style: TextStyle(color: Colors.red)),
            onTap: () async {
              Navigator.pop(ctx);
              await _eventRepo.deleteEvent(event['id']);
              _fetchInitialData();
            },
          ),
          const SizedBox(height: 24),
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

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Completed': return Colors.green;
      case 'Cancelled': return Colors.red;
      default: return const Color(0xFFF2A23A);
    }
  }
}
