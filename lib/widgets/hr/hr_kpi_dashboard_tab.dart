import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/hr_models.dart';
import '../../models/kpi_models.dart';
import '../../providers/attendance_provider.dart';
import '../../screens/supervisor_evaluation_screen.dart';
import '../../services/export_service.dart';
import '../../utils/app_snackbar.dart';

/// Full HR KPI & Performance Dashboard — intentionally mounted ONLY on Web & Windows
/// so the mobile app stays lightweight (mobile supervisors use SupervisorEvaluationScreen).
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

  // Memoized scorecards cache so search, filters, sorting, tabs & sliders are instant (0ms)
  List<EmployeeKpiScorecard> _cachedScorecards = const [];
  String _cacheKey = '';

  List<EmployeeKpiScorecard> _getScorecardsCached(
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
    }
    return _cachedScorecards;
  }

  // Settings tab draft state
  KpiConfig? _draftConfig;
  String? _draftConfigCompany;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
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
        return const Color(0xFF0EA5E9);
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
        _sortAsc = key == 'name';
      }
    });
  }

  Future<void> _showBonusDialog(
    BuildContext context,
    AttendanceProvider provider,
    EmployeeKpiScorecard sc,
  ) async {
    final ym = DateFormat('yyyy-MM').format(_selectedMonth);
    if (provider.isMonthClosedStr(ym)) {
      AppSnackBar.warning(
        ScaffoldMessenger.of(context),
        provider.translate('kpi_month_closed'),
      );
      return;
    }
    final amountCtrl = TextEditingController(
      text: sc.suggestedBonusAmount > 0
          ? sc.suggestedBonusAmount.round().toString()
          : '',
    );
    final reasonCtrl = TextEditingController(
      text: 'KPI Bonus (${DateFormat('MMM yyyy').format(_selectedMonth)}) - Grade ${sc.grade} (${sc.finalScore.toStringAsFixed(1)}%)',
    );
    final cur = sc.suggestedBonusCurrency.isNotEmpty
        ? sc.suggestedBonusCurrency
        : sc.employee.salaryCurrency;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Text(provider.translate('kpi_bonus_dialog_title')),
        content: SizedBox(
          width: 400,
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
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF10B981),
              foregroundColor: Colors.white,
            ),
            child: Text(provider.translate('kpi_suggest_bonus')),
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
          date: DateFormat('yyyy-MM-dd').format(_selectedMonth),
          month: ym,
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

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    final cardBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark ? Colors.white12 : const Color(0xFFE2E8F0);
    final config = provider.kpiConfig;

    if (_draftConfig == null ||
        _draftConfigCompany != provider.currentCompanyCode) {
      _draftConfig = config;
      _draftConfigCompany = provider.currentCompanyCode;
    }

    final allScorecards = _getScorecardsCached(provider, config);
    final scorecards = _filterAndSort(allScorecards);
    final deptSummaries = KpiCalculator.summarizeByDepartment(allScorecards, config);
    final allAlerts = allScorecards
        .expand((s) => s.alerts)
        .where((a) => a.severity != 'info')
        .toList()
      ..sort((a, b) => a.severity == b.severity
          ? 0
          : (a.severity == 'critical' ? -1 : 1));

    final avgFinal = allScorecards.isEmpty
        ? 0.0
        : allScorecards.fold(0.0, (a, b) => a + b.finalScore) / allScorecards.length;
    final avgAtt = allScorecards.isEmpty
        ? 0.0
        : allScorecards.fold(0.0, (a, b) => a + b.attendanceRate) /
            allScorecards.length;
    final evaluatedCount = allScorecards.where((s) => s.hasEvaluation).length;
    final needsAttention = allScorecards
        .where((s) => s.finalScore < config.alertLowScoreThreshold)
        .length;
    final topEmp = allScorecards.isNotEmpty ? allScorecards.first : null;

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Top Header & Controls
          Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    provider.translate('kpi_dashboard'),
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                  Text(
                    provider.translate('kpi_subtitle'),
                    style: TextStyle(fontSize: 12.5, color: subColor),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  // Month switcher
                  Container(
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: borderColor),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.chevron_left_rounded, size: 20),
                          onPressed: () => _shiftMonth(-1),
                          color: textColor,
                          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          child: Text(
                            KpiConfig.periodLabelFor(_selectedMonth, config.evaluationCycle),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                              color: textColor,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.chevron_right_rounded, size: 20),
                          onPressed: () => _shiftMonth(1),
                          color: textColor,
                          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton.icon(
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
                              if (mounted) setState(() => _isExporting = false);
                            }
                          },
                    icon: const Icon(Icons.table_chart_outlined, size: 17),
                    label: Text(provider.translate('kpi_export_excel')),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  ElevatedButton.icon(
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
                              if (mounted) setState(() => _isExporting = false);
                            }
                          },
                    icon: const Icon(Icons.picture_as_pdf_outlined, size: 17),
                    label: Text(provider.translate('kpi_export_pdf')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0F172A),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Executive KPI Summary Cards
          LayoutBuilder(
            builder: (ctx, c) {
              final cols = c.maxWidth >= 1150 ? 6 : (c.maxWidth >= 750 ? 3 : 2);
              final cards = [
                _buildSummaryTile(
                  provider.translate('kpi_avg_score'),
                  '${avgFinal.toStringAsFixed(1)}%',
                  Icons.speed_rounded,
                  const Color(0xFF0EA5E9),
                  cardBg,
                  borderColor,
                  textColor,
                  subColor,
                ),
                _buildSummaryTile(
                  provider.translate('kpi_attendance_rate'),
                  '${avgAtt.toStringAsFixed(1)}%',
                  Icons.event_available_rounded,
                  const Color(0xFF10B981),
                  cardBg,
                  borderColor,
                  textColor,
                  subColor,
                ),
                _buildSummaryTile(
                  provider.translate('kpi_evaluated'),
                  '$evaluatedCount / ${allScorecards.length}',
                  Icons.fact_check_outlined,
                  const Color(0xFF6366F1),
                  cardBg,
                  borderColor,
                  textColor,
                  subColor,
                ),
                _buildSummaryTile(
                  provider.translate('kpi_top_performer'),
                  topEmp != null ? topEmp.employee.name.split(' ').first : '-',
                  Icons.emoji_events_outlined,
                  const Color(0xFFF59E0B),
                  cardBg,
                  borderColor,
                  textColor,
                  subColor,
                  subtitle: topEmp != null ? '${topEmp.finalScore.toStringAsFixed(1)}%' : null,
                ),
                _buildSummaryTile(
                  provider.translate('kpi_needs_attention'),
                  '$needsAttention',
                  Icons.trending_down_rounded,
                  const Color(0xFFEF4444),
                  cardBg,
                  borderColor,
                  textColor,
                  subColor,
                ),
                _buildSummaryTile(
                  provider.translate('kpi_compliance_alerts'),
                  '${allAlerts.length}',
                  Icons.warning_amber_rounded,
                  const Color(0xFFF97316),
                  cardBg,
                  borderColor,
                  textColor,
                  subColor,
                ),
              ];
              return GridView.count(
                crossAxisCount: cols,
                crossAxisSpacing: 12,
                mainAxisSpacing: 12,
                childAspectRatio: 2.35,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                children: cards,
              );
            },
          ),
          const SizedBox(height: 16),

          // Sub-Tabs (matching HR Management teal pill style)
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: borderColor),
            ),
            child: Row(
              children: [
                _buildSubTabBtn(0, Icons.table_rows_outlined, provider.translate('kpi_tab_scorecards'), isDark),
                _buildSubTabBtn(1, Icons.business_outlined, provider.translate('kpi_tab_departments'), isDark),
                _buildSubTabBtn(2, Icons.notifications_active_outlined, '${provider.translate('kpi_tab_alerts')} (${allAlerts.length})', isDark),
                _buildSubTabBtn(3, Icons.tune_rounded, provider.translate('kpi_tab_settings'), isDark),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Active sub-tab content
          if (_activeSubTab == 0)
            _buildScorecardsView(context, provider, scorecards, config, isDark, cardBg, borderColor, textColor, subColor)
          else if (_activeSubTab == 1)
            _buildDepartmentsView(provider, deptSummaries, config, isDark, cardBg, borderColor, textColor, subColor)
          else if (_activeSubTab == 2)
            _buildAlertsView(provider, allAlerts, isDark, cardBg, borderColor, textColor, subColor)
          else
            _buildSettingsView(provider, isDark, cardBg, borderColor, textColor, subColor),

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  Widget _buildSummaryTile(
    String label,
    String value,
    IconData icon,
    Color accent,
    Color cardBg,
    Color borderColor,
    Color textColor,
    Color subColor, {
    String? subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: accent, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(fontSize: 11, color: subColor),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        value,
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(width: 6),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: accent,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubTabBtn(int idx, IconData icon, String label, bool isDark) {
    final active = _activeSubTab == idx;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _activeSubTab = idx),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(
            color: active
                ? const Color(0xFF00E5CE)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: active
                    ? const Color(0xFF0F172A)
                    : (isDark ? Colors.white60 : const Color(0xFF64748B)),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.bold : FontWeight.w500,
                    color: active
                        ? const Color(0xFF0F172A)
                        : (isDark ? Colors.white60 : const Color(0xFF64748B)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildScorecardsView(
    BuildContext context,
    AttendanceProvider provider,
    List<EmployeeKpiScorecard> scorecards,
    KpiConfig config,
    bool isDark,
    Color cardBg,
    Color borderColor,
    Color textColor,
    Color subColor,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter Toolbar
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (_) => setState(() {}),
                  style: TextStyle(color: textColor, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: provider.translate('search'),
                    prefixIcon: Icon(Icons.search_rounded, size: 18, color: subColor),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
              DropdownButton<String>(
                value: _selectedDeptId,
                underline: const SizedBox.shrink(),
                dropdownColor: cardBg,
                items: [
                  DropdownMenuItem(value: 'all', child: Text(provider.translate('all_departments'))),
                  ...provider.structures.map(
                    (s) => DropdownMenuItem(value: s.id, child: Text(s.name)),
                  ),
                ],
                onChanged: (v) => setState(() => _selectedDeptId = v ?? 'all'),
              ),
              DropdownButton<String>(
                value: _selectedGrade,
                underline: const SizedBox.shrink(),
                dropdownColor: cardBg,
                items: [
                  DropdownMenuItem(value: 'all', child: Text(provider.translate('kpi_all_grades'))),
                  for (final g in const ['A+', 'A', 'B', 'C', 'D'])
                    DropdownMenuItem(value: g, child: Text(g)),
                ],
                onChanged: (v) => setState(() => _selectedGrade = v ?? 'all'),
              ),
              DropdownButton<String>(
                value: _selectedEvalStatus,
                underline: const SizedBox.shrink(),
                dropdownColor: cardBg,
                items: [
                  DropdownMenuItem(value: 'all', child: Text(provider.translate('kpi_all_statuses'))),
                  DropdownMenuItem(value: 'evaluated', child: Text(provider.translate('kpi_evaluated_only'))),
                  DropdownMenuItem(value: 'pending', child: Text(provider.translate('kpi_pending_only'))),
                ],
                onChanged: (v) => setState(() => _selectedEvalStatus = v ?? 'all'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Full-width Scorecards Table
        Container(
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              headingRowColor: WidgetStateProperty.all(
                isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
              ),
              dividerThickness: 0.6,
              columnSpacing: 18,
              columns: [
                DataColumn(
                  label: Text(provider.translate('employee_col'), style: const TextStyle(fontWeight: FontWeight.bold)),
                  onSort: (_, __) => _toggleSort('name'),
                ),
                DataColumn(label: Text(provider.translate('dept_col'), style: const TextStyle(fontWeight: FontWeight.bold))),
                DataColumn(
                  numeric: true,
                  label: Text('${provider.translate('kpi_attendance_rate')} (${config.attendanceWeight.round()}%)', style: const TextStyle(fontWeight: FontWeight.bold)),
                  onSort: (_, __) => _toggleSort('attendance'),
                ),
                DataColumn(
                  numeric: true,
                  label: Text('${provider.translate('kpi_hours_score')} (${config.hoursWeight.round()}%)', style: const TextStyle(fontWeight: FontWeight.bold)),
                  onSort: (_, __) => _toggleSort('hours'),
                ),
                DataColumn(
                  numeric: true,
                  label: Text('${provider.translate('kpi_discipline_score')} (${config.disciplineWeight.round()}%)', style: const TextStyle(fontWeight: FontWeight.bold)),
                  onSort: (_, __) => _toggleSort('discipline'),
                ),
                DataColumn(
                  numeric: true,
                  label: Text('${provider.translate('kpi_compliance_score')} (${config.complianceWeight.round()}%)', style: const TextStyle(fontWeight: FontWeight.bold)),
                  onSort: (_, __) => _toggleSort('compliance'),
                ),
                DataColumn(
                  numeric: true,
                  label: Text('${provider.translate('kpi_supervisor_score')} (${config.supervisorWeight.round()}%)', style: const TextStyle(fontWeight: FontWeight.bold)),
                  onSort: (_, __) => _toggleSort('supervisor'),
                ),
                DataColumn(
                  numeric: true,
                  label: Text(provider.translate('kpi_final_score'), style: const TextStyle(fontWeight: FontWeight.bold)),
                  onSort: (_, __) => _toggleSort('finalScore'),
                ),
                DataColumn(label: Text(provider.translate('kpi_grade'), style: const TextStyle(fontWeight: FontWeight.bold))),
                DataColumn(label: Text(provider.translate('actions'), style: const TextStyle(fontWeight: FontWeight.bold))),
              ],
              rows: scorecards.map((sc) {
                final gColor = _gradeColor(sc.grade);
                final warnCount = sc.alerts.where((a) => a.severity != 'info').length;
                return DataRow(
                  cells: [
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(sc.employee.name, style: TextStyle(fontWeight: FontWeight.bold, color: textColor, fontSize: 13)),
                              Text(sc.employee.position, style: TextStyle(fontSize: 11, color: subColor)),
                            ],
                          ),
                          if (warnCount > 0) ...[
                            const SizedBox(width: 6),
                            Tooltip(
                              message: sc.alerts.where((a) => a.severity != 'info').map((a) => a.detail).join('\n'),
                              child: Icon(Icons.warning_amber_rounded, size: 16, color: const Color(0xFFF59E0B)),
                            ),
                          ],
                        ],
                      ),
                    ),
                    DataCell(Text(sc.structureName, style: TextStyle(color: subColor, fontSize: 12.5))),
                    DataCell(Text('${sc.attendanceScore.toStringAsFixed(0)}%', style: TextStyle(color: textColor))),
                    DataCell(Text('${sc.hoursScore.toStringAsFixed(0)}%', style: TextStyle(color: textColor))),
                    DataCell(Text('${sc.disciplineScore.toStringAsFixed(0)}%', style: TextStyle(color: textColor))),
                    DataCell(Text('${sc.complianceScore.toStringAsFixed(0)}%', style: TextStyle(color: textColor))),
                    DataCell(
                      sc.hasEvaluation
                          ? Text(
                              '${sc.supervisorScore!.toStringAsFixed(0)}%',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF0EA5E9)),
                            )
                          : Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                provider.translate('kpi_pending_eval'),
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFF59E0B)),
                              ),
                            ),
                    ),
                    DataCell(
                      Text(
                        '${sc.finalScore.toStringAsFixed(1)}%',
                        style: TextStyle(fontWeight: FontWeight.w800, color: gColor, fontSize: 13.5),
                      ),
                    ),
                    DataCell(
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: gColor.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          sc.grade,
                          style: TextStyle(fontWeight: FontWeight.w800, color: gColor, fontSize: 12),
                        ),
                      ),
                    ),
                    DataCell(
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: sc.hasEvaluation
                                ? provider.translate('kpi_edit_eval_btn')
                                : provider.translate('kpi_evaluate_btn'),
                            icon: Icon(
                              sc.hasEvaluation ? Icons.edit_note_rounded : Icons.rate_review_outlined,
                              color: const Color(0xFF0EA5E9),
                              size: 20,
                            ),
                            onPressed: () async {
                              await showKpiEvaluationDialog(
                                context: context,
                                provider: provider,
                                employee: sc.employee,
                                month: _selectedMonth,
                              );
                              if (mounted) {
                                setState(() => _cacheKey = '');
                              }
                            },
                          ),
                          IconButton(
                            tooltip: provider.translate('kpi_scorecard_pdf'),
                            icon: const Icon(Icons.picture_as_pdf_outlined, color: Color(0xFF6366F1), size: 19),
                            onPressed: () async {
                              await ExportService.exportEmployeeKpiScorecardToPdf(
                                scorecard: sc,
                                month: _selectedMonth,
                                config: config,
                                profile: provider.companyProfile,
                                languageCode: provider.currentLanguage,
                              );
                            },
                          ),
                          if (sc.suggestedBonusAmount > 0 || sc.grade == 'A+' || sc.grade == 'A')
                            IconButton(
                              tooltip: provider.translate('kpi_suggest_bonus'),
                              icon: const Icon(Icons.card_giftcard_rounded, color: Color(0xFF10B981), size: 19),
                              onPressed: () => _showBonusDialog(context, provider, sc),
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ),
      ],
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
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cardBg,
            borderRadius: BorderRadius.circular(14),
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
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor),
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
                      margin: const EdgeInsets.only(right: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${provider.translate('kpi_overtime_ratio')}: ${d.overtimeRatio.toStringAsFixed(1)}%',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFF59E0B)),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: gColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${d.avgFinalScore.toStringAsFixed(1)}% ($grade)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: gColor),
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
                  backgroundColor: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                  valueColor: AlwaysStoppedAnimation<Color>(gColor),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 20,
                runSpacing: 6,
                children: [
                  Text('${provider.translate('kpi_attendance_rate')}: ${d.avgAttendanceRate.toStringAsFixed(1)}%', style: TextStyle(fontSize: 12, color: subColor)),
                  Text('${provider.translate('kpi_compliance_score')}: ${d.avgComplianceScore.toStringAsFixed(1)}%', style: TextStyle(fontSize: 12, color: subColor)),
                  Text('${provider.translate('kpi_overtime_ratio')}: ${d.overtimeRatio.toStringAsFixed(1)}% (${d.totalOvertimeHours.toStringAsFixed(1)}h)', style: TextStyle(fontSize: 12, color: subColor)),
                  Text('${provider.translate('kpi_needs_attention')}: ${d.needsAttentionCount}', style: TextStyle(fontSize: 12, color: d.needsAttentionCount > 0 ? const Color(0xFFEF4444) : subColor)),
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
        padding: const EdgeInsets.all(36),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(14),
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
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Icon(
                isCrit ? Icons.error_outline_rounded : Icons.warning_amber_rounded,
                color: color,
                size: 22,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(a.employeeName, style: TextStyle(fontWeight: FontWeight.bold, color: textColor, fontSize: 13.5)),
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

    Widget buildWeightSlider(String label, double val, ValueChanged<double> onChanged) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            SizedBox(width: 210, child: Text(label, style: TextStyle(color: textColor, fontSize: 13))),
            Expanded(
              child: Slider(
                value: val.clamp(0, 100),
                min: 0,
                max: 60,
                divisions: 12,
                label: '${val.round()}%',
                onChanged: onChanged,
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
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Sector Preset Templates
          Text(
            provider.translate('kpi_tab_settings'),
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: textColor),
          ),
          const SizedBox(height: 12),
          Text(
            provider.translate('kpi_cycle_title'),
            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: textColor),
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
                  onSelected: (_) => setState(() {
                    _draftConfig = draft.copyWith(evaluationCycle: c.$1);
                  }),
                ),
            ],
          ),
          const Divider(height: 24),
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
                  onSelected: (_) => setState(() {
                    _draftConfig = draft.copyWith(
                      presetKey: p.$1,
                      criteria: KpiConfig.presetCriteria(p.$1),
                    );
                  }),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: draft.criteria
                .map((c) => Chip(label: Text(c.labelFor(lang), style: const TextStyle(fontSize: 12))))
                .toList(),
          ),
          const Divider(height: 28),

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
          buildWeightSlider(provider.translate('kpi_attendance_rate'), draft.attendanceWeight,
              (v) => setState(() => _draftConfig = draft.copyWith(attendanceWeight: v))),
          buildWeightSlider(provider.translate('kpi_hours_score'), draft.hoursWeight,
              (v) => setState(() => _draftConfig = draft.copyWith(hoursWeight: v))),
          buildWeightSlider(provider.translate('kpi_discipline_score'), draft.disciplineWeight,
              (v) => setState(() => _draftConfig = draft.copyWith(disciplineWeight: v))),
          buildWeightSlider(provider.translate('kpi_compliance_score'), draft.complianceWeight,
              (v) => setState(() => _draftConfig = draft.copyWith(complianceWeight: v))),
          buildWeightSlider(provider.translate('kpi_supervisor_score'), draft.supervisorWeight,
              (v) => setState(() => _draftConfig = draft.copyWith(supervisorWeight: v))),

          const Divider(height: 28),
          Text(
            provider.translate('kpi_bonus_rules_title'),
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: textColor),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 16,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<double>(
                  initialValue: draft.bonusAPlusPercent,
                  decoration: const InputDecoration(labelText: 'Grade A+ (>=92%)', border: OutlineInputBorder()),
                  items: const [0, 5, 10, 15, 20, 25]
                      .map((v) => DropdownMenuItem(value: v.toDouble(), child: Text('$v%')))
                      .toList(),
                  onChanged: (v) => setState(() => _draftConfig = draft.copyWith(bonusAPlusPercent: v ?? 10)),
                ),
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<double>(
                  initialValue: draft.bonusAPercent,
                  decoration: const InputDecoration(labelText: 'Grade A (>=85%)', border: OutlineInputBorder()),
                  items: const [0, 5, 10, 15, 20]
                      .map((v) => DropdownMenuItem(value: v.toDouble(), child: Text('$v%')))
                      .toList(),
                  onChanged: (v) => setState(() => _draftConfig = draft.copyWith(bonusAPercent: v ?? 5)),
                ),
              ),
              SizedBox(
                width: 150,
                child: DropdownButtonFormField<double>(
                  initialValue: draft.bonusBPercent,
                  decoration: const InputDecoration(labelText: 'Grade B (>=75%)', border: OutlineInputBorder()),
                  items: const [0, 2, 5, 10]
                      .map((v) => DropdownMenuItem(value: v.toDouble(), child: Text('$v%')))
                      .toList(),
                  onChanged: (v) => setState(() => _draftConfig = draft.copyWith(bonusBPercent: v ?? 0)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () async {
              await provider.saveKpiConfig(draft);
              if (mounted) {
                AppSnackBar.success(
                  ScaffoldMessenger.of(context),
                  provider.translate('kpi_config_saved'),
                );
              }
            },
            icon: const Icon(Icons.save_rounded),
            label: Text(provider.translate('save')),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF0EA5E9),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          ),
        ],
      ),
    );
  }
}
