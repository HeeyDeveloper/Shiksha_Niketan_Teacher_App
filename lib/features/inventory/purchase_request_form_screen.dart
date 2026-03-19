import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/repositories/purchase_request_repository.dart';
import '../../data/models/purchase_request_model.dart';
import '../../core/navigation/app_navigation_provider.dart';

class PurchaseRequestFormScreen extends ConsumerStatefulWidget {
  const PurchaseRequestFormScreen({super.key});

  @override
  ConsumerState<PurchaseRequestFormScreen> createState() => _PurchaseRequestFormScreenState();
}

class _PurchaseRequestFormScreenState extends ConsumerState<PurchaseRequestFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _itemNameController = TextEditingController();
  final _descController = TextEditingController();
  final _qtyController = TextEditingController(text: '1');
  final _priceController = TextEditingController();
  bool _isUrgent = false;
  bool _isLoading = false;

  final _purchaseRepo = PurchaseRequestRepository();

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      final request = PurchaseRequest(
        id: '', // Supabase will generate this
        userId: Supabase.instance.client.auth.currentUser!.id,
        itemName: _itemNameController.text.trim(),
        description: _descController.text.trim(),
        quantity: int.parse(_qtyController.text),
        estimatedPrice: double.parse(_priceController.text),
        status: 'Pending',
        isUrgent: _isUrgent,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      await _purchaseRepo.submitRequest(request);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Request submitted successfully!'), backgroundColor: Colors.green),
        );
        ref.read(appNavigationProvider.notifier).goBack();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.redAccent),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFFF2C94C);

    return Scaffold(
      backgroundColor: const Color(0xFF1A1210),
      appBar: AppBar(
        title: Text('New Purchase Request', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Request items for classroom, lab, or office needs.',
                style: GoogleFonts.outfit(color: Colors.white60, fontSize: 14),
              ),
              const SizedBox(height: 32),
              _buildTextField(
                controller: _itemNameController,
                label: 'Item Name',
                hint: 'e.g., Whiteboard Markers (Blue)',
                validator: (v) => v == null || v.isEmpty ? 'Please enter item name' : null,
              ),
              const SizedBox(height: 20),
              _buildTextField(
                controller: _descController,
                label: 'Description / Reason',
                hint: 'e.g., Needed for Grade 10 Science practicals',
                maxLines: 3,
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _buildTextField(
                      controller: _qtyController,
                      label: 'Quantity',
                      keyboardType: TextInputType.number,
                      validator: (v) => int.tryParse(v ?? '') == null ? 'Invalid qty' : null,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildTextField(
                      controller: _priceController,
                      label: 'Est. Unit Price (₹)',
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      validator: (v) => double.tryParse(v ?? '') == null ? 'Invalid price' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SwitchListTile(
                title: Text('Mark as Urgent', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
                subtitle: Text('Flag this for immediate administrative review', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12)),
                value: _isUrgent,
                onChanged: (v) => setState(() => _isUrgent = v),
                activeThumbColor: Colors.redAccent,
                contentPadding: EdgeInsets.zero,
              ),
              const SizedBox(height: 40),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: ElevatedButton(
                  onPressed: _isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  ),
                  child: _isLoading 
                      ? const CircularProgressIndicator(color: Colors.black)
                      : Text('Submit Request', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    String? hint,
    int maxLines = 1,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      keyboardType: keyboardType,
      validator: validator,
      style: const TextStyle(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: const TextStyle(color: Colors.white38),
        hintStyle: const TextStyle(color: Colors.white10),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.white10)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFF2C94C))),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.redAccent)),
        focusedErrorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Colors.redAccent)),
        contentPadding: const EdgeInsets.all(20),
      ),
    );
  }
}
