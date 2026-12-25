import 'dart:math' as math;
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/employee_info_report_columns.dart';
import '../../models/hr_models.dart';
import '../../providers/attendance_provider.dart';
import '../../services/export_service.dart';
import '../avatar_image_helper.dart';
import 'hr_employees_tab.dart';

enum _ExportActionKind { none, print, pdf, excel }

class HrEmployeeInfoReportTab extends StatefulWidget {
  final String searchQuery;

  const HrEmployeeInfoReportTab({
    super.key,
    this.searchQuery = '',
  });

  @override
  State<HrEmployeeInfoReportTab> createState() =>
      _HrEmployeeInfoReportTabState();
}

class _HrEmployeeInfoReportTabState extends State<HrEmployeeInfoReportTab> {
  final TextEditingController _searchController = TextEditingController();

  String _selectedStructureId = 'all';
  String _selectedGroupId = 'all';
  String _selectedShiftId = 'all';
  String _selectedRole = 'all';
  String _selectedStatus = 'all'; // all, active, disabled
  String _selectedGender = 'all'; // all, male, female
  String _selectedBloodGroup = 'all';
  String _selectedInsurance = 'all'; // all, insured, uninsured
  String _selectedDocsStatus = 'all'; // all, complete, partial, missing
  String _selectedFaceStatus = 'all'; // all, enrolled, missing

  String _sortKey = 'name';
  bool _sortAscending = true;
  bool _isExporting = false;

  late Set<String> _selectedFieldKeys;

  @override
  void initState() {
    super.initState();
    _selectedFieldKeys = EmployeeInfoReportSchema.defaultSelectedKeys();
    if (widget.searchQuery.isNotEmpty) {
      _searchController.text = widget.searchQuery;
    }
  }

