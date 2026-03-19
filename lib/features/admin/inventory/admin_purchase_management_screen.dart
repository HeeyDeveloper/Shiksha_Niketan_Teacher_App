import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../../data/repositories/purchase_request_repository.dart';
import '../../../data/models/purchase_request_model.dart';
import '../../../data/services/access_control_service.dart';

class AdminPurchaseManagementScreen extends StatefulWidget {
  final bool showAppBar;
  const AdminPurchaseManagementScreen({super.key, this.showAppBar = true});

  @override
  State<AdminPurchaseManagementScreen> createState() => _AdminPurchaseManagementScreenState();
}

class _AdminPurchaseManagementScreenState extends State<AdminPurchaseManagementScreen> {
  final _purchaseRepo = PurchaseRequestRepository();
  final _access = AccessControlService();
  String _selectedFilter = 'Pending';
  final List<String> _filters = ['Pending', 'Approved', 'Rejected', 'Fulfilled', 'All'];

  bool get _canEditAssetCharges =>
      _access.currentUserCanEdit('Asset & Charges');

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFFF2C94C);

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: widget.showAppBar ? AppBar(title: const Text('Purchase Requests')) : null,
      body: Column(
        children: [
          _buildFilterBar(primaryColor),
          Expanded(
            child: StreamBuilder<List<PurchaseRequest>>(
              stream: _purchaseRepo.getAdminRequestsStream(),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator(color: primaryColor));
                }
                if (snapshot.hasError) {
                  return Center(child: Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.white)));
                }

                final allRequests = snapshot.data ?? [];
                final filteredRequests = _selectedFilter == 'All' 
                    ? allRequests 
                    : allRequests.where((r) => r.status == _selectedFilter).toList();

                if (filteredRequests.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.shopping_cart_outlined, size: 64, color: Colors.white10),
                        const SizedBox(height: 16),
                        Text('No $_selectedFilter requests found', style: GoogleFonts.outfit(color: Colors.white38)),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: filteredRequests.length,
                  itemBuilder: (context, index) => _buildRequestCard(filteredRequests[index], primaryColor),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(Color primaryColor) {
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: _filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filter = _filters[index];
          final isSelected = _selectedFilter == filter;
          return ChoiceChip(
            label: Text(filter),
            selected: isSelected,
            onSelected: (val) => setState(() => _selectedFilter = filter),
            backgroundColor: const Color(0xFF231612),
            selectedColor: primaryColor.withValues(alpha: 0.2),
            labelStyle: GoogleFonts.outfit(
              color: isSelected ? primaryColor : Colors.white38,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: isSelected ? primaryColor : Colors.white10),
            ),
          );
        },
      ),
    );
  }

  Widget _buildRequestCard(PurchaseRequest request, Color primaryColor) {
    final bool isPending = request.status == 'Pending';
    final currencyFormat = NumberFormat.currency(symbol: '₹', decimalDigits: 2, locale: 'en_IN');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF231612),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: request.isUrgent ? Colors.redAccent.withValues(alpha: 0.3) : Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ListTile(
            title: Text(request.itemName, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
            subtitle: Text('Requested by: ${request.userName ?? "Staff"}', style: GoogleFonts.outfit(color: Colors.white60, fontSize: 13)),
            trailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: _getStatusColor(request.status).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _getStatusColor(request.status).withValues(alpha: 0.5)),
              ),
              child: Text(
                request.status.toUpperCase(),
                style: GoogleFonts.outfit(color: _getStatusColor(request.status), fontSize: 10, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (request.description?.isNotEmpty == true)
                  Text(request.description!, style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _InfoItem(label: 'Qty', value: '${request.quantity}'),
                    _InfoItem(label: 'Est. Unit Price', value: currencyFormat.format(request.estimatedPrice)),
                    _InfoItem(label: 'Total', value: currencyFormat.format(request.estimatedPrice * request.quantity), isHighlight: true),
                  ],
                ),
                if (request.adminNotes?.isNotEmpty == true) ...[
                  const Divider(color: Colors.white10),
                  Text('Admin Notes:', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11, fontWeight: FontWeight.bold)),
                  Text(request.adminNotes!, style: GoogleFonts.outfit(color: primaryColor.withValues(alpha: 0.7), fontSize: 13)),
                ],
                const SizedBox(height: 16),
                if (isPending && _canEditAssetCharges)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => _handleStatusUpdate(request, 'Rejected'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: Colors.redAccent,
                            side: const BorderSide(color: Colors.redAccent),
                          ),
                          child: const Text('Reject'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () => _handleStatusUpdate(request, 'Approved'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.green,
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Approve'),
                        ),
                      ),
                    ],
                  )
                else if (request.status == 'Approved' && _canEditAssetCharges)
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => _handleStatusUpdate(request, 'Fulfilled'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.black,
                      ),
                      child: const Text('Mark as Fulfilled'),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Pending': return Colors.grey;
      case 'Approved': return Colors.green;
      case 'Rejected': return Colors.redAccent;
      case 'Fulfilled': return Colors.blueAccent;
      case 'Cancelled': return Colors.white24;
      default: return Colors.white;
    }
  }

  Future<void> _handleStatusUpdate(PurchaseRequest request, String newStatus) async {
    if (!_canEditAssetCharges) return;
    final notesController = TextEditingController();
    
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF231612),
        title: Text('${newStatus == 'Approved' ? 'Approve' : 'Update'} Request', style: GoogleFonts.outfit(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Are you sure you want to mark this as $newStatus?', style: const TextStyle(color: Colors.white70)),
            if (newStatus == 'Approved' && request.autoLogExpense)
              const Padding(
                padding: EdgeInsets.only(top: 12),
                child: Text('Note: This will automatically record an institutional expense.', style: TextStyle(color: Colors.orangeAccent, fontSize: 12)),
              ),
            const SizedBox(height: 16),
            TextField(
              controller: notesController,
              decoration: const InputDecoration(
                labelText: 'Add Note (Optional)',
                labelStyle: TextStyle(color: Colors.white38),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white10)),
              ),
              style: const TextStyle(color: Colors.white),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            style: ElevatedButton.styleFrom(backgroundColor: _getStatusColor(newStatus)),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await _purchaseRepo.updateRequestStatus(request.id, newStatus, adminNotes: notesController.text.trim());
    }
  }
}

class _InfoItem extends StatelessWidget {
  final String label;
  final String value;
  final bool isHighlight;

  const _InfoItem({required this.label, required this.value, this.isHighlight = false});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold)),
        Text(value, style: GoogleFonts.outfit(
          color: isHighlight ? const Color(0xFFF2C94C) : Colors.white,
          fontSize: 14,
          fontWeight: isHighlight ? FontWeight.bold : FontWeight.w500,
        )),
      ],
    );
  }
}
