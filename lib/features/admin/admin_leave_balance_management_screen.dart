import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/models/leave_balance_model.dart';
import 'package:intl/intl.dart';
import '../../data/services/access_control_service.dart';

class AdminLeaveBalanceManagementScreen extends StatefulWidget {
  final bool showAppBar;
  const AdminLeaveBalanceManagementScreen({super.key, this.showAppBar = true});

  @override
  State<AdminLeaveBalanceManagementScreen> createState() => _AdminLeaveBalanceManagementScreenState();
}

class _AdminLeaveBalanceManagementScreenState extends State<AdminLeaveBalanceManagementScreen> {
  final _supabase = Supabase.instance.client;
  final _leaveRepo = LeaveRepository();
  final _access = AccessControlService();
  bool _isLoading = true;
  late final Stream<List<Map<String, dynamic>>> _teachersStream;
  Stream<List<Map<String, dynamic>>>? _leaveBalancesStream;
  
  String? _activeYearId;
  String _searchQuery = '';
  String? _selectedDept;
  String _selectedLeaveType = 'casual';
  
  final List<String> _departments = ['All', 'Primary', 'Secondary', 'Admin', 'Support'];
  final List<String> _leaveTypes = ['casual', 'medical', 'unpaid', 'other'];

  bool get _canEditStaffIntel => _access.currentUserCanEdit('Staff Intel');

  @override
  void initState() {
    super.initState();
    _loadInitialYear();
    _initTeachersStream();
  }

  void _initTeachersStream() {
    _teachersStream = _supabase
        .from('profiles')
        .stream(primaryKey: ['id'])
        .neq('role', 'admin')
        .order('full_name')
        .asBroadcastStream();
  }

  void _initLeaveBalancesStream() {
    if (_activeYearId == null) return;
    _leaveBalancesStream = _supabase
        .from('leave_balances')
        .stream(primaryKey: ['id'])
        .asBroadcastStream();
  }

  Future<void> _loadInitialYear() async {
    setState(() => _isLoading = true);
    try {
      final activeYearList = await _supabase
          .from('academic_years')
          .select('id')
          .eq('is_active', true)
          .limit(1);

      if (activeYearList.isNotEmpty) {
        _activeYearId = activeYearList.first['id'];
      } else {
        final fallbackYear = await _supabase
            .from('academic_years')
            .select('id')
            .order('created_at', ascending: false)
            .limit(1);
        if (fallbackYear.isNotEmpty) {
          _activeYearId = fallbackYear.first['id'];
        }
      }
      _initLeaveBalancesStream();
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  List<Map<String, dynamic>> _getFilteredTeachers(List<Map<String, dynamic>> allTeachers) {
    return allTeachers.where((t) {
      final matchesSearch = t['full_name']?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false;
      final matchesDept = (_selectedDept == null || _selectedDept == 'All') || (t['department'] == _selectedDept);
      return matchesSearch && matchesDept;
    }).toList();
  }

  void _showAdjustmentDialog(String teacherId, String teacherName, String leaveType) {
    if (!_canEditStaffIntel) return;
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
    if (_isLoading || _leaveBalancesStream == null) {
      return Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
          ),
        ),
        child: const Scaffold(
          backgroundColor: Colors.transparent,
          body: Center(child: CircularProgressIndicator(color: Color(0xFFFFAA00))),
        ),
      );
    }