  @override
  void didUpdateWidget(covariant HrEmployeeInfoReportTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != oldWidget.searchQuery &&
        widget.searchQuery != _searchController.text) {
      _searchController.text = widget.searchQuery;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool get _hasActiveFilters =>
      _searchController.text.trim().isNotEmpty ||
      _selectedStructureId != 'all' ||
      _selectedGroupId != 'all' ||
      _selectedShiftId != 'all' ||
      _selectedRole != 'all' ||
      _selectedStatus != 'all' ||
      _selectedGender != 'all' ||
      _selectedBloodGroup != 'all' ||
      _selectedInsurance != 'all' ||
      _selectedDocsStatus != 'all' ||
      _selectedFaceStatus != 'all';

  void _resetFilters() {
    setState(() {
      _searchController.clear();
      _selectedStructureId = 'all';
      _selectedGroupId = 'all';
      _selectedShiftId = 'all';
      _selectedRole = 'all';
      _selectedStatus = 'all';
      _selectedGender = 'all';
      _selectedBloodGroup = 'all';
      _selectedInsurance = 'all';
      _selectedDocsStatus = 'all';
      _selectedFaceStatus = 'all';
    });
  }

  List<_ResolvedEmpRow> _buildFilteredRows(AttendanceProvider provider) {
    final now = DateTime.now();
    final structMap = <String, OrgStructure>{
      for (final s in provider.structures) s.id: s,
    };
    final groupMap = <String, EmployeeGroup>{
      for (final g in provider.groups) g.id: g,
    };
    final query = _searchController.text.trim().toLowerCase();

    final rows = <_ResolvedEmpRow>[];
    for (final emp in provider.employees) {
      if (AttendanceProvider.isSystemAdminAccount(emp)) continue;

      final structName = emp.structureId != null
          ? (structMap[emp.structureId!]?.name ?? '')
          : '';
      final activeGroupId = provider.getGroupIdForDate(emp, now) ?? emp.groupId;
      final group = activeGroupId != null ? groupMap[activeGroupId] : null;
      final shift = provider.getShiftForDate(emp, now);
      final salaryCfg = provider.getActiveSalaryConfig(emp, now);
      final docsCount = EmployeeInfoReportSchema.countAttachedDocs(emp);
      final hasFace = emp.faceEmbedding != null && emp.faceEmbedding!.isNotEmpty;

      // Apply Filters
      if (_selectedStructureId != 'all' && emp.structureId != _selectedStructureId) {
        continue;
      }
      if (_selectedGroupId != 'all' && activeGroupId != _selectedGroupId) {
        continue;
      }
      if (_selectedShiftId != 'all' && shift.id != _selectedShiftId) {
        continue;
      }
      if (_selectedRole != 'all' && emp.role.toLowerCase() != _selectedRole) {
        continue;
      }
      if (_selectedStatus == 'active' && emp.disabled) continue;
      if (_selectedStatus == 'disabled' && !emp.disabled) continue;

      final gLower = (emp.gender ?? '').trim().toLowerCase();
      if (_selectedGender == 'male' && gLower != 'male' && gLower != 'm') continue;
      if (_selectedGender == 'female' && gLower != 'female' && gLower != 'f') continue;

      if (_selectedBloodGroup != 'all' &&
          (emp.bloodGroup ?? '').trim().toUpperCase() != _selectedBloodGroup) {
        continue;
      }
      if (_selectedInsurance == 'insured' && !salaryCfg.hasInsurance) continue;
      if (_selectedInsurance == 'uninsured' && salaryCfg.hasInsurance) continue;

      if (_selectedDocsStatus == 'complete' && docsCount < 3) continue;
      if (_selectedDocsStatus == 'partial' && (docsCount == 0 || docsCount == 3)) continue;
      if (_selectedDocsStatus == 'missing' && docsCount > 0) continue;

      if (_selectedFaceStatus == 'enrolled' && !hasFace) continue;
      if (_selectedFaceStatus == 'missing' && hasFace) continue;

      if (query.isNotEmpty) {
        final haystack = [
          emp.id,
          emp.name,
          emp.email,
          emp.phoneNumber,
          emp.position,
          structName,
          group?.name ?? '',
          shift.name,
          emp.nationalCardNo ?? '',
          emp.passportNo ?? '',
          emp.residenceCardNo ?? '',
        ].join(' ').toLowerCase();
        if (!haystack.contains(query)) continue;
      }

      final values = <String, String>{};
      for (final f in EmployeeInfoReportSchema.fields) {
        values[f.key] = EmployeeInfoReportSchema.extractValue(
          fieldKey: f.key,
          emp: emp,
          structureName: structName,
          groupName: group?.name ?? '',
          shiftName: shift.name,
          salaryConfig: salaryCfg,
          effectiveAnnualHours: provider.getEffectiveAnnualLeaveBalance(emp),
          t: (k, [fb = '']) => fb.isEmpty ? provider.translate(k) : (provider.translate(k) == k ? fb : provider.translate(k)),
        );
      }

      rows.add(
        _ResolvedEmpRow(
          employee: emp,
          structureName: structName,
          groupName: group?.name ?? '',
          shiftName: shift.name,
          salaryConfig: salaryCfg,
          docsCount: docsCount,
          hasFace: hasFace,
          values: values,
        ),
      );
    }

    rows.sort((a, b) {
      int cmp;
      switch (_sortKey) {
        case 'id':
          final na = int.tryParse(a.employee.id);
          final nb = int.tryParse(b.employee.id);
          if (na != null && nb != null) {
            cmp = na.compareTo(nb);
          } else {
            cmp = a.employee.id.compareTo(b.employee.id);
          }
          break;
        case 'basic_salary':
          cmp = a.salaryConfig.basicSalary.compareTo(b.salaryConfig.basicSalary);
          break;
        case 'docs_attached':
          cmp = a.docsCount.compareTo(b.docsCount);
          break;
        case 'hire_date':
          cmp = a.employee.startDate.compareTo(b.employee.startDate);
          break;
        case 'name':
          cmp = a.employee.name.toLowerCase().compareTo(b.employee.name.toLowerCase());
          break;
        default:
          cmp = (a.values[_sortKey] ?? '').compareTo(b.values[_sortKey] ?? '');
      }
      return _sortAscending ? cmp : -cmp;
    });

    return rows;
  }

  String _buildFilterSummary(AttendanceProvider provider) {
    final parts = <String>[];
    if (_selectedStructureId != 'all') {
      final s = provider.structures.where((e) => e.id == _selectedStructureId).firstOrNull;
      if (s != null) parts.add('${provider.translate('branch_structure_col')}: ${s.name}');
    }
    if (_selectedGroupId != 'all') {
      final g = provider.groups.where((e) => e.id == _selectedGroupId).firstOrNull;
      if (g != null) parts.add('${provider.translate('group_col')}: ${g.name}');
    }
    if (_selectedShiftId != 'all') {
      final sh = provider.shifts.where((e) => e.id == _selectedShiftId).firstOrNull;
      if (sh != null) parts.add('${provider.translate('shift_col')}: ${sh.name}');
    }
    if (_selectedRole != 'all') {
      parts.add('${provider.translate('role_col')}: ${EmployeeInfoReportSchema.localizeRole(_selectedRole, (k, [fb = '']) => provider.translate(k))}');
    }
    if (_selectedStatus != 'all') {
      parts.add(_selectedStatus == 'active'
          ? provider.translate('active_status')
          : provider.translate('disabled_status'));
    }
    if (_selectedInsurance != 'all') {
      parts.add(_selectedInsurance == 'insured'
          ? provider.translate('insured_only')
          : provider.translate('uninsured_only'));
    }
    if (_selectedDocsStatus != 'all') {
      parts.add(_selectedDocsStatus == 'complete'
          ? provider.translate('docs_complete_filter')
          : _selectedDocsStatus == 'partial'
              ? provider.translate('docs_partial_filter')
              : provider.translate('docs_missing_filter'));
    }
    if (_searchController.text.trim().isNotEmpty) {
      parts.add('${provider.translate('search')}: "${_searchController.text.trim()}"');
    }
    return parts.join('  •  ');
  }

  Future<void> _openSectionAndExportDialog({
    required AttendanceProvider provider,
    required List<_ResolvedEmpRow> rows,
    _ExportActionKind action = _ExportActionKind.none,
  }) async {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tempSelected = Set<String>.from(_selectedFieldKeys);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (dCtx, setModalState) {
            final primary = const Color(0xFF2563EB);
            final actionLabel = action == _ExportActionKind.print
                ? provider.translate('print_btn')
                : action == _ExportActionKind.pdf
                    ? provider.translate('pdf_export_btn')
                    : action == _ExportActionKind.excel
                        ? provider.translate('excel_export_btn')
                        : provider.translate('save');
            final actionIcon = action == _ExportActionKind.print
                ? Icons.print_rounded
                : action == _ExportActionKind.pdf
                    ? Icons.picture_as_pdf_rounded
                    : action == _ExportActionKind.excel
                        ? Icons.table_chart_rounded
                        : Icons.check_rounded;
            final actionColor = action == _ExportActionKind.print
                ? const Color(0xFF4F46E5)
                : action == _ExportActionKind.pdf
                    ? const Color(0xFFEF4444)
                    : action == _ExportActionKind.excel
                        ? const Color(0xFF10B981)
                        : primary;

            return Dialog(
              backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
              child: Container(
                width: 680,
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.of(context).size.width * 0.94,
                  maxHeight: MediaQuery.of(context).size.height * 0.86,
                ),
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Title Header
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(9),
                          decoration: BoxDecoration(
                            color: actionColor.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            action == _ExportActionKind.none
                                ? Icons.view_column_rounded
                                : actionIcon,
                            color: actionColor,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                provider.translate('export_customize_title'),
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                provider
                                    .translate('fields_selected_count')
                                    .replaceAll('{count}', '${tempSelected.length}'),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(dCtx, false),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Bulk Action Chips
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ActionChip(
                          avatar: const Icon(Icons.done_all_rounded, size: 16),
                          label: Text(provider.translate('select_all'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          onPressed: () {
                            setModalState(() {
                              tempSelected.addAll(EmployeeInfoReportSchema.fields.map((f) => f.key));
                            });
                          },
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.restart_alt_rounded, size: 16),
                          label: Text(provider.translate('reset_default'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          onPressed: () {
                            setModalState(() {
                              tempSelected
                                ..clear()
                                ..addAll(EmployeeInfoReportSchema.defaultSelectedKeys());
                            });
                          },
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.clear_all_rounded, size: 16),
                          label: Text(provider.translate('clear_all'), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          onPressed: () {
                            setModalState(() {
                              tempSelected
                                ..clear()
                                ..add('name');
                            });
                          },
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Sections & Field Checkboxes
                    Expanded(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            for (final section in EmployeeInfoReportSchema.sections) ...[
                              () {
                                final secFields = EmployeeInfoReportSchema.fields
                                    .where((f) => f.sectionKey == section.key)
                                    .toList();
                                final selectedInSec = secFields
                                    .where((f) => tempSelected.contains(f.key))
                                    .length;
                                final bool? secCheckState = selectedInSec == 0
                                    ? false
                                    : (selectedInSec == secFields.length ? true : null);

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 12),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.04)
                                        : const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white12
                                          : const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      CheckboxListTile(
                                        tristate: true,
                                        value: secCheckState,
                                        dense: true,
                                        controlAffinity: ListTileControlAffinity.leading,
                                        title: Row(
                                          children: [
                                            Text(
                                              provider.translate(section.labelKey),
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13.5,
                                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: primary.withValues(alpha: 0.14),
                                                borderRadius: BorderRadius.circular(10),
                                              ),
                                              child: Text(
                                                '$selectedInSec / ${secFields.length}',
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: primary,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        onChanged: (_) {
                                          setModalState(() {
                                            if (selectedInSec == secFields.length) {
                                              for (final f in secFields) {
                                                if (f.key != 'name') {
                                                  tempSelected.remove(f.key);
                                                }
                                              }
                                            } else {
                                              for (final f in secFields) {
                                                tempSelected.add(f.key);
                                              }
                                            }
                                          });
                                        },
                                      ),
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                                        child: Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: secFields.map((f) {
                                            final isChecked = tempSelected.contains(f.key);
                                            final isRequired = f.key == 'name';
                                            return FilterChip(
                                              selected: isChecked,
                                              label: Text(
                                                provider.translate(f.labelKey),
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: isChecked ? FontWeight.bold : FontWeight.w500,
                                                ),
                                              ),
                                              selectedColor: primary.withValues(alpha: 0.18),
                                              checkmarkColor: primary,
                                              onSelected: isRequired
                                                  ? null
                                                  : (val) {
                                                      setModalState(() {
                                                        if (val) {
                                                          tempSelected.add(f.key);
                                                        } else {
                                                          tempSelected.remove(f.key);
                                                        }
                                                      });
                                                    },
                                            );
                                          }).toList(),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }(),
                            ],
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Confirm Action Footer
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => Navigator.pop(dCtx, false),
                          child: Text(provider.translate('cancel')),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: actionColor,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          icon: Icon(actionIcon, size: 18),
                          label: Text(actionLabel, style: const TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: tempSelected.isEmpty ? null : () => Navigator.pop(dCtx, true),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );

    if (confirmed != true || !mounted) return;
    setState(() {
      _selectedFieldKeys = tempSelected;
    });

    if (action == _ExportActionKind.none) return;
    await _runExport(action: action, rows: rows, provider: provider);
  }

  Future<void> _runExport({
    required _ExportActionKind action,
    required List<_ResolvedEmpRow> rows,
    required AttendanceProvider provider,
  }) async {
    final selectedFields = EmployeeInfoReportSchema.fields
        .where((f) => _selectedFieldKeys.contains(f.key))
        .toList();
    final exportRows = rows.map((r) => r.values).toList();
    final filterSummary = _buildFilterSummary(provider);

    final activeCount = rows.where((r) => !r.employee.disabled).length;
    final insuredCount = rows.where((r) => r.salaryConfig.hasInsurance).length;
    final completeDocsCount = rows.where((r) => r.docsCount == 3).length;
    final faceEnrolledCount = rows.where((r) => r.hasFace).length;

    setState(() => _isExporting = true);
    try {
      switch (action) {
        case _ExportActionKind.print:
          await ExportService.printEmployeeInfoReport(
            rows: exportRows,
            selectedFields: selectedFields,
            profile: provider.companyProfile,
            languageCode: provider.currentLanguage,
            filterSummary: filterSummary,
            totalEmployees: rows.length,
            activeCount: activeCount,
            insuredCount: insuredCount,
            completeDocsCount: completeDocsCount,
            faceEnrolledCount: faceEnrolledCount,
          );
          break;
        case _ExportActionKind.pdf:
          await ExportService.exportEmployeeInfoToPdf(
            rows: exportRows,
            selectedFields: selectedFields,
            profile: provider.companyProfile,
            languageCode: provider.currentLanguage,
            filterSummary: filterSummary,
            totalEmployees: rows.length,
            activeCount: activeCount,
            insuredCount: insuredCount,
            completeDocsCount: completeDocsCount,
            faceEnrolledCount: faceEnrolledCount,
          );
          break;
        case _ExportActionKind.excel:
          await ExportService.exportEmployeeInfoToExcel(
            rows: exportRows,
            selectedFields: selectedFields,
            profile: provider.companyProfile,
            languageCode: provider.currentLanguage,
            filterSummary: filterSummary,
          );
          break;
        case _ExportActionKind.none:
          break;
      }

      if (mounted && action != _ExportActionKind.print) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.translate('emp_info_export_success')),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${provider.translate('export_failed')}$e'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  void _showEmployeeDocumentsDialog(
    BuildContext context,
    _ResolvedEmpRow row,
    AttendanceProvider provider,
  ) {
    final emp = row.employee;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBorder = isDark ? Colors.white12 : const Color(0xFFE2E8F0);
    final labelColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    final valColor = isDark ? Colors.white : const Color(0xFF0F172A);

    Widget docMetaTile(String label, String? val) {
      final display = (val != null && val.trim().isNotEmpty) ? val.trim() : '-';
      return Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? Colors.white.withValues(alpha: 0.04) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: cardBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: TextStyle(fontSize: 10.5, color: labelColor, fontWeight: FontWeight.w600)),
              const SizedBox(height: 3),
              Text(
                display,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: display == '-' ? labelColor : valColor,
                ),
              ),
            ],
          ),
        ),
      );
    }

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        child: Container(
          width: 600,
          constraints: BoxConstraints(
            maxWidth: MediaQuery.of(context).size.width * 0.94,
          ),
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Employee Header
                Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.16),
                      backgroundImage: getAvatarProvider(emp.avatarUrl),
                      child: getAvatarProvider(emp.avatarUrl) == null
                          ? Text(
                              emp.name.isNotEmpty ? emp.name[0].toUpperCase() : '?',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                            )
                          : null,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            emp.name,
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: valColor,
                            ),
                          ),
                          Text(
                            '${emp.id} • ${emp.position}${row.structureName.isNotEmpty ? " (${row.structureName})" : ""}',
                            style: TextStyle(fontSize: 12, color: labelColor),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: (row.docsCount == 3
                                ? const Color(0xFF10B981)
                                : row.docsCount > 0
                                    ? const Color(0xFFF59E0B)
                                    : const Color(0xFFEF4444))
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${row.docsCount} / 3',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: row.docsCount == 3
                              ? const Color(0xFF10B981)
                              : row.docsCount > 0
                                  ? const Color(0xFFD97706)
                                  : const Color(0xFFEF4444),
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Document Numbers & Expiry Dates
                Row(
                  children: [
                    docMetaTile(provider.translate('national_card_no_col'), emp.nationalCardNo),
                    const SizedBox(width: 8),
                    docMetaTile(provider.translate('passport_no_col'), emp.passportNo),
                    const SizedBox(width: 8),
                    docMetaTile(provider.translate('passport_exp_col'), emp.passportExpiryDate),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    docMetaTile(provider.translate('residence_card_no_col'), emp.residenceCardNo),
                    const SizedBox(width: 8),
                    docMetaTile(provider.translate('residence_exp_col'), emp.residenceCardExpiryDate),
                  ],
                ),
                const SizedBox(height: 16),

                Text(
                  provider.translate('docs_attached_col'),
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: labelColor,
                  ),
                ),
                const SizedBox(height: 8),
                if (row.docsCount == 0)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      provider.translate('no_docs_uploaded'),
                      style: TextStyle(fontSize: 12, color: labelColor),
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: HrEmployeesTab.buildDocAttachmentCard(
                        context,
                        provider.translate('national_card_no_col'),
                        emp.nationalCardAttachment,
                        isDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: HrEmployeesTab.buildDocAttachmentCard(
                        context,
                        provider.translate('passport_no_col'),
                        emp.passportAttachment,
                        isDark,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: HrEmployeesTab.buildDocAttachmentCard(
                        context,
                        provider.translate('residence_card_no_col'),
                        emp.residenceCardAttachment,
                        isDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(provider.translate('close')),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openFullScreenTable(BuildContext context, AttendanceProvider provider) {
    Navigator.of(context).push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          body: SafeArea(
            child: _buildReportContent(
              provider: provider,
              isFullScreen: true,
              onToggleFullScreen: () => Navigator.of(context).pop(),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    return _buildReportContent(
      provider: provider,
      isFullScreen: false,
      onToggleFullScreen: () => _openFullScreenTable(context, provider),
    );
  }

  Widget _buildReportContent({
    required AttendanceProvider provider,
    required bool isFullScreen,
    required VoidCallback onToggleFullScreen,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final rows = _buildFilteredRows(provider);
    final selectedFields = EmployeeInfoReportSchema.fields
        .where((f) => _selectedFieldKeys.contains(f.key) && f.key != 'name')
        .toList();

    final cardBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);
    final labelColor = isDark ? Colors.white70 : const Color(0xFF475569);

    final activeCount = rows.where((r) => !r.employee.disabled).length;
    final insuredCount = rows.where((r) => r.salaryConfig.hasInsurance).length;
    final completeDocsCount = rows.where((r) => r.docsCount == 3).length;
    final missingDocsCount = rows.where((r) => r.docsCount == 0).length;
    final faceCount = rows.where((r) => r.hasFace).length;

    Widget buildCompactDropdown({
      required String value,
      required List<DropdownMenuItem<String>> items,
      required ValueChanged<String?> onChanged,
      IconData? icon,
    }) {
      return Container(
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: borderColor),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: items.any((i) => i.value == value) ? value : 'all',
            isDense: true,
            dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            style: (Theme.of(context).textTheme.bodyMedium ?? const TextStyle())
                .copyWith(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white : const Color(0xFF0F172A),
            ),
            icon: Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: labelColor),
            items: items,
            onChanged: onChanged,
          ),
        ),
      );
    }

    Widget buildKpiChip(String label, String val, Color color, IconData icon) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: isDark ? 0.16 : 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: color),
            const SizedBox(width: 6),
            Text(
              '$label: ',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: labelColor),
            ),
            Text(
              val,
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color),
            ),
          ],
        ),
      );
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(
        isFullScreen ? 14 : 20,
        isFullScreen ? 10 : 8,
        isFullScreen ? 14 : 20,
        isFullScreen ? 14 : 16,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Toolbar (Search + Section Picker + Print / Excel / PDF / Fullscreen)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cardBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    // Search Input
                    SizedBox(
                      width: 280,
                      height: 40,
                      child: TextField(
                        controller: _searchController,
                        onChanged: (_) => setState(() {}),
                        style: const TextStyle(fontSize: 13.5),
                        decoration: InputDecoration(
                          isDense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          hintText: provider.translate('search_employees'),
                          hintStyle: const TextStyle(fontSize: 13),
                          prefixIcon: const Icon(Icons.search_rounded, size: 18),
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded, size: 17),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() {});
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(color: borderColor),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(9),
                            borderSide: BorderSide(color: borderColor),
                          ),
                        ),
                      ),
                    ),

                    // Action Buttons
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8),
                            side: BorderSide(color: const Color(0xFF2563EB).withValues(alpha: 0.45)),
                            backgroundColor: const Color(0xFF2563EB).withValues(alpha: 0.08),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                          ),
                          icon: const Icon(Icons.view_column_rounded, size: 18),
                          label: Text(
                            '${provider.translate('select_report_sections')} (${_selectedFieldKeys.length}/${EmployeeInfoReportSchema.fields.length})',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                          ),
                          onPressed: () => _openSectionAndExportDialog(
                            provider: provider,
                            rows: rows,
                            action: _ExportActionKind.none,
                          ),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF4F46E5),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.print_rounded, size: 17),
                          label: Text(
                            provider.translate('print_btn'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          onPressed: _isExporting
                              ? null
                              : () => _openSectionAndExportDialog(
                                    provider: provider,
                                    rows: rows,
                                    action: _ExportActionKind.print,
                                  ),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.table_chart_rounded, size: 17),
                          label: Text(
                            provider.translate('excel_export_btn'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          onPressed: _isExporting
                              ? null
                              : () => _openSectionAndExportDialog(
                                    provider: provider,
                                    rows: rows,
                                    action: _ExportActionKind.excel,
                                  ),
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFEF4444),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                          label: Text(
                            provider.translate('pdf_export_btn'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          onPressed: _isExporting
                              ? null
                              : () => _openSectionAndExportDialog(
                                    provider: provider,
                                    rows: rows,
                                    action: _ExportActionKind.pdf,
                                  ),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: isFullScreen
                                ? const Color(0xFFEF4444)
                                : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                            side: BorderSide(
                              color: isFullScreen
                                  ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                                  : const Color(0xFF0284C7).withValues(alpha: 0.45),
                            ),
                            backgroundColor: isFullScreen
                                ? const Color(0xFFEF4444).withValues(alpha: 0.1)
                                : const Color(0xFF0284C7).withValues(alpha: 0.08),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                          ),
                          icon: Icon(
                            isFullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                            size: 19,
                          ),
                          label: Text(
                            provider.translate(isFullScreen ? 'exit_fullscreen' : 'fullscreen_table'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                          ),
                          onPressed: onToggleFullScreen,
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 2. Multi-Criteria Filters Strip
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    buildCompactDropdown(
                      value: _selectedStructureId,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(provider.translate('all_branches_offices'))),
                        for (final s in provider.structures)
                          DropdownMenuItem(value: s.id, child: Text(s.name)),
                      ],
                      onChanged: (v) => setState(() => _selectedStructureId = v ?? 'all'),
                    ),
                    buildCompactDropdown(
                      value: _selectedGroupId,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(provider.translate('all_groups'))),
                        for (final g in provider.groups)
                          DropdownMenuItem(value: g.id, child: Text(g.name)),
                      ],
                      onChanged: (v) => setState(() => _selectedGroupId = v ?? 'all'),
                    ),
                    buildCompactDropdown(
                      value: _selectedShiftId,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text('${provider.translate('all')} (${provider.translate('shift_col')})')),
                        for (final sh in provider.shifts)
                          DropdownMenuItem(value: sh.id, child: Text(sh.name)),
                      ],
                      onChanged: (v) => setState(() => _selectedShiftId = v ?? 'all'),
                    ),
                    buildCompactDropdown(
                      value: _selectedRole,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(provider.translate('all_roles'))),
                        DropdownMenuItem(value: 'employee', child: Text(provider.translate('employee'))),
                        DropdownMenuItem(value: 'supervisor', child: Text(provider.translate('supervisor'))),
                        DropdownMenuItem(value: 'hr', child: Text(provider.translate('hr_admin'))),
                        DropdownMenuItem(value: 'admin', child: Text(provider.translate('admin'))),
                      ],
                      onChanged: (v) => setState(() => _selectedRole = v ?? 'all'),
                    ),
                    buildCompactDropdown(
                      value: _selectedStatus,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(provider.translate('all_statuses'))),
                        DropdownMenuItem(value: 'active', child: Text(provider.translate('active_status'))),
                        DropdownMenuItem(value: 'disabled', child: Text(provider.translate('disabled_status'))),
                      ],
                      onChanged: (v) => setState(() => _selectedStatus = v ?? 'all'),
                    ),
                    buildCompactDropdown(
                      value: _selectedGender,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(provider.translate('all_genders_filter'))),
                        DropdownMenuItem(value: 'male', child: Text(provider.translate('male'))),
                        DropdownMenuItem(value: 'female', child: Text(provider.translate('female'))),
                      ],
                      onChanged: (v) => setState(() => _selectedGender = v ?? 'all'),
                    ),
                    buildCompactDropdown(
                      value: _selectedBloodGroup,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(provider.translate('all_blood_groups'))),
                        for (final bg in const ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'])
                          DropdownMenuItem(value: bg, child: Text(bg)),
                      ],
                      onChanged: (v) => setState(() => _selectedBloodGroup = v ?? 'all'),
                    ),
                    buildCompactDropdown(
                      value: _selectedInsurance,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(provider.translate('all_insurance_filter'))),
                        DropdownMenuItem(value: 'insured', child: Text(provider.translate('insured_only'))),
                        DropdownMenuItem(value: 'uninsured', child: Text(provider.translate('uninsured_only'))),
                      ],
                      onChanged: (v) => setState(() => _selectedInsurance = v ?? 'all'),
                    ),
                    buildCompactDropdown(
                      value: _selectedDocsStatus,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(provider.translate('all_docs_filter'))),
                        DropdownMenuItem(value: 'complete', child: Text(provider.translate('docs_complete_filter'))),
                        DropdownMenuItem(value: 'partial', child: Text(provider.translate('docs_partial_filter'))),
                        DropdownMenuItem(value: 'missing', child: Text(provider.translate('docs_missing_filter'))),
                      ],
                      onChanged: (v) => setState(() => _selectedDocsStatus = v ?? 'all'),
                    ),
                    buildCompactDropdown(
                      value: _selectedFaceStatus,
                      items: [
                        DropdownMenuItem(value: 'all', child: Text(provider.translate('all_face_filter'))),
                        DropdownMenuItem(value: 'enrolled', child: Text(provider.translate('face_enrolled_filter'))),
                        DropdownMenuItem(value: 'missing', child: Text(provider.translate('face_missing_filter'))),
                      ],
                      onChanged: (v) => setState(() => _selectedFaceStatus = v ?? 'all'),
                    ),
                    if (_hasActiveFilters)
                      TextButton.icon(
                        onPressed: _resetFilters,
                        icon: const Icon(Icons.filter_alt_off_rounded, size: 16, color: Color(0xFFEF4444)),
                        label: Text(
                          provider.translate('clear_all'),
                          style: const TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                // 3. KPI Summary Strip
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    buildKpiChip(provider.translate('total_staff'), '${rows.length}', const Color(0xFF0284C7), Icons.groups_rounded),
                    buildKpiChip(provider.translate('active_status'), '$activeCount', const Color(0xFF10B981), Icons.check_circle_outline_rounded),
                    buildKpiChip(provider.translate('insured_only'), '$insuredCount', const Color(0xFF6366F1), Icons.shield_outlined),
                    buildKpiChip(provider.translate('docs_complete_filter'), '$completeDocsCount', const Color(0xFF0D9488), Icons.folder_copy_outlined),
                    buildKpiChip(provider.translate('docs_missing_filter'), '$missingDocsCount', const Color(0xFFEF4444), Icons.warning_amber_rounded),
                    buildKpiChip(provider.translate('face_enrolled_filter'), '$faceCount', const Color(0xFF3B82F6), Icons.face_retouching_natural),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 4. Data Table
          Expanded(
            child: rows.isEmpty
                ? Container(
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.person_search_rounded, size: 46, color: labelColor.withValues(alpha: 0.45)),
                          const SizedBox(height: 10),
                          Text(
                            provider.translate('no_records_periodic'),
                            style: TextStyle(fontSize: 14, color: labelColor, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    ),
                  )
                : _EmployeeInfoDataTable(
                    rows: rows,
                    fields: selectedFields,
                    provider: provider,
                    isDark: isDark,
                    sortKey: _sortKey,
                    sortAscending: _sortAscending,
                    onSort: (key) {
                      setState(() {
                        if (_sortKey == key) {
                          _sortAscending = !_sortAscending;
                        } else {
                          _sortKey = key;
                          _sortAscending = true;
                        }
                      });
                    },
                    onViewDocuments: (row) => _showEmployeeDocumentsDialog(context, row, provider),
                  ),
          ),
        ],
      ),
    );
  }
}

