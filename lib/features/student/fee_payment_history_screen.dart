// ignore_for_file: curly_braces_in_flow_control_structures, unused_local_variable, unawaited_futures, unnecessary_import, unused_field

import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/navigation/app_navigation_provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:rxdart/rxdart.dart';
import 'package:path_provider/path_provider.dart';
import 'package:open_filex/open_filex.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import '../../data/services/whatsapp_service.dart';
import '../../data/services/pdf_service.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/stream_resilience.dart';
import '../../data/services/access_control_service.dart';

/// Converts a DB fee_type or raw description string to a human-readable label
String _humanizeFeeType(String type) {
  switch (type.toLowerCase().trim().replaceAll(' ', '_')) {
    case 'monthly_tuition': return 'Tuition Fee';
    case 'admission':       return 'Admission Fee';
    case 'annual':          return 'Annual Fee';
    case 'readmission':     return 'Readmission Fee';
    case 'book':            return 'Book Fee';
    case 'registration':    return 'Registration Fee';
    case 'inventory_material': return 'Inventory Material';
    case 'discount':        return 'Discount';
    case 'legacy_balance':  return 'Legacy Balance';
    default:
      return type.replaceAll('_', ' ').split(' ')
          .map((w) => w.isNotEmpty ? '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}' : w)
          .join(' ');
  }
}

/// Helper to ensure payment descriptions match UI formatting by stripping legacy prefixes
String _cleanPaymentDescription(dynamic rawDesc) {
  if (rawDesc == null) return '';
  String d = rawDesc.toString();
  d = d.replaceAll(RegExp(r'Paid for:\s*', caseSensitive: false), '');
  d = d.replaceAll(RegExp(r'Allocation:\s*', caseSensitive: false), '');
  d = d.replaceAll(RegExp(r'AUTO-ASSIGNED:\s*', caseSensitive: false), '');
  d = d.trim();
  
  // Clean up legacy lowercase entries like "inventory material (Mar)" or "annual (Mar)"
  // Extract the base string before the parenthesis
  final match = RegExp(r'^([^\(]+)(\s*\(.*\))?$').firstMatch(d);
  if (match != null) {
    String base = match.group(1)!.trim();
    String suffix = match.group(2) ?? '';
    
    // Pass the base string through the humanizer
    // This turns "annual" -> "Annual Fee", "inventory material" -> "Inventory Material"
    base = _humanizeFeeType(base);
    d = '$base$suffix';
  }
  
  // Final pass: strip any remaining month suffixes like " (Mar)" or " (Apr)" 
  // from inventory or custom items if they were added historically
  d = d.replaceAll(RegExp(r'\s*\([A-Z][a-z]{2}\)$'), '');
  d = d.replaceAll(RegExp(r'\s+[A-Z]{3}$', caseSensitive: false), '');
  
  return d;
}

class FeePaymentHistoryScreen extends ConsumerStatefulWidget {
  final String studentId;
  final String studentName;
  final bool showAppBar;

  const FeePaymentHistoryScreen({
    super.key, 
    required this.studentId, 
    required this.studentName,
    this.showAppBar = true,
  });

  @override
  ConsumerState<FeePaymentHistoryScreen> createState() => _FeePaymentHistoryScreenState();
}

class _FeePaymentHistoryScreenState extends ConsumerState<FeePaymentHistoryScreen> {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  bool _isLoading = false;
  bool _isSyncing = false;
  final _searchController = TextEditingController();
  
  late Stream<Map<String, dynamic>> _combinedStream;

  bool get _canEditStudents => _access.currentUserCanEdit('Students');
  bool get _canDeleteStudents => _access.currentUserCanDelete('Students');

