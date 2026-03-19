// ignore_for_file: use_build_context_synchronously, unawaited_futures, unused_field, deprecated_member_use, unused_element, unused_local_variable

import 'dart:io';
import 'package:flutter/material.dart';
import 'package:rxdart/rxdart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'dart:async';
import '../../core/navigation/app_navigation_provider.dart';
import '../../core/utils/stream_resilience.dart';
import '../../data/repositories/attendance_repository.dart';
import '../../data/services/access_control_service.dart';
import '../../data/services/quote_service.dart';
import '../../data/services/offline_cache_service.dart';
import '../../core/utils/responsive_util.dart';
import '../../widgets/shared/safe_responsive_wrapper.dart';
import './widgets/upcoming_events_widget.dart';
import './widgets/universal_search_delegate.dart';



// Cleaned up unused imports listed in report v21


class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  bool get isDark => Theme.of(context).brightness == Brightness.dark;
  final _attendanceRepo = AttendanceRepository();
  final _supabase = Supabase.instance.client;
  final _quoteService = QuoteService();
  String _dailyQuote = "A Good Day for Learning!";
  String _role = 'admin';
  Map<String, dynamic>? _userProfile;
  bool _isCleaning = false;
  Stream<List<Map<String, dynamic>>>? _notificationsStream;
  
  // Realtime streams
  Stream<List<Map<String, dynamic>>>? _attendanceStream;
  List<Map<String, dynamic>>? _profilesData;
  Stream<bool>? _offlineStream;
  Stream<List<List<Map<String, dynamic>>>>? _staffIntelStream;
  bool _isLoadingSummary = false;
  int _refreshKey = 0;
  
  // Cache for Egress Optimization (Stage 2)
  DateTime? _lastSummaryFetch;
  Map<String, dynamic>? _financialSummary;
  String? _activeYearId;
  // Tab index controls which content is shown in the body

  @override
  void initState() {
    super.initState();
    unawaited(_fetchDailyQuote());
    unawaited(_initDashboardStreams());
    unawaited(_fetchSummaryData());
    unawaited(_loadUserRole());
    unawaited(_cleanupAttendance());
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
      _profilesData = null;
      _notificationsStream = null;
      _offlineStream = null;
      _staffIntelStream = null;
    });
    await _initDashboardStreams();
    await _fetchSummaryData();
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

  Future<void> _fetchSummaryData() async {
    // 1. Check 60s Cache to prevent redundant navigation egress
    if (_lastSummaryFetch != null && 
        DateTime.now().difference(_lastSummaryFetch!).inSeconds < 60 && 
        !_isLoadingSummary) {
      debugPrint('ADMIN_DASH: Using cached summary data (60s TTL)');
      return;
    }

    if (_isLoadingSummary) return;
    setState(() => _isLoadingSummary = true);
    
    try {
      final profilesRes = await _supabase.from('profiles').select('id, role');

      if (_activeYearId == null) {
        final yearRes = await _supabase
            .from('academic_years')
            .select('id')
            .eq('is_active', true)
            .maybeSingle();
        if (yearRes != null) {
          _activeYearId = yearRes['id']?.toString();
        }
      }

      Map<String, dynamic> financialSummary = _emptyFinancialSummary();
      if (_activeYearId != null && _activeYearId!.isNotEmpty) {
        try {
          final rpcRes = await _supabase.rpc('rpc_get_financial_summary', params: {
            'p_academic_year_id': _activeYearId,
          });
          if (rpcRes is Map<String, dynamic>) {
            financialSummary = rpcRes;
          } else if (rpcRes is Map) {
            financialSummary = Map<String, dynamic>.from(rpcRes);
          }
        } catch (e) {
          debugPrint('Admin dashboard financial summary fallback: $e');
        }
      }

      if (mounted) {
        setState(() {
          _profilesData = List<Map<String, dynamic>>.from(profilesRes);
          _financialSummary = financialSummary;
          _lastSummaryFetch = DateTime.now();
          _isLoadingSummary = false;
        });
      }
    } catch (e) {
      debugPrint('Error fetching summary data: $e');
      if (mounted) {
        setState(() {
          _financialSummary ??= _emptyFinancialSummary();
          _isLoadingSummary = false;
        });
      }
    }
  }

  Map<String, dynamic> _emptyFinancialSummary() {
    return {
      'total_income': 0,
      'total_expenses': 0,
      'breakdown': {
        'fees': 0,
        'expenses': 0,
        'salaries': 0,
      },
      'month_counts': {
        'fees': 0,
        'expenses': 0,
        'salaries': 0,
      },
      'net_balance': 0,
    };
  }

  Future<void> _initDashboardStreams() async {
    final now = DateTime.now();
    final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    
    // All streams use .asBroadcastStream() so StreamBuilder can safely
    // re-subscribe on widget rebuilds without "already listened to" errors.
    
    _attendanceStream = StreamResilience.resilientStream(
      () => _supabase.from('attendance').stream(primaryKey: ['id']).eq('date', todayStr),
      debugLabel: 'AdminDashAttendance',
    ).asBroadcastStream();

    final userId = _supabase.auth.currentUser?.id ?? '';
    _notificationsStream = StreamResilience.resilientStream(
      () => _supabase.from('notifications')
        .stream(primaryKey: ['id'])
        .eq('user_id', userId),
      debugLabel: 'AdminDashNotifications',
    ).asBroadcastStream();

    _offlineStream = Stream.periodic(const Duration(seconds: 10))
        .asyncMap((_) => OfflineCacheService().isOnline())
        .asBroadcastStream();

    _staffIntelStream = Rx.combineLatest2(
      StreamResilience.resilientStream(
        () => Supabase.instance.client.from('leave_requests').stream(primaryKey: ['id']).eq('status', 'pending').limit(10),
        debugLabel: 'AdminDashLeaveRequests',
      ),
      StreamResilience.resilientStream(
        () => Supabase.instance.client.from('shift_swap_requests').stream(primaryKey: ['id']).eq('status', 'pending').limit(10),
        debugLabel: 'AdminDashShiftSwaps',
      ),
      (List<Map<String, dynamic>> leaves, List<Map<String, dynamic>> swaps) => [leaves, swaps],
    ).asBroadcastStream();

    if (mounted) setState(() {});
  }

  Future<void> _cleanupAttendance() async {
    setState(() => _isCleaning = true);
    try {
      await _attendanceRepo.autoProcessNightlyAbsents();
    } catch (_) {}
    if (mounted) setState(() => _isCleaning = false);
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

  @override
  Widget build(BuildContext context) {
    return _buildDashboardContent(context);
  }

  Widget _buildDashboardContent(BuildContext context) {
    final desktopContent = _buildDashboardList(context, 32, 24, 32, 48, isMobile: false);
    final tabletContent = _buildDashboardList(context, 24, 16, 24, 32, isMobile: false);
    final mobileContent = _buildDashboardList(context, 16, 12, 16, 24, isMobile: true);

    return SafeResponsiveWrapper(
      desktop: desktopContent,
      tablet: tabletContent,
      mobile: mobileContent,
    );
  }

  Widget _buildDashboardList(
    BuildContext context, 
    double sidePadding, 
    double headerTopPadding, 
    double statPadding, 
    double sectionSpacing,
    {required bool isMobile}
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.topCenter,
          radius: 1.5,
          colors: isDark 
            ? [const Color(0xFF2A120D), const Color(0xFF0F0A09)]
            : [const Color(0xFFFFF8E1), const Color(0xFFFAF3E0)],
        ),
      ),
      child: Column(
        children: [
          // Feature 25: Offline Connectivity Banner
          StreamBuilder<bool>(
            stream: _offlineStream,
            initialData: true,
            builder: (context, snapshot) {
              final isOnline = snapshot.data ?? true;
              if (isOnline) return const SizedBox.shrink();
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
                color: Colors.orange.withValues(alpha: 0.8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.wifi_off_rounded, size: 14, color: Colors.white),
                    const SizedBox(width: 8),
                    Text(
                      'Offline Mode - Using Cached Data',
                      style: GoogleFonts.outfit(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              );
            },
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(horizontal: sidePadding, vertical: 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _AdminHeaderSection(
                    quote: _dailyQuote,
                    role: _role,
                    userProfile: _userProfile,
                    onEditProfile: _showEditMyProfileDialog,
                    isMobile: isMobile,
                  ),
                  SizedBox(height: statPadding),
                  _buildStatCards(isMobile: isMobile),
                  SizedBox(height: sectionSpacing),
                  UpcomingEventsWidget(
                    key: ValueKey('events_$_refreshKey'),
                    userRole: _role,
                  ),
                  SizedBox(height: sectionSpacing),
                  _AdminDashboardModules(
                    role: _role,
                    staffIntelStream: _staffIntelStream,
                    notificationsStream: _notificationsStream,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }



  Widget _buildStatCards({required bool isMobile}) {
    final now = DateTime.now();
    final monthStart = DateTime(now.year, now.month, 1);

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        int crossAxisCount;
        double aspectRatio;

        if (ResponsiveUtil.isMobile(context)) {
          crossAxisCount = 1;
          aspectRatio = (w / 110).clamp(1.2, 2.5); // Dynamic aspect ratio
        } else if (ResponsiveUtil.isTablet(context)) {
          crossAxisCount = 2;
          final cardWidth = (w - 16) / 2;
          aspectRatio = (cardWidth / 110).clamp(1.2, 3.0);
        } else {
          // Desktop but could be narrow
          if (w < 600) {
            crossAxisCount = 2;
            final cardWidth = (w - 16) / 2;
            aspectRatio = (cardWidth / 110).clamp(1.2, 2.5);
          } else {
            crossAxisCount = 4;
            final cardWidth = (w - 48) / 4;
            aspectRatio = (cardWidth / 110).clamp(1.1, 3.2);
          }
        }

        return GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: crossAxisCount,
          mainAxisSpacing: 16,
          crossAxisSpacing: 16,
          childAspectRatio: aspectRatio,
          children: [
        // ── Live Attendance % ────────────────────────────────────
        StreamBuilder<List<Map<String, dynamic>>>(
          stream: _attendanceStream,
          initialData: const [],
          builder: (context, attendanceSnapshot) {
            String value = '…';
            String trend = 'Connecting...';
            
            if (_profilesData != null && attendanceSnapshot.hasData) {
              final staffProfiles = _profilesData!.where((p) => p['role'] != 'admin').toList();
              final staffIds = staffProfiles.map((p) => p['id']).toSet();
              
              final totalStaff = staffProfiles.length;
              final presentToday = attendanceSnapshot.data!.where((a) => staffIds.contains(a['user_id']) && a['check_in'] != null).length;
              
              final pct = totalStaff > 0 ? ((presentToday / totalStaff) * 100).toStringAsFixed(0) : '0';
              value = '$pct%';
              trend = '$presentToday / $totalStaff staff present';
            } else if (_isLoadingSummary) {
              trend = 'Syncing...';
            }

            return _StatCard(
              title: 'Staff Attendance', 
              value: value, 
              icon: Icons.people_outline, 
              trend: trend, 
              color: Colors.blueAccent
            );
          },
        ),
        // ── Collection (Egress Optimized) ───────────────────────────
        () {
          String value = '…';
          String trend = 'This Month';
          if (_financialSummary != null) {
            final total = (_financialSummary!['breakdown']?['fees'] as num? ?? 0).toDouble();
            final count = _financialSummary!['month_counts']?['fees'] ?? 0;
            
            final lakh = total / 100000;
            value = lakh >= 1 ? '₹${lakh.toStringAsFixed(2)}L' : '₹${(total / 1000).toStringAsFixed(1)}K';
            trend = '$count payments this month';
          } else if (_isLoadingSummary) {
            trend = 'Loading...';
          }
          return _StatCard(title: 'Collection', value: value, icon: Icons.account_balance_wallet, trend: trend);
        }(),
        // ── Expenses (Egress Optimized) ───────────────────────────
        () {
          String value = '…';
          String trend = 'This Month';
          if (_financialSummary != null) {
            final total = (_financialSummary!['breakdown']?['expenses'] as num? ?? 0).toDouble();
            final count = _financialSummary!['month_counts']?['expenses'] ?? 0;
            
            final lakh = total / 100000;
            value = lakh >= 1 ? '₹${lakh.toStringAsFixed(2)}L' : '₹${(total / 1000).toStringAsFixed(1)}K';
            trend = '$count exp this month';
          } else if (_isLoadingSummary) {
            trend = 'Loading...';
          }
          return _StatCard(title: 'Expenses', value: value, icon: Icons.receipt_long, trend: trend, color: Colors.orange);
        }(),
        // ── Salary (Egress Optimized) ───────────────────────────
        () {
          String value = '…';
          String trend = 'Paid This Month';
          if (_financialSummary != null) {
            final total = (_financialSummary!['breakdown']?['salaries'] as num? ?? 0).toDouble();
            final count = _financialSummary!['month_counts']?['salaries'] ?? 0;

            final lakh = total / 100000;
            value = lakh >= 1 ? '₹${lakh.toStringAsFixed(2)}L' : '₹${(total / 1000).toStringAsFixed(1)}K';
            trend = '$count slips generated';
          } else if (_isLoadingSummary) {
            trend = 'Loading...';
          }
          return _StatCard(title: 'Salary Cost', value: value, icon: Icons.payments, trend: trend, color: Colors.redAccent);
        }(),
      ],
        );
      },
    );
  }
}

class _AdminHeaderSection extends StatelessWidget {
  final String quote;
  final String role;
  final Map<String, dynamic>? userProfile;
  final VoidCallback onEditProfile;

  final bool isMobile;

  const _AdminHeaderSection({
    required this.quote,
    required this.role, 
    required this.userProfile, 
    required this.onEditProfile,
    this.isMobile = false,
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

    if (isMobile) {
      return LayoutBuilder(
        builder: (context, constraints) {
          final isUltraCompact = constraints.maxWidth < 240;
          final isTiny = constraints.maxWidth < 110;

          if (isUltraCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isTiny) ...[
                  _buildAvatar(avatarUrl),
                  const SizedBox(height: 8),
                  IconButton(
                    constraints: const BoxConstraints.tightFor(width: 32, height: 32),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.edit_note_rounded, color: Colors.white60, size: 16),
                    onPressed: onEditProfile,
                  ),
                ] else ...[
                  Row(
                    children: [
                      _buildAvatar(avatarUrl),
                      const Spacer(),
                      IconButton(
                        constraints: const BoxConstraints.tightFor(width: 36, height: 36),
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.edit_note_rounded, color: Colors.white60, size: 18),
                        onPressed: onEditProfile,
                      ),
                    ],
                  ),
                ],
                SizedBox(height: isTiny ? 8 : 12),
                Text(
                  'Welcome $fullName!',
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: isTiny ? 16 : 18,
                    fontWeight: FontWeight.bold,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: GoogleFonts.outfit(
                    color: Colors.white.withValues(alpha: 0.6),
                    fontSize: isTiny ? 9 : 10,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: isTiny ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                ),
                SizedBox(height: isTiny ? 8 : 12),
                Text(
                  quote,
                  style: GoogleFonts.outfit(
                    color: Colors.white70,
                    fontSize: isTiny ? 12 : 13,
                  ),
                  maxLines: isTiny ? 5 : null,
                  overflow: isTiny ? TextOverflow.ellipsis : null,
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _buildAvatar(avatarUrl),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Welcome $fullName!',
                          style: GoogleFonts.outfit(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          subtitle,
                          style: GoogleFonts.outfit(
                            color: Colors.white.withValues(alpha: 0.6),
                            fontSize: 10,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.edit_note_rounded, color: Colors.white60, size: 20),
                    onPressed: onEditProfile,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Text(
                quote,
                style: GoogleFonts.outfit(
                  color: Colors.white70,
                  fontSize: 13,
                ),
              ),
            ],
          );
        },
      );
    }

    return Row(
      children: [
        _buildAvatar(avatarUrl),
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
                    icon: const Icon(Icons.search_rounded, color: Color(0xFFF9A825)),
                    onPressed: () => showSearch(context: context, delegate: UniversalSearchDelegate()),
                    tooltip: 'Quick Search (Students, Staff, Fees)',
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

  Widget _buildAvatar(String? avatarUrl) {
    return GestureDetector(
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
            radius: isMobile ? 24 : 32,
            backgroundColor: Colors.white24,
            backgroundImage: avatarUrl != null ? NetworkImage(avatarUrl) : null,
            child: avatarUrl == null 
              ? Icon(Icons.person_rounded, color: Colors.white.withValues(alpha: 0.8), size: isMobile ? 24 : 32)
              : null,
          ),
        ),
      ),
    );
  }
}

class _AdminDashboardModules extends ConsumerWidget {
  final String role;
  final Stream<List<List<Map<String, dynamic>>>>? staffIntelStream;
  final Stream<List<Map<String, dynamic>>>? notificationsStream;
  const _AdminDashboardModules({
    required this.role,
    this.staffIntelStream,
    this.notificationsStream,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final access = AccessControlService();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final isMobile = ResponsiveUtil.isMobile(context);
            final isTablet = ResponsiveUtil.isTablet(context);
            final width = constraints.maxWidth;
            final crossAxisCount = isMobile ? 1 : (isTablet ? 2 : 4);
            const spacing = 16.0;
            final cardWidth = crossAxisCount == 1
                ? width
                : (width - (spacing * (crossAxisCount - 1))) / crossAxisCount;
            final childAspectRatio = crossAxisCount == 1
                ? (cardWidth / 92).clamp(1.0, 2.8)
                : (isTablet ? 2.5 : 2.8);
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: crossAxisCount,
              mainAxisSpacing: spacing,
              crossAxisSpacing: spacing,
              childAspectRatio: childAspectRatio,
              children: [
                if (access.hasPermission(role, UserPermission.manageFinances))
                  _HoverMenuCard(
                    title: 'Staff Finances',
                    description: 'Salary & Advances',
                    icon: Icons.account_balance_wallet_rounded,
                    isPrimary: true,
                    onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.staffFinances),
                  ),

                if (access.hasPermission(role, UserPermission.manageAttendance))
                  _HoverMenuCard(
                    title: 'Attendance IQ',
                    description: 'Live & Reports',
                    icon: Icons.insights_rounded,
                    isPrimary: true,
                    onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.attendanceIntelligence),
                  ),
                if (access.hasPermission(role, UserPermission.manageStaff))
                  StreamBuilder<List<List<Map<String, dynamic>>>>(
                    stream: staffIntelStream,
                    builder: (context, snapshot) {
                      final leaves = snapshot.data?[0] ?? [];
                      final swaps = snapshot.data?[1] ?? [];
                      final totalCount = leaves.length + swaps.length;

                      return _HoverMenuCard(
                        title: 'Staff Intel',
                        description: 'Records, Shifts & Leaves',
                        icon: Icons.badge_rounded,
                        isPrimary: true,
                        badgeCount: totalCount,
                        badgeColor: totalCount > 0 ? Colors.redAccent : Colors.grey,
                        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.staffIntel),
                      );
                    }
                  ),
                if (access.hasPermission(role, UserPermission.manageStudents))
                  _HoverMenuCard(
                    title: 'Students',
                    description: 'Records & Parents',
                    icon: Icons.school_rounded,
                    isPrimary: true,
                    onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.students),
                  ),
              ].whereType<Widget>().toList(),
            );
          },
        ),
        
        const SizedBox(height: 48),

        if (access.canView(role, 'Acad Years') || access.canView(role, 'Finance & Insights') || access.canView(role, 'Broadcast') || role == 'admin')
          _buildSectionHeader('Administration'),
        if (access.canView(role, 'Acad Years') || access.canView(role, 'Finance & Insights') || access.canView(role, 'Broadcast') || role == 'admin')
          _buildGrid(context, ref, [
            if (access.canView(role, 'Acad Years'))
              _GridItemData('Acad Years', Icons.history_edu_rounded, ViewId.academicYears),
            if (access.canView(role, 'Finance & Insights') || role == 'admin')
              _GridItemData('Finance & Insights', Icons.insights_rounded, ViewId.financeInsights),
            if (access.canView(role, 'Broadcast'))
              _GridItemData('Broadcast', Icons.campaign_rounded, ViewId.broadcast),
          ], extraWidgets: [
            if (access.hasPermission(role, UserPermission.manageStaff))
              StreamBuilder<List<Map<String, dynamic>>>(
                stream: notificationsStream,
                builder: (context, snapshot) {
                  final unreadCount = snapshot.hasData ? snapshot.data!.where((n) => n['is_read'] == false).length : 0;
                  return _HoverMenuCard(
                    title: 'Staff Alerts',
                    icon: Icons.mail_rounded,
                    badgeCount: unreadCount,
                    badgeColor: Colors.redAccent,
                    onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.staffAlerts),
                  );
                }
              ),
          ]),

        if (access.hasPermission(role, UserPermission.manageInventory) || access.hasPermission(role, UserPermission.manageStaff))
          _buildSectionHeader('Asset & Operational Hub'),
        if (access.hasPermission(role, UserPermission.manageInventory) || access.hasPermission(role, UserPermission.manageStaff))
          _buildGrid(context, ref, [
            if (access.hasPermission(role, UserPermission.manageInventory))
              _GridItemData('Asset & Charges', Icons.inventory_2_rounded, ViewId.assetCharges),
          ]),




        _buildSectionHeader('Utilities'),
        _buildGrid(context, ref, [
          _GridItemData('Calendar', Icons.event_note_rounded, ViewId.calendar),
          _GridItemData('Export Data', Icons.file_download_rounded, ViewId.exportData),
        ]),
      ],
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title.toUpperCase(),
            style: GoogleFonts.outfit(
              fontWeight: FontWeight.w900,
              fontSize: 12,
              color: Colors.white38,
              letterSpacing: 1.2,
            ),
          ),
          const SizedBox(height: 8),
          Divider(color: Colors.white.withValues(alpha: 0.05), thickness: 0.5),
        ],
      ),
    );
  }

  Widget _buildGrid(BuildContext context, WidgetRef ref, List<_GridItemData> items, {List<Widget>? extraWidgets}) {
    return LayoutBuilder(
      builder: (context, constraints) {
        int crossAxisCount;
        double childAspectRatio;
        final width = constraints.maxWidth;
        
        if (width < 320) {
          crossAxisCount = 1;
          childAspectRatio = (width / 92).clamp(1.0, 2.6);
        } else if (ResponsiveUtil.isDesktop(context)) {
          crossAxisCount = 5;
          childAspectRatio = 3.2; 
        } else if (ResponsiveUtil.isTablet(context)) {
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
                onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(i.viewId),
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
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final c = color ?? const Color(0xFFF9A825);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 180 || constraints.maxHeight < 96;
        final ultraCompact = constraints.maxWidth < 120 || constraints.maxHeight < 76;
        final iconSize = ultraCompact ? 12.0 : (compact ? 13.0 : 14.0);
        final valueSize = ultraCompact ? 14.0 : (compact ? 15.0 : 16.0);
        final titleSize = ultraCompact ? 9.0 : 10.0;
        final trendSize = ultraCompact ? 7.0 : 8.0;
        final verticalGap = ultraCompact ? 2.0 : (compact ? 3.0 : 4.0);

        return Container(
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.05),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: c.withValues(alpha: 0.1)),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
            ],
          ),
          padding: EdgeInsets.all(ultraCompact ? 10 : 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, color: c, size: iconSize),
              SizedBox(height: verticalGap),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  value,
                  style: GoogleFonts.outfit(
                    color: Colors.white,
                    fontSize: valueSize,
                    fontWeight: FontWeight.bold,
                    height: 1.0,
                  ),
                ),
              ),
              SizedBox(height: verticalGap),
              Flexible(
                child: Text(
                  title,
                  style: GoogleFonts.outfit(
                    color: Colors.white70,
                    fontSize: titleSize,
                    height: 1.0,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              SizedBox(height: ultraCompact ? 1 : 2),
              Flexible(
                child: Text(
                  trend,
                  style: GoogleFonts.outfit(
                    color: Colors.white.withValues(alpha: 0.5),
                    fontSize: trendSize,
                    height: 1.0,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _GridItemData {
  final String title;
  final IconData icon;
  final ViewId viewId;
  _GridItemData(this.title, this.icon, this.viewId);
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
  bool get isDark => Theme.of(context).brightness == Brightness.dark;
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
    return LayoutBuilder(
      builder: (context, constraints) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final compact = constraints.maxWidth < 180 || constraints.maxHeight < 80;
        final ultraCompact = constraints.maxWidth < 140 || constraints.maxHeight < 52;
        final hideDescription = constraints.maxHeight < 44 || constraints.maxWidth < 115;
        final iconPadding = ultraCompact
            ? 5.0
            : (compact ? 8.0 : (widget.isPrimary ? 12.0 : 10.0));
        final iconSize = ultraCompact
            ? (widget.isPrimary ? 18.0 : 16.0)
            : (compact
                ? (widget.isPrimary ? 28.0 : 22.0)
                : (widget.isPrimary ? 36.0 : 28.0));
        final horizontalPadding = ultraCompact
            ? 8.0
            : (compact ? 12.0 : (widget.isPrimary ? 20.0 : 16.0));
        final verticalPadding = ultraCompact ? 4.0 : 8.0;
        final gap = ultraCompact ? 6.0 : (compact ? 10.0 : 14.0);
        final titleSize = ultraCompact ? 11.0 : (widget.isPrimary ? 15.0 : 13.0);
        final descriptionSize = ultraCompact ? 9.0 : 11.0;
        final titleMaxLines = ultraCompact ? 2 : (compact ? 2 : (ResponsiveUtil.isMobile(context) ? 2 : 1));
        final descriptionMaxLines = ultraCompact ? 1 : (compact ? 1 : (ResponsiveUtil.isMobile(context) ? 2 : 1));

        final baseGradient = isDark
            ? (widget.isPrimary
                ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A120D), Color(0xFF160D0B)])
                : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF160D0B), Color(0xFF0F0A09)]))
            : (widget.isPrimary
                ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFFF8E1), Color(0xFFFAF3E0)])
                : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFAF3E0), Color(0xFFF5E6CC)]));

        final hoverGradient = isDark
            ? (widget.isPrimary
                ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3E2723), Color(0xFF2A120D)])
                : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF2A120D), Color(0xFF160D0B)]))
            : (widget.isPrimary
                ? const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFFAF3E0), Color(0xFFF5E6CC)])
                : const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF5E6CC), Color(0xFFEEDCBB)]));

        const brandGold = Color(0xFFF9A825);
        final defaultBorder = isDark
            ? (widget.isPrimary ? brandGold.withValues(alpha: 0.3) : Colors.white12)
            : (widget.isPrimary ? brandGold.withValues(alpha: 0.5) : Colors.black12);
        final hoverBorder = brandGold.withValues(alpha: 0.6);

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
                padding: EdgeInsets.symmetric(
                  horizontal: horizontalPadding,
                  vertical: verticalPadding,
                ),
                decoration: BoxDecoration(
                  gradient: _isHovering ? hoverGradient : baseGradient,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: _isHovering ? hoverBorder : defaultBorder, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: _isHovering ? 25 : 20,
                      offset: Offset(0, _isHovering ? 12 : 8),
                    ),
                    if (widget.isPrimary && isDark)
                      BoxShadow(
                        color: const Color(0xFFF9A825).withValues(alpha: _isHovering ? 0.2 : 0.1),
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
                            padding: EdgeInsets.all(iconPadding),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: RadialGradient(
                                colors: [
                                  const Color(0xFFF9A825).withValues(alpha: 0.15),
                                  Colors.transparent,
                                ],
                                stops: const [0.0, 1.0],
                              ),
                            ),
                            child: Icon(
                              widget.icon,
                              color: const Color(0xFFF9A825),
                              size: iconSize,
                            ),
                          ),
                        ),
                        SizedBox(width: gap),
                        Expanded(
                          child: Column(
                            mainAxisAlignment: ultraCompact ? MainAxisAlignment.start : MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                widget.title,
                                style: GoogleFonts.outfit(
                                  fontSize: titleSize,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFFF5F5F5),
                                  letterSpacing: 0.3,
                                  height: ultraCompact ? 0.95 : null,
                                ),
                                maxLines: titleMaxLines,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (widget.description != null && !hideDescription) ...[
                                SizedBox(height: ultraCompact ? 1 : 2),
                                Text(
                                  widget.description!,
                                  style: GoogleFonts.outfit(
                                    fontSize: descriptionSize,
                                    color: Colors.white.withValues(alpha: 0.6),
                                    height: ultraCompact ? 0.95 : 1.1,
                                  ),
                                  maxLines: descriptionMaxLines,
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
                          padding: EdgeInsets.symmetric(
                            horizontal: ultraCompact ? 6 : 8,
                            vertical: ultraCompact ? 3 : 4,
                          ),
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
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: ultraCompact ? 9 : 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
