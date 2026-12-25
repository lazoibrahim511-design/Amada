import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image/image.dart' as img;
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/company_license.dart';
import '../providers/attendance_provider.dart';

class SuperAdminScreen extends StatefulWidget {
  const SuperAdminScreen({super.key});

  @override
  State<SuperAdminScreen> createState() => _SuperAdminScreenState();
}

class _SuperAdminScreenState extends State<SuperAdminScreen> {
  // Amada signature teal-green palette (matching NeuButtonVariant.primary)
  static const Color _greenPrimary = Color(0xFF00BFA5);
  static const Color _greenBright = Color(0xFF00E5CE);
  static const Color _greenInkLight = Color(0xFF00796B);
  static const Color _greenTintLight = Color(0xFFE6FCF8);
  static const Color _greenContainerLight = Color(0xFFCCFBF1);
  static const Color _onGreenTintLight = Color(0xFF0A2342);
  static const Color _greenDark = Color(0xFF00F0D8);
  static const Color _greenDarkEnd = Color(0xFF00CBB4);

  // Semantic accents from Stitch DESIGN.md
  static const Color _violet = Color(0xFF6A1EDB);
  static const Color _violetContainer = Color(0xFFEDE9FE);
  static const Color _onVioletContainer = Color(0xFF3F008E);
  static const Color _amber = Color(0xFFB45309);
  static const Color _amberContainer = Color(0xFFFEF3C7);
  static const Color _onAmberContainer = Color(0xFF78350F);
  static const Color _red = Color(0xFFBA1A1A);
  static const Color _redContainer = Color(0xFFFFDAD6);
  static const Color _onRedContainer = Color(0xFF93000A);

