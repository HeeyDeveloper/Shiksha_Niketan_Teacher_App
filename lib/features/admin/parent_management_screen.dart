import 'dart:io';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/constants/school_constants.dart';
import '../../data/services/parent_import_service.dart';

class ParentManagementScreen extends StatefulWidget {
  final bool showAppBar;
  final String? initialSearchQuery;
  
  const ParentManagementScreen({super.key, this.showAppBar = true, this.initialSearchQuery});

  @override
  State<ParentManagementScreen> createState() => _ParentManagementScreenState();
}

class _ParentManagementScreenState extends State<ParentManagementScreen> {
  final _supabase = Supabase.instance.client;
  
  // Search and Filter State
  final _searchController = TextEditingController();
  final _admissionSearchController = TextEditingController();
  String _selectedClass = 'All Classes';
  
  final _dataController = StreamController<List<Map<String, dynamic>>>.broadcast();
  late final Stream<List<Map<String, dynamic>>> _parentDataStream;
  bool _isFetching = false;
  final List<StreamSubscription> _subscriptions = [];

  @override
  void initState() {
    super.initState();
    if (widget.initialSearchQuery != null) {
      _searchController.text = widget.initialSearchQuery!;
    }
    _initStream();
  }

  void _initStream() {
    _parentDataStream = _dataController.stream;
    
    // Watch all relevant tables
    _subscriptions.add(_supabase.from('parents').stream(primaryKey: ['id']).listen((data) {
       debugPrint('ParentManagement: Parents table change detected! (${data.length} records)');
       _fetchData();
    }));
    _subscriptions.add(_supabase.from('students').stream(primaryKey: ['id']).listen((data) {
       debugPrint('ParentManagement: Students table change detected! (${data.length} records)');
       _fetchData();
    }));
    _subscriptions.add(_supabase.from('student_academic_records').stream(primaryKey: ['id']).listen((data) {
       debugPrint('ParentManagement: Academic records change detected! (${data.length} records)');
       _fetchData();
    }));
    
    // Periodic refresh for total reliability in edge cases
    _subscriptions.add(Stream.periodic(const Duration(seconds: 15)).listen((_) {
       debugPrint('ParentManagement: Periodic refresh triggered (15s fallback)');
       _fetchData();
    }));

    // Initial fetch
    _fetchData();
  }

  Future<void> _fetchData() async {
    if (!mounted || _isFetching) return;
    
    _isFetching = true;
    debugPrint('ParentManagement: Fetching live data...');
    try {
      final parents = await _supabase.from('parents').select().order('parent_name');
      
      // Fallback for academic year lookup to avoid breaking the whole fetch
      Map<String, dynamic>? activeYear;
      try {
        activeYear = await _supabase.from('academic_years').select('id').eq('is_active', true).maybeSingle();
      } catch (e) {
        debugPrint('ParentManagement: Academic year lookup failed: $e');
      }
      
      List<dynamic> academicRecords = [];
      if (activeYear != null) {
        try {
          academicRecords = await _supabase
              .from('student_academic_records')
              .select('student_id, class_name')
              .eq('academic_year_id', activeYear['id']);
        } catch (e) {
          debugPrint('ParentManagement: Academic records fetch failed: $e');
        }
      }

      final studentsResponse = await _supabase.from('students').select('id, full_name, admission_no, parent_id');
      
      final List<Map<String, dynamic>> combinedData = [];

      for (var parent in (parents as List)) {
        final parentId = parent['id'];
        final kids = (studentsResponse as List).where((s) => s['parent_id'] == parentId).toList();
        
        for (var kid in kids) {
          final record = academicRecords.where((r) => r['student_id'] == kid['id']).toList();
          kid['class_name'] = record.isNotEmpty ? record.first['class_name'] : 'N/A';
        }
        
        combinedData.add({
          'parent': parent,
          'students': kids,
        });
      }

      if (!_dataController.isClosed) {
        _dataController.add(combinedData);
        debugPrint('ParentManagement: Live data updated. (${combinedData.length} parents)');
      }
    } catch (e) {
      debugPrint('Error in Parent Management real-time fetch: $e');
    } finally {
      _isFetching = false;
    }
  }

  @override
  void dispose() {
    for (var sub in _subscriptions) {
      sub.cancel();
    }
    _dataController.close();
    super.dispose();
  }

  void _applyFilters() {
    setState(() {});
  }

  List<Map<String, dynamic>> _getFilteredData(List<Map<String, dynamic>> allData) {
    final parentSearchQuery = _searchController.text.toLowerCase();
    final admissionSearchQuery = _admissionSearchController.text.toLowerCase();
    
    return allData.where((data) {
      final parent = data['parent'];
      final students = data['students'] as List<dynamic>;
      
      final parentName = (parent['parent_name'] ?? '').toString().toLowerCase();
      final parentPhone = (parent['phone_number'] ?? '').toString().toLowerCase();
      
      bool parentMatches = parentName.contains(parentSearchQuery) || parentPhone.contains(parentSearchQuery);
      if (parentSearchQuery.isEmpty) parentMatches = true;

      bool classMatches = false;
      if (_selectedClass == 'All Classes') {
        classMatches = true;
      } else {
        classMatches = students.any((s) => s['class_name'] == _selectedClass);
      }

      bool admissionMatches = false;
      if (admissionSearchQuery.isEmpty) {
        admissionMatches = true;
      } else {
        admissionMatches = students.any((s) => 
          (s['admission_no']?.toString().toLowerCase().contains(admissionSearchQuery) ?? false) ||
          (s['full_name']?.toString().toLowerCase().contains(admissionSearchQuery) ?? false)
        );
      }

      return parentMatches && classMatches && admissionMatches;
    }).toList();
  }

