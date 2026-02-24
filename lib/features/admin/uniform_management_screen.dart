import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/school_constants.dart';

class UniformManagementScreen extends StatefulWidget {
  const UniformManagementScreen({super.key});

  @override
  State<UniformManagementScreen> createState() => _UniformManagementScreenState();
}

class _UniformManagementScreenState extends State<UniformManagementScreen> {
  final _supabase = Supabase.instance.client;
  final _priceController = TextEditingController();
  String _selectedSize = SchoolConstants.uniformSizes.first;
  String _selectedType = 'uniform_shirt_pant'; // default

  final List<String> _types = ['uniform_shirt_pant', 'uniform_lower_tshirt'];

  Future<void> _updatePrice() async {
    if (_priceController.text.isEmpty) return;
    
    try {
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      
      final className = 'SIZE: $_selectedSize';
      final existing = await _supabase.from('charges_panel')
          .select()
          .eq('academic_year_id', activeYear['id'])
          .eq('class_name', className)
          .eq('fee_type', _selectedType)
          .maybeSingle();

      if (existing != null) {
        await _supabase.from('charges_panel').update({
          'amount': double.parse(_priceController.text),
        }).eq('id', existing['id']);
      } else {
        await _supabase.from('charges_panel').insert({
          'academic_year_id': activeYear['id'],
          'class_name': className,
          'fee_type': _selectedType,
          'amount': double.parse(_priceController.text),
        });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Uniform price updated!'), backgroundColor: Colors.green));
        _priceController.clear();
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: Text('Uniform Pricing', style: GoogleFonts.outfit(fontWeight: FontWeight.bold))),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: primaryColor,
              borderRadius: const BorderRadius.only(bottomLeft: Radius.circular(24), bottomRight: Radius.circular(24)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _selectedSize,
                        items: SchoolConstants.uniformSizes.map((s) => DropdownMenuItem(value: s, child: Text('Size $s'))).toList(),
                        onChanged: (v) => setState(() => _selectedSize = v!),
                        decoration: _inputDecoration('Select Size'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        value: _selectedType,
                        items: _types.map((t) => DropdownMenuItem(value: t, child: Text(t.split('_').last.toUpperCase(), style: const TextStyle(fontSize: 10)))).toList(),
                        onChanged: (v) => setState(() => _selectedType = v!),
                        decoration: _inputDecoration('Select Category'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _priceController,
                  keyboardType: TextInputType.number,
                  style: const TextStyle(color: Colors.black, fontSize: 18, fontWeight: FontWeight.bold),
                  decoration: _inputDecoration('Price (INR)').copyWith(
                    prefixIcon: const Icon(Icons.currency_rupee, color: Colors.black54),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    onPressed: _updatePrice,
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.black, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    child: Text('SET PRICE', style: GoogleFonts.outfit(color: primaryColor, fontWeight: FontWeight.bold)),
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
                final charges = (snapshot.data as List<Map<String, dynamic>>).where((c) => c['class_name'].toString().startsWith('SIZE: ')).toList();
                return ListView.builder(
                  padding: const EdgeInsets.all(20),
                  itemCount: charges.length,
                  itemBuilder: (context, index) {
                    final c = charges[index];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF160D0B),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white.withOpacity(0.05)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(c['class_name'], style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
                              Text(c['fee_type'].toString().replaceAll('uniform_', '').toUpperCase(), 
                                style: GoogleFonts.outfit(color: primaryColor, fontSize: 10, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          Text('₹${c['amount']}', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white)),
                        ],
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

  InputDecoration _inputDecoration(String label) {
    return InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white70, fontSize: 12),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white24)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white)),
    );
  }
}
