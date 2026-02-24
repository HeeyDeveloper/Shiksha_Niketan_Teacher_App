import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/repositories/salary_slip_repository.dart';
import '../../data/services/pdf_service.dart';

class SalarySlipFormScreen extends StatefulWidget {
  const SalarySlipFormScreen({super.key});

  @override
  State<SalarySlipFormScreen> createState() => _SalarySlipFormScreenState();
}

class _SalarySlipFormScreenState extends State<SalarySlipFormScreen> {
  final _supabase = Supabase.instance.client;
  final _repository = SalarySlipRepository();
  final _pdfService = PdfService();

  String? _selectedTeacherId;
  String? _selectedTeacherName;
  DateTime _startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _endDate = DateTime(DateTime.now().year, DateTime.now().month + 1, 0);

  final _basicSalaryController = TextEditingController(text: '0');
  final _referredStudentsController = TextEditingController(text: '0');
  final _workingDaysController = TextEditingController(text: '30');
  final _paidLeavesController = TextEditingController(text: '0');
  final _unpaidLeavesController = TextEditingController(text: '0');
  final _advanceMoneyController = TextEditingController(text: '0');
  final _miscellaneousController = TextEditingController(text: '0');

  List<AdditionalDeduction> _additionalDeductions = [];
  bool _isLoading = false;

  // Calculated values
  double _incentiveAmount = 0;
  double _leaveDeduction = 0;
  double _totalEarnings = 0;
  double _totalDeductions = 0;
  double _netPay = 0;

  @override
  void initState() {
    super.initState();
    _basicSalaryController.addListener(_calculateResults);
    _referredStudentsController.addListener(_calculateResults);
    _workingDaysController.addListener(_calculateResults);
    _unpaidLeavesController.addListener(_calculateResults);
    _advanceMoneyController.addListener(_calculateResults);
    _miscellaneousController.addListener(_calculateResults);
  }

  void _calculateResults() {
    final basic = double.tryParse(_basicSalaryController.text) ?? 0;
    final referred = int.tryParse(_referredStudentsController.text) ?? 0;
    final workingDays = int.tryParse(_workingDaysController.text) ?? 1;
    final unpaid = int.tryParse(_unpaidLeavesController.text) ?? 0;
    final advance = double.tryParse(_advanceMoneyController.text) ?? 0;
    final misc = double.tryParse(_miscellaneousController.text) ?? 0;

    _incentiveAmount = referred * 500.0;
    final double daily = workingDays > 0 ? basic / workingDays : 0.0;
    _leaveDeduction = daily * unpaid;
    
    _totalEarnings = basic + _incentiveAmount;
    
    double additionalTotal = 0;
    for (var d in _additionalDeductions) {
      additionalTotal += d.amount;
    }
    
    _totalDeductions = advance + misc + _leaveDeduction + additionalTotal;
    _netPay = _totalEarnings - _totalDeductions;

    if (mounted) setState(() {});
  }

