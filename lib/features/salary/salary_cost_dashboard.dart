// ignore_for_file: curly_braces_in_flow_control_structures

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import 'dart:async';
import '../../core/utils/responsive_util.dart';

/// Admin-only Salary Cost Dashboard
/// Shows monthly + annual payroll expense, bonuses, advances, deductions, net cost
class SalaryCostDashboard extends StatefulWidget {
  final bool showAppBar;
  const SalaryCostDashboard({super.key, this.showAppBar = true});

  @override
  State<SalaryCostDashboard> createState() => _SalaryCostDashboardState();
}

class _SalaryCostDashboardState extends State<SalaryCostDashboard>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  late TabController _tabController;

  bool _isLoading = true;
  StreamSubscription? _slipsSub;

  // Monthly
  double _monthTotal = 0;
  double _monthBonuses = 0;
  double _monthAdvances = 0;
  double _monthDeductions = 0;
  double _monthNet = 0;

  // Annual
  double _yearTotal = 0;
  double _yearBonuses = 0;
  double _yearAdvances = 0;
  double _yearDeductions = 0;
  double _yearNet = 0;

  static const _headerGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
  );
  static const _cardGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
  );

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
    _setupRealtime();
  }

  void _setupRealtime() {
    _slipsSub = _supabase.from('salary_slips').stream(primaryKey: ['id']).listen((_) {
       _loadData();
    });
  }

  @override
  void dispose() {
    _slipsSub?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final now = DateTime.now();
      final todayStr = now.toIso8601String().split('T')[0];

      // Get active academic year for annual summary
      final activeYear = await _supabase
          .from('academic_years').select('id, start_date, end_date').eq('is_active', true).maybeSingle();

      String annualStart = '${now.year}-01-01';
      if (activeYear != null && activeYear['start_date'] != null) {
        annualStart = activeYear['start_date'];
      }

      // 1. Fetch Finalized Salary Slips
      final slipsData = await _supabase
          .from('salary_slips')
          .select('net_pay, start_date, salary_earnings(amount, category), salary_deductions(amount, category)')
          .gte('start_date', annualStart);

      // 2. Process metrics
      final Map<String, _PayrollMetrics> monthMap = {};

      for (var slip in (slipsData as List)) {
        final dateStr = slip['start_date']?.toString() ?? '';
        if (dateStr.length < 7) continue;
        final monthKey = dateStr.substring(0, 7);

        final current = monthMap[monthKey] ?? _PayrollMetrics();
        
        double sBase = 0;
        double sBonus = 0;
        double sAdvances = 0;
        double sDeductions = 0;
        double sNet = (slip['net_pay'] as num?)?.toDouble() ?? 0;

        for (var e in (slip['salary_earnings'] as List? ?? [])) {
          final amt = (e['amount'] as num?)?.toDouble() ?? 0;
          final cat = e['category']?.toString() ?? '';
          if (cat == 'Basic Salary') {
            sBase += amt;
          } else if (cat.contains('Bonus') || cat.contains('Incentive')) sBonus += amt;
        }

        for (var d in (slip['salary_deductions'] as List? ?? [])) {
          final amt = (d['amount'] as num?)?.toDouble() ?? 0;
          final cat = d['category']?.toString() ?? '';
          sDeductions += amt;
          if (cat.contains('Advance')) sAdvances += amt;
        }

        monthMap[monthKey] = _PayrollMetrics(
          base: current.base + sBase,
          bonus: current.bonus + sBonus,
          advances: current.advances + sAdvances,
          deductions: current.deductions + sDeductions,
          net: current.net + sNet,
        );
      }

      // 4. Summarize for Tabs
      _resetTotals();
      final currentMonthKey = todayStr.substring(0, 7);

      monthMap.forEach((key, m) {
        _yearTotal += m.base;
        _yearBonuses += m.bonus;
        _yearAdvances += m.advances;
        _yearDeductions += m.deductions;
        _yearNet += m.net;

        if (key == currentMonthKey) {
          _monthTotal = m.base;
          _monthBonuses = m.bonus;
          _monthAdvances = m.advances;
          _monthDeductions = m.deductions;
          _monthNet = m.net;
        }
      });

    } catch (e) {
      debugPrint('Cost dashboard error: $e');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _resetTotals() {
    _monthTotal = 0; _monthBonuses = 0; _monthAdvances = 0; _monthDeductions = 0; _monthNet = 0;
    _yearTotal = 0; _yearBonuses = 0; _yearAdvances = 0; _yearDeductions = 0; _yearNet = 0;
  }

  @override
  Widget build(BuildContext context) {
    final body = _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildSummary(
                  totalBase: _monthTotal,
                  bonuses: _monthBonuses,
                  advances: _monthAdvances,
                  deductions: _monthDeductions,
                  net: _monthNet,
                  label: 'Monthly',
                ),
                _buildSummary(
                  totalBase: _yearTotal,
                  bonuses: _yearBonuses,
                  advances: _yearAdvances,
                  deductions: _yearDeductions,
                  net: _yearNet,
                  label: 'Annual',
                ),
              ],
            );

    if (!widget.showAppBar) {
      return Column(
        children: [
          TabBar(
            controller: _tabController,
            indicatorColor: const Color(0xFFF2A23A),
            labelColor: const Color(0xFFF2A23A),
            unselectedLabelColor: Colors.white38,
            labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
            unselectedLabelStyle: GoogleFonts.outfit(fontSize: 13),
            tabs: const [
              Tab(text: 'THIS MONTH'),
              Tab(text: 'THIS YEAR'),
            ],
          ),
          Expanded(child: body),
        ],
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFF1A0800),
      appBar: AppBar(
        flexibleSpace: Container(decoration: const BoxDecoration(gradient: _headerGradient)),
        title: Text('Payroll Cost Dashboard', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: _loadData,
          )
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: Colors.white,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white60,
          tabs: const [
            Tab(text: 'This Month'),
            Tab(text: 'This Year'),
          ],
        ),
      ),
      body: body,
    );
  }

  Widget _buildSummary({
    required double totalBase,
    required double bonuses,
    required double advances,
    required double deductions,
    required double net,
    required String label,
  }) {
    final fmt = NumberFormat('#,##,##0.00', 'en_IN');

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        // Big Net Payroll card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            gradient: _headerGradient,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [BoxShadow(color: const Color(0xFFF2A23A).withValues(alpha: 0.3), blurRadius: 20)],
          ),
          child: Column(children: [
            Text('$label Net Payroll', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
            const SizedBox(height: 8),
            Text('₹${fmt.format(net)}',
                style: GoogleFonts.outfit(
                  color: Colors.white, 
                  fontSize: ResponsiveUtil.isMobile(context) ? 28 : 34, 
                  fontWeight: FontWeight.bold
                )),
          ]),
        ),
        const SizedBox(height: 28),

        Text('Breakdown', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white)),
        const SizedBox(height: 16),

        _buildMetricCard('Total Base Salary', totalBase, fmt, Icons.account_balance_wallet_rounded, Colors.blue),
        _buildMetricCard('Total Bonuses Paid', bonuses, fmt, Icons.card_giftcard_rounded, Colors.green),
        _buildMetricCard('Total Advances Deducted', advances, fmt, Icons.currency_rupee_rounded, Colors.orange),
        _buildMetricCard('Total Deductions', deductions, fmt, Icons.remove_circle_outline_rounded, Colors.red),

        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: _cardGradient,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
          ),
          child: Column(children: [
            _summaryRow('Base Salary', '₹${fmt.format(totalBase)}'),
            _summaryRow('+ Bonuses', '+ ₹${fmt.format(bonuses)}', color: Colors.green),
            _summaryRow('- All Deductions', '- ₹${fmt.format(deductions)}', color: Colors.red),
            const Divider(color: Colors.white12),
            _summaryRow('= Net Payable', '₹${fmt.format(net)}',
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: const Color(0xFFF2A23A))),
          ]),
        ),
      ]),
    );
  }

  Widget _buildMetricCard(String label, double value, NumberFormat fmt, IconData icon, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: _cardGradient,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, color: color, size: 22),
        ),
        const SizedBox(width: 16),
        Expanded(child: Text(label, style: GoogleFonts.outfit(color: Colors.white70), maxLines: 1, overflow: TextOverflow.ellipsis)),
        const SizedBox(width: 8),
        Flexible(
          child: Text('₹${fmt.format(value)}',
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
          ),
        ),
      ]),
    );
  }

  Widget _summaryRow(String label, String value, {Color? color, TextStyle? style}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
      Text(label, style: GoogleFonts.outfit(color: Colors.white70)),
      Text(value, style: style ?? GoogleFonts.outfit(color: color ?? Colors.white, fontWeight: FontWeight.w600)),
    ]),
  );
}

class _PayrollMetrics {
  final double base;
  final double bonus;
  final double advances;
  final double deductions;
  final double net;

  _PayrollMetrics({
    this.base = 0,
    this.bonus = 0,
    this.advances = 0,
    this.deductions = 0,
    this.net = 0,
  });
}
