import 'dart:convert';
import 'dart:io' show File;
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:image_picker/image_picker.dart';
import 'package:image/image.dart' as img;
import 'package:file_picker/file_picker.dart';
import 'package:file_saver/file_saver.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';
import '../../providers/attendance_provider.dart';
import '../../models/hr_models.dart';
import '../glass_dialog.dart';
import '../neu_button.dart';
import '../compact_date_picker_dialog.dart';
import '../avatar_image_helper.dart';
import '../../screens/face_auth_screen.dart';

class HrEmployeesTab extends StatefulWidget {
  final String searchQuery;
  final Function(CompanyEmployee employee)? onEdit;
  final Function(String id)? onDelete;

  const HrEmployeesTab({
    super.key,
    required this.searchQuery,
    this.onEdit,
    this.onDelete,
  });

  static void showEmployeeFormDialog({
    required BuildContext context,
    required AttendanceProvider provider,
    CompanyEmployee? employee,
  }) {
    _HrEmployeesTabState._showUserFormDialog(
      context: context,
      provider: provider,
      employee: employee,
    );
  }

  static void showLicenseLimitDialog(BuildContext context, AttendanceProvider provider) {
    _HrEmployeesTabState._showLicenseLimitDialog(context, provider);
  }

  static void showDocumentPreviewDialog(BuildContext context, String title, String documentSource) {
    _HrEmployeesTabState.showDocumentPreviewDialog(context, title, documentSource);
  }

  static Widget buildDocAttachmentCard(BuildContext context, String title, String? attachment, bool isDark) {
    return _HrEmployeesTabState.buildDocAttachmentCard(context, title, attachment, isDark);
  }

  @override
  State<HrEmployeesTab> createState() => _HrEmployeesTabState();
}

class _HrEmployeesTabState extends State<HrEmployeesTab> {
  String _selectedRoleFilter = 'all';
  String _selectedStatusFilter = 'active';
  String _selectedStructureFilter = 'all';

  static const Color _tealLight = Color(0xFF00BFA5);
  static const Color _tealDark = Color(0xFF00E5CE);
  static const Color _activeDarkText = Color(0xFF0A2342);
  static const Color _idBlue = Color(0xFF2E65FF);
  static const Color _resignedAmber = Color(0xFFD97706);
  static const Color _suspendedRed = Color(0xFFEF4444);

  Color _roleColor(String role) {
    final r = role.toLowerCase().trim();
    if (r == 'hr' || r == 'admin') return const Color(0xFF8B5CF6);
    if (r == 'supervisor') return const Color(0xFF2563EB);
    return const Color(0xFF10B981);
  }

  String _roleLabel(AttendanceProvider provider, String role) {
    final r = role.toLowerCase().trim();
    if (r == 'hr' || r == 'admin') return provider.translate('hr_admin_role');
    if (r == 'supervisor') return provider.translate('supervisor_role');
    return provider.translate('employee_role');
  }

  bool _hasActiveFilters() =>
      _selectedStatusFilter != 'active' ||
      _selectedRoleFilter != 'all' ||
      _selectedStructureFilter != 'all';

  void _resetFilters() {
    setState(() {
      _selectedStatusFilter = 'active';
      _selectedRoleFilter = 'all';
      _selectedStructureFilter = 'all';
    });
  }

  void _toggleEmployeeStatus(
    BuildContext context,
    AttendanceProvider provider,
    CompanyEmployee employee,
  ) {
    final updated = employee.copyWith(disabled: !employee.disabled);
    provider.updateEmployee(updated);
    final msgKey =
        employee.disabled ? 'emp_status_activated' : 'emp_status_suspended';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          provider.translate(msgKey).replaceAll('{name}', employee.name),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allEmployees = provider.employees;
    final now = DateTime.now();

    // Status bucket counts (mutually exclusive so Active + Resigned + Suspended == Total)
    int activeCount = 0;
    int resignedCount = 0;
    int suspendedCount = 0;
    int activeFaceVerifiedCount = 0;

    for (final emp in allEmployees) {
      final isResignedNow = emp.isResignedAsOf(now);
      if (isResignedNow) {
        resignedCount++;
      } else if (emp.disabled) {
        suspendedCount++;
      } else {
        activeCount++;
        if (emp.faceEmbedding != null && emp.faceEmbedding!.isNotEmpty) {
          activeFaceVerifiedCount++;
        }
      }
    }
    final totalCount = allEmployees.length;

    // Filter employees based on search query and selected filters
    final filteredEmployees = allEmployees.where((emp) {
      // 1. Search Query Filter
      final query = widget.searchQuery.trim().toLowerCase();
      final matchesQuery = query.isEmpty ||
          emp.name.toLowerCase().contains(query) ||
          emp.email.toLowerCase().contains(query) ||
          emp.position.toLowerCase().contains(query) ||
          emp.id.toLowerCase().contains(query);

      // 2. Role Filter
      final matchesRole = _selectedRoleFilter == 'all' ||
          emp.role.toLowerCase() == _selectedRoleFilter.toLowerCase();

      // 3. Status Filter (defaults to 'active' — currently working employees only)
      final isResignedNow = emp.isResignedAsOf(now);
      final matchesStatus = _selectedStatusFilter == 'all' ||
          (_selectedStatusFilter == 'active' &&
              !emp.disabled &&
              !isResignedNow) ||
          (_selectedStatusFilter == 'resigned' && isResignedNow) ||
          (_selectedStatusFilter == 'disabled' &&
              emp.disabled &&
              !isResignedNow);

      // 4. Structure Filter
      final matchesStructure = _selectedStructureFilter == 'all' ||
          emp.structureId == _selectedStructureFilter;

      return matchesQuery && matchesRole && matchesStatus && matchesStructure;
    }).toList()
      ..sort(CompanyEmployee.compareById);

    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final isWide = MediaQuery.of(context).size.width >= 768;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(isWide ? 20 : 12, 4, isWide ? 20 : 12, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Unified Executive Controls Toolbar Card (matching History & Payroll)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: borderColor),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: _buildFilterToolbar(
              context: context,
              provider: provider,
              isDark: isDark,
              activeCount: activeCount,
              resignedCount: resignedCount,
              suspendedCount: suspendedCount,
              totalCount: totalCount,
            ),
          ),
          const SizedBox(height: 12),

          // 2. KPI Summary Cards Strip (clickable to jump to status filters)
          _buildUserSummaryKPI(
            context: context,
            provider: provider,
            isDark: isDark,
            activeCount: activeCount,
            resignedCount: resignedCount,
            suspendedCount: suspendedCount,
            activeFaceVerified: activeFaceVerifiedCount,
          ),
          const SizedBox(height: 14),

