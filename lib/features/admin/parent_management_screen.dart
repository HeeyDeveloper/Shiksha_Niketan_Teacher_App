// ignore_for_file: use_build_context_synchronously, unawaited_futures, curly_braces_in_flow_control_structures

import 'dart:io';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/school_constants.dart';
import '../../data/services/parent_import_service.dart';
import '../../data/services/access_control_service.dart';

class ParentManagementScreen extends StatefulWidget {
  final bool showAppBar;
  final String? initialSearchQuery;
  
  const ParentManagementScreen({super.key, this.showAppBar = true, this.initialSearchQuery});

  @override
  State<ParentManagementScreen> createState() => _ParentManagementScreenState();
}

class _ParentManagementScreenState extends State<ParentManagementScreen> {
  final _supabase = Supabase.instance.client;
  final _access = AccessControlService();
  
  // Egress Optimization (Stage 2)
  bool _isLoading = false;
  List<Map<String, dynamic>> _items = [];
  int _page = 0;
  final int _pageSize = 50;
  Timer? _debounce;
  String? _activeYearId;

  // Search and Filter State
  final _searchController = TextEditingController();
  final _admissionSearchController = TextEditingController();
  String _selectedClass = 'All Classes';

  bool get _canEditStudents => _access.currentUserCanEdit('Students');
  bool get _canDeleteStudents => _access.currentUserCanDelete('Students');

  @override
  void initState() {
    super.initState();
    if (widget.initialSearchQuery != null) {
      _searchController.text = widget.initialSearchQuery!;
    }
    unawaited(_primePermissions());
    _initData();
  }

  Future<void> _primePermissions() async {
    try {
      await _access.getCurrentUserRole();
      if (!_access.hasCachedPermissions) {
        await _access.initializePermissions();
      }
      if (mounted) {
        setState(() {});
      }
    } catch (e) {
      debugPrint('ParentManagementScreen permission prime failed: $e');
    }
  }

  Future<void> _initData() async {
    try {
      final yearRes = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
      if (yearRes != null) {
        _activeYearId = yearRes['id'];
        _fetchPage(0);
      }
    } catch (e) {
      debugPrint('Error finding active year: $e');
    }
  }

  Future<void> _fetchPage(int page) async {
    if (_activeYearId == null) return;
    if (page == 0) {
      if (mounted) setState(() => _isLoading = true);
    }

    try {
      final res = await _supabase.rpc('rpc_get_parent_list', params: {
        'p_academic_year_id': _activeYearId,
        'p_class_name': _selectedClass,
        'p_search_query': _searchController.text,
        'p_admission_query': _admissionSearchController.text,
        'p_limit': _pageSize,
        'p_offset': page * _pageSize,
      });

      final newItems = List<Map<String, dynamic>>.from(res as List);

      if (mounted) {
        setState(() {
          if (page == 0) _items = newItems;
          else _items.addAll(newItems);
          _page = page;
        });
      }
    } catch (e) {
      debugPrint('Error fetching parents: $e');
    } finally {
      if (mounted && page == 0) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String _) {
    if (_debounce?.isActive ?? false) _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () {
      if (!mounted) return;
      _fetchPage(0);
    });
  }

