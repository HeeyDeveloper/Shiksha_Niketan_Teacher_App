import 'dart:io';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';

class PdfService {
  Future<File> generateFeeReceipt({
    required String schoolName,
    required String studentName,
    required String admissionNo,
    required double amount,
    required String month,
    required String receiptNo,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(level: 0, child: pw.Text(schoolName, style: pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold))),
              pw.SizedBox(height: 20),
              pw.Text('FEE RECEIPT', style: pw.TextStyle(fontSize: 18, decoration: pw.TextDecoration.underline)),
              pw.SizedBox(height: 10),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Receipt No: $receiptNo'),
                  pw.Text('Date: ${DateFormat('dd-MM-yyyy').format(DateTime.now())}'),
                ],
              ),
              pw.SizedBox(height: 20),
              pw.Bullet(text: 'Student Name: $studentName'),
              pw.Bullet(text: 'Admission No: $admissionNo'),
              pw.Bullet(text: 'Month: $month'),
              pw.Divider(),
              pw.SizedBox(height: 20),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                   pw.Column(
                     crossAxisAlignment: pw.CrossAxisAlignment.start,
                     children: [
                        pw.Text('Authorized Signature', style: pw.TextStyle(fontSize: 10)),
                        pw.SizedBox(height: 30),
                        pw.Text('____________________'),
                     ]
                   ),
                   pw.BarcodeWidget(
                     barcode: pw.Barcode.qrCode(),
                     data: 'RECEIPT:$receiptNo:$amount',
                     width: 60,
                     height: 60,
                   ),
                ]
              ),
              pw.SizedBox(height: 40),
              pw.Center(child: pw.Text('-- Valid Institutional Document --', style: pw.TextStyle(fontSize: 8))),
            ],
          );
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final file = File("${output.path}/receipt_$receiptNo.pdf");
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
                  data: 'STUDENT:$admissionNo:$studentName',
                  width: 50,
                  height: 50,
                ),
                pw.SizedBox(height: 10),
                pw.Text('Valid for Session: 2024-25', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey)),
              ],
            ),
          );
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final file = File("${output.path}/id_$admissionNo.pdf");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  Future<File> generateAuditReport({
    required List<Map<String, dynamic>> logs,
  }) async {
    final pdf = pw.Document();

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
    required Map<String, dynamic> slip,
    required String teacherName,
    required String schoolName,
    required String schoolDetails,
  }) async {
    final pdf = pw.Document();
    final startDate = DateTime.parse(slip['start_date']);
    final monthName = DateFormat('MMMM').format(startDate).toUpperCase();
    final yearName = DateFormat('yyyy').format(startDate);
    
    // Additional deductions list
    final List<dynamic> additionalDeductions = slip['salary_additional_deductions'] ?? [];

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                   pw.Container(width: 60, height: 60, color: PdfColors.grey300, child: pw.Center(child: pw.Text('LOGO', style: pw.TextStyle(fontSize: 10)))),
                   pw.Expanded(
                     child: pw.Column(
                       children: [
                         pw.Text(schoolName, style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold, color: PdfColors.brown900)),
                         pw.Text(schoolDetails, style: pw.TextStyle(fontSize: 10)),
                       ],
                     ),
                   ),
                ],
              ),
              pw.SizedBox(height: 10),
              pw.Divider(thickness: 1, color: PdfColors.grey300),
              pw.SizedBox(height: 10),
              
              // Title and Month Heading
              pw.Center(
                child: pw.Column(
                  children: [
                    pw.Text('SALARY SLIP', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, decoration: pw.TextDecoration.underline)),
                    pw.SizedBox(height: 4),
                    pw.Text('PAYSLIP FOR THE MONTH OF $monthName $yearName', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ),
              pw.SizedBox(height: 20),

              // Teacher Info
              pw.Text('Employee Name: $teacherName', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 20),

              // Attendance Section
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                color: PdfColors.grey100,
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('ATTENDANCE', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
                  ],
                ),
              ),
              _buildPdfRow('Total Working Days', slip['total_working_days'].toString()),
              _buildPdfRow('Paid Leaves', slip['paid_leaves'].toString()),
              _buildPdfRow('Unpaid Leaves', slip['unpaid_leaves'].toString()),
              pw.SizedBox(height: 20),

              // Earnings Section
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                color: PdfColors.grey100,
                child: pw.Text('EARNINGS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
              ),
              _buildPdfRow('Basic Salary', slip['basic_salary'].toStringAsFixed(2)),
              _buildPdfRow('Incentive (Referred Students × 500)', slip['incentive_amount'].toStringAsFixed(2)),
              _buildPdfTotalRow('Total Earnings', slip['total_earnings'].toStringAsFixed(2)),
              pw.SizedBox(height: 20),

              // Deductions Section
              pw.Container(
                padding: const pw.EdgeInsets.all(8),
                color: PdfColors.grey100,
                child: pw.Text('DEDUCTIONS', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 11)),
              ),
              _buildPdfRow('Advance Money', slip['advance_money'].toStringAsFixed(2)),
              _buildPdfRow('Miscellaneous', slip['miscellaneous'].toStringAsFixed(2)),
              _buildPdfRow('Leave/Absent Deduction', (slip['leave_deduction_amount'] ?? 0).toStringAsFixed(2)),
              if (slip['sandwich_deduction'] != null && slip['sandwich_deduction'] > 0)
                _buildPdfRow('Sandwich Rule Deduction', slip['sandwich_deduction'].toStringAsFixed(2)),
              ...additionalDeductions.map((d) => _buildPdfRow(d['category'], d['amount'].toStringAsFixed(2))),
              _buildPdfTotalRow('Total Deductions', slip['total_deductions'].toStringAsFixed(2)),
              pw.SizedBox(height: 20),

              // Net Pay
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColors.black, width: 1.5),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text('NET PAY', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                    pw.Text('INR ${slip['net_pay'].toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ),

              pw.Spacer(),
              
              // Footer
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                   pw.Column(
                     crossAxisAlignment: pw.CrossAxisAlignment.start,
                     children: [
                        pw.Text('-- This is system generated salary slip --', style: pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
                        pw.Text('-- No signature required --', style: pw.TextStyle(fontSize: 7, color: PdfColors.grey600)),
                     ]
                   ),
                   pw.BarcodeWidget(
                     barcode: pw.Barcode.qrCode(),
                     data: 'SALARY:${slip['id']}:$teacherName:$monthName$yearName',
                     width: 45,
                     height: 45,
                   ),
                ]
              ),
            ],
          );
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final file = File("${output.path}/SalarySlip_${teacherName.replaceAll(' ', '_')}_$monthName.pdf");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  pw.Widget _buildPdfRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4, horizontal: 8),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: 10)),
          pw.Text(value, style: pw.TextStyle(fontSize: 10)),
        ],
      ),
    );
  }

  pw.Widget _buildPdfTotalRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 8, horizontal: 8),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
          pw.Text(value, style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
        ],
      ),
    );
  }

  Future<File> generateFinancialReport({
    required String schoolName,
    required double income,
    required double salaries,
    required double generalExpenses,
    required Map<String, double> categories,
  }) async {
    final pdf = pw.Document();
    final net = income - (salaries + generalExpenses);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return [
            pw.Header(
              level: 0,
              child: pw.Text('INSTITUTIONAL FINANCIAL SUMMARY', 
                style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: PdfColors.brown900)),
            ),
            pw.SizedBox(height: 20),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('Total Income:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    pw.Text('Total Salaries:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    pw.Text('General Expenses:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                    pw.Divider(thickness: 1),
                    pw.Text('NET PROFIT:', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: net >= 0 ? PdfColors.green : PdfColors.red)),
                  ],
                ),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text('INR ${income.toStringAsFixed(2)}'),
                    pw.Text('INR ${salaries.toStringAsFixed(2)}'),
                    pw.Text('INR ${generalExpenses.toStringAsFixed(2)}'),
                    pw.Divider(thickness: 1),
                    pw.Text('INR ${net.toStringAsFixed(2)}', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
                  ],
                ),
              ],
            ),
            pw.SizedBox(height: 40),
            pw.Text('EXPENSE BREAKDOWN', style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold)),
            pw.Divider(),
            ...categories.entries.map((e) => pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 4),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(e.key),
                  pw.Text('INR ${e.value.toStringAsFixed(2)}'),
                ],
              ),
            )),
            pw.SizedBox(height: 60),
            pw.Center(
               child: pw.Text('-- System Generated Financial Analytics --', style: pw.TextStyle(fontSize: 8, color: PdfColors.grey600)),
            ),
          ];
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final file = File("${output.path}/FinancialReport_${DateTime.now().millisecondsSinceEpoch}.pdf");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  Future<File> generateFeeAcknowledgment({
    required String schoolName,
    required String studentName,
    required String className,
    required String parentName,
    required String paymentDate,
    required String paymentMode,
    required String transactionId,
    required double amountPaid,
    required double remainingBalance,
  }) async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Header(
                level: 0,
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(schoolName, style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: PdfColors.brown900)),
                        pw.Text('OFFICIAL FEE ACKNOWLEDGMENT', style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700)),
                      ],
                    ),
                    pw.BarcodeWidget(
                      barcode: pw.Barcode.qrCode(),
                      data: 'FEE:$transactionId:$amountPaid',
                      width: 50,
                      height: 50,
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 30),
              pw.Container(
                padding: const pw.EdgeInsets.all(12),
                decoration: pw.BoxDecoration(color: PdfColors.grey100, borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8))),
                child: pw.Column(
                  children: [
                    _buildLedgerRow('Student Name', studentName),
                    _buildLedgerRow('Class', className),
                    _buildLedgerRow('Parent Name', parentName),
                    _buildLedgerRow('Payment Date', paymentDate),
                    _buildLedgerRow('Payment Mode', paymentMode),
                    _buildLedgerRow('Transaction ID', transactionId.isEmpty ? 'N/A' : transactionId),
                  ],
                ),
              ),
              pw.SizedBox(height: 30),
              pw.TableHelper.fromTextArray(
                headers: ['Description', 'Amount'],
                data: [
                  ['Fee Payment Received', 'INR ${amountPaid.toStringAsFixed(2)}'],
                ],
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                cellAlignments: {0: pw.Alignment.centerLeft, 1: pw.Alignment.centerRight},
              ),
              pw.Divider(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('REMAINING BALANCE:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text('INR ${remainingBalance.toStringAsFixed(2)}', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.red)),
                ],
              ),
              pw.Spacer(),
              pw.Center(
                child: pw.Column(
                  children: [
                    pw.Text('-- System Generated Receipt --', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500)),
                    pw.Text('No manual signature required for digital validation.', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey500)),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );

    final output = await getTemporaryDirectory();
    final file = File("${output.path}/Receipt_$transactionId.pdf");
    await file.writeAsBytes(await pdf.save());
    return file;
  }

  pw.Widget _buildLedgerRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 2),
      child: pw.Row(
        children: [
          pw.SizedBox(width: 100, child: pw.Text(label, style: pw.TextStyle(fontSize: 10, color: PdfColors.grey700))),
          pw.Text(': ', style: const pw.TextStyle(fontSize: 10)),
          pw.Expanded(child: pw.Text(value, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold))),
        ],
      ),
    );
  }
}
