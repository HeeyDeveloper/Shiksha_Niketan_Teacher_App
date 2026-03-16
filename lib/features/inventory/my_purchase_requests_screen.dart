import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/repositories/purchase_request_repository.dart';
import '../../data/models/purchase_request_model.dart';

class MyPurchaseRequestsScreen extends ConsumerStatefulWidget {
  const MyPurchaseRequestsScreen({super.key});

  @override
  ConsumerState<MyPurchaseRequestsScreen> createState() => _MyPurchaseRequestsScreenState();
}

class _MyPurchaseRequestsScreenState extends ConsumerState<MyPurchaseRequestsScreen> {
  final _purchaseRepo = PurchaseRequestRepository();

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFFF2C94C);

    return Scaffold(
      backgroundColor: const Color(0xFF1A1210),
      appBar: AppBar(
        title: Text('My Purchase Requests', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: StreamBuilder<List<PurchaseRequest>>(
        stream: _purchaseRepo.getMyRequestsStream(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator(color: primaryColor));
          }
          if (snapshot.hasError) {
            return Center(child: Text('Error: ${snapshot.error}', style: const TextStyle(color: Colors.white)));
          }

          final requests = snapshot.data ?? [];

          if (requests.isEmpty) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.shopping_basket_outlined, size: 64, color: Colors.white10),
                  const SizedBox(height: 16),
                  Text('You haven\'t submitted any requests yet.', style: GoogleFonts.outfit(color: Colors.white38)),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: requests.length,
            itemBuilder: (context, index) => _buildRequestCard(requests[index], primaryColor),
          );
        },
      ),
    );
  }

  Widget _buildRequestCard(PurchaseRequest request, Color primaryColor) {
    final currencyFormat = NumberFormat.currency(symbol: '₹', decimalDigits: 2, locale: 'en_IN');
    final dateFormat = DateFormat('MMM dd, yyyy');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF231612),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: request.isUrgent ? Colors.redAccent.withValues(alpha: 0.3) : Colors.white10),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    request.itemName,
                    style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                  ),
                ),
                _buildStatusBadge(request.status),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Submitted on ${dateFormat.format(request.createdAt)}',
              style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12),
            ),
            const SizedBox(height: 12),
            if (request.description?.isNotEmpty == true) ...[
              Text(request.description!, style: GoogleFonts.outfit(color: Colors.white60, fontSize: 13)),
              const SizedBox(height: 12),
            ],
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _InfoColumn(label: 'Quantity', value: '${request.quantity}'),
                _InfoColumn(label: 'Total Est. Cost', value: currencyFormat.format(request.estimatedPrice * request.quantity)),
              ],
            ),
            if (request.adminNotes?.isNotEmpty == true) ...[
              const SizedBox(height: 12),
              const Divider(color: Colors.white10),
              const SizedBox(height: 4),
              Text('Admin Feedback:', style: GoogleFonts.outfit(color: primaryColor.withValues(alpha: 0.6), fontSize: 11, fontWeight: FontWeight.bold)),
              const SizedBox(height: 2),
              Text(request.adminNotes!, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13, fontStyle: FontStyle.italic)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color;
    switch (status) {
      case 'Pending': color = Colors.grey; break;
      case 'Approved': color = Colors.green; break;
      case 'Rejected': color = Colors.redAccent; break;
      case 'Fulfilled': color = Colors.blueAccent; break;
      default: color = Colors.white;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        status.toUpperCase(),
        style: GoogleFonts.outfit(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }
}

class _InfoColumn extends StatelessWidget {
  final String label;
  final String value;

  const _InfoColumn({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold)),
        Text(value, style: GoogleFonts.outfit(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600)),
      ],
    );
  }
}
