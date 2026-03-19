// ignore_for_file: unused_element

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/utils/stream_resilience.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../data/repositories/audit_log_repository.dart';
import '../../data/services/pdf_service.dart';
import '../../data/services/export_service.dart';
import 'package:rxdart/rxdart.dart';
import '../../data/services/whatsapp_service.dart';
import '../../core/constants/app_constants.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../data/services/access_control_service.dart';

class FeeManagementScreen extends ConsumerStatefulWidget {
  final bool showAppBar;
  const FeeManagementScreen({super.key, this.showAppBar = true});

  @override
  ConsumerState<FeeManagementScreen> createState() => _FeeManagementScreenState();
}

class _FeeManagementScreenState extends ConsumerState<FeeManagementScreen> {
  final _supabase = Supabase.instance.client;
  final _pdfService = PdfService();
  final _whatsappService = WhatsAppService();
  final _access = AccessControlService();
  bool _isProcessing = false;
  final Map<String, Map<String, dynamic>> _studentCache = {};
  final Set<String> _pendingStudentIds = {};
  late final Stream<List<Map<String, dynamic>>> _recordsStream;
  StreamSubscription<List<Map<String, dynamic>>>? _recordsSubscription;
  
  bool _isSearching = false;
  final _searchController = TextEditingController();
  String _searchQuery = '';

  bool get _canEditFeeManagement =>
      _access.currentUserCanEdit('Students') ||
      _access.currentUserCanEdit('Staff Finances');

  bool get _canDeleteFeeManagement =>
      _access.currentUserCanDelete('Students') ||
      _access.currentUserCanDelete('Staff Finances');

