import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/navigation/app_navigation_provider.dart';
import 'dart:async';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../data/repositories/inventory_repository.dart';
import '../../../data/models/material_model.dart' as model;
import '../../../core/utils/responsive_util.dart';

class InventoryDashboardScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const InventoryDashboardScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<InventoryDashboardScreen> createState() => _InventoryDashboardScreenState();
}

class _InventoryDashboardScreenState extends ConsumerState<InventoryDashboardScreen> {
  final _inventoryRepo = InventoryRepository();
  Map<String, dynamic> _kpis = {};
  List<model.Material> _lowStockItems = [];
  late Stream<Map<String, dynamic>> _inventoryStream;

  @override
  void initState() {
    super.initState();
    _initStream();
  }

  void _initStream() {
    // We stream the materials table
    _inventoryStream = Supabase.instance.client.from('materials').stream(primaryKey: ['material_id']).asyncMap((data) async {
       // Whenever materials change, we recompute KPIs locally or via repo.
       // The repository fetches from DB, but since we have the data here we can just compute it!
       // But _inventoryRepo.getInventoryKPIs() does the heavy lifting. We can just call it.
       final kpis = await _inventoryRepo.getInventoryKPIs();
       final allMaterials = await _inventoryRepo.getMaterials();
       final lowStock = allMaterials.where((m) => m.quantityAvailable <= m.reorderLevel).toList();

       return {
         'kpis': kpis,
         'lowStock': lowStock,
       };
    });
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFFF2C94C); // Gold/Amber accent

