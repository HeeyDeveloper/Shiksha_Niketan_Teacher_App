import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  final _supabase = Supabase.instance.client;
  final _titleController = TextEditingController();
  DateTime _selectedDate = DateTime.now();
  String _type = 'holiday'; // holiday, working_day, half_day

  Future<void> _saveEvent() async {
    if (_titleController.text.isEmpty) return;
    try {
      final dateStr = _selectedDate.toIso8601String().split('T')[0];
      final existing = await _supabase.from('calendar')
          .select()
          .eq('date', dateStr)
          .maybeSingle();

      if (existing != null) {
        await _supabase.from('calendar').update({
          'title': _titleController.text,
          'type': _type,
        }).eq('id', existing['id']);
      } else {
        await _supabase.from('calendar').insert({
          'date': dateStr,
          'title': _titleController.text,
          'type': _type,
        });
      }
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Calendar updated!'), backgroundColor: Colors.green));
        _titleController.clear();
        Navigator.pop(context);
      }
    } catch (e) {
       if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: Text('Campus Calendar', style: GoogleFonts.outfit(fontWeight: FontWeight.bold))),
      floatingActionButton: FloatingActionButton(
        backgroundColor: primaryColor,
        onPressed: () => _showAddDialog(),
        child: const Icon(Icons.add_task_rounded, color: Colors.black),
      ),
      body: StreamBuilder(
        stream: _supabase.from('calendar').stream(primaryKey: ['id']).order('date', ascending: true),
        builder: (context, snapshot) {
          if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
          final events = snapshot.data!;
          
          if (events.isEmpty) {
            return Center(child: Text('No holidays or events scheduled.', style: GoogleFonts.outfit(color: Colors.white24)));
          }

          return ListView.builder(
            padding: const EdgeInsets.all(20),
            itemCount: events.length,
            itemBuilder: (context, index) {
              final e = events[index];
              final date = DateTime.parse(e['date']);
              final Color color = e['type'] == 'holiday' ? Colors.redAccent : (e['type'] == 'half_day' ? Colors.orangeAccent : Colors.greenAccent);

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF160D0B),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: color.withOpacity(0.1)),
                ),
                child: ListTile(
                  leading: CircleAvatar(backgroundColor: color.withOpacity(0.1), child: Icon(_getIcon(e['type']), color: color, size: 20)),
                  title: Text(e['title'], style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
                  subtitle: Text(DateFormat('EEEE, MMM dd yyyy').format(date), style: const TextStyle(color: Colors.white38, fontSize: 12)),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.white24, size: 20),
                    onPressed: () async => await _supabase.from('calendar').delete().eq('id', e['id']),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  IconData _getIcon(String type) {
    if (type == 'holiday') return Icons.beach_access_rounded;
    if (type == 'half_day') return Icons.hourglass_bottom_rounded;
    return Icons.work_outline_rounded;
  }

  void _showAddDialog() {
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add Calendar Event'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _titleController,
                style: GoogleFonts.outfit(color: Colors.black),
                decoration: const InputDecoration(labelText: 'Event Title (e.g. Diwali Holiday)'),
              ),
              const SizedBox(height: 16),
              ListTile(
                title: Text(DateFormat('yyyy-MM-dd').format(_selectedDate)),
                trailing: const Icon(Icons.calendar_today),
                onTap: () async {
                  final d = await showDatePicker(context: context, initialDate: _selectedDate, firstDate: DateTime(2000), lastDate: DateTime(2100));
                  if (d != null) setDialogState(() => _selectedDate = d);
                },
              ),
              DropdownButtonFormField<String>(
                value: _type,
                items: const [
                  DropdownMenuItem(value: 'holiday', child: Text('Full Holiday')),
                  DropdownMenuItem(value: 'half_day', child: Text('Half Day')),
                  DropdownMenuItem(value: 'working_day', child: Text('Spec. Working Day')),
                ],
                onChanged: (v) => setDialogState(() => _type = v!),
                decoration: const InputDecoration(labelText: 'Type'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(onPressed: _saveEvent, child: const Text('Save')),
          ],
        ),
      ),
    );
  }
}
