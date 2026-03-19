// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/navigation/app_navigation_provider.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../data/repositories/inventory_repository.dart';
import '../../../core/utils/responsive_util.dart';
import '../../../data/models/material_transaction_model.dart';
import '../../../data/services/access_control_service.dart';

class InventoryTransactionsScreen extends ConsumerStatefulWidget {
  const InventoryTransactionsScreen({super.key});

  @override
  ConsumerState<InventoryTransactionsScreen> createState() => _InventoryTransactionsScreenState();
}

class _InventoryTransactionsScreenState extends ConsumerState<InventoryTransactionsScreen> {
  final _repo = InventoryRepository();
  final _access = AccessControlService();

  bool get _canDeleteAssetCharges =>
      _access.currentUserCanDelete('Asset & Charges');

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFFF2C94C);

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
              Expanded(
                child: Text(
                  'Inventory Ledger & Audit Log', 
                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
                ),
              ),
              if (_canDeleteAssetCharges)
                IconButton(
                  icon: const Icon(Icons.delete_sweep_outlined, color: Colors.redAccent),
                  tooltip: 'Delete All Logs',
                  onPressed: () => _showDeleteConfirmation(context),
                ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<MaterialTransaction>>(
            stream: _repo.getTransactionsStream(),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator(color: primaryColor));
              }
              final transactions = snapshot.data ?? [];
              return _buildTransactionsTable(transactions);
            },
          ),
        ),
      ],
    );
  }

  Future<void> _showDeleteConfirmation(BuildContext context) async {
    if (!_canDeleteAssetCharges) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF231612),
        title: Text('Clear All Logs?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          'This will permanently delete all transaction history in the inventory ledger. This action cannot be undone.',
          style: GoogleFonts.outfit(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.white54)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete All', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      try {
        await _repo.deleteAllTransactions();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('All transaction logs cleared successfully.')),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Error clearing logs: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  Widget _buildTransactionsTable(List<MaterialTransaction> transactions) {
    if (transactions.isEmpty) {
      return const Center(child: Text('No transaction logs found.', style: TextStyle(color: Colors.white54)));
    }

    return Container(
      margin: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF231612),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: SingleChildScrollView(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            headingTextStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white70),
            dataTextStyle: GoogleFonts.outfit(color: Colors.white, fontSize: 12),
            columnSpacing: ResponsiveUtil.isMobile(context) ? 12 : 24,
            horizontalMargin: ResponsiveUtil.isMobile(context) ? 8 : 16,
            columns: const [
              DataColumn(label: Text('Date & Time')),
              DataColumn(label: Text('Material')),
              DataColumn(label: Text('Action')),
              DataColumn(label: Text('Quantity')),
              DataColumn(label: Text('Before → After')),
              DataColumn(label: Text('Performed By')),
              DataColumn(label: Text('Notes')),
            ],
            rows: transactions.map((t) {
              Color actionColor = Colors.white;
              if (t.actionType == 'Add') actionColor = Colors.greenAccent;
              if (t.actionType == 'Deduct' || t.actionType == 'Deliver') actionColor = Colors.orangeAccent;
              
              final dateFormat = DateFormat('MMM dd, yyyy HH:mm').format(t.createdAt.toLocal());
              
              return DataRow(
                cells: [
                  DataCell(Text(dateFormat, style: const TextStyle(fontSize: 12))),
                  DataCell(Text(t.materialName ?? 'Unknown Material', style: const TextStyle(fontWeight: FontWeight.bold))),
                  DataCell(Text(t.actionType, style: TextStyle(color: actionColor, fontWeight: FontWeight.bold))),
                  DataCell(Text(
                    '${t.actionType == 'Add' ? '+' : '-'}${t.quantity}', 
                    style: TextStyle(color: actionColor, fontWeight: FontWeight.bold)
                  )),
                  DataCell(Text('${t.previousQuantity} → ${t.updatedQuantity}', style: const TextStyle(color: Colors.white54))),
                  DataCell(Text(t.performedByName ?? 'System / Admin')),
                  DataCell(Text(t.notes ?? '-', style: const TextStyle(color: Colors.white54))),
                ],
              );
            }).toList(),
          ),
        ),
      ),
    );
  }
}