  Future<void> _handleCsvImport() async {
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
      await _fetchData(); // Trigger immediate update after import
      final insertedCount = resultCount['inserted'] ?? 0;
      final updatedCount = resultCount['updated'] ?? 0;
      final totalCount = insertedCount + updatedCount;
      
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        
        showDialog(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: const Color(0xFF1A1210),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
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
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).hideCurrentSnackBar();
        showDialog(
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
        );
      }
    }
  }
  Future<void> _deleteParent(String parentId, String parentName, int studentCount) async {
    final confirm = await showDialog<bool>(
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
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm != true) return;
    
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Deleting Parent and records...')));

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
      
      _fetchData(); // Pulse UI refresh
      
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
        showDialog(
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
        );
      }
    }
  }

  Future<void> _unlinkStudent(String studentId, String studentName) async {
    final confirm = await showDialog<bool>(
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
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Unlink', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    try {
      await _supabase.from('students').update({'parent_id': null}).eq('id', studentId);
      _fetchData(); // Trigger immediate update after unlinking
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Student unlinked successfully'), backgroundColor: Colors.green));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Unlink failed: $e'), backgroundColor: Colors.red));
    }
  }

  Future<void> _showLinkStudentDialog(String parentId) async {
    final searchController = TextEditingController();
    List<Map<String, dynamic>> students = [];
    bool isLoading = false;

    await showDialog(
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
                              _fetchData(); // Immediate UI update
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    final body = StreamBuilder<List<Map<String, dynamic>>>(
        stream: _parentDataStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
             return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
             return Center(child: Text('Error: ${snapshot.error}'));
          }
          final allData = snapshot.data ?? [];
          // Apply filters synchronously for UI render
          final filteredData = _getFilteredData(allData);

          return Column(
            children: [
              _buildActionHeader(primaryColor),
              _buildFilterBar(primaryColor),
              Expanded(
                child: filteredData.isEmpty 
                  ? Center(
                      child: Text('No parents found matching the current filters.',
                        style: GoogleFonts.outfit(color: Colors.white54, fontSize: 16)),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                      itemCount: filteredData.length,
                      itemBuilder: (context, index) {
                        final data = filteredData[index];
                        return _ParentCard(
                          parentData: data, 
                          primaryColor: primaryColor,
                          onDeleteParent: _deleteParent,
                          onUnlinkStudent: _unlinkStudent,
                          onLinkStudent: _showLinkStudentDialog,
                        );
                      },
                    ),
              ),
            ],
          );
        }
      );

    return Scaffold(
      appBar: widget.showAppBar 
          ? AppBar(
              title: Text('Parent Management', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
              actions: [
                StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _parentDataStream,
                  builder: (context, snapshot) {
                    final bool isLive = snapshot.connectionState == ConnectionState.active;
                    return Padding(
                      padding: const EdgeInsets.only(right: 16),
                      child: Tooltip(
                        message: isLive ? 'Live Sync Active' : 'Connecting...',
                        child: Row(
                          children: [
                            _PulseIndicator(isLive: isLive),
                            const SizedBox(width: 8),
                            Text(isLive ? 'LIVE' : 'SYNCING', 
                              style: GoogleFonts.outfit(
                                fontSize: 10, 
                                fontWeight: FontWeight.bold, 
                                color: isLive ? Colors.greenAccent : Colors.orangeAccent,
                                letterSpacing: 1,
                              )
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                ),
              ],
            )
          : null,
      body: body,
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _handleCsvImport,
        backgroundColor: primaryColor,
        icon: const Icon(Icons.upload_file_rounded, color: Colors.white),
        label: Text('Import Parents', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
      ),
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
          bottomLeft: Radius.circular(24),
          bottomRight: Radius.circular(24),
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.upload_file_rounded, size: 20),
                  label: Text('Upload Parent Data', style: GoogleFonts.outfit(fontWeight: FontWeight.w800)),
                  onPressed: _handleCsvImport,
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
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                  onChanged: (_) => _applyFilters(),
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
                      _applyFilters();
                    }
                  },
                  decoration: InputDecoration(
                    labelText: 'Filter by Student Class',
                    prefixIcon: const Icon(Icons.class_outlined, color: Colors.white54),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.05),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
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
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
            ),
            onChanged: (_) => _applyFilters(),
          ),
        ],
      ),
    );
  }
}

class _ParentCard extends StatelessWidget {
  final Map<String, dynamic> parentData;
  final Color primaryColor;
  final Function(String, String, int) onDeleteParent;
  final Function(String, String) onUnlinkStudent;
  final Function(String) onLinkStudent;

  const _ParentCard({
    required this.parentData, 
    required this.primaryColor,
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
                IconButton(
                  icon: const Icon(Icons.person_add_alt_1_rounded, color: Colors.greenAccent, size: 20),
                  onPressed: () => onLinkStudent(parent['id']),
                  tooltip: 'Link Existing Student',
                ),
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
