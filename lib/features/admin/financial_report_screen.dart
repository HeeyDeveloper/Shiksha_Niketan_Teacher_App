import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shimmer/shimmer.dart';
import 'package:flutter/services.dart';
import '../../data/services/pdf_service.dart';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:csv/csv.dart';
import 'package:intl/intl.dart';

class FinancialReportScreen extends StatefulWidget {
  final bool showAppBar;
  const FinancialReportScreen({super.key, this.showAppBar = true});

  @override
  State<FinancialReportScreen> createState() => _FinancialReportScreenState();
}

class _FinancialReportScreenState extends State<FinancialReportScreen> {
  final _supabase = Supabase.instance.client;
  double _totalIncome = 0;
  double _totalSalaries = 0;
  double _totalGeneralExpenses = 0;
  
  Stream<List<Map<String, dynamic>>>? _feeStream;
  Stream<List<Map<String, dynamic>>>? _expenseStream;
  Stream<List<Map<String, dynamic>>>? _salaryStream;
  
  Map<String, double> _expenseCategories = {};
  List<FlSpot> _revenueSpots = [];
  bool _isLoading = true;
  String? _activeYearId;
  int _academicStartMonth = 4;

  // New: Month-over-month comparison data
  List<Map<String, dynamic>> _monthlyComparison = [];
  // New: Outstanding fee heatmap data
  List<Map<String, dynamic>> _classOutstanding = [];
  bool _heatmapLoading = false;

  @override
  void initState() {
    super.initState();
    _initStreams();
  }

