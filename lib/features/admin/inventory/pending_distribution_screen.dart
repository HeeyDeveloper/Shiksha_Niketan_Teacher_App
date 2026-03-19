import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/navigation/app_navigation_provider.dart';
import 'dart:async';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../data/repositories/inventory_repository.dart';
import '../../../data/models/student_material_allocation_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../data/services/access_control_service.dart';

class PendingDistributionScreen extends ConsumerStatefulWidget {
  const PendingDistributionScreen({super.key});

  @override
  ConsumerState<PendingDistributionScreen> createState() => _PendingDistributionScreenState();
}

class _PendingDistributionScreenState extends ConsumerState<PendingDistributionScreen> {
  final _repo = InventoryRepository();
  final _access = AccessControlService();
  bool _isActionProcessing = false;

  bool get _canEditAssetCharges =>
      _access.currentUserCanEdit('Asset & Charges');

  Future<void> _markDelivered(StudentMaterialAllocation alloc) async {
    if (!_canEditAssetCharges) return;
    final adminId = Supabase.instance.client.auth.currentUser!.id;
    setState(() => _isActionProcessing = true);
    try {
      await _repo.markAsDelivered(alloc.id, alloc.materialId, alloc.quantity, adminId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Successfully marked as Delivered & Stock Deducted!')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Failed: ${e.toString()}', style: const TextStyle(color: Colors.white)),
          backgroundColor: Colors.redAccent,
        ));
      }
    } finally {
      if (mounted) setState(() => _isActionProcessing = false);
    }
  }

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
              Text(
                'Pending Item Distributions', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
        ),
        Expanded(
          child: Stack(
            children: [
              StreamBuilder<List<StudentMaterialAllocation>>(
                stream: _repo.getPendingDistributionsStream(),
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator(color: primaryColor));
                  }
                  final pending = snapshot.data ?? [];
                  return _buildList(pending);
                },
              ),
              if (_isActionProcessing)
                Container(
                  color: Colors.black26,
                  child: const Center(child: CircularProgressIndicator(color: primaryColor)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildList(List<StudentMaterialAllocation> pending) {
    if (pending.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle_outline_rounded, size: 64, color: Colors.green),
            const SizedBox(height: 16),
            Text('No pending items!', style: GoogleFonts.outfit(color: Colors.white54, fontSize: 18)),
            const Text('All billed items have been delivered.', style: TextStyle(color: Colors.white38)),
          ],
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(24),
      itemCount: pending.length,
      separatorBuilder: (_, __) => const SizedBox(height: 16),
      itemBuilder: (context, index) {
        final alloc = pending[index];
        final isPaid = alloc.paymentStatus == 'Paid';
        final dateFormat = DateFormat('MMM dd, yyyy').format(alloc.allocatedAt.toLocal());

        return Container(
          padding: const EdgeInsets.all(20),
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
                    Text(
                      '${alloc.studentName ?? 'Unknown'} • ${alloc.className ?? 'No Class'}',
                      style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      alloc.materialName ?? 'Unknown Material',
                      style: GoogleFonts.outfit(fontSize: 18, color: const Color(0xFFF2C94C), fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text('Qty: ${alloc.quantity}', style: const TextStyle(color: Colors.white70)),
                        const SizedBox(width: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: isPaid ? Colors.green.withValues(alpha: 0.2) : Colors.redAccent.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            isPaid ? 'PAID' : 'UNPAID', 
                            style: TextStyle(fontSize: 10, color: isPaid ? Colors.green : Colors.redAccent, fontWeight: FontWeight.bold)
                          ),
                        ),
                        const SizedBox(width: 16),
                        Text('Pending Since: $dateFormat', style: const TextStyle(color: Colors.white38, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF2C94C),
                  foregroundColor: Colors.black87,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                ),
                onPressed: (_canEditAssetCharges && !_isActionProcessing)
                    ? () => _markDelivered(alloc)
                    : null,
                icon: const Icon(Icons.check_box_rounded),
                label: const Text('Mark Delivered', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        );
      },
    );
  }
}
