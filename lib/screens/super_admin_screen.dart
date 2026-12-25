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
  static const Color _primaryBlue = Color(0xFF2563EB);
  static const Color _emerald = Color(0xFF10B981);
  static const Color _amber = Color(0xFFF59E0B);
  static const Color _red = Color(0xFFEF4444);
  static const Color _violet = Color(0xFF8B5CF6);

  final _searchController = TextEditingController();
  List<CompanyLicense> _companies = [];
  bool _isLoading = true;
  String _searchQuery = '';
  String _statusFilter = 'all'; // all | active | inactive | suspended | expired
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

  Color _planColor(String planName) {
    switch (planName.trim().toLowerCase()) {
      case 'enterprise':
        return _violet;
      case 'professional':
        return _primaryBlue;
      case 'standard':
        return _emerald;
      case 'starter':
      default:
        return const Color(0xFF64748B);
    }
  }

  Color _statusColor(CompanyLicense comp) {
    if (!comp.isActive) return _amber;
    if (comp.isExpired) return _red;
    return _emerald;
  }

  String _statusLabel(CompanyLicense comp) {
    if (!comp.isActive) return 'Suspended';
    if (comp.isExpired) return 'Expired';
    return 'Active';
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

  TextStyle _baseTextStyle(BuildContext context, {double size = 13, FontWeight weight = FontWeight.normal, Color? color}) {
    return (Theme.of(context).textTheme.bodyMedium ?? const TextStyle()).copyWith(
      fontSize: size,
      fontWeight: weight,
      color: color,
    );
  }

  InputDecoration _fieldDecoration({
    required bool isDark,
    required String label,
    String? hint,
    String? helper,
    Widget? prefixIcon,
  }) {
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.14) : const Color(0xFFCBD5E1);
    return InputDecoration(
      labelText: label,
      hintText: hint,
      helperText: helper,
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: borderColor),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: borderColor),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _primaryBlue, width: 1.5),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final cardBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final headerBg = isDark ? const Color(0xFF131B2E) : Colors.white;
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    final totalCompanies = _companies.length;
    final activeCompanies = _companies.where((c) => c.isActive && !c.isExpired).length;
    final inactiveCompanies = _companies.where((c) => !c.isActive || c.isExpired).length;
    final totalSeats = _companies.fold<int>(0, (sum, c) => sum + c.maxActiveUsers);
    final filtered = _filteredCompanies;

    return Directionality(
      textDirection: provider.currentLanguageDirection,
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          elevation: 0,
          scrolledUnderElevation: 0,
          backgroundColor: headerBg,
          surfaceTintColor: Colors.transparent,
          toolbarHeight: 66,
          bottom: PreferredSize(
            preferredSize: const Size.fromHeight(1),
            child: Container(height: 1, color: borderColor),
          ),
          leading: IconButton(
            icon: Icon(Icons.arrow_back_rounded, color: textColor),
            onPressed: () => Navigator.pop(context),
          ),
          titleSpacing: 0,
          title: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _primaryBlue.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _primaryBlue.withValues(alpha: 0.25)),
                ),
                child: const Icon(Icons.admin_panel_settings_rounded, color: _primaryBlue, size: 20),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      provider.translate('super_admin_portal'),
                      style: _baseTextStyle(context, size: 17, weight: FontWeight.w800, color: textColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      'Multi-Tenant SaaS Licensing & Quota Control',
                      style: _baseTextStyle(context, size: 11.5, color: subtextColor),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh list',
              onPressed: _loadCompanies,
              icon: Icon(Icons.refresh_rounded, color: subtextColor, size: 20),
            ),
            const SizedBox(width: 4),
            Padding(
              padding: const EdgeInsets.only(right: 16, left: 4),
              child: ElevatedButton.icon(
                onPressed: () => _showAddCompanyDialog(context, provider),
                icon: const Icon(Icons.add_business_rounded, size: 16),
                label: Text(
                  provider.translate('add_new_company'),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _primaryBlue,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
          ],
        ),
        body: _isLoading
            ? const Center(child: CircularProgressIndicator(color: _primaryBlue))
            : RefreshIndicator(
                color: _primaryBlue,
                onRefresh: _loadCompanies,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final isWide = constraints.maxWidth >= 900;
                    final showTable = isWide && _isTableView;

                    return SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: EdgeInsets.fromLTRB(isWide ? 20 : 12, 16, isWide ? 20 : 12, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Interactive KPI Summary Cards
                          _buildKpiRow(
                            context: context,
                            isDark: isDark,
                            cardBg: cardBg,
                            borderColor: borderColor,
                            totalCompanies: totalCompanies,
                            activeCompanies: activeCompanies,
                            inactiveCompanies: inactiveCompanies,
                            totalSeats: totalSeats,
                          ),
                          const SizedBox(height: 14),

                          // 2. Unified Toolbar Card (Search + Status + Plan + View Toggle)
                          _buildToolbarCard(
                            context: context,
                            provider: provider,
                            isDark: isDark,
                            cardBg: cardBg,
                            borderColor: borderColor,
                            isWide: isWide,
                            resultCount: filtered.length,
                          ),
                          const SizedBox(height: 14),

                          // 3. Companies Table or Cards View
                          if (filtered.isEmpty)
                            _buildEmptyState(context, isDark, cardBg, borderColor)
                          else if (showTable)
                            _buildCompaniesTable(
                              context: context,
                              provider: provider,
                              companies: filtered,
                              isDark: isDark,
                              cardBg: cardBg,
                              borderColor: borderColor,
                            )
                          else
                            _buildCompaniesGrid(
                              context: context,
                              provider: provider,
                              companies: filtered,
                              maxWidth: constraints.maxWidth - (isWide ? 40 : 24),
                              isDark: isDark,
                              cardBg: cardBg,
                              borderColor: borderColor,
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }

  Widget _buildKpiRow({
    required BuildContext context,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required int totalCompanies,
    required int activeCompanies,
    required int inactiveCompanies,
    required int totalSeats,
  }) {
    final cards = [
      (
        label: 'Total Clients',
        value: '$totalCompanies',
        icon: Icons.business_rounded,
        color: _primaryBlue,
        filterKey: 'all',
        selected: _statusFilter == 'all',
      ),
      (
        label: 'Active Clients',
        value: '$activeCompanies',
        icon: Icons.check_circle_rounded,
        color: _emerald,
        filterKey: 'active',
        selected: _statusFilter == 'active',
      ),
      (
        label: 'Suspended / Expired',
        value: '$inactiveCompanies',
        icon: Icons.pause_circle_rounded,
        color: _red,
        filterKey: 'inactive',
        selected: _statusFilter == 'inactive' || _statusFilter == 'suspended' || _statusFilter == 'expired',
      ),
      (
        label: 'Total User Seats',
        value: '$totalSeats',
        icon: Icons.people_alt_rounded,
        color: _violet,
        filterKey: null,
        selected: false,
      ),
    ];

    Widget buildCard(dynamic item) {
      final Color color = item.color;
      final bool selected = item.selected;
      final String? filterKey = item.filterKey;

      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: filterKey == null
            ? null
            : () {
                setState(() {
                  _statusFilter = (selected && filterKey != 'all') ? 'all' : filterKey;
                });
              },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: isDark ? 0.16 : 0.06)
                : cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? color.withValues(alpha: 0.65) : borderColor,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(item.icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      item.value,
                      style: _baseTextStyle(
                        context,
                        size: 20,
                        weight: FontWeight.w800,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                      maxLines: 1,
                    ),
                    Text(
                      item.label,
                      style: _baseTextStyle(
                        context,
                        size: 11.5,
                        weight: FontWeight.w500,
                        color: isDark ? Colors.white60 : const Color(0xFF64748B),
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
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            mainAxisExtent: 68,
            children: cards.map(buildCard).toList(),
          );
        }
        return Row(
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              Expanded(child: buildCard(cards[i])),
              if (i < cards.length - 1) const SizedBox(width: 12),
            ],
          ],
        );
      },
    );
  }

  Widget _buildToolbarCard({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
    required bool isWide,
    required int resultCount,
  }) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    final searchBox = Container(
      height: 38,
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0),
        ),
      ),
      child: TextField(
        controller: _searchController,
        style: _baseTextStyle(context, size: 13, color: textColor),
        onChanged: (val) => setState(() => _searchQuery = val),
        decoration: InputDecoration(
          hintText: 'Search clients by name, company code or plan...',
          hintStyle: _baseTextStyle(context, size: 12.5, color: subtextColor),
          prefixIcon: Icon(Icons.search_rounded, color: subtextColor, size: 18),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: Icon(Icons.close_rounded, size: 16, color: subtextColor),
                  onPressed: () {
                    _searchController.clear();
                    setState(() => _searchQuery = '');
                  },
                )
              : null,
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 10),
        ),
      ),
    );

    final statusDropdown = _buildToolbarDropdown(
      context: context,
      isDark: isDark,
      value: _statusFilter,
      items: const [
        DropdownMenuItem(value: 'all', child: Text('All Status')),
        DropdownMenuItem(value: 'active', child: Text('Active')),
        DropdownMenuItem(value: 'inactive', child: Text('Suspended / Expired')),
        DropdownMenuItem(value: 'suspended', child: Text('Suspended')),
        DropdownMenuItem(value: 'expired', child: Text('Expired')),
      ],
      onChanged: (v) {
        if (v != null) setState(() => _statusFilter = v);
      },
    );

    final planDropdown = _buildToolbarDropdown(
      context: context,
      isDark: isDark,
      value: _planFilter,
      items: const [
        DropdownMenuItem(value: 'all', child: Text('All Plans')),
        DropdownMenuItem(value: 'Starter', child: Text('Starter')),
        DropdownMenuItem(value: 'Standard', child: Text('Standard')),
        DropdownMenuItem(value: 'Professional', child: Text('Professional')),
        DropdownMenuItem(value: 'Enterprise', child: Text('Enterprise')),
      ],
      onChanged: (v) {
        if (v != null) setState(() => _planFilter = v);
      },
    );

    final viewToggle = Container(
      height: 38,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildViewToggleBtn(
            icon: Icons.table_rows_rounded,
            tooltip: 'Table View',
            active: _isTableView,
            isDark: isDark,
            onTap: () => setState(() => _isTableView = true),
          ),
          _buildViewToggleBtn(
            icon: Icons.grid_view_rounded,
            tooltip: 'Cards View',
            active: !_isTableView,
            isDark: isDark,
            onTap: () => setState(() => _isTableView = false),
          ),
        ],
      ),
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: isWide
          ? Row(
              children: [
                Expanded(child: searchBox),
                const SizedBox(width: 10),
                statusDropdown,
                const SizedBox(width: 8),
                planDropdown,
                const SizedBox(width: 10),
                viewToggle,
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                searchBox,
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    statusDropdown,
                    planDropdown,
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '$resultCount shown',
                        style: _baseTextStyle(context, size: 11.5, weight: FontWeight.w600, color: subtextColor),
                      ),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildToolbarDropdown({
    required BuildContext context,
    required bool isDark,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final isFiltered = value != 'all';

    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isFiltered
              ? _primaryBlue
              : (isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFCBD5E1)),
          width: isFiltered ? 1.5 : 1,
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          items: items,
          onChanged: onChanged,
          isDense: true,
          dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          style: _baseTextStyle(context, size: 12.5, weight: FontWeight.w600, color: textColor),
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 18,
            color: isFiltered ? _primaryBlue : (isDark ? Colors.white60 : const Color(0xFF64748B)),
          ),
        ),
      ),
    );
  }

  Widget _buildViewToggleBtn({
    required IconData icon,
    required String tooltip,
    required bool active,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(7),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
          decoration: BoxDecoration(
            color: active ? _primaryBlue : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Icon(
            icon,
            size: 17,
            color: active ? Colors.white : (isDark ? Colors.white60 : const Color(0xFF64748B)),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark, Color cardBg, Color borderColor) {
    final hasFilter = _searchQuery.trim().isNotEmpty || _statusFilter != 'all' || _planFilter != 'all';
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _primaryBlue.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.business_outlined, size: 32, color: _primaryBlue),
          ),
          const SizedBox(height: 12),
          Text(
            'No client companies found',
            style: _baseTextStyle(
              context,
              size: 15,
              weight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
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
              label: const Text('Clear Filters'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompanyAvatar(CompanyLicense comp, bool isActive, {double size = 40}) {
    final hasLogo = comp.logoBase64 != null && comp.logoBase64!.isNotEmpty;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: hasLogo
            ? null
            : LinearGradient(
                colors: isActive
                    ? const [_primaryBlue, _violet]
                    : [Colors.grey.shade500, Colors.grey.shade700],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: hasLogo
          ? ClipRRect(
              borderRadius: BorderRadius.circular(9),
              child: Image.memory(
                base64Decode(comp.logoBase64!),
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Center(
                  child: Text(
                    comp.companyName.isNotEmpty ? comp.companyName[0].toUpperCase() : 'C',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ),
            )
          : Center(
              child: Text(
                comp.companyName.isNotEmpty ? comp.companyName[0].toUpperCase() : 'C',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
    );
  }

  Widget _buildPlanBadge(CompanyLicense comp, bool isDark) {
    final c = _planColor(comp.planName);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.18 : 0.1),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: c.withValues(alpha: 0.3)),
      ),
      child: Text(
        comp.planName,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c),
      ),
    );
  }

  Widget _buildStatusBadge(CompanyLicense comp, bool isDark) {
    final c = _statusColor(comp);
    final label = _statusLabel(comp);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: isDark ? 0.18 : 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: c, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c),
          ),
        ],
      ),
    );
  }

  Widget _buildModulesPill(BuildContext context, AttendanceProvider provider, CompanyLicense comp, bool isDark) {
    final enabledCount = comp.enabledModulesCount;
    final totalCount = AppModules.all.length;
    final allOn = comp.disabledModuleKeys.isEmpty;
    final color = allOn ? _emerald : _amber;

    return Tooltip(
      message: _disabledModulesSummary(provider, comp),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: () => _showModulesDialog(context, provider, comp),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: color.withValues(alpha: isDark ? 0.16 : 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.3)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.widgets_outlined, size: 13, color: color),
                  const SizedBox(width: 5),
                  Text(
                    '$enabledCount/$totalCount',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
                  ),
                ],
              ),
              if (!allOn)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 165),
                  child: Text(
                    _disabledModulesSummary(provider, comp),
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconActionBtn({
    required IconData icon,
    required Color color,
    required String tooltip,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: color.withValues(alpha: isDark ? 0.16 : 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
      ),
    );
  }

  Widget _buildMoreActionsMenu(
    BuildContext context,
    AttendanceProvider provider,
    CompanyLicense comp,
    bool isDark,
  ) {
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final isAmada = comp.companyCode.toLowerCase() == 'amada';

    return PopupMenuButton<String>(
      tooltip: 'More Actions',
      offset: const Offset(0, 36),
      color: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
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
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Icon(Icons.more_horiz_rounded, size: 18, color: textColor),
      ),
      itemBuilder: (ctx) => [
        PopupMenuItem(
          value: 'toggle',
          child: Row(
            children: [
              Icon(
                comp.isActive ? Icons.pause_circle_outline : Icons.play_circle_outline,
                size: 18,
                color: comp.isActive ? _amber : _emerald,
              ),
              const SizedBox(width: 10),
              Text(comp.isActive ? 'Suspend' : 'Activate', style: _baseTextStyle(ctx, color: textColor)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'limit',
          child: Row(
            children: [
              const Icon(Icons.people_alt_outlined, size: 18, color: _violet),
              const SizedBox(width: 10),
              Text('Set User Limit', style: _baseTextStyle(ctx, color: textColor)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'extend',
          child: Row(
            children: [
              const Icon(Icons.more_time_rounded, size: 18, color: _primaryBlue),
              const SizedBox(width: 10),
              Text('Extend Plan', style: _baseTextStyle(ctx, color: textColor)),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'credentials',
          child: Row(
            children: [
              Icon(Icons.vpn_key_outlined, size: 18, color: isDark ? Colors.white70 : const Color(0xFF475569)),
              const SizedBox(width: 10),
              Text('Login Details', style: _baseTextStyle(ctx, color: textColor)),
            ],
          ),
        ),
        if (!isAmada) ...[
          const PopupMenuDivider(height: 8),
          PopupMenuItem(
            value: 'delete',
            child: Row(
              children: [
                const Icon(Icons.delete_forever_rounded, size: 18, color: _red),
                const SizedBox(width: 10),
                Text(
                  provider.translate('delete_company'),
                  style: _baseTextStyle(ctx, weight: FontWeight.w600, color: _red),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ===========================================================================
  // DESKTOP TABLE VIEW (matches HrEmployeesTab & HrKpiDashboardTab)
  // ===========================================================================

  Widget _buildCompaniesTable({
    required BuildContext context,
    required AttendanceProvider provider,
    required List<CompanyLicense> companies,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
  }) {
    final tableHeaderBg = isDark ? const Color(0xFF0F172A) : const Color(0xFF1E293B);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    const headerStyle = TextStyle(
      color: Colors.white,
      fontSize: 12.5,
      fontWeight: FontWeight.w700,
    );

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Dark Executive Header
            Container(
              color: tableHeaderBg,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              child: const Row(
                children: [
                  Expanded(flex: 32, child: Text('Company', style: headerStyle)),
                  Expanded(flex: 13, child: Text('Plan', style: headerStyle)),
                  Expanded(flex: 13, child: Text('Status', style: headerStyle)),
                  Expanded(flex: 11, child: Text('Seats', style: headerStyle)),
                  Expanded(flex: 15, child: Text('Expiry', style: headerStyle)),
                  Expanded(flex: 18, child: Text('Modules', style: headerStyle)),
                  SizedBox(width: 190, child: Text('Actions', textAlign: TextAlign.end, style: headerStyle)),
                ],
              ),
            ),

            // Data Rows
            for (int i = 0; i < companies.length; i++) ...[
              if (i > 0) Divider(height: 1, thickness: 1, color: borderColor),
              _HoverableCompanyRow(
                isDark: isDark,
                zebra: i.isOdd,
                child: Builder(
                  builder: (_) {
                    final comp = companies[i];
                    final isCurrent = comp.companyCode.toLowerCase() == provider.currentCompanyCode.toLowerCase();
                    final isActiveOk = comp.isActive && !comp.isExpired;

                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          // Company
                          Expanded(
                            flex: 32,
                            child: Row(
                              children: [
                                _buildCompanyAvatar(comp, isActiveOk, size: 38),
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
                                              style: _baseTextStyle(context, size: 13.5, weight: FontWeight.w700, color: textColor),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                          if (isCurrent) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: _primaryBlue.withValues(alpha: 0.14),
                                                borderRadius: BorderRadius.circular(5),
                                              ),
                                              child: const Text(
                                                'CURRENT',
                                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: _primaryBlue),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        comp.companyCode,
                                        style: _baseTextStyle(context, size: 11.5, color: subtextColor),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Plan
                          Expanded(
                            flex: 13,
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: _buildPlanBadge(comp, isDark),
                            ),
                          ),

                          // Status
                          Expanded(
                            flex: 13,
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: _buildStatusBadge(comp, isDark),
                            ),
                          ),

                          // Seats
                          Expanded(
                            flex: 11,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${comp.maxActiveUsers}',
                                  style: _baseTextStyle(context, size: 13, weight: FontWeight.w700, color: textColor),
                                ),
                                Text(
                                  'max users',
                                  style: _baseTextStyle(context, size: 10.5, color: subtextColor),
                                ),
                              ],
                            ),
                          ),

                          // Expiry
                          Expanded(
                            flex: 15,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  DateFormat('yyyy-MM-dd').format(comp.subscriptionExpiresAt),
                                  style: _baseTextStyle(context, size: 12.5, weight: FontWeight.w600, color: textColor),
                                ),
                                Text(
                                  comp.isExpired ? 'Expired' : '${comp.daysRemaining} days left',
                                  style: _baseTextStyle(
                                    context,
                                    size: 10.5,
                                    color: comp.isExpired ? _red : subtextColor,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Modules
                          Expanded(
                            flex: 18,
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: _buildModulesPill(context, provider, comp, isDark),
                            ),
                          ),

                          // Actions
                          SizedBox(
                            width: 190,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (!isCurrent)
                                  InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => _switchWorkspace(context, provider, comp),
                                    child: Container(
                                      height: 32,
                                      padding: const EdgeInsets.symmetric(horizontal: 10),
                                      decoration: BoxDecoration(
                                        color: _primaryBlue.withValues(alpha: isDark ? 0.2 : 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: _primaryBlue.withValues(alpha: 0.3)),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.swap_horiz_rounded, size: 15, color: _primaryBlue),
                                          SizedBox(width: 4),
                                          Text(
                                            'Switch',
                                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: _primaryBlue),
                                          ),
                                        ],
                                      ),
                                    ),
                                  )
                                else
                                  Container(
                                    height: 32,
                                    padding: const EdgeInsets.symmetric(horizontal: 10),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: _emerald.withValues(alpha: isDark ? 0.16 : 0.08),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Text(
                                      'Active',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: _emerald),
                                    ),
                                  ),
                                const SizedBox(width: 6),
                                _buildIconActionBtn(
                                  icon: Icons.tune_rounded,
                                  color: _violet,
                                  tooltip: provider.translate('module_permissions'),
                                  isDark: isDark,
                                  onTap: () => _showModulesDialog(context, provider, comp),
                                ),
                                const SizedBox(width: 6),
                                _buildIconActionBtn(
                                  icon: Icons.edit_outlined,
                                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                                  tooltip: 'Edit Info & Logo',
                                  isDark: isDark,
                                  onTap: () => _showEditCompanyDialog(context, provider, comp),
                                ),
                                const SizedBox(width: 6),
                                _buildMoreActionsMenu(context, provider, comp, isDark),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ===========================================================================
  // RESPONSIVE CARDS VIEW (compact, zero dead space)
  // ===========================================================================

  Widget _buildCompaniesGrid({
    required BuildContext context,
    required AttendanceProvider provider,
    required List<CompanyLicense> companies,
    required double maxWidth,
    required bool isDark,
    required Color cardBg,
    required Color borderColor,
  }) {
    final crossAxisCount = maxWidth > 1250 ? 3 : (maxWidth > 680 ? 2 : 1);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);

    Widget buildCard(CompanyLicense comp) {
      final isCurrent = comp.companyCode.toLowerCase() == provider.currentCompanyCode.toLowerCase();
      final isActiveOk = comp.isActive && !comp.isExpired;
      final enabledCount = comp.enabledModulesCount;
      final totalCount = AppModules.all.length;
      final modColor = comp.disabledModuleKeys.isEmpty ? _emerald : _amber;

      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isCurrent ? _primaryBlue.withValues(alpha: 0.45) : borderColor,
            width: isCurrent ? 1.4 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            // Header
            Row(
              children: [
                _buildCompanyAvatar(comp, isActiveOk, size: 42),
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
                              style: _baseTextStyle(context, size: 15, weight: FontWeight.w700, color: textColor),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          if (isCurrent) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: _primaryBlue.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: const Text(
                                'CURRENT',
                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: _primaryBlue),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(comp.companyCode, style: _baseTextStyle(context, size: 11.5, color: subtextColor)),
                          _buildPlanBadge(comp, isDark),
                        ],
                      ),
                    ],
                  ),
                ),
                _buildStatusBadge(comp, isDark),
              ],
            ),

            Divider(height: 20, color: borderColor),

            // Metrics strip
            Row(
              children: [
                Expanded(
                  child: _buildMiniStat(
                    icon: Icons.people_alt_outlined,
                    color: _violet,
                    value: '${comp.maxActiveUsers} seats',
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: _buildMiniStat(
                    icon: Icons.calendar_today_outlined,
                    color: comp.isExpired ? _red : _amber,
                    value: DateFormat('yyyy-MM-dd').format(comp.subscriptionExpiresAt),
                    isDark: isDark,
                  ),
                ),
                const SizedBox(width: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => _showModulesDialog(context, provider, comp),
                  child: _buildMiniStat(
                    icon: Icons.widgets_outlined,
                    color: modColor,
                    value: '$enabledCount/$totalCount',
                    isDark: isDark,
                  ),
                ),
              ],
            ),

            if (comp.disabledModuleKeys.isNotEmpty) ...[
              const SizedBox(height: 7),
              Text(
                _disabledModulesSummary(provider, comp),
                style: _baseTextStyle(context, size: 11, color: subtextColor),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],

            Divider(height: 20, color: borderColor),

            // Footer Actions (calm & uncluttered)
            Row(
              children: [
                if (!isCurrent)
                  Expanded(
                    child: SizedBox(
                      height: 34,
                      child: ElevatedButton.icon(
                        onPressed: () => _switchWorkspace(context, provider, comp),
                        icon: const Icon(Icons.swap_horiz_rounded, size: 15),
                        label: const Text('Switch To', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primaryBlue,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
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
                        color: _emerald.withValues(alpha: isDark ? 0.16 : 0.08),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: _emerald.withValues(alpha: 0.3)),
                      ),
                      child: const Text(
                        'Active Workspace',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _emerald),
                      ),
                    ),
                  ),
                const SizedBox(width: 8),
                _buildIconActionBtn(
                  icon: Icons.tune_rounded,
                  color: _violet,
                  tooltip: provider.translate('module_permissions'),
                  isDark: isDark,
                  onTap: () => _showModulesDialog(context, provider, comp),
                ),
                const SizedBox(width: 6),
                _buildIconActionBtn(
                  icon: Icons.edit_outlined,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                  tooltip: 'Edit Info & Logo',
                  isDark: isDark,
                  onTap: () => _showEditCompanyDialog(context, provider, comp),
                ),
                const SizedBox(width: 6),
                _buildMoreActionsMenu(context, provider, comp, isDark),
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
        mainAxisExtent: 204,
        crossAxisSpacing: 14,
        mainAxisSpacing: 14,
      ),
      itemCount: companies.length,
      itemBuilder: (_, i) => buildCard(companies[i]),
    );
  }

  Widget _buildMiniStat({
    required IconData icon,
    required Color color,
    required String value,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              value,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white70 : const Color(0xFF334155),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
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
          content: Text('Switched active workspace to "${comp.companyName}"'),
          backgroundColor: _emerald,
        ),
      );
    }
    _loadCompanies();
  }

  // ===========================================================================
  // UNIFIED AMADA EXECUTIVE DIALOG SHELL
  // ===========================================================================

  Future<T?> _showExecutiveDialog<T>({
    required BuildContext context,
    required AttendanceProvider provider,
    required String title,
    String? subtitle,
    required IconData icon,
    Color accentColor = _primaryBlue,
    double maxWidth = 560,
    required Widget content,
    required List<Widget> actions,
  }) {
    return showDialog<T>(
      context: context,
      builder: (dialogCtx) {
        final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
        final bodyBg = isDark ? const Color(0xFF141E30) : Colors.white;
        final headerBg = isDark ? const Color(0xFF0F172A) : const Color(0xFF1E293B);
        final borderColor = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);

        return Directionality(
          textDirection: provider.currentLanguageDirection,
          child: Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: maxWidth,
                maxHeight: MediaQuery.of(dialogCtx).size.height * 0.88,
              ),
              child: Container(
                decoration: BoxDecoration(
                  color: bodyBg,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.18),
                      blurRadius: 28,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Executive dark header
                    Container(
                      color: headerBg,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: accentColor.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(icon, color: accentColor == _red ? const Color(0xFFFCA5A5) : Colors.white, size: 19),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  title,
                                  style: _baseTextStyle(dialogCtx, size: 15.5, weight: FontWeight.w700, color: Colors.white),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                if (subtitle != null && subtitle.isNotEmpty) ...[
                                  const SizedBox(height: 1),
                                  Text(
                                    subtitle,
                                    style: _baseTextStyle(dialogCtx, size: 11.5, color: Colors.white70),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () => Navigator.pop(dialogCtx),
                            icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                            constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                            padding: EdgeInsets.zero,
                          ),
                        ],
                      ),
                    ),

                    // Scrollable body
                    Flexible(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(20),
                        child: content,
                      ),
                    ),

                    // Sticky footer
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.02) : const Color(0xFFF8FAFC),
                        border: Border(top: BorderSide(color: borderColor)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          for (int i = 0; i < actions.length; i++) ...[
                            actions[i],
                            if (i < actions.length - 1) const SizedBox(width: 10),
                          ],
                        ],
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

  // ===========================================================================
  // DIALOG 1: DELETE COMPANY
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
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dialogCtx, setDialogState) {
            final isDark = Theme.of(dialogCtx).brightness == Brightness.dark;
            final bodyBg = isDark ? const Color(0xFF141E30) : Colors.white;
            final borderColor = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);
            final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
            final isMatch = codeController.text.trim().toLowerCase() == targetCode;

            return Directionality(
              textDirection: provider.currentLanguageDirection,
              child: Dialog(
                backgroundColor: Colors.transparent,
                insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Container(
                    decoration: BoxDecoration(
                      color: bodyBg,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _red.withValues(alpha: 0.35)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          color: const Color(0xFF7F1D1D),
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: const Icon(Icons.delete_forever_rounded, color: Colors.white, size: 20),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  provider.translate('delete_company_confirm_title'),
                                  style: _baseTextStyle(dialogCtx, size: 15.5, weight: FontWeight.w700, color: Colors.white),
                                ),
                              ),
                              IconButton(
                                onPressed: isDeleting ? null : () => Navigator.pop(ctx),
                                icon: const Icon(Icons.close_rounded, color: Colors.white70, size: 20),
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: _red.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: _red.withValues(alpha: 0.25)),
                                ),
                                child: Text(
                                  provider.translate('delete_company_confirm_msg'),
                                  style: _baseTextStyle(dialogCtx, size: 12.5, weight: FontWeight.w600, color: _red),
                                ),
                              ),
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: borderColor),
                                ),
                                child: Row(
                                  children: [
                                    _buildCompanyAvatar(comp, false, size: 34),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        '${comp.companyName} (${comp.companyCode})',
                                        style: _baseTextStyle(dialogCtx, size: 13, weight: FontWeight.w700, color: textColor),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 14),
                              Text(
                                provider.translate('delete_company_type_code').replaceAll('{code}', comp.companyCode),
                                style: _baseTextStyle(dialogCtx, size: 12, color: isDark ? Colors.white70 : const Color(0xFF475569)),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: codeController,
                                autofocus: true,
                                style: _baseTextStyle(dialogCtx, size: 13, color: textColor),
                                decoration: _fieldDecoration(
                                  isDark: isDark,
                                  label: 'Company Code',
                                  hint: comp.companyCode,
                                  prefixIcon: const Icon(Icons.business_rounded, size: 18),
                                ),
                                onChanged: (_) => setDialogState(() {}),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white.withValues(alpha: 0.02) : const Color(0xFFF8FAFC),
                            border: Border(top: BorderSide(color: borderColor)),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              TextButton(
                                onPressed: isDeleting ? null : () => Navigator.pop(ctx),
                                child: Text(provider.translate('cancel')),
                              ),
                              const SizedBox(width: 10),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFFDC2626),
                                  foregroundColor: Colors.white,
                                  disabledBackgroundColor: isDark ? Colors.white12 : Colors.grey.shade300,
                                  elevation: 0,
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
                                                backgroundColor: _emerald,
                                              ),
                                            );
                                          }
                                          _loadCompanies();
                                        } catch (e) {
                                          setDialogState(() => isDeleting = false);
                                          if (context.mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(content: Text('Error: $e'), backgroundColor: _red),
                                            );
                                          }
                                        }
                                      },
                                icon: isDeleting
                                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                                    : const Icon(Icons.delete_forever_rounded, size: 17),
                                label: Text(
                                  isDeleting ? 'Deleting...' : provider.translate('delete_company'),
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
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
      },
    );
  }

  // ===========================================================================
  // LOGO PICKER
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

  Widget _buildLogoPickerSection({
    required BuildContext context,
    required String? logoBase64,
    required VoidCallback onPick,
    required VoidCallback onRemove,
    required bool isDark,
    required Color textColor,
    required Color subtextColor,
  }) {
    final hasLogo = logoBase64 != null && logoBase64.isNotEmpty;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: onPick,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: hasLogo ? _primaryBlue : (isDark ? Colors.white24 : const Color(0xFFCBD5E1)),
                  width: 1.4,
                ),
              ),
              child: hasLogo
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(10.5),
                      child: Image.memory(base64Decode(logoBase64), fit: BoxFit.cover),
                    )
                  : const Icon(Icons.add_photo_alternate_outlined, size: 26, color: _primaryBlue),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Company Logo',
                  style: _baseTextStyle(context, size: 13, weight: FontWeight.w700, color: textColor),
                ),
                const SizedBox(height: 2),
                Text(
                  'PNG, JPG or WEBP (resized to 300px)',
                  style: _baseTextStyle(context, size: 11, color: subtextColor),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: onPick,
                      icon: const Icon(Icons.upload_rounded, size: 14),
                      label: Text(hasLogo ? 'Change' : 'Upload', style: const TextStyle(fontSize: 11.5)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: _primaryBlue,
                        side: BorderSide(color: _primaryBlue.withValues(alpha: 0.4)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    if (hasLogo)
                      TextButton.icon(
                        onPressed: onRemove,
                        icon: const Icon(Icons.delete_outline, size: 14, color: _red),
                        label: const Text('Remove', style: TextStyle(fontSize: 11.5, color: _red)),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // DIALOG 2: ADD / EDIT COMPANY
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

    _showExecutiveDialog(
      context: context,
      provider: provider,
      title: 'Add New Client Company',
      subtitle: 'Create a new tenant with license, quota, modules and branding',
      icon: Icons.add_business_rounded,
      maxWidth: 620,
      content: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);

          return Column(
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
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: nameCtrl,
                      style: _baseTextStyle(ctx, color: textColor),
                      onChanged: (val) {
                        if (codeCtrl.text.isEmpty ||
                            codeCtrl.text == nameCtrl.text.toLowerCase().replaceAll(' ', '_')) {
                          setDialogState(() {
                            codeCtrl.text = val.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '_');
                          });
                        }
                      },
                      decoration: _fieldDecoration(
                        isDark: isDark,
                        label: 'Company Name',
                        hint: 'e.g. Acme Corporation',
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: codeCtrl,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(
                        isDark: isDark,
                        label: 'Company Code',
                        hint: 'e.g. acme',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedPlan,
                      dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Plan'),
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
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Max Users Limit', hint: '50'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<int>(
                      initialValue: selectedDurationMonths,
                      dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Duration'),
                      items: const [
                        DropdownMenuItem(value: 1, child: Text('1 Month')),
                        DropdownMenuItem(value: 3, child: Text('3 Months')),
                        DropdownMenuItem(value: 6, child: Text('6 Months')),
                        DropdownMenuItem(value: 12, child: Text('1 Year')),
                        DropdownMenuItem(value: 24, child: Text('2 Years')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedDurationMonths = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildIncludedModulesBar(
                context: ctx,
                provider: provider,
                isDark: isDark,
                selectedCount: selectedModules.length,
                onCustomize: () {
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
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: emailCtrl,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Owner Email (Optional)', hint: 'admin@acme.com'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: phoneCtrl,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Owner Phone (Optional)', hint: '+964 ...'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: addressCtrl,
                style: _baseTextStyle(ctx, color: textColor),
                decoration: _fieldDecoration(isDark: isDark, label: 'Physical Address (Optional)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                style: _baseTextStyle(ctx, color: textColor),
                decoration: _fieldDecoration(isDark: isDark, label: 'Notes / Remarks (Optional)'),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton.icon(
          icon: const Icon(Icons.check_rounded, size: 17),
          label: const Text('Create Client', style: TextStyle(fontWeight: FontWeight.w700)),
          style: ElevatedButton.styleFrom(
            backgroundColor: _primaryBlue,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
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
    bool modulesChanged = false;

    _showExecutiveDialog(
      context: context,
      provider: provider,
      title: 'Edit Company Information',
      subtitle: '${comp.companyName} (${comp.companyCode})',
      icon: Icons.edit_note_rounded,
      maxWidth: 620,
      content: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);

          return Column(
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
              Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: TextField(
                      controller: nameCtrl,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Company Name'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.tag_rounded, size: 15, color: _violet),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              comp.companyCode,
                              style: _baseTextStyle(ctx, size: 12.5, weight: FontWeight.w700, color: textColor),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: selectedPlan,
                      dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Plan'),
                      items: const [
                        DropdownMenuItem(value: 'Starter', child: Text('Starter')),
                        DropdownMenuItem(value: 'Standard', child: Text('Standard')),
                        DropdownMenuItem(value: 'Professional', child: Text('Professional')),
                        DropdownMenuItem(value: 'Enterprise', child: Text('Enterprise')),
                      ],
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selectedPlan = v);
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: maxUsersCtrl,
                      keyboardType: TextInputType.number,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Max Users Limit'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildIncludedModulesBar(
                context: ctx,
                provider: provider,
                isDark: isDark,
                selectedCount: selectedModules.length,
                onCustomize: () {
                  _showModulesPickerSheet(
                    context: ctx,
                    provider: provider,
                    title: provider.translate('included_modules'),
                    subtitle: '${comp.companyName} (${comp.companyCode})',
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
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: emailCtrl,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Owner Email'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: phoneCtrl,
                      style: _baseTextStyle(ctx, color: textColor),
                      decoration: _fieldDecoration(isDark: isDark, label: 'Owner Phone'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: addressCtrl,
                style: _baseTextStyle(ctx, color: textColor),
                decoration: _fieldDecoration(isDark: isDark, label: 'Physical Address'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notesCtrl,
                maxLines: 2,
                style: _baseTextStyle(ctx, color: textColor),
                decoration: _fieldDecoration(isDark: isDark, label: 'Notes / Remarks'),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton.icon(
          icon: const Icon(Icons.save_rounded, size: 17),
          label: const Text('Save Changes', style: TextStyle(fontWeight: FontWeight.w700)),
          style: ElevatedButton.styleFrom(
            backgroundColor: _primaryBlue,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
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
                  backgroundColor: _emerald,
                ),
              );
            }
          },
        ),
      ],
    );
  }

  Widget _buildIncludedModulesBar({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required int selectedCount,
    required VoidCallback onCustomize,
  }) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _violet.withValues(alpha: isDark ? 0.12 : 0.06),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _violet.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _violet.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.widgets_outlined, size: 17, color: _violet),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  provider.translate('included_modules'),
                  style: _baseTextStyle(context, size: 12.5, weight: FontWeight.w700, color: textColor),
                ),
                Text(
                  provider
                      .translate('modules_enabled_count')
                      .replaceAll('{count}', '$selectedCount')
                      .replaceAll('{total}', '${AppModules.all.length}'),
                  style: _baseTextStyle(context, size: 11, color: subtextColor),
                ),
              ],
            ),
          ),
          OutlinedButton.icon(
            onPressed: onCustomize,
            icon: const Icon(Icons.tune_rounded, size: 14),
            label: Text(provider.translate('customize_modules'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            style: OutlinedButton.styleFrom(
              foregroundColor: _violet,
              side: BorderSide(color: _violet.withValues(alpha: 0.45)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // DIALOG 3: MODULES & ACCESS PERMISSIONS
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
      title: provider.translate('module_permissions'),
      subtitle: '${comp.companyName} (${comp.companyCode})',
      initialModules: initial,
      onSave: (selected) async {
        final ordered = AppModules.allKeys.where(selected.contains).toList();
        final updated = comp.copyWith(enabledModules: ordered, overrideModules: true);
        await provider.saveCompanyLicense(updated);
        _loadCompanies();
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(provider.translate('modules_saved_success')),
              backgroundColor: _emerald,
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

  void _showModulesPickerSheet({
    required BuildContext context,
    required AttendanceProvider provider,
    required String title,
    required String subtitle,
    required Set<String> initialModules,
    required Function(Set<String> selected) onSave,
  }) {
    final selected = Set<String>.from(initialModules);

    _showExecutiveDialog(
      context: context,
      provider: provider,
      title: title,
      subtitle: subtitle,
      icon: Icons.tune_rounded,
      accentColor: _violet,
      maxWidth: 680,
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
            (AppModules.categoryGeneral, provider.translate('module_category_general'), _primaryBlue),
            (AppModules.categoryHr, provider.translate('module_category_hr'), _emerald),
            (AppModules.categoryReports, provider.translate('module_category_reports'), _violet),
          ];

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Summary + quick toggles bar
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: _primaryBlue.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            countLabel,
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _primaryBlue),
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
                                style: const TextStyle(fontSize: 12, color: _emerald, fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setDialogState(() => selected.clear()),
                              child: Text(
                                provider.translate('disable_all'),
                                style: const TextStyle(fontSize: 12, color: _red, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${provider.translate('module_presets')}:',
                          style: _baseTextStyle(ctx, size: 11.5, weight: FontWeight.w600, color: subtextColor),
                        ),
                        for (final plan in const ['Starter', 'Standard', 'Professional', 'Enterprise'])
                          ActionChip(
                            label: Text(plan, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: isDark ? Colors.white.withValues(alpha: 0.06) : Colors.white,
                            side: BorderSide(color: _planColor(plan).withValues(alpha: 0.35)),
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
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Categorized 2-col grids
              for (final (catKey, catTitle, catColor) in categories) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 15,
                        decoration: BoxDecoration(color: catColor, borderRadius: BorderRadius.circular(2)),
                      ),
                      const SizedBox(width: 8),
                      Text(catTitle, style: _baseTextStyle(ctx, size: 13, weight: FontWeight.w700, color: textColor)),
                    ],
                  ),
                ),
                LayoutBuilder(
                  builder: (_, box) {
                    final mods = AppModules.byCategory(catKey);
                    final twoCol = box.maxWidth >= 460;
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
                                  borderRadius: BorderRadius.circular(10),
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
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                    decoration: BoxDecoration(
                                      color: isOn
                                          ? catColor.withValues(alpha: isDark ? 0.14 : 0.06)
                                          : (isDark ? Colors.white.withValues(alpha: 0.03) : const Color(0xFFF8FAFC)),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: isOn
                                            ? catColor.withValues(alpha: 0.42)
                                            : (isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(_iconForModule(mod.key), size: 17, color: isOn ? catColor : subtextColor),
                                        const SizedBox(width: 9),
                                        Expanded(
                                          child: Text(
                                            _moduleLabel(provider, mod),
                                            style: _baseTextStyle(
                                              ctx,
                                              size: 12.5,
                                              weight: isOn ? FontWeight.w700 : FontWeight.w500,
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
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton.icon(
          icon: const Icon(Icons.check_rounded, size: 17),
          label: Text(provider.translate('save'), style: const TextStyle(fontWeight: FontWeight.w700)),
          style: ElevatedButton.styleFrom(
            backgroundColor: _primaryBlue,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: () {
            Navigator.pop(context);
            onSave(selected);
          },
        ),
      ],
    );
  }

  // ===========================================================================
  // DIALOG 4: LOGIN CREDENTIALS
  // ===========================================================================

  void _showCredentialsDialog(BuildContext context, CompanyLicense comp) {
    final provider = Provider.of<AttendanceProvider>(context, listen: false);
    final adminEmail = comp.ownerEmail != null && comp.ownerEmail!.isNotEmpty
        ? comp.ownerEmail!
        : 'admin@${comp.companyCode}.com';
    const defaultPassword = 'admin123';

    _showExecutiveDialog(
      context: context,
      provider: provider,
      title: 'Client Login Credentials',
      subtitle: comp.companyName,
      icon: Icons.vpn_key_rounded,
      maxWidth: 460,
      content: Builder(
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);
          final borderColor = isDark ? Colors.white10 : const Color(0xFFE2E8F0);

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Share these credentials with the client administrator:',
                style: _baseTextStyle(ctx, size: 12.5, color: subtextColor),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: borderColor),
                ),
                child: Column(
                  children: [
                    _buildCredentialRow(ctx, 'Company Code', comp.companyCode, isDark, textColor),
                    Divider(height: 16, color: borderColor),
                    _buildCredentialRow(ctx, 'Admin Email', adminEmail, isDark, textColor),
                    Divider(height: 16, color: borderColor),
                    _buildCredentialRow(ctx, 'Default Password', defaultPassword, isDark, textColor),
                  ],
                ),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        ElevatedButton.icon(
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copy Credentials', style: TextStyle(fontWeight: FontWeight.w700)),
          style: ElevatedButton.styleFrom(
            backgroundColor: _primaryBlue,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: () {
            final text =
                '--- ${comp.companyName} Login ---\nCompany Code: ${comp.companyCode}\nAdmin Email: $adminEmail\nPassword: $defaultPassword\n---------------------------------';
            Clipboard.setData(ClipboardData(text: text));
            Navigator.pop(context);
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Login credentials copied to clipboard!'),
                backgroundColor: _emerald,
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _buildCredentialRow(
    BuildContext context,
    String label,
    String value,
    bool isDark,
    Color textColor,
  ) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: _baseTextStyle(context, size: 12, color: isDark ? Colors.white60 : const Color(0xFF64748B)),
        ),
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: SelectableText(
                  value,
                  style: _baseTextStyle(context, size: 13, weight: FontWeight.w700, color: textColor),
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: value));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Copied $label'), duration: const Duration(seconds: 1)),
                  );
                },
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(Icons.copy_rounded, size: 15, color: _primaryBlue),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // DIALOG 5: SET MAX USER LIMIT
  // ===========================================================================

  void _showEditUsersDialog(BuildContext context, AttendanceProvider provider, CompanyLicense comp) {
    final ctrl = TextEditingController(text: '${comp.maxActiveUsers}');

    _showExecutiveDialog(
      context: context,
      provider: provider,
      title: 'Set Max User Limit',
      subtitle: comp.companyName,
      icon: Icons.people_alt_rounded,
      accentColor: _violet,
      maxWidth: 420,
      content: Builder(
        builder: (ctx) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: _violet.withValues(alpha: isDark ? 0.14 : 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.group_outlined, size: 18, color: _violet),
                    const SizedBox(width: 8),
                    Text(
                      'Current limit: ${comp.maxActiveUsers} active users',
                      style: _baseTextStyle(ctx, size: 12.5, weight: FontWeight.w700, color: _violet),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                controller: ctrl,
                autofocus: true,
                keyboardType: TextInputType.number,
                style: _baseTextStyle(ctx, color: textColor),
                decoration: _fieldDecoration(
                  isDark: isDark,
                  label: 'Allowed Active Employees',
                  helper: 'Maximum workforce accounts this company can activate',
                ),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(provider.translate('cancel'))),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: _primaryBlue,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: () async {
            final val = int.tryParse(ctrl.text.trim());
            if (val != null && val > 0) {
              Navigator.pop(context);
              final updated = comp.copyWith(maxActiveUsers: val);
              await provider.saveCompanyLicense(updated);
              _loadCompanies();
            }
          },
          child: const Text('Save Limit', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }

  // ===========================================================================
  // DIALOG 6: EXTEND SUBSCRIPTION
  // ===========================================================================

  void _showExtendDialog(BuildContext context, AttendanceProvider provider, CompanyLicense comp) {
    int addMonths = 12;

    _showExecutiveDialog(
      context: context,
      provider: provider,
      title: 'Extend Subscription',
      subtitle: comp.companyName,
      icon: Icons.more_time_rounded,
      maxWidth: 440,
      content: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final isDark = Theme.of(ctx).brightness == Brightness.dark;
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);
          final base = comp.isExpired ? DateTime.now() : comp.subscriptionExpiresAt;
          final previewExpiry = DateTime(base.year, base.month + addMonths, base.day);

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isDark ? Colors.white10 : const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Current Expiry', style: _baseTextStyle(ctx, size: 11, color: subtextColor)),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat('yyyy-MM-dd').format(comp.subscriptionExpiresAt),
                          style: _baseTextStyle(ctx, size: 13.5, weight: FontWeight.w700, color: textColor),
                        ),
                      ],
                    ),
                    const Icon(Icons.arrow_forward_rounded, size: 18, color: _primaryBlue),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text('New Expiry', style: _baseTextStyle(ctx, size: 11, color: _emerald)),
                        const SizedBox(height: 2),
                        Text(
                          DateFormat('yyyy-MM-dd').format(previewExpiry),
                          style: _baseTextStyle(ctx, size: 13.5, weight: FontWeight.w700, color: _emerald),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<int>(
                initialValue: addMonths,
                dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
                style: _baseTextStyle(ctx, color: textColor),
                decoration: _fieldDecoration(isDark: isDark, label: 'Extension Period'),
                items: const [
                  DropdownMenuItem(value: 1, child: Text('+ 1 Month')),
                  DropdownMenuItem(value: 3, child: Text('+ 3 Months')),
                  DropdownMenuItem(value: 6, child: Text('+ 6 Months')),
                  DropdownMenuItem(value: 12, child: Text('+ 1 Year (12 Months)')),
                  DropdownMenuItem(value: 24, child: Text('+ 2 Years (24 Months)')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => addMonths = v);
                },
              ),
              const SizedBox(height: 8),
              Text(
                'Renewing automatically reactivates suspended or expired companies.',
                style: _baseTextStyle(ctx, size: 11.5, color: subtextColor),
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(provider.translate('cancel'))),
        ElevatedButton.icon(
          icon: const Icon(Icons.check_rounded, size: 17),
          label: const Text('Extend', style: TextStyle(fontWeight: FontWeight.w700)),
          style: ElevatedButton.styleFrom(
            backgroundColor: _primaryBlue,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onPressed: () async {
            Navigator.pop(context);
            final base = comp.isExpired ? DateTime.now() : comp.subscriptionExpiresAt;
            final newExpiry = DateTime(base.year, base.month + addMonths, base.day);
            final updated = comp.copyWith(subscriptionExpiresAt: newExpiry, isActive: true);
            await provider.saveCompanyLicense(updated);
            _loadCompanies();
          },
        ),
      ],
    );
  }
}

class _HoverableCompanyRow extends StatefulWidget {
  final Widget child;
  final bool isDark;
  final bool zebra;

  const _HoverableCompanyRow({
    required this.child,
    required this.isDark,
    required this.zebra,
  });

  @override
  State<_HoverableCompanyRow> createState() => _HoverableCompanyRowState();
}

class _HoverableCompanyRowState extends State<_HoverableCompanyRow> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final baseColor = widget.zebra
        ? (widget.isDark ? Colors.white.withValues(alpha: 0.02) : const Color(0xFFF8FAFC))
        : Colors.transparent;
    final hoverColor = widget.isDark
        ? const Color(0xFF2563EB).withValues(alpha: 0.1)
        : const Color(0xFFEFF6FF);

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
