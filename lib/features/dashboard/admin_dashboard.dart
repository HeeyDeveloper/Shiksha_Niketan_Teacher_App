import 'dart:io';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../core/utils/stream_resilience.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../admin/academic_year_screen.dart';
import '../admin/broadcast_screen.dart';
import '../notifications/notification_screen.dart';
import '../calendar/calendar_screen.dart';
import '../admin/staff_master_directory_screen.dart';
import '../admin/student_master_dashboard_screen.dart';
import '../admin/staff_finances_master_screen.dart';
import '../admin/attendance_intelligence_center_screen.dart';
import '../admin/finance_insights_center_master_screen.dart';
import '../admin/asset_charges_center_master_screen.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/services/access_control_service.dart';
import '../../data/services/quote_service.dart';
import '../../data/services/auth_service.dart';
import './widgets/upcoming_events_widget.dart';
import 'dart:async';
import '../admin/admin_settings_screen.dart';
import '../admin/data_export_screen.dart';
import './widgets/universal_search_delegate.dart';
import '../../data/services/offline_cache_service.dart';
import '../../main.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  final _attendanceRepo = AttendanceRepository();
  final _supabase = Supabase.instance.client;
  final _quoteService = QuoteService();
  String _dailyQuote = "A Good Day for Learning!";
  String _role = 'admin';
  Map<String, dynamic>? _userProfile;
  bool _isCleaning = false;
  
  // Realtime streams
  Stream<List<Map<String, dynamic>>>? _attendanceStream;
  Stream<List<Map<String, dynamic>>>? _collectionsStream;
  Stream<List<Map<String, dynamic>>>? _expensesStream;
  Stream<List<Map<String, dynamic>>>? _salaryStream;
  Stream<List<Map<String, dynamic>>>? _profilesStream;
  Stream<List<Map<String, dynamic>>>? _notificationsStream;
  int _refreshKey = 0;
  int _selectedTab = 0;
  // Tab index controls which content is shown in the body

  @override
  void initState() {
    super.initState();
    _fetchDailyQuote();
    _initDashboardStreams();
    _loadUserRole();
    _cleanupAttendance();
  }

  Future<void> _fetchDailyQuote() async {
    final quote = await _quoteService.getDailyQuote();
    if (mounted) {
      setState(() => _dailyQuote = quote);
    }
  }

  Future<void> _handleManualRefresh() async {
    // Null out streams first so StreamBuilders show loading state,
    // then reinitialize to avoid "already listened to" errors.
    setState(() {
      _refreshKey++;
      _attendanceStream = null;
      _collectionsStream = null;
      _expensesStream = null;
      _salaryStream = null;
      _profilesStream = null;
      _notificationsStream = null;
    });
    await _initDashboardStreams();
    _fetchDailyQuote();
  }

  Future<void> _loadUserRole() async {
    final user = _supabase.auth.currentUser;
    if (user != null) {
      final profileRes = await _supabase.from('profiles').select().eq('id', user.id).maybeSingle();
      if (mounted && profileRes != null) {
        setState(() {
          _userProfile = profileRes;
          _role = profileRes['role'] ?? 'staff';
        });
      }
    }
  }

  Future<void> _initDashboardStreams() async {
    final now = DateTime.now();
    final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    
    // All streams use .asBroadcastStream() so StreamBuilder can safely
    // re-subscribe on widget rebuilds without "already listened to" errors.
    
    _profilesStream = StreamResilience.resilientStream(
      () => _supabase.from('profiles').stream(primaryKey: ['id']),
      debugLabel: 'AdminDashProfiles',
    ).asBroadcastStream();
    
    await Future.delayed(const Duration(milliseconds: 300));
    
    _attendanceStream = StreamResilience.resilientStream(
      () => _supabase.from('attendance').stream(primaryKey: ['id']).eq('date', todayStr),
      debugLabel: 'AdminDashAttendance',
    ).asBroadcastStream();
    
    await Future.delayed(const Duration(milliseconds: 300));
    
    _collectionsStream = StreamResilience.resilientStream(
      () => _supabase.from('fee_payments').stream(primaryKey: ['id']),
      debugLabel: 'AdminDashFees',
    ).asBroadcastStream();
    
    await Future.delayed(const Duration(milliseconds: 300));
    
    _expensesStream = StreamResilience.resilientStream(
      () => _supabase.from('expenses').stream(primaryKey: ['id']),
      debugLabel: 'AdminDashExpenses',
    ).asBroadcastStream();
    
    await Future.delayed(const Duration(milliseconds: 300));
    
    _salaryStream = StreamResilience.resilientStream(
      () => _supabase.from('salary_slips').stream(primaryKey: ['id']),
      debugLabel: 'AdminDashSalaries',
    ).asBroadcastStream();

    final userId = _supabase.auth.currentUser?.id ?? '';
    _notificationsStream = StreamResilience.resilientStream(
      () => _supabase.from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId),
      debugLabel: 'AdminDashNotifications',
    ).asBroadcastStream();

    if (mounted) setState(() {});
  }

  void _showEditMyProfileDialog() {
    final nameController = TextEditingController(text: _userProfile?['full_name'] ?? '');
    String? currentAvatarUrl = _userProfile?['avatar_url'];
    File? newImageFile;
    bool isUpdating = false;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('Edit My Profile', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () async {
                  if (!kIsWeb && Platform.isWindows) {
                    final result = await FilePicker.platform.pickFiles(
                      type: FileType.image,
                      allowMultiple: false,
                    );
                    if (result != null && result.files.single.path != null) {
                      setDialogState(() => newImageFile = File(result.files.single.path!));
                    }
                  } else {
                    final picker = ImagePicker();
                    final image = await picker.pickImage(source: ImageSource.gallery, imageQuality: 70);
                    if (image != null) {
                      setDialogState(() => newImageFile = File(image.path));
                    }
                  }
                },
                child: CircleAvatar(
                  radius: 40,
                  backgroundColor: Colors.grey.shade100,
                  backgroundImage: newImageFile != null 
                      ? FileImage(newImageFile!) as ImageProvider
                      : (currentAvatarUrl != null ? NetworkImage(currentAvatarUrl) : null),
                  child: (newImageFile == null && currentAvatarUrl == null)
                      ? Icon(Icons.add_a_photo_outlined, color: Theme.of(context).colorScheme.primary)
                      : null,
                ),
              ),
              const SizedBox(height: 24),
              TextField(
                controller: nameController,
                decoration: InputDecoration(
                  labelText: 'Full Name',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: isUpdating ? null : () => Navigator.pop(context),
              child: Text('Cancel', style: GoogleFonts.outfit(color: Colors.grey)),
            ),
            ElevatedButton(
              onPressed: isUpdating ? null : () async {
                setDialogState(() => isUpdating = true);
                try {
                  String? avatarUrl = currentAvatarUrl;
                  final user = _supabase.auth.currentUser;
                  if (user == null) return;

                  if (newImageFile != null) {
                    final fileExt = newImageFile!.path.split('.').last;
                    final fileName = '${user.id}.$fileExt';
                    final filePath = 'avatars/$fileName';
                    
                    await _supabase.storage.from('profiles').upload(
                      filePath,
                      newImageFile!,
                      fileOptions: const FileOptions(cacheControl: '3600', upsert: true),
                    );
                    
                    avatarUrl = _supabase.storage.from('profiles').getPublicUrl(filePath);
                  }

                  await _supabase.from('profiles').update({
                    'full_name': nameController.text.trim(),
                    'avatar_url': avatarUrl,
                  }).eq('id', user.id);

                  if (mounted) {
                    _loadUserRole(); // Refresh local state
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Profile updated successfully'), backgroundColor: Colors.green),
                    );
                  }
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Update failed: $e'), backgroundColor: Colors.red),
                    );
                  }
                } finally {
                  setDialogState(() => isUpdating = false);
                }
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.primary,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: isUpdating 
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                : Text('Save Changes', style: GoogleFonts.outfit(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }


  Future<void> _cleanupAttendance() async {
    setState(() => _isCleaning = true);
    try {
      await _attendanceRepo.autoProcessNightlyAbsents();
    } catch (_) {}
    if (mounted) setState(() => _isCleaning = false);
  }

  @override
  Widget build(BuildContext context) {
    final userId = _supabase.auth.currentUser?.id;

    return Scaffold(
      backgroundColor: const Color(0xFF1A0F0B),
      appBar: AppBar(
        title: Text(
          'Shiksha Niketan (Management Portal)',
          style: GoogleFonts.outfit(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          if (_isCleaning)
            const Center(child: SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))),
          IconButton(
            icon: const Icon(Icons.search_rounded),
            onPressed: () => showSearch(context: context, delegate: UniversalSearchDelegate()),
            tooltip: 'Search',
          ),
          IconButton(
            icon: Icon(MyApp.of(context).isDarkMode ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
            onPressed: () => MyApp.of(context).toggleTheme(),
            tooltip: 'Toggle Theme',
          ),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white70),
            onPressed: () async {
              await _handleManualRefresh();
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Dashboard Refreshed'), duration: Duration(seconds: 1)),
                );
              }
            },
            tooltip: 'Live Dashboard',
          ),
          StreamBuilder<List<Map<String, dynamic>>>(
            stream: _notificationsStream,
            builder: (context, snapshot) {
              final unreadCount = snapshot.hasData 
                  ? snapshot.data!.where((n) => n['is_read'] == false).length 
                  : 0;
              return Stack(
                alignment: Alignment.center,
                children: [
                  IconButton(
                    icon: const Icon(Icons.notifications_active_outlined),
                    onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationScreen())),
                  ),
                  if (unreadCount > 0)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
                        constraints: const BoxConstraints(minWidth: 16, minHeight: 16),
                        child: Text(
                          '$unreadCount',
                          style: const TextStyle(color: Colors.white, fontSize: 8, fontWeight: FontWeight.bold),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                ],
              );
            }
          ),
          Container(
            margin: const EdgeInsets.only(right: 12),
            child: CircleAvatar(
              backgroundColor: Colors.white24,
              child: IconButton(
                icon: const Icon(Icons.logout, color: Colors.white, size: 20),
                onPressed: () async => await AuthService().signOut(),
              ),
            ),
          ),
        ],
      ),
      body: _selectedTab == 0 ? _buildDashboardBody() : const AdminSettingsScreen(),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _selectedTab,
        onTap: (i) => setState(() => _selectedTab = i),
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.dashboard),
            label: 'Dashboard',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings),
            label: 'Admin Settings',
          ),
        ],
      ),
    );
  }

  Widget _buildDashboardBody() {
    return Container(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.topCenter,
          radius: 1.5,
          colors: [Color(0xFF2A120D), Color(0xFF1A0F0B)],
        ),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 40),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  colors: [Color(0xFFF2A23A), Color(0xFFE38FA2)],
                ),
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(32),
                  bottomRight: Radius.circular(32),
                ),
              ),
              child: _AdminHeaderSection(
                quote: _dailyQuote,
                role: _role,
                userProfile: _userProfile,
                onEditProfile: _showEditMyProfileDialog,
              ),
            ),
            const SizedBox(height: 32),
            _buildStatCards(),
            const SizedBox(height: 48),
            UpcomingEventsWidget(
              key: ValueKey('events_$_refreshKey'),
              userRole: _role,
            ),
            const SizedBox(height: 48),
            _AdminDashboardModules(role: _role),
          ],
        ),
      ),
    );
  }



  Widget _buildStatCards() {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);

    return Column(
      children: [
        Row(children: [
          // ── Live Attendance % ────────────────────────────────────
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _profilesStream,
              builder: (context, profileSnapshot) {
                if (_profilesStream == null) return _StatCard(title: 'Staff Attendance', value: '…', icon: Icons.trending_up, trend: 'Initializing...');
                return StreamBuilder<List<Map<String, dynamic>>>(
                  stream: _attendanceStream,
                  builder: (context, attendanceSnapshot) {
                    if (_attendanceStream == null) return _StatCard(title: 'Staff Attendance', value: '…', icon: Icons.trending_up, trend: 'Connecting...');
                    String value = '…';
                    String trend = 'Loading...';
                    
                    if (profileSnapshot.hasData && attendanceSnapshot.hasData) {
                      final staffProfiles = profileSnapshot.data!.where((p) => p['role'] != 'admin').toList();
                      final staffIds = staffProfiles.map((p) => p['id']).toSet();
                      
                      final totalStaff = staffProfiles.length;
                      final presentToday = attendanceSnapshot.data!.where((a) => staffIds.contains(a['user_id']) && a['check_in'] != null).length;
                      
                      final pct = totalStaff > 0 ? ((presentToday / totalStaff) * 100).toStringAsFixed(0) : '0';
                      value = '$pct%';
                      trend = '$presentToday / $totalStaff staff present';
                    }

                    return _StatCard(title: 'Staff Attendance', value: value, icon: Icons.trending_up, trend: trend);
                  },
                );
              },
            ),
          ),
          const SizedBox(width: 16),
          // ── Live Fee Collection ──────────────────────────────────
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _collectionsStream,
              builder: (context, snapshot) {
                if (_collectionsStream == null) return _StatCard(title: 'Collection', value: '…', icon: Icons.account_balance_wallet, trend: 'Connecting...');
                String value = '…';
                String trend = 'This Month';
                if (snapshot.hasData) {
                  final rows = snapshot.data!.where((r) {
                    final createdAt = DateTime.tryParse(r['created_at'] ?? '');
                    return createdAt != null && createdAt.isAfter(monthStart);
                  }).toList();
                  
                  final total = rows.fold<double>(0, (sum, r) => sum + ((r['amount_paid'] ?? 0) as num).toDouble());
                  final lakh = total / 100000;
                  value = lakh >= 1 ? '₹${lakh.toStringAsFixed(2)}L' : '₹${(total / 1000).toStringAsFixed(1)}K';
                  trend = '${rows.length} payments this month';
                }
                return _StatCard(title: 'Collection', value: value, icon: Icons.account_balance_wallet, trend: trend);
              },
            ),
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          // ── General Expenses ────────────────────────────────────
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _expensesStream,
              builder: (context, snapshot) {
                if (_expensesStream == null) return _StatCard(title: 'Expenses', value: '…', icon: Icons.receipt_long, trend: 'Connecting...', color: Colors.orange);
                String value = '…';
                String trend = 'This Month';
                if (snapshot.hasData) {
                  final rows = snapshot.data!.where((r) {
                    final date = DateTime.tryParse(r['date'] ?? '');
                    return date != null && (date.isAfter(monthStart) || date.isAtSameMomentAs(monthStart));
                  }).toList();
                  
                  final total = rows.fold<double>(0, (sum, r) => sum + ((r['amount'] ?? 0) as num).toDouble());
                  final lakh = total / 100000;
                  value = lakh >= 1 ? '₹${lakh.toStringAsFixed(2)}L' : '₹${(total / 1000).toStringAsFixed(1)}K';
                  trend = '${rows.length} exp this month';
                }
                return _StatCard(title: 'Expenses', value: value, icon: Icons.receipt_long, trend: trend, color: Colors.orange);
              },
            ),
          ),
          const SizedBox(width: 16),
          // ── Salary Expense ──────────────────────────────────
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: _salaryStream,
              builder: (context, snapshot) {
                if (_salaryStream == null) return _StatCard(title: 'Salary Cost', value: '…', icon: Icons.payments, trend: 'Connecting...', color: Colors.redAccent);
                String value = '…';
                String trend = 'Paid This Month';
                if (snapshot.hasData) {
                  final rows = snapshot.data!.where((r) {
                    final startDate = DateTime.tryParse(r['start_date'] ?? '');
                    return startDate != null && (startDate.isAfter(monthStart) || startDate.isAtSameMomentAs(monthStart));
                  }).toList();

                  final total = rows.fold<double>(0, (sum, r) => sum + ((r['net_pay'] ?? 0) as num).toDouble());
                  final lakh = total / 100000;
                  value = lakh >= 1 ? '₹${lakh.toStringAsFixed(2)}L' : '₹${(total / 1000).toStringAsFixed(1)}K';
                  trend = '${rows.length} slips generated';
                }
                return _StatCard(title: 'Salary Cost', value: value, icon: Icons.payments, trend: trend, color: Colors.redAccent);
              },
            ),
          ),
        ]),
      ],
    );
  }
}

