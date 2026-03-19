// ignore_for_file: use_build_context_synchronously

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../data/models/leave_policy_model.dart';
import '../../data/repositories/leave_repository.dart';
import '../../data/services/access_control_service.dart';

class LeavePolicyConfigurationScreen extends StatefulWidget {
  final bool showAppBar;
  const LeavePolicyConfigurationScreen({super.key, this.showAppBar = true});

  @override
  State<LeavePolicyConfigurationScreen> createState() => _LeavePolicyConfigurationScreenState();
}

class _LeavePolicyConfigurationScreenState extends State<LeavePolicyConfigurationScreen> {
  final _leaveRepo = LeaveRepository();
  final _access = AccessControlService();
  bool _isLoading = true;
  List<LeavePolicyModel> _policies = [];

  bool get _canEditStaffIntel => _access.currentUserCanEdit('Staff Intel');

  @override
  void initState() {
    super.initState();
    _loadPolicies();
  }

  Future<void> _loadPolicies() async {
    setState(() => _isLoading = true);
    try {
      final policies = await _leaveRepo.getLeavePolicies();
      setState(() {
        _policies = policies;
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load policies: $e'), backgroundColor: Colors.red),
        );
      }
      setState(() => _isLoading = false);
    }
  }

  Future<void> _updatePolicy(LeavePolicyModel policy) async {
    if (!_canEditStaffIntel) return;
    try {
      await Supabase.instance.client
          .from('leave_policy_configuration')
          .update(policy.toJson())
          .eq('leave_type', policy.leaveType);
      
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Policy updated successfully'), backgroundColor: Colors.green),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update policy: $e'), backgroundColor: Colors.red),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.showAppBar) return _buildBody(context);

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A1A),
      appBar: AppBar(
        title: Text('Leave Policy & Configuration', style: GoogleFonts.outfit(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
      ),
      body: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    return _isLoading
        ? const Center(child: CircularProgressIndicator())
        : ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: _policies.length,
            itemBuilder: (context, index) {
              final policy = _policies[index];
              return _LeavePolicyCard(
                policy: policy,
                canEdit: _canEditStaffIntel,
                onChanged: (updated) {
                  setState(() => _policies[index] = updated);
                  _updatePolicy(updated);
                },
              );
            },
          );
  }
}

class _LeavePolicyCard extends StatelessWidget {
  final LeavePolicyModel policy;
  final bool canEdit;
  final Function(LeavePolicyModel) onChanged;