    if (!widget.showAppBar) return _buildBody(context);

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
        ),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          title: Text('Leave Balance Master', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: const Color(0xFFFFAA00))),
          iconTheme: const IconThemeData(color: Color(0xFFFFAA00)),
          actions: [
            IconButton(icon: const Icon(Icons.history_rounded, color: Color(0xFFFFAA00)), onPressed: () => _showGlobalAuditLog()),
          ],
        ),
        body: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    return Column(
      children: [
        _buildFilterBar(),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _teachersStream,
            builder: (context, teacherSnapshot) {
              if (teacherSnapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
              final teachers = teacherSnapshot.data ?? [];
              final filtered = _getFilteredTeachers(teachers);

              if (filtered.isEmpty) return const Center(child: Text('No staff found.', style: TextStyle(color: Colors.white54)));

              return StreamBuilder<List<Map<String, dynamic>>>(
                stream: _leaveBalancesStream,
                builder: (context, balanceSnapshot) {
                  final balances = (balanceSnapshot.data ?? const <Map<String, dynamic>>[])
                      .where((balance) =>
                          balance['academic_year_id']?.toString() == _activeYearId &&
                          balance['leave_type']?.toString() == _selectedLeaveType)
                      .toList();
                  final balancesByUserId = <String, Map<String, dynamic>>{};
                  for (final balance in balances) {
                    final userId = balance['user_id']?.toString();
                    if (userId != null && userId.isNotEmpty) {
                      balancesByUserId[userId] = balance;
                    }
                  }

                  return ListView.builder(
                    itemCount: filtered.length,
                    itemBuilder: (context, index) {
                      final teacher = filtered[index];
                      return _buildTeacherCard(
                        teacher,
                        balancesByUserId[teacher['id']?.toString() ?? ''],
                      );
                    },
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildFilterBar() {
    return Container(
      padding: const EdgeInsets.all(16),
      color: Colors.transparent,
      child: Column(
        children: [
          TextField(
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'Search staff name...',
              hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
              prefixIcon: Icon(Icons.search, color: Colors.white.withValues(alpha: 0.5)),
              contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFFFAA00))),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: const Color(0xFFFFAA00).withValues(alpha: 0.3))),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFFFAA00))),
              filled: true,
              fillColor: Colors.black.withValues(alpha: 0.2),
            ),
            onChanged: (val) {
              setState(() => _searchQuery = val);
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedDept ?? 'All',
                  dropdownColor: const Color(0xFF4B230D),
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFFFAA00))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: const Color(0xFFFFAA00).withValues(alpha: 0.3))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFFFAA00))),
                    labelText: 'Dept',
                    labelStyle: TextStyle(color: const Color(0xFFFFAA00).withValues(alpha: 0.8)),
                    filled: true,
                    fillColor: Colors.black.withValues(alpha: 0.2),
                  ),
                  style: const TextStyle(color: Colors.white),
                  items: _departments.map((d) => DropdownMenuItem(value: d, child: Text(d, style: const TextStyle(fontSize: 12)))).toList(),
                  onChanged: (v) {
                    setState(() => _selectedDept = v);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedLeaveType,
                  dropdownColor: const Color(0xFF4B230D),
                  decoration: InputDecoration(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFFFAA00))),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: const Color(0xFFFFAA00).withValues(alpha: 0.3))),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: Color(0xFFFFAA00))),
                    labelText: 'Type',
                    labelStyle: TextStyle(color: const Color(0xFFFFAA00).withValues(alpha: 0.8)),
                    filled: true,
                    fillColor: Colors.black.withValues(alpha: 0.2),
                  ),
                  style: const TextStyle(color: Colors.white),
                  items: _leaveTypes.map((t) => DropdownMenuItem(value: t, child: Text(t.toUpperCase(), style: const TextStyle(fontSize: 12)))).toList(),
                  onChanged: (v) {
                    setState(() => _selectedLeaveType = v!);
                    _initLeaveBalancesStream();
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTeacherCard(Map<String, dynamic> teacher, Map<String, dynamic>? balData) {
    final currentBalance = (balData?['current_balance'] ?? 0).toDouble();
    final accumulatedBalance = (balData?['accumulated_balance'] ?? 0).toDouble();
    return Card(
      elevation: 4,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: const Color(0xFF2B140F),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: const Color(0xFFFFAA00).withValues(alpha: 0.3))),
      child: ListTile(
        title: Text(teacher['full_name'] ?? 'Unknown', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Dept: ${teacher['department'] ?? "N/A"}', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.7))),
            const SizedBox(height: 6),
            Row(
              children: [
                _buildBalanceBadge('Usable', currentBalance, Colors.lightBlueAccent),
                const SizedBox(width: 8),
                _buildBalanceBadge('Accrued', accumulatedBalance, const Color(0xFFFFAA00)),
              ],
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_canEditStaffIntel && _selectedLeaveType == 'casual' && currentBalance > 0)
              IconButton(
                icon: const Icon(Icons.account_balance_wallet_outlined, color: Colors.greenAccent),
                tooltip: 'Year-End Cash-out',
                onPressed: () => _confirmCashOut(teacher['id'], teacher['full_name'], currentBalance),
              ),
            if (_canEditStaffIntel)
              IconButton(
                icon: const Icon(Icons.settings_suggest_rounded, color: Color(0xFFFFAA00)),
                onPressed: () => _showAdjustmentDialog(teacher['id'], teacher['full_name'], _selectedLeaveType),
              ),
          ],
        ),
        onTap: () => _showHistory(teacher['id'], teacher['full_name'], _selectedLeaveType),
      ),
    );
  }

  void _confirmCashOut(String teacherId, String teacherName, double balance) {
    if (!_canEditStaffIntel) return;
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
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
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
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
          ),
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2))),
            const SizedBox(height: 20),
            Text('History: $teacherName (${leaveType.toUpperCase()})', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.white)),
            const Divider(height: 32, color: Colors.white24),
            Expanded(
              child: FutureBuilder<LeaveBalanceModel?>(
                future: _leaveRepo.getLeaveBalance(teacherId, _activeYearId!, leaveType),
                builder: (context, balanceSnapshot) {
                  if (!balanceSnapshot.hasData || balanceSnapshot.data == null) return const Center(child: Text('No transaction history found.', style: TextStyle(color: Colors.white54)));
                  
                  return StreamBuilder<List<Map<String, dynamic>>>(
                    stream: _supabase
                        .from('leave_transactions')
                        .stream(primaryKey: ['id'])
                        .eq('balance_id', balanceSnapshot.data!.id)
                        .order('created_at', ascending: false),
                    builder: (context, snapshot) {
                      if (!snapshot.hasData) return const Center(child: CircularProgressIndicator(color: Color(0xFFFFAA00)));
                      final logs = snapshot.data!;
                      if (logs.isEmpty) return const Center(child: Text('Empty logs.', style: TextStyle(color: Colors.white54)));

                      return ListView.builder(
                        itemCount: logs.length,
                        itemBuilder: (context, index) {
                          final log = logs[index];
                          final isCredit = log['transaction_type'] == 'credit';
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(12)),
                            child: Row(
                              children: [
                                Icon(isCredit ? Icons.add_circle_outline : Icons.remove_circle_outline, color: isCredit ? Colors.green : Colors.red),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(log['reason'] ?? 'Manual Adjustment', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: Colors.white)),
                                      Text(DateFormat('dd MMM yyyy, hh:mm a').format(DateTime.parse(log['created_at'])), style: TextStyle(color: Colors.white.withValues(alpha: 0.5), fontSize: 11)),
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