    final bodyContent = StreamBuilder<Map<String, dynamic>>(
        stream: _inventoryStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: primaryColor));
          }
          if (snapshot.hasError) {
            return const Center(child: Text('Error loading inventory.', style: TextStyle(color: Colors.white)));
          }

          final data = snapshot.data ?? {};
          _kpis = data['kpis'] ?? {};
          _lowStockItems = (data['lowStock'] as List<model.Material>?) ?? [];

          return SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildQuickActions(context),
                const SizedBox(height: 32),
                Text('Key Performance Indicators', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 16),
                _buildKPIGrid(primaryColor),
                const SizedBox(height: 32),
                if (_kpis['categoryBreakdown'] != null && (_kpis['categoryBreakdown'] as Map).isNotEmpty) ...[
                  Text('Stock By Category', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.white)),
                  const SizedBox(height: 16),
                  _buildCategoryBreakdown(),
                  const SizedBox(height: 32),
                ],
                Text('Low Stock Alerts', style: GoogleFonts.outfit(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.redAccent)),
                const SizedBox(height: 16),
                _buildLowStockTable(primaryColor),
              ],
            ),
          );
        }
      );

    if (!widget.showAppBar) return bodyContent;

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
                'Inventory Management Center', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
              ),
            ],
          ),
        ),
        Expanded(child: bodyContent),
      ],
    );
  }

  Widget _buildQuickActions(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          _ActionButton(
            title: 'All Materials',
            icon: Icons.inventory_2_rounded,
            onTap: () async {
              ref.read(appNavigationProvider.notifier).navigateTo(ViewId.materialsList);
            },
          ),
          const SizedBox(width: 16),
          _ActionButton(
            title: 'Pending Distribution',
            icon: Icons.local_shipping_rounded,
            onTap: () async {
              ref.read(appNavigationProvider.notifier).navigateTo(ViewId.pendingDistribution);
            },
          ),
          const SizedBox(width: 16),
          _ActionButton(
            title: 'Audit Logs & Transactions',
            icon: Icons.receipt_long_rounded,
            onTap: () {
              ref.read(appNavigationProvider.notifier).navigateTo(ViewId.inventoryTransactions);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildKPIGrid(Color primaryColor) {
    final fmtVal = '${_kpis['totalValue']?.toStringAsFixed(2) ?? '0.00'}';
    return LayoutBuilder(
      builder: (context, constraints) {
        final crossAxisCount = ResponsiveUtil.adaptiveGridCount(
          constraints.maxWidth,
          minTileWidth: 220,
          minCount: 1,
          maxCount: 5,
        );
        final childAspectRatio = ResponsiveUtil.adaptiveCardAspectRatio(
          constraints.maxWidth,
          crossAxisCount: crossAxisCount,
          minHeight: crossAxisCount == 1 ? 90 : 120,
          maxRatio: 3.2,
        );
        return GridView.count(
          crossAxisCount: crossAxisCount,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisSpacing: 16,
          mainAxisSpacing: 16,
          childAspectRatio: childAspectRatio,
          children: [
            _KpiCard(title: 'Total Items', value: '${_kpis['totalMaterials'] ?? 0}', icon: Icons.category_rounded, color: Colors.blueAccent),
            _KpiCard(title: 'In Stock', value: '${_kpis['inStock'] ?? 0}', icon: Icons.check_circle_rounded, color: Colors.green),
            _KpiCard(title: 'Low Stock', value: '${_kpis['lowStock'] ?? 0}', icon: Icons.warning_rounded, color: Colors.orange),
            _KpiCard(title: 'Out of Stock', value: '${_kpis['outOfStock'] ?? 0}', icon: Icons.error_rounded, color: Colors.redAccent),
            _KpiCard(title: 'Inventory Value', value: '₹$fmtVal', icon: Icons.account_balance_wallet_rounded, color: primaryColor),
          ],
        );
      }
    );
  }

  Widget _buildCategoryBreakdown() {
    final breakdown = _kpis['categoryBreakdown'] as Map<String, int>? ?? {};
    
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: breakdown.entries.map((entry) {
        return Container(
          width: 200,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF231612),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.key, style: GoogleFonts.outfit(fontSize: 16, color: Colors.white70)),
              const SizedBox(height: 8),
              Text('${entry.value} Items', style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.bold, color: const Color(0xFFF2C94C))),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildLowStockTable(Color primaryColor) {
    if (_lowStockItems.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF2A1B16),
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: Text('All materials are adequately stocked.', style: TextStyle(color: Colors.greenAccent)),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFF231612),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white10),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingTextStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white70, fontSize: 12),
          dataTextStyle: GoogleFonts.outfit(color: Colors.white, fontSize: 12),
          columnSpacing: ResponsiveUtil.isMobile(context) ? 12 : 24,
          horizontalMargin: ResponsiveUtil.isMobile(context) ? 8 : 16,
          columns: const [
            DataColumn(label: Text('Material')),
            DataColumn(label: Text('Category')),
            DataColumn(label: Text('Size')),
            DataColumn(label: Text('Available Qty')),
            DataColumn(label: Text('Reorder Level')),
            DataColumn(label: Text('Status')),
          ],
          rows: _lowStockItems.map((m) {
            Color statusColor = m.quantityAvailable == 0 ? Colors.redAccent : Colors.orangeAccent;
            return DataRow(
              cells: [
                DataCell(Text(m.name, style: const TextStyle(fontWeight: FontWeight.bold))),
                DataCell(Text(m.category)),
                DataCell(Text(m.size ?? '-')),
                DataCell(Text(m.quantityAvailable.toString(), style: TextStyle(color: statusColor, fontWeight: FontWeight.bold))),
                DataCell(Text(m.reorderLevel.toString())),
                DataCell(
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: statusColor),
                    ),
                    child: Text(m.status, style: TextStyle(color: statusColor, fontSize: 12, fontWeight: FontWeight.bold)),
                  )
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String title;
  final IconData icon;
  final VoidCallback onTap;

  const _ActionButton({required this.title, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        decoration: BoxDecoration(
          color: const Color(0xFF2A1B16),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFF2C94C).withValues(alpha: 0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFFF2C94C)),
            const SizedBox(width: 12),
            Text(title, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final Color color;

  const _KpiCard({required this.title, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF231612),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              Icon(icon, color: color, size: 24),
              const Spacer(),
            ],
          ),
          const SizedBox(height: 12),
          Text(value, style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 4),
          Text(title, style: GoogleFonts.outfit(fontSize: 14, color: Colors.white60)),
        ],
      ),
    );
  }
}