  const _LeavePolicyCard({required this.policy, required this.canEdit, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: Colors.white.withValues(alpha: 0.05),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ExpansionTile(
        title: Text(policy.displayName, style: GoogleFonts.outfit(fontWeight: FontWeight.bold, color: Colors.white)),
        subtitle: Text(
          '${policy.isLimited ? "Limited (${policy.academicYearLimit})" : "Unlimited"} · ${policy.salaryDeductionRule.toUpperCase()}',
          style: GoogleFonts.outfit(color: Colors.white60, fontSize: 12),
        ),
        childrenPadding: const EdgeInsets.all(16),
        children: [
          _buildToggle('Is Limited', policy.isLimited, (val) {
            onChanged(LeavePolicyModel(
              leaveType: policy.leaveType,
              displayName: policy.displayName,
              isLimited: val,
              academicYearLimit: policy.academicYearLimit,
              monthlyAccrualAmount: policy.monthlyAccrualAmount,
              accrualEligibilityMinDays: policy.accrualEligibilityMinDays,
              maxCarryForward: policy.maxCarryForward,
              salaryDeductionRule: policy.salaryDeductionRule,
              documentationRequiredDays: policy.documentationRequiredDays,
              reversalBehavior: policy.reversalBehavior,
              minLeadHours: policy.minLeadHours,
              maxHolidaysForAccrual: policy.maxHolidaysForAccrual,
              isActive: policy.isActive,
            ));
          }),
          _buildNumberField('Academic Year Limit', policy.academicYearLimit, (val) {
            onChanged(LeavePolicyModel(
              leaveType: policy.leaveType,
              displayName: policy.displayName,
              isLimited: policy.isLimited,
              academicYearLimit: val,
              monthlyAccrualAmount: policy.monthlyAccrualAmount,
              accrualEligibilityMinDays: policy.accrualEligibilityMinDays,
              maxCarryForward: policy.maxCarryForward,
              salaryDeductionRule: policy.salaryDeductionRule,
              documentationRequiredDays: policy.documentationRequiredDays,
              reversalBehavior: policy.reversalBehavior,
              minLeadHours: policy.minLeadHours,
              maxHolidaysForAccrual: policy.maxHolidaysForAccrual,
              isActive: policy.isActive,
            ));
          }),
          if (policy.isLimited) ...[
            _buildNumberField('Monthly Accrual', policy.monthlyAccrualAmount, (val) {
              onChanged(LeavePolicyModel(
                leaveType: policy.leaveType,
                displayName: policy.displayName,
                isLimited: policy.isLimited,
                academicYearLimit: policy.academicYearLimit,
                monthlyAccrualAmount: val,
                accrualEligibilityMinDays: policy.accrualEligibilityMinDays,
                maxCarryForward: policy.maxCarryForward,
                salaryDeductionRule: policy.salaryDeductionRule,
                documentationRequiredDays: policy.documentationRequiredDays,
                reversalBehavior: policy.reversalBehavior,
                minLeadHours: policy.minLeadHours,
                maxHolidaysForAccrual: policy.maxHolidaysForAccrual,
                isActive: policy.isActive,
              ));
            }),
            _buildNumberField('Min Days for Accrual', policy.accrualEligibilityMinDays.toDouble(), (val) {
              onChanged(LeavePolicyModel(
                leaveType: policy.leaveType,
                displayName: policy.displayName,
                isLimited: policy.isLimited,
                academicYearLimit: policy.academicYearLimit,
                monthlyAccrualAmount: policy.monthlyAccrualAmount,
                accrualEligibilityMinDays: val.toInt(),
                maxCarryForward: policy.maxCarryForward,
                salaryDeductionRule: policy.salaryDeductionRule,
                documentationRequiredDays: policy.documentationRequiredDays,
                reversalBehavior: policy.reversalBehavior,
                minLeadHours: policy.minLeadHours,
                maxHolidaysForAccrual: policy.maxHolidaysForAccrual,
                isActive: policy.isActive,
              ));
            }),
          ],
          _buildNumberField('Holiday Accrual Threshold (Max Holidays)', policy.maxHolidaysForAccrual.toDouble(), (val) {
            onChanged(LeavePolicyModel(
              leaveType: policy.leaveType,
              displayName: policy.displayName,
              isLimited: policy.isLimited,
              academicYearLimit: policy.academicYearLimit,
              monthlyAccrualAmount: policy.monthlyAccrualAmount,
              accrualEligibilityMinDays: policy.accrualEligibilityMinDays,
              maxCarryForward: policy.maxCarryForward,
              salaryDeductionRule: policy.salaryDeductionRule,
              documentationRequiredDays: policy.documentationRequiredDays,
              reversalBehavior: policy.reversalBehavior,
              minLeadHours: policy.minLeadHours,
              maxHolidaysForAccrual: val.toInt(),
              isActive: policy.isActive,
            ));
          }),
          _buildNumberField('Min Lead Time (Hours)', policy.minLeadHours.toDouble(), (val) {
            onChanged(LeavePolicyModel(
              leaveType: policy.leaveType,
              displayName: policy.displayName,
              isLimited: policy.isLimited,
              academicYearLimit: policy.academicYearLimit,
              monthlyAccrualAmount: policy.monthlyAccrualAmount,
              accrualEligibilityMinDays: policy.accrualEligibilityMinDays,
              maxCarryForward: policy.maxCarryForward,
              salaryDeductionRule: policy.salaryDeductionRule,
              documentationRequiredDays: policy.documentationRequiredDays,
              reversalBehavior: policy.reversalBehavior,
              minLeadHours: val.toInt(),
              maxHolidaysForAccrual: policy.maxHolidaysForAccrual,
              isActive: policy.isActive,
            ));
          }),
          _buildDropdown(
            'Salary Deduction',
            policy.salaryDeductionRule,
            ['paid', 'unpaid'],
            (val) {
              onChanged(LeavePolicyModel(
                leaveType: policy.leaveType,
                displayName: policy.displayName,
                isLimited: policy.isLimited,
                academicYearLimit: policy.academicYearLimit,
                monthlyAccrualAmount: policy.monthlyAccrualAmount,
                accrualEligibilityMinDays: policy.accrualEligibilityMinDays,
                maxCarryForward: policy.maxCarryForward,
                salaryDeductionRule: val!,
                documentationRequiredDays: policy.documentationRequiredDays,
                reversalBehavior: policy.reversalBehavior,
                minLeadHours: policy.minLeadHours,
                maxHolidaysForAccrual: policy.maxHolidaysForAccrual,
                isActive: policy.isActive,
              ));
            },
          ),
          _buildDropdown(
            'Reversal Behavior',
            policy.reversalBehavior,
            ['credit_back', 'no_reversion'],
            (val) {
              onChanged(LeavePolicyModel(
                leaveType: policy.leaveType,
                displayName: policy.displayName,
                isLimited: policy.isLimited,
                academicYearLimit: policy.academicYearLimit,
                monthlyAccrualAmount: policy.monthlyAccrualAmount,
                accrualEligibilityMinDays: policy.accrualEligibilityMinDays,
                maxCarryForward: policy.maxCarryForward,
                salaryDeductionRule: policy.salaryDeductionRule,
                documentationRequiredDays: policy.documentationRequiredDays,
                reversalBehavior: val!,
                minLeadHours: policy.minLeadHours,
                maxHolidaysForAccrual: policy.maxHolidaysForAccrual,
                isActive: policy.isActive,
              ));
            },
          ),
        ],
      ),
    );
  }

  Widget _buildToggle(String label, bool value, Function(bool) onChanged) {
    return ListTile(
      title: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 14)),
      trailing: Switch(value: value, onChanged: canEdit ? onChanged : null),
    );
  }

  Widget _buildNumberField(String label, double value, Function(double) onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 14))),
          SizedBox(
            width: 80,
            child: TextField(
              controller: TextEditingController(text: value.toString()),
              enabled: canEdit,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                border: OutlineInputBorder(),
              ),
              onSubmitted: (val) {
                if (!canEdit) return;
                final parsed = double.tryParse(val);
                if (parsed != null) onChanged(parsed);
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDropdown(String label, String value, List<String> options, Function(String?) onChanged) {
    return ListTile(
      title: Text(label, style: const TextStyle(color: Colors.white70, fontSize: 14)),
      trailing: DropdownButton<String>(
        value: value,
        dropdownColor: const Color(0xFF2A2A2A),
        items: options.map((o) => DropdownMenuItem(value: o, child: Text(o.toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 12)))).toList(),
        onChanged: canEdit ? onChanged : null,
      ),
    );
  }
}