  Future<void> _submit() async {
    if (_selectedTeacherId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please select a teacher')));
      return;
    }

    setState(() => _isLoading = true);
    try {
      final slip = SalarySlipModel.calculate(
        employeeId: _selectedTeacherId!,
        startDate: _startDate,
        endDate: _endDate,
        basicSalary: double.parse(_basicSalaryController.text),
        referredStudents: int.parse(_referredStudentsController.text),
        totalWorkingDays: int.parse(_workingDaysController.text),
        paidLeaves: int.parse(_paidLeavesController.text),
        unpaidLeaves: int.parse(_unpaidLeavesController.text),
        advanceMoney: double.parse(_advanceMoneyController.text),
        miscellaneous: double.parse(_miscellaneousController.text),
        additionalDeductions: _additionalDeductions,
      );

      await _repository.saveSalarySlip(slip);
      
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Salary Slip Saved Successfully!'), backgroundColor: Colors.green));
        _showExportDialog(slip);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showExportDialog(SalarySlipModel slip) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Slip Generated'),
        content: const Text('Would you like to download the PDF now?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Later')),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              final file = await _pdfService.generateSalarySlip(
                slip: slip.toJson()..['salary_additional_deductions'] = _additionalDeductions.map((e) => {'category': e.category, 'amount': e.amount}).toList(),
                teacherName: _selectedTeacherName!,
                schoolName: 'SHIKSHA NIKETAN',
                schoolDetails: 'CAMPUS ADDRESS, CONTACT INFO',
              );
              await Share.shareXFiles([XFile(file.path)], text: 'Salary Slip - $_selectedTeacherName');
            },
            child: const Text('Download PDF'),
          ),
        ],
      ),
    );
  }

  void _addAdditionalDeduction() {
    final catController = TextEditingController();
    final amtController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Deduction'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: catController, decoration: const InputDecoration(labelText: 'Category')),
            TextField(controller: amtController, decoration: const InputDecoration(labelText: 'Amount'), keyboardType: TextInputType.number),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (catController.text.isNotEmpty && amtController.text.isNotEmpty) {
                setState(() {
                  _additionalDeductions.add(AdditionalDeduction(
                    category: catController.text,
                    amount: double.parse(amtController.text),
                  ));
                });
                _calculateResults();
                Navigator.pop(context);
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;
    final monthHeading = DateFormat('MMMM yyyy').format(_startDate).toUpperCase();

    return Scaffold(
      appBar: AppBar(title: Text('Generate Salary Slip', style: GoogleFonts.outfit())),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Text('PAYSLIP FOR THE MONTH OF $monthHeading', 
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            const SizedBox(height: 20),
            
            // Teacher Selection
            _buildTeacherDropdown(),
            const SizedBox(height: 20),
            
            _buildSectionHeader('ATTENDANCE'),
            _buildRow([
              _buildField(_workingDaysController, 'Total Work Days', isInt: true),
              _buildField(_paidLeavesController, 'Paid Leaves', isInt: true),
              _buildField(_unpaidLeavesController, 'Unpaid Leaves', isInt: true),
            ]),
            
            const SizedBox(height: 20),
            _buildSectionHeader('EARNINGS'),
            _buildRow([
              _buildField(_basicSalaryController, 'Basic Salary'),
              _buildField(_referredStudentsController, 'Referred Students', isInt: true),
            ]),
            _buildStaticValue('Incentive Amount', '₹${_incentiveAmount.toStringAsFixed(2)}'),
            
            const SizedBox(height: 20),
            _buildSectionHeader('DEDUCTIONS'),
            _buildRow([
              _buildField(_advanceMoneyController, 'Advance Money'),
              _buildField(_miscellaneousController, 'Miscellaneous'),
            ]),
            _buildStaticValue('Leave Deduction', '₹${_leaveDeduction.toStringAsFixed(2)}'),
            
            const SizedBox(height: 10),
            _buildAdditionalDeductions(),
            
            const Divider(height: 40),
            _buildSummaryRow('TOTAL EARNINGS', _totalEarnings),
            _buildSummaryRow('TOTAL DEDUCTIONS', _totalDeductions),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: primaryColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: primaryColor),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('NET PAY', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18)),
                  Text('₹${_netPay.toStringAsFixed(2)}', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18, color: primaryColor)),
                ],
              ),
            ),
            const SizedBox(height: 40),
            SizedBox(
              width: double.infinity,
              height: 56,
              child: ElevatedButton(
                onPressed: _isLoading ? null : _submit,
                style: ElevatedButton.styleFrom(backgroundColor: primaryColor, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
                child: _isLoading ? const CircularProgressIndicator(color: Colors.white) : const Text('SAVE & GENERATE SLIP', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTeacherDropdown() {
    return FutureBuilder(
      future: _supabase.from('profiles').select().neq('role', 'admin'),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const LinearProgressIndicator();
        final teachers = snapshot.data as List;
        return DropdownButtonFormField<String>(
          value: _selectedTeacherId,
          decoration: const InputDecoration(labelText: 'Select Teacher', border: OutlineInputBorder()),
          items: teachers.map((t) => DropdownMenuItem(value: t['id'].toString(), child: Text(t['full_name'] ?? 'Unknown'))).toList(),
          onChanged: (v) async {
            setState(() {
              _selectedTeacherId = v;
              _selectedTeacherName = teachers.firstWhere((t) => t['id'] == v)['full_name'];
              _isLoading = true;
            });

            // Rule 6: Auto-fetch calculated data from salaries table
            try {
              final monthYearStr = DateFormat('yyyy-MM-01').format(_startDate);
              final salary = await _supabase.from('salaries')
                  .select()
                  .eq('user_id', v!)
                  .eq('month_year', monthYearStr)
                  .maybeSingle();

              if (salary != null) {
                final metadata = salary['metadata'] as Map<String, dynamic>? ?? {};
                _basicSalaryController.text = salary['base_salary'].toString();
                _unpaidLeavesController.text = metadata['absent_days']?.toString() ?? '0';
                _workingDaysController.text = DateTime(_startDate.year, _startDate.month + 1, 0).day.toString();
                
                // Add sandwich rule as a custom deduction if it exists
                final sandwichDeduct = metadata['absent_deductions_applied']?.toDouble() ?? 0.0;
                if (sandwichDeduct > 0) {
                   _additionalDeductions.removeWhere((d) => d.category == 'Rule 6 Absences');
                   _additionalDeductions.add(AdditionalDeduction(category: 'Rule 6 Absences', amount: sandwichDeduct));
                }

                // Feature 2: Phone Usage Penalty
                final phonePenalty = metadata['phone_penalty_applied']?.toDouble() ?? 0.0;
                if (phonePenalty > 0) {
                   _additionalDeductions.removeWhere((d) => d.category == 'Phone Usage Penalty');
                   _additionalDeductions.add(AdditionalDeduction(category: 'Phone Usage Penalty', amount: phonePenalty));
                }

                // Add Adjustments from approved appeals
                final adjustment = (salary['adjustment_amount'] as num?)?.toDouble() ?? 0.0;
                if (adjustment > 0) {
                   _additionalDeductions.removeWhere((d) => d.category == 'Appeal Refund');
                   _additionalDeductions.add(AdditionalDeduction(category: 'Appeal Refund', amount: -adjustment)); // Negative for refund (earning)
                }
              }
            } catch (e) {
              debugPrint('Auto-fetch failed: $e');
            } finally {
              setState(() => _isLoading = false);
              _calculateResults();
            }
          },
        );
      },
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 14, color: Colors.white54)),
    );
  }

  Widget _buildField(TextEditingController controller, String label, {bool isInt = false}) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        ),
      ),
    );
  }

  Widget _buildRow(List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(children: children),
    );
  }

  Widget _buildStaticValue(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Colors.white38)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _buildAdditionalDeductions() {
    return Column(
      children: [
        ..._additionalDeductions.map((d) => ListTile(
          title: Text(d.category),
          trailing: Text('₹${d.amount}'),
          onLongPress: () => setState(() => _additionalDeductions.remove(d)),
        )),
        TextButton.icon(onPressed: _addAdditionalDeduction, icon: const Icon(Icons.add), label: const Text('Add Custom Deduction')),
      ],
    );
  }

  Widget _buildSummaryRow(String label, double amount) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: GoogleFonts.outfit(fontSize: 14)),
          Text('₹${amount.toStringAsFixed(2)}', style: GoogleFonts.outfit(fontSize: 14, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }
}
