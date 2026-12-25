import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/company_license.dart';
import '../providers/attendance_provider.dart';
import '../widgets/glass_container.dart';
import '../widgets/glass_dialog.dart';
import '../widgets/neu_button.dart';

class SuperAdminScreen extends StatefulWidget {
  const SuperAdminScreen({super.key});

  @override
  State<SuperAdminScreen> createState() => _SuperAdminScreenState();
}

class _SuperAdminScreenState extends State<SuperAdminScreen> {
  final _searchController = TextEditingController();
  List<CompanyLicense> _companies = [];
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadCompanies();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadCompanies() async {
    setState(() => _isLoading = true);
    final provider = Provider.of<AttendanceProvider>(context, listen: false);
    final list = await provider.firebaseService.getAllCompanyLicenses();
    
    // If empty, ensure current company exists in list
    if (list.isEmpty) {
      final current = provider.currentLicense ??
          CompanyLicense.defaultLicense(code: provider.currentCompanyCode);
      await provider.firebaseService.saveCompanyLicense(current);
      list.add(current);
    }

    if (mounted) {
      setState(() {
        _companies = list;
        _isLoading = false;
      });
    }
  }

  List<CompanyLicense> get _filteredCompanies {
    if (_searchQuery.trim().isEmpty) return _companies;
    final q = _searchQuery.trim().toLowerCase();
    return _companies.where((c) {
      return c.companyName.toLowerCase().contains(q) ||
          c.companyCode.toLowerCase().contains(q) ||
          c.planName.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white70 : const Color(0xFF64748B);

    final totalCompanies = _companies.length;
    final activeCompanies = _companies.where((c) => c.isActive && !c.isExpired).length;
    final suspendedCompanies = _companies.where((c) => !c.isActive).length;
    final totalSeats = _companies.fold<int>(0, (sum, c) => sum + c.maxActiveUsers);

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.transparent,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: textColor),
          onPressed: () => Navigator.pop(context),
        ),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF2E65FF).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.admin_panel_settings_rounded, color: Color(0xFF2E65FF), size: 22),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  provider.translate('super_admin_portal'),
                  style: TextStyle(color: textColor, fontSize: 18, fontWeight: FontWeight.bold),
                ),
                Text(
                  'Multi-Tenant SaaS Licensing & Quota Control',
                  style: TextStyle(color: subtextColor, fontSize: 11),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: NeuButton(
              onPressed: () => _showAddCompanyDialog(context, provider),
              icon: const Icon(Icons.add_business_rounded, size: 16),
              label: provider.translate('add_new_company'),
              variant: NeuButtonVariant.primary,
              height: 38,
              fontSize: 12.5,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadCompanies,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Summary KPIs
                    _buildKpiRow(
                      isDark: isDark,
                      totalCompanies: totalCompanies,
                      activeCompanies: activeCompanies,
                      suspendedCompanies: suspendedCompanies,
                      totalSeats: totalSeats,
                    ),
                    const SizedBox(height: 20),

                    // Search & Controls Bar
                    Row(
                      children: [
                        Expanded(
                          child: Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1E293B) : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
                              ),
                            ),
                            child: TextField(
                              controller: _searchController,
                              style: TextStyle(color: textColor, fontSize: 13),
                              onChanged: (val) => setState(() => _searchQuery = val),
                              decoration: InputDecoration(
                                hintText: 'Search clients by name, company code or plan...',
                                hintStyle: TextStyle(color: subtextColor, fontSize: 12.5),
                                prefixIcon: Icon(Icons.search_rounded, color: subtextColor, size: 20),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(vertical: 12),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        IconButton(
                          icon: const Icon(Icons.refresh_rounded),
                          tooltip: 'Refresh list',
                          onPressed: _loadCompanies,
                          color: textColor,
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Company Cards List
                    if (_filteredCompanies.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 40),
                        child: Center(
                          child: Text(
                            'No client companies found.',
                            style: TextStyle(color: subtextColor, fontSize: 14),
                          ),
                        ),
                      )
                    else
                      for (final comp in _filteredCompanies) ...[
                        _buildCompanyCard(context, provider, comp, isDark),
                        const SizedBox(height: 14),
                      ],
                  ],
                ),
              ),
            ),
    );
  }

  Widget _buildKpiRow({
    required bool isDark,
    required int totalCompanies,
    required int activeCompanies,
    required int suspendedCompanies,
    required int totalSeats,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final isMobile = constraints.maxWidth < 700;
        final chips = [
          _buildKpiCard(
            label: 'Total Clients',
            value: '$totalCompanies',
            icon: Icons.business_rounded,
            color: const Color(0xFF2E65FF),
            isDark: isDark,
          ),
          _buildKpiCard(
            label: 'Active Clients',
            value: '$activeCompanies',
            icon: Icons.check_circle_rounded,
            color: const Color(0xFF10B981),
            isDark: isDark,
          ),
          _buildKpiCard(
            label: 'Suspended / Expired',
            value: '$suspendedCompanies',
            icon: Icons.pause_circle_rounded,
            color: const Color(0xFFEF4444),
            isDark: isDark,
          ),
          _buildKpiCard(
            label: 'Total User Seats',
            value: '$totalSeats',
            icon: Icons.people_alt_rounded,
            color: const Color(0xFF8B5CF6),
            isDark: isDark,
          ),
        ];

        if (isMobile) {
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in chips) ...[
                  SizedBox(width: 180, child: c),
                  const SizedBox(width: 12),
                ],
              ],
            ),
          );
        }

        return Row(
          children: [
            for (int i = 0; i < chips.length; i++) ...[
              Expanded(child: chips[i]),
              if (i < chips.length - 1) const SizedBox(width: 12),
            ],
          ],
        );
      },
    );
  }

  Widget _buildKpiCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? Colors.white60 : Colors.black54,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompanyCard(
    BuildContext context,
    AttendanceProvider provider,
    CompanyLicense comp,
    bool isDark,
  ) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white70 : const Color(0xFF64748B);
    final isCurrent = comp.companyCode.toLowerCase() == provider.currentCompanyCode.toLowerCase();
    final isExpired = comp.isExpired;
    final isActive = comp.isActive && !isExpired;

    return GlassContainer(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Logo / Avatar
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  gradient: (comp.logoBase64 != null && comp.logoBase64!.isNotEmpty)
                      ? null
                      : LinearGradient(
                          colors: isActive
                              ? [const Color(0xFF2E65FF), const Color(0xFF8B5CF6)]
                              : [Colors.grey.shade600, Colors.grey.shade800],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isDark ? Colors.white12 : Colors.black12,
                  ),
                ),
                child: (comp.logoBase64 != null && comp.logoBase64!.isNotEmpty)
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(11),
                        child: Image.memory(
                          base64Decode(comp.logoBase64!),
                          width: 48,
                          height: 48,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Center(
                            child: Text(
                              comp.companyName.isNotEmpty
                                  ? comp.companyName.substring(0, 1).toUpperCase()
                                  : 'C',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                        ),
                      )
                    : Center(
                        child: Text(
                          comp.companyName.isNotEmpty
                              ? comp.companyName.substring(0, 1).toUpperCase()
                              : 'C',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold),
                        ),
                      ),
              ),
              const SizedBox(width: 14),

              // Title and Code
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            comp.companyName,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (isCurrent) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2E65FF).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: const Text(
                              'CURRENT',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2E65FF)),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        Text(
                          'Code: ${comp.companyCode}',
                          style: TextStyle(color: subtextColor, fontSize: 12, fontWeight: FontWeight.w500),
                        ),
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF8B5CF6).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            comp.planName,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF8B5CF6)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Status Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: isActive
                      ? const Color(0xFF10B981).withValues(alpha: 0.15)
                      : const Color(0xFFEF4444).withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(
                    color: isActive
                        ? const Color(0xFF10B981).withValues(alpha: 0.4)
                        : const Color(0xFFEF4444).withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isActive ? Icons.check_circle_rounded : Icons.cancel_rounded,
                      size: 13,
                      color: isActive ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      isActive ? 'Active' : (isExpired ? 'Expired' : 'Suspended'),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isActive ? const Color(0xFF059669) : const Color(0xFFDC2626),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 14),

          // Quota & Expiration Details
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              // Max Users Info
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFF2E65FF).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.group_outlined, size: 16, color: Color(0xFF2E65FF)),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${comp.maxActiveUsers} Max Users',
                          style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          'Workforce Seat Limit',
                          style: TextStyle(color: subtextColor, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Expiry Date Info
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(Icons.calendar_month_outlined, size: 16, color: Color(0xFFF59E0B)),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          DateFormat('yyyy-MM-dd').format(comp.subscriptionExpiresAt),
                          style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${comp.daysRemaining} days left',
                          style: TextStyle(color: subtextColor, fontSize: 11),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Modules / Feature Access Summary Chip (tappable)
              Builder(
                builder: (ctx) {
                  final enabledCount = comp.enabledModulesCount;
                  final totalCount = AppModules.all.length;
                  final disabledKeys = comp.disabledModuleKeys;
                  final allOn = disabledKeys.isEmpty;
                  final badgeColor = allOn ? const Color(0xFF10B981) : const Color(0xFFF59E0B);
                  final offLabels = disabledKeys
                      .take(2)
                      .map((k) {
                        final def = AppModules.findByKey(k);
                        if (def == null) return k;
                        final tr = provider.translate(def.translationKey);
                        return tr == def.translationKey ? def.fallbackLabel : tr;
                      })
                      .toList();
                  final extraOff = disabledKeys.length - offLabels.length;
                  final subtitleText = allOn
                      ? provider.translate('all_modules_enabled')
                      : '${provider.translate('modules_off_prefix')}: ${offLabels.join(', ')}${extraOff > 0 ? ' +$extraOff' : ''}';

                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () => _showModulesDialog(context, provider, comp),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: badgeColor.withValues(alpha: isDark ? 0.08 : 0.06),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: badgeColor.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(7),
                            decoration: BoxDecoration(
                              color: badgeColor.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(Icons.widgets_outlined, size: 16, color: badgeColor),
                          ),
                          const SizedBox(width: 10),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                provider
                                    .translate('modules_enabled_count')
                                    .replaceAll('{count}', '$enabledCount')
                                    .replaceAll('{total}', '$totalCount'),
                                style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.w700),
                              ),
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 220),
                                child: Text(
                                  subtitleText,
                                  style: TextStyle(color: subtextColor, fontSize: 11),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Actions Toolbar
          Container(
            padding: const EdgeInsets.only(top: 14),
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(
                  color: isDark ? Colors.white12 : Colors.black.withValues(alpha: 0.06),
                  width: 1,
                ),
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                // Switch to this company (if not current)
                if (!isCurrent)
                  NeuButton(
                    onPressed: () async {
                      await provider.setCompanyCode(comp.companyCode);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Switched active workspace to "${comp.companyName}"'),
                            backgroundColor: const Color(0xFF10B981),
                          ),
                        );
                      }
                      _loadCompanies();
                    },
                    icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                    label: 'Switch To',
                    variant: NeuButtonVariant.primary,
                    height: 34,
                    fontSize: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                  ),

                // 1-Click Toggle Active / Suspend
                NeuButton(
                  onPressed: () async {
                    final updated = comp.copyWith(isActive: !comp.isActive);
                    await provider.saveCompanyLicense(updated);
                    _loadCompanies();
                  },
                  icon: Icon(comp.isActive ? Icons.pause_circle_outline : Icons.play_circle_outline, size: 15),
                  label: comp.isActive ? 'Suspend' : 'Activate',
                  variant: comp.isActive ? NeuButtonVariant.warning : NeuButtonVariant.primary,
                  height: 34,
                  fontSize: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),

                // Edit Company Info & Logo
                NeuButton(
                  onPressed: () => _showEditCompanyDialog(context, provider, comp),
                  icon: const Icon(Icons.edit_note_rounded, size: 15),
                  label: 'Edit Info & Logo',
                  variant: NeuButtonVariant.whitePill,
                  height: 34,
                  fontSize: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),

                // Configure Modules & Feature Permissions
                NeuButton(
                  onPressed: () => _showModulesDialog(context, provider, comp),
                  icon: const Icon(Icons.tune_rounded, size: 15),
                  label: provider.translate('module_permissions'),
                  variant: NeuButtonVariant.whitePill,
                  height: 34,
                  fontSize: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),

                // Edit Max Users
                NeuButton(
                  onPressed: () => _showEditUsersDialog(context, provider, comp),
                  icon: const Icon(Icons.people_alt_outlined, size: 15),
                  label: 'Set User Limit',
                  variant: NeuButtonVariant.whitePill,
                  height: 34,
                  fontSize: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),

                // Extend Subscription
                NeuButton(
                  onPressed: () => _showExtendDialog(context, provider, comp),
                  icon: const Icon(Icons.more_time_rounded, size: 15),
                  label: 'Extend Plan',
                  variant: NeuButtonVariant.whitePill,
                  height: 34,
                  fontSize: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),

                // View / Copy Login Credentials
                NeuButton(
                  onPressed: () => _showCredentialsDialog(context, comp),
                  icon: const Icon(Icons.vpn_key_rounded, size: 15),
                  label: 'Login Details',
                  variant: NeuButtonVariant.whitePill,
                  height: 34,
                  fontSize: 12,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                ),

                // Permanently Delete Company & All Data
                if (comp.companyCode.toLowerCase() != 'amada')
                  NeuButton(
                    onPressed: () => _showDeleteCompanyDialog(context, provider, comp),
                    icon: const Icon(Icons.delete_forever_rounded, size: 15),
                    label: provider.translate('delete_company'),
                    variant: NeuButtonVariant.danger,
                    height: 34,
                    fontSize: 12,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Dialog to permanently delete a company with all its data
  void _showDeleteCompanyDialog(
    BuildContext context,
    AttendanceProvider provider,
    CompanyLicense comp,
  ) {
    final codeController = TextEditingController();
    bool isDeleting = false;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final targetCode = comp.companyCode.trim().toLowerCase();

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final isMatch = codeController.text.trim().toLowerCase() == targetCode;
            return AlertDialog(
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.delete_forever_rounded, color: Color(0xFFEF4444), size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      provider.translate('delete_company_confirm_title'),
                      style: TextStyle(
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.3)),
                      ),
                      child: Text(
                        provider.translate('delete_company_confirm_msg'),
                        style: const TextStyle(
                          color: Color(0xFFEF4444),
                          fontSize: 12.5,
                          height: 1.45,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${comp.companyName} (${comp.companyCode})',
                      style: TextStyle(
                        color: isDark ? Colors.white70 : const Color(0xFF334155),
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      provider.translate('delete_company_type_code').replaceAll('{code}', comp.companyCode),
                      style: TextStyle(
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: codeController,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: comp.companyCode,
                        prefixIcon: const Icon(Icons.business_rounded, size: 18),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: isDeleting ? null : () => Navigator.pop(ctx),
                  child: Text(provider.translate('cancel')),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFDC2626),
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: Colors.grey.shade400,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  onPressed: (!isMatch || isDeleting)
                      ? null
                      : () async {
                          setDialogState(() => isDeleting = true);
                          try {
                            await provider.purgeCompany(comp.companyCode);
                            if (ctx.mounted) Navigator.pop(ctx);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(provider.translate('company_deleted_success')),
                                  backgroundColor: const Color(0xFF10B981),
                                ),
                              );
                            }
                            _loadCompanies();
                          } catch (e) {
                            setDialogState(() => isDeleting = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text('Error: $e'),
                                  backgroundColor: const Color(0xFFEF4444),
                                ),
                              );
                            }
                          }
                        },
                  icon: isDeleting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.delete_forever_rounded, size: 18),
                  label: Text(
                    isDeleting ? 'Deleting...' : provider.translate('delete_company'),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // Helper to pick and compress company logo
  Future<void> _pickCompanyLogo(
    void Function(void Function()) setDialogState,
    void Function(String?) onLogoSelected,
  ) async {
    try {
      final picker = ImagePicker();
      final picked = await picker.pickImage(source: ImageSource.gallery);
      if (picked != null) {
        final bytes = await picked.readAsBytes();
        final decoded = img.decodeImage(bytes);
        if (decoded != null) {
          final resized = img.copyResize(decoded, width: 300);
          final compressed = img.encodeJpg(resized, quality: 75);
          setDialogState(() {
            onLogoSelected(base64Encode(compressed));
          });
        }
      }
    } catch (e) {
      debugPrint('Error picking company logo: $e');
    }
  }

  Widget _buildLogoPickerSection({
    required BuildContext context,
    required String? logoBase64,
    required VoidCallback onPick,
    required VoidCallback onRemove,
    required bool isDark,
    required Color textColor,
    required Color subtextColor,
  }) {
    return Center(
      child: Column(
        children: [
          InkWell(
            onTap: onPick,
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: 86,
              height: 86,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E283C) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: (logoBase64 != null && logoBase64.isNotEmpty)
                      ? const Color(0xFF2E65FF)
                      : (isDark ? Colors.white24 : Colors.black12),
                  width: 1.5,
                ),
                boxShadow: [
                  if (logoBase64 != null && logoBase64.isNotEmpty)
                    BoxShadow(
                      color: const Color(0xFF2E65FF).withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                ],
              ),
              child: (logoBase64 != null && logoBase64.isNotEmpty)
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(14.5),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(
                            base64Decode(logoBase64),
                            fit: BoxFit.cover,
                          ),
                          Positioned(
                            bottom: 0,
                            left: 0,
                            right: 0,
                            child: Container(
                              color: Colors.black54,
                              padding: const EdgeInsets.symmetric(vertical: 2.5),
                              child: const Text(
                                'Change',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.add_photo_alternate_outlined,
                          size: 28,
                          color: Color(0xFF2E65FF),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Upload Logo',
                          style: TextStyle(
                            color: textColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 6),
          if (logoBase64 != null && logoBase64.isNotEmpty)
            TextButton.icon(
              onPressed: onRemove,
              icon: const Icon(Icons.delete_outline, size: 14, color: Color(0xFFEF4444)),
              label: const Text(
                'Remove Logo',
                style: TextStyle(color: Color(0xFFEF4444), fontSize: 11),
              ),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            )
          else
            Text(
              'PNG, JPG or WEBP (Max 300px)',
              style: TextStyle(color: subtextColor, fontSize: 10),
            ),
        ],
      ),
    );
  }

  // Dialog to Add a New Client Company
  void _showAddCompanyDialog(BuildContext context, AttendanceProvider provider) {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    final maxUsersCtrl = TextEditingController(text: '50');
    final emailCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    String? logoBase64;
    String selectedPlan = 'Standard';
    int selectedDurationMonths = 12;
    Set<String> selectedModules = AppModules.presetForPlan(selectedPlan).toSet();
    bool modulesCustomized = false;

    showGlassDialog(
      context: context,
      title: 'Add New Client Company',
      subtitle: 'Create a new client with license, quota and branding',
      icon: Icons.add_business_rounded,
      content: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final subtextColor = isDark ? Colors.white70 : const Color(0xFF64748B);

          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.72,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildLogoPickerSection(
                    context: ctx,
                    logoBase64: logoBase64,
                    onPick: () => _pickCompanyLogo(setDialogState, (b64) => logoBase64 = b64),
                    onRemove: () => setDialogState(() => logoBase64 = null),
                    isDark: isDark,
                    textColor: textColor,
                    subtextColor: subtextColor,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(color: textColor, fontSize: 13),
                    onChanged: (val) {
                      // Auto generate slug
                      if (codeCtrl.text.isEmpty || codeCtrl.text == nameCtrl.text.toLowerCase().replaceAll(' ', '_')) {
                        setDialogState(() {
                          codeCtrl.text = val.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_');
                        });
                      }
                    },
                    decoration: const InputDecoration(
                      labelText: 'Company Name',
                      hintText: 'e.g. Acme Corporation',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: codeCtrl,
                    style: TextStyle(color: textColor, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Company Code / Slug',
                      hintText: 'e.g. acme',
                      helperText: 'Used by employees to log into their tenant',
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedPlan,
                          dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                          style: TextStyle(color: textColor, fontSize: 13),
                          decoration: const InputDecoration(labelText: 'Plan'),
                          items: const [
                            DropdownMenuItem(value: 'Starter', child: Text('Starter')),
                            DropdownMenuItem(value: 'Standard', child: Text('Standard')),
                            DropdownMenuItem(value: 'Professional', child: Text('Professional')),
                            DropdownMenuItem(value: 'Enterprise', child: Text('Enterprise')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() {
                                selectedPlan = v;
                                if (!modulesCustomized) {
                                  selectedModules = AppModules.presetForPlan(v).toSet();
                                }
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: maxUsersCtrl,
                          keyboardType: TextInputType.number,
                          style: TextStyle(color: textColor, fontSize: 13),
                          decoration: const InputDecoration(
                            labelText: 'Max Users Limit',
                            hintText: '50',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<int>(
                    initialValue: selectedDurationMonths,
                    dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                    style: TextStyle(color: textColor, fontSize: 13),
                    decoration: const InputDecoration(labelText: 'Subscription Duration'),
                    items: const [
                      DropdownMenuItem(value: 1, child: Text('1 Month')),
                      DropdownMenuItem(value: 3, child: Text('3 Months')),
                      DropdownMenuItem(value: 6, child: Text('6 Months')),
                      DropdownMenuItem(value: 12, child: Text('1 Year (12 Months)')),
                      DropdownMenuItem(value: 24, child: Text('2 Years (24 Months)')),
                    ],
                    onChanged: (v) {
                      if (v != null) setDialogState(() => selectedDurationMonths = v);
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: emailCtrl,
                          style: TextStyle(color: textColor, fontSize: 13),
                          decoration: const InputDecoration(
                            labelText: 'Owner Email (Optional)',
                            hintText: 'admin@acme.com',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          style: TextStyle(color: textColor, fontSize: 13),
                          decoration: const InputDecoration(
                            labelText: 'Owner Phone (Optional)',
                            hintText: '+1 234 567 890',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: addressCtrl,
                    style: TextStyle(color: textColor, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Physical Address (Optional)',
                      hintText: 'e.g. 100 Innovation Way, Suite 400',
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Compact Included Modules selector row
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E65FF).withValues(alpha: isDark ? 0.1 : 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF2E65FF).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.widgets_outlined, size: 18, color: Color(0xFF2E65FF)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                provider.translate('included_modules'),
                                style: TextStyle(color: textColor, fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                provider
                                    .translate('modules_enabled_count')
                                    .replaceAll('{count}', '${selectedModules.length}')
                                    .replaceAll('{total}', '${AppModules.all.length}'),
                                style: TextStyle(color: subtextColor, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            _showModulesPickerSheet(
                              context: ctx,
                              provider: provider,
                              title: provider.translate('included_modules'),
                              subtitle: nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : selectedPlan,
                              initialModules: selectedModules,
                              onSave: (updated) {
                                setDialogState(() {
                                  selectedModules = updated;
                                  modulesCustomized = true;
                                });
                              },
                            );
                          },
                          icon: const Icon(Icons.tune_rounded, size: 15),
                          label: Text(provider.translate('customize_modules')),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    style: TextStyle(color: textColor, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Notes / Remarks (Optional)',
                      hintText: 'Billing terms, branch contacts, etc.',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        NeuButton(
          label: 'Create Client',
          variant: NeuButtonVariant.primary,
          height: 38,
          onPressed: () async {
            final name = nameCtrl.text.trim();
            final code = codeCtrl.text.trim().toLowerCase();
            final maxUsers = int.tryParse(maxUsersCtrl.text.trim()) ?? 50;

            if (name.isEmpty || code.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Please enter company name and code.')),
              );
              return;
            }

            final now = DateTime.now();
            final expires = DateTime(now.year, now.month + selectedDurationMonths, now.day);

            final newComp = CompanyLicense(
              companyId: code,
              companyCode: code,
              companyName: name,
              planName: selectedPlan,
              maxActiveUsers: maxUsers,
              subscriptionStartDate: now,
              subscriptionExpiresAt: expires,
              ownerEmail: emailCtrl.text.trim().isNotEmpty ? emailCtrl.text.trim() : null,
              ownerPhone: phoneCtrl.text.trim().isNotEmpty ? phoneCtrl.text.trim() : null,
              address: addressCtrl.text.trim().isNotEmpty ? addressCtrl.text.trim() : null,
              notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
              logoBase64: logoBase64,
              enabledModules: AppModules.allKeys.where(selectedModules.contains).toList(),
              isActive: true,
            );

            Navigator.pop(context);
            await provider.saveCompanyLicense(newComp);
            _loadCompanies();

            if (context.mounted) {
              _showCredentialsDialog(context, newComp);
            }
          },
        ),
      ],
    );
  }

  // Dialog to Edit an Existing Client Company Information & Logo
  void _showEditCompanyDialog(BuildContext context, AttendanceProvider provider, CompanyLicense comp) {
    final nameCtrl = TextEditingController(text: comp.companyName);
    final maxUsersCtrl = TextEditingController(text: comp.maxActiveUsers.toString());
    final emailCtrl = TextEditingController(text: comp.ownerEmail ?? '');
    final phoneCtrl = TextEditingController(text: comp.ownerPhone ?? '');
    final addressCtrl = TextEditingController(text: comp.address ?? '');
    final notesCtrl = TextEditingController(text: comp.notes ?? '');
    String? logoBase64 = comp.logoBase64;
    String selectedPlan = comp.planName;
    Set<String> selectedModules = comp.enabledModules == null
        ? AppModules.allKeys.toSet()
        : comp.enabledModules!.where((k) => AppModules.findByKey(k) != null).toSet();
    bool modulesCustomized = true;
    bool modulesChanged = false;

    showGlassDialog(
      context: context,
      title: 'Edit Company Information',
      subtitle: '${comp.companyName} (${comp.companyCode})',
      icon: Icons.edit_note_rounded,
      content: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final subtextColor = isDark ? Colors.white70 : const Color(0xFF64748B);

          return ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.72,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildLogoPickerSection(
                    context: ctx,
                    logoBase64: logoBase64,
                    onPick: () => _pickCompanyLogo(setDialogState, (b64) => logoBase64 = b64),
                    onRemove: () => setDialogState(() => logoBase64 = null),
                    isDark: isDark,
                    textColor: textColor,
                    subtextColor: subtextColor,
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: nameCtrl,
                    style: TextStyle(color: textColor, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Company Name',
                      hintText: 'e.g. Acme Corporation',
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Readonly Company Code banner
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.tag_rounded, size: 16, color: Color(0xFF8B5CF6)),
                        const SizedBox(width: 8),
                        Text(
                          'Company Code: ',
                          style: TextStyle(color: subtextColor, fontSize: 12),
                        ),
                        Text(
                          comp.companyCode,
                          style: TextStyle(color: textColor, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          initialValue: selectedPlan,
                          dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                          style: TextStyle(color: textColor, fontSize: 13),
                          decoration: const InputDecoration(labelText: 'Plan'),
                          items: const [
                            DropdownMenuItem(value: 'Starter', child: Text('Starter')),
                            DropdownMenuItem(value: 'Standard', child: Text('Standard')),
                            DropdownMenuItem(value: 'Professional', child: Text('Professional')),
                            DropdownMenuItem(value: 'Enterprise', child: Text('Enterprise')),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() {
                                selectedPlan = v;
                                if (!modulesCustomized) {
                                  selectedModules = AppModules.presetForPlan(v).toSet();
                                }
                              });
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: maxUsersCtrl,
                          keyboardType: TextInputType.number,
                          style: TextStyle(color: textColor, fontSize: 13),
                          decoration: const InputDecoration(
                            labelText: 'Max Users Limit',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: emailCtrl,
                          style: TextStyle(color: textColor, fontSize: 13),
                          decoration: const InputDecoration(
                            labelText: 'Owner Email',
                            hintText: 'admin@company.com',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: phoneCtrl,
                          style: TextStyle(color: textColor, fontSize: 13),
                          decoration: const InputDecoration(
                            labelText: 'Owner Phone',
                            hintText: '+1 234 567 890',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: addressCtrl,
                    style: TextStyle(color: textColor, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Physical Address',
                      hintText: 'e.g. 100 Innovation Way, Suite 400',
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Compact Included Modules selector row
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E65FF).withValues(alpha: isDark ? 0.1 : 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF2E65FF).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.widgets_outlined, size: 18, color: Color(0xFF2E65FF)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                provider.translate('included_modules'),
                                style: TextStyle(color: textColor, fontSize: 12.5, fontWeight: FontWeight.w700),
                              ),
                              Text(
                                provider
                                    .translate('modules_enabled_count')
                                    .replaceAll('{count}', '${selectedModules.length}')
                                    .replaceAll('{total}', '${AppModules.all.length}'),
                                style: TextStyle(color: subtextColor, fontSize: 11),
                              ),
                            ],
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () {
                            _showModulesPickerSheet(
                              context: ctx,
                              provider: provider,
                              title: provider.translate('included_modules'),
                              subtitle: nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : selectedPlan,
                              initialModules: selectedModules,
                              onSave: (updated) {
                                setDialogState(() {
                                  selectedModules = updated;
                                  modulesCustomized = true;
                                  modulesChanged = true;
                                });
                              },
                            );
                          },
                          icon: const Icon(Icons.tune_rounded, size: 15),
                          label: Text(provider.translate('customize_modules')),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    style: TextStyle(color: textColor, fontSize: 13),
                    decoration: const InputDecoration(
                      labelText: 'Notes / Remarks',
                      hintText: 'Billing terms, branch contacts, etc.',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        NeuButton(
          label: 'Save Changes',
          variant: NeuButtonVariant.primary,
          height: 38,
          onPressed: () async {
            final name = nameCtrl.text.trim();
            final maxUsers = int.tryParse(maxUsersCtrl.text.trim()) ?? comp.maxActiveUsers;

            if (name.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Company name cannot be empty.')),
              );
              return;
            }

            final updated = comp.copyWith(
              companyName: name,
              planName: selectedPlan,
              maxActiveUsers: maxUsers,
              ownerEmail: emailCtrl.text.trim().isNotEmpty ? emailCtrl.text.trim() : null,
              ownerPhone: phoneCtrl.text.trim().isNotEmpty ? phoneCtrl.text.trim() : null,
              address: addressCtrl.text.trim().isNotEmpty ? addressCtrl.text.trim() : null,
              notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
              logoBase64: logoBase64,
              overrideLogo: true,
              enabledModules: modulesChanged
                  ? AppModules.allKeys.where(selectedModules.contains).toList()
                  : null,
              overrideModules: modulesChanged,
            );

            Navigator.pop(context);
            await provider.saveCompanyLicense(updated);
            _loadCompanies();

            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Updated "${updated.companyName}" successfully.'),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
        ),
      ],
    );
  }

  // Dialog showing client login credentials with 1-click copy
  void _showCredentialsDialog(BuildContext context, CompanyLicense comp) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white70 : const Color(0xFF64748B);
    final adminEmail = comp.ownerEmail != null && comp.ownerEmail!.isNotEmpty
        ? comp.ownerEmail!
        : 'admin@${comp.companyCode}.com';
    const defaultPassword = 'admin123';

    showGlassDialog(
      context: context,
      title: 'Client Login Credentials',
      subtitle: comp.companyName,
      icon: Icons.vpn_key_rounded,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Share these credentials with the client so their administrator can log in:',
            style: TextStyle(color: subtextColor, fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E283C) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: (isDark ? Colors.white : Colors.black).withValues(alpha: 0.08),
              ),
            ),
            child: Column(
              children: [
                _buildCredentialRow('Company Code', comp.companyCode, isDark, textColor),
                const Divider(height: 20),
                _buildCredentialRow('Admin Email', adminEmail, isDark, textColor),
                const Divider(height: 20),
                _buildCredentialRow('Default Password', defaultPassword, isDark, textColor),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Tip: The administrator can also simply use "$adminEmail" or "admin" with "$defaultPassword".',
            style: TextStyle(color: subtextColor, fontSize: 11.5, fontStyle: FontStyle.italic),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        NeuButton(
          label: 'Copy Credentials',
          icon: const Icon(Icons.copy_rounded, size: 15),
          variant: NeuButtonVariant.primary,
          height: 38,
          onPressed: () {
            final text =
                '--- ${comp.companyName} Login ---\nCompany Code: ${comp.companyCode}\nAdmin Email: $adminEmail\nPassword: $defaultPassword\n---------------------------------';
            Clipboard.setData(ClipboardData(text: text));
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Login credentials copied to clipboard!'),
                backgroundColor: Color(0xFF10B981),
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildCredentialRow(String label, String value, bool isDark, Color textColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : Colors.black54, fontWeight: FontWeight.w500),
        ),
        Row(
          children: [
            SelectableText(
              value,
              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: textColor),
            ),
            const SizedBox(width: 6),
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
              },
              child: const Icon(Icons.copy_rounded, size: 14, color: Color(0xFF2E65FF)),
            ),
          ],
        ),
      ],
    );
  }

  // Dialog to configure per-company allowed modules & sections
  void _showModulesDialog(
    BuildContext context,
    AttendanceProvider provider,
    CompanyLicense comp,
  ) {
    final initial = comp.enabledModules == null
        ? AppModules.allKeys.toSet()
        : comp.enabledModules!.where((k) => AppModules.findByKey(k) != null).toSet();

    _showModulesPickerSheet(
      context: context,
      provider: provider,
      title: provider.translate('module_permissions'),
      subtitle: '${comp.companyName} (${comp.companyCode})',
      initialModules: initial,
      onSave: (selected) async {
        final ordered = AppModules.allKeys.where(selected.contains).toList();
        final updated = comp.copyWith(
          enabledModules: ordered,
          overrideModules: true,
        );
        await provider.saveCompanyLicense(updated);
        _loadCompanies();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(provider.translate('modules_saved_success')),
              backgroundColor: const Color(0xFF10B981),
            ),
          );
        }
      },
    );
  }

  IconData _iconForModule(String key) {
    switch (key) {
      case AppModules.history:
        return Icons.history_rounded;
      case AppModules.payroll:
        return Icons.payments_outlined;
      case AppModules.requests:
        return Icons.description_outlined;
      case AppModules.chat:
        return Icons.chat_bubble_outline_rounded;
      case AppModules.aiAssistant:
        return Icons.auto_awesome_rounded;
      case AppModules.structures:
        return Icons.account_tree_outlined;
      case AppModules.shifts:
        return Icons.schedule_rounded;
      case AppModules.groups:
        return Icons.groups_outlined;
      case AppModules.employees:
        return Icons.badge_outlined;
      case AppModules.userManagement:
        return Icons.manage_accounts_outlined;
      case AppModules.approvals:
        return Icons.how_to_reg_outlined;
      case AppModules.holidays:
        return Icons.event_available_outlined;
      case AppModules.locations:
        return Icons.location_on_outlined;
      case AppModules.device:
        return Icons.fingerprint_rounded;
      case AppModules.dailyReport:
        return Icons.bar_chart_rounded;
      case AppModules.periodicReport:
        return Icons.assessment_outlined;
      case AppModules.employeeInfoReport:
        return Icons.contact_page_outlined;
      case AppModules.kpi:
        return Icons.speed_outlined;
      default:
        return Icons.extension_outlined;
    }
  }

  String _moduleLabel(AttendanceProvider provider, AppModuleDefinition def) {
    final tr = provider.translate(def.translationKey);
    return tr == def.translationKey ? def.fallbackLabel : tr;
  }

  void _showModulesPickerSheet({
    required BuildContext context,
    required AttendanceProvider provider,
    required String title,
    required String subtitle,
    required Set<String> initialModules,
    required Function(Set<String> selected) onSave,
  }) {
    final selected = Set<String>.from(initialModules);

    showGlassDialog(
      context: context,
      title: title,
      subtitle: subtitle,
      icon: Icons.tune_rounded,
      content: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);
          final totalCount = AppModules.all.length;
          final countLabel = provider
              .translate('modules_enabled_count')
              .replaceAll('{count}', '${selected.length}')
              .replaceAll('{total}', '$totalCount');

          final categories = [
            (AppModules.categoryGeneral, provider.translate('module_category_general'), const Color(0xFF2563EB)),
            (AppModules.categoryHr, provider.translate('module_category_hr'), const Color(0xFF10B981)),
            (AppModules.categoryReports, provider.translate('module_category_reports'), const Color(0xFF8B5CF6)),
          ];

          return Directionality(
            textDirection: provider.currentLanguageDirection,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 660,
                maxHeight: MediaQuery.of(ctx).size.height * 0.72,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      provider.translate('module_permissions_subtitle'),
                      style: TextStyle(color: subtextColor, fontSize: 12.5),
                    ),
                    const SizedBox(height: 12),

                    // Counter + Enable/Disable All
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF2563EB).withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            countLabel,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF2563EB),
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              onPressed: () {
                                setDialogState(() {
                                  selected
                                    ..clear()
                                    ..addAll(AppModules.allKeys);
                                });
                              },
                              child: Text(
                                provider.translate('enable_all'),
                                style: const TextStyle(fontSize: 12, color: Color(0xFF10B981), fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton(
                              onPressed: () {
                                setDialogState(() => selected.clear());
                              },
                              child: Text(
                                provider.translate('disable_all'),
                                style: const TextStyle(fontSize: 12, color: Color(0xFFEF4444), fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Presets Row
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${provider.translate('module_presets')}:',
                          style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: subtextColor),
                        ),
                        for (final plan in const ['Starter', 'Standard', 'Professional', 'Enterprise'])
                          ActionChip(
                            label: Text(plan, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9),
                            side: BorderSide(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                            onPressed: () {
                              setDialogState(() {
                                selected
                                  ..clear()
                                  ..addAll(AppModules.presetForPlan(plan));
                              });
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Categorized Module Toggle Grid
                    for (final (catKey, catTitle, catColor) in categories) ...[
                      Padding(
                        padding: const EdgeInsets.only(top: 6, bottom: 8),
                        child: Row(
                          children: [
                            Container(
                              width: 4,
                              height: 15,
                              decoration: BoxDecoration(
                                color: catColor,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              catTitle,
                              style: TextStyle(
                                color: textColor,
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                      LayoutBuilder(
                        builder: (gridCtx, box) {
                          final mods = AppModules.byCategory(catKey);
                          final twoCol = box.maxWidth >= 440;
                          final itemWidth = twoCol ? (box.maxWidth - 10) / 2 : box.maxWidth;
                          return Wrap(
                            spacing: 10,
                            runSpacing: 8,
                            children: [
                              for (final mod in mods)
                                SizedBox(
                                  width: itemWidth,
                                  child: Builder(
                                    builder: (_) {
                                      final isOn = selected.contains(mod.key);
                                      return InkWell(
                                        borderRadius: BorderRadius.circular(12),
                                        onTap: () {
                                          setDialogState(() {
                                            if (isOn) {
                                              selected.remove(mod.key);
                                            } else {
                                              selected.add(mod.key);
                                            }
                                          });
                                        },
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 140),
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                          decoration: BoxDecoration(
                                            color: isOn
                                                ? catColor.withValues(alpha: isDark ? 0.16 : 0.08)
                                                : (isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC)),
                                            borderRadius: BorderRadius.circular(12),
                                            border: Border.all(
                                              color: isOn
                                                  ? catColor.withValues(alpha: 0.45)
                                                  : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                                              width: isOn ? 1.2 : 1,
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.all(6),
                                                decoration: BoxDecoration(
                                                  color: isOn
                                                      ? catColor.withValues(alpha: 0.18)
                                                      : (isDark ? Colors.white10 : Colors.grey.shade200),
                                                  borderRadius: BorderRadius.circular(8),
                                                ),
                                                child: Icon(
                                                  _iconForModule(mod.key),
                                                  size: 16,
                                                  color: isOn ? catColor : subtextColor,
                                                ),
                                              ),
                                              const SizedBox(width: 9),
                                              Expanded(
                                                child: Text(
                                                  _moduleLabel(provider, mod),
                                                  style: TextStyle(
                                                    fontSize: 12.5,
                                                    fontWeight: isOn ? FontWeight.w700 : FontWeight.w500,
                                                    color: isOn ? textColor : subtextColor,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ),
                                              SizedBox(
                                                height: 24,
                                                child: Transform.scale(
                                                  scale: 0.78,
                                                  child: Switch(
                                                    value: isOn,
                                                    activeThumbColor: catColor,
                                                    onChanged: (val) {
                                                      setDialogState(() {
                                                        if (val) {
                                                          selected.add(mod.key);
                                                        } else {
                                                          selected.remove(mod.key);
                                                        }
                                                      });
                                                    },
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(provider.translate('cancel')),
        ),
        NeuButton(
          label: provider.translate('save'),
          icon: const Icon(Icons.check_rounded, size: 16),
          variant: NeuButtonVariant.primary,
          height: 38,
          onPressed: () {
            Navigator.pop(context);
            onSave(selected);
          },
        ),
      ],
    );
  }

  // Dialog to Edit Max Users limit for a company
  void _showEditUsersDialog(BuildContext context, AttendanceProvider provider, CompanyLicense comp) {
    final ctrl = TextEditingController(text: '${comp.maxActiveUsers}');
    showGlassDialog(
      context: context,
      title: 'Set Max User Limit',
      subtitle: comp.companyName,
      icon: Icons.people_alt_rounded,
      content: TextField(
        controller: ctrl,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Allowed Active Employees',
          helperText: 'Number of workforce accounts this company can create',
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        NeuButton(
          label: 'Save Limit',
          variant: NeuButtonVariant.primary,
          height: 38,
          onPressed: () async {
            final val = int.tryParse(ctrl.text.trim());
            if (val != null && val > 0) {
              Navigator.pop(context);
              final updated = comp.copyWith(maxActiveUsers: val);
              await provider.saveCompanyLicense(updated);
              _loadCompanies();
            }
          },
        ),
      ],
    );
  }

  // Dialog to Extend Subscription
  void _showExtendDialog(BuildContext context, AttendanceProvider provider, CompanyLicense comp) {
    int addMonths = 12;
    showGlassDialog(
      context: context,
      title: 'Extend Subscription',
      subtitle: comp.companyName,
      icon: Icons.more_time_rounded,
      content: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current expiry: ${DateFormat('yyyy-MM-dd').format(comp.subscriptionExpiresAt)}',
                style: TextStyle(color: textColor, fontSize: 13, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: addMonths,
                dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                style: TextStyle(color: textColor, fontSize: 13),
                decoration: const InputDecoration(labelText: 'Extension Period'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('+ 1 Month')),
                  DropdownMenuItem(value: 3, child: Text('+ 3 Months')),
                  DropdownMenuItem(value: 6, child: Text('+ 6 Months')),
                  DropdownMenuItem(value: 12, child: Text('+ 1 Year (12 Months)')),
                  DropdownMenuItem(value: 24, child: Text('+ 2 Years')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => addMonths = v);
                },
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        NeuButton(
          label: 'Extend',
          variant: NeuButtonVariant.primary,
          height: 38,
          onPressed: () async {
            Navigator.pop(context);
            final base = comp.isExpired ? DateTime.now() : comp.subscriptionExpiresAt;
            final newExpiry = DateTime(base.year, base.month + addMonths, base.day);
            final updated = comp.copyWith(
              subscriptionExpiresAt: newExpiry,
              isActive: true, // Auto-reactivate on renewal
            );
            await provider.saveCompanyLicense(updated);
            _loadCompanies();
          },
        ),
      ],
    );
  }
}
