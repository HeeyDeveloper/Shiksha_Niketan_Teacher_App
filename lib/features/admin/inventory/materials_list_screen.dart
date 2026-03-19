// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/navigation/app_navigation_provider.dart';
import '../../../core/navigation/view_arguments_provider.dart';
import 'dart:async';
import 'package:google_fonts/google_fonts.dart';
import '../../../data/repositories/inventory_repository.dart';
import '../../../data/models/material_model.dart' as model;
import '../../../data/services/access_control_service.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


class MaterialsListScreen extends ConsumerStatefulWidget {
  const MaterialsListScreen({super.key});

  @override
  ConsumerState<MaterialsListScreen> createState() => _MaterialsListScreenState();
}

class _MaterialsListScreenState extends ConsumerState<MaterialsListScreen> {
  final _inventoryRepo = InventoryRepository();
  final _access = AccessControlService();

  String _searchQuery = '';
  String _selectedCategory = 'All';
  String _selectedStatus = 'All';

  final List<String> _categories = ['All', 'Regular Uniform', 'Sports Uniform', 'Accessories', 'Books', 'Custom'];
  final List<String> _statuses = ['All', 'In Stock', 'Low Stock', 'Out of Stock'];

  bool get _canEditAssetCharges => _access.currentUserCanEdit('Asset & Charges');
  bool get _canDeleteAssetCharges => _access.currentUserCanDelete('Asset & Charges');

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFFF2C94C);

    return Stack(
      children: [
        Column(
          children: [
            _buildFilters(),
            Expanded(
              child: StreamBuilder<List<model.Material>>(
                stream: _inventoryRepo.getMaterialsStream(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: primaryColor));
                  }
                  final allMaterials = snapshot.data ?? [];
                  
                  final filtered = allMaterials.where((m) {
                    final matchesSearch = m.name.toLowerCase().contains(_searchQuery.toLowerCase());
                    final matchesCat = _selectedCategory == 'All' || m.category == _selectedCategory;
                    final matchesStatus = _selectedStatus == 'All' || m.status == _selectedStatus;
                    return matchesSearch && matchesCat && matchesStatus;
                  }).toList();

                  return _buildMaterialsList(filtered);
                },
              ),
            ),
          ],
        ),
        Positioned(
          bottom: 24,
          right: 24,
          child: _canEditAssetCharges
              ? FloatingActionButton.extended(
                  onPressed: () => _navigateToAddEdit(),
                  backgroundColor: primaryColor,
                  icon: const Icon(Icons.add, color: Colors.black87),
                  label: Text('Add Material', style: GoogleFonts.outfit(color: Colors.black87, fontWeight: FontWeight.bold)),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }

  Widget _buildFilters() {
    return Container(
      padding: const EdgeInsets.all(16),
      color: const Color(0xFF231612),
      child: Wrap(
        spacing: 16,
        runSpacing: 16,
        children: [
          SizedBox(
            width: 250,
            child: TextField(
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Search material...',
                hintStyle: const TextStyle(color: Colors.white38),
                prefixIcon: const Icon(Icons.search, color: Colors.white54),
                filled: true,
                fillColor: const Color(0xFF160D0B),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
              onChanged: (v) {
                setState(() => _searchQuery = v);
              },
            ),
          ),
          _buildDropdown(_categories, _selectedCategory, (v) {
            setState(() => _selectedCategory = v!);
          }),
          _buildDropdown(_statuses, _selectedStatus, (v) {
            setState(() => _selectedStatus = v!);
          }),
        ],
      ),
    );
  }

  Widget _buildDropdown(List<String> items, String value, Function(String?) onChanged) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(12),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          dropdownColor: const Color(0xFF231612),
          style: GoogleFonts.outfit(color: Colors.white),
          icon: const Icon(Icons.arrow_drop_down, color: Colors.white54),
          items: items.map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildMaterialsList(List<model.Material> filteredMaterials) {
    if (filteredMaterials.isEmpty) {
      return Center(
        child: Text('No materials found.', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 16)),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: filteredMaterials.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final m = filteredMaterials[index];
        return _MaterialCard(
          material: m,
          onEdit: _canEditAssetCharges ? () => _navigateToAddEdit(m) : null,
          onAdjustStock: _canEditAssetCharges ? () => _showAdjustStockModal(m) : null,
          onDelete: _canDeleteAssetCharges ? () => _confirmDelete(m) : null,
        );
      },
    );
  }

  Future<void> _navigateToAddEdit([model.Material? m]) async {
    ref.read(viewArgumentsProvider.notifier).setArguments('addEditMaterial', {'material': m});
    ref.read(appNavigationProvider.notifier).navigateTo(ViewId.addEditMaterial);
  }

  void _showAdjustStockModal(model.Material m) {
    showDialog(
      context: context,
      builder: (_) => AdjustStockModal(material: m),
    );
  }

  void _confirmDelete(model.Material m) {
    if (!_canDeleteAssetCharges) return;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E110C),
        title: Text('Delete ${m.name}?', style: GoogleFonts.outfit(color: Colors.redAccent, fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to delete this material? This will hide it from new allocations.', style: TextStyle(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await _inventoryRepo.deleteMaterial(m.id);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('${m.name} deleted successfully.'), backgroundColor: Colors.green),
                  );
                }
              } catch (e) {
                debugPrint('Delete error: $e');
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Error deleting material: $e'), backgroundColor: Colors.redAccent),
                  );
                }
              }
            },
            child: const Text('Delete'),
          ),
        ],
      )
    );
  }
}