  @override
  void initState() {
    super.initState();
    _initStream();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_canEditStudents) {
        unawaited(_syncDuesWithPayments());
      }
    });
  }

  void _initStream() {
    _combinedStream = Rx.combineLatest3<List<Map<String, dynamic>>, List<Map<String, dynamic>>, List<Map<String, dynamic>>, Map<String, dynamic>>(
      StreamResilience.resilientStream(
        () => _supabase.from('fee_invoices').stream(primaryKey: ['id']).eq('student_id', widget.studentId),
        debugLabel: 'InvoicesHistory'
      ),
      StreamResilience.resilientStream(
        () => _supabase.from('fee_payments').stream(primaryKey: ['id']).eq('student_id', widget.studentId),
        debugLabel: 'PaymentsHistory'
      ),
      StreamResilience.resilientStream(
        () => _supabase.from('students').stream(primaryKey: ['id']).eq('id', widget.studentId),
        debugLabel: 'StudentHistory'
      ),
      (inv, pay, stu) => {
        'invoices': inv,
        'payments': pay,
        'student': stu.isNotEmpty ? stu.first : null,
      }
    ).asBroadcastStream();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return StreamBuilder<Map<String, dynamic>>(
      stream: _combinedStream,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.redAccent, size: 48),
                  const SizedBox(height: 16),
                  Text('Connection Issue', style: GoogleFonts.outfit(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text(
                    'Failed to sync fee records: ${snapshot.error}. Please check your internet or try refreshing.',
                    textAlign: TextAlign.center,
                    style: GoogleFonts.outfit(color: Colors.white38, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => setState(() {}),
                    child: const Text('Retry Connection'),
                  ),
                ],
              ),
            ),
          );
        }

        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final invoices = snapshot.data!['invoices'] ?? [];
        final payments = snapshot.data!['payments'] ?? [];
        final student = snapshot.data!['student'];
        
        final totalBilled = invoices.fold(0.0, (p, e) => p + (e['total_amount'] as num).toDouble());
        final totalPaid = payments.fold(0.0, (p, e) => p + (e['amount_paid'] as num).toDouble());
        final mathOutstanding = totalBilled - totalPaid;
        final outstanding = mathOutstanding > 0 ? mathOutstanding : 0.0;

        final body = Column(
          children: [
            _buildBalanceHeader(primaryColor, outstanding),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      _buildSnapshotBox('BILLED', totalBilled, Colors.white70),
                      const SizedBox(width: 8),
                      _buildSnapshotBox('PAID', totalPaid, Colors.greenAccent),
                      const SizedBox(width: 8),
                      _buildSnapshotBox(
                        _isSyncing ? 'SYNCING...' : 'DUE', 
                        outstanding, 
                        _isSyncing ? Colors.white38 : (outstanding > 0 ? Colors.orange : Colors.greenAccent)
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _buildFilterBar(),
                  const SizedBox(height: 24),
                  _buildSectionHeader(
                    'BILLS DUE', 
                    Icons.receipt_long_rounded,
                    trailing: _canEditStudents
                        ? GestureDetector(
                            onTap: _showAddChargeDialog,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.orange.withValues(alpha: 0.1),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: Colors.orange.withValues(alpha: 0.2)),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Icons.add_circle_outline_rounded, size: 14, color: Colors.orange),
                                  const SizedBox(width: 4),
                                  Text('ADD CHARGES', style: GoogleFonts.outfit(color: Colors.orange, fontSize: 10, fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                          )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _buildUnpaidInvoicesSection(invoices, student),
                  const SizedBox(height: 32),
                  _buildSectionHeader('PAYMENT HISTORY', Icons.history_rounded),
                  const SizedBox(height: 12),
                  _buildPaymentsSection(payments, student),
                ],
              ),
            ),
          ],
        );

        if (!widget.showAppBar) return body;

        return Column(
          children: [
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
                      widget.studentName, 
                      style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.sync_rounded),
                    tooltip: 'Refresh Balance',
                    onPressed: _canEditStudents ? () => _refreshBalance(primaryColor) : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.campaign_rounded),
                    tooltip: 'Send Due Balance Reminder',
                    onPressed: _canEditStudents ? () => _sendDueReminder(primaryColor) : null,
                  ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        );
      },
    );
  }

  Widget _buildFilterBar() {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (val) => setState(() {}),
        style: GoogleFonts.outfit(color: Colors.white, fontSize: 13),
        decoration: InputDecoration(
          hintText: 'Search charges by month or title...',
          hintStyle: GoogleFonts.outfit(color: Colors.white24, fontSize: 13),
          prefixIcon: const Icon(Icons.search_rounded, color: Colors.white24, size: 18),
          suffixIcon: _searchController.text.isNotEmpty 
            ? IconButton(
                icon: const Icon(Icons.close_rounded, color: Colors.white24, size: 18),
                onPressed: () => setState(() => _searchController.clear()),
              )
            : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _buildBalanceHeader(Color color, double balance) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 32, 24, 32),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFF9C3F16), 
            Color(0xFF7B2D0C), 
            Color(0xFF5A1C0B), 
            Color(0xFF3B0F05), 
            Color(0xFF2A0C03), 
          ],
          stops: [0.0, 0.25, 0.55, 0.8, 1.0],
        ),
        borderRadius: BorderRadius.only(bottomLeft: Radius.circular(32), bottomRight: Radius.circular(32)),
      ),
      child: Stack(
        children: [
          Align(
            alignment: Alignment.center,
            child: Column(
              children: [
                Text('CURRENT PENDING BALANCE', style: GoogleFonts.outfit(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1.5)),
                const SizedBox(height: 8),
                Text('₹${balance.toStringAsFixed(2)}', style: GoogleFonts.outfit(color: Colors.white, fontSize: 38, fontWeight: FontWeight.w900)),
              ],
            ),
          ),
          Positioned(
            left: 0,
            top: 0,
            child: IconButton(
              icon: const Icon(Icons.sync_rounded, color: Colors.white54),
              tooltip: 'Sync & Fix Auto-Allocation',
              onPressed: _canEditStudents ? () => _refreshBalance(color) : null,
            ),
          ),
          Positioned(
            right: 0,
            top: 0,
            child: _canEditStudents
                ? GestureDetector(
                    onTap: _showPaymentDialog,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white24, width: 1.5),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.add_card_rounded, color: Colors.white, size: 18),
                          const SizedBox(width: 10),
                          Text('RECORD PAYMENT', style: GoogleFonts.outfit(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
                        ],
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  Future<void> _refreshBalance(Color primaryColor) async {
    if (!_canEditStudents) return;
    try {
      setState(() => _isLoading = true);
      await _syncDuesWithPayments(); // Retroactively sync unallocated payments
      // The streams will handle UI updates
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Balance & Dues synchronized ✓'), 
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Sync failed: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showPaymentDialog() async {
    if (!_canEditStudents) return;
    final amountController = TextEditingController();
    final modeController = TextEditingController(text: 'Cash');
    final descController = TextEditingController();
    
    setState(() => _isLoading = true);
    final unpaidRes = await _supabase
        .from('fee_invoices')
        .select('id, student_id, month_year, total_amount, due_amount, status, fee_type, remarks')
        .eq('student_id', widget.studentId)
        .or('status.eq.unpaid,status.eq.partial')
        .order('month_year', ascending: true);
    setState(() => _isLoading = false);

    final List<Map<String, dynamic>> unpaidInvoices = List<Map<String, dynamic>>.from(unpaidRes);
    final Map<String, bool> selectedMap = { for (var inv in unpaidInvoices) inv['id'].toString(): false };

    if (!mounted) return;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          String selectedMode = 'Cash'; // Default dropdown value
          
          void updateTotal() {
            double total = 0;
            for (var inv in unpaidInvoices) {
              if (selectedMap[inv['id'].toString()] == true) {
                total += (inv['due_amount'] as num).toDouble();
              }
            }
            amountController.text = total.toStringAsFixed(0);
          }

          return AlertDialog(
            backgroundColor: const Color(0xFF1E110C),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text('New Fee Payment', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('SELECT UNPAID DUES', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 1)),
                    const SizedBox(height: 12),
                    if (unpaidInvoices.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        child: Center(child: Text('No unpaid invoices found.', style: GoogleFonts.outfit(color: Colors.white24))),
                      )
                    else
                      ...unpaidInvoices.map((inv) {
                        final id = inv['id'].toString();
                        final bool isSelected = selectedMap[id] ?? false;
                        final date = DateTime.tryParse(inv['month_year']) ?? DateTime.now();
                        final monthLabel = DateFormat('MMM yyyy').format(date);
                        
                        // Use remarks if available, otherwise format fee_type
                        String feeLabel = inv['fee_type']?.toString().replaceAll('_', ' ').toUpperCase() ?? 'FEE';
                        if (inv['remarks'] != null && (inv['remarks'] as String).isNotEmpty) {
                          feeLabel = (inv['remarks'] as String).toUpperCase();
                        }

                        final String status = inv['status'] ?? 'unpaid';

                        return Theme(
                          data: ThemeData.dark(),
                          child: CheckboxListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text('$feeLabel - $monthLabel', style: GoogleFonts.outfit(fontSize: 13, color: Colors.white)),
                            subtitle: Text('Due: ₹${inv['due_amount']}${status == 'partial' ? ' (PARTIAL)' : ''}', style: GoogleFonts.outfit(fontSize: 11, color: Colors.orangeAccent)),
                            value: isSelected,
                            activeColor: Colors.orangeAccent,
                            onChanged: (val) {
                              setDialogState(() {
                                selectedMap[id] = val ?? false;
                                updateTotal();
                              });
                            },
                          ),
                        );
                      }),
                    
                    const Divider(height: 32, color: Colors.white10),
                    
                    TextField(
                      controller: amountController, 
                      keyboardType: TextInputType.number, 
                      style: GoogleFonts.outfit(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Amount Paid (₹)',
                        labelStyle: const TextStyle(color: Colors.white38),
                        enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white10)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: selectedMode,
                      dropdownColor: const Color(0xFF2A1F1A),
                      style: GoogleFonts.outfit(color: Colors.white),
                      decoration: const InputDecoration(
                        labelText: 'Payment Mode',
                        labelStyle: TextStyle(color: Colors.white38),
                        enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white10)),
                      ),
                      items: ['Cash', 'UPI', 'Bank']
                          .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setDialogState(() {
                            selectedMode = val;
                          });
                          modeController.text = val;
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: descController, 
                      style: GoogleFonts.outfit(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Description (Optional)',
                        labelStyle: const TextStyle(color: Colors.white38),
                        enabledBorder: const UnderlineInputBorder(borderSide: BorderSide(color: Colors.white10)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel', style: TextStyle(color: Colors.white54))),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.orangeAccent,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () {
                  final List<Map<String, dynamic>> selected = unpaidInvoices.where((inv) => selectedMap[inv['id'].toString()] == true).toList();
                  _processPayment(amountController.text, modeController.text, descController.text, selectedInvoices: selected);
                },
                child: const Text('Submit Payment', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          );
        }
      ),
    );
  }

  Future<void> _sendDueReminder(Color primaryColor) async {
    if (!_canEditStudents) return;
    final studentRes = await _supabase
        .from('students')
        .select('current_balance, parents(id, parent_name, phone_number)')
        .eq('id', widget.studentId)
        .single();
    final balance = (studentRes['current_balance'] as num).toDouble();
    
    // Supabase join can return a single object or a list of 1 object
    final rawParent = studentRes['parents'];
    final Map<String, dynamic>? parent = (rawParent is List && rawParent.isNotEmpty) 
        ? rawParent.first 
        : (rawParent is Map<String, dynamic> ? rawParent : null);

    if (balance <= 0) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No outstanding balance for this student.')),
        );
      }
      return;
    }

    final monthLabel = DateFormat('MMMM yyyy').format(DateTime.now());

    try {
      setState(() => _isLoading = true);
      
      // 1. Fetch academic info for PDF
      final studentInfo = await _supabase
          .from('students')
          .select('id, full_name, admission_no, student_academic_records(class_name)')
          .eq('id', widget.studentId)
          .single();
      final String className = (studentInfo['student_academic_records'] as List?)?.first?['class_name'] ?? 'General';
      
      // 2. Fetch unpaid invoices for breakdown
      final unpaidInvoices = await _supabase.from('fee_invoices')
          .select('id, total_amount, due_amount, status, month_year, remarks, fee_type, created_at')
          .eq('student_id', widget.studentId)
          .neq('status', 'paid')
          .order('month_year', ascending: true)
          .order('created_at', ascending: true);

      // 3. Fetch recent payments to include in calculation
      final recentPayments = await _supabase.from('fee_payments')
          .select('id, amount_paid, payment_mode, description, payment_date')
          .eq('student_id', widget.studentId)
          .gte('payment_date', DateTime.now().subtract(const Duration(days: 30)).toIso8601String());

      // 4. Combine into breakdown
      final breakdownList = <Map<String, dynamic>>[];
      breakdownList.addAll(List<Map<String, dynamic>>.from(unpaidInvoices));
      
      for (var p in recentPayments) {
        breakdownList.add({
          '_itemType': 'payment',
          'amount_paid': p['amount_paid'],
          'payment_mode': p['payment_mode'],
          'description': p['description'],
          'payment_date': p['payment_date'],
        });
      }

      // 5. Generate PDF Statement
      final pdfFile = await PdfService().generateFeeReceipt(
        schoolName: AppConstants.schoolName,
        studentName: studentInfo['full_name'] ?? widget.studentName,
        admissionNo: studentInfo['admission_no']?.toString() ?? 'N/A',
        amount: balance,
        month: 'Outstandings as of ${DateFormat('dd MMM yyyy').format(DateTime.now())}',
        receiptNo: 'STM-${widget.studentId.substring(0, 6).toUpperCase()}',
        parentName: parent?['parent_name'],
        className: className,
        particulars: 'Consolidated Fee Outstanding',
        breakdown: breakdownList,
        pdfTitle: 'STUDENT FEE DUE RECEIPT',
      );

      // 4. Upload PDF with timestamp to avoid caching
      final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final String fileName = 'statement_${widget.studentId}_$timestamp.pdf';
      final String storagePath = 'reminders/$fileName';
      await _supabase.storage.from('fee-receipts').upload(
        storagePath, 
        pdfFile,
        fileOptions: const FileOptions(upsert: true),
      );
      final String pdfUrl = _supabase.storage.from('fee-receipts').getPublicUrl(storagePath);

      // 5. Send via WhatsApp
      final ws = WhatsAppService();
      final success = await ws.sendFeeDueReminder(
        studentId: widget.studentId,
        dueAmount: '₹${balance.toStringAsFixed(0)}',
        monthLabel: monthLabel,
        toPhone: parent?['phone_number'],
        pdfUrl: pdfUrl,
        headerText: 'FEE REMINDER',
      );

      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('WhatsApp reminder with PDF sent ✓'), backgroundColor: Colors.green));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('WhatsApp reminder failed. Please ensure the server is updated (deploy) and matching phone is in DB.'),
              backgroundColor: Colors.red,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('WhatsApp error: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showAddChargeDialog() {
    if (!_canEditStudents) return;
    final amountController = TextEditingController();
    final descController = TextEditingController();
    DateTime selectedDate = DateTime.now();

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('Add Custom Charge', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_month_rounded, color: Colors.orange),
                title: Text(DateFormat('MMMM yyyy').format(selectedDate), style: GoogleFonts.outfit()),
                subtitle: const Text('Select Billing Month', style: TextStyle(fontSize: 10)),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: selectedDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime(2100),
                  );
                  if (picked != null) {
                    setDialogState(() => selectedDate = DateTime(picked.year, picked.month, 1));
                  }
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: descController,
                decoration: InputDecoration(
                  labelText: 'Charge Description',
                  hintText: 'e.g. Picnic Fee, Uniform, etc.',
                  prefixIcon: const Icon(Icons.description_outlined),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: amountController,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Amount (₹)',
                  prefixIcon: const Icon(Icons.currency_rupee_rounded),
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
                final description = descController.text.trim();
                if (amount <= 0 || description.isEmpty) return;

                final messenger = ScaffoldMessenger.of(context);
                Navigator.pop(context);
                setState(() => _isLoading = true);

                try {
                  final monthStr = DateFormat('yyyy-MM-01').format(selectedDate);
                  await _supabase.from('fee_invoices').insert({
                    'student_id': widget.studentId,
                    'month_year': monthStr,
                    'total_amount': amount,
                    'due_amount': amount,
                    'status': 'unpaid',
                    'fee_type': 'custom',
                    'remarks': description,
                  });

                  // Reconcile dues immediately
                  await _syncDuesWithPayments();

                  final studentData = await _supabase
                      .from('students')
                      .select('id, full_name, admission_no, current_balance, parents(id, parent_name, phone_number), student_academic_records(class_name)')
                      .eq('id', widget.studentId)
                      .single();
                  final double newBal = (studentData['current_balance'] as num).toDouble(); 
                  final String className = (studentData['student_academic_records'] as List?)?.first?['class_name'] ?? 'N/A';
                  final Map<String, dynamic>? parent = (studentData['parents'] is List && (studentData['parents'] as List).isNotEmpty)
                      ? (studentData['parents'] as List).first
                      : (studentData['parents'] is Map<String, dynamic> ? studentData['parents'] : null);

                  final double previousDues = newBal - amount;
                  final List<Map<String, dynamic>> breakdown = [];
                  if (previousDues > 0.01) {
                    breakdown.add({
                      'fee_type': 'previous_dues',
                      'remarks': 'Dues from Previous Months',
                      'total_amount': previousDues,
                      'due_amount': previousDues,
                      'month_year': monthStr,
                    });
                  }
                  breakdown.add({
                    'fee_type': 'custom',
                    'remarks': description,
                    'total_amount': amount,
                    'due_amount': amount,
                    'month_year': monthStr,
                  });

                  // Generate "STUDENT FEE DUE RECEIPT" for this specific charge
                  final pdfFile = await PdfService().generateFeeReceipt(
                    schoolName: AppConstants.schoolName,
                    studentName: studentData['full_name'] ?? widget.studentName,
                    admissionNo: studentData['admission_no']?.toString() ?? 'N/A',
                    amount: newBal, // Current outstanding balance
                    month: DateFormat('MMMM yyyy').format(selectedDate),
                    receiptNo: 'INV-${DateFormat('yyyyMMdd').format(DateTime.now())}${widget.studentId.substring(0, 4).toUpperCase()}',
                    parentName: parent?['parent_name'],
                    className: className,
                    particulars: description,
                    pdfTitle: 'STUDENT FEE DUE RECEIPT',
                    breakdown: breakdown,
                  );

                  // Upload PDF to storage
                  final String fileName = 'charge_${widget.studentId}_${DateTime.now().millisecondsSinceEpoch}.pdf';
                  final String storagePath = 'reminders/$fileName';
                  await _supabase.storage.from('fee-receipts').upload(
                    storagePath, 
                    pdfFile,
                    fileOptions: const FileOptions(upsert: true),
                  );
                  final String pdfUrl = _supabase.storage.from('fee-receipts').getPublicUrl(storagePath);
                  
                  bool waSuccess = false;
                  try {
                    final ws = WhatsAppService();
                    waSuccess = await ws.sendNewChargeAlert(
                      studentId: widget.studentId,
                      purpose: description,
                      month: DateFormat('MMMM yyyy').format(selectedDate),
                      amount: '₹${amount.toStringAsFixed(0)}',
                      balance: '₹${newBal.toStringAsFixed(0)}',
                      pdfUrl: pdfUrl,
                    );
                  } catch (e) {
                    debugPrint('WhatsApp Charge Alert failed: $e');
                  }

                  if (mounted) {
                    messenger.showSnackBar(SnackBar(
                      content: Text(waSuccess ? 'Charge added & WhatsApp alert sent ✓' : 'Charge added, but WhatsApp alert failed.'), 
                      backgroundColor: waSuccess ? Colors.green : Colors.orange,
                    ));
                  }
                } catch (e) {
                  if (mounted) messenger.showSnackBar(SnackBar(content: Text('Failed to add charge: $e'), backgroundColor: Colors.red));
                } finally {
                  if (mounted) setState(() => _isLoading = false);
                }
              },
              child: const Text('Add Charge'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon, {Widget? trailing}) {
    return Row(
      children: [
        Icon(icon, size: 16, color: Colors.white24),
        const SizedBox(width: 8),
        Text(title, style: GoogleFonts.outfit(color: Colors.white24, fontSize: 11, fontWeight: FontWeight.bold, letterSpacing: 1.2)),
        const Spacer(),
        if (trailing != null) trailing,
      ],
    );
  }

  Widget _buildSnapshotBox(String label, double amount, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
        ),
        child: Column(
          children: [
            Text(
              '₹${amount.toStringAsFixed(0)}', 
              style: GoogleFonts.outfit(color: color, fontSize: 16, fontWeight: FontWeight.w900),
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              label, 
              style: GoogleFonts.outfit(color: Colors.white24, fontSize: 8, fontWeight: FontWeight.bold, letterSpacing: 0.5),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnpaidInvoicesSection(List<Map<String, dynamic>> allInvoices, Map<String, dynamic>? student) {
    if (allInvoices.isEmpty) return const SizedBox();
    
    final query = _searchController.text.toLowerCase();
    final unpaidInvoices = allInvoices.where((inv) => inv['status'] == 'unpaid' || inv['status'] == 'partial').toList();

    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (var inv in unpaidInvoices) {
      final monthKey = inv['month_year'] ?? 'Unknown';
      
      bool matches = true;
      if (query.isNotEmpty) {
        final monthName = DateFormat('MMMM yyyy').format(DateTime.parse(inv['month_year'])).toLowerCase();
        final remarks = (inv['remarks'] as String? ?? '').toLowerCase();
        final type = (inv['fee_type'] as String? ?? '').toLowerCase();
        matches = monthName.contains(query) || remarks.contains(query) || type.contains(query);
      }

      if (matches) {
        grouped.putIfAbsent(monthKey, () => []).add(inv);
      }
    }

    if (grouped.isEmpty) {
      return Center(child: Text(query.isEmpty ? 'No pending bills.' : 'No matching results.', style: GoogleFonts.outfit(color: Colors.white12, fontSize: 12)));
    }

    final sortedMonths = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return Column(
      children: sortedMonths.map((monthKey) {
        final monthInvoices = grouped[monthKey]!;
        final monthDate = DateTime.tryParse(monthKey) ?? DateTime.now();
        final monthLabel = DateFormat('MMMM yyyy').format(monthDate);
        final double monthTotal = monthInvoices.fold(0.0, (prev, element) => prev + (element['due_amount'] as num).toDouble());

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF160D0B),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              initiallyExpanded: true,
              iconColor: Colors.white38,
              collapsedIconColor: Colors.white38,
              tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              title: _buildPremiumHeader(
                studentName: student?['full_name'] ?? widget.studentName,
                admissionNo: student?['admission_no']?.toString() ?? 'N/A',
                label: monthLabel,
                amount: monthTotal,
                amountLabel: 'NET AMOUNT DUE',
                statusColor: Colors.redAccent,
                onPdf: () {
                  if (monthInvoices.isNotEmpty) {
                    _generateConsolidatedInvoicePdf(monthInvoices, student);
                  }
                },
                onWhatsApp: _canEditStudents ? () {
                  if (monthInvoices.isNotEmpty) {
                    _sendConsolidatedWhatsApp(monthInvoices, student);
                  }
                } : null,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Divider(color: Colors.white10),
                      ...(() {
                        final academic = <Map<String, dynamic>>[];
                        final store = <Map<String, dynamic>>[];
                        final misc = <Map<String, dynamic>>[];

                        for (var inv in monthInvoices) {
                          final type = inv['fee_type']?.toString().toLowerCase() ?? '';
                          if (type.contains('tuition') || type.contains('admission') || type.contains('annual') || type.contains('registration') || type.contains('exam')) {
                            academic.add(inv);
                          } else if (type.contains('book') || type.contains('uniform') || type.contains('socks') || type.contains('belt') || type.contains('tie') || type.contains('bag') || type.contains('shoe') || type.contains('material')) {
                            store.add(inv);
                          } else {
                            misc.add(inv);
                          }
                        }

                        List<Widget> rows = [];
                        void addCategory(String title, List<Map<String, dynamic>> items, IconData icon, Color color) {
                          if (items.isEmpty) return;
                          final sectionTotal = items.fold(0.0, (sum, item) => sum + (item['due_amount'] as num).toDouble());
                          
                          rows.add(Padding(
                            padding: const EdgeInsets.only(top: 12, bottom: 8),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(icon, size: 12, color: color.withValues(alpha: 0.5)),
                                    const SizedBox(width: 8),
                                    Text(title.toUpperCase(), style: GoogleFonts.outfit(color: color.withValues(alpha: 0.5), fontSize: 9, fontWeight: FontWeight.bold, letterSpacing: 1)),
                                  ],
                                ),
                                Text(
                                  '₹${sectionTotal.toStringAsFixed(0)}',
                                  style: GoogleFonts.outfit(color: color.withValues(alpha: 0.8), fontSize: 10, fontWeight: FontWeight.w900),
                                ),
                              ],
                            ),
                          ));
                          rows.addAll(items.map((inv) => _InvoiceCard(
                            invoice: inv,
                            onDelete: _canDeleteStudents ? () => _handleDeleteInvoice(inv) : null,
                            onPdf: () => _generateInvoicePdf(inv, student),
                            onWhatsApp: _canEditStudents ? () => _sendInvoiceWhatsApp(inv, student) : null,
                          )));
                        }

                        addCategory('Academic Fees', academic, Icons.school_rounded, Colors.blueAccent);
                        addCategory('Student Accessories & Essentials', store, Icons.shopping_bag_rounded, Colors.greenAccent);
                        addCategory('Other Charges', misc, Icons.more_horiz_rounded, Colors.orangeAccent);

                        return rows;
                      })(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPaymentsSection(List<Map<String, dynamic>> allPayments, Map<String, dynamic>? student) {
    if (allPayments.isEmpty) return Center(child: Text('No payments recorded.', style: GoogleFonts.outfit(color: Colors.white12, fontSize: 12)));
    
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (var p in allPayments) {
      final date = DateTime.parse(p['payment_date']);
      final monthKey = DateFormat('yyyy-MM-01').format(date);
      grouped.putIfAbsent(monthKey, () => []).add(p);
    }

    final sortedMonths = grouped.keys.toList()..sort((a, b) => b.compareTo(a));

    return Column(
      children: sortedMonths.map((monthKey) {
        final monthPayments = grouped[monthKey]!;
        final monthDate = DateTime.tryParse(monthKey) ?? DateTime.now();
        final monthLabel = DateFormat('MMMM yyyy').format(monthDate);
        final double monthTotal = monthPayments.fold(0.0, (prev, element) => prev + (element['amount_paid'] as num).toDouble());

        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: const Color(0xFF160D0B),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              iconColor: Colors.white38,
              collapsedIconColor: Colors.white38,
              tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              title: _buildPremiumHeader(
                studentName: student?['full_name'] ?? widget.studentName,
                admissionNo: student?['admission_no']?.toString() ?? 'N/A',
                label: monthLabel,
                amount: monthTotal,
                amountLabel: 'TOTAL PAID',
                statusColor: Colors.greenAccent,
                onPdf: () {
                  if (monthPayments.isNotEmpty) {
                    final consolidatedPayment = _createConsolidatedPayment(monthPayments, monthLabel);
                    _downloadReceipt(consolidatedPayment);
                  }
                },
                onWhatsApp: _canEditStudents ? () {
                   if (monthPayments.isNotEmpty) {
                    final consolidatedPayment = _createConsolidatedPayment(monthPayments, monthLabel);
                    _reShareReceipt(consolidatedPayment);
                  }
                } : null,
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Column(
                    children: [
                      const Divider(color: Colors.white10),
                      ...monthPayments.map((p) => _PaymentCard(
                        payment: p, 
                        studentName: widget.studentName,
                        onDelete: _canDeleteStudents ? () => _deletePayment(p) : null,
                        onPdf: () => _downloadReceipt(p),
                        onWhatsApp: _canEditStudents ? () => _reShareReceipt(p) : null,
                      )),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPremiumHeader({
    required String studentName,
    required String admissionNo,
    required String label,
    required double amount,
    required String amountLabel,
    required Color statusColor,
    required VoidCallback onPdf,
    VoidCallback? onWhatsApp,
  }) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.05),
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
          ),
          child: Center(
            child: Text(
              studentName.substring(0, 1).toUpperCase(),
              style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                studentName,
                style: GoogleFonts.outfit(color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 2),
              Text(
                '#$admissionNo | $label',
                style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10),
              ),
            ],
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '₹${amount.toStringAsFixed(0)}',
                  style: GoogleFonts.outfit(color: statusColor, fontSize: 16, fontWeight: FontWeight.w900),
                ),
                Text(amountLabel, style: GoogleFonts.outfit(color: amountLabel == 'NET AMOUNT DUE' ? Colors.redAccent : Colors.white38, fontSize: 7, fontWeight: FontWeight.bold)),
              ],
            ),
            const SizedBox(width: 12),
            _buildHeaderAction(Icons.picture_as_pdf_rounded, Colors.blueAccent.withValues(alpha: 0.8), onPdf),
            if (onWhatsApp != null) ...[
              const SizedBox(width: 6),
              _buildHeaderAction(Icons.send_rounded, Colors.greenAccent.withValues(alpha: 0.8), onWhatsApp),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildHeaderAction(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, size: 20, color: color),
      ),
    );
  }


  Future<void> _processPayment(String amountStr, String mode, String desc, {List<Map<String, dynamic>>? selectedInvoices}) async {
    if (!_canEditStudents) return;
    final amountPaid = double.tryParse(amountStr) ?? 0;
    if (amountPaid <= 0) return;

    setState(() => _isLoading = true);
    if (Navigator.canPop(context)) Navigator.pop(context);

    try {
      final currentUserId = _supabase.auth.currentUser?.id;
      final adminProfile = currentUserId != null 
          ? await _supabase.from('profiles').select('full_name').eq('id', currentUserId).maybeSingle()
          : null;
      final String collectedBy = adminProfile?['full_name'] ?? 'Admin';

      final student = await _supabase.from('students').select('*, parents(*)').eq('id', widget.studentId).single();
      final academic = await _supabase.from('student_academic_records').select('class_name').eq('student_id', widget.studentId).maybeSingle();
      
      final invoicesRes = await _supabase.from('fee_invoices')
          .select('id, due_amount, total_amount, fee_type, remarks, month_year')
          .eq('student_id', widget.studentId)
          .neq('status', 'paid')
          .order('month_year', ascending: true)
          .order('created_at', ascending: true);
      
      double trueOutstanding = 0;
      List<Map<String, dynamic>> autoCoveredInvoices = [];
      double tempTrackingAmount = amountPaid;

      for (var row in invoicesRes) {
         final due = (row['due_amount'] as num).toDouble();
         trueOutstanding += due;
         
         // If we don't have explicit selections, infer what this payment covers based on age
         if ((selectedInvoices == null || selectedInvoices.isEmpty) && tempTrackingAmount > 0.01) {
           autoCoveredInvoices.add(row);
           tempTrackingAmount -= due;
         }
      }

      final String className = academic?['class_name'] ?? 'General';
      final String admissionNo = student['admission_no'] ?? 'N/A';
      final double previousBalance = trueOutstanding; // Recalculated dynamically for guaranteed accuracy
      final double remainingBalance = previousBalance - amountPaid;
      final parent = student['parents'];
      
      // Generate description and detailed breakdown for PDF
      String finalDesc = desc.trim();
      final targetInvoices = (selectedInvoices != null && selectedInvoices.isNotEmpty) 
          ? selectedInvoices 
          : autoCoveredInvoices;

      final List<Map<String, dynamic>> pdfBreakdown = [];
      if (targetInvoices.isNotEmpty) {
        final List<String> parts = [];
        double tempTrackingForParts = amountPaid;
        
        for (var inv in targetInvoices) {
          final double due = (inv['due_amount'] as num).toDouble();
          final rawRemarks = (inv['remarks'] as String? ?? '').trim();
          final type = (inv['fee_type'] ?? 'fee').toString();
          
          final cleanRemarks = rawRemarks
              .replaceAll(RegExp(r'AUTO-ASSIGNED:\s*', caseSensitive: false), '')
              .trim();
          final humanType = _humanizeFeeType(type);
          final label = cleanRemarks.isNotEmpty ? cleanRemarks : humanType;
          
          String monthSuffix = '';
          if (inv['month_year'] != null) {
            try {
              final mDate = DateTime.parse(inv['month_year']);
              monthSuffix = ' (${DateFormat('MMM').format(mDate)})';
            } catch (_) {}
          }

          String part = (cleanRemarks.isNotEmpty &&
                  cleanRemarks.toUpperCase() != humanType.toUpperCase())
              ? (humanType == 'Inventory Material' ? label : '$label ($humanType)')
              : label;
              
          if (!part.contains('(') && type != 'inventory_material') {
             part = '$part$monthSuffix';
          }

          // Calculate how much of THIS specific invoice we are covering
          final double coveredForThis = (tempTrackingForParts >= due) ? due : tempTrackingForParts;
          
          if (coveredForThis > 0.01) {
            tempTrackingForParts -= coveredForThis;
            parts.add('$part ::: ${coveredForThis.toStringAsFixed(2)}');
            
            // Add to PDF breakdown with only the amount covered in THIS payment
            final Map<String, dynamic> invClone = Map<String, dynamic>.from(inv);
            invClone['total_amount'] = coveredForThis; 
            pdfBreakdown.add(invClone);
          }
        }
        final String itemsText = parts.join(' | ');
        finalDesc = finalDesc.isEmpty ? itemsText : '$itemsText | $finalDesc';
      }

      final List countRes = await _supabase.from('fee_payments')
          .select('id')
          .eq('student_id', widget.studentId);
      final int seq = countRes.length + 1;
      final String receiptNo = 'SN2026-$admissionNo-$seq';

      final discountData = await _supabase.from('fee_invoices')
          .select('total_amount')
          .eq('student_id', widget.studentId)
          .eq('fee_type', 'discount')
          .gte('created_at', DateTime.now().subtract(const Duration(days: 1)).toIso8601String());
      
      double totalDiscount = 0;
      for (var d in discountData) {
        totalDiscount += (d['total_amount'] as num).toDouble().abs();
      }

      final payment = await _supabase.from('fee_payments').insert({
        'student_id': widget.studentId,
        'payment_date': DateTime.now().toIso8601String(),
        'payment_mode': mode,
        'receipt_no': receiptNo,
        'amount_paid': amountPaid,
        'previous_balance': previousBalance,
        'remaining_balance': remainingBalance,
        'description': finalDesc.isEmpty ? 'Fee Payment' : finalDesc,
        'collected_by_name': collectedBy,
        'whatsapp_status': 'pending',
        'discount_amount': totalDiscount,
      }).select('id').single();

      // Ensure all invoices for this student are correctly reconciled
      await _syncDuesWithPayments();

      final bool isConsolidated = mode.toLowerCase() == 'multiple';

      double finalAmountPaid = amountPaid;
      double finalPreviousDues = previousBalance;
      double finalDiscount = totalDiscount;
      List<Map<String, dynamic>>? finalBreakdown = pdfBreakdown;

      if (isConsolidated) {
        // Fetch ALL for real-time life-time sync
        final allInvoicesRes = await _supabase
            .from('fee_invoices')
            .select('id, total_amount, due_amount, status, month_year, remarks, fee_type, created_at')
            .eq('student_id', widget.studentId);
        final List<Map<String, dynamic>> allInvoices = List<Map<String, dynamic>>.from(allInvoicesRes);
        final allPaymentsRes = await _supabase.from('fee_payments').select('amount_paid').eq('student_id', widget.studentId);
        
        finalAmountPaid = (allPaymentsRes as List).fold(0.0, (sum, pay) => sum + (pay['amount_paid'] as num).toDouble());
        finalPreviousDues = allInvoices.fold(0.0, (sum, inv) => sum + (inv['total_amount'] as num).toDouble());
        finalDiscount = allInvoices
            .where((inv) => (inv['fee_type']?.toString().toLowerCase() == 'discount') || (inv['total_amount'] as num) < 0)
            .fold(0.0, (sum, inv) => sum + (inv['total_amount'] as num).toDouble().abs());
        finalBreakdown = allInvoices;
      }

      final pdfFile = await PdfService().generateFeeAcknowledgment(
        schoolName: AppConstants.schoolName,
        studentName: widget.studentName,
        className: className,
        parentName: parent['parent_name'],
        admissionNo: admissionNo,
        receiptNo: receiptNo,
        paymentDate: DateFormat('dd-MM-yyyy HH:mm').format(DateTime.now()),
        paymentMode: mode,
        amountPaid: finalAmountPaid,
        previousDues: finalPreviousDues, 
        totalPayable: finalPreviousDues, 
        collectedBy: collectedBy,
        description: finalDesc,
        discount: finalDiscount,
        breakdown: finalBreakdown, 
      );


      final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final String fileName = 'receipt_${payment['id']}_$timestamp.pdf';
      final String storagePath = 'payments/$fileName';
      await _supabase.storage.from('fee-receipts').upload(storagePath, pdfFile);
      final String pdfUrl = _supabase.storage.from('fee-receipts').getPublicUrl(storagePath);

      await _supabase.from('fee_payments').update({'pdf_url': pdfUrl}).eq('id', payment['id']);

      try {
        // Fetch fresh student balance after sync for accurate WhatsApp message
        final freshStudent = await _supabase.from('students').select('current_balance').eq('id', widget.studentId).single();
        final double finalRemainingBalance = (freshStudent['current_balance'] as num).toDouble();

        final ws = WhatsAppService();
        final String waAmountText = '₹${amountPaid.toStringAsFixed(0)}';

        await ws.sendFeeReceipt(
          studentId: widget.studentId,
          amountPaid: waAmountText,
          remainingBalance: '₹${finalRemainingBalance.toStringAsFixed(0)}',
          pdfUrl: pdfUrl,
        );
      } catch (e) {
        debugPrint('WhatsApp Receipt Error: $e');
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment Recorded & WhatsApp Receipt Sent ✓'), 
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
      }
      
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Payment Failed: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<String> _getSequentialInvoiceNumber(String invoiceId, String admissionNo) async {
    try {
      // Fetch all invoices for this student to determine the sequence
      final invoices = await _supabase.from('fee_invoices')
          .select('id')
          .eq('student_id', widget.studentId)
          .order('month_year', ascending: true)
          .order('created_at', ascending: true);
      
      final index = invoices.indexWhere((inv) => inv['id'] == invoiceId);
      final sequence = (index != -1 ? index + 1 : invoices.length).toString().padLeft(5, '0');
      return 'INV-$admissionNo$sequence';
    } catch (e) {
      // Fallback to substring of ID if sequence calculation fails
      return 'INV-${invoiceId.substring(0, 6).toUpperCase()}';
    }
  }

  Future<void> _handleDeleteInvoice(Map<String, dynamic> inv) async {
    if (!_canDeleteStudents) return;
    final bool confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Charge?'),
        content: Text('Are you sure you want to delete this charge of ₹${inv['due_amount']}? This will adjust the student balance.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete', style: TextStyle(color: Colors.red))),
        ],
      ),
    ) ?? false;

    if (!confirm) return;

    try {
      setState(() => _isLoading = true);
      final amount = (inv['due_amount'] as num).toDouble();
      await _supabase.from('fee_invoices').delete().eq('id', inv['id']);

      // Retroactively reconcile the balance to ensure consistency
      await _syncDuesWithPayments();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Charge deleted & balance adjusted ✓'), 
            backgroundColor: Colors.green,
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to delete: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }


  Future<void> _syncDuesWithPayments() async {
    if (!_canEditStudents) return;
    if (_isSyncing) return;
    
    try {
      if (mounted) setState(() => _isSyncing = true);
      
      final String studentId = widget.studentId;
      final invoices = await _supabase.from('fee_invoices')
          .select('id, total_amount, due_amount, status, month_year, remarks, fee_type, created_at')
          .eq('student_id', studentId)
          .order('month_year', ascending: true)
          .order('created_at', ascending: true);
      final payments = await _supabase.from('fee_payments')
          .select('id, amount_paid, payment_mode, description, payment_date')
          .eq('student_id', studentId);
      
      final totalPaid = payments.fold(0.0, (p, e) => p + (e['amount_paid'] as num).toDouble());
      double remainingPayment = totalPaid;
      
      // Separate negative invoices (discounts) to apply them first
      final List<Map<String, dynamic>> discounts = invoices.where((i) => (i['total_amount'] as num) < 0).toList();
      final List<Map<String, dynamic>> charges = invoices.where((i) => (i['total_amount'] as num) >= 0).toList();
      
      final List<Map<String, dynamic>> sortedInvoices = [...discounts, ...charges];
      final List<Future> updates = [];

      for (var inv in sortedInvoices) {
        final double totalAmt = (inv['total_amount'] as num).toDouble();
        double newDue = totalAmt;
        String newStatus = 'unpaid';

        if (totalAmt < 0) {
          // Discounts are always "paid" and add to remaining balance
          newDue = 0;
          newStatus = 'paid';
          remainingPayment -= totalAmt; // Adding discount value to pot
        } else if (remainingPayment >= totalAmt) {
          newDue = 0;
          newStatus = 'paid';
          remainingPayment -= totalAmt;
        } else if (remainingPayment > 0) {
          newDue = totalAmt - remainingPayment;
          newStatus = 'partial';
          remainingPayment = 0;
        } else {
          newDue = totalAmt;
          newStatus = 'unpaid';
        }

        // Only update if changed
        if ((inv['due_amount'] as num).toDouble() != newDue || inv['status'] != newStatus) {
           updates.add(
             _supabase.from('fee_invoices').update({
               'due_amount': newDue, 
               'status': newStatus
             }).eq('id', inv['id']).then((_) => null).catchError((e) {
               debugPrint('Failed to sync invoice ${inv['id']}: $e');
             })
           );
        }
      }

      if (updates.isNotEmpty) {
        await Future.wait(updates);
      }

      // FINAL STEP: Ensure students.current_balance matches calculated net balance
      final double billedTotal = invoices.fold(0.0, (p, e) => p + (e['total_amount'] as num).toDouble());
      final double finalOutstanding = (billedTotal - totalPaid) > 0 ? (billedTotal - totalPaid) : 0.0;

      await _supabase.from('students').update({'current_balance': finalOutstanding}).eq('id', studentId);
      
      // FINAL VERIFICATION: Log if itemized dues don't match mathematical outstanding
      final double itemizedDueSum = sortedInvoices.fold(0.0, (p, e) => p + (e['due_amount'] as num).toDouble());
      final double totalBilled = invoices.fold(0.0, (p, e) => p + (e['total_amount'] as num).toDouble());
      final double mathOutstanding = (totalBilled - totalPaid) > 0 ? (totalBilled - totalPaid) : 0.0;
      
      if ((itemizedDueSum - mathOutstanding).abs() > 0.1) {
        debugPrint('CRITICAL SYNC MISMATCH: Itemized=$itemizedDueSum, Math=$mathOutstanding');
        // If they don't match, the categories will look wrong. 
        // This means some update failed or was skipped.
      }
      
      debugPrint('Sync Complete. Final Outstanding: $finalOutstanding');
    } catch (e) {
      debugPrint('Retroactive Sync Error: $e');
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _handlePdfDownload(File tempFile, String fileName) async {
    try {
      if (kIsWeb) {
        await Share.shareXFiles([XFile(tempFile.path)], text: fileName);
        return;
      }

      // Append timestamp to avoid PathExistsException if file is open or locked
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final uniqueFileName = fileName.endsWith('.pdf') 
          ? '${fileName.substring(0, fileName.length - 4)}_$timestamp.pdf'
          : '${fileName}_$timestamp.pdf';

      String? downloadPath;
      if (!kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux)) {
        final directory = await getDownloadsDirectory();
        if (directory != null) {
          downloadPath = p.join(directory.path, uniqueFileName);
        }
      } else {
        // Mobile (Android / iOS)
        final directory = await getApplicationDocumentsDirectory();
        downloadPath = p.join(directory.path, uniqueFileName);
      }

      if (downloadPath != null) {
        final savedFile = await tempFile.copy(downloadPath);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Downloaded to: ${p.basename(savedFile.path)} ✓'),
              backgroundColor: Colors.green,
              duration: const Duration(seconds: 3),
              action: SnackBarAction(
                label: 'OPEN',
                textColor: Colors.white,
                onPressed: () => OpenFilex.open(savedFile.path),
              ),
            ),
          );
        }
        
        // Auto-open after download
        await OpenFilex.open(savedFile.path);

        // Ensure the SnackBar vanishes automatically after 3 seconds even if the app loses focus
        if (mounted) {
          Future.delayed(const Duration(seconds: 3), () {
            if (mounted) ScaffoldMessenger.of(context).hideCurrentSnackBar();
          });
        }
      } else {
        await Share.shareXFiles([XFile(tempFile.path)], text: fileName);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error saving file: $e'), 
          backgroundColor: Colors.red,
          duration: const Duration(seconds: 3),
        ));
      }
      await Share.shareXFiles([XFile(tempFile.path)], text: fileName);
    }
  }

  Future<void> _generateConsolidatedInvoicePdf(List<Map<String, dynamic>> invoices, Map<String, dynamic>? student) async {
    try {
      setState(() => _isLoading = true);
      final academic = await _supabase.from('student_academic_records').select('class_name').eq('student_id', widget.studentId).maybeSingle();
      final String className = academic?['class_name'] ?? 'General';
      
      final String admissionNo = student?['admission_no']?.toString() ?? 'N/A';
    final double totalAmount = invoices.fold(0.0, (sum, inv) => sum + (inv['total_amount'] as num).toDouble());
    final String monthLabel = DateFormat('MMMM yyyy').format(DateTime.parse(invoices.first['month_year']));
    
    // Fetch parent data if missing or needed for reliable display
    final studentData = await _supabase.from('students').select('*, parents(*)').eq('id', widget.studentId).single();
    final Map<String, dynamic>? parent = (studentData['parents'] is List && studentData['parents'].isNotEmpty) 
        ? studentData['parents'].first 
        : (studentData['parents'] is Map<String, dynamic> ? studentData['parents'] : null);

    // Use the first invoice's ID for sequence calculation
    final String receiptNo = await _getSequentialInvoiceNumber(invoices.first['id'], admissionNo);
    
    final pdfFile = await PdfService().generateFeeReceipt(
      schoolName: AppConstants.schoolName,
      studentName: student?['full_name'] ?? widget.studentName,
      admissionNo: admissionNo,
      amount: totalAmount,
      month: monthLabel,
      receiptNo: receiptNo,
      parentName: parent?['parent_name'] ?? 'N/A',
      className: className,
        particulars: 'Consolidated Fees - $monthLabel',
        breakdown: invoices,
        pdfTitle: 'STUDENT FEE DUE RECEIPT',
      );

      await _handlePdfDownload(pdfFile, 'Fee_Statement_${admissionNo}_$monthLabel.pdf');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to generate PDF: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _generateInvoicePdf(Map<String, dynamic> inv, Map<String, dynamic>? student) async {
    try {
      setState(() => _isLoading = true);
      final academic = await _supabase.from('student_academic_records').select('class_name').eq('student_id', widget.studentId).maybeSingle();
      final String className = academic?['class_name'] ?? 'General';
      
      final String admissionNo = student?['admission_no']?.toString() ?? 'N/A';
      final String receiptNo = await _getSequentialInvoiceNumber(inv['id'], admissionNo);
      
      final pdfFile = await _buildStandardFeeReceipt(inv, student!, student['parents']);

      await _handlePdfDownload(pdfFile, 'Invoice_${admissionNo}_${inv['id'].toString().substring(0, 8)}.pdf');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to generate PDF: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _sendInvoiceWhatsApp(Map<String, dynamic> inv, Map<String, dynamic>? student) async {
    if (!_canEditStudents) return;
    try {
      setState(() => _isLoading = true);
      
      // Fetch student with parents explicitly
      final studentData = await _supabase.from('students').select('*, parents(*)').eq('id', widget.studentId).single();
      
      // Supabase join can return a single object or a list of 1 object
      final rawParent = studentData['parents'];
      final Map<String, dynamic>? parent = (rawParent is List && rawParent.isNotEmpty) 
          ? rawParent.first 
          : (rawParent is Map<String, dynamic> ? rawParent : null);
      
      if (parent == null) throw Exception('Parent details not found.');

      final String monthLabel = DateFormat('MMMM yyyy').format(DateTime.parse(inv['month_year']));
      
      // 1. Generate PDF
      final pdfFile = await _buildStandardFeeReceipt(inv, studentData, parent);

      // 2. Upload PDF to Supabase Storage with timestamp to avoid caching
      final String timestamp = DateTime.now().millisecondsSinceEpoch.toString();
      final String fileName = 'invoice_reminder_${inv['id']}_$timestamp.pdf';
      final String storagePath = 'reminders/$fileName';
      await _supabase.storage.from('fee-receipts').upload(
        storagePath, 
        pdfFile,
        fileOptions: const FileOptions(upsert: true),
      );
      final String pdfUrl = _supabase.storage.from('fee-receipts').getPublicUrl(storagePath);

      // 3. Send via WhatsApp
      final ws = WhatsAppService();
      final success = await ws.sendFeeDueReminder(
        studentId: widget.studentId,
        dueAmount: '₹${(inv['due_amount'] as num).toStringAsFixed(0)}',
        monthLabel: monthLabel,
        toPhone: parent['phone_number'],
        pdfUrl: pdfUrl,
      );

      if (mounted) {
        if (success) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Invoice reminder sent via WhatsApp ✓'), backgroundColor: Colors.green));
        } else {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('WhatsApp failed. Check if phone is in DB and server is deployed.'), 
            backgroundColor: Colors.red,
          ));
        }
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('WhatsApp failed: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Map<String, dynamic> _createConsolidatedPayment(List<Map<String, dynamic>> monthPayments, String monthLabel) {
    if (monthPayments.isEmpty) return {};
    
    // Sort payments chronologically (oldest first to track balance correctly)
    final sortedPayments = List<Map<String, dynamic>>.from(monthPayments)
      ..sort((a, b) => DateTime.parse(a['payment_date']).compareTo(DateTime.parse(b['payment_date'])));

    final firstPayment = sortedPayments.first;
    final lastPayment = sortedPayments.last;
    
    double totalAmountPaid = 0;
    double totalDiscount = 0;
    List<String> descriptions = [];
    
    for (var p in sortedPayments) {
      totalAmountPaid += (p['amount_paid'] as num).toDouble();
      totalDiscount += (p['discount_amount'] as num? ?? 0).toDouble();
      
      if (p['description'] != null && p['description'].toString().isNotEmpty) {
        final String dateStr = DateFormat('dd MMM').format(DateTime.parse(p['payment_date']));
        final String modeStr = p['payment_mode']?.toString() ?? 'Cash';
        
        // Clean up old descriptions for better display
        String rawDesc = p['description'].toString();
        // Remove ANY inventory prefixes so it just says the item name
        rawDesc = rawDesc.replaceAll(RegExp(r'PAID FOR: INVENTORY MATERIAL [A-Z]{3} - ', caseSensitive: false), '');
        // Remove 'INVENTORY MATERIAL' if it's at the end or prefix
        rawDesc = rawDesc.replaceAll(RegExp(r'INVENTORY MATERIAL\s*', caseSensitive: false), '');
        // Clean up standard system prefixes
        rawDesc = rawDesc.replaceAll(RegExp(r'PAID FOR:\s*', caseSensitive: false), '');
        rawDesc = rawDesc.replaceAll(RegExp(r'MATERIAL ALLOCATION:\s*', caseSensitive: false), '');
        rawDesc = rawDesc.replaceAll(RegExp(r'ALLOCATION:\s*', caseSensitive: false), '');
        rawDesc = rawDesc.replaceAll(RegExp(r'AUTO-ASSIGNED:\s*', caseSensitive: false), '');
        
        // Clean trailing statuses in descriptions
        rawDesc = rawDesc.replaceAll(RegExp(r'\sPARTIAL', caseSensitive: false), '');
        rawDesc = rawDesc.replaceAll(RegExp(r'\sPAID', caseSensitive: false), '');
        rawDesc = rawDesc.replaceAll(RegExp(r'\sUNPAID', caseSensitive: false), '');
        
        // Remove any double spaces
        rawDesc = rawDesc.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
        
        final subItems = rawDesc.split(' | ');
        for (int i = 0; i < subItems.length; i++) {
          String item = subItems[i];
          // If the item doesn't have an internal ':::', and it's from an old record or the only item,
          // ensure the total payment amount is at least assigned to the last part.
          if (!item.contains(':::') && i == subItems.length - 1) {
             final String amtStr = (p['amount_paid'] as num).toDouble().toStringAsFixed(2);
             item = '$item ::: $amtStr';
          }
          descriptions.add('[$dateStr via $modeStr] $item');
        }
      }
    }

    return {
      'id': firstPayment['id'], // Use first payment ID for receipt number generation
      'student_id': firstPayment['student_id'],
      'payment_date': lastPayment['payment_date'], // Use latest date
      'payment_mode': 'Multiple',
      'receipt_no': firstPayment['receipt_no'], 
      'amount_paid': totalAmountPaid,
      'previous_balance': firstPayment['previous_balance'], // Starting balance of the month
      'remaining_balance': lastPayment['remaining_balance'], // Ending balance of the month
      'description': descriptions.join(' | '),
      'collected_by_name': lastPayment['collected_by_name'] ?? 'Admin',
      'discount_amount': totalDiscount,
      'pdf_url': firstPayment['pdf_url'],
    };
  }

  Future<void> _deletePayment(Map<String, dynamic> payment) async {
    if (!_canDeleteStudents) return;
    final bool confirm = await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: const Color(0xFF1E1E1E),
        title: Text('Delete Payment?', style: GoogleFonts.outfit(color: Colors.white)),
        content: Text(
          'Are you sure you want to delete this payment of ₹${payment['amount_paid']}?\n\nThe student\'s current balance and dues will be recalculated automatically.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel', style: TextStyle(color: Colors.white38)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ) ?? false;

    if (!confirm) return;

    try {
      setState(() => _isLoading = true);
      
      // Delete the payment record
      await _supabase.from('fee_payments').delete().eq('id', payment['id']);
      
      // Resync everything (this will recalculate dues and balance via DB trigger)
      await _syncDuesWithPayments();
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Payment deleted successfully.'), backgroundColor: Colors.green),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete payment: $e'), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _reShareReceipt(Map<String, dynamic> p) async {
    if (!_canEditStudents) return;
    try {
      setState(() => _isLoading = true);
      String? pdfUrl = p['pdf_url'];
      // Force regeneration for consolidated receipts so detailed breakdown applies
        if (pdfUrl == null || p['payment_mode'] == 'Multiple') {
          final student = await _supabase
              .from('students')
              .select('id, full_name, admission_no, parents(id, parent_name, phone_number)')
              .eq('id', widget.studentId)
              .single();
          final academic = await _supabase.from('student_academic_records').select('class_name').eq('student_id', widget.studentId).maybeSingle();
          final String className = academic?['class_name'] ?? 'General';
          final String admissionNo = student['admission_no']?.toString() ?? 'N/A';
          final rawParent = student['parents'];
          final Map<String, dynamic>? parent = (rawParent is List && rawParent.isNotEmpty) 
              ? rawParent.first 
              : (rawParent is Map<String, dynamic> ? rawParent : null);
          
          if (parent == null) throw Exception('Parent details not found.');
  
          final String receiptNo = await _getSequentialInvoiceNumber(p['id'], admissionNo);
  
          // Fetch ALL invoices to matching metadata (fee_type, remarks) for categorized display
          final allInvoicesRes = await _supabase.from('fee_invoices')
              .select('id, total_amount, due_amount, status, month_year, remarks, fee_type, created_at')
              .eq('student_id', widget.studentId);
        final List<Map<String, dynamic>> allInvoices = List<Map<String, dynamic>>.from(allInvoicesRes);

        // Identify which items were covered by this payment by parsing the description
        // Format of description items: "[Date via Mode] Item Name ::: Amount" or just "Item Name ::: Amount"
        final String rawDesc = p['description']?.toString() ?? '';
        final List<String> descParts = rawDesc.split(' | ');
        final List<Map<String, dynamic>> displayBreakdown = [];

        for (var part in descParts) {
          // 1. Strip the [Date via Mode] prefix if it exists
          String cleanPart = part.replaceAll(RegExp(r'\[\d{1,2}\s+[A-Za-z]{3}\s+via\s+\w+\]\s*', caseSensitive: false), '').trim();
          
          if (cleanPart.contains(' ::: ')) {
            final subParts = cleanPart.split(' ::: ');
            final String itemName = subParts[0].trim().toLowerCase();
            final double paidAmt = double.tryParse(subParts[1].trim()) ?? 0;

            if (paidAmt > 0.01) {
              // 2. Find matching invoice metadata
              final matchingInv = allInvoices.firstWhere(
                (inv) {
                  final remarks = (inv['remarks']?.toString() ?? '').toLowerCase();
                  final type = (inv['fee_type']?.toString() ?? '').toLowerCase();
                  final humanType = _humanizeFeeType(type).toLowerCase();
                  return itemName.contains(remarks) || remarks.contains(itemName) || 
                         itemName.contains(humanType) || humanType.contains(itemName);
                },
                orElse: () => <String, dynamic>{'fee_type': 'fee', 'remarks': subParts[0].trim()},
              );

              // 3. Add to breakdown with the ACTUAL paid amount from the description
              final Map<String, dynamic> breakdownItem = Map<String, dynamic>.from(matchingInv);
              breakdownItem['total_amount'] = paidAmt;
              displayBreakdown.add(breakdownItem);
            }
          }
        }

        final bool isConsolidated = p['payment_mode'] == 'Multiple' || p['payment_mode'] == 'multiple';

        double finalAmountPaid = (p['amount_paid'] as num).toDouble();
        double finalPreviousDues = (p['previous_balance'] as num).toDouble();
        double finalDiscount = (p['discount_amount'] as num? ?? 0).toDouble();
        List<Map<String, dynamic>>? finalBreakdown = displayBreakdown.isNotEmpty ? displayBreakdown : null;

        if (isConsolidated) {
          // Calculate REAL-TIME Life-time totals for syncing with "Net Amount Due" dashboard
          final allPaymentsRes = await _supabase.from('fee_payments')
              .select('amount_paid')
              .eq('student_id', widget.studentId);
          final double realTimeTotalPaid = (allPaymentsRes as List).fold(0.0, (sum, pay) => sum + (pay['amount_paid'] as num).toDouble());
          final double realTimeTotalBilled = allInvoices.fold(0.0, (sum, inv) => sum + (inv['total_amount'] as num).toDouble());
          final double realTimeTotalDiscount = allInvoices
              .where((inv) => (inv['fee_type']?.toString().toLowerCase() == 'discount') || (inv['total_amount'] as num) < 0)
              .fold(0.0, (sum, inv) => sum + (inv['total_amount'] as num).toDouble().abs());
          
          finalAmountPaid = realTimeTotalPaid;
          finalPreviousDues = realTimeTotalBilled;
          finalDiscount = realTimeTotalDiscount;
          finalBreakdown = allInvoices;
        }

        final pdfFile = await PdfService().generateFeeAcknowledgment(
          schoolName: AppConstants.schoolName,
          studentName: widget.studentName,
          className: className,
          parentName: parent['parent_name'],
          admissionNo: admissionNo,
          receiptNo: p['receipt_no'] ?? receiptNo,
          paymentDate: DateFormat('dd-MM-yyyy').format(DateTime.parse(p['payment_date'])),
          paymentMode: p['payment_mode'],
          amountPaid: finalAmountPaid,
          previousDues: finalPreviousDues,
          totalPayable: finalPreviousDues, 
          collectedBy: p['collected_by_name'] ?? 'Admin',
          description: p['description'],
          discount: finalDiscount,
          pdfTitle: isConsolidated ? 'CONSOLIDATED FEE RECEIPT' : 'FEE PAYMENT RECEIPT',
          breakdown: finalBreakdown,
        );

        final String fileName = isConsolidated
            ? 'consolidated_receipt_${p['id']}_${DateTime.now().millisecondsSinceEpoch}.pdf' 
            : 'receipt_${p['id']}_${DateTime.now().millisecondsSinceEpoch}.pdf';
        final String storagePath = 'payments/$fileName';
        await _supabase.storage.from('fee-receipts').upload(storagePath, pdfFile);
        pdfUrl = _supabase.storage.from('fee-receipts').getPublicUrl(storagePath);
        
        if (!isConsolidated) {
          await _supabase.from('fee_payments').update({'pdf_url': pdfUrl}).eq('id', p['id']);
        }
      }

      final ws = WhatsAppService();
      
      // Fetch fresh balance for WhatsApp resend to ensure sync with dashboard
      final freshStudentRes = await _supabase.from('students').select('current_balance').eq('id', widget.studentId).single();
      final double realTimeRemainingBalance = (freshStudentRes['current_balance'] as num).toDouble();

      await ws.sendFeeReceipt(
        studentId: widget.studentId,
        amountPaid: '₹${(p['amount_paid'] as num).toStringAsFixed(0)}',
        remainingBalance: '₹${realTimeRemainingBalance.toStringAsFixed(0)}',
        pdfUrl: pdfUrl,
        paymentId: p['id'],
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Receipt resent successfully!'), backgroundColor: Colors.green));
        setState(() {});
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to resend: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _downloadReceipt(Map<String, dynamic> p) async {
    try {
      setState(() => _isLoading = true);
      
      final student = await _supabase
          .from('students')
          .select('id, full_name, admission_no, parents(id, parent_name, phone_number)')
          .eq('id', widget.studentId)
          .single();
      final academic = await _supabase.from('student_academic_records').select('class_name').eq('student_id', widget.studentId).maybeSingle();
      final String className = academic?['class_name'] ?? 'General';
      final String admissionNo = student['admission_no']?.toString() ?? 'N/A';
      
      final rawParent = student['parents'];
      final Map<String, dynamic>? parent = (rawParent is List && rawParent.isNotEmpty) 
          ? rawParent.first 
          : (rawParent is Map<String, dynamic> ? rawParent : null);
      
      if (parent == null) throw Exception('Parent details not found.');

      final String receiptNo = await _getSequentialInvoiceNumber(p['id'], admissionNo);

      // Fetch all invoices for this student to determine the sequence and itemization
      final allInvoicesRes = await _supabase.from('fee_invoices')
          .select('id, total_amount, due_amount, status, month_year, remarks, fee_type, created_at')
          .eq('student_id', widget.studentId);
      final List<Map<String, dynamic>> allInvoices = List<Map<String, dynamic>>.from(allInvoicesRes);

      // Identify which invoices were covered by this payment for the breakdown
      final descItems = p['description'].toString().toLowerCase().split(' | ');
      final filteredInvoices = allInvoices.where((inv) {
        final label = (inv['remarks']?.toString() ?? inv['fee_type']?.toString() ?? '').toLowerCase();
        return descItems.any((item) => item.contains(label) || label.contains(item.split(' ::: ').first));
      }).toList();

      final bool isConsolidated = p['payment_mode'] == 'Multiple' || p['payment_mode'] == 'multiple';

      double finalAmountPaid = (p['amount_paid'] as num).toDouble();
      double finalPreviousDues = (p['previous_balance'] as num).toDouble();
      double finalDiscount = (p['discount_amount'] as num? ?? 0).toDouble();
      List<Map<String, dynamic>>? finalBreakdown = filteredInvoices.isNotEmpty ? filteredInvoices : null;

      if (isConsolidated) {
        // Calculate REAL-TIME Life-time totals for syncing with "Net Amount Due" dashboard
        final allPaymentsRes = await _supabase.from('fee_payments')
            .select('amount_paid')
            .eq('student_id', widget.studentId);
        final double realTimeTotalPaid = (allPaymentsRes as List).fold(0.0, (sum, pay) => sum + (pay['amount_paid'] as num).toDouble());
        final double realTimeTotalBilled = allInvoices.fold(0.0, (sum, inv) => sum + (inv['total_amount'] as num).toDouble());
        final double realTimeTotalDiscount = allInvoices
            .where((inv) => (inv['fee_type']?.toString().toLowerCase() == 'discount') || (inv['total_amount'] as num) < 0)
            .fold(0.0, (sum, inv) => sum + (inv['total_amount'] as num).toDouble().abs());
        
        finalAmountPaid = realTimeTotalPaid;
        finalPreviousDues = realTimeTotalBilled;
        finalDiscount = realTimeTotalDiscount;
        finalBreakdown = allInvoices;
      }

      final pdfFile = await PdfService().generateFeeAcknowledgment(
        schoolName: AppConstants.schoolName,
        studentName: widget.studentName,
        className: className,
        parentName: parent['parent_name'],
        admissionNo: admissionNo,
        receiptNo: p['receipt_no'] ?? receiptNo,
        paymentDate: DateFormat('dd-MM-yyyy').format(DateTime.parse(p['payment_date'])),
        paymentMode: p['payment_mode'],
        amountPaid: finalAmountPaid,
        previousDues: finalPreviousDues,
        totalPayable: finalPreviousDues, 
        collectedBy: p['collected_by_name'] ?? 'Admin',
        description: p['description'],
        discount: finalDiscount,
        pdfTitle: isConsolidated ? 'CONSOLIDATED FEE RECEIPT' : 'STUDENT FEE RECEIPT',
        breakdown: finalBreakdown,
      );

      await _handlePdfDownload(pdfFile, 'Receipt_${admissionNo}_${DateFormat('MMM_yyyy').format(DateTime.parse(p['payment_date']))}.pdf');
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to download: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<File> _buildStandardFeeReceipt(Map<String, dynamic> inv, Map<String, dynamic> student, Map<String, dynamic>? parent) async {
    final academic = await _supabase.from('student_academic_records').select('class_name').eq('student_id', widget.studentId).maybeSingle();
    final String className = academic?['class_name'] ?? 'General';
    final String admissionNo = student['admission_no']?.toString() ?? 'N/A';
    final String receiptNo = await _getSequentialInvoiceNumber(inv['id'], admissionNo);
    
    return await PdfService().generateFeeReceipt(
      schoolName: AppConstants.schoolName,
      studentName: student['full_name'] ?? widget.studentName,
      admissionNo: admissionNo,
      amount: (inv['total_amount'] as num).toDouble(),
      month: DateFormat('MMMM yyyy').format(DateTime.parse(inv['month_year'])),
      receiptNo: receiptNo,
      parentName: parent?['parent_name'],
      className: className,
      particulars: inv['remarks'] ?? inv['fee_type'],
      pdfTitle: 'STUDENT FEE DUE RECEIPT',
      breakdown: [inv],
    );
  }
  Future<void> _sendConsolidatedWhatsApp(List<Map<String, dynamic>> invoices, Map<String, dynamic>? student) async {
    if (!_canEditStudents) return;
    try {
      setState(() => _isLoading = true);
      final studentData = await _supabase
          .from('students')
          .select('id, full_name, admission_no, parents(id, parent_name, phone_number)')
          .eq('id', widget.studentId)
          .single();
      final Map<String, dynamic>? parent = (studentData['parents'] is List && studentData['parents'].isNotEmpty) ? studentData['parents'].first : (studentData['parents'] is Map<String, dynamic> ? studentData['parents'] : null);
      if (parent == null) throw Exception('Parent details not found.');
      final monthLabel = DateFormat('MMMM yyyy').format(DateTime.tryParse(invoices.first['month_year'] ?? '') ?? DateTime.now());
      final totalDue = invoices.fold(0.0, (sum, inv) => sum + (inv['due_amount'] as num).toDouble());
      final academic = await _supabase.from('student_academic_records').select('class_name').eq('student_id', widget.studentId).maybeSingle();
      final String admissionNo = studentData['admission_no']?.toString() ?? 'N/A';
    final String receiptNo = await _getSequentialInvoiceNumber(invoices.first['id'], admissionNo);

    final pdfFile = await PdfService().generateFeeReceipt(
      schoolName: AppConstants.schoolName,
      studentName: studentData['full_name'] ?? widget.studentName,
      admissionNo: admissionNo, amount: totalDue, month: monthLabel,
      receiptNo: receiptNo, parentName: parent['parent_name'],
      className: academic?['class_name'] ?? 'General', particulars: 'Consolidated Fees for $monthLabel',
        breakdown: invoices, pdfTitle: 'STUDENT FEE DUE RECEIPT',
      );
      final String fileName = 'monthly_reminder_${widget.studentId}_${DateTime.now().millisecondsSinceEpoch}.pdf';
      await _supabase.storage.from('fee-receipts').upload('reminders/$fileName', pdfFile);
      final pdfUrl = _supabase.storage.from('fee-receipts').getPublicUrl('reminders/$fileName');
      final success = await WhatsAppService().sendFeeDueReminder(studentId: widget.studentId, dueAmount: '₹${totalDue.toStringAsFixed(0)}', monthLabel: monthLabel, toPhone: parent['phone_number'], pdfUrl: pdfUrl);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(success ? 'Monthly statement sent ✓' : 'WhatsApp failed.'), backgroundColor: success ? Colors.green : Colors.red));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('WhatsApp error: $e'), backgroundColor: Colors.red));
    } finally { if (mounted) setState(() => _isLoading = false); }
  }
}

class _InvoiceCard extends StatelessWidget {
  final Map<String, dynamic> invoice;
  final VoidCallback? onDelete;
  final VoidCallback onPdf;
  final VoidCallback? onWhatsApp;

  const _InvoiceCard({
    required this.invoice,
    required this.onDelete,
    required this.onPdf,
    required this.onWhatsApp,
  });

  @override
  Widget build(BuildContext context) {
    String feeLabel = 'General Fee';
    final String? type = invoice['fee_type'];
    final String? remarks = invoice['remarks'];

    if (type == 'monthly_tuition') {
      feeLabel = 'TUITION';
    } else if (type == 'admission') feeLabel = 'ADMISSION';
    else if (type == 'annual') feeLabel = 'ANNUAL';
    else if (type == 'readmission') feeLabel = 'READMISSION';
    else if (type == 'book') feeLabel = 'BOOKS';
    else if (type == 'registration') feeLabel = 'REGISTRATION';
    else if (type == 'discount') feeLabel = 'DISCOUNT';
    else if (type == 'legacy_balance') feeLabel = 'LEGACY BALANCE';
    else if (remarks != null && remarks.isNotEmpty) {
       feeLabel = remarks.replaceAll(RegExp(r'AUTO-ASSIGNED:\s*', caseSensitive: false), '').toUpperCase().trim();

       // Dynamic replacement for "First Month" tuition fees in UI
       if (feeLabel.contains('FIRST MONTH')) {
         try {
           final monthDate = DateTime.parse(invoice['month_year']);
           final monthFormatted = DateFormat('MMMM yyyy').format(monthDate);
           feeLabel = feeLabel.replaceAll('FIRST MONTH', 'FOR $monthFormatted').toUpperCase();
         } catch (_) {}
       }
    }
    else if (type != null) feeLabel = type.replaceAll('_', ' ').toUpperCase();

    final status = invoice['status'] ?? 'unpaid';
    final color = status == 'paid' ? Colors.greenAccent : (status == 'partial' ? Colors.orangeAccent : Colors.orange);
    final icon = status == 'paid' ? Icons.check_circle_rounded : (status == 'partial' ? Icons.timelapse_rounded : Icons.radio_button_checked_rounded);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    feeLabel, 
                    style: GoogleFonts.outfit(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (remarks != null && remarks.isNotEmpty && remarks.toUpperCase() != feeLabel &&
                    !remarks.toLowerCase().startsWith('auto-assigned'))
                   Flexible(
                     child: Text(
                       ' ($remarks)', 
                       style: GoogleFonts.outfit(color: Colors.white38, fontSize: 10),
                       overflow: TextOverflow.ellipsis,
                     ),
                   ),

                const SizedBox(width: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(status.toUpperCase(), style: GoogleFonts.outfit(color: color, fontSize: 7, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '₹${(invoice['total_amount'] as num).toStringAsFixed(0)}', 
            style: GoogleFonts.outfit(fontSize: 13, fontWeight: FontWeight.w900, color: Colors.white),
          ),
          if (invoice['due_amount'] != null && (invoice['due_amount'] as num).toDouble() < (invoice['total_amount'] as num).toDouble() && (invoice['due_amount'] as num).toDouble() > 0)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Text(
                'D:₹${(invoice['due_amount'] as num).toStringAsFixed(0)}',
                style: GoogleFonts.outfit(fontSize: 9, color: Colors.orangeAccent, fontWeight: FontWeight.bold),
              ),
            ),
          const SizedBox(width: 6),
          _buildMiniAction(Icons.picture_as_pdf_rounded, Colors.blueAccent.withValues(alpha: 0.7), onPdf),
          if (onWhatsApp != null) ...[
            const SizedBox(width: 3),
            _buildMiniAction(Icons.send_rounded, Colors.greenAccent.withValues(alpha: 0.7), onWhatsApp!),
          ],
          if (onDelete != null) ...[
            const SizedBox(width: 3),
            _buildMiniAction(Icons.delete_outline_rounded, Colors.redAccent.withValues(alpha: 0.5), onDelete!),
          ],
        ],
      ),
    );
  }

  Widget _buildMiniAction(IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Icon(icon, size: 16, color: color),
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  final Map<String, dynamic> payment;
  final String studentName;
  final VoidCallback? onDelete;
  final VoidCallback onPdf;
  final VoidCallback? onWhatsApp;

  const _PaymentCard({
    required this.payment, 
    required this.studentName,
    required this.onDelete,
    required this.onPdf,
    required this.onWhatsApp,
  });

  @override
  Widget build(BuildContext context) {
    final date = DateTime.parse(payment['payment_date']);
    final status = payment['whatsapp_status'] ?? 'pending';
    final statusColor = status == 'sent' ? Colors.greenAccent : (status == 'failed' ? Colors.redAccent : Colors.white38);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(DateFormat('dd MMM, yyyy HH:mm').format(date), style: const TextStyle(color: Colors.white38, fontSize: 11)),
                  Text(payment['payment_mode'], style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text('₹${payment['amount_paid']}', style: GoogleFonts.outfit(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.greenAccent)),
                  Container(
                    margin: const EdgeInsets.only(top: 4),
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(status == 'sent' ? Icons.done_all_rounded : (status == 'failed' ? Icons.error_outline_rounded : Icons.access_time_rounded), size: 10, color: statusColor),
                        const SizedBox(width: 4),
                        Text(status.toUpperCase(), style: TextStyle(color: statusColor, fontSize: 8, fontWeight: FontWeight.bold)),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (payment['description'] != null && payment['description'].toString().isNotEmpty)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.03),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
              ),
              child: Text(
                // Clean up legacy description prefixes for better display
                _cleanPaymentDescription(payment['description']),
                style: const TextStyle(color: Colors.white70, fontSize: 11, height: 1.4),

              ),
            ),
          const Divider(height: 24, color: Colors.white10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('By: ${payment['collected_by_name'] ?? 'Admin'}', style: const TextStyle(color: Colors.white24, fontSize: 10)),
                  Text('Balance: ₹${payment['remaining_balance']}', style: const TextStyle(color: Colors.white38, fontSize: 12)),
                ],
              ),
              Row(
                children: [
                  IconButton(
                    icon: const Icon(Icons.picture_as_pdf_rounded, color: Colors.blueAccent, size: 20),
                    tooltip: 'Download Receipt',
                    onPressed: onPdf,
                  ),
                  if (onWhatsApp != null)
                    IconButton(
                      icon: Icon(status == 'failed' ? Icons.refresh_rounded : Icons.send_rounded, 
                        color: status == 'failed' ? Colors.orangeAccent : Colors.greenAccent, size: 20),
                      tooltip: 'Send WhatsApp',
                      onPressed: onWhatsApp,
                    ),
                  if (onDelete != null)
                    IconButton(
                      icon: Icon(Icons.delete_outline_rounded, color: Colors.redAccent.withValues(alpha: 0.5), size: 20),
                      tooltip: 'Delete Payment',
                      onPressed: onDelete,
                    ),
                ],
              ),
            ],
          ),

        ],
      ),
    );
  }
}