          // 3. Employees Table (Desktop) or Cards List (Mobile) or Empty State
          if (filteredEmployees.isEmpty)
            _buildEmptyState(context, provider, isDark)
          else
            LayoutBuilder(
              builder: (context, constraints) {
                final isMobile = constraints.maxWidth < 768;
                if (isMobile) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildMobileEmployeesList(
                        context,
                        filteredEmployees,
                        provider,
                        isDark,
                        now,
                      ),
                      const SizedBox(height: 10),
                      _buildFooterSummary(
                        provider,
                        isDark,
                        filteredEmployees.length,
                        totalCount,
                      ),
                    ],
                  );
                }
                return _buildEmployeesTable(
                  context,
                  filteredEmployees,
                  provider,
                  isDark,
                  now,
                  totalCount,
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildUserSummaryKPI({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required int activeCount,
    required int resignedCount,
    required int suspendedCount,
    required int activeFaceVerified,
  }) {
    final quota = provider.maxActiveUsers;
    final atQuota = quota > 0 && activeCount >= quota;
    final teal = isDark ? _tealDark : _tealLight;
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final defaultBorder = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final labelColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    final valueColor = isDark ? Colors.white : const Color(0xFF0F172A);

    Widget buildKpiCard({
      required String label,
      required String value,
      required String subtitle,
      required Color accent,
      required IconData icon,
      bool isSelected = false,
      VoidCallback? onTap,
    }) {
      return Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected
                    ? accent.withValues(alpha: isDark ? 0.7 : 0.85)
                    : defaultBorder,
                width: isSelected ? 1.5 : 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.18 : 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.18 : 0.11),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 19, color: accent),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: labelColor,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: valueColor,
                          height: 1.1,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final cards = [
      buildKpiCard(
        label: provider.translate('emp_currently_working'),
        value: '$activeCount',
        subtitle: provider.translate('emp_active_working'),
        accent: teal,
        icon: Icons.badge_rounded,
        isSelected: _selectedStatusFilter == 'active',
        onTap: () => setState(() => _selectedStatusFilter = 'active'),
      ),
      buildKpiCard(
        label: provider.translate('active_users_quota_stat'),
        value: quota > 0 ? '$activeCount / $quota' : '$activeCount',
        subtitle: quota > 0
            ? '${((activeCount / quota).clamp(0.0, 1.0) * 100).round()}%'
            : provider.translate('emp_active_working'),
        accent: atQuota ? const Color(0xFFF59E0B) : const Color(0xFF10B981),
        icon: atQuota
            ? Icons.warning_amber_rounded
            : Icons.verified_user_rounded,
      ),
      buildKpiCard(
        label: provider.translate('emp_resigned'),
        value: '$resignedCount',
        subtitle: provider.translate('emp_resigned_left'),
        accent: _resignedAmber,
        icon: Icons.person_off_rounded,
        isSelected: _selectedStatusFilter == 'resigned',
        onTap: () => setState(() => _selectedStatusFilter = 'resigned'),
      ),
      buildKpiCard(
        label: provider.translate('suspended_status'),
        value: '$suspendedCount',
        subtitle: provider.translate('emp_suspended'),
        accent: _suspendedRed,
        icon: Icons.block_rounded,
        isSelected: _selectedStatusFilter == 'disabled',
        onTap: () => setState(() => _selectedStatusFilter = 'disabled'),
      ),
      buildKpiCard(
        label: provider.translate('face_verified_stat'),
        value: activeCount > 0 ? '$activeFaceVerified / $activeCount' : '0',
        subtitle: provider.translate('face_id_active'),
        accent: const Color(0xFF0284C7),
        icon: Icons.face_retouching_natural,
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 980) {
          return Row(
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: 10),
              ],
            ],
          );
        }

        if (constraints.maxWidth >= 600) {
          final cardWidth = (constraints.maxWidth - 20) / 3;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: cards
                .map((c) => SizedBox(width: cardWidth, child: c))
                .toList(),
          );
        }

        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                SizedBox(width: 172, child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: 8),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildFilterToolbar({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required int activeCount,
    required int resignedCount,
    required int suspendedCount,
    required int totalCount,
  }) {
    final pillContainerBg = isDark
        ? Colors.white.withValues(alpha: 0.05)
        : const Color(0xFFF1F5F9);
    final pillBorder = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    Widget buildStatusPill({
      required String keyVal,
      required String label,
      required int count,
      required Color dotColor,
    }) {
      final isActive = _selectedStatusFilter == keyVal;
      final gradient = LinearGradient(
        colors: isDark
            ? const [_tealDark, Color(0xFF00CBB4)]
            : const [_tealLight, Color(0xFF009688)],
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
      );
      return InkWell(
        borderRadius: BorderRadius.circular(50),
        onTap: () => setState(() => _selectedStatusFilter = keyVal),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
          decoration: isActive
              ? BoxDecoration(
                  gradient: gradient,
                  borderRadius: BorderRadius.circular(50),
                  boxShadow: [
                    BoxShadow(
                      color: _tealLight.withValues(alpha: 0.28),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                )
              : null,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isActive
                      ? (isDark ? _activeDarkText : Colors.white)
                      : dotColor,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                  color: isActive
                      ? (isDark ? _activeDarkText : Colors.white)
                      : (isDark ? Colors.white70 : const Color(0xFF475569)),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 6.5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isActive
                      ? (isDark
                          ? _activeDarkText.withValues(alpha: 0.16)
                          : Colors.white.withValues(alpha: 0.22))
                      : (isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.06)),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: isActive
                        ? (isDark ? _activeDarkText : Colors.white)
                        : (isDark ? Colors.white70 : const Color(0xFF334155)),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final statusSegmentedBar = Container(
      padding: const EdgeInsets.all(3.5),
      decoration: BoxDecoration(
        color: pillContainerBg,
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: pillBorder),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            buildStatusPill(
              keyVal: 'active',
              label: provider.translate('emp_active_working'),
              count: activeCount,
              dotColor: _tealLight,
            ),
            buildStatusPill(
              keyVal: 'resigned',
              label: provider.translate('emp_resigned'),
              count: resignedCount,
              dotColor: _resignedAmber,
            ),
            buildStatusPill(
              keyVal: 'disabled',
              label: provider.translate('emp_suspended'),
              count: suspendedCount,
              dotColor: _suspendedRed,
            ),
            buildStatusPill(
              keyVal: 'all',
              label: provider.translate('emp_all'),
              count: totalCount,
              dotColor: const Color(0xFF64748B),
            ),
          ],
        ),
      ),
    );

    final dropdowns = Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _buildDropdownFilter(
          context: context,
          isDark: isDark,
          icon: Icons.admin_panel_settings_outlined,
          value: _selectedRoleFilter,
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Text(provider.translate('all_roles')),
            ),
            DropdownMenuItem(
              value: 'hr',
              child: Text(provider.translate('hr_admin_role')),
            ),
            DropdownMenuItem(
              value: 'supervisor',
              child: Text(provider.translate('supervisor_role')),
            ),
            DropdownMenuItem(
              value: 'employee',
              child: Text(provider.translate('employee_role')),
            ),
          ],
          onChanged: (val) {
            if (val != null) setState(() => _selectedRoleFilter = val);
          },
        ),
        _buildDropdownFilter(
          context: context,
          isDark: isDark,
          icon: Icons.business_outlined,
          value: _selectedStructureFilter,
          items: [
            DropdownMenuItem(
              value: 'all',
              child: Text(provider.translate('all_structures')),
            ),
            ...provider.structures.map(
              (s) => DropdownMenuItem(
                value: s.id,
                child: Text(s.name),
              ),
            ),
          ],
          onChanged: (val) {
            if (val != null) setState(() => _selectedStructureFilter = val);
          },
        ),
        if (_hasActiveFilters())
          InkWell(
            borderRadius: BorderRadius.circular(50),
            onTap: _resetFilters,
            child: Container(
              height: 36,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _suspendedRed.withValues(alpha: isDark ? 0.14 : 0.08),
                borderRadius: BorderRadius.circular(50),
                border: Border.all(
                  color: _suspendedRed.withValues(alpha: 0.28),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.restart_alt_rounded,
                    size: 15,
                    color: _suspendedRed,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    provider.translate('emp_reset_filters'),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: _suspendedRed,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 920) {
          return Row(
            children: [
              statusSegmentedBar,
              const Spacer(),
              dropdowns,
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: statusSegmentedBar,
            ),
            const SizedBox(height: 10),
            dropdowns,
          ],
        );
      },
    );
  }

  Widget _buildDropdownFilter({
    required BuildContext context,
    required bool isDark,
    required IconData icon,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);
    final isFiltered = value != 'all';
    final teal = isDark ? _tealDark : _tealLight;

    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: isFiltered
            ? teal.withValues(alpha: isDark ? 0.14 : 0.08)
            : (isDark
                ? Colors.white.withValues(alpha: 0.05)
                : const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(
          color: isFiltered
              ? teal.withValues(alpha: 0.6)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.1)
                  : const Color(0xFFE2E8F0)),
          width: isFiltered ? 1.3 : 1.0,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            icon,
            size: 15,
            color: isFiltered
                ? teal
                : (isDark ? Colors.white54 : const Color(0xFF64748B)),
          ),
          const SizedBox(width: 6),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: items.any((item) => item.value == value)
                  ? value
                  : (items.isNotEmpty ? items.first.value! : value),
              items: items,
              onChanged: onChanged,
              dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(14),
              isDense: true,
              style: (Theme.of(context).textTheme.bodyMedium ??
                      const TextStyle())
                  .copyWith(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: textColor,
              ),
              icon: Icon(
                Icons.keyboard_arrow_down_rounded,
                color: isFiltered
                    ? teal
                    : (isDark ? Colors.white60 : const Color(0xFF64748B)),
                size: 18,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(
    AttendanceProvider provider,
    CompanyEmployee employee,
    bool isDark,
    DateTime now,
  ) {
    final isResignedNow = employee.isResignedAsOf(now);
    final isScheduledResign = employee.hasEndDate && !isResignedNow;

    final Color color;
    final String label;
    final IconData icon;

    if (isResignedNow) {
      color = _resignedAmber;
      label = employee.endDate != null && employee.endDate!.isNotEmpty
          ? provider
              .translate('resigned_on')
              .replaceAll('{date}', employee.endDate!)
          : provider.translate('emp_resigned');
      icon = Icons.person_off_rounded;
    } else if (employee.disabled) {
      color = _suspendedRed;
      label = provider.translate('emp_suspended');
      icon = Icons.block_rounded;
    } else if (isScheduledResign) {
      color = _resignedAmber;
      label = provider
          .translate('emp_resigning_on')
          .replaceAll('{date}', employee.endDate ?? '');
      icon = Icons.event_busy_rounded;
    } else {
      color = isDark ? _tealDark : _tealLight;
      label = provider.translate('emp_active_working');
      icon = Icons.check_circle_rounded;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.16 : 0.1),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(
          color: color.withValues(alpha: 0.3),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildIdBadge(String id, bool isDark) {
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6.5, vertical: 1.5),
        decoration: BoxDecoration(
          color: _idBlue.withValues(alpha: isDark ? 0.18 : 0.1),
          borderRadius: BorderRadius.circular(50),
          border: Border.all(
            color: _idBlue.withValues(alpha: 0.25),
            width: 0.8,
          ),
        ),
        child: Text(
          '#$id',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: _idBlue,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileEmployeesList(
    BuildContext context,
    List<CompanyEmployee> employees,
    AttendanceProvider provider,
    bool isDark,
    DateTime now,
  ) {
    return ListView.separated(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: employees.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        return _buildMobileEmployeeCard(
          context,
          employees[index],
          provider,
          isDark,
          now,
        );
      },
    );
  }

  Widget _buildMobileEmployeeCard(
    BuildContext context,
    CompanyEmployee employee,
    AttendanceProvider provider,
    bool isDark,
    DateTime now,
  ) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final defaultBorder = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;

    final isResignedNow = employee.isResignedAsOf(now);
    final isSuspended = employee.disabled && !isResignedNow;
    final hasFaceId =
        employee.faceEmbedding != null && employee.faceEmbedding!.isNotEmpty;
    final roleColor = _roleColor(employee.role);
    final unassigned = provider.translate('emp_unassigned');

    final structure = provider.structures.firstWhere(
      (s) => s.id == employee.structureId,
      orElse: () =>
          OrgStructure(id: '', name: unassigned, location: '', capacity: 0),
    );
    final group = provider.groups.firstWhere(
      (g) => g.id == employee.groupId,
      orElse: () => EmployeeGroup(id: '', name: unassigned, shiftId: ''),
    );
    final avatarProvider = getAvatarProvider(employee.avatarUrl);
    final leaveHours = provider.getEffectiveAnnualLeaveBalance(employee);

    final borderCol = isResignedNow
        ? _resignedAmber.withValues(alpha: 0.35)
        : isSuspended
            ? _suspendedRed.withValues(alpha: 0.35)
            : defaultBorder;

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderCol, width: 1),
        boxShadow: [
          BoxShadow(
            color: isDark
                ? Colors.black.withValues(alpha: 0.24)
                : Colors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () =>
              _showUserDetailsDialog(context, employee, provider, isDark),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header: Avatar + Name + #ID + Status + Menu
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Stack(
                      clipBehavior: Clip.none,
                      children: [
                        CircleAvatar(
                          radius: 23,
                          backgroundColor: roleColor.withValues(alpha: 0.14),
                          backgroundImage: avatarProvider,
                          child: avatarProvider == null
                              ? Text(
                                  employee.name.trim().isNotEmpty
                                      ? String.fromCharCode(
                                          employee.name.trim().runes.first,
                                        ).toUpperCase()
                                      : '?',
                                  style: TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w800,
                                    color: roleColor,
                                  ),
                                )
                              : null,
                        ),
                        PositionedDirectional(
                          bottom: -1,
                          end: -1,
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isResignedNow
                                  ? _resignedAmber
                                  : isSuspended
                                      ? _suspendedRed
                                      : const Color(0xFF10B981),
                              border: Border.all(color: cardBg, width: 2),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  employee.name,
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: textColor,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 6),
                              _buildIdBadge(employee.id, isDark),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            employee.position.isNotEmpty
                                ? employee.position
                                : provider.translate('emp_team_member'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: subtextColor,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (employee.email.isNotEmpty) ...[
                            const SizedBox(height: 1),
                            Text(
                              employee.email,
                              style: TextStyle(
                                fontSize: 11,
                                color: subtextColor.withValues(alpha: 0.8),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert_rounded,
                        size: 20,
                        color: subtextColor,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      color: isDark ? const Color(0xFF1E293B) : Colors.white,
                      elevation: 8,
                      onSelected: (value) {
                        if (value == 'view') {
                          _showUserDetailsDialog(
                            context,
                            employee,
                            provider,
                            isDark,
                          );
                        } else if (value == 'edit') {
                          _showUserFormDialog(
                            context: context,
                            provider: provider,
                            employee: employee,
                          );
                        } else if (value == 'face') {
                          _showFaceIdManageDialog(context, employee, provider);
                        } else if (value == 'toggle_status') {
                          _toggleEmployeeStatus(context, provider, employee);
                        } else if (value == 'delete') {
                          _showDeleteConfirm(context, employee, provider);
                        }
                      },
                      itemBuilder: (context) => [
                        PopupMenuItem(
                          value: 'view',
                          child: Row(
                            children: [
                              const Icon(Icons.visibility_outlined, size: 18),
                              const SizedBox(width: 10),
                              Text(
                                provider.translate('emp_action_view'),
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'edit',
                          child: Row(
                            children: [
                              const Icon(Icons.edit_outlined, size: 18),
                              const SizedBox(width: 10),
                              Text(
                                provider.translate('emp_action_edit'),
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'face',
                          child: Row(
                            children: [
                              Icon(
                                hasFaceId
                                    ? Icons.face_retouching_natural
                                    : Icons.face_outlined,
                                size: 18,
                                color:
                                    hasFaceId ? const Color(0xFF10B981) : null,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                provider.translate(
                                  hasFaceId
                                      ? 'emp_action_face_manage'
                                      : 'emp_action_face_register',
                                ),
                                style: const TextStyle(fontSize: 13),
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'toggle_status',
                          child: Row(
                            children: [
                              Icon(
                                employee.disabled
                                    ? Icons.check_circle_outline
                                    : Icons.block_outlined,
                                size: 18,
                                color: employee.disabled
                                    ? const Color(0xFF10B981)
                                    : _resignedAmber,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                provider.translate(
                                  employee.disabled
                                      ? 'emp_action_activate'
                                      : 'emp_action_suspend',
                                ),
                                style: TextStyle(
                                  fontSize: 13,
                                  color: employee.disabled
                                      ? const Color(0xFF10B981)
                                      : _resignedAmber,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const PopupMenuDivider(),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              const Icon(
                                Icons.delete_outline,
                                size: 18,
                                color: _suspendedRed,
                              ),
                              const SizedBox(width: 10),
                              Text(
                                provider.translate('emp_action_delete'),
                                style: const TextStyle(
                                  fontSize: 13,
                                  color: _suspendedRed,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 11),

                // Metadata badges
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildStatusBadge(provider, employee, isDark, now),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3.5,
                      ),
                      decoration: BoxDecoration(
                        color: roleColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Text(
                        _roleLabel(provider, employee.role),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: roleColor,
                        ),
                      ),
                    ),
                    if (structure.name != unassigned)
                      _buildSoftMetaPill(
                        Icons.business_rounded,
                        structure.name,
                        isDark,
                        subtextColor,
                        textColor,
                      ),
                    if (group.name != unassigned)
                      _buildSoftMetaPill(
                        Icons.groups_outlined,
                        group.name,
                        isDark,
                        subtextColor,
                        textColor,
                      ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.beach_access_rounded,
                            size: 11.5,
                            color: Color(0xFF10B981),
                          ),
                          const SizedBox(width: 3),
                          Text(
                            '${leaveHours.toStringAsFixed(1)}h',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF10B981),
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 11),

                // Bottom action strip
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.04)
                        : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: defaultBorder.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      InkWell(
                        borderRadius: BorderRadius.circular(50),
                        onTap: () =>
                            _showFaceIdManageDialog(context, employee, provider),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 3,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                hasFaceId
                                    ? Icons.face_retouching_natural
                                    : Icons.face_outlined,
                                size: 15,
                                color: hasFaceId
                                    ? const Color(0xFF10B981)
                                    : subtextColor,
                              ),
                              const SizedBox(width: 5),
                              Text(
                                hasFaceId
                                    ? provider.translate('face_id_active')
                                    : provider.translate('no_face_id'),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: hasFaceId
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: hasFaceId
                                      ? const Color(0xFF10B981)
                                      : subtextColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildActionIconButton(
                            tooltip: provider.translate('emp_action_edit'),
                            icon: Icons.edit_outlined,
                            color: isDark ? _tealDark : _tealLight,
                            isDark: isDark,
                            onTap: () => _showUserFormDialog(
                              context: context,
                              provider: provider,
                              employee: employee,
                            ),
                          ),
                          const SizedBox(width: 6),
                          _buildActionIconButton(
                            tooltip: provider.translate('emp_action_view'),
                            icon: Icons.visibility_outlined,
                            color: const Color(0xFF6366F1),
                            isDark: isDark,
                            onTap: () => _showUserDetailsDialog(
                              context,
                              employee,
                              provider,
                              isDark,
                            ),
                          ),
                        ],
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
  }

  Widget _buildSoftMetaPill(
    IconData icon,
    String text,
    bool isDark,
    Color iconColor,
    Color textColor,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7.5, vertical: 3),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11.5, color: iconColor),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                color: textColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionIconButton({
    required String tooltip,
    required IconData icon,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(50),
          onTap: onTap,
          child: Container(
            width: 31,
            height: 31,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: color.withValues(alpha: isDark ? 0.16 : 0.1),
              border: Border.all(
                color: color.withValues(alpha: 0.24),
                width: 0.9,
              ),
            ),
            child: Icon(icon, size: 15.5, color: color),
          ),
        ),
      ),
    );
  }

  Widget _buildFooterSummary(
    AttendanceProvider provider,
    bool isDark,
    int shown,
    int total,
  ) {
    final text = provider
        .translate('emp_showing_count')
        .replaceAll('{shown}', '$shown')
        .replaceAll('{total}', '$total');
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isDark ? Colors.white54 : const Color(0xFF64748B),
        ),
      ),
    );
  }

  Widget _buildEmployeesTable(
    BuildContext context,
    List<CompanyEmployee> employees,
    AttendanceProvider provider,
    bool isDark,
    DateTime now,
    int totalCount,
  ) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final headerBg = isDark
        ? Colors.white.withValues(alpha: 0.04)
        : const Color(0xFFF8FAFC);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final teal = isDark ? _tealDark : _tealLight;
    final unassigned = provider.translate('emp_unassigned');

    final headerStyle = TextStyle(
      fontSize: 11.5,
      fontWeight: FontWeight.w700,
      color: isDark ? Colors.white60 : const Color(0xFF64748B),
      letterSpacing: 0.2,
    );

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Soft modern table header (matching History, Payroll & Master SaaS)
            Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              decoration: BoxDecoration(
                color: headerBg,
                border: Border(
                  bottom: BorderSide(color: borderColor, width: 1),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    flex: 32,
                    child: Text(
                      provider.translate('col_employee'),
                      style: headerStyle,
                    ),
                  ),
                  Expanded(
                    flex: 25,
                    child: Text(
                      provider.translate('col_job_details'),
                      style: headerStyle,
                    ),
                  ),
                  Expanded(
                    flex: 20,
                    child: Text(
                      provider.translate('emp_col_status_access'),
                      style: headerStyle,
                    ),
                  ),
                  Expanded(
                    flex: 13,
                    child: Text(
                      provider.translate('emp_col_face_id'),
                      style: headerStyle,
                    ),
                  ),
                  SizedBox(
                    width: 185,
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Text(
                        provider.translate('col_actions'),
                        style: headerStyle,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Data rows with horizontal dividers only
            for (int i = 0; i < employees.length; i++) ...[
              Builder(
                builder: (_) {
                  final employee = employees[i];
                  final structure = provider.structures.firstWhere(
                    (s) => s.id == employee.structureId,
                    orElse: () => OrgStructure(
                      id: '',
                      name: unassigned,
                      location: '',
                      capacity: 0,
                    ),
                  );
                  final group = provider.groups.firstWhere(
                    (g) => g.id == employee.groupId,
                    orElse: () =>
                        EmployeeGroup(id: '', name: unassigned, shiftId: ''),
                  );
                  final isResignedNow = employee.isResignedAsOf(now);
                  final isSuspended = employee.disabled && !isResignedNow;
                  final hasFaceId = employee.faceEmbedding != null &&
                      employee.faceEmbedding!.isNotEmpty;
                  final roleColor = _roleColor(employee.role);
                  final avatarProvider = getAvatarProvider(employee.avatarUrl);
                  final leaveHours =
                      provider.getEffectiveAnnualLeaveBalance(employee);

                  final rowTint = isResignedNow
                      ? _resignedAmber.withValues(alpha: isDark ? 0.06 : 0.035)
                      : isSuspended
                          ? _suspendedRed.withValues(
                              alpha: isDark ? 0.06 : 0.035,
                            )
                          : (i.isOdd
                              ? (isDark
                                  ? Colors.white.withValues(alpha: 0.018)
                                  : const Color(0xFFFAFCFF))
                              : Colors.transparent);

                  return _EmployeeTableRow(
                    key: ValueKey(employee.id),
                    isDark: isDark,
                    baseColor: rowTint,
                    hoverColor: isDark
                        ? teal.withValues(alpha: 0.08)
                        : teal.withValues(alpha: 0.05),
                    onTap: () => _showUserDetailsDialog(
                      context,
                      employee,
                      provider,
                      isDark,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        border: i < employees.length - 1
                            ? Border(
                                bottom: BorderSide(
                                  color: borderColor.withValues(alpha: 0.75),
                                  width: 1,
                                ),
                              )
                            : null,
                      ),
                      child: Row(
                        children: [
                          // 1. Employee Info (Avatar + Name + #ID + Email)
                          Expanded(
                            flex: 32,
                            child: Row(
                              children: [
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    CircleAvatar(
                                      radius: 19,
                                      backgroundColor:
                                          roleColor.withValues(alpha: 0.14),
                                      backgroundImage: avatarProvider,
                                      child: avatarProvider == null
                                          ? Text(
                                              employee.name.trim().isNotEmpty
                                                  ? String.fromCharCode(
                                                      employee.name
                                                          .trim()
                                                          .runes
                                                          .first,
                                                    ).toUpperCase()
                                                  : '?',
                                              style: TextStyle(
                                                color: roleColor,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 14,
                                              ),
                                            )
                                          : null,
                                    ),
                                    PositionedDirectional(
                                      bottom: -1,
                                      end: -1,
                                      child: Container(
                                        width: 10,
                                        height: 10,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: isResignedNow
                                              ? _resignedAmber
                                              : isSuspended
                                                  ? _suspendedRed
                                                  : const Color(0xFF10B981),
                                          border: Border.all(
                                            color: cardBg,
                                            width: 1.8,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              employee.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: textColor,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 7),
                                          _buildIdBadge(employee.id, isDark),
                                        ],
                                      ),
                                      if (employee.email.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          employee.email,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: subtextColor,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 2. Job & Department
                          Expanded(
                            flex: 25,
                            child: Padding(
                              padding:
                                  const EdgeInsetsDirectional.only(end: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    employee.position.isNotEmpty
                                        ? employee.position
                                        : provider.translate('emp_team_member'),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: textColor,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Wrap(
                                    spacing: 5,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      _buildSoftMetaPill(
                                        Icons.business_rounded,
                                        structure.name,
                                        isDark,
                                        subtextColor,
                                        textColor,
                                      ),
                                      if (group.name != unassigned)
                                        _buildSoftMetaPill(
                                          Icons.groups_outlined,
                                          group.name,
                                          isDark,
                                          subtextColor,
                                          textColor,
                                        ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6.5,
                                          vertical: 2.5,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981)
                                              .withValues(alpha: 0.11),
                                          borderRadius:
                                              BorderRadius.circular(50),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.beach_access_rounded,
                                              size: 10.5,
                                              color: Color(0xFF10B981),
                                            ),
                                            const SizedBox(width: 3),
                                            Text(
                                              '${leaveHours.toStringAsFixed(1)}h',
                                              style: const TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.w700,
                                                color: Color(0xFF10B981),
                                                fontFeatures: [
                                                  FontFeature.tabularFigures(),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // 3. Status & Role
                          Expanded(
                            flex: 20,
                            child: Padding(
                              padding:
                                  const EdgeInsetsDirectional.only(end: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildStatusBadge(
                                    provider,
                                    employee,
                                    isDark,
                                    now,
                                  ),
                                  const SizedBox(height: 5),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2.5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: roleColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(50),
                                    ),
                                    child: Text(
                                      _roleLabel(provider, employee.role),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w700,
                                        color: roleColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),

                          // 4. Face ID status
                          Expanded(
                            flex: 13,
                            child: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: InkWell(
                                borderRadius: BorderRadius.circular(50),
                                onTap: () => _showFaceIdManageDialog(
                                  context,
                                  employee,
                                  provider,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 4.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: (hasFaceId
                                            ? const Color(0xFF10B981)
                                            : subtextColor)
                                        .withValues(
                                      alpha: isDark ? 0.14 : 0.08,
                                    ),
                                    borderRadius: BorderRadius.circular(50),
                                    border: Border.all(
                                      color: (hasFaceId
                                              ? const Color(0xFF10B981)
                                              : subtextColor)
                                          .withValues(alpha: 0.25),
                                      width: 0.8,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        hasFaceId
                                            ? Icons.face_retouching_natural
                                            : Icons.face_outlined,
                                        size: 13.5,
                                        color: hasFaceId
                                            ? const Color(0xFF10B981)
                                            : subtextColor,
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          hasFaceId
                                              ? provider
                                                  .translate('face_id_active')
                                              : provider
                                                  .translate('no_face_id'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: hasFaceId
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: hasFaceId
                                                ? const Color(0xFF10B981)
                                                : subtextColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),

                          // 5. Inline Actions
                          SizedBox(
                            width: 185,
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                _buildActionIconButton(
                                  tooltip: provider.translate(
                                    hasFaceId
                                        ? 'emp_action_face_manage'
                                        : 'emp_action_face_register',
                                  ),
                                  icon: hasFaceId
                                      ? Icons.face_retouching_natural
                                      : Icons.face_outlined,
                                  color: hasFaceId
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFF64748B),
                                  isDark: isDark,
                                  onTap: () => _showFaceIdManageDialog(
                                    context,
                                    employee,
                                    provider,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _buildActionIconButton(
                                  tooltip:
                                      provider.translate('emp_action_view'),
                                  icon: Icons.visibility_outlined,
                                  color: const Color(0xFF6366F1),
                                  isDark: isDark,
                                  onTap: () => _showUserDetailsDialog(
                                    context,
                                    employee,
                                    provider,
                                    isDark,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _buildActionIconButton(
                                  tooltip:
                                      provider.translate('emp_action_edit'),
                                  icon: Icons.edit_outlined,
                                  color: teal,
                                  isDark: isDark,
                                  onTap: () => _showUserFormDialog(
                                    context: context,
                                    provider: provider,
                                    employee: employee,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _buildActionIconButton(
                                  tooltip: provider.translate(
                                    employee.disabled
                                        ? 'emp_action_activate'
                                        : 'emp_action_suspend',
                                  ),
                                  icon: employee.disabled
                                      ? Icons.check_circle_outline
                                      : Icons.block_outlined,
                                  color: employee.disabled
                                      ? const Color(0xFF10B981)
                                      : _resignedAmber,
                                  isDark: isDark,
                                  onTap: () => _toggleEmployeeStatus(
                                    context,
                                    provider,
                                    employee,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                _buildActionIconButton(
                                  tooltip:
                                      provider.translate('emp_action_delete'),
                                  icon: Icons.delete_outline,
                                  color: _suspendedRed,
                                  isDark: isDark,
                                  onTap: () => _showDeleteConfirm(
                                    context,
                                    employee,
                                    provider,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],

            // Subtle Footer Bar
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
              decoration: BoxDecoration(
                color: headerBg,
                border: Border(
                  top: BorderSide(color: borderColor, width: 1),
                ),
              ),
              child: Row(
                children: [
                  Text(
                    provider
                        .translate('emp_showing_count')
                        .replaceAll('{shown}', '${employees.length}')
                        .replaceAll('{total}', '$totalCount'),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: subtextColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final isResignedFilter = _selectedStatusFilter == 'resigned';
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final teal = isDark ? _tealDark : _tealLight;
    final accent = isResignedFilter ? _resignedAmber : teal;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 48),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isResignedFilter
                  ? Icons.person_off_outlined
                  : Icons.people_outline_rounded,
              size: 32,
              color: accent,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            provider.translate(
              isResignedFilter ? 'emp_empty_resigned_title' : 'emp_empty_title',
            ),
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            provider.translate(
              isResignedFilter ? 'emp_empty_resigned_sub' : 'emp_empty_sub',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
          ),
          if (_hasActiveFilters()) ...[
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: _resetFilters,
              icon: const Icon(Icons.restart_alt_rounded, size: 17),
              label: Text(provider.translate('emp_reset_filters')),
              style: OutlinedButton.styleFrom(
                foregroundColor: teal,
                side: BorderSide(color: teal.withValues(alpha: 0.5)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(50),
                ),
                padding:
                    const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                textStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  static bool _isPdfDocument(String source) {
    final clean = source.trim();
    if (clean.toLowerCase().endsWith('.pdf')) return true;
    if (clean.startsWith('data:application/pdf')) return true;
    if (clean.contains('application/pdf')) return true;
    try {
      String base64Str = clean;
      if (base64Str.contains(',')) {
        base64Str = base64Str.split(',').last;
      }
      base64Str = base64Str.replaceAll(RegExp(r'\s+'), '');
      if (base64Str.length > 8) {
        final decodedHeader = utf8.decode(base64Decode(base64Str.substring(0, 8)), allowMalformed: true);
        if (decodedHeader.startsWith('%PDF')) return true;
      }
    } catch (_) {}
    return false;
  }

  static Uint8List? _getDocumentBytes(String source) {
    try {
      String base64Str = source.trim();
      if (base64Str.contains(',')) {
        base64Str = base64Str.split(',').last;
      }
      base64Str = base64Str.replaceAll(RegExp(r'\s+'), '');
      return base64Decode(base64Str);
    } catch (e) {
      debugPrint('Error decoding document bytes: $e');
      return null;
    }
  }

  static Future<void> _downloadDocumentFile(BuildContext context, String title, String source) async {
    try {
      final isPdf = _isPdfDocument(source);
      final bytes = _getDocumentBytes(source);
      if (bytes == null || bytes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to read file data for download.'), backgroundColor: Colors.redAccent),
        );
        return;
      }

      final cleanTitle = title.replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
      final fileName = '${cleanTitle}_${DateTime.now().millisecondsSinceEpoch}';

      await FileSaver.instance.saveFile(
        name: fileName,
        bytes: bytes,
        fileExtension: isPdf ? 'pdf' : 'jpg',
        mimeType: isPdf ? MimeType.pdf : MimeType.jpeg,
      );

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 8),
                Text('$title downloaded successfully!'),
              ],
            ),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      debugPrint('Error saving file: $e');
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to download document: $e'), backgroundColor: Colors.redAccent),
        );
      }
    }
  }

  static void showDocumentPreviewDialog(BuildContext context, String title, String documentSource) {
    final isPdf = _isPdfDocument(documentSource);
    final docBytes = _getDocumentBytes(documentSource);
    final imageProvider = !isPdf ? getAvatarProvider(documentSource) : null;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (ctx) {
        bool isFullScreen = false;
        return StatefulBuilder(
          builder: (dialogCtx, setModalState) {
            final screenWidth = MediaQuery.of(context).size.width;
            final screenHeight = MediaQuery.of(context).size.height;

            return Dialog(
              backgroundColor: Colors.transparent,
              insetPadding: isFullScreen ? EdgeInsets.zero : const EdgeInsets.all(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(isFullScreen ? 0 : 20),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  width: isFullScreen ? screenWidth : 780,
                  height: isFullScreen ? screenHeight : 820,
                  constraints: BoxConstraints(
                    maxWidth: isFullScreen ? screenWidth : screenWidth * 0.94,
                    maxHeight: isFullScreen ? screenHeight : screenHeight * 0.92,
                  ),
                  color: isDark ? const Color(0xFF0F172A) : Colors.white,
                  child: Column(
                    children: [
                      // Header
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                          border: Border(bottom: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                              color: isPdf ? Colors.redAccent : const Color(0xFF2E65FF),
                              size: 22,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                                    ),
                                  ),
                                  Text(
                                    isPdf ? 'PDF Document Viewer' : 'Image File',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                isFullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                                size: 22,
                              ),
                              tooltip: isFullScreen ? 'Exit Full Screen' : 'Full Screen',
                              color: isDark ? Colors.white70 : const Color(0xFF64748B),
                              onPressed: () {
                                setModalState(() {
                                  isFullScreen = !isFullScreen;
                                });
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 20),
                              color: isDark ? Colors.white70 : const Color(0xFF64748B),
                              onPressed: () => Navigator.pop(dialogCtx),
                            ),
                          ],
                        ),
                      ),

                      // Content Body
                      Expanded(
                        child: Container(
                          color: isDark ? Colors.black26 : const Color(0xFFF1F5F9),
                          child: isPdf
                              ? (docBytes != null && docBytes.isNotEmpty
                                  ? ClipRRect(
                                      child: SfPdfViewer.memory(
                                        docBytes,
                                        enableDoubleTapZooming: true,
                                        canShowScrollHead: true,
                                        canShowScrollStatus: true,
                                        onDocumentLoadFailed: (PdfDocumentLoadFailedDetails details) {
                                          debugPrint('SfPdfViewer load failed: ${details.error} - ${details.description}');
                                        },
                                      ),
                                    )
                                  : Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(Icons.error_outline_rounded, size: 48, color: Colors.redAccent),
                                          const SizedBox(height: 12),
                                          Text(
                                            'Unable to decode PDF content',
                                            style: TextStyle(color: isDark ? Colors.white70 : Colors.black87),
                                          ),
                                        ],
                                      ),
                                    ))
                              : InteractiveViewer(
                                  minScale: 0.5,
                                  maxScale: 4.0,
                                  child: imageProvider != null
                                      ? Image(image: imageProvider, fit: BoxFit.contain)
                                      : const Center(
                                          child: Text('Unable to display file preview', style: TextStyle(color: Colors.white70)),
                                        ),
                                ),
                        ),
                      ),

                      // Footer Actions
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white.withValues(alpha: 0.03) : Colors.white,
                          border: Border(top: BorderSide(color: isDark ? Colors.white12 : Colors.black12)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              docBytes != null ? '${(docBytes.lengthInBytes / 1024).toStringAsFixed(1)} KB' : '',
                              style: TextStyle(fontSize: 12, color: isDark ? Colors.white60 : const Color(0xFF64748B)),
                            ),
                            Row(
                              children: [
                                OutlinedButton.icon(
                                  onPressed: () => _downloadDocumentFile(context, title, documentSource),
                                  icon: const Icon(Icons.download_rounded, size: 16),
                                  label: const Text('Download File', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                TextButton(
                                  onPressed: () => Navigator.pop(dialogCtx),
                                  child: Text('Close', style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF64748B))),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showUserDetailsDialog(
    BuildContext context,
    CompanyEmployee employee,
    AttendanceProvider provider,
    bool isDark,
  ) {
    int activeTab = 0;
    final primaryColor = const Color(0xFF2E65FF);
    final tabBg = isDark ? const Color(0xFF0F172A).withValues(alpha: 0.6) : const Color(0xFFF1F5F9);
    final tabActiveBg = primaryColor.withValues(alpha: 0.18);

    showGlassDialog(
      context: context,
      title: employee.name,
      subtitle: 'Employee Profile & Records',
      icon: Icons.person,
      content: StatefulBuilder(
        builder: (ctx, setDetailsState) {
          return SizedBox(
            width: double.maxFinite,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                // Top Segmented Tabs
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: tabBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setDetailsState(() => activeTab = 0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: activeTab == 0 ? tabActiveBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.badge_outlined,
                                  size: 15,
                                  color: activeTab == 0 ? primaryColor : (isDark ? Colors.white60 : Colors.black54),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'General Info',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: activeTab == 0 ? FontWeight.bold : FontWeight.normal,
                                    color: activeTab == 0 ? primaryColor : (isDark ? Colors.white70 : Colors.black87),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setDetailsState(() => activeTab = 1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: activeTab == 1 ? tabActiveBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.work_outline_rounded,
                                  size: 15,
                                  color: activeTab == 1 ? primaryColor : (isDark ? Colors.white60 : Colors.black54),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'System Info',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: activeTab == 1 ? FontWeight.bold : FontWeight.normal,
                                    color: activeTab == 1 ? primaryColor : (isDark ? Colors.white70 : Colors.black87),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setDetailsState(() => activeTab = 2),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: activeTab == 2 ? tabActiveBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.folder_shared_outlined,
                                  size: 15,
                                  color: activeTab == 2 ? primaryColor : (isDark ? Colors.white60 : Colors.black54),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  'Documents',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: activeTab == 2 ? FontWeight.bold : FontWeight.normal,
                                    color: activeTab == 2 ? primaryColor : (isDark ? Colors.white70 : Colors.black87),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Content for selected tab
                if (activeTab == 0) ...[
                  // General Info Tab
                  _buildDetailRow('Full Name', employee.name, isDark),
                  _buildDetailRow('Date of Birth', employee.dateOfBirth?.isNotEmpty == true ? employee.dateOfBirth! : 'N/A', isDark),
                  _buildDetailRow('Gender', employee.gender?.isNotEmpty == true ? employee.gender! : 'N/A', isDark),
                  _buildDetailRow('Marital Status', employee.maritalStatus?.isNotEmpty == true ? employee.maritalStatus! : 'N/A', isDark),
                  _buildDetailRow('Phone No', employee.phoneNumber.isNotEmpty ? employee.phoneNumber : 'N/A', isDark),
                  _buildDetailRow('Nationality', employee.nationality?.isNotEmpty == true ? employee.nationality! : 'N/A', isDark),
                  _buildDetailRow('Blood Group', employee.bloodGroup?.isNotEmpty == true ? employee.bloodGroup! : 'N/A', isDark),
                  _buildDetailRow('Address', employee.address?.isNotEmpty == true ? employee.address! : 'N/A', isDark),
                  const Divider(height: 16),
                  _buildDetailRow('Emergency Contact', employee.emergencyContact?.isNotEmpty == true ? employee.emergencyContact! : 'N/A', isDark),
                  _buildDetailRow('Emergency Phone', employee.emergencyPhone?.isNotEmpty == true ? employee.emergencyPhone! : 'N/A', isDark),
                ] else if (activeTab == 1) ...[
                  // Employment & System Tab
                  _buildDetailRow('User ID', employee.id, isDark),
                  _buildDetailRow('Email', employee.email, isDark),
                  _buildDetailRow('Role', employee.role.toUpperCase(), isDark),
                  _buildDetailRow('Position', employee.position, isDark),
                  _buildDetailRow('Hire Date', employee.startDate.isNotEmpty ? employee.startDate : 'N/A', isDark),
                  _buildDetailRow('Annual Leave Balance', '${provider.getEffectiveAnnualLeaveBalance(employee).toStringAsFixed(1)} hours', isDark),
                  _buildDetailRow('Account Status', employee.disabled ? 'SUSPENDED' : 'ACTIVE', isDark),

                  _buildDetailRow(
                    'Face ID Biometrics',
                    employee.faceEmbedding != null ? 'ENROLLED & VERIFIED' : 'NOT ENROLLED',
                    isDark,
                    valueColor: employee.faceEmbedding != null ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                  ),
                ] else ...[
                  // Documents Info Tab
                  _buildDetailRow('National Card No', employee.nationalCardNo?.isNotEmpty == true ? employee.nationalCardNo! : 'N/A', isDark),
                  _buildDetailRow('Passport No', employee.passportNo?.isNotEmpty == true ? employee.passportNo! : 'N/A', isDark),
                  _buildDetailRow('Passport Expire Date', employee.passportExpiryDate?.isNotEmpty == true ? employee.passportExpiryDate! : 'N/A', isDark),
                  _buildDetailRow('Residence Card No', employee.residenceCardNo?.isNotEmpty == true ? employee.residenceCardNo! : 'N/A', isDark),
                  _buildDetailRow('Residence Card Expire Date', employee.residenceCardExpiryDate?.isNotEmpty == true ? employee.residenceCardExpiryDate! : 'N/A', isDark),
                  const SizedBox(height: 12),
                  Text(
                    'Document Attachments',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: buildDocAttachmentCard(
                          context,
                          'National Card',
                          employee.nationalCardAttachment,
                          isDark,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: buildDocAttachmentCard(
                          context,
                          'Passport',
                          employee.passportAttachment,
                          isDark,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: buildDocAttachmentCard(
                          context,
                          'Residence Card',
                          employee.residenceCardAttachment,
                          isDark,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          );
        },
      ),
      actions: [
        TextButton.icon(
          onPressed: () {
            Navigator.pop(context);
            _showFaceIdManageDialog(context, employee, provider);
          },
          icon: Icon(
            employee.faceEmbedding != null ? Icons.face_retouching_natural : Icons.face_outlined,
            size: 16,
            color: const Color(0xFF00E5CE),
          ),
          label: Text(
            employee.faceEmbedding != null ? 'Manage Face ID' : 'Enroll Face ID',
            style: const TextStyle(color: Color(0xFF00E5CE), fontWeight: FontWeight.bold),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Close', style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF64748B))),
        ),
      ],
    );
  }

  static Widget buildDocAttachmentCard(BuildContext context, String title, String? attachment, bool isDark) {
    final hasAttachment = attachment != null && attachment.trim().isNotEmpty;
    final isPdf = hasAttachment ? _isPdfDocument(attachment) : false;
    final cardBg = isDark ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.03);
    final borderColor = isDark ? Colors.white12 : Colors.black12;

    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: hasAttachment ? () => showDocumentPreviewDialog(context, title, attachment) : null,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: hasAttachment
                ? (isPdf ? Colors.redAccent.withValues(alpha: 0.5) : const Color(0xFF2E65FF).withValues(alpha: 0.4))
                : borderColor,
          ),
        ),
        child: Column(
          children: [
            Icon(
              hasAttachment
                  ? (isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded)
                  : Icons.insert_drive_file_outlined,
              size: 26,
              color: hasAttachment
                  ? (isPdf ? Colors.redAccent : const Color(0xFF2E65FF))
                  : (isDark ? Colors.white38 : Colors.black38),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              hasAttachment ? (isPdf ? 'PDF File' : 'View File') : 'No File',
              style: TextStyle(
                fontSize: 9.5,
                color: hasAttachment
                    ? (isPdf ? Colors.redAccent : const Color(0xFF10B981))
                    : (isDark ? Colors.white38 : Colors.black38),
                fontWeight: hasAttachment ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, bool isDark, {Color? valueColor}) {
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: subtextColor,
            ),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: valueColor ?? textColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static void _showUserFormDialog({
    required BuildContext context,
    required AttendanceProvider provider,
    CompanyEmployee? employee,
  }) {
    final isEditing = employee != null;
    final targetCompany = (employee != null && employee.companyCode.isNotEmpty)
        ? employee.companyCode
        : (provider.currentCompanyCode == 'all' ? '' : provider.currentCompanyCode);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    final labelColor = isDark ? Colors.white70 : const Color(0xFF475569);
    final hintColor = isDark ? Colors.white38 : const Color(0xFF94A3B8);
    final iconColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    final dropdownBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final cardBg = isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03);
    final borderColor = isDark ? Colors.white12 : Colors.black12;
    final dividerColor = isDark ? Colors.white12 : Colors.black12;
    final cancelColor = isDark ? Colors.white70 : const Color(0xFF64748B);
    final primaryColor = const Color(0xFF2E65FF);
    final nowStr = DateFormat('yyyy-MM-dd').format(DateTime.now());

    // Basic & System Controllers
    final userIdController = TextEditingController(
      text: employee != null
          ? employee.id
          : provider.getNextEmployeeId(companyCode: targetCompany.isNotEmpty ? targetCompany : null),
    );
    final nameController = TextEditingController(text: employee?.name ?? '');
    final emailController = TextEditingController(text: employee?.email ?? '');
    final positionController = TextEditingController(text: employee?.position ?? '');
    final passwordController = TextEditingController(text: employee?.password ?? '');
    final phoneController = TextEditingController(text: employee?.phoneNumber ?? '');
    final salaryController = TextEditingController(text: employee?.basicSalary.toString() ?? '0');

    final startDateController = TextEditingController(
      text: employee?.startDate.isNotEmpty == true
          ? employee!.startDate
          : nowStr,
    );
    final endDateController = TextEditingController(
      text: employee?.endDate ?? '',
    );
    final groupStartDateController = TextEditingController(
      text: employee?.groupStartDate.isNotEmpty == true
          ? employee!.groupStartDate
          : (employee?.startDate.isNotEmpty == true
              ? employee!.startDate
              : nowStr),
    );
    final groupEndDateController = TextEditingController();

    // General Info Controllers & State
    final dobController = TextEditingController(text: employee?.dateOfBirth ?? '');
    final validGenders = ['Male', 'Female'];
    String? selectedGender = validGenders.contains(employee?.gender) ? employee?.gender : null;
    final validMarital = ['Single', 'Married', 'Divorced', 'Widowed'];
    String? selectedMaritalStatus = validMarital.contains(employee?.maritalStatus) ? employee?.maritalStatus : null;
    final emergencyContactController = TextEditingController(text: employee?.emergencyContact ?? '');
    final emergencyPhoneController = TextEditingController(text: employee?.emergencyPhone ?? '');
    final validBlood = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];
    String? selectedBloodGroup = validBlood.contains(employee?.bloodGroup) ? employee?.bloodGroup : null;
    final nationalityController = TextEditingController(text: employee?.nationality ?? '');
    final addressController = TextEditingController(text: employee?.address ?? '');

    // Documents Info Controllers & State
    final nationalCardNoController = TextEditingController(text: employee?.nationalCardNo ?? '');
    final passportNoController = TextEditingController(text: employee?.passportNo ?? '');
    final passportExpiryController = TextEditingController(text: employee?.passportExpiryDate ?? '');
    final residenceCardNoController = TextEditingController(text: employee?.residenceCardNo ?? '');
    final residenceCardExpiryController = TextEditingController(text: employee?.residenceCardExpiryDate ?? '');

    String? nationalCardAttachment = employee?.nationalCardAttachment;
    String? passportAttachment = employee?.passportAttachment;
    String? residenceCardAttachment = employee?.residenceCardAttachment;
    
    int activeFormTab = 0; // 0: General Info, 1: System & Job, 2: Documents Info
    String selectedRole = employee?.role ?? 'employee';
    String? selectedStructure = employee?.structureId;
    String? selectedGroup = employee?.groupId;
    bool isDisabled = employee?.disabled ?? false;
    List<double>? formFaceEmbedding = employee?.faceEmbedding;

    List<GroupHistoryEntry> tempGroupHistory = [];
    if (employee != null) {
      if (employee.groupHistory.isNotEmpty) {
        tempGroupHistory = List<GroupHistoryEntry>.from(employee.groupHistory);
      } else if (employee.groupId != null && employee.groupId!.isNotEmpty) {
        tempGroupHistory = [
          GroupHistoryEntry(
            groupId: employee.groupId!,
            startDate: employee.groupStartDate.isNotEmpty
                ? employee.groupStartDate
                : (employee.startDate.isNotEmpty
                    ? employee.startDate
                    : nowStr),
            endDate: '',
          ),
        ];
      }
    }

    Future<void> pickAttachment({
      required BuildContext ctx,
      required String docTitle,
      required Function(String? base64) onPicked,
    }) async {
      final picker = ImagePicker();
      showModalBottomSheet(
        context: ctx,
        backgroundColor: dropdownBg,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (bCtx) => SafeArea(
          child: Wrap(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  provider.translate('attach_doc_title').replaceAll('{title}', docTitle),
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: textColor),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_rounded, color: Colors.redAccent),
                title: Text(provider.translate('select_pdf_document'), style: TextStyle(color: textColor, fontWeight: FontWeight.bold)),
                subtitle: Text(provider.translate('attach_pdf_file'), style: TextStyle(color: subtextColor, fontSize: 11)),
                onTap: () async {
                  Navigator.pop(bCtx);
                  await Future.delayed(const Duration(milliseconds: 150));
                  try {
                    FilePickerResult? result;
                    try {
                      result = await FilePicker.pickFiles(
                        type: FileType.custom,
                        allowedExtensions: ['pdf', 'PDF'],
                        withData: true,
                      );
                    } catch (e1) {
                      debugPrint('FilePicker custom extension failed, trying any: $e1');
                      result = await FilePicker.pickFiles(
                        type: FileType.any,
                        withData: true,
                      );
                    }

                    if (result != null && result.files.isNotEmpty) {
                      final file = result.files.first;
                      final nameLower = file.name.toLowerCase();
                      if (!nameLower.endsWith('.pdf')) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text('Please select a valid PDF (.pdf) file.'),
                              backgroundColor: Colors.orangeAccent,
                            ),
                          );
                        }
                        return;
                      }

                      Uint8List? fileBytes = file.bytes;
                      final filePath = file.path;
                      if (fileBytes == null && filePath != null) {
                        try {
                          final f = File(filePath);
                          if (f.existsSync()) {
                            fileBytes = await f.readAsBytes();
                          }
                        } catch (readErr) {
                          debugPrint('Error reading file from path: $readErr');
                        }
                      }

                      if (fileBytes != null && fileBytes.isNotEmpty) {
                        if (fileBytes.lengthInBytes > 4 * 1024 * 1024) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              const SnackBar(
                                content: Text('PDF is too large (max 4 MB). Please select a smaller file.'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                          }
                          return;
                        }

                        onPicked(base64Encode(fileBytes));
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                              content: Text('${file.name} attached successfully!'),
                              backgroundColor: const Color(0xFF10B981),
                              duration: const Duration(seconds: 2),
                            ),
                          );
                        }
                      } else {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text('Could not read the selected PDF file content.'),
                              backgroundColor: Colors.redAccent,
                            ),
                          );
                        }
                      }
                    }
                  } catch (e, stack) {
                    debugPrint('PDF picker error: $e\n$stack');
                    if (ctx.mounted) {
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          content: Text('Error opening file picker: $e'),
                          backgroundColor: Colors.redAccent,
                        ),
                      );
                    }
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined, color: Color(0xFF10B981)),
                title: Text(provider.translate('choose_image_gallery'), style: TextStyle(color: textColor)),
                subtitle: Text(provider.translate('attach_photo_scanned'), style: TextStyle(color: subtextColor, fontSize: 11)),
                onTap: () async {
                  Navigator.pop(bCtx);
                  try {
                    final image = await picker.pickImage(source: ImageSource.gallery, maxWidth: 1200, maxHeight: 1200, imageQuality: 80);
                    if (image != null) {
                      final bytes = await image.readAsBytes();
                      try {
                        final decoded = img.decodeImage(bytes);
                        if (decoded != null) {
                          final resized = img.copyResize(decoded, width: 800);
                          final compressed = img.encodeJpg(resized, quality: 75);
                          onPicked(base64Encode(compressed));
                        } else {
                          onPicked(base64Encode(bytes));
                        }
                      } catch (_) {
                        onPicked(base64Encode(bytes));
                      }
                    }
                  } catch (e) {
                    debugPrint('Gallery error: $e');
                  }
                },
              ),
              ListTile(
                leading: const Icon(Icons.camera_alt_outlined, color: Color(0xFF2E65FF)),
                title: Text(provider.translate('take_photo_camera'), style: TextStyle(color: textColor)),
                subtitle: Text(provider.translate('capture_id_doc'), style: TextStyle(color: subtextColor, fontSize: 11)),
                onTap: () async {
                  Navigator.pop(bCtx);
                  try {
                    final photo = await picker.pickImage(source: ImageSource.camera, maxWidth: 1200, maxHeight: 1200, imageQuality: 80);
                    if (photo != null) {
                      final bytes = await photo.readAsBytes();
                      try {
                        final decoded = img.decodeImage(bytes);
                        if (decoded != null) {
                          final resized = img.copyResize(decoded, width: 800);
                          final compressed = img.encodeJpg(resized, quality: 75);
                          onPicked(base64Encode(compressed));
                        } else {
                          onPicked(base64Encode(bytes));
                        }
                      } catch (_) {
                        onPicked(base64Encode(bytes));
                      }
                    }
                  } catch (e) {
                    debugPrint('Camera error: $e');
                  }
                },
              ),
            ],
          ),
        ),
      );
    }

    Widget buildAttachmentPickerBox({
      required BuildContext ctx,
      required String title,
      required String? attachmentValue,
      required VoidCallback onPick,
      required VoidCallback onRemove,
    }) {
      final hasFile = attachmentValue != null && attachmentValue.trim().isNotEmpty;
      final isPdf = hasFile ? _isPdfDocument(attachmentValue) : false;
      return Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: hasFile
                ? (isPdf ? Colors.redAccent.withValues(alpha: 0.5) : primaryColor.withValues(alpha: 0.5))
                : borderColor,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: hasFile
                    ? (isPdf ? Colors.redAccent.withValues(alpha: 0.15) : primaryColor.withValues(alpha: 0.15))
                    : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(
                hasFile
                    ? (isPdf ? Icons.picture_as_pdf_rounded : Icons.check_circle_rounded)
                    : Icons.attach_file_rounded,
                color: hasFile ? (isPdf ? Colors.redAccent : primaryColor) : iconColor,
                size: 22,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hasFile
                        ? (isPdf ? provider.translate('pdf_attached') : provider.translate('image_attached'))
                        : provider.translate('no_file_attached'),
                    style: TextStyle(
                      color: hasFile ? (isPdf ? Colors.redAccent : const Color(0xFF10B981)) : subtextColor,
                      fontSize: 11,
                      fontWeight: hasFile ? FontWeight.bold : FontWeight.normal,
                    ),
                  ),
                ],
              ),
            ),
            if (hasFile) ...[
              IconButton(
                icon: const Icon(Icons.visibility_outlined, size: 20, color: Color(0xFF2E65FF)),
                tooltip: provider.translate('preview_download'),
                onPressed: () => showDocumentPreviewDialog(ctx, title, attachmentValue),
              ),
              IconButton(
                icon: const Icon(Icons.delete_outline, size: 20, color: Colors.redAccent),
                tooltip: provider.translate('remove_action'),
                onPressed: onRemove,
              ),
            ] else ...[
              OutlinedButton.icon(
                onPressed: onPick,
                icon: const Icon(Icons.upload_file, size: 15),
                label: Text(provider.translate('attach_action'), style: const TextStyle(fontSize: 11)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ],
          ],
        ),
      );
    }

    showGlassDialog(
      context: context,
      title: isEditing ? provider.translate('edit_user') : provider.translate('add_new_user'),
      subtitle: isEditing ? provider.translate('update_user_properties') : provider.translate('create_new_system_account'),
      icon: isEditing ? Icons.edit_note_rounded : Icons.person_add_rounded,
      content: StatefulBuilder(
        builder: (context, setDialogState) {
          final tabBg = isDark ? const Color(0xFF0F172A).withValues(alpha: 0.6) : const Color(0xFFF1F5F9);
          final tabActiveBg = primaryColor.withValues(alpha: 0.18);

          return SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Tab Bar
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: tabBg,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setDialogState(() => activeFormTab = 0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: activeFormTab == 0 ? tabActiveBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.badge_outlined,
                                  size: 15,
                                  color: activeFormTab == 0 ? primaryColor : (isDark ? Colors.white60 : Colors.black54),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  provider.translate('general_info'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: activeFormTab == 0 ? FontWeight.bold : FontWeight.normal,
                                    color: activeFormTab == 0 ? primaryColor : (isDark ? Colors.white70 : Colors.black87),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setDialogState(() => activeFormTab = 1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: activeFormTab == 1 ? tabActiveBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.work_outline_rounded,
                                  size: 15,
                                  color: activeFormTab == 1 ? primaryColor : (isDark ? Colors.white60 : Colors.black54),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  provider.translate('job_and_system'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: activeFormTab == 1 ? FontWeight.bold : FontWeight.normal,
                                    color: activeFormTab == 1 ? primaryColor : (isDark ? Colors.white70 : Colors.black87),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(9),
                          onTap: () => setDialogState(() => activeFormTab = 2),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: activeFormTab == 2 ? tabActiveBg : Colors.transparent,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.folder_shared_outlined,
                                  size: 15,
                                  color: activeFormTab == 2 ? primaryColor : (isDark ? Colors.white60 : Colors.black54),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  provider.translate('documents'),
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: activeFormTab == 2 ? FontWeight.bold : FontWeight.normal,
                                    color: activeFormTab == 2 ? primaryColor : (isDark ? Colors.white70 : Colors.black87),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // ================= TAB 0: GENERAL INFO =================
                if (activeFormTab == 0) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 4,
                        child: TextField(
                          controller: userIdController,
                          style: TextStyle(color: textColor, fontWeight: FontWeight.bold),
                          keyboardType: TextInputType.text,
                          decoration: InputDecoration(
                            labelText: '${provider.translate('user_id')} *',
                            labelStyle: TextStyle(color: labelColor),
                            prefixIcon: const Icon(Icons.tag_rounded, size: 18, color: Color(0xFF2E65FF)),
                            helperText: isEditing ? provider.translate('device_system_id') : provider.translate('auto_sequence_id'),
                            helperStyle: TextStyle(color: subtextColor, fontSize: 10),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 7,
                        child: TextField(
                          controller: nameController,
                          style: TextStyle(color: textColor),
                          decoration: InputDecoration(
                            labelText: '${provider.translate('full_name')} *',
                            labelStyle: TextStyle(color: labelColor),
                            prefixIcon: Icon(Icons.person_outline, size: 18, color: iconColor),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Date of Birth & Gender
                  Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final current = DateTime.tryParse(dobController.text) ?? DateTime(1995, 1, 1);
                            final picked = await showCompactDatePicker(
                              context: context,
                              initialDate: current,
                              firstDate: DateTime(1940),
                              lastDate: DateTime.now(),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                dobController.text = DateFormat('yyyy-MM-dd').format(picked);
                              });
                            }
                          },
                          child: IgnorePointer(
                            child: TextField(
                              controller: dobController,
                              style: TextStyle(color: textColor),
                              decoration: InputDecoration(
                                isDense: true,
                                labelText: provider.translate('birthday'),
                                labelStyle: TextStyle(color: labelColor),
                                prefixIcon: Icon(Icons.cake_outlined, size: 18, color: iconColor),
                                hintText: 'YYYY-MM-DD',
                                hintStyle: TextStyle(color: hintColor),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          isExpanded: true,
                          initialValue: selectedGender,
                          dropdownColor: dropdownBg,
                          style: TextStyle(color: textColor),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: provider.translate('gender'),
                            labelStyle: TextStyle(color: labelColor),
                            prefixIcon: Icon(Icons.wc_outlined, size: 18, color: iconColor),
                          ),
                          items: [
                            DropdownMenuItem(value: null, child: Text(provider.translate('not_specified'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                            DropdownMenuItem(value: 'Male', child: Text(provider.translate('male'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                            DropdownMenuItem(value: 'Female', child: Text(provider.translate('female'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                          ],
                          onChanged: (val) => setDialogState(() => selectedGender = val),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Marital Status & Blood Group
                  Row(
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          isExpanded: true,
                          initialValue: selectedMaritalStatus,
                          dropdownColor: dropdownBg,
                          style: TextStyle(color: textColor),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: provider.translate('marital_status'),
                            labelStyle: TextStyle(color: labelColor),
                            prefixIcon: Icon(Icons.favorite_border_rounded, size: 18, color: iconColor),
                          ),
                          items: [
                            DropdownMenuItem(value: null, child: Text(provider.translate('not_specified'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                            DropdownMenuItem(value: 'Single', child: Text(provider.translate('single'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                            DropdownMenuItem(value: 'Married', child: Text(provider.translate('married'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                            DropdownMenuItem(value: 'Divorced', child: Text(provider.translate('divorced'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                            DropdownMenuItem(value: 'Widowed', child: Text(provider.translate('widowed'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                          ],
                          onChanged: (val) => setDialogState(() => selectedMaritalStatus = val),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: DropdownButtonFormField<String?>(
                          isExpanded: true,
                          initialValue: selectedBloodGroup,
                          dropdownColor: dropdownBg,
                          style: TextStyle(color: textColor),
                          decoration: InputDecoration(
                            isDense: true,
                            labelText: provider.translate('blood_group'),
                            labelStyle: TextStyle(color: labelColor),
                            prefixIcon: Icon(Icons.bloodtype_outlined, size: 18, color: iconColor),
                          ),
                          items: [
                            DropdownMenuItem(value: null, child: Text(provider.translate('not_specified'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                            ...['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'].map(
                              (bg) => DropdownMenuItem(value: bg, child: Text(bg, overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                            ),
                          ],
                          onChanged: (val) => setDialogState(() => selectedBloodGroup = val),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Phone No & Nationality
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: phoneController,
                          style: TextStyle(color: textColor),
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            labelText: provider.translate('phone_no'),
                            labelStyle: TextStyle(color: labelColor),
                            prefixIcon: Icon(Icons.phone_outlined, size: 18, color: iconColor),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: nationalityController,
                          style: TextStyle(color: textColor),
                          decoration: InputDecoration(
                            labelText: provider.translate('nationality'),
                            labelStyle: TextStyle(color: labelColor),
                            prefixIcon: Icon(Icons.public_outlined, size: 18, color: iconColor),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Address
                  TextField(
                    controller: addressController,
                    style: TextStyle(color: textColor),
                    decoration: InputDecoration(
                      labelText: provider.translate('address'),
                      labelStyle: TextStyle(color: labelColor),
                      prefixIcon: Icon(Icons.home_outlined, size: 18, color: iconColor),
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Emergency / Close personal relations
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: borderColor),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          provider.translate('emergency_and_close_contacts'),
                          style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: emergencyContactController,
                          style: TextStyle(color: textColor),
                          decoration: InputDecoration(
                            labelText: provider.translate('close_personal_relationships'),
                            labelStyle: TextStyle(color: labelColor, fontSize: 12),
                            prefixIcon: Icon(Icons.people_outline, size: 18, color: iconColor),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: emergencyPhoneController,
                          style: TextStyle(color: textColor),
                          keyboardType: TextInputType.phone,
                          decoration: InputDecoration(
                            labelText: provider.translate('close_personal_phone_no'),
                            labelStyle: TextStyle(color: labelColor, fontSize: 12),
                            prefixIcon: Icon(Icons.contact_phone_outlined, size: 18, color: iconColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                ]

                // ================= TAB 1: SYSTEM & JOB =================
                else if (activeFormTab == 1) ...[
                  TextField(
                    controller: emailController,
                    style: TextStyle(color: textColor),
                    keyboardType: TextInputType.emailAddress,
                    decoration: InputDecoration(
                      labelText: '${provider.translate('email_address_label')} *',
                      labelStyle: TextStyle(color: labelColor),
                      prefixIcon: Icon(Icons.email_outlined, size: 18, color: iconColor),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: positionController,
                    style: TextStyle(color: textColor),
                    decoration: InputDecoration(
                      labelText: provider.translate('position_job_title'),
                      labelStyle: TextStyle(color: labelColor),
                      prefixIcon: Icon(Icons.badge_outlined, size: 18, color: iconColor),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Employee Start Date (Hire Date)
                  InkWell(
                    onTap: () async {
                      final initial = DateTime.tryParse(startDateController.text) ?? DateTime.now();
                      final picked = await showCompactDatePicker(
                        context: context,
                        initialDate: initial,
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (picked != null) {
                        setDialogState(() {
                          startDateController.text = DateFormat('yyyy-MM-dd').format(picked);
                        });
                      }
                    },
                    child: IgnorePointer(
                      child: TextField(
                        controller: startDateController,
                        style: TextStyle(color: textColor),
                        decoration: InputDecoration(
                          labelText: '${provider.translate('hire_date')} *',
                          labelStyle: TextStyle(color: labelColor),
                          prefixIcon: Icon(Icons.calendar_today_rounded, size: 18, color: iconColor),
                          helperText: provider.translate('start_date_hint'),
                          helperStyle: TextStyle(color: subtextColor, fontSize: 10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Employee Last Working Day (Resignation Date)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final initial = CompanyEmployee.parseEmploymentDate(
                                  endDateController.text,
                                ) ??
                                DateTime.now();
                            final picked = await showCompactDatePicker(
                              context: context,
                              initialDate: initial,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                            );
                            if (picked != null) {
                              final formatted =
                                  DateFormat('yyyy-MM-dd').format(picked);
                              final today = DateTime.now();
                              final todayOnly =
                                  DateTime(today.year, today.month, today.day);
                              final pickedOnly =
                                  DateTime(picked.year, picked.month, picked.day);
                              setDialogState(() {
                                endDateController.text = formatted;
                                if (!pickedOnly.isAfter(todayOnly)) {
                                  isDisabled = true;
                                }
                              });
                            }
                          },
                          child: IgnorePointer(
                            child: TextField(
                              controller: endDateController,
                              style: TextStyle(color: textColor),
                              decoration: InputDecoration(
                                labelText:
                                    provider.translate('last_working_day'),
                                labelStyle: TextStyle(
                                  color: endDateController.text.trim().isNotEmpty
                                      ? const Color(0xFFD97706)
                                      : labelColor,
                                ),
                                prefixIcon: Icon(
                                  Icons.event_busy_rounded,
                                  size: 18,
                                  color: endDateController.text.trim().isNotEmpty
                                      ? const Color(0xFFD97706)
                                      : iconColor,
                                ),
                                helperText:
                                    provider.translate('last_working_day_hint'),
                                helperMaxLines: 2,
                                helperStyle: TextStyle(
                                  color: subtextColor,
                                  fontSize: 10,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      if (endDateController.text.trim().isNotEmpty) ...[
                        const SizedBox(width: 6),
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Tooltip(
                            message: provider.translate('clear_resignation'),
                            child: IconButton(
                              icon: const Icon(
                                Icons.close_rounded,
                                size: 20,
                                color: Color(0xFFEF4444),
                              ),
                              onPressed: () {
                                setDialogState(() {
                                  endDateController.clear();
                                  isDisabled = false;
                                });
                              },
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: passwordController,
                    style: TextStyle(color: textColor),
                    obscureText: true,
                    decoration: InputDecoration(
                      labelText: provider.translate('login_password_optional'),
                      labelStyle: TextStyle(color: labelColor),
                      prefixIcon: Icon(Icons.lock_outline, size: 18, color: iconColor),
                    ),
                  ),
                  const SizedBox(height: 12),
                  
                  // Role Selection Dropdown
                  Builder(
                    builder: (context) {
                      final validRoles = ['employee', 'supervisor', 'hr'];
                      final safeRole = validRoles.contains(selectedRole.toLowerCase())
                          ? selectedRole.toLowerCase()
                          : 'employee';
                      return DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: safeRole,
                        dropdownColor: dropdownBg,
                        style: TextStyle(color: textColor),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: provider.translate('access_role'),
                          labelStyle: TextStyle(color: labelColor),
                          prefixIcon: Icon(Icons.security_outlined, size: 18, color: iconColor),
                        ),
                        items: [
                          DropdownMenuItem(value: 'employee', child: Text(provider.translate('employee_role'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                          DropdownMenuItem(value: 'supervisor', child: Text(provider.translate('supervisor_role'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                          DropdownMenuItem(value: 'hr', child: Text(provider.translate('role_hr_admin'), overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(color: textColor))),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setDialogState(() => selectedRole = val);
                          }
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  // Structure Dropdown
                  Builder(
                    builder: (context) {
                      final seenStructs = <String?>{};
                      final structItems = <DropdownMenuItem<String?>>[
                        DropdownMenuItem(value: null, child: Text(provider.translate('none_unassigned'), style: TextStyle(color: textColor))),
                      ];
                      seenStructs.add(null);

                      for (final s in provider.structures) {
                        if (!seenStructs.contains(s.id)) {
                          seenStructs.add(s.id);
                          structItems.add(DropdownMenuItem(value: s.id, child: Text(s.name, style: TextStyle(color: textColor))));
                        }
                      }

                      if (selectedStructure != null && !seenStructs.contains(selectedStructure)) {
                        final structMatch = provider.structures.where((s) => s.id == selectedStructure).firstOrNull;
                        final label = structMatch?.name ?? '(${provider.translate('department')}: $selectedStructure)';
                        structItems.add(
                          DropdownMenuItem(
                            value: selectedStructure,
                            child: Text(label, style: TextStyle(color: textColor)),
                          ),
                        );
                      }

                      return DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: selectedStructure,
                        dropdownColor: dropdownBg,
                        style: TextStyle(color: textColor),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: provider.translate('structure_department'),
                          labelStyle: TextStyle(color: labelColor),
                          prefixIcon: Icon(Icons.corporate_fare_outlined, size: 18, color: iconColor),
                        ),
                        items: structItems,
                        onChanged: (val) {
                          setDialogState(() => selectedStructure = val);
                        },
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  // Group / Shift Dropdown
                  Builder(
                    builder: (context) {
                      final seenGroups = <String?>{};
                      final groupItems = <DropdownMenuItem<String?>>[
                        DropdownMenuItem(value: null, child: Text(provider.translate('none_standard'), style: TextStyle(color: textColor))),
                      ];
                      seenGroups.add(null);

                      for (final g in provider.groups) {
                        if (!seenGroups.contains(g.id)) {
                          seenGroups.add(g.id);
                          final shift = provider.shifts.where((s) => s.id == g.shiftId).firstOrNull;
                          final shiftName = shift != null ? ' (${shift.name})' : '';
                          groupItems.add(
                            DropdownMenuItem(value: g.id, child: Text('${g.name}$shiftName', style: TextStyle(color: textColor))),
                          );
                        }
                      }

                      if (selectedGroup != null && !seenGroups.contains(selectedGroup)) {
                        final groupMatch = provider.groups.where((g) => g.id == selectedGroup).firstOrNull;
                        final label = groupMatch?.name ?? '(${provider.translate('shift')}: $selectedGroup)';
                        groupItems.add(
                          DropdownMenuItem(
                            value: selectedGroup,
                            child: Text(label, style: TextStyle(color: textColor)),
                          ),
                        );
                      }

                      return DropdownButtonFormField<String?>(
                        isExpanded: true,
                        initialValue: selectedGroup,
                        dropdownColor: dropdownBg,
                        style: TextStyle(color: textColor),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: provider.translate('employee_group_shift'),
                          labelStyle: TextStyle(color: labelColor),
                          prefixIcon: Icon(Icons.schedule_outlined, size: 18, color: iconColor),
                        ),
                        items: groupItems,
                        onChanged: (val) {
                          setDialogState(() {
                            selectedGroup = val;
                            if (val != employee?.groupId) {
                              groupStartDateController.text = nowStr;
                              groupEndDateController.clear();
                            }
                          });
                        },
                      );
                    },
                  ),
                  if (selectedGroup != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.date_range_rounded, size: 16, color: Color(0xFF2E65FF)),
                              const SizedBox(width: 6),
                              Text(
                                provider.translate('shift_change_effective_dates'),
                                style: TextStyle(
                                  color: textColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: InkWell(
                                  onTap: () async {
                                    final initial = DateTime.tryParse(groupStartDateController.text) ?? DateTime.now();
                                    final picked = await showCompactDatePicker(
                                      context: context,
                                      initialDate: initial,
                                      firstDate: DateTime(2000),
                                      lastDate: DateTime(2100),
                                    );
                                    if (picked != null) {
                                      setDialogState(() {
                                        groupStartDateController.text = DateFormat('yyyy-MM-dd').format(picked);
                                      });
                                    }
                                  },
                                  child: IgnorePointer(
                                    child: TextField(
                                      controller: groupStartDateController,
                                      style: TextStyle(color: textColor, fontSize: 13),
                                      decoration: InputDecoration(
                                        labelText: provider.translate('start_date_required'),
                                        labelStyle: TextStyle(color: labelColor, fontSize: 12),
                                        suffixIcon: Icon(Icons.calendar_today, size: 16, color: iconColor),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: InkWell(
                                  onTap: () async {
                                    final initial = DateTime.tryParse(groupEndDateController.text) ?? DateTime.now();
                                    final picked = await showCompactDatePicker(
                                      context: context,
                                      initialDate: initial,
                                      firstDate: DateTime(2000),
                                      lastDate: DateTime(2100),
                                    );
                                    if (picked != null) {
                                      setDialogState(() {
                                        groupEndDateController.text = DateFormat('yyyy-MM-dd').format(picked);
                                      });
                                    }
                                  },
                                  child: IgnorePointer(
                                    child: TextField(
                                      controller: groupEndDateController,
                                      style: TextStyle(color: textColor, fontSize: 13),
                                      decoration: InputDecoration(
                                        labelText: provider.translate('end_date_optional'),
                                        labelStyle: TextStyle(color: labelColor, fontSize: 12),
                                        hintText: provider.translate('ongoing'),
                                        hintStyle: TextStyle(color: hintColor, fontSize: 12),
                                        suffixIcon: groupEndDateController.text.isNotEmpty
                                            ? IconButton(
                                                icon: Icon(Icons.clear, size: 16, color: iconColor),
                                                onPressed: () {
                                                  setDialogState(() => groupEndDateController.clear());
                                                },
                                              )
                                            : Icon(Icons.calendar_today, size: 16, color: iconColor),
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            provider.translate('shift_change_help_text'),
                            style: TextStyle(
                              color: subtextColor,
                              fontSize: 10.5,
                              fontStyle: FontStyle.italic,
                            ),
                          ),
                          if (tempGroupHistory.length > 1) ...[
                            const SizedBox(height: 10),
                            Divider(color: dividerColor, height: 1),
                            const SizedBox(height: 8),
                            Text(
                              provider.translate('recorded_shift_periods'),
                              style: TextStyle(color: labelColor, fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            ...tempGroupHistory.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final h = entry.value;
                              final grp = provider.groups.where((g) => g.id == h.groupId).firstOrNull;
                              final shf = provider.shifts.where((s) => s.id == grp?.shiftId).firstOrNull;
                              final gTitle = grp != null
                                  ? '${grp.name}${shf != null ? ' (${shf.name})' : ''}'
                                  : 'Unknown Group';
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 2),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '• $gTitle: ${h.startDate} to ${h.endDate.isEmpty ? provider.translate('ongoing') : h.endDate}',
                                        style: TextStyle(color: subtextColor, fontSize: 11),
                                      ),
                                    ),
                                    InkWell(
                                      onTap: () {
                                        setDialogState(() {
                                          tempGroupHistory.removeAt(idx);
                                        });
                                      },
                                      child: const Icon(Icons.close, size: 14, color: Colors.redAccent),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),

                  Builder(
                    builder: (context) {
                      final grp = selectedGroup != null
                          ? provider.groups.where((g) => g.id == selectedGroup).firstOrNull
                          : null;
                      final grpLeaveText = grp == null || grp.annualLeaveAdditionType == 'None' || grp.annualLeaveAdditionHours <= 0
                          ? '0.0h'
                          : '${grp.annualLeaveAdditionHours.toStringAsFixed(1)}h (${grp.annualLeaveAdditionType})';
                      return Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF10B981).withValues(alpha: isDark ? 0.12 : 0.07),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFF10B981).withValues(alpha: 0.3),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.beach_access_rounded, size: 18, color: Color(0xFF10B981)),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${provider.translate('annual_leave_balance_hours')}: $grpLeaveText',
                                    style: TextStyle(
                                      color: textColor,
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    provider.translate('leave_managed_by_group'),
                                    style: TextStyle(color: subtextColor, fontSize: 10.5),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),

                  // Basic Salary
                  TextField(
                    controller: salaryController,
                    style: TextStyle(color: textColor),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDialogState(() {}),
                    decoration: InputDecoration(
                      labelText: '${provider.translate('basic_salary')} (${employee?.salaryCurrency.isNotEmpty == true ? employee!.salaryCurrency : 'USD'})',
                      labelStyle: TextStyle(color: labelColor),
                      prefixIcon: const Icon(Icons.monetization_on_outlined, size: 18, color: Color(0xFF10B981)),
                    ),
                  ),
                  const SizedBox(height: 12),



                  // Face ID Biometrics Section
                  if (provider.isHRManager)
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cardBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borderColor),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                formFaceEmbedding != null ? Icons.face_retouching_natural : Icons.face_outlined,
                                size: 18,
                                color: formFaceEmbedding != null ? const Color(0xFF10B981) : iconColor,
                              ),
                              const SizedBox(width: 8),
                              Text(
                                provider.translate('face_id_biometrics'),
                                style: TextStyle(color: textColor, fontWeight: FontWeight.bold, fontSize: 13),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: formFaceEmbedding != null
                                      ? const Color(0xFF10B981).withValues(alpha: 0.15)
                                      : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  formFaceEmbedding != null ? provider.translate('enrolled_badge') : provider.translate('not_enrolled_badge'),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.bold,
                                    color: formFaceEmbedding != null ? const Color(0xFF10B981) : subtextColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            provider.translate('form_face_id_desc'),
                            style: TextStyle(color: subtextColor, fontSize: 11),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                child: OutlinedButton.icon(
                                  onPressed: () async {
                                    final res = await Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (c) => FaceAuthScreen(
                                          title: 'Scan Face: ${nameController.text.trim().isNotEmpty ? nameController.text.trim() : "User"}',
                                          checkForDuplicate: true,
                                          excludeEmployeeId: employee?.id,
                                        ),
                                      ),
                                    );
                                    if (res != null && res is List<double>) {
                                      final duplicate = provider.findDuplicateFaceEmployee(res, excludeEmployeeId: employee?.id);
                                      if (duplicate != null) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(context).showSnackBar(
                                            SnackBar(
                                              content: Row(
                                                children: [
                                                  const Icon(Icons.warning_amber_rounded, color: Colors.white),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: Text(
                                                      provider.translate('duplicate_face_detected').replaceAll('{name}', duplicate.name),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                              backgroundColor: const Color(0xFFEF4444),
                                              duration: const Duration(seconds: 4),
                                            ),
                                          );
                                        }
                                        return;
                                      }
                                      setDialogState(() {
                                        formFaceEmbedding = res;
                                      });
                                    }
                                  },
                                  icon: const Icon(Icons.camera_alt_outlined, size: 16),
                                  label: Text(provider.translate('scan_camera'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(vertical: 10),
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                  ),
                                ),
                              ),
                              if (formFaceEmbedding != null) ...[
                                const SizedBox(width: 8),
                                IconButton(
                                  icon: const Icon(Icons.delete_outline, color: Color(0xFFEF4444), size: 20),
                                  tooltip: provider.translate('remove_face_id'),
                                  onPressed: () {
                                    setDialogState(() {
                                      formFaceEmbedding = null;
                                    });
                                  },
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),

                  // Active / Suspended Switch
                  SwitchListTile(
                    title: Text(provider.translate('suspend_account'), style: TextStyle(color: textColor, fontSize: 13)),
                    subtitle: Text(provider.translate('prevent_login_clocking'), style: TextStyle(color: subtextColor, fontSize: 11)),
                    value: isDisabled,
                    activeThumbColor: Colors.redAccent,
                    onChanged: (val) {
                      setDialogState(() => isDisabled = val);
                    },
                  ),
                ]

                // ================= TAB 2: DOCUMENTS INFO =================
                else ...[
                  // National Card No
                  TextField(
                    controller: nationalCardNoController,
                    style: TextStyle(color: textColor),
                    decoration: InputDecoration(
                      labelText: provider.translate('national_card_no'),
                      labelStyle: TextStyle(color: labelColor),
                      prefixIcon: Icon(Icons.credit_card_outlined, size: 18, color: iconColor),
                    ),
                  ),
                  const SizedBox(height: 10),
                  buildAttachmentPickerBox(
                    ctx: context,
                    title: provider.translate('national_card_attach'),
                    attachmentValue: nationalCardAttachment,
                    onPick: () => pickAttachment(
                      ctx: context,
                      docTitle: provider.translate('national_card_attach'),
                      onPicked: (val) => setDialogState(() => nationalCardAttachment = val),
                    ),
                    onRemove: () => setDialogState(() => nationalCardAttachment = null),
                  ),
                  const SizedBox(height: 16),

                  // Passport No & Expire Date
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: passportNoController,
                          style: TextStyle(color: textColor),
                          decoration: InputDecoration(
                            labelText: provider.translate('passport_no'),
                            labelStyle: TextStyle(color: labelColor),
                            prefixIcon: Icon(Icons.flight_outlined, size: 18, color: iconColor),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final current = DateTime.tryParse(passportExpiryController.text) ?? DateTime.now().add(const Duration(days: 365));
                            final picked = await showCompactDatePicker(
                              context: context,
                              initialDate: current,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2050),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                passportExpiryController.text = DateFormat('yyyy-MM-dd').format(picked);
                              });
                            }
                          },
                          child: IgnorePointer(
                            child: TextField(
                              controller: passportExpiryController,
                              style: TextStyle(color: textColor),
                              decoration: InputDecoration(
                                labelText: provider.translate('passport_expire_date'),
                                labelStyle: TextStyle(color: labelColor),
                                prefixIcon: Icon(Icons.event_outlined, size: 18, color: iconColor),
                                hintText: 'YYYY-MM-DD',
                                hintStyle: TextStyle(color: hintColor),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  buildAttachmentPickerBox(
                    ctx: context,
                    title: provider.translate('passport_attach'),
                    attachmentValue: passportAttachment,
                    onPick: () => pickAttachment(
                      ctx: context,
                      docTitle: provider.translate('passport_attach'),
                      onPicked: (val) => setDialogState(() => passportAttachment = val),
                    ),
                    onRemove: () => setDialogState(() => passportAttachment = null),
                  ),
                  const SizedBox(height: 16),

                  // Residence Card No & Expire Date
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: residenceCardNoController,
                          style: TextStyle(color: textColor),
                          decoration: InputDecoration(
                            labelText: provider.translate('residence_card_no'),
                            labelStyle: TextStyle(color: labelColor),
                            prefixIcon: Icon(Icons.perm_identity_rounded, size: 18, color: iconColor),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: InkWell(
                          onTap: () async {
                            final current = DateTime.tryParse(residenceCardExpiryController.text) ?? DateTime.now().add(const Duration(days: 365));
                            final picked = await showCompactDatePicker(
                              context: context,
                              initialDate: current,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2050),
                            );
                            if (picked != null) {
                              setDialogState(() {
                                residenceCardExpiryController.text = DateFormat('yyyy-MM-dd').format(picked);
                              });
                            }
                          },
                          child: IgnorePointer(
                            child: TextField(
                              controller: residenceCardExpiryController,
                              style: TextStyle(color: textColor),
                              decoration: InputDecoration(
                                labelText: provider.translate('residence_card_expire_date'),
                                labelStyle: TextStyle(color: labelColor),
                                prefixIcon: Icon(Icons.event_outlined, size: 18, color: iconColor),
                                hintText: 'YYYY-MM-DD',
                                hintStyle: TextStyle(color: hintColor),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  buildAttachmentPickerBox(
                    ctx: context,
                    title: provider.translate('residence_card_attach'),
                    attachmentValue: residenceCardAttachment,
                    onPick: () => pickAttachment(
                      ctx: context,
                      docTitle: provider.translate('residence_card_attach'),
                      onPicked: (val) => setDialogState(() => residenceCardAttachment = val),
                    ),
                    onRemove: () => setDialogState(() => residenceCardAttachment = null),
                  ),
                ],
              ],
            ),
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(provider.translate('cancel'), style: TextStyle(color: cancelColor)),
        ),
        NeuButton(
          label: isEditing ? provider.translate('save_changes') : provider.translate('create_user'),
          variant: NeuButtonVariant.primary,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 18),
          onPressed: () async {
            final enteredId = userIdController.text.trim().isNotEmpty
                ? userIdController.text.trim()
                : (employee != null
                    ? employee.id
                    : provider.getNextEmployeeId(companyCode: targetCompany.isNotEmpty ? targetCompany : null));
            final name = nameController.text.trim();
            final email = emailController.text.trim();
            final pos = positionController.text.trim();

            if (enteredId.isEmpty || name.isEmpty || email.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(provider.translate('user_required_fields_error'))),
              );
              return;
            }

            final conflict = provider.getEmployeeConflict(
              enteredId,
              companyCode: targetCompany.isNotEmpty ? targetCompany : null,
              excludeEmpId: employee?.id,
            );
            if (conflict != null) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    provider.translate('user_id_conflict_error')
                        .replaceAll('{id}', enteredId)
                        .replaceAll('{name}', conflict.name),
                  ),
                  backgroundColor: Colors.redAccent,
                ),
              );
              return;
            }

            final salaryVal = double.tryParse(salaryController.text) ?? 0.0;

            final assignedGrp = selectedGroup != null
                ? provider.groups.where((g) => g.id == selectedGroup).firstOrNull
                : null;
            final leaveBalanceVal = (assignedGrp != null &&
                    assignedGrp.annualLeaveAdditionType != 'None' &&
                    assignedGrp.annualLeaveAdditionHours > 0)
                ? assignedGrp.annualLeaveAdditionHours
                : 0.0;

            List<GroupHistoryEntry> gHistory = List<GroupHistoryEntry>.from(tempGroupHistory);
            String? finalGroupId = selectedGroup;
            String finalGroupStartDate = groupStartDateController.text.trim().isNotEmpty
                ? groupStartDateController.text.trim()
                : nowStr;
            String finalGroupEndDate = groupEndDateController.text.trim();

            if (selectedGroup == null) {
              finalGroupId = null;
              finalGroupStartDate = '';
              gHistory = [];
            } else if (isEditing) {
              if (selectedGroup != employee.groupId) {
                // The shift is changing!
                final newStartStr = finalGroupStartDate;
                final newEndStr = finalGroupEndDate;

                try {
                  final newStart = DateTime.parse(newStartStr);
                  final prevDay = newStart.subtract(const Duration(days: 1));
                  final prevDayStr =
                      "${prevDay.year.toString().padLeft(4, '0')}-${prevDay.month.toString().padLeft(2, '0')}-${prevDay.day.toString().padLeft(2, '0')}";

                  // Close previous ongoing period up to (newStart - 1 day)
                  String? previousOngoingGroup = employee.groupId;
                  if (gHistory.isEmpty && employee.groupId != null && employee.groupId!.isNotEmpty) {
                    gHistory.add(
                      GroupHistoryEntry(
                        groupId: employee.groupId!,
                        startDate: employee.startDate.isNotEmpty ? employee.startDate : '2020-01-01',
                        endDate: prevDayStr,
                      ),
                    );
                  } else {
                    for (int i = 0; i < gHistory.length; i++) {
                      if (gHistory[i].endDate.isEmpty) {
                        previousOngoingGroup = gHistory[i].groupId;
                        gHistory[i] = GroupHistoryEntry(
                          groupId: gHistory[i].groupId,
                          startDate: gHistory[i].startDate,
                          endDate: prevDayStr,
                        );
                      }
                    }
                  }

                  // If new period has an end date, resume previous ongoing group afterwards
                  if (newEndStr.isNotEmpty && previousOngoingGroup != null && previousOngoingGroup.isNotEmpty) {
                    final endDt = DateTime.parse(newEndStr);
                    final nextDay = endDt.add(const Duration(days: 1));
                    final nextDayStr =
                        "${nextDay.year.toString().padLeft(4, '0')}-${nextDay.month.toString().padLeft(2, '0')}-${nextDay.day.toString().padLeft(2, '0')}";
                    gHistory.add(
                      GroupHistoryEntry(
                        groupId: previousOngoingGroup,
                        startDate: nextDayStr,
                        endDate: '',
                      ),
                    );
                  }
                } catch (_) {}

                // Add the new shift period
                gHistory.add(
                  GroupHistoryEntry(
                    groupId: selectedGroup!,
                    startDate: newStartStr,
                    endDate: newEndStr,
                  ),
                );
              } else {
                // Same group, ensure current period is recorded with updated dates
                if (gHistory.isEmpty) {
                  gHistory.add(
                    GroupHistoryEntry(
                      groupId: selectedGroup!,
                      startDate: finalGroupStartDate,
                      endDate: finalGroupEndDate,
                    ),
                  );
                } else {
                  bool found = false;
                  for (int i = 0; i < gHistory.length; i++) {
                    if (gHistory[i].groupId == selectedGroup && gHistory[i].endDate.isEmpty) {
                      gHistory[i] = GroupHistoryEntry(
                        groupId: selectedGroup!,
                        startDate: finalGroupStartDate,
                        endDate: finalGroupEndDate,
                      );
                      found = true;
                      break;
                    }
                  }
                  if (!found) {
                    gHistory.add(
                      GroupHistoryEntry(
                        groupId: selectedGroup!,
                        startDate: finalGroupStartDate,
                        endDate: finalGroupEndDate,
                      ),
                    );
                  }
                }
              }

              gHistory.sort((a, b) => b.startDate.compareTo(a.startDate));

              final todayStr = DateFormat('yyyy-MM-dd').format(DateTime.now());
              for (var h in gHistory) {
                if (h.startDate.compareTo(todayStr) <= 0 &&
                    (h.endDate.isEmpty || h.endDate.compareTo(todayStr) >= 0)) {
                  finalGroupId = h.groupId;
                  finalGroupStartDate = h.startDate;
                  break;
                }
              }
            } else {
              gHistory = [
                GroupHistoryEntry(
                  groupId: selectedGroup!,
                  startDate: finalGroupStartDate,
                  endDate: finalGroupEndDate,
                ),
              ];
            }

            CompanyEmployee newOrUpdatedEmp;
            if (isEditing) {
              List<SalaryHistoryEntry> sHistory = List.from(employee.salaryHistory);
              if (sHistory.isEmpty && (salaryVal > 0 || employee.workingHours > 0)) {
                sHistory.add(
                  SalaryHistoryEntry(
                    basicSalary: salaryVal > 0 ? salaryVal : employee.basicSalary,
                    workingHours: employee.workingHours > 0 ? employee.workingHours : 160.0,
                    currency: employee.salaryCurrency.isNotEmpty ? employee.salaryCurrency : 'USD',
                    startDate: employee.startDate.isNotEmpty ? employee.startDate : nowStr,
                    endDate: null,
                    foodAllowance: employee.foodAllowance,
                    transportationAllowance: employee.transportationAllowance,
                    otherAllowance: employee.otherAllowance,
                    hasInsurance: employee.hasInsurance,
                    insuranceSalary: employee.insuranceSalary,
                  ),
                );
              } else if (sHistory.isNotEmpty) {
                final lastIdx = sHistory.length - 1;
                sHistory[lastIdx] = sHistory[lastIdx].copyWith(
                  basicSalary: salaryVal > 0 ? salaryVal : sHistory[lastIdx].basicSalary,
                );
              }
              newOrUpdatedEmp = employee.copyWith(
                id: enteredId,
                name: name,
                email: email,
                position: pos.isNotEmpty ? pos : 'Team Member',
                role: selectedRole,
                password: passwordController.text.trim().isNotEmpty ? passwordController.text.trim() : employee.password,
                startDate: startDateController.text.trim().isNotEmpty ? startDateController.text.trim() : employee.startDate,
                endDate: endDateController.text.trim().isNotEmpty ? endDateController.text.trim() : null,
                overrideEndDate: true,
                structureId: selectedStructure,
                overrideStructureId: true,
                groupId: finalGroupId,
                overrideGroupId: true,
                groupStartDate: finalGroupStartDate,
                groupHistory: gHistory,
                phoneNumber: phoneController.text.trim(),
                disabled: isDisabled,
                annualLeaveBalance: leaveBalanceVal,
                basicSalary: salaryVal,
                workingHours: employee.workingHours > 0 ? employee.workingHours : 160.0,
                salaryHistory: sHistory,
                hasInsurance: employee.hasInsurance,
                insuranceSalary: employee.insuranceSalary,
                faceEmbedding: formFaceEmbedding,
                overrideFaceEmbedding: true,
                // General Info
                dateOfBirth: dobController.text.trim(),
                gender: selectedGender,
                maritalStatus: selectedMaritalStatus,
                emergencyContact: emergencyContactController.text.trim(),
                emergencyPhone: emergencyPhoneController.text.trim(),
                bloodGroup: selectedBloodGroup,
                nationality: nationalityController.text.trim(),
                address: addressController.text.trim(),
                // Documents Info
                nationalCardNo: nationalCardNoController.text.trim(),
                passportNo: passportNoController.text.trim(),
                passportExpiryDate: passportExpiryController.text.trim(),
                residenceCardNo: residenceCardNoController.text.trim(),
                residenceCardExpiryDate: residenceCardExpiryController.text.trim(),
                nationalCardAttachment: nationalCardAttachment,
                overrideNationalCardAttachment: true,
                passportAttachment: passportAttachment,
                overridePassportAttachment: true,
                residenceCardAttachment: residenceCardAttachment,
                overrideResidenceCardAttachment: true,
              );
              if (newOrUpdatedEmp.companyCode.isEmpty && targetCompany.isNotEmpty) {
                newOrUpdatedEmp = newOrUpdatedEmp.copyWith(companyCode: targetCompany);
              }
              await provider.updateEmployee(newOrUpdatedEmp, oldId: employee.id);
            } else {
              List<SalaryHistoryEntry> initialHistory = [];
              if (salaryVal > 0) {
                initialHistory.add(
                  SalaryHistoryEntry(
                    basicSalary: salaryVal,
                    workingHours: 160.0,
                    currency: 'USD',
                    startDate: startDateController.text.trim().isNotEmpty ? startDateController.text.trim() : nowStr,
                    endDate: null,
                    hasInsurance: false,
                    insuranceSalary: 0.0,
                  ),
                );
              }
              newOrUpdatedEmp = CompanyEmployee(
                id: enteredId,
                companyCode: targetCompany,
                name: name,
                email: email,
                position: pos.isNotEmpty ? pos : 'Team Member',
                role: selectedRole,
                password: passwordController.text.trim().isNotEmpty ? passwordController.text.trim() : null,
                structureId: selectedStructure,
                groupId: finalGroupId,
                groupStartDate: finalGroupStartDate,
                groupHistory: gHistory,
                phoneNumber: phoneController.text.trim(),
                disabled: isDisabled,
                startDate: startDateController.text.trim().isNotEmpty ? startDateController.text.trim() : nowStr,
                endDate: endDateController.text.trim().isNotEmpty ? endDateController.text.trim() : null,
                basicSalary: salaryVal,
                workingHours: 160.0,
                salaryHistory: initialHistory,
                hasInsurance: false,
                insuranceSalary: 0.0,
                annualLeaveBalance: leaveBalanceVal,
                faceEmbedding: formFaceEmbedding,
                // General Info
                dateOfBirth: dobController.text.trim(),
                gender: selectedGender,
                maritalStatus: selectedMaritalStatus,
                emergencyContact: emergencyContactController.text.trim(),
                emergencyPhone: emergencyPhoneController.text.trim(),
                bloodGroup: selectedBloodGroup,
                nationality: nationalityController.text.trim(),
                address: addressController.text.trim(),
                // Documents Info
                nationalCardNo: nationalCardNoController.text.trim(),
                passportNo: passportNoController.text.trim(),
                passportExpiryDate: passportExpiryController.text.trim(),
                residenceCardNo: residenceCardNoController.text.trim(),
                residenceCardExpiryDate: residenceCardExpiryController.text.trim(),
                nationalCardAttachment: nationalCardAttachment,
                passportAttachment: passportAttachment,
                residenceCardAttachment: residenceCardAttachment,
              );
              final success = await provider.addEmployee(newOrUpdatedEmp);
              if (!success) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        provider.translate('user_id_conflict_error')
                            .replaceAll('{id}', enteredId)
                            .replaceAll('{name}', ''),
                      ),
                      backgroundColor: Colors.redAccent,
                    ),
                  );
                }
                return;
              }
            }

            if (context.mounted) {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(isEditing ? provider.translate('user_updated_success') : provider.translate('user_created_success_msg')),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
        ),
      ],
    );
  }

  static void _showLicenseLimitDialog(BuildContext context, AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white70 : const Color(0xFF64748B);
    final license = provider.currentLicense;
    final planName = license?.planName ?? 'Standard';
    final maxUsers = provider.maxActiveUsers;
    final currentActive = provider.activeEmployeesCount;

    showGlassDialog(
      context: context,
      title: provider.translate('user_limit_reached_title'),
      subtitle: '$currentActive / $maxUsers ${provider.translate('active_licenses_quota')}',
      icon: Icons.workspace_premium_rounded,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                const Icon(Icons.info_outline_rounded, color: Color(0xFFF59E0B), size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        provider.translate('user_limit_reached_desc')
                            .replaceAll('{max}', '$maxUsers')
                            .replaceAll('{current}', '$currentActive'),
                        style: TextStyle(
                          color: textColor,
                          fontSize: 13,
                          height: 1.4,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${provider.translate('plan_label')}: $planName',
                        style: const TextStyle(
                          color: Color(0xFFD97706),
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'To add more workforce accounts, please contact your account manager or upgrade to a higher tier plan.',
            style: TextStyle(color: subtextColor, fontSize: 12, height: 1.35),
          ),
        ],
      ),
      actions: [
        NeuButton(
          label: provider.translate('cancel'),
          variant: NeuButtonVariant.navy,
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }


  void _showDeleteConfirm(BuildContext context, CompanyEmployee employee, AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final cancelColor = isDark ? Colors.white70 : const Color(0xFF64748B);

    showGlassDialog(
      context: context,
      title: provider.translate('delete_user'),
      subtitle: provider.translate('delete_confirm_title'),
      icon: Icons.delete_forever_rounded,
      content: Text(
        provider.translate(
          'delete_employee_confirm',
          params: {
            'name': employee.name,
            'email': employee.email,
          },
        ),
        style: TextStyle(color: textColor, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(provider.translate('cancel'), style: TextStyle(color: cancelColor)),
        ),
        NeuButton(
          onPressed: () async {
            Navigator.pop(context);
            await provider.deleteEmployee(employee.id, companyCode: employee.companyCode);
            if (widget.onDelete != null) {
              widget.onDelete!(employee.id);
            }
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('${employee.name} - ${provider.translate('completed')}'),
                  backgroundColor: Colors.red,
                ),
              );
            }
          },
          variant: NeuButtonVariant.danger,
          label: provider.translate('delete'),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 16),
        ),
      ],
    );
  }

  void _showFaceIdManageDialog(
    BuildContext context,
    CompanyEmployee employee,
    AttendanceProvider provider,
  ) {
    if (!provider.isHRManager) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.translate('only_hr_manage_face')),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subtextColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    final cardBg = isDark ? Colors.white.withValues(alpha: 0.04) : Colors.black.withValues(alpha: 0.03);
    final borderColor = isDark ? Colors.white12 : Colors.black12;

    showGlassDialog(
      context: context,
      title: '${provider.translate('face_id')} - ${employee.name}',
      subtitle: provider.translate('face_id_desc'),
      icon: Icons.face_retouching_natural,
      content: StatefulBuilder(
        builder: (ctx, setDialogState) {
          final currentEmp = provider.employees.firstWhere(
            (e) => e.id == employee.id,
            orElse: () => employee,
          );
          final hasFace = currentEmp.faceEmbedding != null && currentEmp.faceEmbedding!.isNotEmpty;

          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: borderColor),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: hasFace
                            ? const Color(0xFF10B981).withValues(alpha: 0.15)
                            : (isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05)),
                        border: Border.all(
                          color: hasFace ? const Color(0xFF10B981) : borderColor,
                          width: 1.5,
                        ),
                      ),
                      child: Icon(
                        hasFace ? Icons.face_retouching_natural : Icons.face_outlined,
                        color: hasFace ? const Color(0xFF10B981) : subtextColor,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            currentEmp.name,
                            style: TextStyle(
                              color: textColor,
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'ID: ${currentEmp.id} • ${currentEmp.position}',
                            style: TextStyle(color: subtextColor, fontSize: 11),
                          ),
                          const SizedBox(height: 5),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: hasFace
                                  ? const Color(0xFF10B981).withValues(alpha: 0.15)
                                  : const Color(0xFFF59E0B).withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              hasFace ? provider.translate('face_id_enrolled') : provider.translate('face_id_not_enrolled'),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: hasFace ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text(
                provider.translate('face_id_desc'),
                style: TextStyle(color: subtextColor, fontSize: 12),
              ),
              const SizedBox(height: 16),

              // Button 1: Live Camera Scan
              ElevatedButton.icon(
                onPressed: () async {
                  final scaffoldMessenger = ScaffoldMessenger.of(context);
                  final result = await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (c) => FaceAuthScreen(
                        title: '${provider.translate('face_verification')}: ${currentEmp.name}',
                        checkForDuplicate: true,
                        excludeEmployeeId: currentEmp.id,
                      ),
                    ),
                  );

                  if (result != null && result is List<double> && context.mounted) {
                    final duplicate = provider.findDuplicateFaceEmployee(result, excludeEmployeeId: currentEmp.id);
                    if (duplicate != null) {
                      scaffoldMessenger.showSnackBar(
                        SnackBar(
                          content: Row(
                            children: [
                              const Icon(Icons.warning_amber_rounded, color: Colors.white),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  provider.translate('duplicate_face_detected').replaceAll('{name}', duplicate.name),
                                ),
                              ),
                            ],
                          ),
                          backgroundColor: const Color(0xFFEF4444),
                          duration: const Duration(seconds: 4),
                        ),
                      );
                      return;
                    }
                    await provider.updateEmployeeFaceEmbedding(currentEmp.id, result);
                    setDialogState(() {});
                    scaffoldMessenger.showSnackBar(
                      SnackBar(
                        content: Row(
                          children: [
                            const Icon(Icons.check_circle_rounded, color: Colors.white),
                            const SizedBox(width: 8),
                            Expanded(child: Text(provider.translate('face_id_enrolled_success'))),
                          ],
                        ),
                        backgroundColor: const Color(0xFF10B981),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.camera_alt_rounded, size: 18),
                label: Text(hasFace ? provider.translate('rescan_face_id') : provider.translate('setup_face_id')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00E5CE),
                  foregroundColor: const Color(0xFF0A2342),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  textStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),
              ),

              if (hasFace) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final scaffoldMessenger = ScaffoldMessenger.of(context);
                    await provider.updateEmployeeFaceEmbedding(currentEmp.id, null);
                    setDialogState(() {});
                    scaffoldMessenger.showSnackBar(
                      SnackBar(
                        content: Text(provider.translate('face_id_removed_success')),
                        backgroundColor: Colors.blueGrey,
                      ),
                    );
                  },
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFEF4444)),
                  label: Text(provider.translate('remove_face_id'), style: const TextStyle(color: Color(0xFFEF4444))),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFEF4444)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ],
            ],
          );
        },
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(provider.translate('close'), style: TextStyle(color: isDark ? Colors.white70 : const Color(0xFF64748B))),
        ),
      ],
    );
  }

}

class _EmployeeTableRow extends StatefulWidget {
  final bool isDark;
  final Color baseColor;
  final Color hoverColor;
  final VoidCallback onTap;
  final Widget child;

  const _EmployeeTableRow({
    super.key,
    required this.isDark,
    required this.baseColor,
    required this.hoverColor,
    required this.onTap,
    required this.child,
  });

  @override
  State<_EmployeeTableRow> createState() => _EmployeeTableRowState();
}

class _EmployeeTableRowState extends State<_EmployeeTableRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          color: _hovered ? widget.hoverColor : widget.baseColor,
          child: widget.child,
        ),
      ),
    );
  }
}