class _AdminHeaderSection extends StatelessWidget {
  final String quote;
  final String role;
  final Map<String, dynamic>? userProfile;
  final VoidCallback onEditProfile;

  const _AdminHeaderSection({
    required this.quote,
    required this.role, 
    required this.userProfile, 
    required this.onEditProfile
  });

  @override
  Widget build(BuildContext context) {
    String subtitle = 'Institutional Operations Manager';
    if (role == 'admin') {
      // subtitle stays as default
    } else if (role == 'accountant') {
      subtitle = 'Financial & Accounts Manager';
    } else if (role == 'office_staff') {
      subtitle = 'Administrative Coordinator';
    } else if (role == 'inventory_manager') {
      subtitle = 'Logistics & Supply Manager';
    }

    final avatarUrl = userProfile?['avatar_url'];
    final fullName = userProfile?['full_name'] ?? 'Admin';
    return Row(
      children: [
        GestureDetector(
          onTap: onEditProfile,
          child: Hero(
            tag: 'admin_avatar',
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white24, width: 2),
              ),
              child: CircleAvatar(
                radius: 32,
                backgroundColor: Colors.white24,
                backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
                child: avatarUrl == null 
                  ? Icon(Icons.person_rounded, color: Colors.white.withValues(alpha: 0.8), size: 32)
                  : null,
              ),
            ),
          ),
        ),
        const SizedBox(width: 20),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                quote,
                style: GoogleFonts.outfit(
                  color: Colors.white70,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Welcome $fullName!',
                      style: GoogleFonts.outfit(
                        color: Colors.white,
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.edit_note_rounded, color: Colors.white60, size: 20),
                    onPressed: onEditProfile,
                    tooltip: 'Edit Profile',
                  ),
                ],
              ),
              Text(
                subtitle,
                style: GoogleFonts.outfit(
                  color: Colors.white.withValues(alpha: 0.6),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _AdminDashboardModules extends StatelessWidget {
  final String role;
  const _AdminDashboardModules({required this.role});

  @override
  Widget build(BuildContext context) {
    final access = AccessControlService();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = constraints.maxWidth < 600;
            final isTablet = constraints.maxWidth < 1000;
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: isMobile ? 1 : (isTablet ? 2 : 4),
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
              childAspectRatio: isMobile ? 3.0 : (isTablet ? 2.5 : 2.8),
              children: [
                if (access.hasPermission(role, UserPermission.manageFinances))
                if (access.hasPermission(role, UserPermission.manageFinances))
                  _HoverMenuCard(
                    title: 'Staff Finances',
                    description: 'Salary & Advances',
                    icon: Icons.account_balance_wallet_rounded,
                    isPrimary: true,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffFinancesMasterScreen())),
                  ),

                if (access.hasPermission(role, UserPermission.manageAttendance))
                  _HoverMenuCard(
                    title: 'Attendance IQ',
                    description: 'Live & Reports',
                    icon: Icons.insights_rounded,
                    isPrimary: true,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendanceIntelligenceCenterScreen())),
                  ),
                if (access.hasPermission(role, UserPermission.manageStaff))
                  StreamBuilder<List<Map<String, dynamic>>>(
                    stream: StreamResilience.resilientStream(
                      () => Supabase.instance.client.from('leave_requests').stream(primaryKey: ['id']).eq('status', 'pending'),
                      debugLabel: 'AdminDashLeaveRequests',
                    ),
                    builder: (context, snapshot) {
                      final pendingCount = snapshot.hasData ? snapshot.data!.where((l) => l['status'] == 'pending').length : 0;
                      return _HoverMenuCard(
                        title: 'Staff Intel',
                        description: 'Records, Shifts & Leaves',
                        icon: Icons.badge_rounded,
                        isPrimary: true,
                        badgeCount: pendingCount,
                        badgeColor: Colors.redAccent,
                        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StaffMasterDirectoryScreen())),
                      );
                    }
                  ),
                if (access.hasPermission(role, UserPermission.manageStudents))
                  _HoverMenuCard(
                    title: 'Students',
                    description: 'Records & Parents',
                    icon: Icons.school_rounded,
                    isPrimary: true,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const StudentMasterDashboardScreen())),
                  ),
              ].whereType<Widget>().toList(),
            );
          },
        ),
        
        const SizedBox(height: 48),

        if (access.hasPermission(role, UserPermission.manageAcademicYears) || access.hasPermission(role, UserPermission.manageFinances) || role == 'admin')
          _buildSectionHeader('Administration'),
        if (access.hasPermission(role, UserPermission.manageAcademicYears) || access.hasPermission(role, UserPermission.manageFinances) || role == 'admin')
          _buildGrid(context, [
            if (access.hasPermission(role, UserPermission.manageAcademicYears))
              _GridItemData('Acad Years', Icons.history_edu_rounded, () => const AcademicYearScreen()),
            if (access.hasPermission(role, UserPermission.manageFinances) || role == 'admin')
              _GridItemData('Finance & Insights', Icons.insights_rounded, () => const FinanceInsightsCenterMasterScreen()),
            if (access.hasPermission(role, UserPermission.sendBroadcasts))
              _GridItemData('Broadcast', Icons.campaign_rounded, () => const BroadcastScreen()),
          ], extraWidgets: [
            if (access.hasPermission(role, UserPermission.manageStaff))
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: StreamResilience.resilientStream(
                  () => Supabase.instance.client.from('notifications')
                    .stream(primaryKey: ['id'])
                    .eq('user_id', Supabase.instance.client.auth.currentUser?.id ?? ''),
                  debugLabel: 'AdminDashNotifications',
                ),
                builder: (context, snapshot) {
                  final unreadCount = snapshot.hasData ? snapshot.data!.where((n) => n['is_read'] == false).length : 0;
                  return _HoverMenuCard(
                    title: 'Staff Alerts',
                    icon: Icons.mail_rounded,
                    badgeCount: unreadCount,
                    badgeColor: Colors.redAccent,
                    onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NotificationScreen())),
                  );
                }
              ),
          ]),

        if (access.hasPermission(role, UserPermission.manageInventory) || access.hasPermission(role, UserPermission.manageStaff))
          _buildSectionHeader('Asset & Operational Hub'),
        if (access.hasPermission(role, UserPermission.manageInventory) || access.hasPermission(role, UserPermission.manageStaff))
          _buildGrid(context, [
            if (access.hasPermission(role, UserPermission.manageInventory))
              _GridItemData('Asset & Charges', Icons.inventory_2_rounded, () => const AssetChargesCenterMasterScreen()),
          ]),




        _buildSectionHeader('Utilities'),
        _buildGrid(context, [
          _GridItemData('Calendar', Icons.event_note_rounded, () => const CalendarScreen()),
          _GridItemData('Export Data', Icons.file_download_rounded, () => const DataExportScreen()),
        ]),
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: GoogleFonts.outfit(
              fontSize: 12,
              letterSpacing: 1,
              fontWeight: FontWeight.bold,
              color: Colors.white.withValues(alpha: 0.4),
            ),
          ),
          const SizedBox(height: 8),
          Divider(color: Colors.white.withValues(alpha: 0.05), height: 1),
        ],
      ),
    );
  }

  Widget _buildGrid(BuildContext context, List<_GridItemData> items, {List<Widget>? extraWidgets}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        int crossAxisCount;
        double childAspectRatio;
        
        if (constraints.maxWidth > 1200) {
          crossAxisCount = 5;
          childAspectRatio = 3.2; 
        } else if (constraints.maxWidth > 800) {
          crossAxisCount = 4;
          childAspectRatio = 3.0; 
        } else if (constraints.maxWidth > 600) {
          crossAxisCount = 3;
          childAspectRatio = 2.8; 
        } else {
          crossAxisCount = 2;
          childAspectRatio = 2.4; 
        }

        final allChildren = [
          ...items.map((i) => _HoverMenuCard(
                title: i.title,
                icon: i.icon,
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => i.screen())),
              )),
          if (extraWidgets != null) ...extraWidgets,
        ];
        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 16,
          crossAxisSpacing: 16,
          childAspectRatio: childAspectRatio,
          children: allChildren,
        );
      },
    );
  }
}

