import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/models/leave_balance_model.dart';
import 'package:intl/intl.dart';

class AdminLeaveBalanceManagementScreen extends StatefulWidget {
  const AdminLeaveBalanceManagementScreen({super.key});

  @override
  State<AdminLeaveBalanceManagementScreen> createState() => _AdminLeaveBalanceManagementScreenState();
}

class _AdminLeaveBalanceManagementScreenState extends State<AdminLeaveBalanceManagementScreen> {
  final _supabase = Supabase.instance.client;
  final _leaveRepo = LeaveRepository();
  bool _isLoading = true;
  List<Map<String, dynamic>> _teachers = [];
  List<Map<String, dynamic>> _filteredTeachers = [];
  
  String? _activeYearId;
  String _searchQuery = '';
  String? _selectedDept;
  String _selectedLeaveType = 'casual';
  
  final List<String> _departments = ['All', 'Primary', 'Secondary', 'Admin', 'Support'];
  final List<String> _leaveTypes = ['casual', 'medical', 'unpaid', 'other'];

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      _activeYearId = activeYear['id'];

      // Select with department (joining profiles)
      final teachers = await _supabase.from('profiles').select('id, full_name, role, department').eq('role', 'teacher');
      
      setState(() {
        _teachers = List<Map<String, dynamic>>.from(teachers);
        _applyFilters();
        _isLoading = false;
      });
    } catch (e) {
      debugPrint('Error loading admin data: $e');
      setState(() => _isLoading = false);
    }
  }

  void _applyFilters() {
    setState(() {
      _filteredTeachers = _teachers.where((t) {
        final matchesSearch = t['full_name']?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false;
        final matchesDept = (_selectedDept == null || _selectedDept == 'All') || (t['department'] == _selectedDept);
        return matchesSearch && matchesDept;
      }).toList();
    });
  }

  void _showAdjustmentDialog(String teacherId, String teacherName, String leaveType) {
    final amountController = TextEditingController();
    final reasonController = TextEditingController();
    bool isCredit = true;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Adjust $leaveType: $teacherName', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ToggleButtons(
                isSelected: [isCredit, !isCredit],
                onPressed: (idx) => setDialogState(() => isCredit = idx == 0),
                borderRadius: BorderRadius.circular(12),
                children: const [
                  Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Credit')),
                  Padding(padding: EdgeInsets.symmetric(horizontal: 16), child: Text('Deduct')),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: reasonController,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Audit Reason (Required)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final amount = double.tryParse(amountController.text) ?? 0;
                if (amount <= 0 || reasonController.text.isEmpty) return;

                try {
                  final finalAmount = isCredit ? amount : -amount;
                  await _leaveRepo.updateBalance(
                    userId: teacherId,
                    academicYearId: _activeYearId!,
                    leaveType: leaveType,
                    amount: finalAmount,
                    reason: reasonController.text,
                    adminId: _supabase.auth.currentUser!.id,
                  );
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Balance updated & logged'), backgroundColor: Colors.green));
                    setState(() {}); // Refresh view builders
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
                  }
                }
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) return const Scaffold(body: Center(child: CircularProgressIndicator()));

    return Scaffold(
      appBar: AppBar(
        title: Text('Leave Balance Master', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(icon: const Icon(Icons.history_rounded), onPressed: () => _showGlobalAuditLog()),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child: ListView.builder(
              itemCount: _filteredTeachers.length,
              itemBuilder: (context, index) {
                final teacher = _filteredTeachers[index];
                return _buildTeacherCard(teacher);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.white,
      child: Column(
        children: [
          TextField(
            decoration: InputDecoration(
              hintText: 'Search staff name...',
              prefixIcon: const Icon(Icons.search),
              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
              filled: true,
              fillColor: Colors.grey.shade100,
            ),
            onChanged: (val) {
              _searchQuery = val;
              _applyFilters();
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _selectedDept ?? 'All',
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    labelText: 'Dept',
                  ),
                  items: _departments.map((d) => DropdownMenuItem(value: d, child: Text(d, style: const TextStyle(fontSize: 12)))).toList(),
                  onChanged: (v) {
                    setState(() => _selectedDept = v);
                    _applyFilters();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _selectedLeaveType,
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    labelText: 'Type',
                  ),
                  items: _leaveTypes.map((t) => DropdownMenuItem(value: t, child: Text(t.toUpperCase(), style: const TextStyle(fontSize: 12)))).toList(),
                  onChanged: (v) {
                    setState(() => _selectedLeaveType = v!);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTeacherCard(Map<String, dynamic> teacher) {
    return FutureBuilder<LeaveBalanceModel?>(
      key: ValueKey('${teacher['id']}_$_selectedLeaveType'),
      future: _leaveRepo.getLeaveBalance(teacher['id'], _activeYearId!, _selectedLeaveType),
      builder: (context, snapshot) {
        final bal = snapshot.data;
        return Card(
          elevation: 0,
          margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Colors.grey.shade200)),
          child: ListTile(
            title: Text(teacher['full_name'] ?? 'Unknown', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 15)),
            subtitle: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Dept: ${teacher['department'] ?? "N/A"}', style: const TextStyle(fontSize: 11)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    _buildBalanceBadge('Usable', bal?.currentBalance ?? 0, Colors.blue),
                    const SizedBox(width: 8),
                    _buildBalanceBadge('Accrued', bal?.accumulatedBalance ?? 0, Colors.orange),
                  ],
                ),
              ],
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_selectedLeaveType == 'casual' && (bal?.currentBalance ?? 0) > 0)
                  IconButton(
                    icon: const Icon(Icons.account_balance_wallet_outlined, color: Colors.green),
                    tooltip: 'Year-End Cash-out',
                    onPressed: () => _confirmCashOut(teacher['id'], teacher['full_name'], bal!.currentBalance),
                  ),
                IconButton(
                  icon: const Icon(Icons.settings_suggest_rounded, color: Colors.indigo),
                  onPressed: () => _showAdjustmentDialog(teacher['id'], teacher['full_name'], _selectedLeaveType),
                ),
              ],
            ),
            onTap: () => _showHistory(teacher['id'], teacher['full_name'], _selectedLeaveType),
          ),
        );
      },
    );
  }

  void _confirmCashOut(String teacherId, String teacherName, double balance) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Approve Cash-out', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to approve year-end cash-out for $teacherName? This will settle $balance CL days at the calculated daily rate and reset the usable Casual Leave balance to zero.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                await _leaveRepo.processYearEndCashOut(
                  userId: teacherId,
                  academicYearId: _activeYearId!,
                  adminId: _supabase.auth.currentUser!.id,
                );
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cash-out processed successfully'), backgroundColor: Colors.green));
                  setState(() {});
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
                }
              }
            },
            child: const Text('Approve settlement'),
          ),
        ],
      ),
    );
  }

  Widget _buildBalanceBadge(String label, double value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
      child: Text('$label: ${value.toStringAsFixed(1)}', style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold)),
    );
  }

  void _showHistory(String teacherId, String teacherName, String leaveType) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.8,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 20),
            Text('History: $teacherName (${leaveType.toUpperCase()})', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold)),
            const Divider(height: 32),
            Expanded(
              child: FutureBuilder<LeaveBalanceModel?>(
                future: _leaveRepo.getLeaveBalance(teacherId, _activeYearId!, leaveType),
                builder: (context, balanceSnapshot) {
                  if (!balanceSnapshot.hasData || balanceSnapshot.data == null) return const Center(child: Text('No transaction history found.'));
                  
                  return StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _supabase
                        .from('leave_transactions')
                        .stream(primaryKey: ['id'])
                        .eq('balance_id', balanceSnapshot.data!.id)
                        .order('created_at', ascending: false),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
                      final logs = snapshot.data!;
                      if (logs.isEmpty) return const Center(child: Text('Empty logs.'));

                      return ListView.builder(
                        itemCount: logs.length,
                        itemBuilder: (context, index) {
                          final log = logs[index];
                          final isCredit = log['transaction_type'] == 'credit';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(12)),
                            child: Row(
                              children: [
                                Icon(isCredit ? Icons.add_circle_outline : Icons.remove_circle_outline, color: isCredit ? Colors.green : Colors.red),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(log['reason'] ?? 'Manual Adjustment', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                                      Text(DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.parse(log['created_at'])), style: TextStyle(color: Colors.grey.shade500, fontSize: 11)),
                                    ],
                                  ),
                                ),
                                Text('${isCredit ? "+" : "-"}${log['amount']}', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: isCredit ? Colors.green : Colors.red)),
                              ],
                            ),
                          );
                        },
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showGlobalAuditLog() {
    // Navigate to local audit log screen or show global leave transactions
  }
}
