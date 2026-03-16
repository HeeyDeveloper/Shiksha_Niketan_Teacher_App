import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'inventory/inventory_dashboard_screen.dart';
import 'charges_panel_screen.dart';
import 'inventory/admin_purchase_management_screen.dart';

class AssetChargesCenterMasterScreen extends StatefulWidget {
  const AssetChargesCenterMasterScreen({super.key});

  @override
  State<AssetChargesCenterMasterScreen> createState() => _AssetChargesCenterMasterScreenState();
}

class _AssetChargesCenterMasterScreenState extends State<AssetChargesCenterMasterScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1210),
      appBar: AppBar(
        title: Text(
          'Asset & Charges Center',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white),
        ),
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFFF2C94C),
          labelColor: const Color(0xFFF2C94C),
          unselectedLabelColor: Colors.white38,
          isScrollable: true,
          labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
          unselectedLabelStyle: GoogleFonts.outfit(fontSize: 13),
          tabs: const [
            Tab(text: 'CHARGES & FEES'),
            Tab(text: 'ACCESSORIES & ESSENTIALS'),
            Tab(text: 'PURCHASE REQUESTS'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: const [
          ChargesPanelScreen(showAppBar: false),
          InventoryDashboardScreen(showAppBar: false),
          AdminPurchaseManagementScreen(showAppBar: false),
        ],
      ),
    );
  }
}
