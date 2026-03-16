import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/repositories/hr_lifecycle_repository.dart';

class HrManagementScreen extends StatefulWidget {
  const HrManagementScreen({
    super.key,
    this.showAppBar = true,
    this.initialStaffId,
  });

  final bool showAppBar;
  final String? initialStaffId;

  @override
  State<HrManagementScreen> createState() => _HrManagementScreenState();
}

class _HrManagementScreenState extends State<HrManagementScreen> {
  final _repository = HrLifecycleRepository();

  bool _isLoading = true;
  bool _isSaving = false;
  List<Map<String, dynamic>> _staff = [];
  String? _selectedStaffId;
  Map<String, dynamic>? _profileBundle;
  List<Map<String, dynamic>> _documents = [];
  List<Map<String, dynamic>> _logs = [];
  List<Map<String, dynamic>> _resignations = [];
  List<Map<String, dynamic>> _clearanceItems = [];
  List<Map<String, dynamic>> _appraisals = [];
  List<Map<String, dynamic>> _increments = [];
  Map<String, dynamic> _modules = {};
  Map<String, dynamic> _statusCatalogs = {};
  Map<String, dynamic> _appraisalConfig = {};

  final _designationController = TextEditingController();
  final _probationController = TextEditingController(text: '6');
  final _noticeController = TextEditingController(text: '30');
  final _managerController = TextEditingController();
  String _employmentStatus = 'active';

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _designationController.dispose();
    _probationController.dispose();
    _noticeController.dispose();
    _managerController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    setState(() => _isLoading = true);
    try {
      final staff = await _repository.fetchStaffDirectory();
      final modules = await _repository.getModuleConfig();
      final statuses = await _repository.getStatusCatalogs();
      final appraisalConfig = await _repository.getAppraisalConfig();
      final selected = widget.initialStaffId ??
          (staff.isNotEmpty ? staff.first['id'].toString() : null);

      if (!mounted) return;
      setState(() {
        _staff = staff;
        _modules = modules;
        _statusCatalogs = statuses;
        _appraisalConfig = appraisalConfig;
        _selectedStaffId = selected;
      });

      if (selected != null) {
        await _loadSelectedStaff(selected);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load HR workspace: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadSelectedStaff(String staffId) async {
    setState(() => _isLoading = true);
    try {
      final bundle = await _repository.fetchStaffProfileBundle(staffId);
      final docs = await _repository.fetchStaffDocuments(staffId);
      final logs = await _repository.fetchCommunicationLogs(staffId: staffId);
      final resignations = await _repository.fetchResignations(staffId: staffId);
      final appraisals = await _repository.fetchAppraisals(staffId: staffId);
      final increments = await _repository.fetchIncrementHistory(staffId);
      final latestResignation =
          resignations.isNotEmpty ? resignations.first : null;
      final clearanceItems = latestResignation == null
          ? <Map<String, dynamic>>[]
          : await _repository.fetchExitClearanceItems(
              latestResignation['id'].toString(),
            );

      final hrProfile = Map<String, dynamic>.from(
        bundle['hr_profile'] ?? const {},
      );

      if (!mounted) return;
      setState(() {
        _selectedStaffId = staffId;
        _profileBundle = bundle;
        _documents = docs;
        _logs = logs;
        _resignations = resignations;
        _clearanceItems = clearanceItems;
        _appraisals = appraisals;
        _increments = increments;
        _designationController.text =
            (hrProfile['official_designation'] ?? '').toString();
        _probationController.text =
            (hrProfile['probation_period_months'] ?? 6).toString();
        _noticeController.text =
            (hrProfile['notice_period_days'] ?? 30).toString();
        _managerController.text =
            (hrProfile['reporting_manager'] ?? '').toString();
        _employmentStatus =
            (hrProfile['employment_status'] ?? 'active').toString();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load staff lifecycle data: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveProfile() async {
    if (_selectedStaffId == null) return;
    setState(() => _isSaving = true);
    try {
      await _repository.saveStaffHrProfile(
        staffId: _selectedStaffId!,
        designation: _designationController.text.trim(),
        probationMonths: int.tryParse(_probationController.text.trim()) ?? 6,
        noticePeriodDays: int.tryParse(_noticeController.text.trim()) ?? 30,
        employmentStatus: _employmentStatus,
        reportingManager: _managerController.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('HR profile updated.')),
      );
      await _loadSelectedStaff(_selectedStaffId!);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update HR profile: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _generateAppointmentLetter({required bool sendWhatsApp}) async {
    if (_selectedStaffId == null) return;
    setState(() => _isSaving = true);
    try {
      await _repository.generateAppointmentLetter(
        staffId: _selectedStaffId!,
        sendWhatsApp: sendWhatsApp,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            sendWhatsApp
                ? 'Appointment letter generated and onboarding message queued.'
                : 'Appointment letter generated successfully.',
          ),
        ),
      );
      await _loadSelectedStaff(_selectedStaffId!);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to generate appointment letter: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _showResignationDialog() async {
    if (_selectedStaffId == null) return;

    final reasonController = TextEditingController();
    final commentsController = TextEditingController();
    DateTime preferredDate = DateTime.now().add(const Duration(days: 30));
    PlatformFile? pickedFile;

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Submit Resignation', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: reasonController,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Resignation Reason'),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Preferred Last Working Date'),
                  subtitle: Text(preferredDate.toIso8601String().split('T')[0]),
                  trailing: const Icon(Icons.calendar_today_rounded),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: context,
                      initialDate: preferredDate,
                      firstDate: DateTime(2020),
                      lastDate: DateTime(2100),
                    );
                    if (picked != null) {
                      setDialogState(() => preferredDate = picked);
                    }
                  },
                ),
                TextField(
                  controller: commentsController,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Optional Comments'),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final result = await FilePicker.platform.pickFiles(
                      allowMultiple: false,
                      withData: true,
                    );
                    if (result != null && result.files.isNotEmpty) {
                      setDialogState(() => pickedFile = result.files.single);
                    }
                  },
                  icon: const Icon(Icons.attach_file_rounded),
                  label: Text(
                    pickedFile == null
                        ? 'Upload Supporting Document'
                        : pickedFile!.name,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                await _repository.submitResignation(
                  staffId: _selectedStaffId!,
                  reason: reasonController.text.trim(),
                  preferredLastWorkingDate: preferredDate,
                  comments: commentsController.text.trim(),
                  supportingFile: pickedFile?.path != null ? File(pickedFile!.path!) : null,
                  supportingBytes: pickedFile?.bytes,
                  supportingFileName: pickedFile?.name,
                );
                if (!mounted) return;
                navigator.pop();
                await _loadSelectedStaff(_selectedStaffId!);
              },
              child: const Text('Submit'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showAppraisalDialog() async {
    if (_selectedStaffId == null) return;
    final criteria = ((_appraisalConfig['criteria'] as List?) ?? const [])
        .cast<dynamic>()
        .map((item) => Map<String, dynamic>.from(item as Map))
        .toList();
    final scoreControllers = {
      for (final item in criteria)
        item['key'].toString(): TextEditingController(text: '0'),
    };
    final remarksController = TextEditingController();
    DateTime startDate = DateTime(DateTime.now().year, DateTime.now().month, 1);
    DateTime endDate = DateTime.now();

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('New Appraisal', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ...criteria.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: TextField(
                        controller: scoreControllers[item['key']],
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText:
                              '${item['label']} (max ${item['max_score']})',
                        ),
                      ),
                    ),
                  ),
                  TextField(
                    controller: remarksController,
                    maxLines: 4,
                    decoration: const InputDecoration(labelText: 'Reviewer Remarks'),
                  ),
                  const SizedBox(height: 12),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Period Start'),
                    subtitle: Text(startDate.toIso8601String().split('T')[0]),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: startDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setDialogState(() => startDate = picked);
                      }
                    },
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Period End'),
                    subtitle: Text(endDate.toIso8601String().split('T')[0]),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: endDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setDialogState(() => endDate = picked);
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final rows = criteria.map((item) {
                  final score = double.tryParse(
                        scoreControllers[item['key']]?.text ?? '0',
                      ) ??
                      0;
                  return {
                    'key': item['key'],
                    'label': item['label'],
                    'score': score,
                    'max_score': item['max_score'],
                  };
                }).toList();
                final navigator = Navigator.of(context);
                await _repository.saveAppraisal(
                  staffId: _selectedStaffId!,
                  startDate: startDate,
                  endDate: endDate,
                  criteriaScores: rows,
                  remarks: remarksController.text.trim(),
                );
                if (!mounted) return;
                navigator.pop();
                await _loadSelectedStaff(_selectedStaffId!);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOverviewTab() {
    if (_profileBundle == null) return const SizedBox.shrink();
    final hrProfile = Map<String, dynamic>.from(
      _profileBundle!['hr_profile'] ?? const {},
    );
    final employmentStatuses =
        ((_statusCatalogs['employment_statuses'] as List?) ?? const ['active'])
            .cast<dynamic>()
            .map((item) => item.toString())
            .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            title: Text(
              (_profileBundle!['full_name'] ?? 'Staff').toString(),
              style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              '${_profileBundle!['employee_id'] ?? 'N/A'} | ${_profileBundle!['role'] ?? 'staff'} | ${_profileBundle!['phone'] ?? 'No phone'}',
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(controller: _designationController, decoration: const InputDecoration(labelText: 'Official Designation')),
        const SizedBox(height: 12),
        TextField(controller: _probationController, decoration: const InputDecoration(labelText: 'Probation Months')),
        const SizedBox(height: 12),
        TextField(controller: _noticeController, decoration: const InputDecoration(labelText: 'Notice Period Days')),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey(_employmentStatus),
          initialValue: employmentStatuses.contains(_employmentStatus)
              ? _employmentStatus
              : employmentStatuses.first,
          items: employmentStatuses
              .map((value) => DropdownMenuItem(value: value, child: Text(value)))
              .toList(),
          onChanged: (value) => setState(() => _employmentStatus = value ?? _employmentStatus),
          decoration: const InputDecoration(labelText: 'Employment Status'),
        ),
        const SizedBox(height: 12),
        TextField(controller: _managerController, decoration: const InputDecoration(labelText: 'Reporting Manager')),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            ElevatedButton.icon(
              onPressed: _isSaving ? null : _saveProfile,
              icon: const Icon(Icons.save_rounded),
              label: const Text('Save HR Profile'),
            ),
            ElevatedButton.icon(
              onPressed: _modules['appointment_letter_automation'] == true && !_isSaving
                  ? () => _generateAppointmentLetter(sendWhatsApp: false)
                  : null,
              icon: const Icon(Icons.picture_as_pdf_rounded),
              label: const Text('Generate Appointment Letter'),
            ),
            ElevatedButton.icon(
              onPressed: _modules['whatsapp_onboarding'] == true && !_isSaving
                  ? () => _generateAppointmentLetter(sendWhatsApp: true)
                  : null,
              icon: const Icon(Icons.send_rounded),
              label: const Text('Send WhatsApp Onboarding'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Card(
          child: ListTile(
            title: const Text('Onboarding Status'),
            subtitle: Text(
              '${hrProfile['onboarding_status'] ?? 'draft'} | Last sent: ${hrProfile['last_onboarding_sent_at'] ?? 'Never'}',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildResignationTab() {
    final latest = _resignations.isNotEmpty ? _resignations.first : null;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ElevatedButton.icon(
            onPressed: _modules['resignation_management'] == true
                ? _showResignationDialog
                : null,
            icon: const Icon(Icons.exit_to_app_rounded),
            label: const Text('Submit Resignation'),
          ),
        ),
        const SizedBox(height: 12),
        if (latest != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Latest Resignation', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),
                  Text('Status: ${latest['resignation_status']}'),
                  Text('Approval: ${latest['approval_status']}'),
                  Text('Request Date: ${latest['request_date'] ?? 'N/A'}'),
                  Text('Notice Period: ${latest['notice_period_days'] ?? 'N/A'} days'),
                  Text('Preferred Last Working Date: ${latest['preferred_last_working_date'] ?? 'N/A'}'),
                  Text('Reason: ${latest['resignation_reason'] ?? 'N/A'}'),
                  Text('HR Remarks: ${latest['hr_remarks'] ?? 'N/A'}'),
                ],
              ),
            ),
          ),
        if (_clearanceItems.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Exit Clearance Checklist', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ..._clearanceItems.map(
            (item) => CheckboxListTile(
              value: (item['item_status'] ?? 'pending') == 'completed',
              onChanged: (value) async {
                await _repository.updateExitClearanceItem(
                  itemId: item['id'].toString(),
                  status: value == true ? 'completed' : 'pending',
                );
                if (_selectedStaffId != null) {
                  await _loadSelectedStaff(_selectedStaffId!);
                }
              },
              title: Text((item['item_name'] ?? 'Checklist Item').toString()),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAppraisalTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: ElevatedButton.icon(
            onPressed: _modules['appraisal_management'] == true
                ? _showAppraisalDialog
                : null,
            icon: const Icon(Icons.trending_up_rounded),
            label: const Text('Create Appraisal'),
          ),
        ),
        const SizedBox(height: 12),
        ..._appraisals.map(
          (appraisal) => Card(
            child: ListTile(
              title: Text(
                'Score ${(appraisal['total_score'] ?? 0)} / ${(appraisal['max_score'] ?? 0)}',
              ),
              subtitle: Text(
                'Recommended Increment: ${(appraisal['recommended_increment_pct'] ?? 0)}% | '
                'Effective: ${appraisal['effective_date'] ?? 'N/A'} | '
                'Status: ${appraisal['approval_status'] ?? 'pending'}',
              ),
              trailing: (appraisal['approval_status'] ?? 'pending') == 'approved'
                  ? const Icon(Icons.check_circle_rounded, color: Colors.green)
                  : IconButton(
                      icon: const Icon(Icons.approval_rounded),
                      onPressed: () async {
                        await _repository.approveAppraisalAndIncrement(
                          appraisal['id'].toString(),
                        );
                        if (_selectedStaffId != null) {
                          await _loadSelectedStaff(_selectedStaffId!);
                        }
                      },
                    ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text('Increment History', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        const SizedBox(height: 8),
        ..._increments.map(
          (item) => Card(
            child: ListTile(
              title: Text(
                'New Salary: ${item['new_salary'] ?? 'N/A'}',
                style: GoogleFonts.outfit(fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                'Previous: ${item['previous_salary'] ?? 'N/A'} | '
                'Increment: ${item['increment_percent'] ?? 0}% | '
                'Effective: ${item['effective_date'] ?? 'N/A'}',
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildDocumentsTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: _documents.isEmpty
          ? const [ListTile(title: Text('No official documents available.'))]
          : _documents
              .map(
                (doc) => Card(
                  child: ListTile(
                    title: Text((doc['title'] ?? 'Document').toString()),
                    subtitle: Text(
                      '${doc['document_type'] ?? 'document'}\n${doc['public_url'] ?? ''}',
                    ),
                    isThreeLine: true,
                  ),
                ),
              )
              .toList(),
    );
  }

  Widget _buildCommunicationTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: _logs.isEmpty
          ? const [ListTile(title: Text('No communication history available.'))]
          : _logs
              .map(
                (log) => Card(
                  child: ListTile(
                    title: Text(
                      '${log['template_name'] ?? 'Template'} (${log['message_status'] ?? 'pending'})',
                    ),
                    subtitle: Text(
                      'Template ID: ${log['template_id'] ?? 'N/A'}\n'
                      'Delivered: ${log['delivery_timestamp'] ?? log['created_at'] ?? 'N/A'}\n'
                      'Phone: ${log['phone_number'] ?? 'N/A'}',
                    ),
                    isThreeLine: true,
                  ),
                ),
              )
              .toList(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return _isLoading
        ? const Center(child: CircularProgressIndicator())
        : _staff.isEmpty
            ? const Center(child: Text('No staff records found.'))
            : DefaultTabController(
                length: 5,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: DropdownButtonFormField<String>(
                        key: ValueKey(_selectedStaffId),
                        initialValue: _selectedStaffId,
                        items: _staff
                            .map(
                              (staff) => DropdownMenuItem(
                                value: staff['id'].toString(),
                                child: Text((staff['full_name'] ?? 'Staff').toString()),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            _loadSelectedStaff(value);
                          }
                        },
                        decoration: const InputDecoration(
                          labelText: 'Select Staff Member',
                        ),
                      ),
                    ),
                    const TabBar(
                      isScrollable: true,
                      tabs: [
                        Tab(text: 'Profile'),
                        Tab(text: 'Resignation'),
                        Tab(text: 'Appraisals'),
                        Tab(text: 'Documents'),
                        Tab(text: 'Communication'),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Expanded(
                      child: TabBarView(
                        children: [
                          _buildOverviewTab(),
                          _buildResignationTab(),
                          _buildAppraisalTab(),
                          _buildDocumentsTab(),
                          _buildCommunicationTab(),
                        ],
                      ),
                    ),
                  ],
                ),
              );
  }
}
