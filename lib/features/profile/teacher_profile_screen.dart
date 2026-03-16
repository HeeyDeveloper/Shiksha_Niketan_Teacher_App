import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/repositories/profile_repository.dart';
import 'package:intl/intl.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/navigation/app_navigation_provider.dart';
import '../../data/repositories/resignation_repository.dart';
import '../../data/models/resignation_model.dart';

class TeacherProfileScreen extends ConsumerStatefulWidget {
  const TeacherProfileScreen({super.key});

  @override
  ConsumerState<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends ConsumerState<TeacherProfileScreen> {
  final _profileRepo = ProfileRepository();
  final _resignationRepo = ResignationRepository();
  ProfileModel? _profile;
  ResignationModel? _resignation;
  bool _isLoading = true;
  List<Map<String, dynamic>> _loginHistory = const [];

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    final userId = Supabase.instance.client.auth.currentUser?.id;
    if (userId == null) return;

    try {
      final profile = await _profileRepo.getProfile(userId);
      final history = await Supabase.instance.client
          .from('user_login_history')
          .select()
          .eq('user_id', userId)
          .order('login_at', ascending: false)
          .limit(5);

      final resignation = await _resignationRepo.getResignationStatusForUser(userId);

      setState(() {
        _profile = profile;
        _loginHistory = List<Map<String, dynamic>>.from(history);
        _resignation = resignation;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final primaryColor = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text('My Profile', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _profile == null
              ? const Center(child: Text('Profile not found'))
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 50,
                        backgroundColor: Colors.white10,
                        backgroundImage: _profile!.avatarUrl != null 
                            ? NetworkImage(_profile!.avatarUrl!) 
                            : null,
                        child: _profile!.avatarUrl == null 
                            ? const Icon(Icons.person, size: 50, color: Colors.white24)
                            : null,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        _profile!.fullName,
                        style: GoogleFonts.outfit(fontSize: 24, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        _profile!.role.toUpperCase(),
                        style: GoogleFonts.outfit(color: primaryColor, letterSpacing: 1.2, fontWeight: FontWeight.w600),
                      ),
                      if (_profile!.role != 'admin') ...[
                        const SizedBox(height: 40),
                        _buildInfoTile('Email Address', _profile!.email, Icons.email_outlined),
                        const SizedBox(height: 16),
                        _buildInfoTile('Mobile Number', _profile!.phone ?? 'Not set', Icons.phone_android_rounded),
                        const SizedBox(height: 16),
                        if (_profile!.employeeId != null) ...[
                          _buildInfoTile('Employee ID', 'EMP - ${_profile!.employeeId!}', Icons.badge_outlined),
                          const SizedBox(height: 16),
                        ],
                        if (_profile!.department != null) ...[
                          _buildInfoTile('Department', _profile!.department!.toUpperCase(), Icons.account_tree_outlined),
                          const SizedBox(height: 16),
                        ],
                        _buildInfoTile('Payment Mode', _profile!.salaryType.replaceAll('_', ' ').toUpperCase(), Icons.payments_outlined),
                        const SizedBox(height: 16),
                        _buildInfoTile('Basic Salary', '₹${_profile!.basicSalary.toStringAsFixed(0)} / Month', Icons.account_balance_wallet_outlined),
                      ] else ...[
                        const SizedBox(height: 40),
                        _buildInfoTile('Email Address', _profile!.email, Icons.email_outlined),
                      ],
                      if (_profile!.role != 'admin') ...[
                        const SizedBox(height: 32),
                        _buildResignationSection(),
                      ],
                      const SizedBox(height: 32),
                      _buildLoginHistorySection(),
                      const SizedBox(height: 48),
                    ],
                  ),
                ),
    );
  }

  Widget _buildResignationSection() {
    if (_resignation == null) {
      return InkWell(
        onTap: () => ref.read(appNavigationProvider.notifier).navigateTo(ViewId.submitResignation),
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: const Color(0xFF160D0B),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
          ),
          child: Row(
            children: [
              const Icon(Icons.exit_to_app_rounded, color: Colors.orangeAccent, size: 20),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Career Progression', style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12)),
                    const SizedBox(height: 4),
                    Text('Submit Resignation', style: GoogleFonts.outfit(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: Colors.white24),
            ],
          ),
        ),
      );
    }

    Color statusColor;
    switch (_resignation!.status) {
      case ResignationStatus.approved:
        statusColor = Colors.green;
        break;
      case ResignationStatus.rejected:
        statusColor = Colors.red;
        break;
      default:
        statusColor = Colors.orange;
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: statusColor.withValues(alpha: 0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Resignation Status', style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  _resignation!.status.name.toUpperCase(),
                  style: GoogleFonts.outfit(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'LWD: ${DateFormat('dd MMM yyyy').format(_resignation!.lastWorkingDay)}',
            style: GoogleFonts.outfit(color: Colors.white70, fontSize: 14),
          ),
          if (_resignation!.reviewNotes != null && _resignation!.reviewNotes!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Notes: ${_resignation!.reviewNotes}',
              style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12, fontStyle: FontStyle.italic),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildInfoTile(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Row(
        children: [
          Icon(icon, color: Colors.white38, size: 20),
          const SizedBox(width: 16),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: GoogleFonts.outfit(color: Colors.white38, fontSize: 12)),
              const SizedBox(height: 4),
              Text(value, style: GoogleFonts.outfit(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLoginHistorySection() {
    if (_loginHistory.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: const Color(0xFF160D0B),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
        ),
        child: Text(
          'No recent login activity found.',
          style: GoogleFonts.outfit(color: Colors.white54, fontSize: 13),
        ),
      );
    }

    final formatter = DateFormat('dd MMM yyyy • hh:mm a');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Last 5 Logins',
            style: GoogleFonts.outfit(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          ..._loginHistory.map((h) {
            final atStr = h['login_at']?.toString();
            DateTime? ts;
            if (atStr != null) {
              ts = DateTime.tryParse(atStr);
            }
            final tsLabel = ts != null ? formatter.format(ts.toLocal()) : 'Unknown time';
            final device = (h['device_label'] as String?) ?? 'Unknown device';
            final platform = (h['platform'] as String?) ?? 'unknown';
            final method = (h['auth_method'] as String?) ?? 'password';

            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.login_rounded, color: Colors.white38, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          tsLabel,
                          style: GoogleFonts.outfit(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$device • $platform • $method',
                          style: GoogleFonts.outfit(color: Colors.white54, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ],
      ),
    );
  }
}
