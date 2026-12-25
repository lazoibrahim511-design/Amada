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
          final bodyBg = isDark ? const Color(0xFF141E30) : Colors.white;
          final headerBg =
              isDark ? const Color(0xFF0F172A) : const Color(0xFF1E293B);
          final cardBg = isDark
              ? Colors.white.withValues(alpha: 0.04)
              : const Color(0xFFF8FAFC);
          final borderColor = isDark
              ? Colors.white.withValues(alpha: 0.09)
              : const Color(0xFFE2E8F0);
          final textColor = isDark ? Colors.white : const Color(0xFF0F172A);
          final subColor = isDark ? Colors.white60 : const Color(0xFF64748B);
          final avatarImg = getAvatarProvider(employee.avatarUrl);

          InputDecoration fieldDeco(String label, IconData icon) =>
              InputDecoration(
                labelText: label,
                labelStyle: TextStyle(fontSize: 12.5, color: subColor),
                prefixIcon: Icon(icon, size: 17, color: subColor),
                filled: true,
                fillColor: cardBg,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide(color: borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide: BorderSide(color: borderColor),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(9),
                  borderSide:
                      const BorderSide(color: Color(0xFF2563EB), width: 1.4),
                ),
              );

          return Dialog(
            backgroundColor: bodyBg,
            elevation: 16,
            insetPadding:
                const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: borderColor, width: 1.1),
            ),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Executive Dark Header Bar (matching HR tables & dialogs)
                  Container(
                    color: headerBg,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 21,
                          backgroundColor:
                              const Color(0xFF2563EB).withValues(alpha: 0.25),
                          backgroundImage: avatarImg,
                          child: avatarImg == null
                              ? Text(
                                  employee.name.isNotEmpty
                                      ? employee.name.characters.first
                                          .toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    color: Colors.white,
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
                                style: const TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${employee.position.isNotEmpty ? "${employee.position} • " : ""}${KpiConfig.periodLabelFor(month, config.evaluationCycle)}${employee.startDate.trim().isNotEmpty ? " • ${employee.startDate.trim().split('T').first}" : ""}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Colors.white70,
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
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: gradeColor.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: gradeColor.withValues(alpha: 0.55),
                            ),
                          ),
                          child: Text(
                            '${overallPct.toStringAsFixed(0)}% • $grade',
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 12.5,
                              color: gradeColor == const Color(0xFF2563EB)
                                  ? const Color(0xFF93C5FD)
                                  : gradeColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        IconButton(
                          onPressed: saving
                              ? null
                              : () => Navigator.pop(dialogCtx, false),
                          icon: const Icon(
                            Icons.close_rounded,
                            color: Colors.white70,
                            size: 20,
                          ),
                          constraints: const BoxConstraints(
                            minWidth: 32,
                            minHeight: 32,
                          ),
                          padding: EdgeInsets.zero,
                        ),
                      ],
                    ),
                  ),

                  // Compact Scrollable Body
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 14, 18, 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Criteria Rating Card (clean horizontal rows, no clutter)
                          Container(
                            decoration: BoxDecoration(
                              color: cardBg,
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(color: borderColor),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: List.generate(
                                config.criteria.length,
                                (ci) {
                                  final c = config.criteria[ci];
                                  final currentVal = ratings[c.id] ?? 4;
                                  final isLast =
                                      ci == config.criteria.length - 1;
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      border: isLast
                                          ? null
                                          : Border(
                                              bottom: BorderSide(
                                                color: borderColor,
                                                width: 0.7,
                                              ),
                                            ),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            c.labelFor(lang),
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: textColor,
                                            ),
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: List.generate(5, (idx) {
                                            final score = idx + 1;
                                            final selected =
                                                score <= currentVal;
                                            return InkWell(
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                              onTap: () => setModalState(
                                                () => ratings[c.id] = score,
                                              ),
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 2,
                                                  vertical: 3,
                                                ),
                                                child: Icon(
                                                  selected
                                                      ? Icons.star_rounded
                                                      : Icons
                                                          .star_outline_rounded,
                                                  color: selected
                                                      ? const Color(0xFFF59E0B)
                                                      : (isDark
                                                          ? Colors.white24
                                                          : const Color(
                                                              0xFFCBD5E1)),
                                                  size: 24,
                                                ),
                                              ),
                                            );
                                          }),
                                        ),
                                        const SizedBox(width: 8),
                                        Container(
                                          width: 40,
                                          alignment: Alignment.center,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF2563EB)
                                                .withValues(alpha: 0.12),
                                            borderRadius:
                                                BorderRadius.circular(6),
                                          ),
                                          child: Text(
                                            '$currentVal/5',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              fontWeight: FontWeight.w800,
                                              color: isDark
                                                  ? const Color(0xFF93C5FD)
                                                  : const Color(0xFF1D4ED8),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // Compact Feedback Fields
                          TextField(
                            controller: strengthsCtrl,
                            maxLines: 2,
                            minLines: 1,
                            style: TextStyle(fontSize: 13, color: textColor),
                            decoration: fieldDeco(
                              provider.translate('kpi_strengths'),
                              Icons.thumb_up_alt_outlined,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: improvementsCtrl,
                            maxLines: 2,
                            minLines: 1,
                            style: TextStyle(fontSize: 13, color: textColor),
                            decoration: fieldDeco(
                              provider.translate('kpi_improvements'),
                              Icons.trending_up_rounded,
                            ),
                          ),
                          const SizedBox(height: 10),
                          TextField(
                            controller: commentCtrl,
                            maxLines: 2,
                            minLines: 1,
                            style: TextStyle(fontSize: 13, color: textColor),
                            decoration: fieldDeco(
                              provider.translate('kpi_comment'),
                              Icons.notes_rounded,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Footer Actions Bar (matching HR modal styling)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A).withValues(alpha: 0.6)
                          : const Color(0xFFF8FAFC),
                      border: Border(top: BorderSide(color: borderColor)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: saving
                              ? null
                              : () => Navigator.pop(dialogCtx, false),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: subColor,
                            side: BorderSide(color: borderColor),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
                          ),
                          child: Text(
                            provider.translate('cancel'),
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 10),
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
                                    evaluatorId:
                                        evaluator?.id ?? provider.employeeId,
                                    evaluatorName:
                                        evaluator?.name ?? provider.userName,
                                    ratings: Map<String, int>.from(ratings),
                                    overallRating:
                                        KpiEvaluation.computeOverallPercent(
                                      ratings,
                                    ),
                                    strengths: strengthsCtrl.text.trim(),
                                    improvements: improvementsCtrl.text.trim(),
                                    comment: commentCtrl.text.trim(),
                                  );
                                  await provider.saveKpiEvaluation(eval);
                                  if (dialogCtx.mounted) {
                                    Navigator.pop(dialogCtx, true);
                                  }
                                },
                          icon: const Icon(Icons.check_rounded, size: 17),
                          label: Text(
                            provider.translate('kpi_save_eval'),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 10,
                            ),
                            minimumSize: const Size(0, 40),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9),
                            ),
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
      return const Color(0xFF2563EB);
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

    final periodMonths = KpiConfig.monthsInPeriod(
      _selectedMonth,
      provider.kpiConfig.evaluationCycle,
    );
    final periodStart = DateTime(
      periodMonths.first.year,
      periodMonths.first.month,
      1,
    );
    final periodEnd = DateTime(
      periodMonths.last.year,
      periodMonths.last.month + 1,
      0,
    );

    final inPeriod = raw.where((e) {
      final s = KpiCalculator.parseFlexibleDate(e.startDate);
      if (s != null && s.isAfter(periodEnd)) return false;
      final end = KpiCalculator.parseFlexibleDate(e.endDate);
      if (end != null && end.isBefore(periodStart)) return false;
      return true;
    }).toList();

    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? inPeriod
        : inPeriod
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
