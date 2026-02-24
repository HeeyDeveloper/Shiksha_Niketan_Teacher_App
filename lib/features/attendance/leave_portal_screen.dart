import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/models/leave_balance_model.dart';
import 'package:intl/intl.dart';

class LeavePortalScreen extends StatefulWidget {
  const LeavePortalScreen({super.key});

  @override
  State<LeavePortalScreen> createState() => _LeavePortalScreenState();
}

class _LeavePortalScreenState extends State<LeavePortalScreen> {
  final _leaveRepo = LeaveRepository();
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  List<LeaveBalanceModel> _balances = [];
  String? _selectedTypeId;

  @override
  void initState() {
    super.initState();
    _loadAllBalances();
  }

  Future<void> _loadAllBalances() async {
    setState(() => _isLoading = true);
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      final yearId = activeYear['id'];

      // Ensure monthly credit is processed for CL
      await _leaveRepo.checkAndCreditMonthlyCL(user.id, yearId);
      
      // Fetch all types
      final response = await _supabase
          .from('leave_balances')
          .select()
          .eq('user_id', user.id)
          .eq('academic_year_id', yearId);
          
      final List<LeaveBalanceModel> fetched = (response as List).map((json) => LeaveBalanceModel.fromJson(json)).toList();

      setState(() {
        _balances = fetched;
        if (_balances.isNotEmpty && _selectedTypeId == null) {
          _selectedTypeId = _balances.first.id;
        }
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading balances: $e');
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('My Leave Portal', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: RefreshIndicator(
        onRefresh: _loadAllBalances,
        child: _isLoading 
          ? const Center(child: CircularProgressIndicator())
          : _balances.isEmpty 
              ? _buildEmptyState()
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your Entitlements', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold)),
                      const SizedBox(height: 16),
                      _buildBalanceGrid(),
                      const SizedBox(height: 32),
                      if (_selectedTypeId != null) ...[
                        Text('Transaction History', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 16),
                        _buildTransactionHistory(),
                      ],
                    ],
                  ),
                ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.beach_access_rounded, size: 64, color: Colors.grey.shade300),
          const SizedBox(height: 16),
          Text('No leave balances configured yet.', style: GoogleFonts.outfit(color: Colors.grey)),
        ],
      ),
    );
  }

  Widget _buildBalanceGrid() {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 1.4,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: _balances.length,
      itemBuilder: (context, index) {
        final bal = _balances[index];
        final isSelected = _selectedTypeId == bal.id;
        final color = _getColorForType(bal.leaveType);

        return GestureDetector(
          onTap: () => setState(() => _selectedTypeId = bal.id),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isSelected ? color.withOpacity(0.1) : Colors.grey.shade50,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: isSelected ? color : Colors.grey.shade200, width: 2),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(bal.leaveType.toUpperCase(), style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold, color: isSelected ? color : Colors.black54)),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${bal.currentBalance}', style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.bold, color: color)),
                    Text('Usable Days', style: GoogleFonts.outfit(fontSize: 10, color: Colors.black45)),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Color _getColorForType(String type) {
    switch (type.toLowerCase()) {
      case 'casual': return Colors.blue;
      case 'medical': return Colors.redAccent;
      case 'unpaid': return Colors.orange;
      default: return Colors.indigo;
    }
  }

  Widget _buildTransactionHistory() {
    final selectedBal = _balances.firstWhere((b) => b.id == _selectedTypeId);
    final now = DateTime.now();
    final monthKey = "${now.year}-${now.month.toString().padLeft(2, '0')}";
    final accrualStatus = selectedBal.monthlyAccruals[monthKey] ?? 'pending';
    final isRestricted = accrualStatus == 'restricted';

    return Column(
      children: [
        if (selectedBal.leaveType == 'casual')
          _buildEligibilityNotice(isRestricted),
        const SizedBox(height: 12),
        StreamBuilder<List<Map<String, dynamic>>>(
          stream: _supabase
              .from('leave_transactions')
              .stream(primaryKey: ['id'])
              .eq('balance_id', selectedBal.id)
              .order('created_at', ascending: false),
          builder: (context, snapshot) {
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
            final logs = snapshot.data!;
            if (logs.isEmpty) return const Center(child: Text('No transactions yet.'));

            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: logs.length,
              itemBuilder: (context, index) {
                final log = logs[index];
                final isCredit = log['transaction_type'] == 'credit';
                return Card(
                  elevation: 0,
                  color: Colors.grey.shade50,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  child: ListTile(
                    leading: Icon(isCredit ? Icons.add_circle_outline : Icons.remove_circle_outline, color: isCredit ? Colors.green : Colors.red),
                    title: Text(log['reason'] ?? 'Manual adjustment', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                    subtitle: Text(DateFormat('dd MMM yyyy').format(DateTime.parse(log['created_at'])), style: const TextStyle(fontSize: 11)),
                    trailing: Text('${isCredit ? "+" : "-"}${log['amount']}', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: isCredit ? Colors.green : Colors.red)),
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildEligibilityNotice(bool isRestricted) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isRestricted ? Colors.orange.withOpacity(0.1) : Colors.green.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isRestricted ? Colors.orange.withOpacity(0.3) : Colors.green.withOpacity(0.3)),
      ),
      child: Row(
        children: [
          Icon(isRestricted ? Icons.lock_clock_rounded : Icons.check_circle_rounded, color: isRestricted ? Colors.orange : Colors.green, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isRestricted ? 'Monthly CL Restricted' : 'Monthly CL Credited',
                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13, color: isRestricted ? Colors.orange.shade800 : Colors.green.shade800),
                ),
                Text(
                  isRestricted 
                      ? 'You hit 4+ non-working days (holidays/leaves) this month.'
                      : 'You are eligible for this month\'s CL credit.',
                  style: const TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