  Future<void> _initStreams() async {
    setState(() => _isLoading = true);
    try {
      final settingsRes = await _supabase.from('school_settings').select('academic_start_month').maybeSingle();
      if (settingsRes != null) {
        _academicStartMonth = settingsRes['academic_start_month'] ?? 4;
      }

      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
      if (activeYear != null) {
        _activeYearId = activeYear['id'];
        
        _feeStream = _supabase.from('fee_payments').stream(primaryKey: ['id']);
        _expenseStream = _supabase.from('expenses').stream(primaryKey: ['id']).eq('academic_year_id', _activeYearId!);
        _salaryStream = _supabase.from('salary_slips').stream(primaryKey: ['id']).eq('academic_year_id', _activeYearId!);
        await _loadOutstandingHeatmap();
      }
      if (mounted) setState(() => _isLoading = false);
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _loadOutstandingHeatmap() async {
    if (_activeYearId == null) return;
    setState(() => _heatmapLoading = true);
    try {
      // Fetch ALL unpaid invoices across ALL years — carry-forward balances are included.
      // Filtering by academic_year_id would miss dues from previous years.
      final invoices = await _supabase
          .from('fee_invoices')
          .select('due_amount, student_id')
          .gt('due_amount', 0);
      // Class anchored to CURRENT active year. OR catches legacy NULL-status rows.
      final records = await _supabase
          .from('student_academic_records')
          .select('student_id, class_name')
          .eq('academic_year_id', _activeYearId!)
          .or('status.neq.inactive,status.is.null');

      final Map<String, String> studentClass = {};
      for (var r in records) {
        studentClass[r['student_id']] = r['class_name'];
      }

      final Map<String, double> classOwed = {};
      final Map<String, Set<String>> classStudentIds = {};
      for (var inv in invoices) {
        final studentId = inv['student_id'] as String;
        final cls = studentClass[studentId];
        if (cls == null) continue;
        classOwed[cls] = (classOwed[cls] ?? 0) + ((inv['due_amount'] as num).toDouble());
        (classStudentIds[cls] ??= {}).add(studentId);
      }

      final list = classOwed.entries.map((e) => {
        'class': e.key,
        'amount': e.value,
        'students': classStudentIds[e.key]?.length ?? 0,
      }).toList();
      list.sort((a, b) => (b['amount'] as double).compareTo(a['amount'] as double));

      if (mounted) {
        setState(() {
          _classOutstanding = list;
          _heatmapLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _heatmapLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_feeStream == null) _initStreams();
    final primaryColor = Theme.of(context).colorScheme.primary;

    final body = _isLoading 
        ? _buildShimmerLoading() 
        : (_activeYearId == null) 
          ? _buildNoDataState()
          : _buildLiveContent(primaryColor);

    if (!widget.showAppBar) {
      return body;
    }

    return Scaffold(
      backgroundColor: const Color(0xFF0F0F12),
      appBar: AppBar(
        title: Text('Financial Analytics', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
      ),
      extendBodyBehindAppBar: true,
      body: body,
    );
  }

  Widget _buildNoDataState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.info_outline, color: Colors.white24, size: 64),
          const SizedBox(height: 16),
          Text('No active academic year found.', style: GoogleFonts.outfit(color: Colors.white38)),
        ],
      ),
    );
  }

  Widget _buildLiveContent(Color primaryColor) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _feeStream,
      builder: (context, feeSnapshot) {
        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: _expenseStream,
          builder: (context, expSnapshot) {
            return StreamBuilder<List<Map<String, dynamic>>>(
              stream: _salaryStream,
              builder: (context, salSnapshot) {
                if (!feeSnapshot.hasData || !expSnapshot.hasData || !salSnapshot.hasData) {
                  return _buildShimmerLoading();
                }

                _totalIncome = feeSnapshot.data!.fold(0.0, (sum, item) => sum + ((item['amount_paid'] ?? 0) as num).toDouble());
                
                // Use finalized slips from salary_slips table (implicitly approved)
                _totalSalaries = salSnapshot.data!.fold(0.0, (sum, item) => sum + ((item['net_pay'] ?? 0) as num).toDouble());
                
                _totalGeneralExpenses = expSnapshot.data!.fold(0.0, (sum, item) => sum + ((item['amount'] ?? 0) as num).toDouble());

                // Categories
                final Map<String, double> categories = {
                  'Salaries': _totalSalaries,
                };
                for (var e in expSnapshot.data!) {
                  final cat = e['category_id'] ?? 'General';
                  categories[cat] = (categories[cat] ?? 0) + ((e['amount'] ?? 0) as num).toDouble();
                }
                _expenseCategories = categories;

                // Trend logic
                _buildDynamicTrend(feeSnapshot.data!);

                // Build monthly comparison data
                _buildMonthlyComparison(feeSnapshot.data!, salSnapshot.data!);

                return _buildMainContent(primaryColor);
              },
            );
          },
        );
      },
    );
  }

  void _buildDynamicTrend(List<Map<String, dynamic>> payments) {
    if (payments.isEmpty) {
      _revenueSpots = [const FlSpot(0, 0)];
      return;
    }

    // Group by month
    final Map<int, double> monthlyRevenue = {};
    for (var p in payments) {
      final date = DateTime.tryParse(p['created_at'] ?? '');
      if (date != null) {
        final month = date.month;
        monthlyRevenue[month] = (monthlyRevenue[month] ?? 0) + ((p['amount_paid'] ?? 0) as num).toDouble();
      }
    }

    // Sort months based on academic start month
    // e.g. if start is 4 (April), order is [4, 5, 6, 7, 8, 9, 10, 11, 12, 1, 2, 3]
    final List<int> academicMonthOrder = List.generate(12, (i) {
      int m = _academicStartMonth + i;
      return m > 12 ? m - 12 : m;
    });

    _revenueSpots = [];
    int xIndex = 0;
    for (var month in academicMonthOrder) {
        if (monthlyRevenue.containsKey(month)) {
            _revenueSpots.add(FlSpot(xIndex.toDouble(), monthlyRevenue[month]! / 1000)); // Scale to K
        } else if (monthlyRevenue.isNotEmpty) {
            // Fill with zero if we have data for other months but not this one
            _revenueSpots.add(FlSpot(xIndex.toDouble(), 0));
        }
        xIndex++;
    }

    if (_revenueSpots.isEmpty) {
      _revenueSpots = [const FlSpot(0, 0)];
    }
  }

  Widget _buildShimmerLoading() {
    return Shimmer.fromColors(
      baseColor: Colors.grey[900]!,
      highlightColor: Colors.grey[800]!,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 120),
        child: Column(
          children: [
            Container(height: 180, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24))),
            const SizedBox(height: 40),
            Container(height: 200, decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(24))),
            const SizedBox(height: 40),
            ...List.generate(3, (i) => Container(
              margin: const EdgeInsets.only(bottom: 12),
              height: 70, 
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
            )),
          ],
        ),
      ),
    );
  }

  Widget _buildMainContent(Color primaryColor) {
    return SingleChildScrollView(
      child: Column(
        children: [
          Stack(
            children: [
              // Background Gradient Glow
              Positioned(
                top: -100,
                right: -50,
                child: Container(
                  width: 300,
                  height: 300,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: primaryColor.withValues(alpha: 0.1),
                    boxShadow: [
                      BoxShadow(color: primaryColor.withValues(alpha: 0.1), blurRadius: 100, spreadRadius: 50)
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(24, 100, 24, 40),
                child: Column(
                  children: [
                    _buildSummaryCard(primaryColor),
                    const SizedBox(height: 40),
                    _buildSectionHeader('Fiscal Trajectory', Icons.trending_up_rounded, primaryColor),
                    const SizedBox(height: 24),
                    _buildChartSection(primaryColor),
                    const SizedBox(height: 40),
                    _buildSectionHeader('Month-over-Month Collections', Icons.bar_chart_rounded, primaryColor),
                    const SizedBox(height: 24),
                    _buildMonthlyComparisonChart(primaryColor),
                    const SizedBox(height: 40),
                    _buildSectionHeader('Financial Health', Icons.favorite_rounded, primaryColor),
                    const SizedBox(height: 24),
                    _buildSalaryRevenueRatio(primaryColor),
                    const SizedBox(height: 40),
                    _buildSectionHeader('Outstanding Fee Heatmap', Icons.grid_view_rounded, primaryColor),
                    const SizedBox(height: 24),
                    _buildOutstandingHeatmap(primaryColor),
                    const SizedBox(height: 40),
                    _buildSectionHeader('Expenditure Audit', Icons.pie_chart_outline_rounded, primaryColor),
                    const SizedBox(height: 24),
                    _buildExpenseBreakdown(primaryColor),
                    const SizedBox(height: 40),
                    _buildExportActions(),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon, Color primaryColor) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: primaryColor.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: primaryColor, size: 20),
        ),
        const SizedBox(width: 12),
        Text(
          title,
          style: GoogleFonts.outfit(
            fontSize: 18, 
            fontWeight: FontWeight.bold, 
            color: Colors.white.withValues(alpha: 0.9),
            letterSpacing: 0.5,
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard(Color primaryColor) {
    final netBalance = _totalIncome - (_totalSalaries + _totalGeneralExpenses);
    return ClipRRect(
      borderRadius: BorderRadius.circular(32),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: const EdgeInsets.all(28),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(32),
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Colors.white.withValues(alpha: 0.1),
                Colors.white.withValues(alpha: 0.02),
              ],
            ),
          ),
          child: Column(
            children: [
              Text(
                'INSTITUTIONAL NET BALANCE',
                style: GoogleFonts.outfit(
                  color: Colors.white38, 
                  fontSize: 11, 
                  fontWeight: FontWeight.w900,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 12),
              ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  colors: [Colors.white, Color(0xFFF2A23A)],
                ).createShader(bounds),
                child: Text(
                  '₹ ${netBalance.toStringAsFixed(0)}',
                  style: GoogleFonts.outfit(
                    color: Colors.white, 
                    fontSize: 42, 
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1,
                  ),
                ),
              ),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 16),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _MiniStat(
                      label: 'REVENUE', 
                      value: '₹ ${(_totalIncome/1000).toStringAsFixed(1)}K', 
                      icon: Icons.south_west_rounded,
                      color: Colors.greenAccent
                    ),
                    Container(width: 1, height: 40, color: Colors.white10),
                    _MiniStat(
                      label: 'EXPENSES', 
                      value: '₹ ${((_totalSalaries + _totalGeneralExpenses)/1000).toStringAsFixed(1)}K', 
                      icon: Icons.north_east_rounded,
                      color: Colors.redAccent
                    ),
                  ],
                ),
              )
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChartSection(Color primaryColor) {
    return Container(
      height: 220,
      padding: const EdgeInsets.only(right: 16, left: 0, top: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: LineChart(
        LineChartData(
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              tooltipBgColor: const Color(0xFF160D0B),
              tooltipRoundedRadius: 8,
              getTooltipItems: (spots) => spots.map((s) => LineTooltipItem(
                '₹${s.y}K',
                GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
              )).toList(),
            ),
          ),
          gridData: const FlGridData(show: false),
          titlesData: const FlTitlesData(show: false),
          borderData: FlBorderData(show: false),
          lineBarsData: [
            LineChartBarData(
              spots: _revenueSpots.isEmpty ? [const FlSpot(0, 0)] : _revenueSpots,
              isCurved: true,
              color: primaryColor,
              barWidth: 4,
              isStrokeCapRound: true,
              dotData: FlDotData(
                show: true,
                getDotPainter: (spot, percent, barData, index) => FlDotCirclePainter(
                  radius: 4,
                  color: Colors.white,
                  strokeWidth: 2,
                  strokeColor: primaryColor,
                ),
              ),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    primaryColor.withValues(alpha: 0.2),
                    primaryColor.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── NEW: Monthly Comparison Builder ──────────────────────────────────

  void _buildMonthlyComparison(List<Map<String, dynamic>> payments, List<Map<String, dynamic>> salaries) {
    final Map<int, double> monthlyFees = {};
    final Map<int, double> monthlySalaries = {};

    for (var p in payments) {
      final date = DateTime.tryParse(p['created_at'] ?? '');
      if (date != null) {
        monthlyFees[date.month] = (monthlyFees[date.month] ?? 0) + ((p['amount_paid'] ?? 0) as num).toDouble();
      }
    }
    for (var s in salaries) {
      final date = DateTime.tryParse(s['start_date'] ?? '');
      if (date != null) {
        monthlySalaries[date.month] = (monthlySalaries[date.month] ?? 0) + ((s['net_pay'] ?? 0) as num).toDouble();
      }
    }

    final List<int> academicOrder = List.generate(12, (i) {
      int m = _academicStartMonth + i;
      return m > 12 ? m - 12 : m;
    });

    final months = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    _monthlyComparison = academicOrder
        .where((m) => (monthlyFees[m] ?? 0) > 0 || (monthlySalaries[m] ?? 0) > 0)
        .map((m) => {
          'month': months[m],
          'fees': monthlyFees[m] ?? 0.0,
          'salary': monthlySalaries[m] ?? 0.0,
        })
        .toList();
  }

  Widget _buildMonthlyComparisonChart(Color primaryColor) {
    if (_monthlyComparison.isEmpty) {
      return _buildEmptyCard('No monthly data available yet');
    }

    return Container(
      height: 260,
      padding: const EdgeInsets.fromLTRB(8, 20, 16, 8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: BarChart(
        BarChartData(
          alignment: BarChartAlignment.spaceAround,
          maxY: _monthlyComparison.fold<double>(0, (max, m) {
            final feeVal = (m['fees'] as double) / 1000;
            final salVal = (m['salary'] as double) / 1000;
            final bigger = feeVal > salVal ? feeVal : salVal;
            return bigger > max ? bigger : max;
          }) * 1.2,
          barTouchData: BarTouchData(
            touchTooltipData: BarTouchTooltipData(
              tooltipRoundedRadius: 8,
              getTooltipItem: (group, groupIndex, rod, rodIndex) {
                final label = rodIndex == 0 ? 'Fees' : 'Salary';
                return BarTooltipItem(
                  '$label: ₹${rod.toY.toStringAsFixed(1)}K',
                  GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12),
                );
              },
            ),
          ),
          titlesData: FlTitlesData(
            show: true,
            topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 40,
                getTitlesWidget: (value, meta) => Text(
                  '${value.toInt()}K',
                  style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10),
                ),
              ),
            ),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                getTitlesWidget: (value, meta) {
                  final idx = value.toInt();
                  if (idx < 0 || idx >= _monthlyComparison.length) return const SizedBox();
                  return Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _monthlyComparison[idx]['month'] as String,
                      style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  );
                },
              ),
            ),
          ),
          gridData: FlGridData(
            show: true,
            drawVerticalLine: false,
            getDrawingHorizontalLine: (value) => FlLine(color: Colors.white.withValues(alpha: 0.03), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          barGroups: _monthlyComparison.asMap().entries.map((entry) {
            final i = entry.key;
            final m = entry.value;
            return BarChartGroupData(
              x: i,
              barRods: [
                BarChartRodData(
                  toY: (m['fees'] as double) / 1000,
                  color: Colors.greenAccent,
                  width: 12,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                ),
                BarChartRodData(
                  toY: (m['salary'] as double) / 1000,
                  color: Colors.redAccent,
                  width: 12,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  // ── NEW: Salary vs Revenue Ratio ──────────────────────────────────

  Widget _buildSalaryRevenueRatio(Color primaryColor) {
    final ratio = _totalIncome > 0 ? (_totalSalaries / _totalIncome * 100) : 0.0;
    final expRatio = _totalIncome > 0 ? (_totalGeneralExpenses / _totalIncome * 100) : 0.0;
    final profitPct = _totalIncome > 0
        ? ((_totalIncome - _totalSalaries - _totalGeneralExpenses) / _totalIncome * 100)
        : 0.0;

    Color ratioColor;
    String ratioLabel;
    IconData ratioIcon;
    if (ratio < 40) {
      ratioColor = Colors.greenAccent;
      ratioLabel = 'Excellent';
      ratioIcon = Icons.thumb_up_rounded;
    } else if (ratio < 60) {
      ratioColor = Colors.orangeAccent;
      ratioLabel = 'Moderate';
      ratioIcon = Icons.thumbs_up_down_rounded;
    } else {
      ratioColor = Colors.redAccent;
      ratioLabel = 'Critical';
      ratioIcon = Icons.warning_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: ratioColor.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(ratioIcon, color: ratioColor, size: 28),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Payroll-to-Revenue: ${ratio.toStringAsFixed(1)}%',
                      style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                    ),
                    Text(
                      ratioLabel,
                      style: GoogleFonts.outfit(color: ratioColor, fontWeight: FontWeight.w600, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 16,
              child: Row(
                children: [
                  if (ratio > 0)
                    Flexible(flex: ratio.round().clamp(1, 100), child: Container(color: Colors.redAccent)),
                  if (expRatio > 0)
                    Flexible(flex: expRatio.round().clamp(1, 100), child: Container(color: Colors.orangeAccent)),
                  if (profitPct > 0)
                    Flexible(flex: profitPct.round().clamp(1, 100), child: Container(color: Colors.greenAccent)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _legendDot('Salary ${ratio.toStringAsFixed(0)}%', Colors.redAccent),
              _legendDot('Expenses ${expRatio.toStringAsFixed(0)}%', Colors.orangeAccent),
              _legendDot('Surplus ${profitPct.toStringAsFixed(0)}%', Colors.greenAccent),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(String label, Color color) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text(label, style: GoogleFonts.outfit(color: Colors.white54, fontSize: 11, fontWeight: FontWeight.w600)),
      ],
    );
  }

  // ── NEW: Outstanding Fee Heatmap ──────────────────────────────────

  Widget _buildOutstandingHeatmap(Color primaryColor) {
    if (_heatmapLoading) {
      return const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
    }
    if (_classOutstanding.isEmpty) {
      return _buildEmptyCard('No outstanding dues found — all clear!');
    }

    final maxAmount = _classOutstanding.first['amount'] as double;

    return Column(
      children: _classOutstanding.map((c) {
        final amount = c['amount'] as double;
        final className = c['class'] as String;
        final students = c['students'] as int;
        final pct = maxAmount > 0 ? (amount / maxAmount) : 0.0;

        Color heatColor;
        if (pct > 0.7) {
          heatColor = Colors.redAccent;
        } else if (pct > 0.35) {
          heatColor = Colors.orangeAccent;
        } else {
          heatColor = Colors.greenAccent;
        }

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: heatColor.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: heatColor.withValues(alpha: 0.15)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 6, height: 20,
                    decoration: BoxDecoration(color: heatColor, borderRadius: BorderRadius.circular(3)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(className, style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
                  ),
                  Text(
                    '₹${(amount / 1000).toStringAsFixed(1)}K',
                    style: GoogleFonts.outfit(color: heatColor, fontWeight: FontWeight.w900, fontSize: 16),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: pct,
                  minHeight: 6,
                  backgroundColor: Colors.white.withValues(alpha: 0.05),
                  valueColor: AlwaysStoppedAnimation(heatColor),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '$students students with pending dues',
                style: GoogleFonts.outfit(color: Colors.white30, fontSize: 11),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildEmptyCard(String message) {
    return Container(
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Center(
        child: Text(message, style: GoogleFonts.outfit(color: Colors.white24)),
      ),
    );
  }
  Widget _buildExpenseBreakdown(Color primaryColor) {
    if (_expenseCategories.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.02),
          borderRadius: BorderRadius.circular(24),
        ),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.inventory_2_outlined, color: Colors.white24, size: 48),
              const SizedBox(height: 16),
              Text('No expenditure data found', style: GoogleFonts.outfit(color: Colors.white24)),
            ],
          ),
        ),
      );
    }
    
    final sortedCats = _expenseCategories.entries.toList()
      ..sort((a,b) => b.value.compareTo(a.value));

    final colors = [primaryColor, Colors.purpleAccent, Colors.blueAccent, Colors.orangeAccent, Colors.tealAccent];

    return Column(
      children: sortedCats.asMap().entries.map((entry) {
        final index = entry.key;
        final cat = entry.value;
        return TweenAnimationBuilder(
          duration: Duration(milliseconds: 400 + (index * 100)),
          tween: Tween<double>(begin: 0, end: 1),
          builder: (context, double value, child) {
            return Opacity(
              opacity: value,
              child: Transform.translate(
                offset: Offset(0, 20 * (1 - value)),
                child: child,
              ),
            );
          },
          child: _buildExpenseItem(
            cat.key, 
            '₹ ${cat.value.toStringAsFixed(0)}', 
            colors[index % colors.length]
          ),
        );
      }).toList(),
    );
  }

  Widget _buildExpenseItem(String title, String value, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: ListTile(
        onTap: () => HapticFeedback.lightImpact(),
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        leading: Container(
          width: 4,
          height: 24,
          decoration: BoxDecoration(
            color: color, 
            borderRadius: BorderRadius.circular(2),
            boxShadow: [BoxShadow(color: color.withValues(alpha: 0.5), blurRadius: 8)]
          ),
        ),
        title: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.w600, fontSize: 15, color: Colors.white70)),
        trailing: Text(value, style: GoogleFonts.outfit(fontWeight: FontWeight.w900, color: Colors.white, fontSize: 16)),
      ),
    );
  }

  Widget _buildExportActions() {
    return Row(
      children: [
        Expanded(
          child: _buildActionButton(
            'Download PDF', 
            Icons.file_download_rounded, 
            const Color(0xFFE38FA2),
            _downloadPdf
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: _buildActionButton(
            'Download CSV', 
            Icons.grid_on_rounded, 
            const Color(0xFFF2A23A),
            _downloadCsv
          ),
        ),
      ],
    );
  }

  Widget _buildActionButton(String label, IconData icon, Color color, VoidCallback onTap) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () {
          HapticFeedback.mediumImpact();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 16),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: color.withValues(alpha: 0.2)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: color, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: GoogleFonts.outfit(color: color, fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<Map<String, dynamic>> _getConsolidatedReportData() async {
    final List<Map<String, dynamic>> years = await _supabase.from('academic_years').select('id, year_name, is_active, start_date');
    
    // Custom sort: Active year first, then chronological ascending
    years.sort((a, b) {
      final aActive = a['is_active'] == true;
      final bActive = b['is_active'] == true;
      if (aActive && !bActive) return -1;
      if (!aActive && bActive) return 1;
      return DateTime.parse(a['start_date']).compareTo(DateTime.parse(b['start_date']));
    });
    
    // Fetch all relevant data at once
    final payments = await _supabase.from('fee_payments').select('amount_paid, payment_date');
    final slips = await _supabase.from('salary_slips').select('net_pay, start_date, academic_year_id');
    final expenses = await _supabase.from('expenses').select('amount, date, academic_year_id');

    List<Map<String, dynamic>> yearReports = [];
    double grandIncome = 0;
    double grandSalaries = 0;
    double grandExpenses = 0;

    for (var yr in years) {
      final yId = yr['id'];
      final yName = yr['year_name'];
      final yStartStr = yr['start_date'];
      // Derive end date (roughly 1 year or fetch properly if needed, but start_date of next year is also a good bound)
      final yStart = DateTime.parse(yStartStr);
      final yEnd = yStart.add(const Duration(days: 366)); // Safe upper bound for a session

      // Attribute payments by date since fee_payments doesn't have academic_year_id
      final yPayments = payments.where((p) {
        final pDate = DateTime.tryParse(p['payment_date']?.toString() ?? '');
        if (pDate == null) return false;
        return pDate.isAfter(yStart.subtract(const Duration(days: 1))) && pDate.isBefore(yEnd);
      }).toList();

      final ySlips = slips.where((s) => s['academic_year_id'] == yId).toList();
      final yExpenses = expenses.where((e) => e['academic_year_id'] == yId).toList();

      Map<String, Map<String, double>> monthlyMap = {}; // "2024-05" -> {income, salaries, expenses}

      void addToMonth(String dateStr, String type, double amt) {
        if (dateStr.isEmpty) return;
        final monthKey = dateStr.substring(0, 7); // YYYY-MM
        final current = monthlyMap[monthKey] ?? {'income': 0, 'salaries': 0, 'expenses': 0};
        current[type] = (current[type] ?? 0) + amt;
        monthlyMap[monthKey] = current;
      }

      for (var p in yPayments) { addToMonth(p['payment_date'].toString(), 'income', (p['amount_paid'] as num).toDouble()); }
      for (var s in ySlips) { addToMonth(s['start_date'].toString(), 'salaries', (s['net_pay'] as num).toDouble()); }
      for (var e in yExpenses) { addToMonth(e['date'].toString(), 'expenses', (e['amount'] as num).toDouble()); }

      final sortedMonthKeys = monthlyMap.keys.toList()..sort();
      final List<Map<String, dynamic>> monthsList = sortedMonthKeys.map((k) {
        final mData = monthlyMap[k]!;
        final date = DateTime.tryParse('$k-01') ?? DateTime.now();
        return {
          'month': DateFormat('MMMM yyyy').format(date),
          'month_key': k,
          'income': mData['income'],
          'salaries': mData['salaries'],
          'expenses': mData['expenses'],
          'net': mData['income']! - (mData['salaries']! + mData['expenses']!),
        };
      }).toList();

      final yIncome = yPayments.fold(0.0, (sum, p) => sum + (p['amount_paid'] as num).toDouble());
      final ySalaries = ySlips.fold(0.0, (sum, s) => sum + (s['net_pay'] as num).toDouble());
      final yExpensesTotal = yExpenses.fold(0.0, (sum, e) => sum + (e['amount'] as num).toDouble());

      grandIncome += yIncome;
      grandSalaries += ySalaries;
      grandExpenses += yExpensesTotal;

      yearReports.add({
        'year': yName,
        'income': yIncome,
        'salaries': ySalaries,
        'expenses': yExpensesTotal,
        'months': monthsList,
      });
    }

    return {
      'yearReports': yearReports,
      'grandIncome': grandIncome,
      'grandSalaries': grandSalaries,
      'grandExpenses': grandExpenses,
    };
  }

  Future<void> _downloadPdf() async {
    setState(() => _isLoading = true);
    try {
      final reportData = await _getConsolidatedReportData();
      
      final file = await PdfService().generateFinancialReport(
        schoolName: 'SHIKSHA NIKETAN',
        yearReports: reportData['yearReports'],
        grandTotalIncome: reportData['grandIncome'],
        grandTotalSalaries: reportData['grandSalaries'],
        grandTotalExpenses: reportData['grandExpenses'],
      );

      final String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Consolidated Financial Summary',
        fileName: 'Institutional_Financial_Summary_${DateTime.now().millisecondsSinceEpoch}.pdf',
        type: FileType.custom,
        allowedExtensions: ['pdf'],
      );

      if (outputFile != null) {
        final newFile = File(outputFile);
        await newFile.writeAsBytes(await file.readAsBytes());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('PDF saved successfully!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ));
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF Download failed: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _downloadCsv() async {
    setState(() => _isLoading = true);
    try {
      final reportData = await _getConsolidatedReportData();
      final List<Map<String, dynamic>> yearReports = reportData['yearReports'];

      final headers = ['Academic Year', 'Month', 'Revenue (INR)', 'Staff Salaries (INR)', 'Gen. Expenses (INR)', 'Net Balance (INR)'];
      List<List<dynamic>> rows = [];

      for (var yr in yearReports) {
        for (var m in yr['months']) {
          rows.add([
            yr['year'],
            m['month'],
            m['income'],
            m['salaries'],
            m['expenses'],
            m['net'],
          ]);
        }
        // Yearly Subtotal
        rows.add([
          'TOTAL FOR ${yr['year']}',
          '',
          yr['income'],
          yr['salaries'],
          yr['expenses'],
          yr['income'] - (yr['salaries'] + yr['expenses']),
        ]);
        rows.add(['', '', '', '', '', '']); // Empty separator
      }

      // Grand Total
      rows.add([
        'GRAND TOTAL (ALL SESSIONS)',
        '',
        reportData['grandIncome'],
        reportData['grandSalaries'],
        reportData['grandExpenses'],
        reportData['grandIncome'] - (reportData['grandSalaries'] + reportData['grandExpenses']),
      ]);

      final csvData = [headers, ...rows];
      final csvString = const ListToCsvConverter().convert(csvData);

      final String? outputFile = await FilePicker.platform.saveFile(
        dialogTitle: 'Save Detailed Financial Report CSV',
        fileName: 'Consolidated_Financial_Report_${DateTime.now().millisecondsSinceEpoch}.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );

      if (outputFile != null) {
        final file = File(outputFile);
        await file.writeAsString(csvString);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('CSV saved successfully!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          ));
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('CSV Download failed: $e')));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _MiniStat({required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: color, size: 12),
            const SizedBox(width: 4),
            Text(
              label,
              style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: GoogleFonts.outfit(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900),
        ),
      ],
    );
  }
}
