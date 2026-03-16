import 'dart:io';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';
import '../repositories/salary_slip_repository.dart';
import '../services/school_settings_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;

class PdfService {
  Future<File> generateOfficialLetter({
    required SchoolSettingsModel school,
    required String title,
    required String recipientName,
    required String subject,
    required String body,
    required Map<String, String> detailRows,
    String? footerNote,
    String filePrefix = 'official_letter',
  }) async {
    final fontData = await rootBundle.load('assets/Roboto-Regular.ttf');
    final fontBoldData = await rootBundle.load('assets/Roboto-Bold.ttf');
    final ttf = pw.Font.ttf(fontData);
    final ttfBold = pw.Font.ttf(fontBoldData);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: ttf,
        bold: ttfBold,
      ),
    );

    pw.MemoryImage? logoImage;
    if (school.logoUrl != null && school.logoUrl!.isNotEmpty) {
      try {
        final request = await HttpClient().getUrl(Uri.parse(school.logoUrl!));
        final response = await request.close();
        final bytes = await response
            .map((event) => event)
            .expand((chunk) => chunk)
            .toList();
        logoImage = pw.MemoryImage(Uint8List.fromList(bytes));
      } catch (e) {
        debugPrint('Official letter logo fetch failed: $e');
      }
    }

    if (logoImage == null) {
      try {
        final bytes = await rootBundle.load('assets/logo.png');
        logoImage = pw.MemoryImage(bytes.buffer.asUint8List());
      } catch (e) {
        debugPrint('Official letter asset logo load failed: $e');
      }
    }

    final schoolName =
        school.schoolName.isNotEmpty ? school.schoolName : 'Shiksha Niketan';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) => [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              if (logoImage != null)
                pw.Container(
                  width: 72,
                  height: 72,
                  margin: const pw.EdgeInsets.only(right: 16),
                  child: pw.Image(logoImage, fit: pw.BoxFit.contain),
                ),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      schoolName,
                      style: pw.TextStyle(
                        font: ttfBold,
                        fontSize: 22,
                        color: PdfColor.fromHex('#4A2C2A'),
                      ),
                    ),
                    if ((school.address ?? '').trim().isNotEmpty)
                      pw.Text(
                        school.address!.trim(),
                        style: const pw.TextStyle(fontSize: 10),
                      ),
                    pw.Text(
                      [
                        if ((school.email ?? '').trim().isNotEmpty)
                          'Email: ${school.email!.trim()}',
                        if ((school.phone ?? '').trim().isNotEmpty)
                          'Phone: ${school.phone!.trim()}',
                        if ((school.website ?? '').trim().isNotEmpty)
                          school.website!.trim(),
                      ].join(' | '),
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                  ],
                ),
              ),
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Divider(color: PdfColors.grey400),
          pw.SizedBox(height: 12),
          pw.Center(
            child: pw.Text(
              title,
              style: pw.TextStyle(
                font: ttfBold,
                fontSize: 18,
                decoration: pw.TextDecoration.underline,
              ),
            ),
          ),
          pw.SizedBox(height: 16),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              color: PdfColors.grey100,
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'Recipient: $recipientName',
                  style: pw.TextStyle(font: ttfBold, fontSize: 11),
                ),
                pw.SizedBox(height: 8),
                ...detailRows.entries.map(
                  (entry) => pw.Padding(
                    padding: const pw.EdgeInsets.only(bottom: 4),
                    child: pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.SizedBox(
                          width: 120,
                          child: pw.Text(
                            '${entry.key}:',
                            style: const pw.TextStyle(
                              fontSize: 10,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: pw.Text(
                            entry.value,
                            style: pw.TextStyle(font: ttfBold, fontSize: 10),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            subject,
            style: pw.TextStyle(font: ttfBold, fontSize: 13),
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            body,
            style: const pw.TextStyle(fontSize: 11, lineSpacing: 4),
          ),
          pw.SizedBox(height: 24),
          pw.Text(
            footerNote ?? schoolName,
            style: pw.TextStyle(font: ttfBold, fontSize: 11),
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            'This is a system-generated official document.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    );

    final output = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final safePrefix = filePrefix.replaceAll(RegExp(r'[^A-Za-z0-9_]+'), '_');
    final file = File('${output.path}/${safePrefix}_$timestamp.pdf');
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  Future<File> generateFeeReceipt({
    required String schoolName,
    required String studentName,
    required String admissionNo,
    required double amount,
    required String month,
    required String receiptNo,
    String? parentName,
    String? className,
    String? particulars,
    List<Map<String, dynamic>>? breakdown,
    String? pdfTitle,
  }) async {
    // Load Fonts for Unicode support (Rupee symbol, etc.)
    final fontData = await rootBundle.load('assets/Roboto-Regular.ttf');
    final fontBoldData = await rootBundle.load('assets/Roboto-Bold.ttf');
    final ttf = pw.Font.ttf(fontData);
    final ttfBold = pw.Font.ttf(fontBoldData);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: ttf,
        bold: ttfBold,
      ),
    );

    // Load logo
    pw.MemoryImage? logoImage;
    try {
      final bytes = await rootBundle.load('assets/logo.png');
      logoImage = pw.MemoryImage(bytes.buffer.asUint8List());
    } catch (_) {}

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(25),
        build: (pw.Context context) {
          final List<List<String>> tableData = [];
          double totalBilled = 0;
          double totalPaid = 0;

          if (breakdown != null && breakdown.isNotEmpty) {
            // Sort breakdown into categories
            final academic = <Map<String, dynamic>>[];
            final store = <Map<String, dynamic>>[];
            final misc = <Map<String, dynamic>>[];
            final previous = <Map<String, dynamic>>[];
            final payments = <Map<String, dynamic>>[];

            double paidOnInvoices = 0;
            for (var item in breakdown) {
              if (item['_itemType'] == 'payment') {
                payments.add(item);
                totalPaid += (item['amount_paid'] as num).toDouble();
                continue;
              }
              
              final double gross = (item['total_amount'] as num? ?? 0).toDouble();
              final double due = (item['due_amount'] as num? ?? gross).toDouble();
              totalBilled += gross;
              paidOnInvoices += (gross - due);

              final type = item['fee_type']?.toString().toLowerCase() ?? '';
              
              if (type == 'previous_dues') {
                previous.add(item);
              } else if (type.contains('tuition') || type.contains('admission') || type.contains('annual') || type.contains('registration') || type.contains('exam') || type.contains('lab') || type.contains('transport') || type.contains('library') || type.contains('sports')) {
                academic.add(item);
              } else if (type.contains('book') || type.contains('uniform') || type.contains('socks') || type.contains('belt') || type.contains('tie') || type.contains('bag') || type.contains('shoe') || type.contains('material') || type.contains('dress')) {
                store.add(item);
              } else {
                misc.add(item);
              }
            }

            // Sync totalPaid: It should reflect the larger of money movements (records) or invoice adjustments (state)
            // to accurately show what has been received towards THESE items.
            if (paidOnInvoices > totalPaid) {
              totalPaid = paidOnInvoices;
            }

            void addCategoryHeader(String title, double? sectionTotal) {
              if (sectionTotal != null) {
                tableData.add(['${title.toUpperCase()} - ₹${sectionTotal.toStringAsFixed(2)}', '']);
              } else {
                tableData.add([title.toUpperCase(), '']);
              }
            }

            void addItems(List<Map<String, dynamic>> items) {
              for (var item in items) {
                final double itemAmount = (item['due_amount'] as num? ?? (item['total_amount'] as num? ?? 0)).toDouble();
                if (itemAmount <= 0.01) continue;

                String remark = item['remarks']?.toString() ?? '';
                String feeType = item['fee_type']?.toString().toUpperCase() ?? 'FEE';
                remark = _cleanDescription(remark);
                String finalLabel;
                if (remark.isNotEmpty) {
                  finalLabel = remark.replaceAll('(', '').replaceAll(')', '').trim();
                  if (finalLabel.toUpperCase().contains('FIRST MONTH')) {
                    try {
                      final monthDate = DateTime.parse(item['month_year']);
                      final monthFormatted = DateFormat('MMMM yyyy').format(monthDate);
                      finalLabel = finalLabel.toUpperCase().replaceAll('FIRST MONTH', 'FOR $monthFormatted');
                    } catch (_) {}
                  }
                } else {
                  finalLabel = feeType.replaceAll('_', ' ');
                }

                tableData.add([
                  finalLabel.toUpperCase().trim(),
                  itemAmount.toStringAsFixed(2),
                ]);
              }
            }

            if (previous.isNotEmpty) {
              final total = previous.fold(0.0, (sum, item) => sum + (item['due_amount'] as num? ?? (item['total_amount'] as num? ?? 0)).toDouble());
              if (total > 0.01) {
                addCategoryHeader('Previous Dues', total);
                addItems(previous);
              }
            }
            if (academic.isNotEmpty) {
              final total = academic.fold(0.0, (sum, item) => sum + (item['due_amount'] as num? ?? (item['total_amount'] as num? ?? 0)).toDouble());
              if (total > 0.01) {
                addCategoryHeader('Academic Fees', total);
                addItems(academic);
              }
            }
            if (store.isNotEmpty) {
              final total = store.fold(0.0, (sum, item) => sum + (item['due_amount'] as num? ?? (item['total_amount'] as num? ?? 0)).toDouble());
              if (total > 0.01) {
                addCategoryHeader('Student Accessories & Essentials', total);
                addItems(store);
              }
            }
            if (misc.isNotEmpty) {
              final total = misc.fold(0.0, (sum, item) => sum + (item['due_amount'] as num? ?? (item['total_amount'] as num? ?? 0)).toDouble());
              if (total > 0.01) {
                addCategoryHeader('Other Charges / Misc', total);
                addItems(misc);
              }
            }
            if (payments.isNotEmpty) {
              tableData.add(['PAYMENTS RECEIVED', '']);
              for (var item in payments) {
                final mode = item['payment_mode']?.toString().toUpperCase() ?? 'N/A';
                String desc = item['description']?.toString() ?? '';
                desc = _cleanDescription(desc).replaceAll('(', '').replaceAll(')', '').trim();
                String label = 'PAYMENT VIA $mode';
                if (desc.isNotEmpty) label += ': $desc';
                tableData.add([label.toUpperCase(), (item['amount_paid'] as num).toDouble().toStringAsFixed(2)]);
              }
            }
          } else {
            String label = particulars ?? 'Institutional Fee / Charges for $month';
            tableData.add([_cleanDescription(label).replaceAll('(', '').replaceAll(')', '').trim().toUpperCase(), amount.toStringAsFixed(2)]);
            totalBilled = amount;
          }

          final balanceDue = totalBilled - totalPaid;

          return [
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(schoolName.toUpperCase(), style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.brown900)),
                    pw.Text('Amnour - Taraiya Road, Saran, Bihar - 841424', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                    pw.Text('Phone: +91-8800358114 | Email: niketansiksha24@gmail.com', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                  ],
                ),
                if (logoImage != null) pw.Container(width: 50, height: 50, child: pw.Image(logoImage)),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Divider(thickness: 1.5, color: PdfColors.brown900),
            pw.SizedBox(height: 5),
            pw.Center(
              child: pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                child: pw.Text(pdfTitle ?? 'STUDENT FEE DUE RECEIPT', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, letterSpacing: 1)),
              ),
            ),
            pw.SizedBox(height: 20),
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    children: [
                      _buildInfoRow('Receipt No', receiptNo),
                      _buildInfoRow('Student Name', studentName.toUpperCase()),
                      _buildInfoRow('Admission No', admissionNo),
                      _buildInfoRow('Parent Name', parentName?.toUpperCase() ?? 'N/A'),
                      _buildInfoRow('Class', className ?? 'N/A'),
                    ],
                  ),
                ),
                pw.SizedBox(width: 40),
                pw.Expanded(
                  child: pw.Column(
                    children: [
                      _buildInfoRow('Date', DateFormat('dd MMM yyyy').format(DateTime.now())),
                      _buildInfoRow('Fee Month', month),
                      _buildInfoRow('Status', 'Original Copy'),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.Row(
              children: [
                 _buildSummaryBox('TOTAL BILLED', totalBilled, PdfColors.brown900),
                 pw.SizedBox(width: 10),
                 _buildSummaryBox('TOTAL PAID', totalPaid, PdfColors.green900),
                 pw.SizedBox(width: 10),
                 _buildSummaryBox('BALANCE DUE', balanceDue, balanceDue > 0 ? PdfColors.red900 : PdfColors.green900),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
              columnWidths: {0: const pw.FlexColumnWidth(3), 1: const pw.FlexColumnWidth(1)},
              children: [
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: PdfColors.brown700),
                  children: [
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(5),
                      child: pw.Text('DESCRIPTION / PARTICULARS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10)),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(5),
                      child: pw.Text('AMOUNT (₹)', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10), textAlign: pw.TextAlign.right),
                    ),
                  ],
                ),
                ...tableData.map((row) {
                  final isHeader = row[1].isEmpty && (row[0].contains('₹') || row[0] == 'PAYMENTS RECEIVED');
                  return pw.TableRow(
                    decoration: isHeader ? const pw.BoxDecoration(color: PdfColors.grey100) : null,
                    children: [
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(row[0], style: pw.TextStyle(font: isHeader ? ttfBold : ttf, fontSize: isHeader ? 10 : 9)),
                      ),
                      pw.Padding(
                        padding: const pw.EdgeInsets.all(5),
                        child: pw.Text(row[1], style: pw.TextStyle(font: ttf, fontSize: 10), textAlign: pw.TextAlign.right),
                      ),
                    ],
                  );
                }),
              ],
            ),
            pw.Row(
              children: [
                pw.Spacer(),
                pw.Container(
                  width: 180,
                  padding: const pw.EdgeInsets.symmetric(vertical: 8),
                  child: pw.Column(
                    children: [
                      pw.Divider(thickness: 1),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text('NET PAYABLE', style: pw.TextStyle(font: ttfBold, fontWeight: pw.FontWeight.bold, fontSize: 11)),
                          pw.Text('₹${balanceDue.toStringAsFixed(2)}', style: pw.TextStyle(font: ttfBold, fontWeight: pw.FontWeight.bold, fontSize: 11, color: PdfColors.brown900)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 10),
            pw.Divider(color: PdfColors.grey300),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Amount in words:', style: pw.TextStyle(fontSize: 8, fontStyle: pw.FontStyle.italic)),
                    pw.Text('Rupees ${balanceDue.toInt().abs()} Only', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 10),
                    pw.Text('This is an official computer-generated institutional document.', style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
                    pw.Text('Shiksha Niketan - Excellence & Integrity in Education', style: pw.TextStyle(fontSize: 7, fontWeight: pw.FontWeight.bold, color: PdfColors.grey500)),
                  ],
                ),
                pw.BarcodeWidget(barcode: pw.Barcode.qrCode(), data: 'https://shikshaniketanedu.com/', width: 45, height: 45),
              ],
            ),
          ];
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final file = File("${output.path}/receipt_${receiptNo}_$timestamp.pdf");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  Future<File> generateStudentID({
    required String schoolName,
    required String studentName,
    required String admissionNo,
    required String className,
    String? photoUrl,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80, // Smaller size for ID card
        build: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(width: 2, color: PdfColors.blueGrey),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
            ),
            child: pw.Column(
              mainAxisSize: pw.MainAxisSize.min,
              children: [
                pw.Text(schoolName, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#3E2723'))),
                pw.Divider(thickness: 1),
                pw.SizedBox(height: 10),
                pw.Text('STUDENT ID CARD', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                pw.SizedBox(height: 10),
                pw.Text('Name: $studentName', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                pw.Text('Admission No: $admissionNo', style: pw.TextStyle(fontSize: 10)),
                pw.Text('Class: $className', style: pw.TextStyle(fontSize: 10)),
                pw.SizedBox(height: 15),
                pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: 'https://shikshaniketanedu.com/',
                  width: 50,
                  height: 50,
                ),
                pw.SizedBox(height: 10),
                pw.SizedBox(height: 5),
                pw.UrlLink(
                  destination: 'https://shikshaniketanedu.com/',
                  child: pw.Text('www.shikshaniketanedu.com', style: const pw.TextStyle(fontSize: 7, color: PdfColors.blue700, decoration: pw.TextDecoration.underline)),
                ),
                pw.SizedBox(height: 5),
                pw.Text('Valid for Session: 2024-25', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
              ],
            ),
          );
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final file = File("${output.path}/id_${admissionNo}_$timestamp.pdf");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  Future<File> generateAuditReport({
    required List<Map<String, dynamic>> logs,
  }) async {
    // Load Fonts for Unicode support
    final fontData = await rootBundle.load('assets/Roboto-Regular.ttf');
    final fontBoldData = await rootBundle.load('assets/Roboto-Bold.ttf');
    final ttf = pw.Font.ttf(fontData);
    final ttfBold = pw.Font.ttf(fontBoldData);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: ttf,
        bold: ttfBold,
      ),
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('INSTITUTIONAL AUDIT REPORT', 
                    style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.brown900)),
                  pw.Text(DateFormat('MMM dd, yyyy').format(DateTime.now()), 
                    style: pw.TextStyle(fontSize: 12, color: PdfColors.grey700)),
                ],
              ),
            ),
            pw.SizedBox(height: 20),
            pw.TableHelper.fromTextArray(
              headers: ['Timestamp', 'Module', 'Action', 'Reason/Details'],
              data: logs.map((l) => [
                DateFormat('dd/MM HH:mm').format(DateTime.parse(l['created_at'])),
                l['module_name'].toString(),
                l['action_type'].toString(),
                l['reason'] ?? 'N/A',
              ]).toList(),
              headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.brown700),
              cellHeight: 30,
              cellAlignments: {
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerLeft,
                2: pw.Alignment.center,
                3: pw.Alignment.centerLeft,
              },
              border: pw.TableBorder.all(color: PdfColors.grey300),
              cellStyle: const pw.TextStyle(fontSize: 10),
            ),
            pw.SizedBox(height: 40),
            pw.Divider(color: PdfColors.grey300),
            pw.Align(
              alignment: pw.Alignment.centerRight,
              child: pw.Text('Authorized System Audit Log', 
                style: pw.TextStyle(fontSize: 8, fontStyle: pw.FontStyle.italic, color: PdfColors.grey500)),
            ),
          ];
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final file = File("${output.path}/audit_report_${DateTime.now().millisecondsSinceEpoch}.pdf");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  Future<File> generateSalarySlip({
    required SalarySlipModel slip,
    required SchoolSettingsModel school,
  }) async {
    // Load Fonts for Unicode support
    final fontData = await rootBundle.load('assets/Roboto-Regular.ttf');
    final fontBoldData = await rootBundle.load('assets/Roboto-Bold.ttf');
    final ttf = pw.Font.ttf(fontData);
    final ttfBold = pw.Font.ttf(fontBoldData);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: ttf,
        bold: ttfBold,
      ),
    );

    // Resilient Re-categorization (on-the-fly fix for PDF display)
    // This ensures even historical records that were incorrectly saved appear correctly in the PDF.
    final List<SalaryLineItem> correctedEarnings = List.from(slip.earnings);
    final List<SalaryLineItem> correctedDeductions = [];
    
    for (var d in slip.deductions) {
      if (d.category.toLowerCase().contains('addition') || d.category.toLowerCase().contains('refund')) {
        correctedEarnings.add(d);
      } else {
        correctedDeductions.add(d);
      }
    }

    // Recalculate totals based on corrected lists for the PDF display only
    final correctedTotalEarnings = correctedEarnings.fold(0.0, (sum, e) => sum + e.amount);
    final correctedTotalDeductions = correctedDeductions.fold(0.0, (sum, d) => sum + d.amount);
    final correctedNetPay = correctedTotalEarnings - correctedTotalDeductions;

    final correctedSlip = SalarySlipModel(
      id: slip.id,
      employee: slip.employee,
      payPeriod: slip.payPeriod,
      earnings: correctedEarnings,
      deductions: correctedDeductions,
      totals: SalaryTotals(
        totalEarnings: correctedTotalEarnings,
        totalDeductions: correctedTotalDeductions,
        netPay: correctedNetPay,
      ),
      currency: slip.currency,
      generatedAt: slip.generatedAt,
    );

    // Fetch logo bytes if URL exists
    pw.MemoryImage? logoImage;
    if (school.logoUrl != null && school.logoUrl!.isNotEmpty) {
      try {
        final request = await HttpClient().getUrl(Uri.parse(school.logoUrl!));
        final response = await request.close();
        final bytes = await response.map((event) => event).expand((element) => element).toList();
        logoImage = pw.MemoryImage(Uint8List.fromList(bytes));
      } catch (e) {
        debugPrint('Logo fetch failed: $e');
      }
    }

    // Fallback to local asset if no logo yet
    if (logoImage == null) {
      try {
        final bytes = await rootBundle.load('assets/logo.png');
        logoImage = pw.MemoryImage(bytes.buffer.asUint8List());
      } catch (e) {
        debugPrint('Asset logo load failed: $e');
      }
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(25),
        build: (context) => [
          _buildSalaryHeader(school, logoImage),
          pw.SizedBox(height: 5),
          _buildEmployeeSection(correctedSlip),
          pw.SizedBox(height: 8),
          _buildEarningsTable(correctedSlip),
          pw.SizedBox(height: 5),
          _buildDeductionsTable(correctedSlip),
          pw.SizedBox(height: 10),
          _buildTotalsSection(correctedSlip),
          pw.SizedBox(height: 15),
          _buildFooter(correctedSlip),
        ],
      ),
    );

    final output = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final fileName = "SalarySlip_${slip.employee.firstName}_${DateFormat('MMM_yyyy').format(slip.payPeriod.startDate)}_$timestamp.pdf";
    final file = File("${output.path}/$fileName");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  pw.Widget _buildSalaryHeader(SchoolSettingsModel school, pw.MemoryImage? logo) {
    final schoolName = school.schoolName.isNotEmpty ? school.schoolName : 'Shiksha Niketan School';
    const address = 'House No. 22, Amnour - Taraiya Road, Near HP Gas Depot, Rampur Mahesh, Saran, 841424';
    const email = 'niketansiksha24@gmail.com';
    const phone = '+91-8800358114';

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            if (logo != null)
              pw.Container(
                width: 100,
                height: 100,
                child: pw.Image(logo, fit: pw.BoxFit.contain),
              )
            else
              pw.Container(
                width: 100,
                height: 100,
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.grey300),
                ),
                child: pw.Center(
                  child: pw.Text('LOGO', style: pw.TextStyle(color: PdfColors.grey300)),
                ),
              ),
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.Text(schoolName, style: pw.TextStyle(fontSize: 28, fontWeight: pw.FontWeight.bold, color: PdfColor.fromHex('#4A2C2A'))),
                  pw.SizedBox(height: 5),
                  pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 20),
                    child: pw.Text(address, style: const pw.TextStyle(fontSize: 10), textAlign: pw.TextAlign.center),
                  ),
                  pw.Text('Email: $email | Phone: $phone', style: const pw.TextStyle(fontSize: 10)),
                  pw.UrlLink(
                    destination: 'https://shikshaniketanedu.com/',
                    child: pw.Text('www.shikshaniketanedu.com', style: const pw.TextStyle(fontSize: 10, color: PdfColors.blue700, decoration: pw.TextDecoration.underline)),
                  ),
                ],
              ),
            ),
            pw.SizedBox(width: 100), // To balance the logo space
          ],
        ),
        pw.SizedBox(height: 10),
        pw.Center(
          child: pw.Text(
            'Salary Slip',
            style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, decoration: pw.TextDecoration.underline),
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Divider(color: PdfColors.grey300),
        pw.SizedBox(height: 8),
      ],
    );
  }

  pw.Widget _buildEmployeeSection(SalarySlipModel slip) {
    // Priority: 1. System-assigned Employee ID, 2. Shortened UUID
    final displayId = (slip.employee.employeeId != null && slip.employee.employeeId!.isNotEmpty)
        ? slip.employee.employeeId!
        : (slip.employee.id.length > 8 
            ? slip.employee.id.substring(slip.employee.id.length - 8).toUpperCase() 
            : slip.employee.id);
    
    // Fix name duplication (e.g., if firstName and lastName are identical)
    final fName = slip.employee.firstName.trim();
    final lName = slip.employee.lastName.trim();
    final fullName = (lName.isEmpty || lName.toLowerCase() == fName.toLowerCase()) 
        ? fName 
        : '$fName $lName';

    final position = slip.employee.position.trim().split(' ').map((word) {
      if (word.isEmpty) return '';
      return word[0].toUpperCase() + word.substring(1).toLowerCase();
    }).join(' ');

    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8))),
      child: pw.Column(
        children: [
          _buildDetailRow('Employee ID', displayId),
          _buildDetailRow('Name', fullName),
          _buildDetailRow('Position', position),
          _buildDetailRow('Pay Period', '${DateFormat('dd MMM yyyy').format(slip.payPeriod.startDate)} - ${DateFormat('dd MMM yyyy').format(slip.payPeriod.endDate)}'),
        ],
      ),
    );
  }

  pw.Widget _buildEarningsTable(SalarySlipModel slip) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('EARNINGS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11, color: PdfColors.brown700)),
        pw.Divider(),
        pw.TableHelper.fromTextArray(
          headers: ['Category', 'Amount (INR)'],
          data: slip.earnings.map((e) => [e.category, e.amount.toStringAsFixed(2)]).toList(),
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight},
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
        ),
      ],
    );
  }

  pw.Widget _buildDeductionsTable(SalarySlipModel slip) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text('DEDUCTIONS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11, color: PdfColors.brown700)),
        pw.Divider(),
        pw.TableHelper.fromTextArray(
          headers: ['Category', 'Amount (INR)'],
          data: slip.deductions.map((d) => [d.category, d.amount.toStringAsFixed(2)]).toList(),
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
          cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight},
          headerDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
        ),
      ],
    );
  }

  pw.Widget _buildTotalsSection(SalarySlipModel slip) {
    return pw.Container(
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.black, width: 1.5)),
      child: pw.Column(
        children: [
          _buildDetailRow('Total Earnings', '₹${slip.totals.totalEarnings.toStringAsFixed(2)}'),
          _buildDetailRow('Total Deductions', '₹${slip.totals.totalDeductions.toStringAsFixed(2)}'),
          pw.Divider(),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('NET PAYABLE', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
              pw.Text('₹${slip.totals.netPay.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: PdfColors.green900)),
            ],
          ),
        ],
      ),
    );
  }

  pw.Widget _buildFooter(SalarySlipModel slip) {
    return pw.Column(
      children: [
        pw.Divider(color: PdfColors.grey300),
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text('This is an official computer-generated document and does not require a physical signature.', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                pw.Text('Date: ${DateFormat('dd MMM yyyy').format(slip.generatedAt)}', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
              ],
            ),
            pw.BarcodeWidget(
              barcode: pw.Barcode.qrCode(),
              data: 'https://shikshaniketanedu.com/',
              width: 40,
              height: 40,
            ),
          ],
        ),
      ],
    );
  }

  pw.Widget _buildDetailRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
          pw.Text(value, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }

  Future<File> generateFinancialReport({
    required String schoolName,
    required List<Map<String, dynamic>> yearReports, // List of {year: String, months: List<Map>, income: double, ...}
    required double grandTotalIncome,
    required double grandTotalSalaries,
    required double grandTotalExpenses,
  }) async {
    // Load Fonts for Unicode support
    final fontData = await rootBundle.load('assets/Roboto-Regular.ttf');
    final fontBoldData = await rootBundle.load('assets/Roboto-Bold.ttf');
    final ttf = pw.Font.ttf(fontData);
    final ttfBold = pw.Font.ttf(fontBoldData);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: ttf,
        bold: ttfBold,
      ),
    );

    final grandNet = grandTotalIncome - (grandTotalSalaries + grandTotalExpenses);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            // Header
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(schoolName.toUpperCase(), style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.brown900)),
                      pw.Text('INSTITUTIONAL CONSOLIDATED FINANCIAL REPORT', 
                        style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.normal, color: PdfColors.grey700)),
                    ],
                  ),
                  pw.Text(DateFormat('dd MMM yyyy').format(DateTime.now()), 
                    style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                ],
              ),
            ),
            pw.SizedBox(height: 20),

            // Grand Summary Box
            pw.Container(
              padding: const pw.EdgeInsets.all(16),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Column(
                children: [
                  pw.Text('GRAND FINANCIAL OVERVIEW (ALL SESSIONS)', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                  pw.Divider(),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                    children: [
                      _buildSummaryItem('TOTAL REVENUE', grandTotalIncome, PdfColors.green900),
                      _buildSummaryItem('TOTAL EXPENDITURE', grandTotalSalaries + grandTotalExpenses, PdfColors.red900),
                      _buildSummaryItem('CUMULATIVE NET', grandNet, grandNet >= 0 ? PdfColors.green900 : PdfColors.red900),
                    ],
                  ),
                ],
              ),
            ),
            pw.SizedBox(height: 30),

            // Year-wise Sections
            ...yearReports.map((year) {
              final List<Map<String, dynamic>> months = List<Map<String, dynamic>>.from(year['months'] ?? []);
              final net = (year['income'] as double) - ((year['salaries'] as double) + (year['expenses'] as double));

              return pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.SizedBox(height: 10),
                  pw.Container(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: const pw.BoxDecoration(color: PdfColors.brown50),
                    child: pw.Row(
                      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                      children: [
                        pw.Text('ACADEMIC SESSION: ${year['year']}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12, color: PdfColors.brown900)),
                        pw.Text('Net Profit: ₹${net.toStringAsFixed(2)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
                      ],
                    ),
                  ),
                  pw.SizedBox(height: 10),
                  pw.TableHelper.fromTextArray(
                    headers: ['Month', 'Revenue (₹)', 'Staff Salaries (₹)', 'Gen. Expenses (₹)', 'Net (₹)'],
                    data: months.map((m) {
                      return [
                        m['month'].toString(),
                        m['income'].toStringAsFixed(2),
                        m['salaries'].toStringAsFixed(2),
                        m['expenses'].toStringAsFixed(2),
                        m['net'].toStringAsFixed(2),
                      ];
                    }).toList(),
                    headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 9),
                    headerDecoration: const pw.BoxDecoration(color: PdfColors.brown700),
                    cellStyle: const pw.TextStyle(fontSize: 9),
                    cellAlignments: {
                      0: pw.Alignment.centerLeft,
                      1: pw.Alignment.centerRight,
                      2: pw.Alignment.centerRight,
                      3: pw.Alignment.centerRight,
                      4: pw.Alignment.centerRight,
                    },
                    border: pw.TableBorder.all(color: PdfColors.grey300),
                  ),
                  pw.SizedBox(height: 25),
                ],
              );
            }).toList(),

            pw.SizedBox(height: 40),
            pw.Center(
               child: pw.Text('-- End of Official Institutional Financial Audit --', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
            ),
          ];
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final file = File("${output.path}/FinancialSummary_${DateTime.now().millisecondsSinceEpoch}.pdf");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  pw.Widget _buildSummaryItem(String label, double amount, PdfColor color) {
    return pw.Column(
      children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
        pw.SizedBox(height: 4),
        pw.Text('₹${amount.toStringAsFixed(2)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12, color: color)),
      ],
    );
  }

  Future<File> generateFeeAcknowledgment({
    String? description,
    required String schoolName,
    required String studentName,
    required String className,
    required String parentName,
    required String admissionNo,
    required String receiptNo,
    required String paymentDate,
    required String paymentMode,
    required double amountPaid,
    required double previousDues,
    required double totalPayable,
    required String collectedBy,
    double discount = 0,
    double fine = 0,
    String? pdfTitle,
    List<Map<String, dynamic>>? breakdown,
  }) async {

    // Load Fonts for Unicode support
    final fontData = await rootBundle.load('assets/Roboto-Regular.ttf');
    final fontBoldData = await rootBundle.load('assets/Roboto-Bold.ttf');
    final ttf = pw.Font.ttf(fontData);
    final ttfBold = pw.Font.ttf(fontBoldData);

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: ttf,
        bold: ttfBold,
      ),
    );
    final remainingBalance = totalPayable - amountPaid;

    // Load logo if possible (reusing pattern from salary slip)
    pw.MemoryImage? logoImage;
    try {
      final bytes = await rootBundle.load('assets/logo.png');
      logoImage = pw.MemoryImage(bytes.buffer.asUint8List());
    } catch (_) {}

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(35),
        build: (pw.Context context) {
          return [
              // HEADER SECTION
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(schoolName, style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: PdfColors.brown900)),
                      pw.Text('Amnour - Taraiya Road, Saran, Bihar - 841424', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                      pw.Text('Phone: +91-8800358114 | Email: niketansiksha24@gmail.com', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700)),
                      pw.UrlLink(
                        destination: 'https://shikshaniketanedu.com/',
                        child: pw.Text('Website: www.shikshaniketanedu.com', style: const pw.TextStyle(fontSize: 9, color: PdfColors.blue700, decoration: pw.TextDecoration.underline)),
                      ),
                    ],
                  ),
                  if (logoImage != null)
                    pw.Container(width: 60, height: 60, child: pw.Image(logoImage))
                  else
                    pw.Container(width: 60, height: 60, decoration: pw.BoxDecoration(border: pw.Border.all(color: PdfColors.grey300))),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(thickness: 2, color: PdfColors.brown900),
              pw.SizedBox(height: 5),
              pw.Center(
                child: pw.Container(
                  padding: const pw.EdgeInsets.symmetric(horizontal: 20, vertical: 5),
                  decoration: const pw.BoxDecoration(color: PdfColors.grey200),
                  child: pw.Text(pdfTitle ?? 'FEE ACKNOWLEDGMENT RECEIPT', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                ),
              ),
              pw.SizedBox(height: 20),

              // INFO GRID
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      children: [
                        _buildInfoRow('Receipt No', receiptNo),
                        _buildInfoRow('Admission No', admissionNo),
                        _buildInfoRow('Student Name', studentName.toUpperCase()),
                        _buildInfoRow('Class / Section', className),
                      ],
                    ),
                  ),
                  pw.SizedBox(width: 40),
                  pw.Expanded(
                    child: pw.Column(
                      children: [
                        _buildInfoRow('Date', paymentDate),
                        _buildInfoRow('Parent Name', parentName),
                        _buildInfoRow('Payment Mode', paymentMode),
                        // Transaction ID removed as requested
                      ],
                    ),
                  ),
                ],
              ),
              pw.SizedBox(height: 25),

              // TABLE SECTION
              ...(() {
                final List<List<String>> tableData = [];

                if (breakdown != null && breakdown.isNotEmpty) {
                  // Categorize invoices like the due receipt
                  final academic = <Map<String, dynamic>>[];
                  final store = <Map<String, dynamic>>[];
                  final misc = <Map<String, dynamic>>[];

                  for (var item in breakdown) {
                    final type = item['fee_type']?.toString().toLowerCase() ?? '';
                    if (type.contains('tuition') || type.contains('admission') || type.contains('annual') || type.contains('registration') || type.contains('exam') || type.contains('lab') || type.contains('transport') || type.contains('library') || type.contains('sports')) {
                      academic.add(item);
                    } else if (type.contains('book') || type.contains('uniform') || type.contains('socks') || type.contains('belt') || type.contains('tie') || type.contains('bag') || type.contains('shoe') || type.contains('material') || type.contains('dress')) {
                      store.add(item);
                    } else {
                      misc.add(item);
                    }
                  }

                  void addCatHeader(String title, double total) {
                    tableData.add(['${title.toUpperCase()} - \u20b9${total.toStringAsFixed(2)}', '']);
                  }
                  
                  void addCatItems(List<Map<String, dynamic>> items) {
                    for (var item in items) {
                      String remark = item['remarks']?.toString() ?? '';
                      String feeType = item['fee_type']?.toString().toUpperCase() ?? 'FEE';
                      remark = _cleanDescription(remark);
                      String label = remark.isNotEmpty ? remark.replaceAll('(', '').replaceAll(')', '').trim() : feeType.replaceAll('_', ' ');
                      final double amt = (item['total_amount'] as num? ?? 0).toDouble();
                      if (amt > 0.01) {
                         tableData.add([label.toUpperCase().trim(), amt.toStringAsFixed(2)]);
                      }
                    }
                  }

                  if (academic.isNotEmpty) {
                    final total = academic.fold(0.0, (s, i) => s + (i['total_amount'] as num? ?? 0).toDouble());
                    if (total > 0.01) {
                      addCatHeader('Academic Fees', total);
                      addCatItems(academic);
                    }
                  }
                  if (store.isNotEmpty) {
                    final total = store.fold(0.0, (s, i) => s + (i['total_amount'] as num? ?? 0).toDouble());
                    if (total > 0.01) {
                      addCatHeader('Student Accessories & Essentials', total);
                      addCatItems(store);
                    }
                  }
                  if (misc.isNotEmpty) {
                    final total = misc.fold(0.0, (s, i) => s + (i['total_amount'] as num? ?? 0).toDouble());
                    if (total > 0.01) {
                      addCatHeader('Other Charges / Misc', total);
                      addCatItems(misc);
                    }
                  }
                } else if (description != null && description.isNotEmpty) {
                  // Fallback: parse from description string
                  for (var line in description.split(' | ')) {
                    if (line.contains(' ::: ')) {
                      final parts = line.split(' ::: ');
                      final descText = _cleanDescription(parts[0]).replaceAll('(', '').replaceAll(')', '').trim().toUpperCase();
                      final amtText = parts.length > 1 ? parts[1].trim() : '0.00';
                      if ((double.tryParse(amtText) ?? 0) > 0.01) {
                        tableData.add([descText, amtText]);
                      }
                    }
                  }
                }

                if (discount > 0) tableData.add(['Discount Applied (-)', discount.toStringAsFixed(2)]);
                if (fine > 0) tableData.add(['Late Fee / Fine (+)', fine.toStringAsFixed(2)]);

                return [
                  pw.Table(
                    border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
                    columnWidths: {
                      0: const pw.FlexColumnWidth(3),
                      1: const pw.FlexColumnWidth(1),
                    },
                    children: [
                      pw.TableRow(
                        decoration: const pw.BoxDecoration(color: PdfColors.brown700),
                        children: [
                          pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text('DESCRIPTION / PARTICULARS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10))),
                          pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text('AMOUNT (\u20b9)', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white, fontSize: 10), textAlign: pw.TextAlign.right)),
                        ],
                      ),
                      ...tableData.map((row) {
                        final isHeader = row[1].isEmpty && row[0].contains('\u20b9');
                        return pw.TableRow(
                          decoration: isHeader ? const pw.BoxDecoration(color: PdfColors.grey200) : null,
                          children: [
                            pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text(row[0], style: pw.TextStyle(font: isHeader ? ttfBold : ttf, fontSize: isHeader ? 10 : 9, fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal))),
                            pw.Padding(padding: const pw.EdgeInsets.all(5), child: pw.Text(row[1], style: pw.TextStyle(font: ttf, fontSize: 10), textAlign: pw.TextAlign.right)),
                          ],
                        );
                      }),
                    ],
                  ),
                ];
              })(),

              // TOTALS SECTION
              pw.Row(
                children: [
                  pw.Spacer(),
                  pw.Container(
                    width: 280,
                    child: pw.Column(
                      children: [
                        _buildTotalRow('TOTAL PAYABLE', totalPayable),
                        _buildTotalRow('AMOUNT RECEIVED', amountPaid, isBold: true),
                        _buildTotalRow('REMAINING BALANCE', remainingBalance, color: remainingBalance > 0.1 ? PdfColors.red : PdfColors.green700),
                      ],
                    ),
                  ),
                ],
              ),

              pw.SizedBox(height: 30),

              if (pdfTitle?.toUpperCase().contains('CONSOLIDATED') != true) ...[
                pw.Divider(color: PdfColors.grey300),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Amount in words:', style: pw.TextStyle(fontSize: 8, fontStyle: pw.FontStyle.italic)),
                        pw.Text('Rupees ${amountPaid.toInt()} Only', style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 10),
                        pw.Text('Collected By: $collectedBy', style: const pw.TextStyle(fontSize: 9)),
                        pw.SizedBox(height: 5),
                        pw.Text('This is a computer-generated receipt and does not require a physical signature.', 
                          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
                        pw.Text('Shiksha Niketan | Excellence in Education', 
                          style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.brown700)),
                      ],
                    ),
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: 'https://shikshaniketanedu.com/',
                      width: 50,
                      height: 50,
                    ),
                  ],
                ),
              ] else ...[
                pw.Divider(color: PdfColors.grey300, thickness: 0.5),
                pw.SizedBox(height: 5),
                pw.Text('This is a consolidated statement summarizing all billed items and payments received to date.', style: pw.TextStyle(fontSize: 8, fontStyle: pw.FontStyle.italic, color: PdfColors.grey700)),
              ],
          ];
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final file = File("${output.path}/Receipt_${receiptNo}_$timestamp.pdf");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  pw.Widget _buildInfoRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        children: [
          pw.SizedBox(width: 80, child: pw.Text('$label:', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700))),
          pw.Expanded(child: pw.Text(value, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))),
        ],
      ),
    );
  }

  pw.Widget _buildTotalRow(String label, double amount, {bool isBold = false, PdfColor? color}) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: 10, fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal)),
          pw.Text('₹${amount.toStringAsFixed(2)}', 
            style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: color ?? PdfColors.black)),
        ],
      ),
    );
  }

  pw.Widget _buildSummaryBox(String title, double amount, PdfColor color) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title, style: const pw.TextStyle(fontSize: 7, color: PdfColors.grey700)),
            pw.SizedBox(height: 2),
            pw.Text('₹${amount.toStringAsFixed(2)}', 
              style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold, color: color)),
          ],
        ),
      ),
    );
  }

  String _cleanDescription(String text) {
    if (text.isEmpty) return text;
    // Remove "Auto-assigned: " pattern
    String cleaned = text.replaceAll(RegExp(r'Auto-assigned:\s*', caseSensitive: false), '');
    // Remove consolidated receipt date/mode prefixes like "[06 Mar via Cash]" or "[06 MAR VIA UPI]"
    cleaned = cleaned.replaceAll(RegExp(r'\[\d{1,2}\s+[A-Za-z]{3}\s+(?:via|VIA)\s+\w+\]\s*', caseSensitive: false), '');
    // Remove " (Auto-assigned)" pattern
    cleaned = cleaned.replaceAll(RegExp(r'\s*\(Auto-assigned\)', caseSensitive: false), '');
    
    // Comprehensive Inventory Material removals
    cleaned = cleaned.replaceAll(RegExp(r'PAID FOR: INVENTORY MATERIAL [A-Z]{3} - ', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'INVENTORY MATERIAL', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'MATERIAL ALLOCATION:\s*', caseSensitive: false), '');
    
    // Specifically strip redundant month suffixes often seen in receipts
    cleaned = cleaned.replaceAll(RegExp(r'\s+\([A-Z][a-z]{2}\)$'), ''); // Strips " (Mar)"
    cleaned = cleaned.replaceAll(RegExp(r'\s+[A-Z]{3}$'), ''); // Strips " MAR"
    cleaned = cleaned.replaceAll(RegExp(r'\s+MAR$', caseSensitive: false), '');
    
    // General prefixes
    cleaned = cleaned.replaceAll(RegExp(r'PAID FOR:\s*', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'ALLOCATION:\s*', caseSensitive: false), '');
    
    // Clean trailing statuses and bracketed types
    cleaned = cleaned.replaceAll(RegExp(r'\sPARTIAL', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\sPAID$', caseSensitive: false), '');
    cleaned = cleaned.replaceAll(RegExp(r'\sUNPAID', caseSensitive: false), '');
    
    // Remove empty brackets or specific fee type remainders
    cleaned = cleaned.replaceAll(RegExp(r'\(CUSTOM\)', caseSensitive: false), '');

    // Remove any double spaces
    cleaned = cleaned.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    
    return cleaned;
  }
}