class _MaterialCard extends StatelessWidget {
  final model.Material material;
  final VoidCallback? onEdit;
  final VoidCallback? onAdjustStock;
  final VoidCallback? onDelete;

  const _MaterialCard({
    required this.material,
    required this.onEdit,
    required this.onAdjustStock,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    Color statusColor = material.status == 'In Stock' ? Colors.green 
        : material.status == 'Out of Stock' ? Colors.redAccent : Colors.orange;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF231612),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (material.isSet)
                      Container(
                        margin: const EdgeInsets.only(right: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.deepPurpleAccent.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.deepPurpleAccent),
                        ),
                        child: Text('SET', style: GoogleFonts.outfit(fontSize: 10, color: Colors.deepPurpleAccent, fontWeight: FontWeight.bold)),
                      ),
                    Text(material.name, style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
                  ],
                ),
                const SizedBox(height: 4),
                Text('${material.category}  •  Size: ${material.size ?? 'N/A'}  •  ₹${material.unitPrice.toStringAsFixed(2)}', 
                  style: GoogleFonts.outfit(color: Colors.white54, fontSize: 13),
                ),
              ],
            ),
          ),
          
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('Qty: ${material.quantityAvailable}', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: statusColor)),
              Text(material.status, style: GoogleFonts.outfit(color: statusColor, fontSize: 12)),
            ],
          ),
          const SizedBox(width: 24),
          
          Row(
            children: [
              if (onAdjustStock != null)
                IconButton(icon: const Icon(Icons.add_shopping_cart_rounded, color: Color(0xFFF2C94C)), onPressed: onAdjustStock, tooltip: 'Adjust Stock'),
              if (onEdit != null)
                IconButton(icon: const Icon(Icons.edit_outlined, color: Colors.white54), onPressed: onEdit, tooltip: 'Edit'),
              if (onDelete != null)
                IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent), onPressed: onDelete, tooltip: 'Delete'),
            ],
          )
        ],
      ),
    );
  }
}

class AdjustStockModal extends StatefulWidget {
  final model.Material material;
  const AdjustStockModal({super.key, required this.material});

  @override
  State<AdjustStockModal> createState() => _AdjustStockModalState();
}

class _AdjustStockModalState extends State<AdjustStockModal> {
  String _actionType = 'Add';
  final _qtyCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  Future<void> _submit() async {
    final qty = int.tryParse(_qtyCtrl.text);
    if (qty == null || qty <= 0 || _reasonCtrl.text.isEmpty) return;

    try {
      final adminId = Supabase.instance.client.auth.currentUser!.id;
      await InventoryRepository().adjustStock(
        widget.material.id,
        widget.material.quantityAvailable,
        qty,
        _actionType,
        _reasonCtrl.text,
        adminId
      );
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('Err adjusting: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: const Color(0xFF1E110C),
      title: Text('Adjust Stock: ${widget.material.name}', style: GoogleFonts.outfit(color: Colors.white)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: RadioListTile<String>(
                  title: const Text('Add', style: TextStyle(color: Colors.white)),
                  value: 'Add',
                  groupValue: _actionType,
                  onChanged: (v) => setState(() => _actionType = v!),
                ),
              ),
              Expanded(
                child: RadioListTile<String>(
                  title: const Text('Reduce', style: TextStyle(color: Colors.white)),
                  value: 'Deduct',
                  groupValue: _actionType,
                  onChanged: (v) => setState(() => _actionType = v!),
                ),
              ),
            ],
          ),
          TextField(
            controller: _qtyCtrl,
            keyboardType: TextInputType.number,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(labelText: 'Quantity', labelStyle: TextStyle(color: Colors.white54)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reasonCtrl,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(labelText: 'Reason (Required)', labelStyle: TextStyle(color: Colors.white54)),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: _submit,
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF2C94C)),
          child: const Text('Save Adjustment', style: TextStyle(color: Colors.black)),
        ),
      ],
    );
  }
}
