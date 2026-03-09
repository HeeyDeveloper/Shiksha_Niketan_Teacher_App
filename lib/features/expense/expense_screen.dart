import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/services/export_service.dart';

class ExpenseScreen extends StatefulWidget {
  final bool showAppBar;
  const ExpenseScreen({super.key, this.showAppBar = true});

  @override
  State<ExpenseScreen> createState() => _ExpenseScreenState();
}

class _ExpenseScreenState extends State<ExpenseScreen> {
  final _supabase = Supabase.instance.client;
  final _amountController = TextEditingController();
  final _descController = TextEditingController();
  final _searchController = TextEditingController();
  String? _selectedCategory;
  DateTime? _startDate;
  DateTime? _endDate;
  String _searchQuery = "";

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

  Future<void> _addExpense() async {
    try {
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      
      await _supabase.from('expenses').insert({
        'academic_year_id': activeYear['id'],
        'amount': double.parse(_amountController.text),
        'description': _descController.text,
        'category_id': _selectedCategory,
        'created_by': _supabase.auth.currentUser?.id,
      });

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Expense successfully recorded!'),
            backgroundColor: Colors.green,
            behavior: SnackBarBehavior.floating,
          )
        );
        _amountController.clear();
        _descController.clear();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: Colors.red,
            behavior: SnackBarBehavior.floating,
          )
        );
      }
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
                  const SizedBox(width: 12),
                  Text(
                    'Institutional Spending Logs',
                    style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                  ),
                  const Spacer(),
                  IconButton(
                    onPressed: _exportExpenses,
                    icon: const Icon(Icons.file_download_rounded, color: Colors.white),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              // Unified Total Card
              StreamBuilder(
                stream: _supabase.from('expenses').stream(primaryKey: ['id']),
                builder: (context, expSnapshot) {
                  return FutureBuilder(
                    future: _supabase.from('salary_slips').select('net_pay'),
                    builder: (context, salSnapshot) {
                      double totalEx = 0;
                      if (expSnapshot.hasData) {
                        totalEx += (expSnapshot.data as List).fold(0.0, (sum, e) => sum + ((e['amount'] ?? 0) as num).toDouble());
                      }
                      if (salSnapshot.hasData) {
                        totalEx += (salSnapshot.data as List).fold(0.0, (sum, s) => sum + ((s['net_pay'] ?? 0) as num).toDouble());
                      }
                      
                      return Container(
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
                                Text('₹${NumberFormat('#,##,##0', 'en_IN').format(totalEx)}', 
                                  style: GoogleFonts.outfit(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w900)),
                              ],
                            ),
                            Icon(Icons.analytics_rounded, color: Colors.white.withValues(alpha: 0.5), size: 32),
                          ],
                        ),
                      );
                    },
                  );
                }
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v.toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Search spending logs...',
              prefixIcon: const Icon(Icons.search_rounded),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            ),
          ),
        ),
        Expanded(
          child: StreamBuilder(
            stream: _supabase.from('expenses').stream(primaryKey: ['id']),
            builder: (context, expSnapshot) {
              return FutureBuilder(
                future: _supabase.from('salary_slips').select('*, profiles(full_name)').order('created_at', ascending: false),
                builder: (context, salarySnapshot) {
                  if (!expSnapshot.hasData || !salarySnapshot.hasData) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final List<Map<String, dynamic>> rawExpenses = List<Map<String, dynamic>>.from(expSnapshot.data!);
                  final List<Map<String, dynamic>> rawSalaries = List<Map<String, dynamic>>.from(salarySnapshot.data as List);

                  // Map salaries to expense format
                  final mappedSalaries = rawSalaries.map((s) => {
                    'id': s['id'],
                    'description': 'Salary: ${s['profiles']?['full_name'] ?? 'Staff Member'}',
                    'amount': s['net_pay'],
                    'date': s['created_at'],
                    'category': 'Staff Salary',
                    'is_salary': true,
                    'status': 'active',
                  }).toList();

                  final allItems = [
                    ...rawExpenses.map((e) => {...e, 'is_salary': false}),
                    ...mappedSalaries,
                  ];

                  // Client-side filtering
                  final filteredItems = allItems.where((e) {
                    final desc = (e['description'] ?? "").toString().toLowerCase();
                    final cat = (e['category'] ?? "").toString().toLowerCase();
                    final matchesSearch = desc.contains(_searchQuery) || cat.contains(_searchQuery);
                    final isNotDeleted = e['status'] != 'deleted' && e['is_deleted'] != true;
                    return matchesSearch && isNotDeleted;
                  }).toList();
                  
                  // Sort by date descending
                  filteredItems.sort((a, b) => b['date'].toString().compareTo(a['date'].toString()));
                  
                  if (filteredItems.isEmpty) {
                    return Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.receipt_long_rounded, size: 64, color: Colors.black12),
                          const SizedBox(height: 16),
                          Text('No expenditure records found', style: GoogleFonts.outfit(color: Colors.black26)),
                        ],
                      ),
                    );
                  }

                  return ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                    itemCount: filteredItems.length,
                    itemBuilder: (context, index) {
                      final e = filteredItems[index];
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
                          border: Border.all(color: Colors.white.withOpacity(0.05)),
                        ),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                          leading: CircleAvatar(
                            backgroundColor: (isSalary ? Colors.blue : Colors.red).withOpacity(0.1),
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
                                (e['category'] ?? 'General').toString().toUpperCase(),
                                style: GoogleFonts.outfit(
                                  color: (isSalary ? Colors.blueAccent : primaryColor).withOpacity(0.5), 
                                  fontSize: 10, 
                                  fontWeight: FontWeight.bold
                                ),
                              ),
                            ],
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '₹${e['amount']}',
                                style: GoogleFonts.outfit(
                                  fontWeight: FontWeight.w900,
                                  fontSize: 18,
                                  color: Colors.white,
                                ),
                              ),
                              if (!isSalary)
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.white24, size: 20),
                                  onPressed: () async {
                                    await _confirmDelete(e['id']);
                                    if (context.mounted) setState(() {});
                                  },
                                ),
                            ],
                          ),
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
    );

    final fab = FloatingActionButton.extended(
      onPressed: _showAddExpenseDialog,
      backgroundColor: Colors.redAccent,
      icon: const Icon(Icons.add, color: Colors.white),
      label: Text('Record Expense', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
    );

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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete Expense?'),
        content: const Text('This will move the record to deleted state and exclude it from reports.'),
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
      await _supabase.from('expenses').delete().eq('id', id);
    }
  }

  void _showAddExpenseDialog() {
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
      final expData = await _supabase.from('expenses').select().eq('is_deleted', false).order('date', ascending: false);
      final salaryData = await _supabase.from('salary_slips').select('*, profiles(full_name)').order('created_at', ascending: false);
      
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
        e['category'],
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
    }
  }
}