  Future<void> _refresh() async => _fetchPage(0);

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _admissionSearchController.dispose();
    super.dispose();
  }


  Future<void> _handleCsvImport() async {
    if (!_canEditStudents) return;
    FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
    );
    
    if (result == null) return;
    
    final file = File(result.files.single.path!);
    
    if (!mounted) return;

    // Show a loading snackbar
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
            SizedBox(width: 16),
            Text('Importing parents...'),
          ],
        ),
        duration: Duration(seconds: 2),
      ),
    );

    try {
      final resultCount = await ParentImportService().importParentsFromCsv(file);
      await _fetchPage(0); // Trigger immediate update after import
      final insertedCount = resultCount['inserted'] ?? 0;
      final updatedCount = resultCount['updated'] ?? 0;
      final totalCount = insertedCount + updatedCount;
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        
        unawaited(showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1A1210),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                Icon(totalCount > 0 ? Icons.check_circle : Icons.info, 
                     color: totalCount > 0 ? Colors.green : Colors.orange),
                const SizedBox(width: 8),
                Text(totalCount > 0 ? 'Upload Successful' : 'Upload Status', 
                     style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
              ],
            ),
            content: Text(
              totalCount > 0 
                ? 'Import completed!\n\n• New Parents Added: $insertedCount\n• Existing Parents Updated: $updatedCount'
                : 'No new or existing parents found in the file, or upload was cancelled.',
              style: GoogleFonts.outfit(color: Colors.white70),
            ),
            actions: [
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: Colors.black,
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK', style: TextStyle(fontWeight: FontWeight.bold)),
              ),
            ],
          ),
        ));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        unawaited(showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1A1210),
            title: Row(
              children: [
                const Icon(Icons.error, color: Colors.red),
                const SizedBox(width: 8),
                Text('Upload Failed', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
              ],
            ),
            content: Text(e.toString(), style: GoogleFonts.outfit(color: Colors.redAccent)),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('OK', style: TextStyle(color: Colors.white)),
              ),
            ],
          ),
        ));
      }
    }
  }
  Future<void> _deleteParent(String parentId, String parentName, int studentCount) async {
    if (!_canDeleteStudents) return;
    unawaited(showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1210),
        title: Text('Delete Parent?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          studentCount > 0 
            ? 'This will completely delete "$parentName" and their $studentCount linked student(s) from the database.\n\nThis action cannot be undone.'
            : 'This will completely delete "$parentName" from the database. This action cannot be undone.',
          style: GoogleFonts.outfit(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
            onPressed: () {
              Navigator.pop(ctx, true);
              _executeDeleteParent(parentId, parentName, studentCount);
            },
            child: const Text('Delete'),
          ),
        ],
      ),
    ));
  }

  Future<void> _executeDeleteParent(String parentId, String parentName, int studentCount) async {
    if (!_canDeleteStudents) return;
    if (!mounted) return;
    
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Deleting Parent and records...')));

    try {
      // 1. Fetch Students
      final students = await _supabase.from('students').select('id').eq('parent_id', parentId);
      
      for (var s in students) {
        final studentId = s['id'];
        
        // 2. Comprehensive Cleanup for each student (Order matters for foreign keys)
        // a. Inventory transactions and allocations
        final allocations = await _supabase.from('student_material_allocations').select('allocation_id').eq('student_id', studentId);
        for (var a in allocations) {
           await _supabase.from('material_transactions').delete().eq('reference_id', a['allocation_id']);
        }
        await _supabase.from('student_material_allocations').delete().eq('student_id', studentId);
        
        // b. Financial records
        await _supabase.from('fee_payments').delete().eq('student_id', studentId);
        await _supabase.from('fee_invoices').delete().eq('student_id', studentId);
        
        // c. Academic and core student data
        await _supabase.from('student_academic_records').delete().eq('student_id', studentId);
        await _supabase.from('students').delete().eq('id', studentId);
      }
      
      // 3. Finally delete parent
      await _supabase.from('parents').delete().eq('id', parentId);
      
      _fetchPage(0); // Pulse UI refresh
      
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Success: Parent and all related records deleted.', style: TextStyle(color: Colors.white)), 
          backgroundColor: Colors.green
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        unawaited(showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1A1210),
            title: const Text('Deletion Error', style: TextStyle(color: Colors.redAccent)),
            content: Text('Could not delete parent. Some records might be locked or have dependencies.\n\nDetails: $e', 
                         style: const TextStyle(color: Colors.white70)),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('OK', style: TextStyle(color: Colors.white))),
            ],
          ),
        ));
      }
    }
  }

  Future<void> _unlinkStudent(String studentId, String studentName) async {
    if (!_canEditStudents) return;
    unawaited(showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1A1210),
        title: Text('Unlink Student?', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
        content: Text(
          'Are you sure you want to unlink "$studentName" from this parent record? This will NOT delete the student from the database.',
          style: GoogleFonts.outfit(color: Colors.white70),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel', style: TextStyle(color: Colors.white70))),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.orangeAccent, foregroundColor: Colors.black),
            onPressed: () {
              Navigator.pop(ctx, true);
              _executeUnlinkStudent(studentId, studentName);
            },
            child: const Text('Unlink', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    ));
  }

  Future<void> _executeUnlinkStudent(String studentId, String studentName) async {
    if (!_canEditStudents) return;
    try {
      await _supabase.from('students').update({'parent_id': null}).eq('id', studentId);
      _fetchPage(0); // Trigger immediate update after unlinking
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Student unlinked successfully'), backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unlink failed: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _showLinkStudentDialog(String parentId) async {
    if (!_canEditStudents) return;
    final searchController = TextEditingController();
    List<Map<String, dynamic>> students = [];
    bool isLoading = false;

    unawaited(showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1A1210),
            title: Text('Link Existing Student', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: searchController,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      hintText: 'Search Name / Admission No',
                      hintStyle: const TextStyle(color: Colors.white24),
                      prefixIcon: const Icon(Icons.search, color: Colors.white54),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.05),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                    onChanged: (val) async {
                      if (val.length < 2) {
                        if (context.mounted) setDialogState(() => students = []);
                        return;
                      }
                      if (context.mounted) setDialogState(() => isLoading = true);
                      final results = await _supabase
                          .from('students')
                          .select('id, full_name, admission_no')
                          .or('full_name.ilike.%$val%,admission_no.ilike.%$val%')
                          .filter('parent_id', 'is', null) // Only show unlinked students
                          .limit(5);
                      if (context.mounted) {
                        setDialogState(() {
                          students = List<Map<String, dynamic>>.from(results);
                          isLoading = false;
                        });
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  if (isLoading) const CircularProgressIndicator(),
                  if (!isLoading && students.isEmpty && searchController.text.length >= 2)
                    const Text('No unlinked students found', style: TextStyle(color: Colors.white54)),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.4),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: students.length,
                      itemBuilder: (context, index) {
                        final s = students[index];
                        return ListTile(
                          title: Text(s['full_name'], style: const TextStyle(color: Colors.white)),
                          subtitle: Text('ADM: ${s['admission_no']}', style: const TextStyle(color: Colors.white54)),
                          trailing: IconButton(
                            icon: const Icon(Icons.link_rounded, color: Colors.greenAccent),
                            onPressed: () async {
                              await _supabase.from('students').update({'parent_id': parentId}).eq('id', s['id']);
                              _fetchPage(0); // Immediate UI update
                              if (context.mounted) Navigator.pop(context);
                              if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Student linked!'), backgroundColor: Colors.green));
                            },
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        }
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: widget.showAppBar 
          ? AppBar(
              title: Text('Parent Management', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
            )
          : null,
      body: _activeYearId == null 
        ? const Center(child: CircularProgressIndicator())
        : RefreshIndicator(
            onRefresh: _refresh,
            child: Column(
              children: [
                _buildActionHeader(primaryColor),
                _buildFilterBar(primaryColor),
                Expanded(
                  child: _isLoading && _items.isEmpty
                    ? const Center(child: CircularProgressIndicator())
                    : _items.isEmpty
                      ? Center(
                          child: Text('No parents found matching the current filters.',
                            style: GoogleFonts.outfit(color: Colors.white54, fontSize: 16)),
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                          itemCount: _items.length + (_items.length >= _pageSize ? 1 : 0),
                          itemBuilder: (context, index) {
                            if (index == _items.length) {
                              return Center(
                                child: TextButton(
                                  onPressed: () => _fetchPage(_page + 1),
                                  child: Text('Load More Parents', style: GoogleFonts.outfit(color: primaryColor)),
                                ),
                              );
                            }
                            
                            final data = _items[index];
                            return _ParentCard(
                              parentData: data, 
                              primaryColor: primaryColor,
                              canEditStudents: _canEditStudents,
                              canDeleteStudents: _canDeleteStudents,
                              onDeleteParent: _deleteParent,
                              onUnlinkStudent: _unlinkStudent,
                              onLinkStudent: _showLinkStudentDialog,
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
      floatingActionButton: _canEditStudents
          ? FloatingActionButton.extended(
              onPressed: _handleCsvImport,
              backgroundColor: primaryColor,
              icon: const Icon(Icons.upload_file_rounded, color: Colors.white),
              label: Text('Import Parents', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
            )
          : null,
    );
  }

  Widget _buildActionHeader(Color primaryColor) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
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
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(20),
          bottomRight: Radius.circular(20),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Upload Parent Data',
            style: GoogleFonts.outfit(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: 0.2), // Semi-transparent
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  icon: const Icon(Icons.download_rounded, size: 20),
                  label: Text('Get CSV Template', style: GoogleFonts.outfit(fontWeight: FontWeight.w600)),
                  onPressed: () async => await ParentImportService().downloadTemplate(),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xFF9C3F16), // Lightest shade of new gradient
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  icon: const Icon(Icons.upload_file_rounded, size: 20),
                  label: Text('Upload Parent Data', style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
                  onPressed: _canEditStudents ? _handleCsvImport : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(Color primaryColor) {
    final List<String> availableClasses = ['All Classes', ...SchoolConstants.defaultClasses];

    return Padding(
      padding: const EdgeInsets.all(24.0),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  style: const TextStyle(color: Colors.white),
                  decoration: InputDecoration(
                    labelText: 'Search Source Parent',
                    hintText: 'Parent Name / Phone',
                    prefixIcon: const Icon(Icons.search, color: Colors.white54),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                  ),
                  onChanged: _onSearchChanged,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: _selectedClass,
                  dropdownColor: const Color(0xFF1A1210),
                  style: const TextStyle(color: Colors.white),
                  items: availableClasses.map((cls) {
                    return DropdownMenuItem(value: cls, child: Text(cls, style: GoogleFonts.outfit()));
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedClass = val);
                      _fetchPage(0);
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Filter by Student Class',
                    prefixIcon: const Icon(Icons.class_outlined, color: Colors.white54),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _admissionSearchController,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              labelText: 'Search by Student Profile',
              hintText: 'Student Name / Admission No.',
              prefixIcon: const Icon(Icons.perm_identity_rounded, color: Colors.white54),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.05),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
            ),
            onChanged: _onSearchChanged,
          ),
        ],
      ),
    );
  }
}

class _ParentCard extends StatelessWidget {
  final Map<String, dynamic> parentData;
  final Color primaryColor;
  final bool canEditStudents;
  final bool canDeleteStudents;
  final Function(String, String, int) onDeleteParent;
  final Function(String, String) onUnlinkStudent;
  final Function(String) onLinkStudent;

  const _ParentCard({
    required this.parentData, 
    required this.primaryColor,
    required this.canEditStudents,
    required this.canDeleteStudents,
    required this.onDeleteParent,
    required this.onUnlinkStudent,
    required this.onLinkStudent,
  });

  @override
  Widget build(BuildContext context) {
    final parent = parentData['parent'] as Map<String, dynamic>;
    final students = parentData['students'] as List<dynamic>;

    final parentName = parent['parent_name'] ?? 'Unknown Parent';
    final parentPhone = parent['phone_number'] ?? 'No Phone';
    final parentEmail = parent['email'] ?? 'No Email attached';

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: Colors.transparent, // Background managed by Container gradient
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF3A1204), Color(0xFF4B230D)],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: primaryColor.withValues(alpha: 0.1),
                  child: Icon(Icons.family_restroom_rounded, color: primaryColor),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        parent['father_name'] ?? parent['parent_name'] ?? 'Unknown Parent', 
                        style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18, color: Colors.white)
                      ),
                      if (parent['mother_name'] != null && (parent['mother_name'] as String).isNotEmpty)
                        Text(
                          'Mother: ${parent['mother_name']}', 
                          style: GoogleFonts.outfit(fontSize: 13, color: Colors.white70)
                        ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(Icons.phone_android_rounded, size: 14, color: Colors.white54),
                          const SizedBox(width: 4),
                          Text(parentPhone, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13)),
                          const SizedBox(width: 12),
                          const Icon(Icons.email_outlined, size: 14, color: Colors.white54),
                          const SizedBox(width: 4),
                          Expanded(child: Text(parentEmail, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 13), overflow: TextOverflow.ellipsis)),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (canEditStudents)
                  IconButton(
                    icon: const Icon(Icons.person_add_alt_1_rounded, color: Colors.greenAccent, size: 20),
                    onPressed: () => onLinkStudent(parent['id']),
                    tooltip: 'Link Existing Student',
                  ),
                if (canDeleteStudents)
                  IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                    onPressed: () => onDeleteParent(parent['id'], parentName, students.length),
                    tooltip: 'Delete Parent',
                  ),
              ],
            ),
            
            if (students.isNotEmpty) ...[
              const SizedBox(height: 16),
              const Divider(color: Colors.white10, height: 1),
              const SizedBox(height: 12),
              Text('Linked Students', style: GoogleFonts.outfit(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white38)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: students.map((s) {
                  return Container(
                    padding: const EdgeInsets.only(left: 12, right: 4, top: 4, bottom: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.person, size: 14, color: Colors.white54),
                        const SizedBox(width: 6),
                        Text(
                          '${s['full_name']} (Adm: ${s['admission_no']} • Class: ${s['class_name']})', 
                          style: GoogleFonts.outfit(color: Colors.white, fontSize: 12)
                        ),
                        const SizedBox(width: 8),
                        if (canEditStudents)
                          InkWell(
                            onTap: () => onUnlinkStudent(s['id'], s['full_name']),
                            child: Container(
                              padding: const EdgeInsets.all(4.0),
                              decoration: const BoxDecoration(
                                color: Colors.white10,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.close_rounded, size: 12, color: Colors.white),
                            ),
                          ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ] else ...[
              const SizedBox(height: 12),
              Text('No students linked yet.', style: GoogleFonts.outfit(fontSize: 12, color: Colors.white38, fontStyle: FontStyle.italic)),
            ],
          ],
        ),
      ),
    );
  }
}

class _PulseIndicator extends StatefulWidget {
  final bool isLive;
  const _PulseIndicator({required this.isLive});

  @override
  State<_PulseIndicator> createState() => _PulseIndicatorState();
}

class _PulseIndicatorState extends State<_PulseIndicator> with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500))..repeat(reverse: true);
    _animation = Tween<double>(begin: 0.4, end: 1.0).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _animation,
      child: Container(
        width: 8,
        height: 8,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: widget.isLive ? Colors.greenAccent : Colors.orangeAccent,
          boxShadow: widget.isLive ? [
            BoxShadow(color: Colors.greenAccent.withValues(alpha: 0.5), blurRadius: 4, spreadRadius: 1)
          ] : [],
        ),
      ),
    );
  }
}
