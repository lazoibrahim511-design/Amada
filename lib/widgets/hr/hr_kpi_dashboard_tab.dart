import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/hr_models.dart';
import '../../models/kpi_models.dart';
import '../../providers/attendance_provider.dart';
import '../../screens/supervisor_evaluation_screen.dart';
import '../../services/export_service.dart';
import '../../utils/app_snackbar.dart';

/// Full HR KPI & Performance Dashboard — intentionally mounted ONLY on Web & Windows
/// so the mobile app stays lightweight (mobile supervisors use SupervisorEvaluationScreen).
/// Visual design matches HrEmployeeInfoReportTab & HrPeriodicReportTab.
class HrKpiDashboardTab extends StatefulWidget {
  final String searchQuery;

  const HrKpiDashboardTab({
    super.key,
    this.searchQuery = '',
  });

  @override
  State<HrKpiDashboardTab> createState() => _HrKpiDashboardTabState();
}

class _HrKpiDashboardTabState extends State<HrKpiDashboardTab> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  int _activeSubTab = 0; // 0: Scorecards, 1: Departments, 2: Alerts, 3: Settings
  String _selectedDeptId = 'all';
  String _selectedGrade = 'all';
  String _selectedEvalStatus = 'all'; // 'all' | 'evaluated' | 'pending'
  String _sortBy = 'finalScore';
  bool _sortAsc = false;
  final TextEditingController _searchCtrl = TextEditingController();
  bool _isExporting = false;

  // Memoized scorecards & derived aggregates so search, filters, sorting, hover, tabs & sliders are 0ms
  List<EmployeeKpiScorecard> _cachedScorecards = const [];
  List<DepartmentKpiSummary> _cachedDepts = const [];
  List<KpiAlert> _cachedAlerts = const [];
  double _cachedAvgFinal = 0.0;
  double _cachedAvgAtt = 0.0;
  int _cachedEvalCount = 0;
  int _cachedNeedsAttention = 0;
  String _cacheKey = '';

  // Settings tab draft state
  KpiConfig? _draftConfig;
  String? _draftConfigCompany;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _ensureCache(
    AttendanceProvider provider,
    KpiConfig config,
  ) {
    final key = [
      provider.currentCompanyCode,
      KpiConfig.periodKeyFor(_selectedMonth, config.evaluationCycle),
      config.evaluationCycle,
      config.updatedAt.millisecondsSinceEpoch,
      provider.employees.length,
      provider.allCompanyRecords.length,
      provider.allCompanyRequests.length,
      provider.kpiEvaluations.length,
      provider.records.length,
    ].join('|');
    if (key != _cacheKey) {
      _cacheKey = key;
      _cachedScorecards = provider.computeKpiScorecards(_selectedMonth);
      _cachedDepts =
          KpiCalculator.summarizeByDepartment(_cachedScorecards, config);
      _cachedAlerts = _cachedScorecards
          .expand((s) => s.alerts)
          .where((a) => a.severity != 'info')
          .toList()
        ..sort(
          (a, b) => a.severity == b.severity
              ? 0
              : (a.severity == 'critical' ? -1 : 1),
        );
      if (_cachedScorecards.isEmpty) {
        _cachedAvgFinal = 0.0;
        _cachedAvgAtt = 0.0;
        _cachedEvalCount = 0;
        _cachedNeedsAttention = 0;
      } else {
        _cachedAvgFinal = _cachedScorecards.fold(0.0, (a, b) => a + b.finalScore) /
            _cachedScorecards.length;
        _cachedAvgAtt = _cachedScorecards.fold(0.0, (a, b) => a + b.attendanceRate) /
            _cachedScorecards.length;
        _cachedEvalCount = _cachedScorecards.where((s) => s.hasEvaluation).length;
        _cachedNeedsAttention = _cachedScorecards
            .where((s) => s.finalScore < config.alertLowScoreThreshold)
            .length;
      }
    }
  }

  void _shiftMonth(int delta) {
    final cycle = Provider.of<AttendanceProvider>(context, listen: false)
        .kpiConfig
        .evaluationCycle;
    setState(() {
      _selectedMonth = KpiConfig.shiftAnchor(_selectedMonth, cycle, delta);
    });
  }

  Color _gradeColor(String grade) {
    switch (grade) {
      case 'A+':
        return const Color(0xFF10B981);
      case 'A':
        return const Color(0xFF2563EB);
      case 'B':
        return const Color(0xFF6366F1);
      case 'C':
        return const Color(0xFFF59E0B);
      default:
        return const Color(0xFFEF4444);
    }
  }

  List<EmployeeKpiScorecard> _filterAndSort(List<EmployeeKpiScorecard> all) {
    final q = (_searchCtrl.text.trim().isNotEmpty
            ? _searchCtrl.text
            : widget.searchQuery)
        .trim()
        .toLowerCase();

    final filtered = all.where((sc) {
      if (_selectedDeptId != 'all' &&
          (sc.employee.structureId ?? '') != _selectedDeptId) {
        return false;
      }
      if (_selectedGrade != 'all' && sc.grade != _selectedGrade) {
        return false;
      }
      if (_selectedEvalStatus == 'evaluated' && !sc.hasEvaluation) {
        return false;
      }
      if (_selectedEvalStatus == 'pending' && sc.hasEvaluation) {
        return false;
      }
      if (q.isNotEmpty) {
        return sc.employee.name.toLowerCase().contains(q) ||
            sc.employee.position.toLowerCase().contains(q) ||
            sc.structureName.toLowerCase().contains(q) ||
            sc.employee.id.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      int cmp;
      switch (_sortBy) {
        case 'name':
          cmp = a.employee.name.compareTo(b.employee.name);
          break;
        case 'dept':
          cmp = a.structureName.compareTo(b.structureName);
          break;
        case 'attendance':
          cmp = a.attendanceScore.compareTo(b.attendanceScore);
          break;
        case 'hours':
          cmp = a.hoursScore.compareTo(b.hoursScore);
          break;
        case 'discipline':
          cmp = a.disciplineScore.compareTo(b.disciplineScore);
          break;
        case 'compliance':
          cmp = a.complianceScore.compareTo(b.complianceScore);
          break;
        case 'supervisor':
          cmp = (a.supervisorScore ?? -1).compareTo(b.supervisorScore ?? -1);
          break;
        case 'finalScore':
        default:
          cmp = a.finalScore.compareTo(b.finalScore);
      }
      return _sortAsc ? cmp : -cmp;
    });
    return filtered;
  }

  void _toggleSort(String key) {
    setState(() {
      if (_sortBy == key) {
        _sortAsc = !_sortAsc;
      } else {
        _sortBy = key;
        _sortAsc = key == 'name' || key == 'dept';
      }
    });
  }

  Future<void> _showBonusDialog(
    BuildContext context,
    AttendanceProvider provider,
    EmployeeKpiScorecard sc,
  ) async {
    final ym = KpiConfig.periodKeyFor(
      _selectedMonth,
      provider.kpiConfig.evaluationCycle,
    );
    final payrollYm =
        '${_selectedMonth.year}-${_selectedMonth.month.toString().padLeft(2, '0')}';
    if (provider.isMonthClosedStr(payrollYm)) {
      AppSnackBar.warning(
        ScaffoldMessenger.of(context),
        provider.translate('kpi_month_closed'),
      );
      return;
    }
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final amountCtrl = TextEditingController(
      text: sc.suggestedBonusAmount > 0
          ? sc.suggestedBonusAmount.round().toString()
          : '',
    );
    final reasonCtrl = TextEditingController(
      text:
          'KPI Bonus (${KpiConfig.periodLabelFor(_selectedMonth, provider.kpiConfig.evaluationCycle)}) - Grade ${sc.grade} (${sc.finalScore.toStringAsFixed(1)}%)',
    );
    final cur = sc.suggestedBonusCurrency.isNotEmpty
        ? sc.suggestedBonusCurrency
        : sc.employee.salaryCurrency;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF10B981).withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.card_giftcard_rounded,
                color: Color(0xFF10B981),
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                provider.translate('kpi_bonus_dialog_title'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${sc.employee.name} • ${sc.grade} (${sc.finalScore.toStringAsFixed(1)}%)',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: '${provider.translate('amount')} ($cur)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: provider.translate('reason'),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(provider.translate('cancel')),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.check_rounded, size: 17),
            label: Text(provider.translate('kpi_suggest_bonus')),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
          ),
        ],
      ),
    );

    final amount = double.tryParse(amountCtrl.text.trim()) ?? 0.0;
    final reason = reasonCtrl.text.trim();
    amountCtrl.dispose();
    reasonCtrl.dispose();

    if (confirmed == true && amount > 0 && context.mounted) {
      await provider.addPayrollAdjustment(
        PayrollAdjustment(
          id: 'kpi_${ym}_${sc.employee.id}_${DateTime.now().millisecondsSinceEpoch}',
          employeeId: sc.employee.id,
          type: 'addition',
          category: 'KPI Bonus',
          amount: amount,
          currency: cur,
          date: '$payrollYm-01',
          month: payrollYm,
          reason: reason,
          createdBy: provider.userName,
        ),
      );
      if (context.mounted) {
        AppSnackBar.success(
          ScaffoldMessenger.of(context),
          provider.translate('kpi_bonus_added'),
        );
      }
    }
  }

  Widget _buildCompactDropdown({
    required bool isDark,
    required Color borderColor,
    required Color labelColor,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.05)
            : const Color(0xFFF8FAFC),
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
          icon: Icon(
            Icons.keyboard_arrow_down_rounded,
            size: 17,
            color: labelColor,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
  }

  Widget _buildKpiChip(
    String label,
    String val,
    Color color,
    IconData icon,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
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
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: isDark ? Colors.white70 : const Color(0xFF475569),
            ),
          ),
          Text(
            val,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Exact colors matching HrEmployeeInfoReportTab & HrPeriodicReportTab
    final cardBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final headerBg =
        isDark ? const Color(0xFF0F172A) : const Color(0xFF1E293B);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final labelColor = isDark ? Colors.white70 : const Color(0xFF475569);
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    final hoverBg = isDark
        ? const Color(0xFF1D4ED8).withValues(alpha: 0.16)
        : const Color(0xFFEFF6FF);

    final config = provider.kpiConfig;
    if (_draftConfig == null ||
        _draftConfigCompany != provider.currentCompanyCode) {
      _draftConfig = config;
      _draftConfigCompany = provider.currentCompanyCode;
    }

    _ensureCache(provider, config);
    final allScorecards = _cachedScorecards;
    final scorecards = _filterAndSort(allScorecards);
    final deptSummaries = _cachedDepts;
    final allAlerts = _cachedAlerts;
    final avgFinal = _cachedAvgFinal;
    final avgAtt = _cachedAvgAtt;
    final evaluatedCount = _cachedEvalCount;
    final needsAttention = _cachedNeedsAttention;
    final topEmp = allScorecards.isNotEmpty ? allScorecards.first : null;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Unified Executive Toolbar Card (matching Employee Info & Periodic Reports)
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
                    // Left: Period Switcher + Search
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _shiftMonth(-1),
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: Icon(Icons.chevron_left_rounded, size: 22),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 13,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.06)
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(9),
                                border: Border.all(color: borderColor),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.calendar_today_rounded,
                                    size: 15,
                                    color: Color(0xFF10B981),
                                  ),
                                  const SizedBox(width: 7),
                                  Text(
                                    KpiConfig.periodLabelFor(
                                      _selectedMonth,
                                      config.evaluationCycle,
                                    ),
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13,
                                      color: textColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(8),
                              onTap: () => _shiftMonth(1),
                              child: const Padding(
                                padding: EdgeInsets.all(6),
                                child: Icon(Icons.chevron_right_rounded, size: 22),
                              ),
                            ),
                          ],
                        ),
                        SizedBox(
                          width: 240,
                          height: 40,
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() {}),
                            style: TextStyle(fontSize: 13.5, color: textColor),
                            decoration: InputDecoration(
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              hintText: provider.translate('search_employees'),
                              hintStyle: const TextStyle(fontSize: 13),
                              prefixIcon: const Icon(Icons.search_rounded, size: 18),
                              suffixIcon: _searchCtrl.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear_rounded, size: 17),
                                      onPressed: () {
                                        _searchCtrl.clear();
                                        setState(() {});
                                      },
                                    )
                                  : null,
                              filled: true,
                              fillColor: isDark
                                  ? Colors.white.withValues(alpha: 0.05)
                                  : const Color(0xFFF8FAFC),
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
                      ],
                    ),

                    // Right: Exact HR Export Action Buttons (Green Excel + Red PDF)
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF10B981),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.table_chart_rounded, size: 17),
                          label: Text(
                            provider.translate('excel_export_btn'),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          onPressed: _isExporting || scorecards.isEmpty
                              ? null
                              : () async {
                                  setState(() => _isExporting = true);
                                  try {
                                    await ExportService.exportKpiReportToExcel(
                                      scorecards: scorecards,
                                      month: _selectedMonth,
                                      profile: provider.companyProfile,
                                      languageCode: provider.currentLanguage,
                                    );
                                  } finally {
                                    if (mounted) {
                                      setState(() => _isExporting = false);
                                    }
                                  }
                                },
                        ),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFEF4444),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                            elevation: 0,
                          ),
                          icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
                          label: Text(
                            provider.translate('pdf_export_btn'),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          onPressed: _isExporting || scorecards.isEmpty
                              ? null
                              : () async {
                                  setState(() => _isExporting = true);
                                  try {
                                    await ExportService.exportKpiSummaryToPdf(
                                      scorecards: scorecards,
                                      month: _selectedMonth,
                                      config: config,
                                      profile: provider.companyProfile,
                                      languageCode: provider.currentLanguage,
                                    );
                                  } finally {
                                    if (mounted) {
                                      setState(() => _isExporting = false);
                                    }
                                  }
                                },
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Sub-tabs + Compact Filters Row
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    // Pill Mode Tabs (matching HR blue style)
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: isDark
                            ? Colors.white.withValues(alpha: 0.06)
                            : const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(9),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _buildSubTabBtn(
                            0,
                            Icons.table_rows_rounded,
                            provider.translate('kpi_tab_scorecards'),
                            isDark,
                          ),
                          _buildSubTabBtn(
                            1,
                            Icons.business_rounded,
                            provider.translate('kpi_tab_departments'),
                            isDark,
                          ),
                          _buildSubTabBtn(
                            2,
                            Icons.warning_amber_rounded,
                            '${provider.translate('kpi_tab_alerts')} (${allAlerts.length})',
                            isDark,
                          ),
                          _buildSubTabBtn(
                            3,
                            Icons.tune_rounded,
                            provider.translate('kpi_tab_settings'),
                            isDark,
                          ),
                        ],
                      ),
                    ),

                    if (_activeSubTab == 0)
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _buildCompactDropdown(
                            isDark: isDark,
                            borderColor: borderColor,
                            labelColor: labelColor,
                            value: _selectedDeptId,
                            items: [
                              DropdownMenuItem(
                                value: 'all',
                                child: Text(provider.translate('all_departments')),
                              ),
                              ...provider.structures.map(
                                (s) => DropdownMenuItem(
                                  value: s.id,
                                  child: Text(s.name),
                                ),
                              ),
                            ],
                            onChanged: (v) =>
                                setState(() => _selectedDeptId = v ?? 'all'),
                          ),
                          _buildCompactDropdown(
                            isDark: isDark,
                            borderColor: borderColor,
                            labelColor: labelColor,
                            value: _selectedGrade,
                            items: [
                              DropdownMenuItem(
                                value: 'all',
                                child: Text(provider.translate('kpi_all_grades')),
                              ),
                              for (final g in const ['A+', 'A', 'B', 'C', 'D'])
                                DropdownMenuItem(value: g, child: Text(g)),
                            ],
                            onChanged: (v) =>
                                setState(() => _selectedGrade = v ?? 'all'),
                          ),
                          _buildCompactDropdown(
                            isDark: isDark,
                            borderColor: borderColor,
                            labelColor: labelColor,
                            value: _selectedEvalStatus,
                            items: [
                              DropdownMenuItem(
                                value: 'all',
                                child: Text(provider.translate('kpi_all_statuses')),
                              ),
                              DropdownMenuItem(
                                value: 'evaluated',
                                child: Text(provider.translate('kpi_evaluated_only')),
                              ),
                              DropdownMenuItem(
                                value: 'pending',
                                child: Text(provider.translate('kpi_pending_only')),
                              ),
                            ],
                            onChanged: (v) => setState(
                              () => _selectedEvalStatus = v ?? 'all',
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: 10),

                // KPI Summary Chips Strip (matching Employee Info Report)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildKpiChip(
                      provider.translate('kpi_avg_score'),
                      '${avgFinal.toStringAsFixed(1)}%',
                      const Color(0xFF0284C7),
                      Icons.speed_rounded,
                      isDark,
                    ),
                    _buildKpiChip(
                      provider.translate('kpi_attendance_rate'),
                      '${avgAtt.toStringAsFixed(1)}%',
                      const Color(0xFF10B981),
                      Icons.event_available_rounded,
                      isDark,
                    ),
                    _buildKpiChip(
                      provider.translate('kpi_evaluated'),
                      '$evaluatedCount / ${allScorecards.length}',
                      const Color(0xFF6366F1),
                      Icons.fact_check_outlined,
                      isDark,
                    ),
                    _buildKpiChip(
                      provider.translate('kpi_top_performer'),
                      topEmp != null
                          ? '${topEmp.employee.name.split(' ').first} (${topEmp.finalScore.toStringAsFixed(0)}%)'
                          : '-',
                      const Color(0xFFF59E0B),
                      Icons.emoji_events_outlined,
                      isDark,
                    ),
                    _buildKpiChip(
                      provider.translate('kpi_needs_attention'),
                      '$needsAttention',
                      const Color(0xFFEF4444),
                      Icons.trending_down_rounded,
                      isDark,
                    ),
                    _buildKpiChip(
                      provider.translate('kpi_compliance_alerts'),
                      '${allAlerts.length}',
                      const Color(0xFFF97316),
                      Icons.warning_amber_rounded,
                      isDark,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),

          // 2. Main Expanded Content Area
          Expanded(
            child: _activeSubTab == 0
                ? _buildScorecardsTable(
                    context,
                    provider,
                    scorecards,
                    config,
                    isDark,
                    cardBg,
                    headerBg,
                    borderColor,
                    hoverBg,
                    textColor,
                    subColor,
                  )
                : SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    child: _activeSubTab == 1
                        ? _buildDepartmentsView(
                            provider,
                            deptSummaries,
                            config,
                            isDark,
                            cardBg,
                            borderColor,
                            textColor,
                            subColor,
                          )
                        : _activeSubTab == 2
                            ? _buildAlertsView(
                                provider,
                                allAlerts,
                                isDark,
                                cardBg,
                                borderColor,
                                textColor,
                                subColor,
                              )
                            : _buildSettingsView(
                                provider,
                                isDark,
                                cardBg,
                                borderColor,
                                textColor,
                                subColor,
                              ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubTabBtn(int idx, IconData icon, String label, bool isDark) {
    final active = _activeSubTab == idx;
    return InkWell(
      borderRadius: BorderRadius.circular(7),
      onTap: () => setState(() => _activeSubTab = idx),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 12),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF2563EB) : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 15,
              color: active
                  ? Colors.white
                  : (isDark ? Colors.white70 : const Color(0xFF475569)),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: active ? FontWeight.bold : FontWeight.w600,
                color: active
                    ? Colors.white
                    : (isDark ? Colors.white70 : const Color(0xFF475569)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildScorecardsTable(
    BuildContext context,
    AttendanceProvider provider,
    List<EmployeeKpiScorecard> scorecards,
    KpiConfig config,
    bool isDark,
    Color cardBg,
    Color headerBg,
    Color borderColor,
    Color hoverBg,
    Color textColor,
    Color subColor,
  ) {
    if (scorecards.isEmpty) {
      return Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Center(
          child: Text(
            provider.translate('no_data'),
            style: TextStyle(color: subColor, fontSize: 14),
          ),
        ),
      );
    }

    Widget sortHeader(String label, String key, {bool isName = false}) {
      final isActive = _sortBy == key;
      return InkWell(
        onTap: () => _toggleSort(key),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment:
              isName ? MainAxisAlignment.start : MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 12.5,
                color: isActive ? const Color(0xFF34D399) : Colors.white,
              ),
            ),
            const SizedBox(width: 3),
            Icon(
              isActive
                  ? (_sortAsc
                      ? Icons.arrow_upward_rounded
                      : Icons.arrow_downward_rounded)
                  : Icons.unfold_more_rounded,
              size: 14,
              color: isActive ? const Color(0xFF34D399) : Colors.white38,
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1.2),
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
            builder: (ctx, constraints) {
              final tableWidth = constraints.maxWidth < 1100
                  ? 1100.0
                  : constraints.maxWidth;
              return SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: SizedBox(
                  width: tableWidth,
                  height: constraints.maxHeight,
                  child: Column(
                    children: [
                      // Sticky Dark Executive Header (exact match with HrEmployeeInfoReportTab)
                      Container(
                        width: tableWidth,
                        height: 50,
                        color: headerBg,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(
                          children: [
                          SizedBox(
                            width: 36,
                            child: Text(
                              '#',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12.5,
                                color: Colors.white70,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 24,
                            child: sortHeader(
                              provider.translate('employee_col'),
                              'name',
                              isName: true,
                            ),
                          ),
                          Expanded(
                            flex: 14,
                            child: sortHeader(
                              provider.translate('dept_col'),
                              'dept',
                              isName: true,
                            ),
                          ),
                          Expanded(
                            flex: 10,
                            child: Center(
                              child: sortHeader(
                                '${provider.translate('kpi_attendance_rate')} (${config.attendanceWeight.round()}%)',
                                'attendance',
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 10,
                            child: Center(
                              child: sortHeader(
                                '${provider.translate('kpi_hours_score')} (${config.hoursWeight.round()}%)',
                                'hours',
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 10,
                            child: Center(
                              child: sortHeader(
                                '${provider.translate('kpi_discipline_score')} (${config.disciplineWeight.round()}%)',
                                'discipline',
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 10,
                            child: Center(
                              child: sortHeader(
                                '${provider.translate('kpi_compliance_score')} (${config.complianceWeight.round()}%)',
                                'compliance',
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 11,
                            child: Center(
                              child: sortHeader(
                                '${provider.translate('kpi_supervisor_score')} (${config.supervisorWeight.round()}%)',
                                'supervisor',
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 10,
                            child: Center(
                              child: sortHeader(
                                provider.translate('kpi_final_score'),
                                'finalScore',
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 68,
                            child: Center(
                              child: Text(
                                provider.translate('kpi_grade'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 124,
                            child: Center(
                              child: Text(
                                provider.translate('actions'),
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Scrollable Body Rows (clean horizontal dividers only — NO vertical lines)
                  Expanded(
                    child: ListView.builder(
                      itemCount: scorecards.length,
                      itemBuilder: (rowCtx, i) {
                        final sc = scorecards[i];
                        final gColor = _gradeColor(sc.grade);
                        final warnCount = sc.alerts
                            .where((a) => a.severity != 'info')
                            .length;
                        final baseBg = i.isOdd
                            ? (isDark
                                ? Colors.white.withValues(alpha: 0.025)
                                : const Color(0xFFF8FAFC))
                            : cardBg;

                        return _HoverableKpiRow(
                          baseBg: baseBg,
                          hoverBg: hoverBg,
                          borderColor: borderColor,
                          child: Row(
                              children: [
                                SizedBox(
                                  width: 36,
                                  child: Text(
                                    '${i + 1}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: subColor,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 24,
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              sc.employee.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontWeight: FontWeight.bold,
                                                color: textColor,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                            Text(
                                              sc.employee.position,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: subColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (warnCount > 0)
                                        Tooltip(
                                          message: sc.alerts
                                              .where((a) => a.severity != 'info')
                                              .map((a) => a.detail)
                                              .join('\n'),
                                          child: const Padding(
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 4,
                                            ),
                                            child: Icon(
                                              Icons.warning_amber_rounded,
                                              size: 16,
                                              color: Color(0xFFF59E0B),
                                            ),
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  flex: 14,
                                  child: Text(
                                    sc.structureName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: subColor,
                                      fontSize: 12.5,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 10,
                                  child: Center(
                                    child: Text(
                                      '${sc.attendanceScore.toStringAsFixed(0)}%',
                                      style: TextStyle(
                                        color: textColor,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 10,
                                  child: Center(
                                    child: Text(
                                      '${sc.hoursScore.toStringAsFixed(0)}%',
                                      style: TextStyle(
                                        color: textColor,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 10,
                                  child: Center(
                                    child: Text(
                                      '${sc.disciplineScore.toStringAsFixed(0)}%',
                                      style: TextStyle(
                                        color: textColor,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 10,
                                  child: Center(
                                    child: Text(
                                      '${sc.complianceScore.toStringAsFixed(0)}%',
                                      style: TextStyle(
                                        color: textColor,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 13,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  flex: 11,
                                  child: Center(
                                    child: sc.hasEvaluation
                                        ? Text(
                                            '${sc.supervisorScore!.toStringAsFixed(0)}%',
                                            style: const TextStyle(
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF2563EB),
                                              fontSize: 13,
                                            ),
                                          )
                                        : Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 9,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF59E0B)
                                                  .withValues(alpha: 0.14),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: const Color(0xFFF59E0B)
                                                    .withValues(alpha: 0.3),
                                              ),
                                            ),
                                            child: Text(
                                              provider.translate('kpi_pending_eval'),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: Color(0xFFF59E0B),
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                                Expanded(
                                  flex: 10,
                                  child: Center(
                                    child: Text(
                                      '${sc.finalScore.toStringAsFixed(1)}%',
                                      style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: gColor,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 68,
                                  child: Center(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: gColor.withValues(alpha: 0.14),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: gColor.withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Text(
                                        sc.grade,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          color: gColor,
                                          fontSize: 12,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                SizedBox(
                                  width: 124,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      _buildRowActionIcon(
                                        icon: sc.hasEvaluation
                                            ? Icons.edit_note_rounded
                                            : Icons.rate_review_outlined,
                                        color: const Color(0xFF2563EB),
                                        tooltip: sc.hasEvaluation
                                            ? provider.translate('kpi_edit_eval_btn')
                                            : provider.translate('kpi_evaluate_btn'),
                                        onTap: () async {
                                          final saved = await showKpiEvaluationDialog(
                                            context: context,
                                            provider: provider,
                                            employee: sc.employee,
                                            month: _selectedMonth,
                                          );
                                          if (saved && mounted) {
                                            setState(() => _cacheKey = '');
                                          }
                                        },
                                      ),
                                      const SizedBox(width: 4),
                                      _buildRowActionIcon(
                                        icon: Icons.picture_as_pdf_outlined,
                                        color: const Color(0xFFEF4444),
                                        tooltip: provider.translate('kpi_scorecard_pdf'),
                                        onTap: () async {
                                          await ExportService
                                              .exportEmployeeKpiScorecardToPdf(
                                            scorecard: sc,
                                            month: _selectedMonth,
                                            config: config,
                                            profile: provider.companyProfile,
                                            languageCode: provider.currentLanguage,
                                          );
                                        },
                                      ),
                                      if (sc.suggestedBonusAmount > 0 ||
                                          sc.grade == 'A+' ||
                                          sc.grade == 'A') ...[
                                        const SizedBox(width: 4),
                                        _buildRowActionIcon(
                                          icon: Icons.card_giftcard_rounded,
                                          color: const Color(0xFF10B981),
                                          tooltip:
                                              provider.translate('kpi_suggest_bonus'),
                                          onTap: () => _showBonusDialog(
                                            context,
                                            provider,
                                            sc,
                                          ),
                                        ),
                                      ],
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
              ),
              ),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildRowActionIcon({
    required IconData icon,
    required Color color,
    required String tooltip,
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
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Icon(icon, size: 17, color: color),
        ),
      ),
    );
  }

  Widget _buildDepartmentsView(
    AttendanceProvider provider,
    List<DepartmentKpiSummary> depts,
    KpiConfig config,
    bool isDark,
    Color cardBg,
    Color borderColor,
    Color textColor,
    Color subColor,
  ) {
    return Column(
      children: depts.map((d) {
        final grade = KpiCalculator.gradeForScore(d.avgFinalScore);
        final gColor = _gradeColor(grade);
        final otHigh = d.overtimeRatio > config.alertOvertimeRatioPercent;
        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: borderColor),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          d.structureName,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        Text(
                          '${d.employeeCount} ${provider.translate('employees')} • ${provider.translate('kpi_evaluated')}: ${d.evaluatedCount}/${d.employeeCount}',
                          style: TextStyle(fontSize: 12, color: subColor),
                        ),
                      ],
                    ),
                  ),
                  if (otHigh)
                    Container(
                      margin: const EdgeInsets.symmetric(horizontal: 10),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0xFFF59E0B).withValues(alpha: 0.35),
                        ),
                      ),
                      child: Text(
                        '${provider.translate('kpi_overtime_ratio')}: ${d.overtimeRatio.toStringAsFixed(1)}%',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFFF59E0B),
                        ),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: gColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: gColor.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      '${d.avgFinalScore.toStringAsFixed(1)}% ($grade)',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: gColor,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: (d.avgFinalScore / 100.0).clamp(0.0, 1.0),
                  minHeight: 8,
                  backgroundColor:
                      isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(gColor),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  Text(
                    '${provider.translate('kpi_attendance_rate')}: ${d.avgAttendanceRate.toStringAsFixed(1)}%',
                    style: TextStyle(fontSize: 12, color: subColor),
                  ),
                  Text(
                    '${provider.translate('kpi_compliance_score')}: ${d.avgComplianceScore.toStringAsFixed(1)}%',
                    style: TextStyle(fontSize: 12, color: subColor),
                  ),
                  Text(
                    '${provider.translate('kpi_overtime_ratio')}: ${d.overtimeRatio.toStringAsFixed(1)}% (${d.totalOvertimeHours.toStringAsFixed(1)}h)',
                    style: TextStyle(fontSize: 12, color: subColor),
                  ),
                  Text(
                    '${provider.translate('kpi_needs_attention')}: ${d.needsAttentionCount}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: d.needsAttentionCount > 0
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: d.needsAttentionCount > 0
                          ? const Color(0xFFEF4444)
                          : subColor,
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAlertsView(
    AttendanceProvider provider,
    List<KpiAlert> alerts,
    bool isDark,
    Color cardBg,
    Color borderColor,
    Color textColor,
    Color subColor,
  ) {
    if (alerts.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(40),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
        ),
        child: Center(
          child: Text(
            provider.translate('kpi_no_alerts'),
            style: TextStyle(fontSize: 14, color: subColor),
          ),
        ),
      );
    }
    return Column(
      children: alerts.map((a) {
        final isCrit = a.severity == 'critical';
        final color = isCrit ? const Color(0xFFEF4444) : const Color(0xFFF59E0B);
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  isCrit
                      ? Icons.error_outline_rounded
                      : Icons.warning_amber_rounded,
                  color: color,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a.employeeName,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: textColor,
                        fontSize: 13.5,
                      ),
                    ),
                    Text(a.detail, style: TextStyle(fontSize: 12, color: subColor)),
                  ],
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildSettingsView(
    AttendanceProvider provider,
    bool isDark,
    Color cardBg,
    Color borderColor,
    Color textColor,
    Color subColor,
  ) {
    final draft = _draftConfig ?? provider.kpiConfig;
    final lang = provider.currentLanguage;

    Widget buildWeightSlider(
      String label,
      double val,
      ValueChanged<double> onChanged,
    ) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            SizedBox(
              width: 220,
              child: Text(label, style: TextStyle(color: textColor, fontSize: 13)),
            ),
            Expanded(
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  activeTrackColor: const Color(0xFF2563EB),
                  thumbColor: const Color(0xFF2563EB),
                ),
                child: Slider(
                  value: val.clamp(0, 60),
                  min: 0,
                  max: 60,
                  divisions: 12,
                  label: '${val.round()}%',
                  onChanged: onChanged,
                ),
              ),
            ),
            SizedBox(
              width: 48,
              child: Text(
                '${val.round()}%',
                textAlign: TextAlign.end,
                style: TextStyle(fontWeight: FontWeight.bold, color: textColor),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Evaluation Cycle Selector
          Text(
            provider.translate('kpi_cycle_title'),
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in const [
                ('monthly', 'kpi_cycle_monthly'),
                ('quarterly', 'kpi_cycle_quarterly'),
                ('annual', 'kpi_cycle_annual'),
              ])
                ChoiceChip(
                  label: Text(provider.translate(c.$2)),
                  selected: draft.evaluationCycle == c.$1,
                  selectedColor: const Color(0xFF2563EB).withValues(alpha: 0.2),
                  onSelected: (_) => setState(() {
                    _draftConfig = draft.copyWith(evaluationCycle: c.$1);
                  }),
                ),
            ],
          ),
          const Divider(height: 26),

          // Sector Preset Templates
          Text(
            provider.translate('kpi_tab_settings'),
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final p in const [
                ('general', 'kpi_preset_general'),
                ('energy', 'kpi_preset_energy'),
                ('sales', 'kpi_preset_sales'),
                ('healthcare', 'kpi_preset_healthcare'),
              ])
                ChoiceChip(
                  label: Text(provider.translate(p.$2)),
                  selected: draft.presetKey == p.$1,
                  selectedColor: const Color(0xFF2563EB).withValues(alpha: 0.2),
                  onSelected: (_) => setState(() {
                    _draftConfig = draft.copyWith(
                      presetKey: p.$1,
                      criteria: KpiConfig.presetCriteria(p.$1),
                    );
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: draft.criteria
                .map(
                  (c) => Chip(
                    label: Text(
                      c.labelFor(lang),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                )
                .toList(),
          ),
          const Divider(height: 26),

          // Weights
          Text(
            '${provider.translate('kpi_weights_title')} (Total: ${draft.totalWeight.round()}%)',
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: draft.totalWeight.round() == 100
                  ? const Color(0xFF10B981)
                  : const Color(0xFFF59E0B),
            ),
          ),
          buildWeightSlider(
            provider.translate('kpi_attendance_rate'),
            draft.attendanceWeight,
            (v) => setState(
              () => _draftConfig = draft.copyWith(attendanceWeight: v),
            ),
          ),
          buildWeightSlider(
            provider.translate('kpi_hours_score'),
            draft.hoursWeight,
            (v) =>
                setState(() => _draftConfig = draft.copyWith(hoursWeight: v)),
          ),
          buildWeightSlider(
            provider.translate('kpi_discipline_score'),
            draft.disciplineWeight,
            (v) => setState(
              () => _draftConfig = draft.copyWith(disciplineWeight: v),
            ),
          ),
          buildWeightSlider(
            provider.translate('kpi_compliance_score'),
            draft.complianceWeight,
            (v) => setState(
              () => _draftConfig = draft.copyWith(complianceWeight: v),
            ),
          ),
          buildWeightSlider(
            provider.translate('kpi_supervisor_score'),
            draft.supervisorWeight,
            (v) => setState(
              () => _draftConfig = draft.copyWith(supervisorWeight: v),
            ),
          ),
          const Divider(height: 26),

          // Bonus Rules
          Text(
            provider.translate('kpi_bonus_rules_title'),
            style: TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 10,
            children: [
              SizedBox(
                width: 160,
                child: DropdownButtonFormField<double>(
                  initialValue: draft.bonusAPlusPercent,
                  decoration: const InputDecoration(
                    labelText: 'Grade A+ (>=92%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [0, 5, 10, 15, 20, 25]
                      .map(
                        (v) => DropdownMenuItem(
                          value: v.toDouble(),
                          child: Text('$v%'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(
                    () => _draftConfig = draft.copyWith(
                      bonusAPlusPercent: v ?? 10,
                    ),
                  ),
                ),
              ),
              SizedBox(
                width: 160,
                child: DropdownButtonFormField<double>(
                  initialValue: draft.bonusAPercent,
                  decoration: const InputDecoration(
                    labelText: 'Grade A (>=85%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [0, 5, 10, 15, 20]
                      .map(
                        (v) => DropdownMenuItem(
                          value: v.toDouble(),
                          child: Text('$v%'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(
                    () => _draftConfig = draft.copyWith(bonusAPercent: v ?? 5),
                  ),
                ),
              ),
              SizedBox(
                width: 160,
                child: DropdownButtonFormField<double>(
                  initialValue: draft.bonusBPercent,
                  decoration: const InputDecoration(
                    labelText: 'Grade B (>=75%)',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [0, 2, 5, 10]
                      .map(
                        (v) => DropdownMenuItem(
                          value: v.toDouble(),
                          child: Text('$v%'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(
                    () => _draftConfig = draft.copyWith(bonusBPercent: v ?? 0),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () async {
              await provider.saveKpiConfig(draft);
              if (mounted) {
                setState(() => _cacheKey = '');
                AppSnackBar.success(
                  ScaffoldMessenger.of(context),
                  provider.translate('kpi_config_saved'),
                );
              }
            },
            icon: const Icon(Icons.save_rounded, size: 18),
            label: Text(
              provider.translate('save'),
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2563EB),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 13),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Isolates mouse-hover state to a single 56px row so moving the cursor
/// never triggers a rebuild of the entire KPI dashboard.
class _HoverableKpiRow extends StatefulWidget {
  final Color baseBg;
  final Color hoverBg;
  final Color borderColor;
  final Widget child;

  const _HoverableKpiRow({
    required this.baseBg,
    required this.hoverBg,
    required this.borderColor,
    required this.child,
  });

  @override
  State<_HoverableKpiRow> createState() => _HoverableKpiRowState();
}

class _HoverableKpiRowState extends State<_HoverableKpiRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Container(
        height: 56,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: _hovered ? widget.hoverBg : widget.baseBg,
          border: Border(
            bottom: BorderSide(color: widget.borderColor, width: 0.8),
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
