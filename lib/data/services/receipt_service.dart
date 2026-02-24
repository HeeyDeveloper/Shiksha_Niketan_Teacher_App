import 'dart:io';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';
import 'package:intl/intl.dart';

class ReceiptService {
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
              pw.SizedBox(height: 20),
              pw.Divider(),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text('Total Paid:', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                  pw.Text('INR $amount', style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                ],
              ),
              pw.Divider(),
              pw.SizedBox(height: 100),
              pw.Align(alignment: pw.Alignment.centerRight, child: pw.Text('Principal Signature')),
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
}
