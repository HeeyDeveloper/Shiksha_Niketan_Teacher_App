import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../data/repositories/profile_repository.dart';

class TeacherProfileScreen extends StatefulWidget {
  const TeacherProfileScreen({super.key});

  @override
  State<TeacherProfileScreen> createState() => _TeacherProfileScreenState();
}

class _TeacherProfileScreenState extends State<TeacherProfileScreen> {
  final _profileRepo = ProfileRepository();
  ProfileModel? _profile;
  bool _isLoading = true;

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
      setState(() {
        _profile = profile;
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
                        _buildInfoTile('Payment Mode', _profile!.salaryType.replaceAll('_', ' ').toUpperCase(), Icons.payments_outlined),
                        const SizedBox(height: 16),
                        _buildInfoTile('Basic Salary', '₹${_profile!.basicSalary.toStringAsFixed(0)} / Month', Icons.account_balance_wallet_outlined),
                      ] else ...[
                        const SizedBox(height: 40),
                        _buildInfoTile('Email Address', _profile!.email, Icons.email_outlined),
                      ],
                      const SizedBox(height: 48),
                      // SizedBox(
                      //   width: double.infinity,
                      //   height: 56,
                      //   child: OutlinedButton(
                      //     onPressed: () {},
                      //     style: OutlinedButton.styleFrom(
                      //       shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      //       side: BorderSide(color: Colors.white12),
                      //     ),
                      //     child: Text('Edit Profile', style: GoogleFonts.outfit(color: Colors.white)),
                      //   ),
                      // ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildInfoTile(String label, String value, IconData icon) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF160D0B),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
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
}