class _ResolvedEmpRow {
  final CompanyEmployee employee;
  final String structureName;
  final String groupName;
  final String shiftName;
  final SalaryHistoryEntry salaryConfig;
  final int docsCount;
  final bool hasFace;
  final Map<String, String> values;

  const _ResolvedEmpRow({
    required this.employee,
    required this.structureName,
    required this.groupName,
    required this.shiftName,
    required this.salaryConfig,
    required this.docsCount,
    required this.hasFace,
    required this.values,
  });
}

class _EmployeeInfoDataTable extends StatefulWidget {
  final List<_ResolvedEmpRow> rows;
  final List<EmployeeInfoFieldDef> fields;
  final AttendanceProvider provider;
  final bool isDark;
  final String sortKey;
  final bool sortAscending;
  final ValueChanged<String> onSort;
  final ValueChanged<_ResolvedEmpRow> onViewDocuments;

  const _EmployeeInfoDataTable({
    required this.rows,
    required this.fields,
    required this.provider,
    required this.isDark,
    required this.sortKey,
    required this.sortAscending,
    required this.onSort,
    required this.onViewDocuments,
  });

  @override
  State<_EmployeeInfoDataTable> createState() => _EmployeeInfoDataTableState();
}

class _EmployeeInfoDataTableState extends State<_EmployeeInfoDataTable> {
  final ScrollController _vertCtrl = ScrollController();
  final ScrollController _headerHorizCtrl = ScrollController();
  final ScrollController _bodyHorizCtrl = ScrollController();
  bool _isSyncingHoriz = false;
  int? _hoveredRow;

