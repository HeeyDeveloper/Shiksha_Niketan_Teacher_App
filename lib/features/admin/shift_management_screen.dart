import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';

class ShiftManagementScreen extends StatefulWidget {
  final bool showAppBar;
  const ShiftManagementScreen({super.key, this.showAppBar = true});

  @override
  State<ShiftManagementScreen> createState() => _ShiftManagementScreenState();
}

class _ShiftManagementScreenState extends State<ShiftManagementScreen> {
  final _supabase = Supabase.instance.client;
  final _nameController = TextEditingController();
  final _startController = TextEditingController(text: '07:30:00');
  final _endController = TextEditingController(text: '14:00:00');
  final _lateController = TextEditingController(text: '07:45:00');
  Stream<List<Map<String, dynamic>>>? _shiftsStream;

  @override
  void initState() {
    super.initState();
    _initShiftStream();
  }

  void _initShiftStream() {
    _shiftsStream = _supabase.from('shifts').stream(primaryKey: ['id']);
  }

  Future<void> _manualRefresh() async {
    setState(() {
      _initShiftStream();
    });
    // Give it a tiny delay to ensure the UI feels responsive to the action
    await Future.delayed(const Duration(milliseconds: 500));
  }

  Future<void> _createShift() async {
    try {
      await _supabase.from('shifts').insert({
        'name': _nameController.text,
        'start_time': _startController.text,
        'end_time': _endController.text,
        'late_after_time': _lateController.text,
      });
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Shift template established!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          )
        );
        _nameController.clear();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          )
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Ensure stream is initialized (handles Hot Reload cases)
    if (_shiftsStream == null) _initShiftStream();
    
    final primaryColor = Theme.of(context).colorScheme.primary;

    final body = Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.timer_rounded, color: Colors.white70),
                  const SizedBox(width: 12),
                  Text(
                    'Operational Chronometry',
                    style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              Text(
                'Shift Rulebook',
                style: GoogleFonts.outfit(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Define and calibrate institutional attendance windows, grace periods, and operational shifts for staff precision.',
                style: GoogleFonts.outfit(color: Colors.white60, fontSize: 13, height: 1.6),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: Supabase.instance.client.from('shifts').stream(primaryKey: ['id']),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final shifts = snapshot.data ?? [];
              if (shifts.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.event_busy_rounded, size: 64, color: Colors.grey.shade300),
                      const SizedBox(height: 16),
                      Text('No shifts defined yet', style: GoogleFonts.outfit(color: Colors.grey)),
                    ],
                  ),
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: shifts.length,
                itemBuilder: (context, index) {
                  final shift = shifts[index];
                  return Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFF9C3F16),
                          Color(0xFF7B2D0C),
                          Color(0xFF5A1C0B),
                          Color(0xFF3B0F05),
                          Color(0xFF2A0C03),
                        ],
                        stops: [0.0, 0.25, 0.55, 0.8, 1.0],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.1),
                          blurRadius: 10,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                      title: Text(
                        shift['name'],
                        style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4.0),
                        child: Row(
                          children: [
                            const Icon(Icons.schedule, size: 14, color: Colors.white70),
                            const SizedBox(width: 4),
                            Text(
                              '${shift['start_time']} - ${shift['end_time']}',
                              style: GoogleFonts.outfit(fontSize: 13, color: Colors.white70),
                            ),
                            const SizedBox(width: 12),
                            const Icon(Icons.hourglass_top, size: 14, color: Colors.orangeAccent),
                            const SizedBox(width: 4),
                            Text(
                              'Late Threshold: ${shift['late_after_time'] ?? 'N/A'}',
                              style: GoogleFonts.outfit(fontSize: 13, color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 20, color: Colors.white60),
                            onPressed: () => _showShiftDialog(shift: shift),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Colors.redAccent),
                            onPressed: () => _confirmDeleteShift(shift),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );

    if (!widget.showAppBar) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: body,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _showShiftDialog(),
          backgroundColor: primaryColor,
          icon: const Icon(Icons.add_task_rounded, color: Colors.white),
          label: Text('Define New Shift', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Shift Configuration', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: body,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showShiftDialog(),
        backgroundColor: primaryColor,
        icon: const Icon(Icons.add_task_rounded, color: Colors.white),
        label: Text('Define New Shift', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
    );
  }

  Future<void> _confirmDeleteShift(Map<String, dynamic> shift) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Delete Shift?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to delete the shift template: ${shift['name']}?', 
          style: GoogleFonts.outfit()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false), 
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey))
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
        await _supabase.from('shifts').delete().eq('id', shift['id']);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Shift template removed.'), backgroundColor: Colors.orange),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  void _showShiftDialog({Map<String, dynamic>? shift}) {
    if (shift != null) {
      _nameController.text = shift['name'];
      _startController.text = shift['start_time'];
      _endController.text = shift['end_time'];
      _lateController.text = shift['late_after_time'] ?? '07:45:00';
    } else {
      _nameController.clear();
      _startController.text = '07:30:00';
      _endController.text = '14:00:00';
      _lateController.text = '07:45:00';
    }

    final primaryColor = Theme.of(context).colorScheme.primary;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text(shift == null ? 'New Shift Configuration' : 'Edit Shift Template', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildDialogField(_nameController, 'Shift Identifier', Icons.label_outline_rounded),
            const SizedBox(height: 16),
            _buildDialogField(_startController, 'Opening Time (HH:MM:SS)', Icons.start_rounded),
            const SizedBox(height: 16),
            _buildDialogField(_endController, 'Closing Time (HH:MM:SS)', Icons.stop_rounded),
            const SizedBox(height: 16),
            _buildDialogField(_lateController, 'Late Threshold (HH:MM:SS)', Icons.running_with_errors_rounded),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey))),
          ElevatedButton(
            onPressed: () async {
              try {
                final data = {
                  'name': _nameController.text,
                  'start_time': _startController.text,
                  'end_time': _endController.text,
                  'late_after_time': _lateController.text,
                };
                if (shift == null) {
                  await _supabase.from('shifts').insert(data);
                } else {
                  await _supabase.from('shifts').update(data).eq('id', shift['id']);
                }
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(shift == null ? 'Shift template established!' : 'Shift template updated!'),
                      backgroundColor: Colors.green,
                    )
                  );
                }
              } catch (e) {
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red)
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('Save Template', style: GoogleFonts.outfit(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildDialogField(TextEditingController controller, String label, IconData icon) {
    return TextField(
      controller: controller,
      style: GoogleFonts.outfit(fontSize: 14),
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, size: 20, color: Theme.of(context).colorScheme.primary),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
