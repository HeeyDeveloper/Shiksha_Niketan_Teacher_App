import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/models/leave_balance_model.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../core/utils/responsive_util.dart';

class LeavePortalScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const LeavePortalScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<LeavePortalScreen> createState() => _LeavePortalScreenState();
}

class _LeavePortalScreenState extends ConsumerState<LeavePortalScreen> {
  final _leaveRepo = LeaveRepository();
  final _supabase = Supabase.instance.client;
  bool _isLoading = true;
  String _userGender = 'not_set';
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

      // Fetch user gender
      final profile = await _supabase.from('profiles').select('gender').eq('id', user.id).single();
      _userGender = profile['gender'] ?? 'not_set';

      final filtered = fetched.where((bal) {
        if (_userGender == 'male' && bal.leaveType == 'maternity') return false;
        if (_userGender == 'female' && bal.leaveType == 'paternity') return false;
        return true;
      }).toList();

      setState(() {
        _balances = filtered;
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
                  'My Leave Portal', 
                  style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: Scaffold(
            backgroundColor: const Color(0xFF1A0F0B),
            body: RefreshIndicator(
              onRefresh: _loadAllBalances,
              color: Colors.orangeAccent,
              backgroundColor: const Color(0xFF2A120D),
              child: _isLoading 
                ? const Center(child: CircularProgressIndicator(color: Colors.orangeAccent))
                : _balances.isEmpty 
                    ? _buildEmptyState()
                      : SingleChildScrollView(
                        padding: EdgeInsets.all(ResponsiveUtil.pageHorizontalPadding(context)),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Your Entitlements', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                            const SizedBox(height: 16),
                            _buildBalanceGrid(),
                            const SizedBox(height: 32),
                            if (_selectedTypeId != null) ...[
                              Text('Transaction History', style: GoogleFonts.outfit(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white)),
                              const SizedBox(height: 16),
                              _buildTransactionHistory(),
                            ],
                          ],
                        ),
                      ),
            ),
            floatingActionButton: FloatingActionButton.extended(
              onPressed: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.leaveApplication),
              backgroundColor: Colors.orangeAccent,
              icon: const Icon(Icons.add_task_rounded, color: Colors.black),
              label: Text('Apply for Leave', style: GoogleFonts.outfit(color: Colors.black, fontWeight: FontWeight.bold)),
            ),
          ),
        ),
      ],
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final crossAxisCount = ResponsiveUtil.adaptiveGridCount(
          width,
          minTileWidth: ResponsiveUtil.isUltraCompactWidth(width) ? 120 : 170,
          minCount: 1,
          maxCount: 2,
        );
        final childAspectRatio = ResponsiveUtil.adaptiveCardAspectRatio(
          width,
          crossAxisCount: crossAxisCount,
          spacing: 16,
          minHeight: ResponsiveUtil.isUltraCompactWidth(width) ? 116 : 130,
          minRatio: 1.0,
          maxRatio: 1.4,
        );

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            childAspectRatio: childAspectRatio,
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
                padding: EdgeInsets.all(ResponsiveUtil.isUltraCompactWidth(width) ? 12 : 16),
                decoration: BoxDecoration(
                  gradient: !isSelected ? const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFF3A1204),
                      Color(0xFF4B230D),
                    ],
                  ) : null,
                  color: isSelected ? color.withValues(alpha: 0.15) : null,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isSelected ? color : Colors.white.withValues(alpha: 0.05), 
                    width: 2
                  ),
                  boxShadow: isSelected ? null : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      bal.leaveType.toUpperCase(), 
                      style: GoogleFonts.outfit(
                        fontSize: ResponsiveUtil.isUltraCompactWidth(width) ? 11 : 12, 
                        fontWeight: FontWeight.bold, 
                        color: isSelected ? color : Colors.white70
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            '${bal.currentBalance}', 
                            style: GoogleFonts.outfit(
                              fontSize: ResponsiveUtil.isUltraCompactWidth(width) ? 20 : 24, 
                              fontWeight: FontWeight.bold, 
                              color: isSelected ? color : Colors.white
                            )
                          ),
                        ),
                        Text(
                          'Usable Days', 
                          style: GoogleFonts.outfit(
                            fontSize: 10, 
                            color: isSelected ? color.withValues(alpha: 0.8) : Colors.white38
                          )
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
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
            if (!snapshot.hasData) return const Center(child: CircularProgressIndicator(color: Colors.orangeAccent));
            final logs = snapshot.data!;
            if (logs.isEmpty) return Center(child: Text('No transactions yet.', style: GoogleFonts.outfit(color: Colors.white54)));

            return ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: logs.length,
              itemBuilder: (context, index) {
                final log = logs[index];
                final isCredit = log['transaction_type'] == 'credit';
                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0xFF3A1204),
                        Color(0xFF4B230D),
                      ],
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    minLeadingWidth: 20,
                    horizontalTitleGap: 8,
                    leading: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: (isCredit ? Colors.green : Colors.red).withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isCredit ? Icons.add_circle_outline : Icons.remove_circle_outline, 
                        color: isCredit ? Colors.greenAccent : Colors.redAccent,
                        size: 20,
                      ),
                    ),
                    title: Text(
                      log['reason'] ?? 'Manual adjustment', 
                      style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)
                    ),
                    subtitle: Text(
                      DateFormat('dd MMM yyyy').format(DateTime.parse(log['created_at'])), 
                      style: GoogleFonts.outfit(fontSize: 11, color: Colors.white60)
                    ),
                    trailing: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${isCredit ? "+" : "-"}${log['amount']}', 
                        style: GoogleFonts.outfit(
                          fontWeight: FontWeight.bold, 
                          color: isCredit ? Colors.greenAccent : Colors.redAccent,
                          fontSize: 16,
                        )
                      ),
                    ),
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
        color: (isRestricted ? Colors.orange : Colors.green).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: (isRestricted ? Colors.orange : Colors.green).withValues(alpha: 0.3)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = ResponsiveUtil.isUltraCompactWidth(constraints.maxWidth);
          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(isRestricted ? Icons.lock_clock_rounded : Icons.check_circle_rounded, color: isRestricted ? Colors.orangeAccent : Colors.greenAccent, size: 20),
                const SizedBox(height: 8),
                Text(
                  isRestricted ? 'Monthly CL Restricted' : 'Monthly CL Credited',
                  style: GoogleFonts.outfit(
                    fontWeight: FontWeight.bold, 
                    fontSize: 13, 
                    color: isRestricted ? Colors.orangeAccent : Colors.greenAccent
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isRestricted 
                      ? 'You hit 4+ non-working days (holidays/leaves) this month.'
                      : 'You are eligible for this month\'s CL credit.',
                  style: GoogleFonts.outfit(fontSize: 11, color: Colors.white70),
                ),
              ],
            );
          }
          return Row(
            children: [
              Icon(isRestricted ? Icons.lock_clock_rounded : Icons.check_circle_rounded, color: isRestricted ? Colors.orangeAccent : Colors.greenAccent, size: 20),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isRestricted ? 'Monthly CL Restricted' : 'Monthly CL Credited',
                      style: GoogleFonts.outfit(
                        fontWeight: FontWeight.bold, 
                        fontSize: 13, 
                        color: isRestricted ? Colors.orangeAccent : Colors.greenAccent
                      ),
                    ),
                    Text(
                      isRestricted 
                          ? 'You hit 4+ non-working days (holidays/leaves) this month.'
                          : 'You are eligible for this month\'s CL credit.',
                      style: GoogleFonts.outfit(fontSize: 11, color: Colors.white70),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
