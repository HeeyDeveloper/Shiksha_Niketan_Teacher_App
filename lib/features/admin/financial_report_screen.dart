import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/services/pdf_service.dart';
import '../../data/services/export_service.dart';
import 'dart:io';
import 'package:share_plus/share_plus.dart';

class FinancialReportScreen extends StatefulWidget {
  const FinancialReportScreen({super.key});

  @override
  State<FinancialReportScreen> createState() => _FinancialReportScreenState();
}

class _FinancialReportScreenState extends State<FinancialReportScreen> {
  final _supabase = Supabase.instance.client;
  double _totalIncome = 0;
  double _totalSalaries = 0;
  double _totalGeneralExpenses = 0;
  Map<String, double> _expenseCategories = {};
  List<FlSpot> _revenueSpots = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchFinancialData();
  }

  Future<void> _fetchFinancialData() async {
    try {
      // 1. Fetch Invoices (Income)
      final invoices = await _supabase.from('fee_invoices').select('amount_paid');
      _totalIncome = invoices.fold(0, (sum, item) => sum + (item['amount_paid'] as num).toDouble());

      // 2. Fetch Salaries (Expense)
      final salaries = await _supabase.from('salaries').select('net_salary').eq('status', 'approved');
      _totalSalaries = salaries.fold(0, (sum, item) => sum + (item['net_salary'] as num).toDouble());

      // 3. Fetch General Expenses (Expense)
      final expenses = await _supabase.from('expenses').select().neq('status', 'deleted');
      _totalGeneralExpenses = expenses.fold(0, (sum, item) => sum + (item['amount'] as num).toDouble());

      // 4. Categorize Expenses
      final Map<String, double> categories = {
        'Salaries': _totalSalaries,
      };
      for (var e in expenses) {
        final cat = e['category'] ?? 'General';
        categories[cat] = (categories[cat] ?? 0) + (e['amount'] as num).toDouble();
      }
      _expenseCategories = categories;

      // 5. Build Revenue Trend (Dummy logic for now, should group by month)
      _revenueSpots = [
        const FlSpot(0, 10000),
        const FlSpot(1, 45000),
        const FlSpot(2, 32000),
        const FlSpot(3, 89000),
        const FlSpot(4, 54000),
        const FlSpot(5, 78000),
      ];

      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
       if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('Financial Analytics', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
              decoration: BoxDecoration(
                color: primaryColor,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(24),
                  bottomRight: Radius.circular(24),
                ),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      const Icon(Icons.analytics_rounded, color: Colors.white70),
                      const SizedBox(width: 12),
                      Text(
                        'Fiscal Performance Review',
                        style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                      const Spacer(),
                      IconButton(
                        onPressed: _exportPdf,
                        icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.white),
                      ),
                      IconButton(
                        onPressed: _exportCsv,
                        icon: const Icon(Icons.file_download_rounded, color: Colors.white),
                      ),
                      if (_isLoading) 
                        const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _buildSummaryCard(),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Revenue Trend',
                    style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: primaryColor),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    height: 200,
                    padding: const EdgeInsets.only(top: 20),
                    child: _buildProfitChart(primaryColor),
                  ),
                  const SizedBox(height: 40),
                  Text(
                    'Expense Distribution',
                    style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.bold, color: primaryColor),
                  ),
                  const SizedBox(height: 16),
                  _buildExpenseBreakdown(primaryColor),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard() {
    final netBalance = _totalIncome - (_totalSalaries + _totalGeneralExpenses);
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.5),
            blurRadius: 20,
            offset: const Offset(0, 10),
          )
        ],
      ),
      child: Column(
        children: [
          Text(
            'Institutional Net Balance',
            style: GoogleFonts.outfit(color: Colors.white38, fontSize: 14, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(
            '₹ ${netBalance.toStringAsFixed(2)}',
            style: GoogleFonts.outfit(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 24),
          const Divider(height: 1, color: Colors.white10),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _MiniStat(label: 'GROSS INCOME', value: '₹ ${(_totalIncome/1000).toStringAsFixed(1)}K', color: Colors.greenAccent),
              Container(width: 1, height: 30, color: Colors.white10),
              _MiniStat(label: 'TOTAL EXPENSE', value: '₹ ${((_totalSalaries + _totalGeneralExpenses)/1000).toStringAsFixed(1)}K', color: Colors.redAccent),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildProfitChart(Color primaryColor) {
    return LineChart(
      LineChartData(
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
            dotData: const FlDotData(show: false),
            belowBarData: BarAreaData(
              show: true,
              color: primaryColor.withOpacity(0.08),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExpenseBreakdown(Color primaryColor) {
    if (_expenseCategories.isEmpty) {
      return const Center(child: Text('No expense data available', style: TextStyle(color: Colors.white24)));
    }
    
    final sortedCats = _expenseCategories.entries.toList()
      ..sort((a,b) => b.value.compareTo(a.value));

    final colors = [primaryColor, Colors.purpleAccent, Colors.blueAccent, Colors.orangeAccent, Colors.tealAccent];

    return Column(
      children: sortedCats.asMap().entries.map((entry) {
        final index = entry.key;
        final cat = entry.value;
        return _buildExpenseItem(
          cat.key, 
          '₹ ${cat.value.toStringAsFixed(0)}', 
          colors[index % colors.length]
        );
      }).toList(),
    );
  }

  Widget _buildExpenseItem(String title, String value, Color color) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: ListTile(
        leading: Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        title: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white70)),
        trailing: Text(value, style: GoogleFonts.outfit(fontWeight: FontWeight.w900, color: Colors.white)),
      ),
    );
  }
  Future<void> _exportPdf() async {
    try {
      final file = await PdfService().generateFinancialReport(
        schoolName: 'SHIKSHA NIKETAN',
        income: _totalIncome,
        salaries: _totalSalaries,
        generalExpenses: _totalGeneralExpenses,
        categories: _expenseCategories,
      );
      await Share.shareXFiles([XFile(file.path)], text: 'Institutional Financial Report');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('PDF Export failed: $e')));
    }
  }

  Future<void> _exportCsv() async {
    try {
      final headers = ['Category', 'Type', 'Amount'];
      final rows = [
        ['Overall Income', 'Revenue', _totalIncome],
        ['Staff Salaries', 'Expense', _totalSalaries],
        ['General Expenses', 'Expense', _totalGeneralExpenses],
        ..._expenseCategories.entries.map((e) => [e.key, 'Expense Detail', e.value]),
      ];
      await ExportService().exportToCsv(filename: 'Financial_Analytics', headers: headers, rows: rows);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('CSV Export failed: $e')));
    }
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const _MiniStat({required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: GoogleFonts.outfit(color: color, fontSize: 18, fontWeight: FontWeight.bold),
        ),
      ],
    );
  }
}
