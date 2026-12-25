import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/hr_models.dart';
import '../models/kpi_models.dart';
import '../providers/attendance_provider.dart';
import '../utils/app_snackbar.dart';
import '../widgets/avatar_image_helper.dart';

/// Opens a lightweight qualitative KPI evaluation sheet/dialog for [employee].
/// Reused by both Mobile SupervisorEvaluationScreen and Web/Windows HrKpiDashboardTab.
Future<bool> showKpiEvaluationDialog({
  required BuildContext context,
  required AttendanceProvider provider,
  required CompanyEmployee employee,
  required DateTime month,
}) async {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final lang = provider.currentLanguage;
  final config = provider.kpiConfig;
  final existing = provider.getKpiEvaluationFor(employee.id, month);
  final yearMonth = KpiConfig.periodKeyFor(month, config.evaluationCycle);

  final Map<String, int> ratings = {
    for (final c in config.criteria)
      c.id: (existing?.ratings[c.id] ?? 4).clamp(1, 5),
  };

  final strengthsCtrl = TextEditingController(text: existing?.strengths ?? '');
  final improvementsCtrl =
      TextEditingController(text: existing?.improvements ?? '');
  final commentCtrl = TextEditingController(text: existing?.comment ?? '');
  bool saving = false;

  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (dialogCtx, setModalState) {
          final overallPct = KpiEvaluation.computeOverallPercent(ratings);
          final grade = KpiCalculator.gradeForScore(overallPct);
          final gradeColor = _kpiGradeColor(grade);
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final subColor = isDark ? Colors.white60 : const Color(0xFF64748B);
          final cardBg = isDark
              ? const Color(0xFF1E293B)
              : const Color(0xFFF8FAFC);

          return AlertDialog(
            backgroundColor:
                isDark ? const Color(0xFF0F172A) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            title: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: const Color(0xFF0EA5E9).withValues(alpha: 0.15),
                  backgroundImage: getAvatarProvider(employee.avatarUrl),
                  child: getAvatarProvider(employee.avatarUrl) == null
                      ? Text(
                          employee.name.isNotEmpty
                              ? employee.name.characters.first.toUpperCase()
                              : '?',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF0EA5E9),
                          ),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        employee.name,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: textColor,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        '${employee.position.isNotEmpty ? "${employee.position} • " : ""}${KpiConfig.periodLabelFor(month, config.evaluationCycle)}',
                        style: TextStyle(fontSize: 12, color: subColor),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: gradeColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: gradeColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    '${overallPct.toStringAsFixed(0)}%',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: gradeColor,
                    ),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: 520,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ...config.criteria.map((c) {
                      final currentVal = ratings[c.id] ?? 4;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: cardBg,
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
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    c.labelFor(lang),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: textColor,
                                    ),
                                  ),
                                ),
                                Text(
                                  '$currentVal / 5',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0EA5E9),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: List.generate(5, (idx) {
                                final score = idx + 1;
                                final selected = score <= currentVal;
                                return Expanded(
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(8),
                                    onTap: () => setModalState(
                                      () => ratings[c.id] = score,
                                    ),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 4,
                                      ),
                                      child: Icon(
                                        selected
                                            ? Icons.star_rounded
                                            : Icons.star_outline_rounded,
                                        color: selected
                                            ? const Color(0xFFF59E0B)
                                            : (isDark
                                                ? Colors.white24
                                                : const Color(0xFFCBD5E1)),
                                        size: 30,
                                      ),
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      );
                    }),
                    const SizedBox(height: 6),
                    TextField(
                      controller: strengthsCtrl,
                      maxLines: 2,
                      style: TextStyle(fontSize: 13, color: textColor),
                      decoration: InputDecoration(
                        labelText: provider.translate('kpi_strengths'),
                        labelStyle: TextStyle(fontSize: 12, color: subColor),
                        filled: true,
                        fillColor: cardBg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: improvementsCtrl,
                      maxLines: 2,
                      style: TextStyle(fontSize: 13, color: textColor),
                      decoration: InputDecoration(
                        labelText: provider.translate('kpi_improvements'),
                        labelStyle: TextStyle(fontSize: 12, color: subColor),
                        filled: true,
                        fillColor: cardBg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: commentCtrl,
                      maxLines: 2,
                      style: TextStyle(fontSize: 13, color: textColor),
                      decoration: InputDecoration(
                        labelText: provider.translate('kpi_comment'),
                        labelStyle: TextStyle(fontSize: 12, color: subColor),
                        filled: true,
                        fillColor: cardBg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide.none,
                        ),
                        contentPadding: const EdgeInsets.all(12),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: saving ? null : () => Navigator.pop(dialogCtx, false),
                child: Text(provider.translate('cancel')),
              ),
              ElevatedButton.icon(
                onPressed: saving
                    ? null
                    : () async {
                        setModalState(() => saving = true);
                        final evaluator = provider.currentEmployee;
                        final eval = KpiEvaluation(
                          id: KpiEvaluation.buildDocId(
                            provider.currentCompanyCode,
                            yearMonth,
                            employee.id,
                          ),
                          companyCode: provider.currentCompanyCode,
                          yearMonth: yearMonth,
                          employeeId: employee.id,
                          structureId: employee.structureId ?? '',
                          evaluatorId: evaluator?.id ?? provider.employeeId,
                          evaluatorName: evaluator?.name ?? provider.userName,
                          ratings: Map<String, int>.from(ratings),
                          overallRating:
                              KpiEvaluation.computeOverallPercent(ratings),
                          strengths: strengthsCtrl.text.trim(),
                          improvements: improvementsCtrl.text.trim(),
                          comment: commentCtrl.text.trim(),
                        );
                        await provider.saveKpiEvaluation(eval);
                        if (dialogCtx.mounted) {
                          Navigator.pop(dialogCtx, true);
                        }
                      },
                icon: const Icon(Icons.check_rounded, size: 18),
                label: Text(provider.translate('kpi_save_eval')),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF0EA5E9),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ],
          );
        },
      );
    },
  );

  strengthsCtrl.dispose();
  improvementsCtrl.dispose();
  commentCtrl.dispose();

  if (result == true && context.mounted) {
    AppSnackBar.success(
      ScaffoldMessenger.of(context),
      provider.translate('kpi_eval_saved'),
    );
    return true;
  }
  return false;
}

