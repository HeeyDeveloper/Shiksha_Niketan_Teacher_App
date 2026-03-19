// ignore_for_file: use_build_context_synchronously, unawaited_futures

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/school_constants.dart';
import '../../data/repositories/audit_log_repository.dart';
import '../../data/services/access_control_service.dart';
import 'fee_structure_templates_screen.dart';

class ChargesPanelScreen extends StatefulWidget {
  final bool showAppBar;
  const ChargesPanelScreen({super.key, this.showAppBar = true});

  @override
  State<ChargesPanelScreen> createState() => _ChargesPanelScreenState();
}

class _ChargesPanelScreenState extends State<ChargesPanelScreen> with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  late TabController _tabController;

  // Class Fee Controllers
  final _tuitionController = TextEditingController();
  final _annualController = TextEditingController();
  final _readmissionController = TextEditingController();
  final _bookController = TextEditingController();
  final _registrationController = TextEditingController();
  final _admissionController = TextEditingController();
  String _selectedClass = SchoolConstants.defaultClasses.first;

  // Transport Controllers
  final _locNameController = TextEditingController();
  final _locFeeController = TextEditingController();

  // Global Item Controllers
  final _itemPriceController = TextEditingController();

  final List<String> _classes = List.from(SchoolConstants.defaultClasses);

  bool get _canEditAssetCharges => _access.currentUserCanEdit('Asset & Charges');
  bool get _canDeleteAssetCharges => _access.currentUserCanDelete('Asset & Charges');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _tuitionController.dispose();
    _annualController.dispose();
    _readmissionController.dispose();
    _bookController.dispose();
    _registrationController.dispose();
    _admissionController.dispose();
    _locNameController.dispose();
    _locFeeController.dispose();
    _itemPriceController.dispose();
    super.dispose();
  }

  Future<void> _logAction(String actionType, String module, String? recordId, String oldVal, String newVal) async {
    try {
      await AuditLogRepository().logAction(
        actionType: actionType,
        moduleName: module,
        recordId: recordId,
        oldValue: oldVal,
        newValue: newVal,
      );
    } catch (_) {}
  }

  Future<void> _updateClassFee() async {
    if (!_canEditAssetCharges) return;
    try {
      final activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).single();
      final ayId = activeYear['id'];

      final existing = await _supabase.from('class_fee_config')
          .select()
          .eq('academic_year_id', ayId)
          .eq('class_name', _selectedClass)
          .maybeSingle();

      final tuition = double.tryParse(_tuitionController.text) ?? 0;
      final annual = double.tryParse(_annualController.text) ?? 0;
      final readmission = double.tryParse(_readmissionController.text) ?? 0;
      final books = double.tryParse(_bookController.text) ?? 0;
      final registration = double.tryParse(_registrationController.text) ?? 0;
      final admission = double.tryParse(_admissionController.text) ?? 0;

      final data = {
        'monthly_tuition': tuition,
        'annual_charge': annual,
        'readmission_charge': readmission,
        'book_charge': books,
        'registration_charge': registration,
        'admission_fee': admission,
        'updated_at': DateTime.now().toIso8601String(),
      };

      if (existing != null) {
        await _supabase.from('class_fee_config').update(data).eq('id', existing['id']);
        _logAction('UPDATE_CLASS_FEE', 'CHARGES_PANEL', existing['id'].toString(), existing.toString(), data.toString());
      } else {
        final res = await _supabase.from('class_fee_config').insert({
          ...data,
          'academic_year_id': ayId,
          'class_name': _selectedClass,
        }).select('id').single();
        _logAction('CREATE_CLASS_FEE', 'CHARGES_PANEL', res['id'].toString(), 'NEW', data.toString());
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Class fees updated!'), backgroundColor: Colors.green));
        setState(() {
          _tuitionController.clear(); 
          _annualController.clear(); 
          _readmissionController.clear();
          _bookController.clear();
          _registrationController.clear(); 
          _admissionController.clear();
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _addTransportLocation() async {
    if (!_canEditAssetCharges) return;
    if (_locNameController.text.isEmpty) return;
    try {
      final res = await _supabase.from('transport_locations').insert({
        'location_name': _locNameController.text,
        'monthly_fee': double.tryParse(_locFeeController.text) ?? 0,
      }).select('id').single();
      _logAction('CREATE_TRANSPORT_LOCATION', 'CHARGES_PANEL', res['id'].toString(), 'NEW', '${_locNameController.text}: ${_locFeeController.text}');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Location added!'), backgroundColor: Colors.green));
        setState(() {
          _locNameController.clear();
          _locFeeController.clear();
        });
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _confirmAndDelete({
    required String title,
    required String content,
    required String table,
    required String id,
    String? logLabel,
    Map<String, dynamic>? softDeleteMap,
  }) async {
    if (!_canDeleteAssetCharges) return;
    bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Text(content, style: GoogleFonts.outfit()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        if (softDeleteMap != null) {
          await _supabase.from(table).update(softDeleteMap).eq('id', id);
        } else {
          await _supabase.from(table).delete().eq('id', id);
        }
        
        if (logLabel != null) _logAction('DELETE_RECORD', 'CHARGES_PANEL', id, 'SOFT_OR_HARD_DELETE', logLabel);
        if (mounted) {
          setState(() {}); // Force UI refresh after deletion
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('$title deleted successfully'), backgroundColor: Colors.orange),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Delete failed: $e'), backgroundColor: Colors.red),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final bodyContent = Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
          ),
        ),
        child: TabBarView(
          controller: _tabController,
          children: [
            _buildClassFeeTab(primaryColor),
            _buildTransportTab(primaryColor),
            _buildGlobalItemsTab(primaryColor),
            _buildCustomCategoriesTab(primaryColor),
            const FeeStructureTemplatesScreen(showAppBar: false),
          ],
        ),
      );

    return Column(
      children: [
        TabBar(
          controller: _tabController,
          isScrollable: true,
          labelStyle: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 13),
          indicatorColor: primaryColor,
          labelColor: primaryColor,
          unselectedLabelColor: Colors.white38,
          tabs: const [
            Tab(text: 'Class Fees'),
            Tab(text: 'Transport'),
            Tab(text: 'Global Items'),
            Tab(text: 'Custom Categories'),
            Tab(text: 'Templates'),
          ],
        ),
        Expanded(child: bodyContent),
      ],
    );
  }

  // ─── CLASS FEES TAB ───────────────────────────────────────────────────────

  Widget _buildClassFeeTab(Color primaryColor) {
    return Column(
      children: [
        _buildConfigHeader(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DropdownButtonFormField<String>(
                initialValue: _selectedClass,
                dropdownColor: const Color(0xFF3A1204),
                style: GoogleFonts.outfit(color: Colors.white),
                items: _classes.map((c) => DropdownMenuItem(value: c, child: Text(c, style: GoogleFonts.outfit(color: Colors.white)))).toList(),
                onChanged: (v) => setState(() => _selectedClass = v!),
                decoration: InputDecoration(
                  labelText: 'Academic Class',
                  labelStyle: GoogleFonts.outfit(color: Colors.white70),
                  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Colors.white10)),
                ),
              ),
              const SizedBox(height: 16),
              Text('Monthly & Annual', style: GoogleFonts.outfit(fontSize: 12, color: Colors.white54, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _buildTextField(_tuitionController, 'Tuition (₹)', Icons.money)),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(child: _buildTextField(_annualController, 'Annual (₹)', Icons.calendar_today)),
                            const SizedBox(width: 8),
                            Expanded(child: _buildTextField(_readmissionController, 'Re-adm (₹)', Icons.restart_alt)),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: _buildTextField(_bookController, 'Books (₹)', Icons.menu_book_rounded)),
              ]),
              const SizedBox(height: 16),
              Text('One-Time Charges', style: GoogleFonts.outfit(fontSize: 12, color: Colors.white54, fontWeight: FontWeight.w600)),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _buildTextField(_registrationController, 'Registration (₹)', Icons.app_registration)),
                const SizedBox(width: 12),
                Expanded(child: _buildTextField(_admissionController, 'Admission Fee (₹)', Icons.how_to_reg)),
              ]),
              const SizedBox(height: 24),
              _buildActionButton('APPLY CLASS CONFIG', _updateClassFee, primaryColor),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Standard class fee configs ──────────────────────────────
                StreamBuilder(
                  stream: _supabase.from('class_fee_config').stream(primaryKey: ['id']),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) {
                      return const Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    );
                    }
                    final all = snapshot.data as List<Map<String, dynamic>>;
                    final configs = all.where((c) => c['status'] != 'inactive').toList();
                    if (configs.isEmpty) {
                      return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      child: Text('No class fees configured yet.', style: GoogleFonts.outfit(color: Colors.white54)),
                    );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: configs.length,
                      itemBuilder: (context, index) {
                        final c = configs[index];
                        return _buildDataCard(
                          title: c['class_name'],
                          subtitle: 'Monthly: ₹${c['monthly_tuition']} | Annual: ₹${c['annual_charge']} | Re-adm: ₹${c['readmission_charge']}\nBooks: ₹${c['book_charge']} | Registration: ₹${c['registration_charge'] ?? 0} | Admission: ₹${c['admission_fee'] ?? 0}',
                          onEdit: () => _editClassFeeFromCard(c),
                          onDelete: () => _confirmAndDelete(
                            title: 'Class Fee: ${c['class_name']}',
                            content: 'Are you sure you want to delete the fee configuration for ${c['class_name']}?',
                            table: 'class_fee_config',
                            id: c['id'],
                            logLabel: 'Class Fee Config',
                            softDeleteMap: {'status': 'inactive'},
                          ),
                        );
                      },
                    );
                  },
                ),

                // ── Extra (custom) charges per class ────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Extra Charges', style: GoogleFonts.outfit(
                        fontSize: 13, fontWeight: FontWeight.w700, color: primaryColor,
                      )),
                      if (_canEditAssetCharges)
                        TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: primaryColor),
                          icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                          label: Text('Add Charge', style: GoogleFonts.outfit(fontWeight: FontWeight.w600)),
                          onPressed: _showAddClassFeeExtraDialog,
                        ),
                    ],
                  ),
                ),
                StreamBuilder(
                  stream: _supabase.from('class_fee_extras').stream(primaryKey: ['id']),
                  builder: (context, snapshot) {
                    if (!snapshot.hasData) return const SizedBox();
                    final all = snapshot.data as List<Map<String, dynamic>>;
                    final extras = all.where((e) => e['class_name'] == _selectedClass && e['status'] != 'inactive').toList();
                    if (extras.isEmpty) {
                      return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Text(
                        'No extra charges for $_selectedClass yet. Tap "Add Charge" above.',
                        style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12),
                      ),
                    );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: extras.length,
                      itemBuilder: (context, index) {
                        final e = extras[index];
                        final typeLabel = (e['charge_type'] ?? 'one_time') == 'monthly' ? 'Monthly' : 'One-Time';
                        return _buildDataCard(
                          title: e['charge_name'],
                          subtitle: '₹${e['amount']} | $typeLabel | Class: ${e['class_name']}',
                          onEdit: () => _showEditClassFeeExtraDialog(e),
                          onDelete: () => _confirmAndDelete(
                            title: 'Extra Charge: ${e['charge_name']}',
                            content: 'Are you sure you want to delete this extra charge?',
                            table: 'class_fee_extras',
                            id: e['id'],
                            logLabel: 'Class Fee Extra',
                            softDeleteMap: {'status': 'inactive'},
                          ),
                        );
                      },
                    );
                  },
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _editClassFeeFromCard(Map<String, dynamic> config) {
    if (!_canEditAssetCharges) return;
    setState(() {
      _selectedClass = config['class_name'];
      _tuitionController.text = (config['monthly_tuition'] ?? 0).toString();
      _annualController.text = (config['annual_charge'] ?? 0).toString();
      _readmissionController.text = (config['readmission_charge'] ?? 0).toString();
      _bookController.text = (config['book_charge'] ?? 0).toString();
      _registrationController.text = (config['registration_charge'] ?? 0).toString();
      _admissionController.text = (config['admission_fee'] ?? 0).toString();
    });
    _tabController.animateTo(0);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('Editing ${config['class_name']} — modify fields above and tap APPLY', style: GoogleFonts.outfit()),
      backgroundColor: Colors.blueGrey,
      duration: const Duration(seconds: 4),
    ));
  }

  // ─── TRANSPORT TAB ────────────────────────────────────────────────────────

  Widget _buildTransportTab(Color primaryColor) {
    return Column(
      children: [
        _buildConfigHeader(
          child: Column(
            children: [
              _buildTextField(_locNameController, 'Location Name', Icons.map_outlined),
              const SizedBox(height: 16),
              _buildTextField(_locFeeController, 'Monthly Fee (₹)', Icons.currency_rupee),
              const SizedBox(height: 24),
              _buildActionButton('ADD TRANSPORT LOCATION', _addTransportLocation, primaryColor),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder(
            stream: _supabase.from('transport_locations').stream(primaryKey: ['id']),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final all = snapshot.data as List<Map<String, dynamic>>;
              final locs = all.where((l) => l['status'] != 'inactive').toList();
              if (locs.isEmpty) return Center(child: Text('No transport locations yet.', style: GoogleFonts.outfit()));
              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: locs.length,
                itemBuilder: (context, index) {
                  final l = locs[index];
                  return _buildDataCard(
                    title: l['location_name'],
                    subtitle: 'Monthly Fee: ₹${l['monthly_fee']}',
                    onEdit: () => _editTransportLocation(l),
                    onDelete: () => _confirmAndDelete(
                      title: 'Transport: ${l['location_name']}',
                      content: 'Are you sure you want to delete this transport location?',
                      table: 'transport_locations',
                      id: l['id'],
                      logLabel: 'Transport Location',
                      softDeleteMap: {'status': 'inactive'},
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _editTransportLocation(Map<String, dynamic> loc) {
    if (!_canEditAssetCharges) return;
    final nameCtrl = TextEditingController(text: loc['location_name']);
    final feeCtrl = TextEditingController(text: loc['monthly_fee'].toString());
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Edit Transport Location', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Location Name')),
            const SizedBox(height: 16),
            TextField(controller: feeCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly Fee (₹)')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final newFee = double.tryParse(feeCtrl.text) ?? 0;
              await _supabase.from('transport_locations').update({
                'location_name': nameCtrl.text, 'monthly_fee': newFee,
              }).eq('id', loc['id']);
              _logAction('UPDATE_TRANSPORT_LOCATION', 'CHARGES_PANEL', loc['id'].toString(), loc.toString(), 'Fee: $newFee');
              if (mounted) Navigator.pop(context);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  // ─── GLOBAL ITEMS TAB ─────────────────────────────────────────────────────

  Widget _buildGlobalItemsTab(Color primaryColor) {
    return Column(
      children: [
        _buildConfigHeader(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Global Items', style: GoogleFonts.outfit(
                fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white,
              )),
              if (_canEditAssetCharges)
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text('Add Item', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
                  onPressed: () => _showAddGlobalItemDialog(primaryColor),
                ),
            ],
          ),
        ),
        // ── Items List ──────────────────────────────────────────────────────
        Expanded(
          child: StreamBuilder(
            stream: _supabase.from('global_items').stream(primaryKey: ['id']),
            builder: (context, snapshot) {
              if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
              final all = snapshot.data as List<Map<String, dynamic>>;
              final items = all.where((i) => i['status'] != 'inactive').toList();
              if (items.isEmpty) {
                return Center(
                child: Text('No global items yet. Tap "Add Item" to create one.', style: GoogleFonts.outfit(color: Colors.white54)),
              );
              }
              return ListView.builder(
                padding: const EdgeInsets.all(20),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return _buildDataCard(
                    title: item['item_name'],
                    subtitle: 'Price: ₹${item['price']} | Auto-assign: ${item['auto_assign'] == true ? 'Yes' : 'No'}',
                    onEdit: () => _editGlobalItem(item),
                    onDelete: () => _confirmAndDelete(
                      title: 'Global Item: ${item['item_name']}',
                      content: 'Are you sure you want to delete this item?',
                      table: 'global_items',
                      id: item['id'],
                      logLabel: 'Global Item',
                      softDeleteMap: {'status': 'inactive'},
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  void _editGlobalItem(Map<String, dynamic> item) {
    if (!_canEditAssetCharges) return;
    _itemPriceController.text = item['price'].toString();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Edit ${item['item_name']} Price', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: _itemPriceController,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'New Price (₹)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final newPrice = double.tryParse(_itemPriceController.text) ?? 0;
              await _supabase.from('global_items').update({'price': newPrice}).eq('id', item['id']);
              _logAction('UPDATE_GLOBAL_ITEM', 'CHARGES_PANEL', item['id'].toString(), item.toString(), 'Price: $newPrice');
              if (mounted) Navigator.pop(context);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  // ─── ADD GLOBAL ITEM ───────────────────────────────────────────────────────

  Future<void> _showAddGlobalItemDialog(Color primaryColor) async {
    if (!_canEditAssetCharges) return;
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    bool autoAssign = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Add Global Item', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Item Name', prefixIcon: Icon(Icons.label_outline)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Price (₹)', prefixIcon: Icon(Icons.currency_rupee)),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('Auto-assign to new students', style: GoogleFonts.outfit(fontSize: 13)),
                value: autoAssign,
                activeThumbColor: primaryColor,
                onChanged: (v) => setDlg(() => autoAssign = v),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: primaryColor, foregroundColor: Colors.black),
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final price = double.tryParse(priceCtrl.text) ?? 0;
                try {
                  final itemName = nameCtrl.text.trim();
                  // Check if the item already exists (possibly as 'inactive')
                  final existing = await _supabase
                      .from('global_items')
                      .select('id')
                      .eq('item_name', itemName)
                      .maybeSingle();

                  if (existing != null) {
                    // It exists, so revive it by setting status back to active
                    await _supabase.from('global_items').update({
                      'price': price,
                      'auto_assign': autoAssign,
                      'status': 'active', // Revive it!
                    }).eq('id', existing['id']);
                  } else {
                    // Brand new item
                    await _supabase.from('global_items').insert({
                      'item_name': itemName,
                      'price': price,
                      'auto_assign': autoAssign,
                    });
                  }
                  
                  _logAction('CREATE_OR_REVIVE_GLOBAL_ITEM', 'CHARGES_PANEL', (existing?['id'] ?? itemName).toString(), 'ITEM', '$itemName: $price');
                  if (context.mounted) {
                    Navigator.pop(context); // Close dialog using main context
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Global item added!'), backgroundColor: Colors.green),
                    );
                    setState(() {}); // Force UI refresh
                  }
                } catch (e) {
                  if (context.mounted) {
                    Navigator.pop(context); // Close dialog on error too
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Failed to add item: $e'), backgroundColor: Colors.red),
                    );
                  }
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── ADD / EDIT CLASS FEE EXTRAS ──────────────────────────────────────────

  Future<void> _showAddClassFeeExtraDialog() async {
    if (!_canEditAssetCharges) return;
    final nameCtrl = TextEditingController();
    final amountCtrl = TextEditingController();
    String chargeType = 'one_time';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Add Extra Charge — $_selectedClass', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Charge Name', prefixIcon: Icon(Icons.label_outline)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (₹)', prefixIcon: Icon(Icons.currency_rupee)),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: chargeType,
                decoration: const InputDecoration(labelText: 'Charge Type'),
                items: const [
                  DropdownMenuItem(value: 'one_time', child: Text('One-Time')),
                  DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                ],
                onChanged: (v) => setDlg(() => chargeType = v!),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                final amount = double.tryParse(amountCtrl.text) ?? 0;
                final res = await _supabase.from('class_fee_extras').insert({
                  'class_name': _selectedClass,
                  'charge_name': nameCtrl.text.trim(),
                  'amount': amount,
                  'charge_type': chargeType,
                }).select('id').single();
                _logAction('CREATE_CLASS_FEE_EXTRA', 'CHARGES_PANEL', res['id'].toString(), 'NEW', '${nameCtrl.text.trim()}: $amount');
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Extra charge added to $_selectedClass!'), backgroundColor: Colors.green),
                );
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditClassFeeExtraDialog(Map<String, dynamic> extra) async {
    if (!_canEditAssetCharges) return;
    final nameCtrl = TextEditingController(text: extra['charge_name']);
    final amountCtrl = TextEditingController(text: extra['amount'].toString());
    String chargeType = extra['charge_type'] ?? 'one_time';

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Edit Extra Charge', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Charge Name', prefixIcon: Icon(Icons.label_outline)),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Amount (₹)', prefixIcon: Icon(Icons.currency_rupee)),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: chargeType,
                decoration: const InputDecoration(labelText: 'Charge Type'),
                items: const [
                  DropdownMenuItem(value: 'one_time', child: Text('One-Time')),
                  DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                ],
                onChanged: (v) => setDlg(() => chargeType = v!),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final amount = double.tryParse(amountCtrl.text) ?? 0;
                await _supabase.from('class_fee_extras').update({
                  'charge_name': nameCtrl.text.trim(),
                  'amount': amount,
                  'charge_type': chargeType,
                }).eq('id', extra['id']);
                await AuditLogRepository().logAction(
                  actionType: 'UPDATE',
                  moduleName: 'CLASS_FEE_EXTRAS',
                  recordId: extra['id'].toString(),
                  reason: 'Updated ${extra['charge_name']} to ${nameCtrl.text.trim()}',
                  oldValue: extra,
                  newValue: {
                    'charge_name': nameCtrl.text.trim(),
                    'amount': amount,
                    'charge_type': chargeType,
                  },
                );
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── CUSTOM CATEGORIES TAB ────────────────────────────────────────────────

  Widget _buildCustomCategoriesTab(Color primaryColor) {
    return StreamBuilder(
      stream: _supabase.from('fee_categories').stream(primaryKey: ['id']).eq('status', 'active'),
      builder: (context, snapshot) {
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        final categories = snapshot.data as List<Map<String, dynamic>>;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            // Add new category
            Container(
              padding: const EdgeInsets.all(20),
              margin: const EdgeInsets.only(bottom: 20),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 16)],
                border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Create New Category', style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white)),
                  const SizedBox(height: 4),
                  Text('e.g. Lab Fees, Sports Club, Library', style: GoogleFonts.outfit(fontSize: 12, color: Colors.white54)),
                  const SizedBox(height: 12),
                  _buildActionButton('+ NEW CHARGE CATEGORY', () => _showAddCategoryDialog(), primaryColor),
                ],
              ),
            ),
            if (categories.isEmpty)
              Center(child: Padding(
                padding: const EdgeInsets.all(32),
                child: Text('No custom categories yet.\nCreate one above.', style: GoogleFonts.outfit(color: Colors.white38), textAlign: TextAlign.center),
              ))
            else
              ...categories.map((cat) => _buildCategoryCard(cat, primaryColor)),
          ],
        );
      },
    );
  }

  Widget _buildCategoryCard(Map<String, dynamic> cat, Color primaryColor) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: Column(
        children: [
          ListTile(
            title: Text(cat['name'], style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white, fontSize: 16)),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_canEditAssetCharges)
                  IconButton(
                    icon: const Icon(Icons.add_circle_outline, color: Colors.greenAccent, size: 22),
                    tooltip: 'Add item',
                    onPressed: () => _showAddItemDialog(cat),
                  ),
                if (_canDeleteAssetCharges)
                  IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20),
                    tooltip: 'Delete category',
                      onPressed: () => _confirmAndDelete(
                        title: 'Category: ${cat['name']}',
                        content: 'Are you sure you want to delete this category? (It will be marked as inactive)',
                        table: 'fee_categories',
                        id: cat['id'],
                        logLabel: 'Fee Category',
                        softDeleteMap: {'status': 'inactive'},
                      ),
                    ),
                ],
              ),
            ),
            StreamBuilder(
              stream: _supabase.from('fee_category_items').stream(primaryKey: ['id'])
                  .eq('category_id', cat['id']),
              builder: (context, snapshot) {
                if (!snapshot.hasData) return const Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator());
                final items = (snapshot.data as List<Map<String, dynamic>>).where((i) => i['status'] == 'active').toList();
                if (items.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: Text('No items yet — tap + to add.', style: GoogleFonts.outfit(color: Colors.white24, fontSize: 12)),
                  );
                }
                return Column(
                  children: items.map((item) => Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: ListTile(
                        dense: true,
                        title: Text(item['item_name'], style: GoogleFonts.outfit(color: Colors.white70, fontWeight: FontWeight.w600, fontSize: 13)),
                        subtitle: Text('₹${item['amount']}  |  Auto-assign: ${item['auto_assign'] == true ? '✓' : '✗'}', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 11)),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_canEditAssetCharges)
                              IconButton(
                                icon: const Icon(Icons.edit_outlined, size: 16, color: Colors.white38),
                                onPressed: () => _showEditItemDialog(item),
                              ),
                            if (_canDeleteAssetCharges)
                              IconButton(
                                icon: const Icon(Icons.delete_outline, size: 16, color: Colors.redAccent),
                                onPressed: () => _confirmAndDelete(
                                  title: 'Item: ${item['item_name']}',
                                  content: 'Are you sure you want to delete this item? (It will be marked as inactive)',
                                  table: 'fee_category_items',
                                  id: item['id'],
                                  logLabel: 'Fee Category Item',
                                  softDeleteMap: {'status': 'inactive'},
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                )).toList(),
              );
            },
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }

  void _showAddCategoryDialog() {
    if (!_canEditAssetCharges) return;
    final nameCtrl = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('New Charge Category', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(labelText: 'Category Name', hintText: 'e.g. Lab Fees, Sports Club'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              try {
                final catName = nameCtrl.text.trim();
                // Check if the category already exists (possibly as 'inactive')
                final existing = await _supabase
                    .from('fee_categories')
                    .select('id')
                    .eq('name', catName)
                    .maybeSingle();

                if (existing != null) {
                  // It exists, revive it
                  await _supabase.from('fee_categories').update({
                    'status': 'active',
                  }).eq('id', existing['id']);
                } else {
                  // Brand new category
                  await _supabase.from('fee_categories').insert({'name': catName});
                }

                if (mounted) {
                  Navigator.pop(context);
                  setState(() {}); // Force UI refresh after insertion
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Category created!'), backgroundColor: Colors.green));
                }
              } catch (e) {
                if (mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to create category: $e'), backgroundColor: Colors.red));
                }
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showAddItemDialog(Map<String, dynamic> category) {
    if (!_canEditAssetCharges) return;
    final nameCtrl = TextEditingController();
    final priceCtrl = TextEditingController();
    bool autoAssign = false;
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Add Item to ${category['name']}', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Item Name')),
              const SizedBox(height: 12),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹)')),
              const SizedBox(height: 8),
              SwitchListTile(
                title: Text('Auto-assign to new students', style: GoogleFonts.outfit(fontSize: 13)),
                value: autoAssign,
                onChanged: (v) => setS(() => autoAssign = v),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (nameCtrl.text.trim().isEmpty) return;
                await _supabase.from('fee_category_items').insert({
                  'category_id': category['id'],
                  'item_name': nameCtrl.text.trim(),
                  'amount': double.tryParse(priceCtrl.text) ?? 0,
                  'auto_assign': autoAssign,
                });
                if (mounted) Navigator.pop(context);
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditItemDialog(Map<String, dynamic> item) {
    if (!_canEditAssetCharges) return;
    final nameCtrl = TextEditingController(text: item['item_name']);
    final priceCtrl = TextEditingController(text: item['amount'].toString());
    bool autoAssign = item['auto_assign'] == true;
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setS) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Edit Item', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Item Name')),
              const SizedBox(height: 12),
              TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹)')),
              const SizedBox(height: 8),
              SwitchListTile(
                title: Text('Auto-assign to new students', style: GoogleFonts.outfit(fontSize: 13)),
                value: autoAssign,
                onChanged: (v) => setS(() => autoAssign = v),
                contentPadding: EdgeInsets.zero,
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                await _supabase.from('fee_category_items').update({
                  'item_name': nameCtrl.text.trim(),
                  'amount': double.tryParse(priceCtrl.text) ?? 0,
                  'auto_assign': autoAssign,
                }).eq('id', item['id']);
                if (mounted) Navigator.pop(context);
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── SHARED UI HELPERS ────────────────────────────────────────────────────

  Widget _buildConfigHeader({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      margin: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 20)],
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: child,
    );
  }

  Widget _buildTextField(TextEditingController controller, String label, IconData icon) {
    return TextField(
      controller: controller,
      keyboardType: label.contains('₹') ? TextInputType.number : TextInputType.text,
      style: GoogleFonts.outfit(color: Colors.white),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: GoogleFonts.outfit(fontSize: 14, color: Colors.white70),
        hintStyle: GoogleFonts.outfit(color: Colors.white24),
        prefixIcon: Icon(icon, color: Colors.white54, size: 20),
        filled: true,
        fillColor: Colors.white.withValues(alpha: 0.05),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Colors.orangeAccent, width: 2),
        ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      ),
    );
  }

  Widget _buildActionButton(String label, VoidCallback onPressed, Color color) {
    if (!_canEditAssetCharges) return const SizedBox.shrink();
    return SizedBox(
      width: double.infinity,
      height: 50,
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        child: Text(label, style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
    );
  }

  Widget _buildDataCard({required String title, required String subtitle, Widget? trailing, VoidCallback? onEdit, VoidCallback? onDelete}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
      ),
      child: ListTile(
        title: Text(title, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        subtitle: Text(subtitle, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12)),
        isThreeLine: subtitle.contains('\n'),
        trailing: trailing ?? Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_canEditAssetCharges && onEdit != null)
              IconButton(icon: const Icon(Icons.edit_outlined, color: Colors.white54, size: 20), tooltip: 'Edit', onPressed: onEdit),
            if (_canDeleteAssetCharges && onDelete != null)
              IconButton(icon: const Icon(Icons.delete_outline, color: Colors.redAccent, size: 20), tooltip: 'Delete', onPressed: onDelete),
          ],
        ),
      ),
    );
  }
}