  final _searchController = TextEditingController();
  List<CompanyLicense> _companies = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _statusFilter = 'all'; // all | active | suspended | expired | inactive
  String _planFilter = 'all'; // all | Starter | Standard | Professional | Enterprise
  bool _isTableView = true;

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
    final q = _searchQuery.trim().toLowerCase();
    return _companies.where((c) {
      final matchesSearch = q.isEmpty ||
          c.companyName.toLowerCase().contains(q) ||
          c.companyCode.toLowerCase().contains(q) ||
          c.planName.toLowerCase().contains(q);

      final isExpired = c.isExpired;
      final isActiveOk = c.isActive && !isExpired;
      final matchesStatus = switch (_statusFilter) {
        'active' => isActiveOk,
        'inactive' => !isActiveOk,
        'suspended' => !c.isActive,
        'expired' => c.isActive && isExpired,
        _ => true,
      };

      final matchesPlan = _planFilter == 'all' ||
          c.planName.toLowerCase() == _planFilter.toLowerCase();

      return matchesSearch && matchesStatus && matchesPlan;
    }).toList();
  }

  Color _primary(bool isDark) => isDark ? _greenDark : _greenPrimary;
  Color _primaryInk(bool isDark) => isDark ? _greenDark : _greenInkLight;
  Color _canvasBg(bool isDark) => isDark ? const Color(0xFF0F172A) : const Color(0xFFF8F9FF);
  Color _cardBg(bool isDark) => isDark ? const Color(0xFF1E293B) : Colors.white;
  Color _subtleBg(bool isDark) => isDark ? const Color(0xFF162032) : const Color(0xFFF1F5F9);
  Color _outline(bool isDark) => isDark ? Colors.white.withValues(alpha: 0.12) : const Color(0xFFCBD5E1);
  Color _ink(bool isDark) => isDark ? Colors.white : const Color(0xFF0B1C30);
  Color _inkMuted(bool isDark) => isDark ? Colors.white60 : const Color(0xFF434655);
  Color _inkHint(bool isDark) => isDark ? Colors.white54 : const Color(0xFF64748B);

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'C';
    if (parts.length == 1) {
      return parts[0].length >= 2
          ? parts[0].substring(0, 2).toUpperCase()
          : parts[0].toUpperCase();
    }
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

  String _planLabel(AttendanceProvider provider, String planName) {
    switch (planName.trim().toLowerCase()) {
      case 'starter':
        return provider.translate('saas_plan_starter');
      case 'standard':
        return provider.translate('saas_plan_standard');
      case 'professional':
        return provider.translate('saas_plan_professional');
      case 'enterprise':
        return provider.translate('saas_plan_enterprise');
      default:
        return planName;
    }
  }

  String _moduleLabel(AttendanceProvider provider, AppModuleDefinition def) {
    final tr = provider.translate(def.translationKey);
    return tr == def.translationKey ? def.fallbackLabel : tr;
  }

  String _disabledModulesSummary(AttendanceProvider provider, CompanyLicense comp) {
    final disabledKeys = comp.disabledModuleKeys;
    if (disabledKeys.isEmpty) return provider.translate('all_modules_enabled');
    final offLabels = disabledKeys.take(2).map((k) {
      final def = AppModules.findByKey(k);
      return def != null ? _moduleLabel(provider, def) : k;
    }).toList();
    final extra = disabledKeys.length - offLabels.length;
    return '${provider.translate('modules_off_prefix')}: ${offLabels.join(', ')}${extra > 0 ? ' +$extra' : ''}';
  }

  TextStyle _ts(
    BuildContext context, {
    double size = 14,
    FontWeight weight = FontWeight.w400,
    Color? color,
    String? fontFamily,
    double? letterSpacing,
  }) {
    final base = (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontSize: size,
      fontWeight: weight,
      color: color,
      letterSpacing: letterSpacing,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return fontFamily != null ? base.copyWith(fontFamily: fontFamily) : base;
  }

  InputDecoration _inputDec(
    BuildContext context, {
    required bool isDark,
    String? hint,
    Widget? prefixIcon,
  }) {
    final borderCol = _outline(isDark);
    final prim = _primary(isDark);
    return InputDecoration(
      hintText: hint,
      hintStyle: _ts(context, size: 13.5, color: _inkHint(isDark)),
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: _cardBg(isDark),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderCol),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: borderCol),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: prim, width: 1.5),
      ),
    );
  }

  Widget _buildSquareIconBtn({
    required IconData icon,
    required String tooltip,
    required bool isDark,
    required VoidCallback onTap,
    double size = 36,
    Color? iconColor,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: _cardBg(isDark),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _outline(isDark)),
          ),
          child: Icon(icon, size: 18, color: iconColor ?? _inkMuted(isDark)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final primary = _primary(isDark);

    final totalCompanies = _companies.length;
    final activeCompanies = _companies.where((c) => c.isActive && !c.isExpired).length;
    final inactiveCompanies = _companies.where((c) => !c.isActive || c.isExpired).length;
    final totalSeats = _companies.fold<int>(0, (sum, c) => sum + c.maxActiveUsers);
    final healthPct = totalCompanies == 0 ? 100 : ((activeCompanies * 100) / totalCompanies).round();
    final filtered = _filteredCompanies;

    return Directionality(
      textDirection: provider.currentLanguageDirection,
      child: Scaffold(
        backgroundColor: _canvasBg(isDark),
        body: Column(
          children: [
            // Sticky Compact Top Bar (matching Stitch canvas)
            Container(
              decoration: BoxDecoration(
                color: _cardBg(isDark),
                border: Border(bottom: BorderSide(color: _outline(isDark))),
              ),
              child: SafeArea(
                bottom: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1360),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      child: Row(
                        children: [
                          _buildSquareIconBtn(
                            icon: Icons.arrow_back_rounded,
                            tooltip: provider.translate('saas_back'),
                            isDark: isDark,
                            onTap: () => Navigator.pop(context),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      provider.translate('super_admin_portal'),
                                      style: _ts(context, size: 20, weight: FontWeight.w700, color: _ink(isDark), letterSpacing: -0.2),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isDark ? _greenDark.withValues(alpha: 0.18) : _greenTintLight,
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        provider.translate('saas_badge_super_admin'),
                                        style: _ts(
                                          context,
                                          size: 11.5,
                                          weight: FontWeight.w600,
                                          color: _primaryInk(isDark),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  provider.translate('saas_subtitle'),
                                  style: _ts(context, size: 12, color: _inkMuted(isDark)),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),
                          _buildSquareIconBtn(
                            icon: Icons.refresh_rounded,
                            tooltip: provider.translate('saas_refresh'),
                            isDark: isDark,
                            onTap: _loadCompanies,
                          ),
                          const SizedBox(width: 10),
                          _buildPrimaryBtn(
                            context,
                            isDark,
                            provider.translate('add_new_company'),
                            () => _showAddCompanyDialog(context, provider),
                            icon: Icons.add_rounded,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Main Content
            Expanded(
              child: _isLoading
                  ? Center(child: CircularProgressIndicator(color: primary))
                  : RefreshIndicator(
                      color: primary,
                      onRefresh: _loadCompanies,
                      child: SingleChildScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1360),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final isWide = constraints.maxWidth >= 900;
                                final showTable = isWide && _isTableView;
                                return Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    // 1. 4 Interactive KPI Summary Cards
                                    _buildKpiRow(
                                      context: context,
                                      provider: provider,
                                      isDark: isDark,
                                      totalCompanies: totalCompanies,
                                      activeCompanies: activeCompanies,
                                      inactiveCompanies: inactiveCompanies,
                                      totalSeats: totalSeats,
                                      healthPct: healthPct,
                                    ),
                                    const SizedBox(height: 20),

                                    // 2. Unified Filter Toolbar
                                    _buildToolbar(
                                      context: context,
                                      provider: provider,
                                      isDark: isDark,
                                      isWide: isWide,
                                    ),
                                    const SizedBox(height: 20),

                                    // 3. Directory Table or Cards Grid
                                    if (filtered.isEmpty)
                                      _buildEmptyState(context, provider, isDark)
                                    else if (showTable)
                                      _buildTableView(context, provider, filtered, isDark)
                                    else
                                      _buildCardsView(
                                        context,
                                        provider,
                                        filtered,
                                        constraints.maxWidth,
                                        isDark,
                                      ),
                                  ],
                                );
                              },
                            ),
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // 4 INTERACTIVE KPI SUMMARY CARDS (exact Stitch vertical card layout)
  // ===========================================================================

  Widget _buildKpiRow({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required int totalCompanies,
    required int activeCompanies,
    required int inactiveCompanies,
    required int totalSeats,
    required int healthPct,
  }) {
    final primary = _primary(isDark);
    final items = [
      (
        label: provider.translate('saas_total_clients'),
        value: '$totalCompanies',
        hint: provider.translate('saas_all_tenants'),
        hintColor: _primaryInk(isDark),
        icon: Icons.corporate_fare_rounded,
        iconBg: isDark ? _greenDark.withValues(alpha: 0.2) : _greenTintLight,
        iconFg: _primaryInk(isDark),
        filter: 'all',
        selected: _statusFilter == 'all',
      ),
      (
        label: provider.translate('saas_active_clients'),
        value: '$activeCompanies',
        hint: provider.translate('saas_pct_healthy').replaceAll('{pct}', '$healthPct'),
        hintColor: _primaryInk(isDark),
        icon: Icons.check_circle_rounded,
        iconBg: isDark ? _greenDark.withValues(alpha: 0.2) : _greenContainerLight,
        iconFg: _primaryInk(isDark),
        filter: 'active',
        selected: _statusFilter == 'active',
      ),
      (
        label: provider.translate('saas_suspended_expired'),
        value: '$inactiveCompanies',
        hint: inactiveCompanies == 0
            ? provider.translate('saas_no_issues')
            : provider.translate('saas_needs_attention'),
        hintColor: inactiveCompanies == 0 ? _inkMuted(isDark) : _amber,
        icon: Icons.pause_circle_rounded,
        iconBg: isDark ? _amber.withValues(alpha: 0.22) : _amberContainer,
        iconFg: isDark ? const Color(0xFFFBBF24) : _onAmberContainer,
        filter: 'inactive',
        selected: _statusFilter == 'inactive' || _statusFilter == 'suspended' || _statusFilter == 'expired',
      ),
      (
        label: provider.translate('saas_total_seats'),
        value: '$totalSeats',
        hint: provider.translate('saas_licensed_seats'),
        hintColor: isDark ? const Color(0xFFC4B5FD) : _violet,
        icon: Icons.group_rounded,
        iconBg: isDark ? _violet.withValues(alpha: 0.25) : _violetContainer,
        iconFg: isDark ? const Color(0xFFC4B5FD) : _onVioletContainer,
        filter: null,
        selected: false,
      ),
    ];

    Widget card(dynamic item) {
      final bool isSelected = item.selected;
      final String? filter = item.filter;
      return InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: filter == null
            ? null
            : () {
                setState(() {
                  _statusFilter = (isSelected && filter != 'all') ? 'all' : filter;
                });
              },
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: _cardBg(isDark),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: isSelected ? primary : _outline(isDark),
              width: isSelected ? 2 : 1,
            ),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: const Color(0xFF0B1C30).withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 1),
                ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      item.label,
                      style: _ts(context, size: 13, weight: FontWeight.w600, color: _inkMuted(isDark)),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: item.iconBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(item.icon, size: 18, color: item.iconFg),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    item.value,
                    style: _ts(context, size: 32, weight: FontWeight.w700, color: _ink(isDark), letterSpacing: -0.5),
                  ),
                  Flexible(
                    child: Text(
                      item.hint,
                      style: _ts(context, size: 12, weight: FontWeight.w500, color: item.hintColor),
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
    }

    return LayoutBuilder(
      builder: (_, box) {
        if (box.maxWidth < 740) {
          return GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 12,
            mainAxisSpacing: 12,
            mainAxisExtent: 112,
            children: items.map(card).toList(),
          );
        }
        return Row(
          children: [
            for (int i = 0; i < items.length; i++) ...[
              Expanded(child: card(items[i])),
              if (i < items.length - 1) const SizedBox(width: 16),
            ],
          ],
        );
      },
    );
  }

  // ===========================================================================
  // UNIFIED TOOLBAR (Search + Status Pills + Plan Select + Table/Cards)
  // ===========================================================================

  Widget _buildToolbar({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required bool isWide,
  }) {
    final searchField = ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 420),
      child: TextField(
        controller: _searchController,
        onChanged: (v) => setState(() => _searchQuery = v),
        style: _ts(context, size: 13.5, color: _ink(isDark)),
        decoration: _inputDec(
          context,
          isDark: isDark,
          hint: provider.translate('saas_search_hint'),
          prefixIcon: Icon(Icons.search_rounded, size: 18, color: _inkHint(isDark)),
        ).copyWith(
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.close_rounded, size: 16, color: _inkHint(isDark)),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
        ),
      ),
    );

    final statusPills = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _subtleBg(isDark),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: _outline(isDark)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (key, label) in [
            ('all', provider.translate('all')),
            ('active', provider.translate('active')),
            ('suspended', provider.translate('saas_suspended')),
            ('expired', provider.translate('saas_expired')),
          ])
            _buildSegmentBtn(
              context: context,
              label: label,
              active: _statusFilter == key || (key == 'suspended' && _statusFilter == 'inactive'),
              isDark: isDark,
              onTap: () => setState(() => _statusFilter = key),
            ),
        ],
      ),
    );

    final planDropdown = Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: _cardBg(isDark),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _outline(isDark)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _planFilter,
          isDense: true,
          dropdownColor: _cardBg(isDark),
          borderRadius: BorderRadius.circular(14),
          style: _ts(context, size: 13, weight: FontWeight.w500, color: _ink(isDark)),
          items: [
            DropdownMenuItem(value: 'all', child: Text(provider.translate('saas_all_plans'))),
            DropdownMenuItem(value: 'Starter', child: Text(provider.translate('saas_plan_starter'))),
            DropdownMenuItem(value: 'Standard', child: Text(provider.translate('saas_plan_standard'))),
            DropdownMenuItem(value: 'Professional', child: Text(provider.translate('saas_plan_professional'))),
            DropdownMenuItem(value: 'Enterprise', child: Text(provider.translate('saas_plan_enterprise'))),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _planFilter = v);
          },
        ),
      ),
    );

    final viewToggle = Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: _subtleBg(isDark),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: _outline(isDark)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSegmentBtn(
            context: context,
            icon: Icons.view_list_rounded,
            label: provider.translate('saas_view_table'),
            active: _isTableView,
            isDark: isDark,
            onTap: () => setState(() => _isTableView = true),
          ),
          _buildSegmentBtn(
            context: context,
            icon: Icons.grid_view_rounded,
            label: provider.translate('saas_view_cards'),
            active: !_isTableView,
            isDark: isDark,
            onTap: () => setState(() => _isTableView = false),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: _cardBg(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _outline(isDark)),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0B1C30).withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 1),
            ),
        ],
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(width: isWide ? 360 : double.infinity, child: searchField),
              SingleChildScrollView(scrollDirection: Axis.horizontal, child: statusPills),
              planDropdown,
            ],
          ),
          if (isWide) viewToggle,
        ],
      ),
    );
  }

  Widget _buildSegmentBtn({
    required BuildContext context,
    IconData? icon,
    required String label,
    required bool active,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(50),
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: active ? _cardBg(isDark) : Colors.transparent,
          borderRadius: BorderRadius.circular(50),
          boxShadow: active && !isDark
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 3, offset: const Offset(0, 1))]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, size: 15, color: active ? _ink(isDark) : _inkMuted(isDark)),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: _ts(
                context,
                size: 12,
                weight: FontWeight.w600,
                color: active ? _ink(isDark) : _inkMuted(isDark),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // SHARED BADGES, AVATAR & OVERFLOW MENU
  // ===========================================================================

  Widget _buildCompanyAvatar(CompanyLicense comp, bool isCurrent, bool isDark, {double size = 40}) {
    final hasLogo = comp.logoBase64 != null && comp.logoBase64!.isNotEmpty;
    final isEnterprise = comp.planName.toLowerCase() == 'enterprise';

    final Color bg = isEnterprise
        ? (isDark ? _violet.withValues(alpha: 0.28) : _violetContainer)
        : (isCurrent
            ? (isDark ? _greenDark.withValues(alpha: 0.25) : _greenContainerLight)
            : (isDark ? _greenDark.withValues(alpha: 0.16) : _greenTintLight));
    final Color fg = isEnterprise
        ? (isDark ? const Color(0xFFD8B4FE) : _onVioletContainer)
        : (isDark ? _greenDark : _onGreenTintLight);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.black.withValues(alpha: 0.05)),
      ),
      child: hasLogo
          ? ClipRRect(
              borderRadius: BorderRadius.circular(11),
              child: Image.memory(
                base64Decode(comp.logoBase64!),
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(
                  child: Text(_initials(comp.companyName), style: _ts(context, size: 15, weight: FontWeight.w700, color: fg)),
                ),
              ),
            )
          : Center(
              child: Text(_initials(comp.companyName), style: _ts(context, size: 15, weight: FontWeight.w700, color: fg)),
            ),
    );
  }

  Widget _buildPlanBadge(BuildContext context, AttendanceProvider provider, CompanyLicense comp, bool isDark) {
    final isEnt = comp.planName.toLowerCase() == 'enterprise';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: isEnt
            ? (isDark ? _violet.withValues(alpha: 0.25) : _violetContainer)
            : _subtleBg(isDark),
        borderRadius: BorderRadius.circular(999),
        border: isEnt ? null : Border.all(color: _outline(isDark)),
      ),
      child: Text(
        _planLabel(provider, comp.planName),
        style: _ts(
          context,
          size: 11.5,
          weight: FontWeight.w600,
          color: isEnt ? (isDark ? const Color(0xFFD8B4FE) : _onVioletContainer) : _inkMuted(isDark),
        ),
      ),
    );
  }

  Widget _buildStatusBadge(BuildContext context, AttendanceProvider provider, CompanyLicense comp, bool isDark) {
    final isExpired = comp.isExpired;
    final isActive = comp.isActive && !isExpired;
    final bg = isActive
        ? (isDark ? _greenDark.withValues(alpha: 0.2) : _greenContainerLight)
        : (isExpired
            ? (isDark ? _red.withValues(alpha: 0.22) : _redContainer)
            : (isDark ? _amber.withValues(alpha: 0.22) : _amberContainer));
    final fg = isActive
        ? _primaryInk(isDark)
        : (isExpired
            ? (isDark ? const Color(0xFFFCA5A5) : _onRedContainer)
            : (isDark ? const Color(0xFFFBBF24) : _onAmberContainer));
    final dot = isActive ? _primary(isDark) : (isExpired ? _red : _amber);
    final label = isActive
        ? provider.translate('active')
        : (isExpired ? provider.translate('saas_expired') : provider.translate('saas_suspended'));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(width: 6, height: 6, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
          const SizedBox(width: 5),
          Text(label, style: _ts(context, size: 11.5, weight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }

  Widget _buildOverflowMenu(
    BuildContext context,
    AttendanceProvider provider,
    CompanyLicense comp,
    bool isDark,
  ) {
    final isAmada = comp.companyCode.toLowerCase() == 'amada';
    return PopupMenuButton<String>(
      tooltip: provider.translate('saas_more_actions').replaceAll('{name}', comp.companyName),
      offset: const Offset(0, 38),
      color: _cardBg(isDark),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: _outline(isDark)),
      ),
      elevation: 8,
      onSelected: (action) async {
        switch (action) {
          case 'toggle':
            final updated = comp.copyWith(isActive: !comp.isActive);
            await provider.saveCompanyLicense(updated);
            _loadCompanies();
            break;
          case 'limit':
            _showEditUsersDialog(context, provider, comp);
            break;
          case 'extend':
            _showExtendDialog(context, provider, comp);
            break;
          case 'credentials':
            _showCredentialsDialog(context, comp);
            break;
          case 'delete':
            _showDeleteCompanyDialog(context, provider, comp);
            break;
        }
      },
      child: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          color: _cardBg(isDark),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _outline(isDark)),
        ),
        child: Icon(Icons.more_vert_rounded, size: 18, color: _inkMuted(isDark)),
      ),
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'toggle',
          child: Row(
            children: [
              Icon(
                comp.isActive ? Icons.pause_circle_outline : Icons.play_circle_outline,
                size: 18,
                color: comp.isActive ? _amber : _primary(isDark),
              ),
              const SizedBox(width: 10),
              Text(
                comp.isActive ? provider.translate('saas_suspend') : provider.translate('saas_activate'),
                style: _ts(ctx, color: _ink(isDark)),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'limit',
          child: Row(
            children: [
              Icon(Icons.group_outlined, size: 18, color: _inkMuted(isDark)),
              const SizedBox(width: 10),
              Text(provider.translate('saas_set_user_limit'), style: _ts(ctx, color: _ink(isDark))),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'extend',
          child: Row(
            children: [
              Icon(Icons.event_repeat_rounded, size: 18, color: _inkMuted(isDark)),
              const SizedBox(width: 10),
              Text(provider.translate('saas_extend_plan'), style: _ts(ctx, color: _ink(isDark))),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'credentials',
          child: Row(
            children: [
              Icon(Icons.key_rounded, size: 18, color: _inkMuted(isDark)),
              const SizedBox(width: 10),
              Text(provider.translate('saas_login_details'), style: _ts(ctx, color: _ink(isDark))),
            ],
          ),
        ),
        if (!isAmada) ...[
          const PopupMenuDivider(height: 8),
          PopupMenuItem(
            value: 'delete',
            child: Row(
              children: [
                const Icon(Icons.delete_outline_rounded, size: 18, color: _red),
                const SizedBox(width: 10),
                Text(
                  provider.translate('delete_company'),
                  style: _ts(ctx, weight: FontWeight.w500, color: _red),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildOutlinedActionBtn({
    required BuildContext context,
    required IconData icon,
    required String label,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(50),
      onTap: onTap,
      child: Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: _cardBg(isDark),
          borderRadius: BorderRadius.circular(50),
          border: Border.all(color: _outline(isDark)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: _inkMuted(isDark)),
            const SizedBox(width: 5),
            Text(label, style: _ts(context, size: 12.5, weight: FontWeight.w600, color: _inkMuted(isDark))),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // TABLE VIEW (exact Stitch canvas table structure with green primary)
  // ===========================================================================

  Widget _buildTableView(
    BuildContext context,
    AttendanceProvider provider,
    List<CompanyLicense> companies,
    bool isDark,
  ) {
    final headerStyle = _ts(
      context,
      size: 11.5,
      weight: FontWeight.w600,
      color: _inkMuted(isDark),
      letterSpacing: 0.5,
    );

    return Container(
      decoration: BoxDecoration(
        color: _cardBg(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _outline(isDark)),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0B1C30).withValues(alpha: 0.04),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: LayoutBuilder(
          builder: (_, box) {
            final minTableWidth = box.maxWidth < 1300 ? 1300.0 : box.maxWidth;
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: SizedBox(
                width: minTableWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Subtle light header band (exact Stitch canvas style)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                      decoration: BoxDecoration(
                        color: _subtleBg(isDark),
                        border: Border(bottom: BorderSide(color: _outline(isDark))),
                      ),
                      child: Row(
                        children: [
                          Expanded(flex: 22, child: Text(provider.translate('saas_col_company'), style: headerStyle)),
                          Expanded(flex: 16, child: Text(provider.translate('saas_col_plan_status'), style: headerStyle)),
                          Expanded(flex: 11, child: Text(provider.translate('saas_col_seats'), style: headerStyle)),
                          Expanded(flex: 14, child: Text(provider.translate('saas_col_expiry'), style: headerStyle)),
                          Expanded(flex: 20, child: Text(provider.translate('saas_col_modules'), style: headerStyle)),
                          SizedBox(
                            width: 500,
                            child: Text(provider.translate('saas_col_actions'), textAlign: TextAlign.end, style: headerStyle),
                          ),
                        ],
                      ),
                    ),

                    // Rows
                    for (int i = 0; i < companies.length; i++) ...[
                      if (i > 0) Divider(height: 1, thickness: 1, color: _outline(isDark)),
                      _buildTableRow(context, provider, companies[i], isDark),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildTableRow(
    BuildContext context,
    AttendanceProvider provider,
    CompanyLicense comp,
    bool isDark,
  ) {
    final isCurrent = comp.companyCode.toLowerCase() == provider.currentCompanyCode.toLowerCase();
    final enabledCount = comp.enabledModulesCount;
    final totalCount = AppModules.all.length;
    final allOn = comp.disabledModuleKeys.isEmpty;

    return _HoverRow(
      isDark: isDark,
      isCurrent: isCurrent,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            // Client Company
            Expanded(
              flex: 22,
              child: Row(
                children: [
                  _buildCompanyAvatar(comp, isCurrent, isDark),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                comp.companyName,
                                style: _ts(context, size: 14, weight: FontWeight.w600, color: _ink(isDark)),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isCurrent) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
                                decoration: BoxDecoration(
                                  color: isDark ? _greenDark.withValues(alpha: 0.2) : _greenTintLight,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  provider.translate('saas_current'),
                                  style: _ts(
                                    context,
                                    size: 10,
                                    weight: FontWeight.w700,
                                    color: isDark ? _greenDark : _onGreenTintLight,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 1),
                        Text(
                          provider.translate('saas_code_prefix').replaceAll('{code}', comp.companyCode),
                          style: _ts(
                            context,
                            size: 12,
                            color: _inkHint(isDark),
                            fontFamily: 'monospace',
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Plan & Status
            Expanded(
              flex: 16,
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildPlanBadge(context, provider, comp, isDark),
                  _buildStatusBadge(context, provider, comp, isDark),
                ],
              ),
            ),

            // User Seats
            Expanded(
              flex: 11,
              child: Text(
                provider.translate('saas_max_users').replaceAll('{count}', '${comp.maxActiveUsers}'),
                style: _ts(context, size: 13.5, color: _ink(isDark)),
              ),
            ),

            // Subscription Expiry
            Expanded(
              flex: 14,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    DateFormat('yyyy-MM-dd').format(comp.subscriptionExpiresAt),
                    style: _ts(context, size: 13.5, color: _ink(isDark)),
                  ),
                  Text(
                    comp.isExpired
                        ? provider.translate('saas_expired')
                        : provider.translate('saas_days_left').replaceAll('{days}', '${comp.daysRemaining}'),
                    style: _ts(
                      context,
                      size: 12,
                      color: comp.isExpired ? _red : _inkMuted(isDark),
                    ),
                  ),
                ],
              ),
            ),

            // Modules
            Expanded(
              flex: 20,
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _showModulesDialog(context, provider, comp),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      provider
                          .translate('modules_enabled_count')
                          .replaceAll('{count}', '$enabledCount')
                          .replaceAll('{total}', '$totalCount'),
                      style: _ts(context, size: 13.5, weight: FontWeight.w600, color: _ink(isDark)),
                    ),
                    Text(
                      _disabledModulesSummary(provider, comp),
                      style: _ts(
                        context,
                        size: 12,
                        color: allOn ? _primaryInk(isDark) : _amber,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),

            // Actions (exact Stitch labelled action hierarchy with Amada teal Switch To)
            SizedBox(
              width: 500,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!isCurrent)
                    InkWell(
                      borderRadius: BorderRadius.circular(50),
                      onTap: () => _switchWorkspace(context, provider, comp),
                      child: Container(
                        height: 34,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: isDark ? _greenDark.withValues(alpha: 0.2) : _greenTintLight,
                          borderRadius: BorderRadius.circular(50),
                          border: Border.all(
                            color: _greenPrimary.withValues(alpha: isDark ? 0.4 : 0.3),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.swap_horiz_rounded, size: 16, color: _primaryInk(isDark)),
                            const SizedBox(width: 5),
                            Text(
                              provider.translate('saas_switch_to'),
                              style: _ts(
                                context,
                                size: 12.5,
                                weight: FontWeight.w600,
                                color: _primaryInk(isDark),
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: _subtleBg(isDark),
                        borderRadius: BorderRadius.circular(50),
                        border: Border.all(color: _outline(isDark)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.check_rounded, size: 15, color: _inkMuted(isDark)),
                          const SizedBox(width: 4),
                          Text(
                            provider.translate('saas_active_session'),
                            style: _ts(context, size: 12, weight: FontWeight.w600, color: _inkMuted(isDark)),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(width: 6),
                  _buildOutlinedActionBtn(
                    context: context,
                    icon: Icons.tune_rounded,
                    label: provider.translate('module_permissions'),
                    isDark: isDark,
                    onTap: () => _showModulesDialog(context, provider, comp),
                  ),
                  const SizedBox(width: 6),
                  _buildOutlinedActionBtn(
                    context: context,
                    icon: Icons.edit_outlined,
                    label: provider.translate('saas_edit_info'),
                    isDark: isDark,
                    onTap: () => _showEditCompanyDialog(context, provider, comp),
                  ),
                  const SizedBox(width: 6),
                  _buildOverflowMenu(context, provider, comp, isDark),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // CARDS VIEW (compact 3-col balanced grid)
  // ===========================================================================

  Widget _buildCardsView(
    BuildContext context,
    AttendanceProvider provider,
    List<CompanyLicense> companies,
    double maxWidth,
    bool isDark,
  ) {
    final crossAxisCount = maxWidth >= 1120 ? 3 : (maxWidth >= 680 ? 2 : 1);

    Widget buildCard(CompanyLicense comp) {
      final isCurrent = comp.companyCode.toLowerCase() == provider.currentCompanyCode.toLowerCase();
      final enabledCount = comp.enabledModulesCount;
      final totalCount = AppModules.all.length;
      final allOn = comp.disabledModuleKeys.isEmpty;

      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _cardBg(isDark),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isCurrent ? _primary(isDark) : _outline(isDark),
            width: isCurrent ? 1.5 : 1,
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: const Color(0xFF0B1C30).withValues(alpha: 0.04),
                blurRadius: 6,
                offset: const Offset(0, 1),
              ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _buildCompanyAvatar(comp, isCurrent, isDark),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              comp.companyName,
                              style: _ts(context, size: 15, weight: FontWeight.w600, color: _ink(isDark)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isCurrent) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: isDark ? _greenDark.withValues(alpha: 0.2) : _greenTintLight,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                provider.translate('saas_current'),
                                style: _ts(context, size: 9.5, weight: FontWeight.w700, color: isDark ? _greenDark : _onGreenTintLight),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        provider.translate('saas_code_prefix').replaceAll('{code}', comp.companyCode),
                        style: _ts(context, size: 12, color: _inkHint(isDark), fontFamily: 'monospace'),
                      ),
                    ],
                  ),
                ),
                _buildStatusBadge(context, provider, comp, isDark),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _buildPlanBadge(context, provider, comp, isDark),
                const SizedBox(width: 8),
                Text(
                  provider.translate('saas_max_users').replaceAll('{count}', '${comp.maxActiveUsers}'),
                  style: _ts(context, size: 12.5, color: _inkMuted(isDark)),
                ),
                const Spacer(),
                Text(
                  DateFormat('yyyy-MM-dd').format(comp.subscriptionExpiresAt),
                  style: _ts(context, size: 12.5, color: _ink(isDark)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => _showModulesDialog(context, provider, comp),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: _subtleBg(isDark),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _outline(isDark)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 14, color: allOn ? _primary(isDark) : _amber),
                    const SizedBox(width: 6),
                    Text(
                      provider
                          .translate('modules_enabled_count')
                          .replaceAll('{count}', '$enabledCount')
                          .replaceAll('{total}', '$totalCount'),
                      style: _ts(context, size: 12, weight: FontWeight.w600, color: _ink(isDark)),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        _disabledModulesSummary(provider, comp),
                        style: _ts(context, size: 11.5, color: allOn ? _primary(isDark) : _amber),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.end,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, color: _outline(isDark)),
            const SizedBox(height: 10),
            Row(
              children: [
                if (!isCurrent)
                  Expanded(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(50),
                      onTap: () => _switchWorkspace(context, provider, comp),
                      child: Container(
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isDark ? _greenDark.withValues(alpha: 0.2) : _greenTintLight,
                          borderRadius: BorderRadius.circular(50),
                          border: Border.all(
                            color: _greenPrimary.withValues(alpha: isDark ? 0.4 : 0.3),
                          ),
                        ),
                        child: Text(
                          provider.translate('saas_switch_to'),
                          style: _ts(context, size: 12.5, weight: FontWeight.w600, color: _primaryInk(isDark)),
                        ),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: Container(
                      height: 34,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _subtleBg(isDark),
                        borderRadius: BorderRadius.circular(50),
                        border: Border.all(color: _outline(isDark)),
                      ),
                      child: Text(
                        provider.translate('saas_active_session'),
                        style: _ts(context, size: 12, weight: FontWeight.w600, color: _inkMuted(isDark)),
                      ),
                    ),
                  ),
                const SizedBox(width: 6),
                _buildOutlinedActionBtn(
                  context: context,
                  icon: Icons.edit_outlined,
                  label: provider.translate('edit'),
                  isDark: isDark,
                  onTap: () => _showEditCompanyDialog(context, provider, comp),
                ),
                const SizedBox(width: 6),
                _buildOverflowMenu(context, provider, comp, isDark),
              ],
            ),
          ],
        ),
      );
    }

    if (crossAxisCount == 1) {
      return ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: companies.length,
        separatorBuilder: (_, __) => const SizedBox(height: 12),
        itemBuilder: (_, i) => buildCard(companies[i]),
      );
    }

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisExtent: 214,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
      ),
      itemCount: companies.length,
      itemBuilder: (_, i) => buildCard(companies[i]),
    );
  }

  Widget _buildEmptyState(BuildContext context, AttendanceProvider provider, bool isDark) {
    final hasFilter = _searchQuery.trim().isNotEmpty || _statusFilter != 'all' || _planFilter != 'all';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: _cardBg(isDark),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _outline(isDark)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.business_outlined, size: 40, color: _inkHint(isDark)),
          const SizedBox(height: 12),
          Text(
            provider.translate('saas_no_companies'),
            style: _ts(context, size: 15, weight: FontWeight.w600, color: _ink(isDark)),
          ),
          if (hasFilter) ...[
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: () {
                _searchController.clear();
                setState(() {
                  _searchQuery = '';
                  _statusFilter = 'all';
                  _planFilter = 'all';
                });
              },
              icon: const Icon(Icons.filter_alt_off_rounded, size: 16),
              label: Text(provider.translate('saas_clear_filters')),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _switchWorkspace(
    BuildContext context,
    AttendanceProvider provider,
    CompanyLicense comp,
  ) async {
    await provider.setCompanyCode(comp.companyCode);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.translate('saas_switched_workspace').replaceAll('{name}', comp.companyName)),
          backgroundColor: _greenPrimary,
        ),
      );
    }
    _loadCompanies();
  }

  // ===========================================================================
  // STITCH CLEAN WHITE MODAL SHELL (sticky header + scrollable body + footer)
  // ===========================================================================

  Future<T?> _showStitchModal<T>({
    required BuildContext context,
    required AttendanceProvider provider,
    required Widget header,
    required Widget body,
    required Widget footer,
    double maxWidth = 672,
    Color? borderColorOverride,
  }) {
    return showDialog<T>(
      context: context,
      barrierColor: const Color(0xFF0B1C30).withValues(alpha: 0.5),
      builder: (dialogCtx) {
        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
        return Directionality(
          textDirection: provider.currentLanguageDirection,
          child: Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth,
                maxHeight: MediaQuery.of(dialogCtx).size.height * 0.9,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: _cardBg(isDark),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: borderColorOverride ?? _outline(isDark)),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0B1C30).withValues(alpha: isDark ? 0.45 : 0.16),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                        child: body,
                      ),
                    ),
                    footer,
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildModalHeader({
    required BuildContext context,
    required bool isDark,
    required String title,
    String? subtitle,
    Widget? badge,
    IconData? leadingIcon,
    Color? leadingBg,
    Color? leadingFg,
    Color? titleColor,
    List<Widget> trailingExtra = const [],
    Widget? bottomSection,
    VoidCallback? onClose,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 20, 14),
      decoration: BoxDecoration(
        color: _cardBg(isDark),
        border: Border(bottom: BorderSide(color: _outline(isDark))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (leadingIcon != null) ...[
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: leadingBg ?? _subtleBg(isDark),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(leadingIcon, size: 18, color: leadingFg ?? _inkMuted(isDark)),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          title,
                          style: _ts(context, size: 19, weight: FontWeight.w700, color: titleColor ?? _ink(isDark), letterSpacing: -0.2),
                        ),
                        if (badge != null) badge,
                      ],
                    ),
                    if (subtitle != null && subtitle.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(subtitle, style: _ts(context, size: 12.5, color: _inkMuted(isDark))),
                    ],
                  ],
                ),
              ),
              ...trailingExtra,
              const SizedBox(width: 8),
              _buildSquareIconBtn(
                icon: Icons.close_rounded,
                tooltip: Provider.of<AttendanceProvider>(context, listen: false).translate('close'),
                isDark: isDark,
                size: 32,
                onTap: onClose ?? () => Navigator.pop(context),
              ),
            ],
          ),
          if (bottomSection != null) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: _outline(isDark)),
            const SizedBox(height: 12),
            bottomSection,
          ],
        ],
      ),
    );
  }

  Widget _buildModalFooter({
    required bool isDark,
    Widget? leadingNote,
    required List<Widget> actions,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      decoration: BoxDecoration(
        color: _subtleBg(isDark),
        border: Border(top: BorderSide(color: _outline(isDark))),
      ),
      child: Row(
        children: [
          if (leadingNote != null) Expanded(child: leadingNote) else const Spacer(),
          for (int i = 0; i < actions.length; i++) ...[
            actions[i],
            if (i < actions.length - 1) const SizedBox(width: 10),
          ],
        ],
      ),
    );
  }

  Widget _buildSecondaryBtn(BuildContext context, bool isDark, String label, VoidCallback? onTap) {
    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        foregroundColor: _ink(isDark),
        backgroundColor: _cardBg(isDark),
        side: BorderSide(color: _outline(isDark)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(50)),
      ),
      child: Text(label, style: _ts(context, size: 13, weight: FontWeight.w600, color: _ink(isDark))),
    );
  }

  Widget _buildPrimaryBtn(BuildContext context, bool isDark, String label, VoidCallback? onTap, {IconData? icon}) {
    final enabled = onTap != null;
    final gradient = LinearGradient(
      colors: isDark
          ? const [_greenDark, _greenDarkEnd]
          : const [_greenBright, _greenPrimary],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
    return Opacity(
      opacity: enabled ? 1.0 : 0.45,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(50),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            decoration: BoxDecoration(
              gradient: gradient,
              borderRadius: BorderRadius.circular(50),
              border: Border.all(
                color: const Color(0xFF80FFF3).withValues(alpha: isDark ? 0.5 : 0.4),
              ),
              boxShadow: [
                BoxShadow(
                  color: (isDark ? _greenDark : _greenBright).withValues(alpha: 0.3),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, size: 17, color: _onGreenTintLight),
                  const SizedBox(width: 6),
                ],
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: _onGreenTintLight,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabeledField(BuildContext context, bool isDark, String label, Widget field, {Widget? trailing}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: _ts(context, size: 13, weight: FontWeight.w600, color: _ink(isDark))),
            if (trailing != null) trailing,
          ],
        ),
        const SizedBox(height: 6),
        field,
      ],
    );
  }

  // ===========================================================================
  // LOGO PICKER (exact Stitch light upload card)
  // ===========================================================================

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
          setDialogState(() => onLogoSelected(base64Encode(compressed)));
        }
      }
    } catch (e) {
      debugPrint('Error picking company logo: $e');
    }
  }

  Widget _buildLogoUploadCard({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required String? logoBase64,
    required VoidCallback onPick,
    required VoidCallback onRemove,
  }) {
    final hasLogo = logoBase64 != null && logoBase64.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _subtleBg(isDark),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _outline(isDark)),
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: _cardBg(isDark),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _outline(isDark)),
            ),
            child: hasLogo
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(9),
                    child: Image.memory(base64Decode(logoBase64), fit: BoxFit.cover),
                  )
                : Icon(Icons.business_rounded, size: 26, color: _primary(isDark)),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(provider.translate('saas_company_logo'), style: _ts(context, size: 14, weight: FontWeight.w600, color: _ink(isDark))),
                Text(
                  provider.translate('saas_logo_hint'),
                  style: _ts(context, size: 12, color: _inkMuted(isDark)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton.icon(
            onPressed: onPick,
            icon: const Icon(Icons.upload_rounded, size: 15),
            label: Text(
              hasLogo ? provider.translate('saas_change_logo') : provider.translate('saas_upload_logo'),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: _ink(isDark),
              backgroundColor: _cardBg(isDark),
              side: BorderSide(color: _outline(isDark)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
          if (hasLogo) ...[
            const SizedBox(width: 6),
            TextButton(
              onPressed: onRemove,
              child: Text(provider.translate('saas_remove'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: _red)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildIncludedModulesBar({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required String planName,
    required Set<String> selectedModules,
    required VoidCallback onCustomize,
  }) {
    final disabledKeys = AppModules.all.where((m) => !selectedModules.contains(m.key)).map((m) => m.key).toList();
    final summary = disabledKeys.isEmpty
        ? provider.translate('all_modules_enabled')
        : '${provider.translate('saas_preset_summary').replaceAll('{plan}', _planLabel(provider, planName))} • ${provider.translate('modules_off_prefix')}: ${disabledKeys.take(2).map((k) {
            final d = AppModules.findByKey(k);
            return d != null ? _moduleLabel(provider, d) : k;
          }).join(', ')}${disabledKeys.length > 2 ? ' +${disabledKeys.length - 2}' : ''}';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? _greenDark.withValues(alpha: 0.1) : _greenTintLight.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _outline(isDark)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: isDark ? _greenDark.withValues(alpha: 0.2) : _greenContainerLight,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(Icons.tune_rounded, size: 18, color: isDark ? _greenDark : _onGreenTintLight),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  provider
                      .translate('saas_included_modules_of')
                      .replaceAll('{count}', '${selectedModules.length}')
                      .replaceAll('{total}', '${AppModules.all.length}'),
                  style: _ts(context, size: 13.5, weight: FontWeight.w600, color: _ink(isDark)),
                ),
                Text(
                  summary,
                  style: _ts(context, size: 12, color: _inkMuted(isDark)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(
            onPressed: onCustomize,
            style: OutlinedButton.styleFrom(
              foregroundColor: _primary(isDark),
              backgroundColor: _cardBg(isDark),
              side: BorderSide(color: _outline(isDark)),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: Text(provider.translate('customize_modules'), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // MODAL: ADD NEW CLIENT COMPANY
  // ===========================================================================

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

    final isDarkNow = Theme.of(context).brightness == Brightness.dark;

    _showStitchModal(
      context: context,
      provider: provider,
      maxWidth: 680,
      header: _buildModalHeader(
        context: context,
        isDark: isDarkNow,
        title: provider.translate('saas_add_company_title'),
        subtitle: provider.translate('saas_add_company_subtitle'),
      ),
      body: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildLogoUploadCard(
                context: ctx,
                provider: provider,
                isDark: isDark,
                logoBase64: logoBase64,
                onPick: () => _pickCompanyLogo(setDialogState, (b64) => logoBase64 = b64),
                onRemove: () => setDialogState(() => logoBase64 = null),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('company_name'),
                      TextField(
                        controller: nameCtrl,
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        onChanged: (val) {
                          if (codeCtrl.text.isEmpty ||
                              codeCtrl.text == nameCtrl.text.toLowerCase().replaceAll(' ', '_')) {
                            setDialogState(() {
                              codeCtrl.text = val.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_');
                            });
                          }
                        },
                        decoration: _inputDec(ctx, isDark: isDark, hint: provider.translate('saas_company_name_hint')),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_company_slug_label'),
                      TextField(
                        controller: codeCtrl,
                        style: _ts(ctx, size: 13, color: _ink(isDark), fontFamily: 'monospace'),
                        decoration: _inputDec(ctx, isDark: isDark, hint: provider.translate('saas_company_slug_hint')),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_subscription_plan'),
                      DropdownButtonFormField<String>(
                        initialValue: selectedPlan,
                        dropdownColor: _cardBg(isDark),
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark),
                        items: [
                          DropdownMenuItem(value: 'Starter', child: Text(provider.translate('saas_plan_starter'))),
                          DropdownMenuItem(value: 'Standard', child: Text(provider.translate('saas_plan_standard'))),
                          DropdownMenuItem(value: 'Professional', child: Text(provider.translate('saas_plan_professional'))),
                          DropdownMenuItem(value: 'Enterprise', child: Text(provider.translate('saas_plan_enterprise'))),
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
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_max_users_limit'),
                      TextField(
                        controller: maxUsersCtrl,
                        keyboardType: TextInputType.number,
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark, hint: '50'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_subscription_duration'),
                      DropdownButtonFormField<int>(
                        initialValue: selectedDurationMonths,
                        dropdownColor: _cardBg(isDark),
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark),
                        items: [
                          DropdownMenuItem(value: 1, child: Text(provider.translate('saas_dur_1m'))),
                          DropdownMenuItem(value: 3, child: Text(provider.translate('saas_dur_3m'))),
                          DropdownMenuItem(value: 6, child: Text(provider.translate('saas_dur_6m'))),
                          DropdownMenuItem(value: 12, child: Text(provider.translate('saas_dur_12m'))),
                          DropdownMenuItem(value: 24, child: Text(provider.translate('saas_dur_24m'))),
                        ],
                        onChanged: (v) {
                          if (v != null) setDialogState(() => selectedDurationMonths = v);
                        },
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildIncludedModulesBar(
                context: ctx,
                provider: provider,
                isDark: isDark,
                planName: selectedPlan,
                selectedModules: selectedModules,
                onCustomize: () {
                  _showModulesPickerSheet(
                    context: ctx,
                    provider: provider,
                    companyName: nameCtrl.text.trim().isNotEmpty
                        ? nameCtrl.text.trim()
                        : provider.translate('saas_new_company_fallback'),
                    companyCode: codeCtrl.text.trim().isNotEmpty ? codeCtrl.text.trim() : selectedPlan.toLowerCase(),
                    initialModules: selectedModules,
                    onSave: (updated) {
                      setDialogState(() {
                        selectedModules = updated;
                        modulesCustomized = true;
                      });
                    },
                  );
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_owner_email'),
                      TextField(
                        controller: emailCtrl,
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark, hint: 'owner@company.com'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_owner_phone'),
                      TextField(
                        controller: phoneCtrl,
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark, hint: '+964 750 000 0000'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildLabeledField(
                ctx,
                isDark,
                provider.translate('saas_physical_address'),
                TextField(
                  controller: addressCtrl,
                  style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                  decoration: _inputDec(ctx, isDark: isDark, hint: provider.translate('saas_address_hint')),
                ),
              ),
              const SizedBox(height: 16),
              _buildLabeledField(
                ctx,
                isDark,
                provider.translate('saas_notes_remarks'),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                  decoration: _inputDec(ctx, isDark: isDark, hint: provider.translate('saas_notes_hint')),
                ),
              ),
            ],
          );
        },
      ),
      footer: _buildModalFooter(
        isDark: isDarkNow,
        actions: [
          _buildSecondaryBtn(context, isDarkNow, provider.translate('cancel'), () => Navigator.pop(context)),
          _buildPrimaryBtn(context, isDarkNow, provider.translate('saas_create_client'), () async {
            final name = nameCtrl.text.trim();
            final code = codeCtrl.text.trim().toLowerCase();
            final maxUsers = int.tryParse(maxUsersCtrl.text.trim()) ?? 50;

            if (name.isEmpty || code.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(provider.translate('saas_enter_name_code'))),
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
          }),
        ],
      ),
    );
  }

  // ===========================================================================
  // MODAL: EDIT COMPANY INFORMATION
  // ===========================================================================

  void _showEditCompanyDialog(BuildContext context, AttendanceProvider provider, CompanyLicense comp) {
    final nameCtrl = TextEditingController(text: comp.companyName);
    final codeCtrl = TextEditingController(text: comp.companyCode);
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
    bool modulesChanged = false;

    final isDarkNow = Theme.of(context).brightness == Brightness.dark;

    _showStitchModal(
      context: context,
      provider: provider,
      maxWidth: 680,
      header: _buildModalHeader(
        context: context,
        isDark: isDarkNow,
        title: provider.translate('saas_edit_company_title'),
        subtitle: provider.translate('saas_edit_company_subtitle'),
      ),
      body: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildLogoUploadCard(
                context: ctx,
                provider: provider,
                isDark: isDark,
                logoBase64: logoBase64,
                onPick: () => _pickCompanyLogo(setDialogState, (b64) => logoBase64 = b64),
                onRemove: () => setDialogState(() => logoBase64 = null),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('company_name'),
                      TextField(
                        controller: nameCtrl,
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_company_slug_label'),
                      TextField(
                        controller: codeCtrl,
                        readOnly: true,
                        style: _ts(ctx, size: 13, color: _inkHint(isDark), fontFamily: 'monospace'),
                        decoration: _inputDec(ctx, isDark: isDark).copyWith(fillColor: _subtleBg(isDark)),
                      ),
                      trailing: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: _subtleBg(isDark),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _outline(isDark)),
                        ),
                        child: Text(
                          provider.translate('saas_readonly_on_edit'),
                          style: _ts(ctx, size: 10.5, weight: FontWeight.w600, color: _inkHint(isDark)),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_subscription_plan'),
                      DropdownButtonFormField<String>(
                        initialValue: selectedPlan,
                        dropdownColor: _cardBg(isDark),
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark),
                        items: [
                          DropdownMenuItem(value: 'Starter', child: Text(provider.translate('saas_plan_starter'))),
                          DropdownMenuItem(value: 'Standard', child: Text(provider.translate('saas_plan_standard'))),
                          DropdownMenuItem(value: 'Professional', child: Text(provider.translate('saas_plan_professional'))),
                          DropdownMenuItem(value: 'Enterprise', child: Text(provider.translate('saas_plan_enterprise'))),
                        ],
                        onChanged: (v) {
                          if (v != null) setDialogState(() => selectedPlan = v);
                        },
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_max_users_limit'),
                      TextField(
                        controller: maxUsersCtrl,
                        keyboardType: TextInputType.number,
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildIncludedModulesBar(
                context: ctx,
                provider: provider,
                isDark: isDark,
                planName: selectedPlan,
                selectedModules: selectedModules,
                onCustomize: () {
                  _showModulesPickerSheet(
                    context: ctx,
                    provider: provider,
                    companyName: comp.companyName,
                    companyCode: comp.companyCode,
                    initialModules: selectedModules,
                    onSave: (updated) {
                      setDialogState(() {
                        selectedModules = updated;
                        modulesChanged = true;
                      });
                    },
                  );
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_owner_email'),
                      TextField(
                        controller: emailCtrl,
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark, hint: 'owner@company.com'),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: _buildLabeledField(
                      ctx,
                      isDark,
                      provider.translate('saas_owner_phone'),
                      TextField(
                        controller: phoneCtrl,
                        style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                        decoration: _inputDec(ctx, isDark: isDark, hint: '+964 750 000 0000'),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _buildLabeledField(
                ctx,
                isDark,
                provider.translate('saas_physical_address'),
                TextField(
                  controller: addressCtrl,
                  style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                  decoration: _inputDec(ctx, isDark: isDark),
                ),
              ),
              const SizedBox(height: 16),
              _buildLabeledField(
                ctx,
                isDark,
                provider.translate('saas_notes_remarks'),
                TextField(
                  controller: notesCtrl,
                  maxLines: 2,
                  style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                  decoration: _inputDec(ctx, isDark: isDark),
                ),
              ),
            ],
          );
        },
      ),
      footer: _buildModalFooter(
        isDark: isDarkNow,
        actions: [
          _buildSecondaryBtn(context, isDarkNow, provider.translate('cancel'), () => Navigator.pop(context)),
          _buildPrimaryBtn(context, isDarkNow, provider.translate('save_changes'), () async {
            final name = nameCtrl.text.trim();
            final maxUsers = int.tryParse(maxUsersCtrl.text.trim()) ?? comp.maxActiveUsers;
            if (name.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(provider.translate('saas_name_empty'))),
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
                  content: Text(provider.translate('saas_updated_success').replaceAll('{name}', updated.companyName)),
                  backgroundColor: _greenPrimary,
                ),
              );
            }
          }),
        ],
      ),
    );
  }

  // ===========================================================================
  // MODAL: MODULES & ACCESS PERMISSIONS (exact Stitch 3-col toggle grid)
  // ===========================================================================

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
      companyName: comp.companyName,
      companyCode: comp.companyCode,
      initialModules: initial,
      onSave: (selected) async {
        final ordered = AppModules.allKeys.where(selected.contains).toList();
        final updated = comp.copyWith(enabledModules: ordered, overrideModules: true);
        await provider.saveCompanyLicense(updated);
        _loadCompanies();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(provider.translate('modules_saved_success')), backgroundColor: _greenPrimary),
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
        return Icons.assignment_outlined;
      case AppModules.chat:
        return Icons.chat_bubble_outline_rounded;
      case AppModules.aiAssistant:
        return Icons.smart_toy_outlined;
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
        return Icons.fact_check_outlined;
      case AppModules.holidays:
        return Icons.celebration_outlined;
      case AppModules.locations:
        return Icons.location_on_outlined;
      case AppModules.device:
        return Icons.fingerprint_rounded;
      case AppModules.dailyReport:
        return Icons.today_outlined;
      case AppModules.periodicReport:
        return Icons.date_range_outlined;
      case AppModules.employeeInfoReport:
        return Icons.contact_page_outlined;
      case AppModules.kpi:
        return Icons.insights_outlined;
      default:
        return Icons.extension_outlined;
    }
  }

  void _showModulesPickerSheet({
    required BuildContext context,
    required AttendanceProvider provider,
    required String companyName,
    required String companyCode,
    required Set<String> initialModules,
    required Function(Set<String> selected) onSave,
  }) {
    final selected = Set<String>.from(initialModules);
    String activePreset = '';

    showDialog(
      context: context,
      barrierColor: const Color(0xFF0B1C30).withValues(alpha: 0.5),
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            final isDark = Theme.of(ctx).brightness == Brightness.dark;
            final primary = _primary(isDark);
            final totalCount = AppModules.all.length;
            final countLabel = provider
                .translate('modules_enabled_count')
                .replaceAll('{count}', '${selected.length}')
                .replaceAll('{total}', '$totalCount');

            final categories = [
              (AppModules.categoryGeneral, '${provider.translate('module_category_general')} (5)'),
              (AppModules.categoryHr, '${provider.translate('module_category_hr')} (9)'),
              (AppModules.categoryReports, '${provider.translate('module_category_reports')} (4)'),
            ];

            return Directionality(
              textDirection: provider.currentLanguageDirection,
              child: Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: 900,
                    maxHeight: MediaQuery.of(ctx).size.height * 0.9,
                  ),
                  child: Container(
                    decoration: BoxDecoration(
                      color: _cardBg(isDark),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: _outline(isDark)),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0B1C30).withValues(alpha: isDark ? 0.45 : 0.16),
                          blurRadius: 32,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Header + Presets bar
                        _buildModalHeader(
                          context: ctx,
                          isDark: isDark,
                          title: provider.translate('module_permissions'),
                          subtitle: provider.translate('module_permissions_subtitle'),
                          onClose: () => Navigator.pop(dialogCtx),
                          badge: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                                decoration: BoxDecoration(
                                  color: isDark ? _greenDark.withValues(alpha: 0.2) : _greenContainerLight,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  companyName,
                                  style: _ts(ctx, size: 11.5, weight: FontWeight.w600, color: isDark ? _greenDark : _onGreenTintLight),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _subtleBg(isDark),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: _outline(isDark)),
                                ),
                                child: Text(
                                  companyCode,
                                  style: _ts(ctx, size: 11.5, color: _inkMuted(isDark), fontFamily: 'monospace'),
                                ),
                              ),
                            ],
                          ),
                          trailingExtra: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              decoration: BoxDecoration(
                                color: isDark ? _greenDark.withValues(alpha: 0.2) : _greenTintLight,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                countLabel,
                                style: _ts(ctx, size: 12.5, weight: FontWeight.w700, color: isDark ? _greenDark : _onGreenTintLight),
                              ),
                            ),
                          ],
                          bottomSection: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    '${provider.translate('module_presets')}:',
                                    style: _ts(ctx, size: 12, weight: FontWeight.w600, color: _inkMuted(isDark)),
                                  ),
                                  for (final plan in const ['Starter', 'Standard', 'Professional', 'Enterprise'])
                                    InkWell(
                                      borderRadius: BorderRadius.circular(999),
                                      onTap: () {
                                        setDialogState(() {
                                          activePreset = plan;
                                          selected
                                            ..clear()
                                            ..addAll(AppModules.presetForPlan(plan));
                                        });
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                                        decoration: BoxDecoration(
                                          color: activePreset == plan
                                              ? (isDark ? _greenDark.withValues(alpha: 0.22) : _greenTintLight)
                                              : _cardBg(isDark),
                                          borderRadius: BorderRadius.circular(999),
                                          border: Border.all(
                                            color: activePreset == plan ? primary : _outline(isDark),
                                          ),
                                        ),
                                        child: Text(
                                          _planLabel(provider, plan),
                                          style: _ts(
                                            ctx,
                                            size: 12,
                                            weight: FontWeight.w600,
                                            color: activePreset == plan
                                                ? (isDark ? _greenDark : _onGreenTintLight)
                                                : _inkMuted(isDark),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  TextButton(
                                    onPressed: () => setDialogState(() {
                                      activePreset = 'Enterprise';
                                      selected
                                        ..clear()
                                        ..addAll(AppModules.allKeys);
                                    }),
                                    child: Text(
                                      provider.translate('enable_all'),
                                      style: _ts(ctx, size: 13, weight: FontWeight.w600, color: primary),
                                    ),
                                  ),
                                  Text('|', style: TextStyle(color: _outline(isDark))),
                                  TextButton(
                                    onPressed: () => setDialogState(() {
                                      activePreset = '';
                                      selected.clear();
                                    }),
                                    child: Text(
                                      provider.translate('disable_all'),
                                      style: _ts(ctx, size: 13, weight: FontWeight.w600, color: _inkMuted(isDark)),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),

                        // 3-Column Categorized Toggle Grids
                        Flexible(
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (int cIdx = 0; cIdx < categories.length; cIdx++) ...[
                                  if (cIdx > 0) const SizedBox(height: 22),
                                  Text(
                                    categories[cIdx].$2.toUpperCase(),
                                    style: _ts(ctx, size: 12.5, weight: FontWeight.w700, color: _inkMuted(isDark), letterSpacing: 0.5),
                                  ),
                                  const SizedBox(height: 10),
                                  LayoutBuilder(
                                    builder: (_, box) {
                                      final mods = AppModules.byCategory(categories[cIdx].$1);
                                      final cols = box.maxWidth >= 680 ? 3 : (box.maxWidth >= 420 ? 2 : 1);
                                      final itemW = (box.maxWidth - (cols - 1) * 10) / cols;
                                      return Wrap(
                                        spacing: 10,
                                        runSpacing: 10,
                                        children: [
                                          for (final mod in mods)
                                            SizedBox(
                                              width: itemW,
                                              child: Builder(
                                                builder: (_) {
                                                  final isOn = selected.contains(mod.key);
                                                  return InkWell(
                                                    borderRadius: BorderRadius.circular(8),
                                                    onTap: () {
                                                      setDialogState(() {
                                                        activePreset = '';
                                                        if (isOn) {
                                                          selected.remove(mod.key);
                                                        } else {
                                                          selected.add(mod.key);
                                                        }
                                                      });
                                                    },
                                                    child: AnimatedContainer(
                                                      duration: const Duration(milliseconds: 120),
                                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                                      decoration: BoxDecoration(
                                                        color: isOn ? _cardBg(isDark) : _subtleBg(isDark),
                                                        borderRadius: BorderRadius.circular(8),
                                                        border: Border.all(color: _outline(isDark)),
                                                      ),
                                                      child: Row(
                                                        children: [
                                                          Icon(
                                                            _iconForModule(mod.key),
                                                            size: 18,
                                                            color: isOn ? primary : _inkHint(isDark),
                                                          ),
                                                          const SizedBox(width: 10),
                                                          Expanded(
                                                            child: Text(
                                                              _moduleLabel(provider, mod),
                                                              style: _ts(
                                                                ctx,
                                                                size: 13.5,
                                                                weight: FontWeight.w500,
                                                                color: isOn ? _ink(isDark) : _inkMuted(isDark),
                                                              ),
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                            ),
                                                          ),
                                                          SizedBox(
                                                            height: 24,
                                                            child: Transform.scale(
                                                              scale: 0.8,
                                                              child: Switch(
                                                                value: isOn,
                                                                activeThumbColor: Colors.white,
                                                                activeTrackColor: primary,
                                                                inactiveThumbColor: Colors.white,
                                                                inactiveTrackColor: _outline(isDark),
                                                                trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
                                                                onChanged: (val) {
                                                                  setDialogState(() {
                                                                    activePreset = '';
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
                                ],
                              ],
                            ),
                          ),
                        ),

                        // Footer
                        _buildModalFooter(
                          isDark: isDark,
                          leadingNote: Text(
                            provider.translate('saas_modules_apply_note').replaceAll('{name}', companyName),
                            style: _ts(ctx, size: 12, color: _inkMuted(isDark)),
                          ),
                          actions: [
                            _buildSecondaryBtn(ctx, isDark, provider.translate('cancel'), () => Navigator.pop(dialogCtx)),
                            _buildPrimaryBtn(ctx, isDark, provider.translate('save'), () {
                              Navigator.pop(dialogCtx);
                              onSave(selected);
                            }),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ===========================================================================
  // UTILITY POPUP 1: SET MAX USER LIMIT
  // ===========================================================================

  void _showEditUsersDialog(BuildContext context, AttendanceProvider provider, CompanyLicense comp) {
    final ctrl = TextEditingController(text: '${comp.maxActiveUsers}');
    final isDarkNow = Theme.of(context).brightness == Brightness.dark;

    _showStitchModal(
      context: context,
      provider: provider,
      maxWidth: 480,
      header: _buildModalHeader(
        context: context,
        isDark: isDarkNow,
        leadingIcon: Icons.group_rounded,
        leadingBg: isDarkNow ? _violet.withValues(alpha: 0.25) : _violetContainer,
        leadingFg: isDarkNow ? const Color(0xFFD8B4FE) : _onVioletContainer,
        title: provider.translate('saas_set_max_user_limit_title'),
        subtitle: '${comp.companyName} (${comp.companyCode})',
      ),
      body: Builder(
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: _subtleBg(isDark),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _outline(isDark)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(provider.translate('saas_current_quota'), style: _ts(ctx, size: 12.5, color: _inkMuted(isDark))),
                    Text(
                      provider.translate('saas_max_users').replaceAll('{count}', '${comp.maxActiveUsers}'),
                      style: _ts(ctx, size: 13.5, weight: FontWeight.w600, color: _ink(isDark)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _buildLabeledField(
                ctx,
                isDark,
                provider.translate('saas_new_max_users_limit'),
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  style: _ts(ctx, size: 14, color: _ink(isDark)),
                  decoration: _inputDec(ctx, isDark: isDark),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                provider.translate('saas_max_users_helper'),
                style: _ts(ctx, size: 12, color: _inkMuted(isDark)),
              ),
            ],
          );
        },
      ),
      footer: _buildModalFooter(
        isDark: isDarkNow,
        actions: [
          _buildSecondaryBtn(context, isDarkNow, provider.translate('cancel'), () => Navigator.pop(context)),
          _buildPrimaryBtn(context, isDarkNow, provider.translate('saas_save_limit'), () async {
            final val = int.tryParse(ctrl.text.trim());
            if (val != null && val > 0) {
              Navigator.pop(context);
              await provider.saveCompanyLicense(comp.copyWith(maxActiveUsers: val));
              _loadCompanies();
            }
          }),
        ],
      ),
    );
  }

  // ===========================================================================
  // UTILITY POPUP 2: EXTEND SUBSCRIPTION
  // ===========================================================================

  void _showExtendDialog(BuildContext context, AttendanceProvider provider, CompanyLicense comp) {
    int addMonths = 12;
    final isDarkNow = Theme.of(context).brightness == Brightness.dark;

    _showStitchModal(
      context: context,
      provider: provider,
      maxWidth: 480,
      header: _buildModalHeader(
        context: context,
        isDark: isDarkNow,
        leadingIcon: Icons.event_repeat_rounded,
        leadingBg: isDarkNow ? _greenDark.withValues(alpha: 0.2) : _greenTintLight,
        leadingFg: isDarkNow ? _greenDark : _onGreenTintLight,
        title: provider.translate('saas_extend_subscription_title'),
        subtitle: '${comp.companyName} (${comp.companyCode})',
      ),
      body: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: _subtleBg(isDark),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _outline(isDark)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(provider.translate('saas_current_expiry_date'), style: _ts(ctx, size: 12.5, color: _inkMuted(isDark))),
                    Text(
                      '${DateFormat('yyyy-MM-dd').format(comp.subscriptionExpiresAt)} (${provider.translate('saas_days_left').replaceAll('{days}', '${comp.daysRemaining}')})',
                      style: _ts(ctx, size: 13.5, weight: FontWeight.w600, color: _ink(isDark)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              _buildLabeledField(
                ctx,
                isDark,
                provider.translate('saas_extension_period'),
                DropdownButtonFormField<int>(
                  initialValue: addMonths,
                  dropdownColor: _cardBg(isDark),
                  style: _ts(ctx, size: 13.5, color: _ink(isDark)),
                  decoration: _inputDec(ctx, isDark: isDark),
                  items: [
                    DropdownMenuItem(value: 1, child: Text(provider.translate('saas_ext_1m'))),
                    DropdownMenuItem(value: 3, child: Text(provider.translate('saas_ext_3m'))),
                    DropdownMenuItem(value: 6, child: Text(provider.translate('saas_ext_6m'))),
                    DropdownMenuItem(value: 12, child: Text(provider.translate('saas_ext_12m'))),
                    DropdownMenuItem(value: 24, child: Text(provider.translate('saas_ext_24m'))),
                  ],
                  onChanged: (v) {
                    if (v != null) setDialogState(() => addMonths = v);
                  },
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 15, color: _primary(isDark)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      provider.translate('saas_extend_autoreactivate_note'),
                      style: _ts(ctx, size: 12, color: _primary(isDark)),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
      footer: _buildModalFooter(
        isDark: isDarkNow,
        actions: [
          _buildSecondaryBtn(context, isDarkNow, provider.translate('cancel'), () => Navigator.pop(context)),
          _buildPrimaryBtn(context, isDarkNow, provider.translate('saas_extend'), () async {
            Navigator.pop(context);
            final base = comp.isExpired ? DateTime.now() : comp.subscriptionExpiresAt;
            final newExpiry = DateTime(base.year, base.month + addMonths, base.day);
            await provider.saveCompanyLicense(comp.copyWith(subscriptionExpiresAt: newExpiry, isActive: true));
            _loadCompanies();
          }),
        ],
      ),
    );
  }

  // ===========================================================================
  // UTILITY POPUP 3: CLIENT LOGIN CREDENTIALS
  // ===========================================================================

  void _showCredentialsDialog(BuildContext context, CompanyLicense comp) {
    final provider = Provider.of<AttendanceProvider>(context, listen: false);
    final isDarkNow = Theme.of(context).brightness == Brightness.dark;
    final adminEmail = comp.ownerEmail != null && comp.ownerEmail!.isNotEmpty
        ? comp.ownerEmail!
        : 'admin@${comp.companyCode}.com';
    const defaultPassword = 'admin123';

    Widget credRow(BuildContext ctx, bool isDark, String label, String val) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: _subtleBg(isDark),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: _outline(isDark)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: _ts(ctx, size: 11.5, weight: FontWeight.w600, color: _inkMuted(isDark))),
                  const SizedBox(height: 1),
                  SelectableText(val, style: _ts(ctx, size: 12.5, weight: FontWeight.w500, color: _ink(isDark), fontFamily: 'monospace')),
                ],
              ),
            ),
            _buildSquareIconBtn(
              icon: Icons.content_copy_rounded,
              tooltip: provider.translate('saas_copy_item').replaceAll('{label}', label),
              isDark: isDark,
              size: 32,
              onTap: () {
                Clipboard.setData(ClipboardData(text: val));
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(provider.translate('saas_copied_item').replaceAll('{label}', label)),
                    duration: const Duration(seconds: 1),
                  ),
                );
              },
            ),
          ],
        ),
      );
    }

    _showStitchModal(
      context: context,
      provider: provider,
      maxWidth: 480,
      header: _buildModalHeader(
        context: context,
        isDark: isDarkNow,
        leadingIcon: Icons.key_rounded,
        leadingBg: isDarkNow ? _greenDark.withValues(alpha: 0.2) : _greenContainerLight,
        leadingFg: isDarkNow ? _greenDark : _onGreenTintLight,
        title: provider.translate('saas_credentials_title'),
        subtitle: '${comp.companyName} (${comp.companyCode})',
      ),
      body: Builder(
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              credRow(ctx, isDark, provider.translate('company_code'), comp.companyCode),
              const SizedBox(height: 10),
              credRow(ctx, isDark, provider.translate('saas_admin_email'), adminEmail),
              const SizedBox(height: 10),
              credRow(ctx, isDark, provider.translate('saas_default_password'), defaultPassword),
            ],
          );
        },
      ),
      footer: _buildModalFooter(
        isDark: isDarkNow,
        actions: [
          _buildSecondaryBtn(context, isDarkNow, provider.translate('close'), () => Navigator.pop(context)),
          _buildPrimaryBtn(
            context,
            isDarkNow,
            provider.translate('saas_copy_credentials'),
            () {
              final text =
                  '--- ${comp.companyName} Login ---\nCompany Code: ${comp.companyCode}\nAdmin Email: $adminEmail\nPassword: $defaultPassword\n---------------------------------';
              Clipboard.setData(ClipboardData(text: text));
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(provider.translate('saas_credentials_copied')),
                  backgroundColor: _greenPrimary,
                ),
              );
            },
            icon: Icons.content_copy_rounded,
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // UTILITY POPUP 4: DELETE COMPANY (destructive confirmation)
  // ===========================================================================

  void _showDeleteCompanyDialog(
    BuildContext context,
    AttendanceProvider provider,
    CompanyLicense comp,
  ) {
    final codeController = TextEditingController();
    bool isDeleting = false;
    final targetCode = comp.companyCode.trim().toLowerCase();

    showDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: const Color(0xFF0B1C30).withValues(alpha: 0.5),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
            final isMatch = codeController.text.trim().toLowerCase() == targetCode;

            return Directionality(
              textDirection: provider.currentLanguageDirection,
              child: Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Container(
                    decoration: BoxDecoration(
                      color: _cardBg(isDark),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: _red),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF0B1C30).withValues(alpha: isDark ? 0.45 : 0.16),
                          blurRadius: 32,
                          offset: const Offset(0, 14),
                        ),
                      ],
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildModalHeader(
                          context: dialogCtx,
                          isDark: isDark,
                          leadingIcon: Icons.warning_amber_rounded,
                          leadingBg: isDark ? _red.withValues(alpha: 0.22) : _redContainer,
                          leadingFg: isDark ? const Color(0xFFFCA5A5) : _onRedContainer,
                          title: provider.translate('delete_company'),
                          titleColor: isDark ? const Color(0xFFFCA5A5) : _red,
                          subtitle: '${comp.companyName} (${comp.companyCode})',
                          onClose: isDeleting ? () {} : () => Navigator.pop(ctx),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 18),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isDark ? _red.withValues(alpha: 0.16) : _redContainer,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: _red),
                                ),
                                child: Text(
                                  provider.translate('delete_company_confirm_msg'),
                                  style: _ts(
                                    dialogCtx,
                                    size: 12.5,
                                    color: isDark ? const Color(0xFFFECACA) : _onRedContainer,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 16),
                              _buildLabeledField(
                                dialogCtx,
                                isDark,
                                provider.translate('delete_company_type_code').replaceAll('{code}', comp.companyCode),
                                TextField(
                                  controller: codeController,
                                  autofocus: true,
                                  style: _ts(dialogCtx, size: 13, color: _ink(isDark), fontFamily: 'monospace'),
                                  decoration: _inputDec(
                                    dialogCtx,
                                    isDark: isDark,
                                    hint: provider.translate('saas_type_code_hint'),
                                  ).copyWith(
                                    focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(8),
                                      borderSide: const BorderSide(color: _red, width: 1.5),
                                    ),
                                  ),
                                  onChanged: (_) => setDialogState(() {}),
                                ),
                              ),
                            ],
                          ),
                        ),
                        _buildModalFooter(
                          isDark: isDark,
                          actions: [
                            _buildSecondaryBtn(
                              dialogCtx,
                              isDark,
                              provider.translate('cancel'),
                              isDeleting ? null : () => Navigator.pop(ctx),
                            ),
                            Opacity(
                              opacity: isMatch && !isDeleting ? 1.0 : 0.4,
                              child: ElevatedButton(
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
                                                backgroundColor: _greenPrimary,
                                              ),
                                            );
                                          }
                                          _loadCompanies();
                                        } catch (e) {
                                          setDialogState(() => isDeleting = false);
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text(provider.translate('saas_error_prefix').replaceAll('{error}', '$e')),
                                                backgroundColor: _red,
                                              ),
                                            );
                                          }
                                        }
                                      },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _red,
                                  disabledBackgroundColor: _red,
                                  foregroundColor: Colors.white,
                                  disabledForegroundColor: Colors.white,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                ),
                                child: Text(
                                  isDeleting ? provider.translate('saas_deleting') : provider.translate('delete_company'),
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _HoverRow extends StatefulWidget {
  final Widget child;
  final bool isDark;
  final bool isCurrent;

  const _HoverRow({
    required this.child,
    required this.isDark,
    required this.isCurrent,
  });

  @override
  State<_HoverRow> createState() => _HoverRowState();
}

class _HoverRowState extends State<_HoverRow> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final baseColor = widget.isCurrent
        ? (widget.isDark
            ? const Color(0xFF00F0D8).withValues(alpha: 0.08)
            : const Color(0xFFE6FCF8).withValues(alpha: 0.55))
        : (widget.isDark ? const Color(0xFF1E293B) : Colors.white);
    final hoverColor = widget.isDark
        ? const Color(0xFF263449)
        : const Color(0xFFF1F5F9);

    return MouseRegion(
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        color: _hovering ? hoverColor : baseColor,
        child: widget.child,
      ),
    );
  }
}
