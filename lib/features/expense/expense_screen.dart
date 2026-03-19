import 'dart:async';
// ignore_for_file: curly_braces_in_flow_control_structures, unawaited_futures

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/export_service.dart';
import '../../core/utils/responsive_util.dart';
import '../../data/services/access_control_service.dart';

class ExpenseScreen extends StatefulWidget {
  final bool showAppBar;
  const ExpenseScreen({super.key, this.showAppBar = true});

  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends State<ExpenseScreen> {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  final _searchController = TextEditingController();
  String? _selectedCategory;
  String _searchQuery = "";
  
  // Egress Optimization (Stage 2)
  bool _isLoading = false;
  Map<String, dynamic>? _summary;
  List<Map<String, dynamic>> _items = [];
  int _page = 0;
  final int _pageSize = 50;
  String? _activeYearId;
  Timer? _debounce;

  final List<String> _categories = [
    'Infrastructure',
    'Maintenance',
    'Electricity',
    'Water',
    'Stationary',
    'Events',
    'Salaries (Other)',
    'Legal',
    'General'
  ];

  bool get _canEditFinanceInsights => _access.currentUserCanEdit('Finance & Insights');
  bool get _canDeleteFinanceInsights => _access.currentUserCanDelete('Finance & Insights');

  @override
  void initState() {
    super.initState();
    _initialLoad();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _amountController.dispose();
    _descController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _initialLoad() async {
    setState(() => _isLoading = true);
    try {
      if (_activeYearId == null) {
        final yearRes = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
        if (yearRes != null) _activeYearId = yearRes['id'];
      }
      await Future.wait([
        _fetchSummary(),
        _fetchPage(0),
      ]);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _fetchSummary() async {
    final summary = await _supabase.rpc('rpc_get_financial_summary', params: {
      'p_academic_year_id': _activeYearId,
    });
    if (mounted) setState(() => _summary = summary as Map<String, dynamic>);
  }

  Future<void> _fetchPage(int page) async {
    try {
      // 1. Fetch Expenses (Strict Columns + Range)
      final expenseRes = await _supabase.from('expenses')
          .select('id, amount, description, date, category_id')
          .eq('academic_year_id', _activeYearId!)
          .or('is_deleted.is.null,is_deleted.is.false')
          .ilike('description', '%$_searchQuery%')
          .order('date', ascending: false)
          .range(page * _pageSize, (page + 1) * _pageSize - 1);

      // 2. Fetch Salaries (Strict Columns + Range)
      final salaryRes = await _supabase.from('salary_slips')
          .select('id, net_pay, created_at, profiles(full_name)')
          .eq('academic_year_id', _activeYearId!)
          .ilike('profiles.full_name', '%$_searchQuery%')
          .order('created_at', ascending: false)
          .range(page * _pageSize, (page + 1) * _pageSize - 1);

      final List<Map<String, dynamic>> rawExp = List<Map<String, dynamic>>.from(expenseRes);
      final List<Map<String, dynamic>> rawSal = List<Map<String, dynamic>>.from(salaryRes as List);

      final newItems = [
        ...rawExp.map((e) => {...e, 'is_salary': false}),
        ...rawSal.map((s) => {
          'id': s['id'],
          'description': 'Salary: ${s['profiles']?['full_name'] ?? 'Staff'}',
          'amount': s['net_pay'],
          'date': s['created_at'],
          'category': 'Salary',
          'is_salary': true,
        }),
      ];

      newItems.sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));

      if (mounted) {
        setState(() {
          if (page == 0) _items = newItems;
          else _items.addAll(newItems);
          _page = page;
        });
      }
    } catch (e) {
      debugPrint('Error fetching expense page: $e');
    }
  }

  void _onSearchChanged(String query) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      _searchQuery = query;
      _fetchPage(0);
    });
  }

  Future<void> _addExpense() async {
    if (!_canEditFinanceInsights) return;
    try {
      if (_isLoading) return;
      setState(() => _isLoading = true);

      await _supabase.from('expenses').insert({
        'academic_year_id': _activeYearId,
        'amount': double.parse(_amountController.text),
        'description': _descController.text,
        'category_id': _selectedCategory,
        'created_by': _supabase.auth.currentUser?.id,
        'is_deleted': false,
      });

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Expense successfully recorded!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          )
        );
        _amountController.clear();
        _descController.clear();
        _initialLoad(); // Full refresh of summary and first page
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating)
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final body = Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
              colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
            ),
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.outbox_rounded, color: Colors.white70),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Institutional Spending Logs',
                      style: GoogleFonts.outfit(
                        color: Colors.white, 
                        fontSize: ResponsiveUtil.isMobile(context) ? 14 : 16, 
                        fontWeight: FontWeight.w500
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _exportExpenses,
                    icon: const Icon(Icons.file_download_rounded, color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Unified Total Card (Egress Optimized)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('TOTAL EXPENDITURE', 
                          style: GoogleFonts.outfit(color: Colors.white60, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
                        const SizedBox(height: 4),
                        Flexible(
                          child: Text(
                            _summary != null 
                              ? '₹${NumberFormat('#,##,##0', 'en_IN').format(_summary!['total_expenses'])}'
                              : '₹...',
                            style: GoogleFonts.outfit(
                              color: Colors.white, 
                              fontSize: ResponsiveUtil.isMobile(context) ? 20 : 24, 
                              fontWeight: FontWeight.w900,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    if (_isLoading)
                      const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                    else
                      Icon(Icons.analytics_rounded, color: Colors.white.withValues(alpha: 0.5), size: ResponsiveUtil.isMobile(context) ? 24 : 32),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search spending logs...',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _searchQuery.isNotEmpty 
                ? IconButton(icon: const Icon(Icons.clear), onPressed: () {
                    _searchController.clear();
                    _onSearchChanged("");
                  })
                : null,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            ),
          ),
        ),
        Expanded(
          child: _items.isEmpty && _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.receipt_long_rounded, size: 64, color: Colors.black12),
                      const SizedBox(height: 16),
                      Text('No expenditure records found', style: GoogleFonts.outfit(color: Colors.black26)),
                    ],
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _initialLoad,
                  child: ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    itemCount: _items.length + 1,
                    itemBuilder: (context, index) {
                      if (index == _items.length) {
                        return _items.length >= _pageSize 
                          ? Padding(
                              padding: const EdgeInsets.all(24.0),
                              child: Center(
                                child: ElevatedButton(
                                  onPressed: () => _fetchPage(_page + 1),
                                  child: const Text('Load More Records'),
                                ),
                              ),
                            )
                          : const SizedBox(height: 80);
                      }
                      final e = _items[index];
                      final isSalary = e['is_salary'] == true;
                      
                      return Container(
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          leading: CircleAvatar(
                            backgroundColor: (isSalary ? Colors.blue : Colors.red).withValues(alpha: 0.1),
                            child: Icon(
                              isSalary ? Icons.payments_rounded : Icons.remove_circle_outline_rounded, 
                              color: isSalary ? Colors.blueAccent : Colors.red, 
                              size: 20
                            ),
                          ),
                          title: Text(
                            e['description'] ?? 'No Description',
                            style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                DateFormat('MMM dd, yyyy').format(DateTime.parse(e['date'])),
                                style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13),
                              ),
                              Text(
                                (e['category'] ?? (isSalary ? 'Staff Salary' : 'General')).toString().toUpperCase(),
                                style: GoogleFonts.outfit(
                                  color: (isSalary ? Colors.blueAccent : primaryColor).withValues(alpha: 0.5), 
                                  fontSize: 10, 
                                  fontWeight: FontWeight.bold
                                ),
                              ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  '₹${e['amount']}',
                                  style: GoogleFonts.outfit(
                                    fontWeight: FontWeight.w900,
                                    fontSize: ResponsiveUtil.isMobile(context) ? 16 : 18,
                                    color: Colors.white,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (!isSalary && _canDeleteFinanceInsights)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.white24, size: 20),
                                  onPressed: () => _confirmDelete(e['id']),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );

    final fab = _canEditFinanceInsights
        ? FloatingActionButton.extended(
            onPressed: _showAddExpenseDialog,
            backgroundColor: Colors.redAccent,
            icon: const Icon(Icons.add, color: Colors.white),
            label: Text('Record Expense', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
          )
        : null;

    if (!widget.showAppBar) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        body: body,
        floatingActionButton: fab,
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text('Expense Tracker', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: body,
      floatingActionButton: fab,
    );
  }

  Future<void> _confirmDelete(String id) async {
    if (!_canDeleteFinanceInsights) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Expense?'),
        content: const Text('This record will be excluded from reports and logs.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true), 
            child: const Text('Delete', style: TextStyle(color: Colors.red))
          ),
        ],
      ),
    );

    if (confirmed == true) {
      setState(() => _isLoading = true);
      try {
        await _supabase.from('expenses').update({'is_deleted': true}).eq('id', id);
        await _initialLoad();
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  void _showAddExpenseDialog() {
    if (!_canEditFinanceInsights) return;
    final primaryColor = Theme.of(context).colorScheme.primary;
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Record Institutional Expense', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _amountController,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: 'Amount (₹)',
                prefixIcon: Icon(Icons.currency_rupee_rounded, color: primaryColor),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _descController,
              decoration: InputDecoration(
                labelText: 'Description / Purpose',
                prefixIcon: Icon(Icons.description_outlined, color: primaryColor),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: _selectedCategory,
              items: _categories.map((c) => DropdownMenuItem(value: c, child: Text(c, style: GoogleFonts.outfit(fontSize: 14)))).toList(),
              onChanged: (v) => setState(() => _selectedCategory = v),
              decoration: InputDecoration(
                labelText: 'Category',
                prefixIcon: Icon(Icons.category_outlined, color: primaryColor),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey))),
          ElevatedButton(
            onPressed: _addExpense,
            style: ElevatedButton.styleFrom(
              backgroundColor: primaryColor,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text('Save Record', style: GoogleFonts.outfit(color: Colors.white)),
          ),
        ],
      ),
    );
  }
  Future<void> _exportExpenses() async {
    try {
      setState(() => _isLoading = true);
      
      // Strict column selection for export (Egress Optimization)
      final expData = await _supabase.from('expenses')
          .select('id, amount, description, date, category_id')
          .eq('academic_year_id', _activeYearId!)
          .or('is_deleted.is.null,is_deleted.is.false')
          .order('date', ascending: false);

      final salaryData = await _supabase.from('salary_slips')
          .select('net_pay, created_at, profiles(full_name)')
          .eq('academic_year_id', _activeYearId!)
          .order('created_at', ascending: false);
      
      final List<Map<String, dynamic>> expenses = List<Map<String, dynamic>>.from(expData);
      final List<Map<String, dynamic>> salaries = (salaryData as List).map((s) => {
        'date': s['created_at'],
        'category': 'Staff Salary',
        'description': 'Salary: ${s['profiles']?['full_name'] ?? 'Staff Member'}',
        'amount': s['net_pay'],
      }).toList();

      final allItems = [...expenses, ...salaries];
      allItems.sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));
      
      final headers = ['Date', 'Category', 'Description', 'Amount'];
      final rows = allItems.map((e) => [
        DateFormat('yyyy-MM-dd HH:mm').format(DateTime.parse(e['date'])),
        e['category'] ?? 'General',
        e['description'],
        e['amount'],
      ]).toList();

      final result = await ExportService().exportToCsv(
        filename: 'Institutional_Spending_${DateFormat('yyyyMMdd').format(DateTime.now())}', 
        headers: headers, 
        rows: rows
      );

      if (result != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Report saved to: $result'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }
}