Color _kpiGradeColor(String grade) {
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

/// Lightweight Mobile-friendly screen for Supervisors to evaluate their team members.
/// Intentionally keeps zero PDF/Excel/chart dependencies so the mobile app stays fast and lean.
class SupervisorEvaluationScreen extends StatefulWidget {
  const SupervisorEvaluationScreen({super.key});

  @override
  State<SupervisorEvaluationScreen> createState() =>
      _SupervisorEvaluationScreenState();
}

class _SupervisorEvaluationScreenState
    extends State<SupervisorEvaluationScreen> {
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month);
  final TextEditingController _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  List<CompanyEmployee> _teamMembers(AttendanceProvider provider) {
    final current = provider.currentEmployee;
    final bool isHrOrAdmin = provider.isSuperAdmin || provider.isHRManager;
    final List<CompanyEmployee> raw;
    if (isHrOrAdmin) {
      raw = provider.employees
          .where((e) => !AttendanceProvider.isSystemAdminAccount(e) && !e.disabled)
          .toList();
    } else if (current != null) {
      final supervisedStructIds = provider.structures
          .where((s) => s.supervisorId == current.id)
          .map((s) => s.id)
          .toSet();
      if (supervisedStructIds.isNotEmpty) {
        raw = provider.employees
            .where((e) =>
                e.id != current.id &&
                !e.disabled &&
                !AttendanceProvider.isSystemAdminAccount(e) &&
                e.structureId != null &&
                supervisedStructIds.contains(e.structureId))
            .toList();
      } else {
        raw = provider
            .getSubordinates(current)
            .where((e) => !e.disabled && !AttendanceProvider.isSystemAdminAccount(e))
            .toList();
      }
    } else {
      raw = [];
    }

    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? raw
        : raw
            .where((e) =>
                e.name.toLowerCase().contains(q) ||
                e.position.toLowerCase().contains(q) ||
                e.id.toLowerCase().contains(q))
            .toList();
    filtered.sort(CompanyEmployee.compareById);
    return filtered;
  }

  void _shiftMonth(int delta) {
    final cycle = Provider.of<AttendanceProvider>(context, listen: false)
        .kpiConfig
        .evaluationCycle;
    setState(() {
      _selectedMonth = KpiConfig.shiftAnchor(_selectedMonth, cycle, delta);
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
    final subColor = isDark ? Colors.white60 : const Color(0xFF64748B);
    final cardColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final bgColor = isDark ? const Color(0xFF0B1120) : const Color(0xFFF1F5F9);
    final structMap = {for (final s in provider.structures) s.id: s.name};

    final team = _teamMembers(provider);
    final evaluatedCount = team
        .where((e) => provider.getKpiEvaluationFor(e.id, _selectedMonth) != null)
        .length;
    final progress = team.isEmpty ? 0.0 : evaluatedCount / team.length;

    return Scaffold(
      backgroundColor: bgColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              provider.translate('supervisor_evaluation'),
              style: TextStyle(
                color: textColor,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            Text(
              provider.translate('supervisor_eval_subtitle'),
              style: TextStyle(color: subColor, fontSize: 11.5),
            ),
          ],
        ),
        iconTheme: IconThemeData(color: textColor),
      ),
      body: Column(
        children: [
          // Month selector + progress card
          Container(
            margin: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: cardColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? Colors.white10 : const Color(0xFFE2E8F0),
              ),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    IconButton(
                      onPressed: () => _shiftMonth(-1),
                      icon: const Icon(Icons.chevron_left_rounded),
                      color: textColor,
                    ),
                    Text(
                      KpiConfig.periodLabelFor(_selectedMonth, provider.kpiConfig.evaluationCycle),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                    IconButton(
                      onPressed: () => _shiftMonth(1),
                      icon: const Icon(Icons.chevron_right_rounded),
                      color: textColor,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '${provider.translate('kpi_evaluated')}: $evaluatedCount / ${team.length}',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: subColor,
                      ),
                    ),
                    Text(
                      '${(progress * 100).round()}%',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF0EA5E9),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    backgroundColor:
                        isDark ? Colors.white10 : const Color(0xFFE2E8F0),
                    valueColor: const AlwaysStoppedAnimation<Color>(
                      Color(0xFF0EA5E9),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Search input
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (_) => setState(() {}),
              style: TextStyle(color: textColor, fontSize: 14),
              decoration: InputDecoration(
                hintText: provider.translate('search'),
                hintStyle: TextStyle(color: subColor),
                prefixIcon: Icon(Icons.search_rounded, color: subColor),
                filled: true,
                fillColor: cardColor,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                  ),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(
                    color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                  ),
                ),
              ),
            ),
          ),

          // Team list
          Expanded(
            child: team.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.group_off_outlined,
                            size: 48,
                            color: subColor,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            provider.translate('kpi_no_subordinates'),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: subColor, fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    itemCount: team.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (ctx, i) {
                      final emp = team[i];
                      final eval =
                          provider.getKpiEvaluationFor(emp.id, _selectedMonth);
                      final isDone = eval != null;
                      final structName = emp.structureId != null
                          ? (structMap[emp.structureId!] ?? '')
                          : '';
                      final scoreColor = isDone
                          ? _kpiGradeColor(
                              KpiCalculator.gradeForScore(eval.overallRating),
                            )
                          : const Color(0xFFF59E0B);

                      return InkWell(
                        borderRadius: BorderRadius.circular(16),
                        onTap: () async {
                          await showKpiEvaluationDialog(
                            context: context,
                            provider: provider,
                            employee: emp,
                            month: _selectedMonth,
                          );
                          if (mounted) setState(() {});
                        },
                        child: Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: cardColor,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDone
                                  ? scoreColor.withValues(alpha: 0.35)
                                  : (isDark
                                      ? Colors.white10
                                      : const Color(0xFFE2E8F0)),
                            ),
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: const Color(0xFF0EA5E9)
                                    .withValues(alpha: 0.14),
                                backgroundImage:
                                    getAvatarProvider(emp.avatarUrl),
                                child: getAvatarProvider(emp.avatarUrl) == null
                                    ? Text(
                                        emp.name.isNotEmpty
                                            ? emp.name.characters.first
                                                .toUpperCase()
                                            : '?',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF0EA5E9),
                                        ),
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
                                        color: textColor,
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14.5,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      [
                                        if (emp.position.isNotEmpty) emp.position,
                                        if (structName.isNotEmpty) structName,
                                      ].join(' • '),
                                      style: TextStyle(
                                        color: subColor,
                                        fontSize: 12,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: scoreColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  isDone
                                      ? '${eval.overallRating.toStringAsFixed(0)}%'
                                      : provider.translate('kpi_evaluate_btn'),
                                  style: TextStyle(
                                    color: scoreColor,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 12,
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
      ),
    );
  }
}
