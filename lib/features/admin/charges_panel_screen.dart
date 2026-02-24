import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/school_constants.dart';

class ChargesPanelScreen extends StatefulWidget {
  const ChargesPanelScreen({super.key});

  @override
  State<ChargesPanelScreen> createState() => _ChargesPanelScreenState();
}

class _ChargesPanelScreenState extends State<ChargesPanelScreen> {
  final _supabase = Supabase.instance.client;
  final _amountController = TextEditingController();
  String _selectedClass = SchoolConstants.defaultClasses.first;
  String _selectedFeeType = SchoolConstants.feeTypes.first;

  late final List<String> _classes = List.from(SchoolConstants.defaultClasses);
  final List<String> _feeTypes = SchoolConstants.feeTypes;

  Future<void> _updateCharge() async {
    try {
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      
      // Manual Upsert: check if exists first because unique constraint might be missing
      final existing = await _supabase.from('charges_panel')
          .select()
          .eq('academic_year_id', activeYear['id'])
          .eq('class_name', _selectedClass)
          .eq('fee_type', _selectedFeeType)
          .maybeSingle();

      if (existing != null) {
        await _supabase.from('charges_panel').update({
          'amount': double.parse(_amountController.text),
        }).eq('id', existing['id']);
      } else {
        await _supabase.from('charges_panel').insert({
          'academic_year_id': activeYear['id'],
          'class_name': _selectedClass,
          'fee_type': _selectedFeeType,
          'amount': double.parse(_amountController.text),
        });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Charges updated successfully!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          )
        );
        _amountController.clear();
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

  void _addNewClass() {
    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Add Custom Class', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: controller,
          decoration: InputDecoration(
            hintText: 'e.g., Class 11 - Science',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          textCapitalization: TextCapitalization.words,
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (controller.text.isNotEmpty) {
                setState(() {
                  if (!_classes.contains(controller.text)) {
                    _classes.add(controller.text);
                  }
                  _selectedClass = controller.text;
                });
                Navigator.pop(context);
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.primary),
            child: const Text('Add', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Charges Configuration', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(onPressed: _addNewClass, icon: const Icon(Icons.add_home_work_rounded), tooltip: 'Add New Class'),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
            decoration: BoxDecoration(
              color: primaryColor,
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(24),
                bottomRight: Radius.circular(24),
              ),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.settings_suggest_rounded, color: Colors.white70),
                    const SizedBox(width: 12),
                    Text(
                      'Global Fee Structure Configuration',
                      style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withOpacity(0.1),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      )
                    ],
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _selectedClass,
                              items: _classes.map((c) => DropdownMenuItem(value: c, child: Text(c, style: GoogleFonts.outfit(fontSize: 14)))).toList(),
                              onChanged: (v) => setState(() => _selectedClass = v!),
                              decoration: const InputDecoration(labelText: 'Academic Class'),
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              value: _selectedFeeType,
                              items: _feeTypes.map((f) => DropdownMenuItem(value: f, child: Text(f.toUpperCase(), style: GoogleFonts.outfit(fontSize: 11, fontWeight: FontWeight.bold)))).toList(),
                              onChanged: (v) => setState(() => _selectedFeeType = v!),
                              decoration: const InputDecoration(labelText: 'Fee Category'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      TextField(
                        controller: _amountController,
                        keyboardType: TextInputType.number,
                        style: GoogleFonts.outfit(color: Colors.black, fontWeight: FontWeight.bold),
                        decoration: InputDecoration(
                          labelText: 'Fee Amount (₹)',
                          prefixIcon: const Icon(Icons.currency_rupee_rounded),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 56,
                        child: ElevatedButton(
                          onPressed: _updateCharge,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: primaryColor,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                            elevation: 0,
                          ),
                          child: Text('APPLY CONFIGURATION', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, letterSpacing: 1)),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder(
              stream: _supabase.from('charges_panel').stream(primaryKey: ['id']),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                final charges = snapshot.data!;
                return ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: charges.length,
                  itemBuilder: (context, index) {
                    final c = charges[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withOpacity(0.02),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          )
                        ],
                      ),
                      child: ListTile(
                        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                        title: Text(
                          c['class_name'],
                          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16),
                        ),
                        subtitle: Text(
                          c['fee_type'].toString().toUpperCase(),
                          style: GoogleFonts.outfit(color: primaryColor, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                        ),
                        trailing: Text(
                          '₹${c['amount']}',
                          style: GoogleFonts.outfit(fontWeight: FontWeight.w900, fontSize: 18, color: Colors.black87),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