  static const double _headerHeight = 50.0;
  static const double _rowHeight = 56.0;
  static const double _docsColWidth = 132.0;

  @override
  void initState() {
    super.initState();
    _bodyHorizCtrl.addListener(() => _syncHoriz(_bodyHorizCtrl, _headerHorizCtrl));
    _headerHorizCtrl.addListener(() => _syncHoriz(_headerHorizCtrl, _bodyHorizCtrl));
  }

  void _syncHoriz(ScrollController src, ScrollController dst) {
    if (_isSyncingHoriz || !src.hasClients || !dst.hasClients) return;
    _isSyncingHoriz = true;
    final clamped = src.offset.clamp(0.0, dst.position.maxScrollExtent);
    if ((dst.offset - clamped).abs() > 0.5) {
      dst.jumpTo(clamped);
    }
    _isSyncingHoriz = false;
  }

  void _scrollHorizontallyBy(double delta) {
    if (!_bodyHorizCtrl.hasClients) return;
    final target = (_bodyHorizCtrl.offset + delta)
        .clamp(0.0, _bodyHorizCtrl.position.maxScrollExtent);
    _bodyHorizCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _vertCtrl.dispose();
    _headerHorizCtrl.dispose();
    _bodyHorizCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final p = widget.provider;
    final rows = widget.rows;
    final fields = widget.fields;

    final cardBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final headerBg = isDark ? const Color(0xFF0F172A) : const Color(0xFF1E293B);
    final frozenBg = isDark ? const Color(0xFF162236) : const Color(0xFFFAFBFD);
    final gridLine = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);
    final hoverBg = isDark ? const Color(0xFF1D4ED8).withValues(alpha: 0.16) : const Color(0xFFEFF6FF);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: gridLine, width: 1.2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
            },
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final frozenWidth = constraints.maxWidth < 700 ? 190.0 : 250.0;
              final availableMetricWidth = math.max(0.0, constraints.maxWidth - frozenWidth);
              final rawTotalMetricWidth = _docsColWidth +
                  fields.fold<double>(0.0, (s, f) => s + f.tableWidth);
              final needsHorizScroll = rawTotalMetricWidth > availableMetricWidth + 1;
              final scale = needsHorizScroll ? 1.0 : (availableMetricWidth / rawTotalMetricWidth);
              final docsWidth = _docsColWidth * scale;
              final effectiveWidths = fields.map((f) => f.tableWidth * scale).toList();
              final totalMetricWidth = docsWidth + effectiveWidths.fold<double>(0.0, (s, w) => s + w);

              return Column(
                children: [
                  // 1. Sticky Header Row
                  Container(
                    height: _headerHeight,
                    decoration: BoxDecoration(
                      color: headerBg,
                      border: Border(bottom: BorderSide(color: gridLine, width: 1.2)),
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: () => widget.onSort('name'),
                          child: Container(
                            width: frozenWidth,
                            height: _headerHeight,
                            padding: const EdgeInsetsDirectional.only(start: 12, end: 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Text(
                                        '#  ${p.translate('employee_col')}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: widget.sortKey == 'name'
                                              ? const Color(0xFF34D399)
                                              : Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        widget.sortKey == 'name'
                                            ? (widget.sortAscending
                                                ? Icons.arrow_upward_rounded
                                                : Icons.arrow_downward_rounded)
                                            : Icons.unfold_more_rounded,
                                        size: 14,
                                        color: widget.sortKey == 'name'
                                            ? const Color(0xFF34D399)
                                            : Colors.white38,
                                      ),
                                    ],
                                  ),
                                ),
                                if (needsHorizScroll) ...[
                                  InkWell(
                                    onTap: () => _scrollHorizontallyBy(
                                      Directionality.of(context) == TextDirection.rtl ? 280 : -280,
                                    ),
                                    borderRadius: BorderRadius.circular(5),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: const Icon(Icons.chevron_left_rounded, size: 16, color: Colors.white),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: () => _scrollHorizontallyBy(
                                      Directionality.of(context) == TextDirection.rtl ? -280 : 280,
                                    ),
                                    borderRadius: BorderRadius.circular(5),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: const Icon(Icons.chevron_right_rounded, size: 16, color: Colors.white),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _headerHorizCtrl,
                            scrollDirection: Axis.horizontal,
                            physics: const ClampingScrollPhysics(),
                            child: SizedBox(
                              width: totalMetricWidth,
                              height: _headerHeight,
                              child: Row(
                                children: [
                                  // Documents Header Cell
                                  InkWell(
                                    onTap: () => widget.onSort('docs_attached'),
                                    child: Container(
                                      width: docsWidth,
                                      height: _headerHeight,
                                      alignment: Alignment.center,
                                      padding: const EdgeInsets.symmetric(horizontal: 6),
                                      child: Row(
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              p.translate('view_documents_btn'),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.bold,
                                                color: widget.sortKey == 'docs_attached'
                                                    ? const Color(0xFF34D399)
                                                    : Colors.white,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  for (int ci = 0; ci < fields.length; ci++)
                                    InkWell(
                                      onTap: () => widget.onSort(fields[ci].key),
                                      child: Container(
                                        width: effectiveWidths[ci],
                                        height: _headerHeight,
                                        alignment: Alignment.center,
                                        padding: const EdgeInsets.symmetric(horizontal: 6),
                                        child: Row(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Flexible(
                                              child: Text(
                                                p.translate(fields[ci].labelKey),
                                                maxLines: 2,
                                                textAlign: TextAlign.center,
                                                overflow: TextOverflow.ellipsis,
                                                style: TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: widget.sortKey == fields[ci].key
                                                      ? const Color(0xFF34D399)
                                                      : Colors.white,
                                                ),
                                              ),
                                            ),
                                            if (widget.sortKey == fields[ci].key) ...[
                                              const SizedBox(width: 3),
                                              Icon(
                                                widget.sortAscending
                                                    ? Icons.arrow_upward_rounded
                                                    : Icons.arrow_downward_rounded,
                                                size: 13,
                                                color: const Color(0xFF34D399),
                                              ),
                                            ],
                                          ],
                                        ),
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

                  // 2. Scrollable Table Body
                  Expanded(
                    child: Scrollbar(
                      controller: _vertCtrl,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _vertCtrl,
                        scrollDirection: Axis.vertical,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Frozen Employee Column
                            SizedBox(
                              width: frozenWidth,
                              child: Column(
                                children: [
                                  for (int ri = 0; ri < rows.length; ri++)
                                    _buildFrozenEmployeeCell(
                                      row: rows[ri],
                                      index: ri,
                                      width: frozenWidth,
                                      bg: _hoveredRow == ri
                                          ? hoverBg
                                          : (ri.isEven ? frozenBg : cardBg),
                                      gridLine: gridLine,
                                    ),
                                ],
                              ),
                            ),
                            // Scrollable Metric Columns
                            Expanded(
                              child: Scrollbar(
                                controller: _bodyHorizCtrl,
                                thumbVisibility: needsHorizScroll,
                                child: SingleChildScrollView(
                                  controller: _bodyHorizCtrl,
                                  scrollDirection: Axis.horizontal,
                                  physics: const ClampingScrollPhysics(),
                                  child: SizedBox(
                                    width: totalMetricWidth,
                                    child: Column(
                                      children: [
                                        for (int ri = 0; ri < rows.length; ri++)
                                          _buildMetricRow(
                                            row: rows[ri],
                                            index: ri,
                                            docsWidth: docsWidth,
                                            widths: effectiveWidths,
                                            bg: _hoveredRow == ri
                                                ? hoverBg
                                                : (ri.isEven
                                                    ? cardBg
                                                    : (isDark
                                                        ? Colors.white.withValues(alpha: 0.025)
                                                        : const Color(0xFFF8FAFC))),
                                            gridLine: gridLine,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFrozenEmployeeCell({
    required _ResolvedEmpRow row,
    required int index,
    required double width,
    required Color bg,
    required Color gridLine,
  }) {
    final emp = row.employee;
    final isDark = widget.isDark;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredRow = index),
      onExit: (_) {
        if (_hoveredRow == index) setState(() => _hoveredRow = null);
      },
      child: GestureDetector(
        onTap: () => widget.onViewDocuments(row),
        child: Container(
          width: width,
          height: _rowHeight,
          padding: const EdgeInsetsDirectional.only(start: 10, end: 8),
          decoration: BoxDecoration(
            color: bg,
            border: Border(bottom: BorderSide(color: gridLine)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                child: Text(
                  '${index + 1}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              CircleAvatar(
                radius: 15,
                backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.16),
                backgroundImage: getAvatarProvider(emp.avatarUrl),
                child: getAvatarProvider(emp.avatarUrl) == null
                    ? Text(
                        emp.name.isNotEmpty ? emp.name[0].toUpperCase() : '?',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF10B981),
                        ),
                      )
                    : null,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      emp.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 13.5,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    Text(
                      '${emp.id}${emp.position.isNotEmpty ? " • ${emp.position}" : ""}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? Colors.white54 : const Color(0xFF64748B),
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

  Widget _buildMetricRow({
    required _ResolvedEmpRow row,
    required int index,
    required double docsWidth,
    required List<double> widths,
    required Color bg,
    required Color gridLine,
  }) {
    final isDark = widget.isDark;
    final fields = widget.fields;
    final docsColor = row.docsCount == 3
        ? const Color(0xFF10B981)
        : (row.docsCount > 0 ? const Color(0xFFF59E0B) : const Color(0xFFEF4444));

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredRow = index),
      onExit: (_) {
        if (_hoveredRow == index) setState(() => _hoveredRow = null);
      },
      child: Container(
        height: _rowHeight,
        decoration: BoxDecoration(
          color: bg,
          border: Border(bottom: BorderSide(color: gridLine)),
        ),
        child: Row(
          children: [
            // Dedicated Documents Viewer Button
            Container(
              width: docsWidth,
              height: _rowHeight,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Tooltip(
                message: widget.provider.translate('view_docs_tooltip'),
                child: InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () => widget.onViewDocuments(row),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: docsColor.withValues(alpha: isDark ? 0.18 : 0.11),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: docsColor.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.folder_open_rounded, size: 15, color: docsColor),
                        const SizedBox(width: 5),
                        Text(
                          '${row.docsCount}/3',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: docsColor,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // Selected Employee Info Columns
            for (int ci = 0; ci < fields.length; ci++)
              () {
                final f = fields[ci];
                final val = row.values[f.key] ?? '-';
                final isStatus = f.key == 'status';
                final isDisabled = row.employee.disabled;
                final Color textColor = isStatus
                    ? (isDisabled ? const Color(0xFFEF4444) : const Color(0xFF10B981))
                    : (val == '-'
                        ? (isDark ? Colors.white30 : const Color(0xFF94A3B8))
                        : (isDark ? Colors.white : const Color(0xFF0F172A)));

                return Container(
                  width: widths[ci],
                  height: _rowHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  alignment: Alignment.center,
                  child: Text(
                    val,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    textDirection: f.isNumeric || f.key == 'email' ? TextDirection.ltr : null,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: (f.key == 'basic_salary' || isStatus)
                          ? FontWeight.bold
                          : FontWeight.w500,
                      color: textColor,
                    ),
                  ),
                );
              }(),
          ],
        ),
      ),
    );
  }
}