class _StatCard extends StatelessWidget {
  final String title;
  final String value;
  final IconData icon;
  final String trend;
  final Color? color;

  const _StatCard({required this.title, required this.value, required this.icon, required this.trend, this.color});

  @override
  Widget build(BuildContext context) {
    final c = color ?? Colors.white;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: c, size: 20),
          const SizedBox(height: 12),
          Text(value, style: GoogleFonts.outfit(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold)),
          Text(title, style: GoogleFonts.outfit(color: Colors.white70, fontSize: 12)),
          const SizedBox(height: 8),
          Text(trend, style: GoogleFonts.outfit(color: Colors.white.withValues(alpha: 0.5), fontSize: 10)),
        ],
      ),
    );
  }
}

class _GridItemData {
  final String title;
  final IconData icon;
  final Widget Function() screen;
  _GridItemData(this.title, this.icon, this.screen);
}

class _HoverMenuCard extends StatefulWidget {
  final String title;
  final String? description;
  final IconData icon;
  final bool isPrimary;
  final int badgeCount;
  final Color badgeColor;
  final VoidCallback onTap;

  const _HoverMenuCard({
    required this.title,
    this.description,
    required this.icon,
    this.isPrimary = false,
    this.badgeCount = 0,
    this.badgeColor = Colors.red,
    required this.onTap,
  });

