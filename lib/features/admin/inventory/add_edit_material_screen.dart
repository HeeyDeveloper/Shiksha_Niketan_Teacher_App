import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../core/navigation/app_navigation_provider.dart';
import '../../../core/utils/responsive_util.dart';
import '../../../data/repositories/inventory_repository.dart';
import '../../../data/models/material_model.dart' as model;
import 'package:supabase_flutter/supabase_flutter.dart';

class AddEditMaterialScreen extends ConsumerStatefulWidget {
  final model.Material? material;
  const AddEditMaterialScreen({super.key, this.material});

  @override
  ConsumerState<AddEditMaterialScreen> createState() => _AddEditMaterialScreenState();
}

class _AddEditMaterialScreenState extends ConsumerState<AddEditMaterialScreen> {
  final _formKey = GlobalKey<FormState>();
  
  late TextEditingController _nameCtrl;
  late TextEditingController _sizeCtrl;
  late TextEditingController _priceCtrl;
  late TextEditingController _qtyCtrl;
  late TextEditingController _reorderCtrl;

  String _category = 'Standard';
  bool _isSet = false;
  bool _isLoading = false;

  List<String> _categories = [];
  bool _isCategoriesLoading = true;

  @override
  void initState() {
    super.initState();
    final m = widget.material;
    _nameCtrl = TextEditingController(text: m?.name ?? '');
    _sizeCtrl = TextEditingController(text: m?.size ?? '');
    _priceCtrl = TextEditingController(text: m?.unitPrice.toString() ?? '');
    _qtyCtrl = TextEditingController(text: m?.quantityAvailable.toString() ?? '0');
    _reorderCtrl = TextEditingController(text: m?.reorderLevel.toString() ?? '0');
    
    if (m != null) {
      _category = m.category;
      _isSet = m.isSet;
    }
    _fetchCategories();
  }