  @override
  void initState() {
    super.initState();
    _recordsStream = Rx.combineLatest2(
      StreamResilience.resilientStream(
        () => _supabase
            .from('fee_invoices')
            .stream(primaryKey: ['id'])
            .order('created_at', ascending: false)
            .limit(50),
        debugLabel: 'FeeInvoices',
      ),
      StreamResilience.resilientStream(
        () => _supabase
            .from('fee_payments')
            .stream(primaryKey: ['id'])
            .order('payment_date', ascending: false)
            .limit(50),
        debugLabel: 'FeePayments',
      ),
      (List<Map<String, dynamic>> invoices, List<Map<String, dynamic>> payments) {
        return <Map<String, dynamic>>[
          ...invoices.map((i) => {...i, '_itemType': 'invoice'}),
          ...payments.map((p) => {...p, '_itemType': 'payment'}),
        ];
      },
    ).asBroadcastStream();

    _recordsSubscription = _recordsStream.listen((data) {
      final allStudentIds = data
          .map((e) => e['student_id']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();
      if (allStudentIds.isNotEmpty) {
        unawaited(_fetchMissingStudents(allStudentIds));
      }
    });
  }

  @override
  void dispose() {
    _recordsSubscription?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchMissingStudents(List<String> studentIds) async {
    final missingIds = studentIds
        .toSet()
        .where((id) => !_studentCache.containsKey(id) && !_pendingStudentIds.contains(id))
        .toList();
    if (missingIds.isEmpty) return;

    _pendingStudentIds.addAll(missingIds);
    try {
      final data = await _supabase
          .from('students')
          .select('id, full_name, admission_no, father_name, current_balance, student_academic_records(class_name, academic_years!inner(is_active))')
          .eq('student_academic_records.academic_years.is_active', true)
          .inFilter('id', missingIds);
      
      if (mounted) {
        setState(() {
          for (var s in data) {
            final records = s['student_academic_records'] as List?;
            final activeRecord = records != null && records.isNotEmpty ? records.first : null;
            
            _studentCache[s['id']] = {
              'id': s['id'],
              'full_name': s['full_name'],
              'admission_no': s['admission_no'],
              'father_name': s['father_name'],
              'current_balance': (s['current_balance'] as num?)?.toDouble() ?? 0.0,
              'class_name': activeRecord?['class_name'] ?? 'N/A',
            };
          }
        });
      }
    } catch (e) {
      debugPrint('Error fetching student details: $e');
    } finally {
      _pendingStudentIds.removeAll(missingIds);
    }
  }

  Future<void> _sendBulkReminders() async {
    if (!_canEditFeeManagement) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Send Reminders?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: const Text('This will automatically generate invoices for the current month and send WhatsApp reminders to all parents with an outstanding balance. Continue?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Send Now'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      setState(() => _isProcessing = true);
      
      final now = DateTime.now();
      final monthStr = "${now.year}-${now.month.toString().padLeft(2, '0')}-01";
      
      await _supabase.rpc('rpc_generate_monthly_fees', params: {
        'force_month': monthStr,
      });

      // Fetch all students who have UNPAID invoices for this month to send them the "Fee Due Receipt"
      final studentsWithDues = await _supabase.from('students')
          .select('id, full_name, admission_no, current_balance, parents(parent_name, phone_number), student_academic_records(class_name)')
          .gt('current_balance', 0)
          .eq('is_active', true);

      int sentCount = 0;
      for (var student in studentsWithDues) {
        final double balance = (student['current_balance'] as num).toDouble();
        final rawParent = student['parents'];
        final Map<String, dynamic>? parent = (rawParent is List && rawParent.isNotEmpty) ? rawParent.first : (rawParent is Map<String, dynamic> ? rawParent : null);
        final String className = (student['student_academic_records'] as List?)?.first?['class_name'] ?? 'N/A';
        
        // Fetch current month's invoices for the breakdown
        final invoicesForMonth = await _supabase.from('fee_invoices')
            .select('id, student_id, total_amount, due_amount, remarks, fee_type, month_year')
            .eq('student_id', student['id'])
            .eq('month_year', monthStr);

        if (invoicesForMonth.isEmpty) continue;

        // Calculate Previous Dues (Life balance - Current Month's Dues)
        final double currentDues = invoicesForMonth.fold(0.0, (s, i) => s + (i['due_amount'] as num).toDouble());
        final double previousDues = balance - currentDues;
        
        final List<Map<String, dynamic>> finalBreakdown = List<Map<String, dynamic>>.from(invoicesForMonth);
        if (previousDues > 0.01) {
          finalBreakdown.add({
            'fee_type': 'previous_dues',
            'remarks': 'Dues from Previous Months',
            'total_amount': previousDues,
            'due_amount': previousDues,
            'month_year': monthStr,
          });
        }

        // Generate PDF
        final pdfFile = await _pdfService.generateFeeReceipt(
          schoolName: AppConstants.schoolName,
          studentName: student['full_name'],
          admissionNo: student['admission_no']?.toString() ?? 'N/A',
          amount: balance,
          month: DateFormat('MMMM yyyy').format(now),
          receiptNo: 'INV-${DateFormat('yyyyMM').format(now)}${student['id'].toString().substring(0, 4).toUpperCase()}',
          parentName: parent?['parent_name'],
          className: className,
          pdfTitle: 'STUDENT FEE DUE RECEIPT',
          breakdown: finalBreakdown,
        );

        // Upload
        final fileName = 'due_${student['id']}_${now.millisecondsSinceEpoch}.pdf';
        await _supabase.storage.from('fee-receipts').upload('reminders/$fileName', pdfFile);
        final pdfUrl = _supabase.storage.from('fee-receipts').getPublicUrl('reminders/$fileName');

        // Send WhatsApp
        await _whatsappService.sendNewChargeAlert(
          studentId: student['id'],
          purpose: 'Monthly School Fees',
          month: DateFormat('MMMM yyyy').format(now),
          amount: '₹${balance.toStringAsFixed(0)}',
          balance: '₹${balance.toStringAsFixed(0)}',
          pdfUrl: pdfUrl,
        );
        sentCount++;
      }
      
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Auto-billing complete! Generated and sent $sentCount "Fee Due" receipts via WhatsApp.'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Workflow failed: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _sendBulkMonthlyStatements() async {
    if (!_canEditFeeManagement) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Send Bulk Statements?', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: const Text('This will generate and send full monthly fee statements (PDFs) via WhatsApp to all students who have had transactions (billing or payments) in the current month. Continue?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Send All'),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      setState(() => _isProcessing = true);
      
      final now = DateTime.now();
      final monthStr = "${now.year}-${now.month.toString().padLeft(2, '0')}-01";
      final monthLabel = DateFormat('MMMM yyyy').format(now);

      // 1. Fetch all invoices and payments for the current month
      final invoices = await _supabase.from('fee_invoices').select('id, student_id, total_amount, due_amount, remarks, fee_type, month_year').eq('month_year', monthStr);
      final payments = await _supabase.from('fee_payments').select('id, student_id, amount_paid, payment_mode, description, payment_date').gte('payment_date', monthStr).lt('payment_date', DateFormat('yyyy-MM-dd').format(DateTime(now.year, now.month + 1, 1)));

      final allData = [
        ...invoices.map((i) => {...i, '_itemType': 'invoice'}),
        ...payments.map((p) => {...p, '_itemType': 'payment'}),
      ];

      // 2. Group by student ID
      final Map<String, List<Map<String, dynamic>>> studentsToProcess = {};
      for (var item in allData) {
        final id = item['student_id'].toString();
        studentsToProcess[id] ??= [];
        studentsToProcess[id]!.add(item);
      }

      if (studentsToProcess.isEmpty) {
        throw 'No transactions found for $monthLabel';
      }

      // 3. Process each student
      int sentCount = 0;
      final settings = await _supabase.from('school_settings').select('school_name').single();
      final schoolName = settings['school_name'] ?? 'Shiksha Niketan School';

      for (var entry in studentsToProcess.entries) {
        final studentId = entry.key;
        final group = entry.value;

        // Fetch student details if not in cache
        if (!_studentCache.containsKey(studentId)) {
          await _fetchMissingStudents([studentId]);
        }
        final stData = _studentCache[studentId];
        if (stData == null) continue;

        final totalPaid = group.where((e) => e['_itemType'] == 'payment').fold(0.0, (p, e) => p + (e['amount_paid'] as num).toDouble());
        // Calculate net balance for THIS student's current activity (or use real-time balance)
        final studentInfo = await _supabase.from('students').select('current_balance').eq('id', studentId).single();
        final double netBalance = (studentInfo['current_balance'] as num).toDouble();
        final double totalBilled = netBalance + totalPaid;

        // Generate PDF
        final pdfFile = await _pdfService.generateFeeReceipt(
          schoolName: schoolName,
          studentName: stData['full_name'],
          admissionNo: stData['admission_no'].toString(),
          amount: netBalance,
          month: monthLabel,
          receiptNo: 'STM-${DateTime.now().millisecondsSinceEpoch}',
          parentName: stData['father_name'],
          className: stData['class_name'],
          breakdown: group,
          pdfTitle: 'MONTHLY FEE STATEMENT',
        );

        // Upload with Resilience
        final fileName = "bulk_statement_${stData['admission_no']}_${DateTime.now().millisecondsSinceEpoch}.pdf";
        await StreamResilience.resilientAsync(
          () => _supabase.storage.from('fee-receipts').upload(fileName, pdfFile),
          debugLabel: 'BulkUpload-${stData['admission_no']}',
        );
        final pdfUrl = _supabase.storage.from('fee-receipts').getPublicUrl(fileName);

        // Send WhatsApp with Resilience
        final success = await StreamResilience.resilientAsync(
          () => _whatsappService.sendMonthlyStatement(
            studentId: studentId,
            studentName: stData['full_name'],
            month: monthLabel,
            billed: totalBilled.toStringAsFixed(0),
            paid: totalPaid.toStringAsFixed(0),
            outstanding: netBalance.toStringAsFixed(0),
            pdfUrl: pdfUrl,
          ),
          debugLabel: 'BulkWhatsApp-${stData['admission_no']}',
        );

        if (success) sentCount++;
        
        // Brief delay between students to avoid connection saturation
        await Future.delayed(const Duration(milliseconds: 500));
      }

      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Bulk sharing complete! Successfully sent $sentCount monthly statements.'),
          backgroundColor: Colors.green,
        ));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Bulk sharing failed: $e'), backgroundColor: Colors.red));
      }
    }
  }


  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Column(
      children: [
        Container(
          padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
          decoration: BoxDecoration(
            color: primaryColor,
            borderRadius: const BorderRadius.only(
              bottomLeft: Radius.circular(24),
              bottomRight: Radius.circular(24),
            ),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isCompactHeader = constraints.maxWidth < 520;

              Widget searchField() => Container(
                    height: 40,
                    decoration: BoxDecoration(
                      color: Colors.black12,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TextField(
                      controller: _searchController,
                      autofocus: true,
                      style: GoogleFonts.outfit(color: Colors.white, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'Search by student name, ADM, or class...',
                        hintStyle: GoogleFonts.outfit(color: Colors.white24, fontSize: 13),
                        prefixIcon: const Icon(Icons.search_rounded, color: Colors.white38, size: 20),
                        suffixIcon: IconButton(
                          icon: const Icon(Icons.close_rounded, color: Colors.white38, size: 20),
                          onPressed: () {
                            setState(() {
                              _isSearching = false;
                              _searchController.clear();
                              _searchQuery = '';
                            });
                          },
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                      onChanged: (val) => setState(() => _searchQuery = val),
                    ),
                  );

              List<Widget> actionButtons() => [
                    if (!_isSearching)
                      IconButton(
                        onPressed: () => setState(() => _isSearching = true),
                        icon: const Icon(Icons.search_rounded, color: Colors.white),
                        tooltip: 'Search Records',
                      ),
                    IconButton(
                      onPressed: _canEditFeeManagement
                          ? () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.billingSettings)
                          : null,
                      icon: const Icon(Icons.settings_suggest_rounded, color: Colors.white70),
                      tooltip: 'App Automation & Fine Settings',
                    ),
                    IconButton(
                      onPressed: (!_canEditFeeManagement || _isProcessing)
                          ? null
                          : _sendBulkMonthlyStatements,
                      icon: _isProcessing
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.forward_to_inbox_rounded, color: Colors.white),
                      tooltip: 'Bulk Share Monthly Statements',
                    ),
                    IconButton(
                      onPressed: _exportFees,
                      icon: const Icon(Icons.file_download_rounded, color: Colors.white),
                    ),
                  ];

              if (!isCompactHeader) {
                return Row(
                  children: [
                    if (!_isSearching) ...[
                      const Icon(Icons.receipt_long_rounded, color: Colors.white70),
                      const SizedBox(width: 12),
                      Text(
                        'Institutional Billing Records',
                        style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                      ),
                    ] else
                      Expanded(child: searchField()),
                    const Spacer(),
                    ...actionButtons(),
                  ],
                );
              }

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!_isSearching)
                    Row(
                      children: [
                        const Icon(Icons.receipt_long_rounded, color: Colors.white70),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'Institutional Billing Records',
                            style: GoogleFonts.outfit(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    )
                  else
                    searchField(),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: Wrap(
                      spacing: 4,
                      runSpacing: 4,
                      children: actionButtons(),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
        Expanded(
          child: StreamBuilder<List<Map<String, dynamic>>>(
            stream: _recordsStream,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }
              final data = snapshot.data ?? [];

              if (data.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.receipt_outlined, size: 64, color: primaryColor.withValues(alpha: 0.1)),
                      const SizedBox(height: 16),
                      Text('No transaction records found.', style: GoogleFonts.outfit(color: Colors.white24)),
                    ],
                  ),
                );
              }

              final Map<String, Map<String, List<Map<String, dynamic>>>> grouped = {};
              for (var item in data) {
                final studentId = item['student_id'].toString();
                final stData = _studentCache[studentId];
                final classKey = stData?['class_name'] ?? 'Loading...';
                
                grouped[classKey] ??= {};
                grouped[classKey]![studentId] ??= [];
                grouped[classKey]![studentId]!.add(item);
              }

              // Apply search filter to grouped data
              if (_searchQuery.isNotEmpty) {
                final query = _searchQuery.toLowerCase();
                grouped.forEach((className, students) {
                  students.removeWhere((id, items) {
                    final stData = _studentCache[id];
                    if (stData == null) return false; // Keep while loading details
                    
                    final name = stData['full_name']?.toString().toLowerCase() ?? '';
                    final adm = stData['admission_no']?.toString().toLowerCase() ?? '';
                    final classNameStr = stData['class_name']?.toString().toLowerCase() ?? '';
                    
                    return !name.contains(query) && 
                           !adm.contains(query) && 
                           !classNameStr.contains(query);
                  });
                });
                grouped.removeWhere((className, students) => students.isEmpty);
              }

              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: grouped.length,
                itemBuilder: (context, mIdx) {
                  final classKey = grouped.keys.elementAt(mIdx);
                  final classGroup = grouped[classKey]!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      buildHeader(classKey),
                      ...classGroup.entries.map((stEntry) {
                        final stId = stEntry.key;
                        final items = stEntry.value;
                        final stData = _studentCache[stId];
                        final name = stData?['full_name'] ?? 'Loading...';
                        final admNo = stData?['admission_no'] ?? '...';
                        final double liveBalance = stData?['current_balance'] ?? 0.0;
                        
                        double totalBilled = 0;
                        double totalPaid = 0;
                        for (var it in items) {
                          if (it['_itemType'] == 'invoice') {
                            totalBilled += (it['total_amount'] as num).toDouble();
                          } else {
                            totalPaid += (it['amount_paid'] as num).toDouble();
                          }
                        }

                        // Group transactions by month for the expansion view
                        final Map<String, List<Map<String, dynamic>>> monthGroupedItems = {};
                        for (var it in items) {
                          final dateStr = it['_itemType'] == 'invoice' ? it['month_year'] : it['payment_date'];
                          final date = DateTime.tryParse(dateStr.toString()) ?? DateTime.now();
                          final mKey = DateFormat('MMMM yyyy').format(date);
                          monthGroupedItems[mKey] ??= [];
                          monthGroupedItems[mKey]!.add(it);
                        }

                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: const Color(0xFF160D0B),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                          ),
                          child: ExpansionTile(
                            iconColor: primaryColor,
                            tilePadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
                            title: Text(name, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white)),
                            subtitle: Text('ADM: $admNo | ${items.length} Transactions', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12)),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('${liveBalance >= 0 ? "Owed" : "Overpaid"}: ₹${liveBalance.abs().toStringAsFixed(0)}', 
                                  style: GoogleFonts.outfit(color: liveBalance > 0 ? Colors.redAccent : Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 14)),
                                const Icon(Icons.expand_more_rounded, size: 18, color: Colors.white24),
                              ],
                            ),
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                                child: Column(
                                  children: [
                                    const Divider(color: Colors.white10),
                                    const SizedBox(height: 12),
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.spaceAround,
                                      children: [
                                        _buildSnapshotBox('Total Billed', totalBilled, Colors.white70),
                                        _buildSnapshotBox('Total Paid', totalPaid, Colors.greenAccent),
                                        _buildSnapshotBox('Outstanding', liveBalance, liveBalance > 0 ? Colors.redAccent : Colors.blueAccent),
                                      ],
                                    ),
                                    const SizedBox(height: 16),
                                    ...monthGroupedItems.entries.map((mEntry) {
                                      return Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Padding(
                                            padding: const EdgeInsets.symmetric(vertical: 8),
                                            child: Text(mEntry.key.toUpperCase(), style: GoogleFonts.outfit(color: Colors.white24, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1.1)),
                                          ),
                                          ...mEntry.value.map((it) {
                                            if (it['_itemType'] == 'invoice') {
                                              return _buildInvoiceItem(it, name, admNo, stData, mEntry.key, DateTime.now());
                                            } else {
                                              return _buildPaymentItem(it, name, admNo);
                                            }
                                          }),
                                          const SizedBox(height: 12),
                                        ],
                                      );
                                    }),
                                    const SizedBox(height: 8),
                                    if (_canEditFeeManagement)
                                      ElevatedButton.icon(
                                        onPressed: () => _sendWhatsAppStatement(
                                          studentName: name,
                                          admissionNo: admNo,
                                          month: DateFormat('MMMM yyyy').format(DateTime.now()),
                                          group: items,
                                          netBalance: liveBalance,
                                          studentData: stData,
                                        ),
                                        icon: const Icon(Icons.share_rounded, size: 18),
                                        label: const Text('Share Fee Statement'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: const Color(0xFF25D366),
                                          foregroundColor: Colors.white,
                                          minimumSize: const Size(double.infinity, 45),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      const SizedBox(height: 24),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  Widget buildHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16, top: 8),
      child: Row(
        children: [
          Text(title.toUpperCase(), style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
          const SizedBox(width: 16),
          const Expanded(child: Divider(color: Colors.white10)),
        ],
      ),
    );
  }

  Widget _buildSnapshotBox(String label, double value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.1)),
        ),
        child: Column(
          children: [
            Text(
              '₹${value.toStringAsFixed(0)}',
              style: GoogleFonts.outfit(color: color, fontWeight: FontWeight.bold, fontSize: 13),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: GoogleFonts.outfit(color: Colors.white24, fontSize: 8, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInvoiceItem(Map<String, dynamic> item, String studentName, String admissionNo, Map<String, dynamic>? student, String monthLabel, DateTime dateValue) {
    final status = (item['status'] ?? 'pending').toString().toLowerCase();
    
    Color statusColor;
    IconData statusIcon;
    
    if (status == 'paid') {
      statusColor = Colors.greenAccent;
      statusIcon = Icons.check_circle_rounded;
    } else {
      statusColor = Colors.orangeAccent;
      statusIcon = Icons.pending_rounded;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(statusIcon, size: 14, color: statusColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['fee_type']?.toString().toUpperCase() ?? 'FEE',
                  style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w500),
                ),
                if (item['remarks'] != null)
                  Text(item['remarks'], style: GoogleFonts.outfit(color: Colors.white24, fontSize: 11)),
              ],
            ),
          ),
          Text(
            '₹${item['total_amount']}',
            style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
          ),
          const SizedBox(width: 8),
          if (_canDeleteFeeManagement)
            _buildMiniAction(
              icon: Icons.delete_outline_rounded,
              color: Colors.redAccent.withValues(alpha: 0.7),
              onTap: () => _deleteInvoice(item),
            ),
        ],
      ),
    );
  }

  Widget _buildPaymentItem(Map<String, dynamic> item, String studentName, String admissionNo) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded, size: 14, color: Colors.greenAccent),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PAYMENT (${item['payment_mode']?.toString().toUpperCase()})',
                  style: GoogleFonts.outfit(color: Colors.greenAccent, fontSize: 13, fontWeight: FontWeight.bold),
                ),
                if (item['description'] != null)
                  Text(item['description'], style: GoogleFonts.outfit(color: Colors.white30, fontSize: 11)),
              ],
            ),
          ),
          Text(
            '-₹${item['amount_paid']}',
            style: GoogleFonts.outfit(color: Colors.greenAccent, fontWeight: FontWeight.bold, fontSize: 14),
          ),
        ],
      ),
    );
  }

  Future<void> _sendWhatsAppStatement({
    required String studentName,
    required String admissionNo,
    required String month,
    required List<Map<String, dynamic>> group,
    required double netBalance,
    required Map<String, dynamic>? studentData,
  }) async {
    if (!_canEditFeeManagement) return;
    try {
      setState(() => _isProcessing = true);
      
      final totalPaid = group.where((e) => e['_itemType'] == 'payment').fold(0.0, (p, e) => p + (e['amount_paid'] as num).toDouble());
      final totalBilled = netBalance + totalPaid;
      
      // 1. Generate PDF on the fly
      final settings = await _supabase.from('school_settings').select('school_name').single();
      final schoolName = settings['school_name'] ?? 'Shiksha Niketan School';
      
      final pdfFile = await _pdfService.generateFeeReceipt(
        schoolName: schoolName,
        studentName: studentName,
        admissionNo: admissionNo,
        amount: netBalance,
        month: month,
        receiptNo: 'STM-${DateTime.now().millisecondsSinceEpoch}',
        parentName: studentData?['father_name'], // Fallback if parents relation missing
        className: studentData?['class_name'],
        breakdown: group,
        pdfTitle: 'MONTHLY FEE STATEMENT',
      );

      // 2. Upload to Supabase Storage
      final fileName = "statement_${admissionNo}_${DateTime.now().millisecondsSinceEpoch}.pdf";
      await _supabase.storage.from('fee-receipts').upload(fileName, pdfFile);
      
      // 3. Get Public URL
      final pdfUrl = _supabase.storage.from('fee-receipts').getPublicUrl(fileName);

      // 4. Send via WhatsApp
      final success = await _whatsappService.sendMonthlyStatement(
        studentId: studentData?['id'] ?? '',
        studentName: studentName,
        month: month,
        billed: totalBilled.toStringAsFixed(0),
        paid: totalPaid.toStringAsFixed(0),
        outstanding: netBalance.toStringAsFixed(0),
        pdfUrl: pdfUrl,
      );

      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(success ? 'Statement & PDF sent to WhatsApp' : 'Failed to send WhatsApp statement'),
            backgroundColor: success ? Colors.green : Colors.red,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Future<void> _deleteInvoice(Map<String, dynamic> item) async {
    if (!_canDeleteFeeManagement) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.grey[900],
        title: Text('Delete Invoice', style: GoogleFonts.outfit(color: Colors.white)),
        content: Text('Are you sure you want to delete this invoice?', style: GoogleFonts.outfit(color: Colors.white70)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete', style: TextStyle(color: Colors.redAccent))),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        // current_balance will be automatically updated by DB triggers on fee_payments
        await _supabase.from('fee_invoices').delete().eq('id', item['id']);
        
        // Log the deletion
        await AuditLogRepository().logAction(
          actionType: 'DELETE_INVOICE',
          moduleName: 'FEE_MANAGEMENT',
          recordId: item['id'].toString(),
          reason: 'Manual deletion by user',
          oldValue: item,
        );

        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invoice deleted'), backgroundColor: Colors.green));
      } catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delete failed: $e'), backgroundColor: Colors.red));
      }
    }
  }

  Widget _buildMiniAction({required IconData icon, required Color color, required VoidCallback onTap}) {
    return IconButton(
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(),
      icon: Icon(icon, color: color, size: 18),
      onPressed: onTap,
    );
  }

  Future<void> _exportFees() async {
    try {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Generating comprehensive ledger...')));

      // 1. Fetch Invoices and Payments with fully expanded student relationships
      final invoicesData = await _supabase.from('fee_invoices')
          .select('id, student_id, total_amount, status, month_year, fee_type, remarks, students(full_name, father_name, parents(parent_name), student_academic_records(class_name))');
      final paymentsData = await _supabase.from('fee_payments')
          .select('id, student_id, amount_paid, payment_date, payment_mode, description, students(full_name, father_name, parents(parent_name), student_academic_records(class_name))');
      
      final invoices = List<Map<String, dynamic>>.from(invoicesData);
      final payments = List<Map<String, dynamic>>.from(paymentsData);

      // 2. Combine into a single unified transaction list
      final List<Map<String, dynamic>> combined = [
        ...invoices.map((i) => {...i, '_itemType': 'invoice'}),
        ...payments.map((p) => {...p, '_itemType': 'payment'}),
      ];

      // 3. Sort chronologically (newest first)
      combined.sort((a, b) {
        final dateA = DateTime.tryParse((a['_itemType'] == 'invoice' ? a['month_year'] : a['payment_date'])?.toString() ?? '') ?? DateTime.now();
        final dateB = DateTime.tryParse((b['_itemType'] == 'invoice' ? b['month_year'] : b['payment_date'])?.toString() ?? '') ?? DateTime.now();
        return dateB.compareTo(dateA);
      });

      // 4. Define rich headers
      final headers = ['Date', 'Transaction Type', 'Student Name', 'Class', 'Parent Name', 'Description', 'Amount (₹)', 'Status'];
      
      // 5. Map rows dynamically
      final rows = combined.map((item) {
        final st = item['students'];
        String className = 'N/A';
        String parentName = 'Unknown';
        
        if (st != null) {
          final records = st['student_academic_records'] as List?;
          if (records != null && records.isNotEmpty) {
            className = records.first['class_name']?.toString() ?? 'N/A';
          }
          final parentMap = st['parents'] as Map<String, dynamic>?;
          parentName = parentMap?['parent_name'] ?? st['father_name'] ?? 'Unknown';
        }

        if (item['_itemType'] == 'invoice') {
          return [
            item['month_year'] ?? '',
            'INVOICE',
            st != null ? st['full_name'] : 'Unknown',
            className,
            parentName,
            item['fee_type']?.toString().toUpperCase() ?? 'FEE',
            (item['total_amount'] as num?)?.toDouble() ?? 0.0,
            item['status'] ?? 'pending',
          ];
        } else {
          return [
            item['payment_date'] ?? '',
            'PAYMENT',
            st != null ? st['full_name'] : 'Unknown',
            className,
            parentName,
            'Payment via ${item['payment_mode'] ?? 'Unknown'}',
            -((item['amount_paid'] as num?)?.toDouble() ?? 0.0), // Negative for easy summing
            'completed',
          ];
        }
      }).toList();

      final result = await ExportService().exportToCsv(
        filename: 'Institutional_Billing_Ledger_${DateFormat('yyyyMMdd').format(DateTime.now())}', 
        headers: headers, 
        rows: rows
      );

      if (result != null && mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Report saved to: $result'), backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Export failed: $e'), backgroundColor: Colors.red));
      }
    }
  }
}