  @override
  State<_HoverMenuCard> createState() => _HoverMenuCardState();
}

class _HoverMenuCardState extends State<_HoverMenuCard> with SingleTickerProviderStateMixin {
  bool _isHovering = false;
  late AnimationController _pressController;
  late Animation<double> _scaleAnimation;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 100),
    );
    _scaleAnimation = Tween<double>(begin: 1.0, end: 0.96).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Gradients
    final baseGradient = widget.isPrimary
        ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF341A13), Color(0xFF3D1F17)])
        : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2B140F), Color(0xFF341A13)]);
            
    final hoverGradient = widget.isPrimary
        ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3D1F17), Color(0xFF47241A)])
        : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF341A13), Color(0xFF3A1C15)]);

    // Borders
    final defaultBorder = widget.isPrimary ? const Color.fromRGBO(255, 170, 0, 0.4) : const Color.fromRGBO(255, 255, 255, 0.05);
    const hoverBorder = Color.fromRGBO(255, 170, 0, 0.4);

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovering = true),
      onExit: (_) => setState(() => _isHovering = false),
      child: GestureDetector(
        onTapDown: (_) => _pressController.forward(),
        onTapUp: (_) {
          _pressController.reverse();
          widget.onTap();
        },
        onTapCancel: () => _pressController.reverse(),
        child: ScaleTransition(
          scale: _scaleAnimation,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            transform: Matrix4.identity()..translate(0.0, _isHovering ? -4.0 : 0.0),
            padding: EdgeInsets.symmetric(horizontal: widget.isPrimary ? 20 : 16, vertical: 12),
            decoration: BoxDecoration(
              gradient: _isHovering ? hoverGradient : baseGradient,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _isHovering ? hoverBorder : defaultBorder, width: 1),
              boxShadow: [
                // standard ambient shadow
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: _isHovering ? 25 : 20,
                  offset: Offset(0, _isHovering ? 12 : 8),
                ),
                // primary glow layer
                if (widget.isPrimary)
                  BoxShadow(
                    color: const Color(0xFFFFAA00).withValues(alpha: _isHovering ? 0.35 : 0.25),
                    blurRadius: 25,
                    spreadRadius: 1,
                  ),
              ],
            ),
            child: Stack(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    AnimatedScale(
                      scale: _isHovering ? 1.05 : 1.0,
                      duration: const Duration(milliseconds: 200),
                      child: Container(
                        padding: EdgeInsets.all(widget.isPrimary ? 12 : 10),
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [Color.fromRGBO(255, 170, 0, 0.25), Colors.transparent],
                            stops: [0.0, 1.0],
                          ),
                        ),
                        child: Icon(widget.icon, color: const Color(0xFFFFAA00), size: widget.isPrimary ? 36 : 28),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.title,
                            style: GoogleFonts.outfit(
                              fontSize: widget.isPrimary ? 15 : 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFF5F5F5),
                              letterSpacing: 0.3,
                            ),
                            maxLines: MediaQuery.of(context).size.width < 600 ? 2 : 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (widget.description != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              widget.description!,
                              style: GoogleFonts.outfit(
                                fontSize: 11,
                                color: Colors.white.withValues(alpha: 0.6),
                                height: 1.2,
                              ),
                              maxLines: MediaQuery.of(context).size.width < 600 ? 2 : 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ]
                        ],
                      ),
                    ),
                  ],
                ),
                if (widget.badgeCount > 0)
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: widget.badgeColor,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                            color: widget.badgeColor.withValues(alpha: 0.4),
                            blurRadius: 4,
                            spreadRadius: 1,
                          )
                        ],
                      ),
                      child: Text(
                        '${widget.badgeCount}',
                        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