  Future<void> _fetchCategories() async {
    try {
      final repo = InventoryRepository();
      var cats = await repo.getUniqueCategories();
      
      // Fallback defaults if table is empty
      if (cats.isEmpty) {
        cats = ['Regular Uniform', 'Sports Uniform', 'Books'];
      }
      
      cats.add('+ Add New Category...');
      
      setState(() {
        _categories = cats;
        if (widget.material == null) {
          _category = _categories.first; // Default to first proper category
        } else if (!_categories.contains(widget.material!.category)) {
          // If editing and category isn't in list (rare)
          _categories.insert(0, widget.material!.category);
          _category = widget.material!.category;
        }
        _isCategoriesLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isCategoriesLoading = false);
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    
    try {
      final data = {
        'material_name': _nameCtrl.text.trim(),
        'category': _category,
        'size': _sizeCtrl.text.trim().isEmpty ? null : _sizeCtrl.text.trim(),
        'is_set': _isSet,
        'unit_price': double.parse(_priceCtrl.text.trim()),
        'quantity_available': int.parse(_qtyCtrl.text.trim()),
        'reorder_level': int.parse(_reorderCtrl.text.trim()),
      };

      final adminId = Supabase.instance.client.auth.currentUser!.id;
      final repo = InventoryRepository();

      if (widget.material == null) {
        // Add
        await repo.addMaterial(data, adminId);
      } else {
        // Update
        // Remove qty so we don't accidentally bypass the adjustStock logic if user edited it directly here
        // Usually qty shouldn't be edited directly on update, only via adjustStock
        data.remove('quantity_available'); 
        await repo.updateMaterial(widget.material!.id, data);
      }

      if (mounted) ref.read(appNavigationProvider.notifier).goBack();
    } catch (e) {
      debugPrint('Error saving material: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e', style: const TextStyle(color: Colors.white))));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFFF2C94C);
    final isEdit = widget.material != null;

    return Column(
      children: [
        // Integrated Back Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            border: Border(bottom: BorderSide(color: Colors.white.withValues(alpha: 0.05))),
          ),
          child: Row(
            children: [
              IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => ref.read(appNavigationProvider.notifier).goBack(),
              ),
              const SizedBox(width: 8),
              Text(
                isEdit ? 'Edit Material' : 'Add Material', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Center(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = ResponsiveUtil.isCompactWidth(constraints.maxWidth);
                    return ConstrainedBox(
                      constraints: BoxConstraints(
                        maxWidth: constraints.maxWidth < 600 ? constraints.maxWidth : 600,
                      ),
                      child: Container(
                        padding: EdgeInsets.all(compact ? 16 : 24),
                        decoration: BoxDecoration(
                          color: const Color(0xFF231612),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                        ),
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                         _buildTextField(_nameCtrl, 'Material Name (e.g. Size 24 Regular Uniform)', isRequired: true),
                         const SizedBox(height: 16),
                         _isCategoriesLoading ? const CircularProgressIndicator() :
                         DropdownButtonFormField<String>(
                           initialValue: _category,
                           decoration: const InputDecoration(labelText: 'Category'),
                           dropdownColor: const Color(0xFF231612),
                           style: const TextStyle(color: Colors.white),
                           items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                           onChanged: (v) {
                             if (v == '+ Add New Category...') {
                               _showAddCategoryDialog();
                             } else {
                               setState(() => _category = v!);
                             }
                           },
                         ),
                         const SizedBox(height: 16),
                         SwitchListTile(
                           title: const Text('Is this a Combined Set? (e.g. Pant + Shirt together)', style: TextStyle(color: Colors.white)),
                           subtitle: const Text('If ON, allocating 1 quantity will deliver the entire pre-packaged set.', style: TextStyle(color: Colors.white54, fontSize: 12)),
                           value: _isSet,
                           activeThumbColor: primaryColor,
                           contentPadding: EdgeInsets.zero,
                           onChanged: (v) => setState(() => _isSet = v),
                         ),
                         const SizedBox(height: 16),
                         _buildTextField(_sizeCtrl, 'Size Label (Optional, e.g. "Size 24")'),
                         const SizedBox(height: 16),
                         _buildTextField(_priceCtrl, 'Unit Price (₹)', isNumber: true, isRequired: true),
                         const SizedBox(height: 24),
                         const Divider(color: Colors.white10),
                         const SizedBox(height: 16),
                         Text('Inventory Tracking', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                         const SizedBox(height: 16),
                         LayoutBuilder(
                           builder: (context, innerConstraints) {
                             final compactRow = innerConstraints.maxWidth < 420;
                             final quantityField = _buildTextField(
                               _qtyCtrl,
                               'Initial Quantity',
                               isNumber: true,
                               isRequired: true,
                               enabled: !isEdit,
                             );
                             final reorderField = _buildTextField(
                               _reorderCtrl,
                               'Low Stock Alert Level',
                               isNumber: true,
                               isRequired: true,
                             );

                             if (compactRow) {
                               return Column(
                                 children: [
                                   quantityField,
                                   const SizedBox(height: 16),
                                   reorderField,
                                 ],
                               );
                             }

                             return Row(
                               children: [
                                 Expanded(child: quantityField),
                                 const SizedBox(width: 16),
                                 Expanded(child: reorderField),
                               ],
                             );
                           },
                         ),
                         const SizedBox(height: 32),
                         SizedBox(
                           width: double.infinity,
                           height: 50,
                           child: ElevatedButton(
                             style: ElevatedButton.styleFrom(
                               backgroundColor: primaryColor,
                               foregroundColor: Colors.black87,
                               shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                             ),
                             onPressed: _isLoading ? null : _save,
                             child: _isLoading 
                                ? const CircularProgressIndicator(color: Colors.black87)
                                : Text('Save Material', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold)),
                           ),
                         )
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTextField(TextEditingController ctrl, String label, {bool isNumber = false, bool isRequired = false, bool enabled = true}) {
    return TextFormField(
      controller: ctrl,
      enabled: enabled,
      keyboardType: isNumber ? TextInputType.number : TextInputType.text,
      style: TextStyle(color: enabled ? Colors.white : Colors.white38),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(color: Colors.white54),
        filled: true,
        fillColor: enabled ? const Color(0xFF160D0B) : const Color(0xFF160D0B).withValues(alpha: 0.5),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
      ),
      validator: (v) {
        if (isRequired && (v == null || v.isEmpty)) return 'Required';
        return null;
      },
    );
  }

  Future<void> _showAddCategoryDialog() async {
    final TextEditingController catCtrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E110C),
        title: const Text('Add New Category', style: TextStyle(color: Colors.white)),
        content: TextField(
          controller: catCtrl,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(hintText: 'e.g. Science Kits', hintStyle: TextStyle(color: Colors.white38)),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              // reset back to first available if cancelled
              setState(() {
                 _category = _categories.first;
              });
            },
            child: const Text('Cancel')
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF2C94C)),
            onPressed: () {
              if (catCtrl.text.trim().isNotEmpty) {
                Navigator.pop(context, catCtrl.text.trim());
              }
            },
            child: const Text('Add', style: TextStyle(color: Colors.black)),
          ),
        ],
      ),
    );

    if (result != null && result.isNotEmpty) {
      setState(() {
        _categories.insert(_categories.length - 1, result); // insert before "+ Add New Category..."
        _category = result;
      });
    }
  }
}
