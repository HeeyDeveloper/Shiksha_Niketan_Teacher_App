// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../core/utils/responsive_util.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/repositories/hr_lifecycle_repository.dart';

class HrSettingsScreen extends ConsumerStatefulWidget {
  const HrSettingsScreen({super.key});

  @override
  ConsumerState<HrSettingsScreen> createState() => _HrSettingsScreenState();
}

class _HrSettingsScreenState extends ConsumerState<HrSettingsScreen> {
  final _repository = HrLifecycleRepository();

  bool _isLoading = true;
  bool _isSaving = false;

  Map<String, dynamic> _modules = {};
  final _defaultNoticeController = TextEditingController();
  final _roleNoticeController = TextEditingController();
  bool _buyoutEnabled = false;
  final _buyoutFormulaController = TextEditingController();
  final _statusController = TextEditingController();
  final _approvalController = TextEditingController();
  final _employmentController = TextEditingController();
  final _clearanceNameController =
      TextEditingController(text: 'Default Exit Checklist');
  final _clearanceItemsController = TextEditingController();
  final _criteriaController = TextEditingController();
  final _scoreBandController = TextEditingController();
  bool _waEnabled = false;
  bool _waAutoSend = true;
  final _waProviderController = TextEditingController();
  final _waBusinessController = TextEditingController();
  final _waTemplateNameController = TextEditingController();
  final _waTemplateIdController = TextEditingController();
  final _waRetryController = TextEditingController(text: '2');
  List<Map<String, dynamic>> _templates = [];

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  @override
  void dispose() {
    _defaultNoticeController.dispose();
    _roleNoticeController.dispose();
    _buyoutFormulaController.dispose();
    _statusController.dispose();
    _approvalController.dispose();
    _employmentController.dispose();
    _clearanceNameController.dispose();
    _clearanceItemsController.dispose();
    _criteriaController.dispose();
    _scoreBandController.dispose();
    _waProviderController.dispose();
    _waBusinessController.dispose();
    _waTemplateNameController.dispose();
    _waTemplateIdController.dispose();
    _waRetryController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final modules = await _repository.getModuleConfig();
      final resignation = await _repository.getResignationPolicy();
      final statuses = await _repository.getStatusCatalogs();
      final appraisal = await _repository.getAppraisalConfig();
      final whatsapp = await _repository.getWhatsAppConfig();
      final clearance = await _repository.fetchActiveExitClearanceTemplate();
      final templates = await _repository.fetchTemplates();

      if (!mounted) return;
      setState(() {
        _modules = modules;
        _defaultNoticeController.text =
            (resignation['default_notice_period'] ?? 30).toString();
        _roleNoticeController.text = (Map<String, dynamic>.from(
          resignation['role_based_notice_periods'] ?? const {},
        ).entries.map((e) => '${e.key}:${e.value}').join('\n'));
        _buyoutEnabled = resignation['buyout_enabled'] == true;
        _buyoutFormulaController.text =
            (resignation['buyout_formula'] ?? '').toString();
        _statusController.text =
            ((statuses['resignation_statuses'] as List?) ?? const []).join(', ');
        _approvalController.text =
            ((statuses['approval_statuses'] as List?) ?? const []).join(', ');
        _employmentController.text =
            ((statuses['employment_statuses'] as List?) ?? const []).join(', ');
        _clearanceNameController.text =
            (clearance['template_name'] ?? 'Default Exit Checklist').toString();
        _clearanceItemsController.text = ((clearance['items'] as List?) ?? const [])
            .map((item) => (item as Map)['item_name'])
            .join('\n');
        _criteriaController.text = ((appraisal['criteria'] as List?) ?? const [])
            .map((item) {
              final row = Map<String, dynamic>.from(item as Map);
              return '${row['key']}|${row['label']}|${row['max_score']}';
            })
            .join('\n');
        _scoreBandController.text = ((appraisal['score_bands'] as List?) ?? const [])
            .map((item) {
              final row = Map<String, dynamic>.from(item as Map);
              return '${row['min_score']}|${row['increment_pct']}';
            })
            .join('\n');
        _waEnabled = whatsapp['is_enabled'] == true;
        _waAutoSend = whatsapp['auto_send_onboarding'] == true;
        _waProviderController.text = (whatsapp['provider'] ?? '').toString();
        _waBusinessController.text =
            (whatsapp['business_number'] ?? '').toString();
        _waTemplateNameController.text =
            (whatsapp['template_name'] ?? '').toString();
        _waTemplateIdController.text =
            (whatsapp['template_id'] ?? '').toString();
        _waRetryController.text = (whatsapp['retry_count'] ?? 2).toString();
        _templates = templates;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load HR settings: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _saveAll() async {
    setState(() => _isSaving = true);
    try {
      await _repository.saveSystemSetting(
        id: HrLifecycleRepository.modulesSettingId,
        value: _modules,
      );
      await _repository.saveSystemSetting(
        id: HrLifecycleRepository.resignationPolicySettingId,
        value: {
          'default_notice_period':
              int.tryParse(_defaultNoticeController.text.trim()) ?? 30,
          'role_based_notice_periods': _parseRoleMap(_roleNoticeController.text),
          'buyout_enabled': _buyoutEnabled,
          'buyout_formula': _buyoutFormulaController.text.trim(),
        },
      );
      await _repository.saveSystemSetting(
        id: HrLifecycleRepository.statusCatalogsSettingId,
        value: {
          'resignation_statuses': _parseCsv(_statusController.text),
          'approval_statuses': _parseCsv(_approvalController.text),
          'employment_statuses': _parseCsv(_employmentController.text),
        },
      );
      await _repository.saveExitClearanceTemplate(
        templateName: _clearanceNameController.text.trim().isEmpty
            ? 'Default Exit Checklist'
            : _clearanceNameController.text.trim(),
        items: _parseLineList(_clearanceItemsController.text),
      );
      await _repository.saveSystemSetting(
        id: HrLifecycleRepository.appraisalConfigSettingId,
        value: {
          'criteria': _parseCriteria(_criteriaController.text),
          'score_bands': _parseScoreBands(_scoreBandController.text),
        },
      );
      await _repository.saveSystemSetting(
        id: HrLifecycleRepository.whatsappSettingsSettingId,
        value: {
          'is_enabled': _waEnabled,
          'provider': _waProviderController.text.trim(),
          'business_number': _waBusinessController.text.trim(),
          'template_name': _waTemplateNameController.text.trim(),
          'template_id': _waTemplateIdController.text.trim(),
          'retry_count': int.tryParse(_waRetryController.text.trim()) ?? 2,
          'auto_send_onboarding': _waAutoSend,
        },
      );

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('HR settings saved successfully.')),
      );
      await _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to save HR settings: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  Future<void> _showTemplateDialog([Map<String, dynamic>? template]) async {
    final moduleController =
        ValueNotifier<String>((template?['module_key'] ?? 'appointment_letter').toString());
    final nameController =
        TextEditingController(text: (template?['template_name'] ?? '').toString());
    final subjectController =
        TextEditingController(text: (template?['template_subject'] ?? '').toString());
    final headerController =
        TextEditingController(text: (template?['header_text'] ?? '').toString());
    final footerController =
        TextEditingController(text: (template?['footer_text'] ?? '').toString());
    final bodyController =
        TextEditingController(text: (template?['template_body'] ?? '').toString());
    final varsController = TextEditingController(
      text: ((template?['supported_variables'] as List?) ?? const []).join(', '),
    );
    var enabled = template?['is_enabled'] != false;
    var isDefault = template?['is_default'] == true;

    await showDialog<void>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Template Editor', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: ResponsiveUtil.dialogMaxWidth(context, preferred: 520),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ValueListenableBuilder<String>(
                    valueListenable: moduleController,
                    builder: (_, value, __) => DropdownButtonFormField<String>(
                      initialValue: value,
                      items: const [
                        DropdownMenuItem(value: 'appointment_letter', child: Text('Appointment Letter')),
                        DropdownMenuItem(value: 'increment_letter', child: Text('Increment Letter')),
                      ],
                      onChanged: (next) => moduleController.value = next ?? value,
                      decoration: const InputDecoration(labelText: 'Module'),
                    ),
                  ),
                  TextField(controller: nameController, decoration: const InputDecoration(labelText: 'Template Name')),
                  TextField(controller: subjectController, decoration: const InputDecoration(labelText: 'Title')),
                  TextField(controller: headerController, decoration: const InputDecoration(labelText: 'Header')),
                  TextField(controller: footerController, decoration: const InputDecoration(labelText: 'Footer')),
                  TextField(controller: varsController, decoration: const InputDecoration(labelText: 'Variables (comma separated)')),
                  TextField(
                    controller: bodyController,
                    maxLines: 10,
                    decoration: const InputDecoration(labelText: 'Template Body'),
                  ),
                  SwitchListTile(
                    value: enabled,
                    onChanged: (value) => setDialogState(() => enabled = value),
                    title: const Text('Enabled'),
                  ),
                  SwitchListTile(
                    value: isDefault,
                    onChanged: (value) => setDialogState(() => isDefault = value),
                    title: const Text('Default'),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final navigator = Navigator.of(context);
                await _repository.saveTemplate(
                  templateId: template?['id']?.toString(),
                  moduleKey: moduleController.value,
                  templateName: nameController.text.trim(),
                  subject: subjectController.text.trim(),
                  body: bodyController.text.trim(),
                  headerText: headerController.text.trim(),
                  footerText: footerController.text.trim(),
                  supportedVariables: _parseCsv(varsController.text),
                  isEnabled: enabled,
                  isDefault: isDefault,
                );
                if (!mounted) return;
                navigator.pop();
                await _loadData();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    return DefaultTabController(
      length: 5,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: _isSaving 
          ? null 
          : FloatingActionButton.extended(
              onPressed: _saveAll,
              icon: const Icon(Icons.save_rounded),
              label: const Text('Save Settings'),
            ),
        body: Column(
          children: [
            const TabBar(
              isScrollable: true,
              tabs: [
                Tab(text: 'Modules'),
                Tab(text: 'Resignation'),
                Tab(text: 'Templates'),
                Tab(text: 'Appraisal'),
                Tab(text: 'WhatsApp'),
              ],
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _buildModulesTab(),
                  _buildResignationTab(),
                  _buildTemplatesTab(),
                  _buildAppraisalTab(),
                  _buildWhatsAppTab(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModulesTab() {
    final toggles = <MapEntry<String, dynamic>>[
      ..._modules.entries.where((entry) => entry.value is bool),
    ];
    return ListView(
      padding: const EdgeInsets.all(16),
      children: toggles
          .map(
            (entry) => SwitchListTile(
              value: entry.value == true,
              onChanged: (value) => setState(() => _modules[entry.key] = value),
              title: Text(entry.key.replaceAll('_', ' ').toUpperCase()),
            ),
          )
          .toList(),
    );
  }

  Widget _buildResignationTab() {
    return _buildFormList([
      _buildTextField(_defaultNoticeController, 'Default Notice Period (days)'),
      _buildTextField(_roleNoticeController, 'Role Notice Periods', maxLines: 4, helper: 'Format: role:days'),
      SwitchListTile(value: _buyoutEnabled, onChanged: (value) => setState(() => _buyoutEnabled = value), title: const Text('Enable Buyout')),
      _buildTextField(_buyoutFormulaController, 'Buyout Formula'),
      _buildTextField(_statusController, 'Resignation Status Values', helper: 'Comma separated'),
      _buildTextField(_approvalController, 'Approval Status Values', helper: 'Comma separated'),
      _buildTextField(_employmentController, 'Employment Status Values', helper: 'Comma separated'),
      _buildTextField(_clearanceNameController, 'Exit Clearance Template Name'),
      _buildTextField(_clearanceItemsController, 'Exit Clearance Items', maxLines: 6, helper: 'One item per line'),
    ]);
  }

  Widget _buildTemplatesTab() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: ElevatedButton.icon(
            onPressed: () => _showTemplateDialog(),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add Template'),
          ),
        ),
        const SizedBox(height: 12),
        ..._templates.map(
          (template) => Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: ListTile(
              title: Text((template['template_name'] ?? 'Template').toString()),
              subtitle: Text('${template['module_key']} | default=${template['is_default']} | enabled=${template['is_enabled']}'),
              trailing: IconButton(
                icon: const Icon(Icons.edit_rounded),
                onPressed: () => _showTemplateDialog(template),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAppraisalTab() {
    return _buildFormList([
      _buildTextField(_criteriaController, 'Criteria Rows', maxLines: 8, helper: 'Format: key|Label|max_score'),
      _buildTextField(_scoreBandController, 'Score Bands', maxLines: 6, helper: 'Format: min_score|increment_pct'),
    ]);
  }

  Widget _buildWhatsAppTab() {
    return _buildFormList([
      SwitchListTile(value: _waEnabled, onChanged: (value) => setState(() => _waEnabled = value), title: const Text('Enable WhatsApp Onboarding')),
      SwitchListTile(value: _waAutoSend, onChanged: (value) => setState(() => _waAutoSend = value), title: const Text('Auto-send on Staff Creation')),
      _buildTextField(_waProviderController, 'API Provider'),
      _buildTextField(_waBusinessController, 'Business Number'),
      _buildTextField(_waTemplateNameController, 'Template Name'),
      _buildTextField(_waTemplateIdController, 'Template ID'),
      _buildTextField(_waRetryController, 'Retry Count'),
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.whatsappLogs),
          icon: const Icon(Icons.history_rounded),
          label: const Text('Open Message Logs'),
        ),
      ),
    ]);
  }

  Widget _buildFormList(List<Widget> children) {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: children.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, index) => children[index],
    );
  }

  Widget _buildTextField(
    TextEditingController controller,
    String label, {
    int maxLines = 1,
    String? helper,
  }) {
    return TextField(
      controller: controller,
      maxLines: maxLines,
      decoration: InputDecoration(labelText: label, helperText: helper),
    );
  }

  List<String> _parseCsv(String input) {
    return input
        .split(',')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  List<String> _parseLineList(String input) {
    return input
        .split('\n')
        .map((value) => value.trim())
        .where((value) => value.isNotEmpty)
        .toList();
  }

  Map<String, int> _parseRoleMap(String input) {
    final map = <String, int>{};
    for (final line in _parseLineList(input)) {
      final parts = line.split(':');
      if (parts.length == 2) {
        map[parts[0].trim()] = int.tryParse(parts[1].trim()) ?? 30;
      }
    }
    return map;
  }

  List<Map<String, dynamic>> _parseCriteria(String input) {
    return _parseLineList(input).map((line) {
      final parts = line.split('|');
      return {
        'key': parts.isNotEmpty ? parts[0].trim() : 'criteria',
        'label': parts.length > 1 ? parts[1].trim() : line.trim(),
        'max_score': parts.length > 2 ? int.tryParse(parts[2].trim()) ?? 10 : 10,
      };
    }).toList();
  }

  List<Map<String, dynamic>> _parseScoreBands(String input) {
    return _parseLineList(input).map((line) {
      final parts = line.split('|');
      return {
        'min_score': parts.isNotEmpty ? int.tryParse(parts[0].trim()) ?? 0 : 0,
        'increment_pct':
            parts.length > 1 ? double.tryParse(parts[1].trim()) ?? 0 : 0,
      };
    }).toList();
  }
}
