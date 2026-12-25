import 'package:intl/intl.dart';
import 'employee_info_report_columns.dart';
import 'hr_models.dart';

/// A single qualitative rating criterion evaluated by a supervisor (1..5 stars).
class KpiCriterion {
  final String id;
  final String labelEn;
  final String labelAr;
  final String labelKu;

  const KpiCriterion({
    required this.id,
    required this.labelEn,
    required this.labelAr,
    required this.labelKu,
  });

  String labelFor(String lang) {
    if (lang == 'ku') return labelKu.isNotEmpty ? labelKu : labelEn;
    if (lang == 'ar') return labelAr.isNotEmpty ? labelAr : labelEn;
    return labelEn;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'labelEn': labelEn,
        'labelAr': labelAr,
        'labelKu': labelKu,
      };

  factory KpiCriterion.fromMap(Map<String, dynamic> map) {
    return KpiCriterion(
      id: (map['id'] ?? '').toString(),
      labelEn: (map['labelEn'] ?? '').toString(),
      labelAr: (map['labelAr'] ?? '').toString(),
      labelKu: (map['labelKu'] ?? '').toString(),
    );
  }
}

/// Company-scoped KPI weights, sector criteria template, and bonus suggestions.
class KpiConfig {
  final String companyCode;
  final String presetKey; // 'general' | 'energy' | 'sales' | 'healthcare'
  final String evaluationCycle; // 'monthly' | 'quarterly' | 'annual'
  final double attendanceWeight; // Default 25% (attendance rate + punctuality)
  final double hoursWeight; // Default 20% (worked hours / required hours)
  final double disciplineWeight; // Default 10% (low penalties / late / early exit)
  final double complianceWeight; // Default 5% (docs, expiry, Face ID, insurance)
  final double supervisorWeight; // Default 40% (supervisor qualitative eval)
  final double bonusAPlusPercent; // >= 92 -> suggested % of basic salary
  final double bonusAPercent; // >= 85
  final double bonusBPercent; // >= 75
  final double alertOvertimeRatioPercent; // Warn dept when OT / actual > threshold
  final double alertLowScoreThreshold; // Flag employee needing attention
  final List<KpiCriterion> criteria;
  final DateTime updatedAt;

  KpiConfig({
    required this.companyCode,
    this.presetKey = 'general',
    this.evaluationCycle = 'monthly',
    this.attendanceWeight = 25,
    this.hoursWeight = 20,
    this.disciplineWeight = 10,
    this.complianceWeight = 5,
    this.supervisorWeight = 40,
    this.bonusAPlusPercent = 10,
    this.bonusAPercent = 5,
    this.bonusBPercent = 0,
    this.alertOvertimeRatioPercent = 20,
    this.alertLowScoreThreshold = 65,
    List<KpiCriterion>? criteria,
    DateTime? updatedAt,
  })  : criteria = criteria ?? presetCriteria(presetKey),
        updatedAt = updatedAt ?? DateTime.now();

  double get totalAutoWeight =>
      attendanceWeight + hoursWeight + disciplineWeight + complianceWeight;

  double get totalWeight => totalAutoWeight + supervisorWeight;

  static List<KpiCriterion> presetCriteria(String presetKey) {
    switch (presetKey) {
      case 'energy':
        return const [
          KpiCriterion(
            id: 'hse_safety',
            labelEn: 'HSE & Safety Compliance',
            labelAr: 'الالتزام بالسلامة والصحة والبيئة (HSE)',
            labelKu: 'پابەندبوون بە سەلامەتی و تەندروستی (HSE)',
          ),
          KpiCriterion(
            id: 'shift_handover',
            labelEn: 'Shift Handover & Discipline',
            labelAr: 'تسليم الشفت والانضباط',
            labelKu: 'ڕادەستکردنی شەفت و ڕێکوپێکی',
          ),
          KpiCriterion(
            id: 'equipment_care',
            labelEn: 'Equipment Care & Reliability',
            labelAr: 'الحفاظ على المعدات والاعتمادية',
            labelKu: 'پاراستنی ئامێرەکان و متمانەپێکراوی',
          ),
          KpiCriterion(
            id: 'site_teamwork',
            labelEn: 'Teamwork on Site',
            labelAr: 'العمل الجماعي في الموقع',
            labelKu: 'کارکردن بە تیم لە شوێنی کار',
          ),
          KpiCriterion(
            id: 'incident_reporting',
            labelEn: 'Responsibility & Reporting',
            labelAr: 'تحمل المسؤولية والتقارير',
            labelKu: 'بەرپرسیارێتی و ڕاپۆرتدان',
          ),
        ];
      case 'sales':
        return const [
          KpiCriterion(
            id: 'sales_target',
            labelEn: 'Sales Target Achievement',
            labelAr: 'تحقيق هدف المبيعات',
            labelKu: 'گەیشتن بە ئامانجی فرۆشتن',
          ),
          KpiCriterion(
            id: 'customer_satisfaction',
            labelEn: 'Customer Satisfaction',
            labelAr: 'رضا العملاء',
            labelKu: 'ڕەزامەندیی کڕیاران',
          ),
          KpiCriterion(
            id: 'follow_up',
            labelEn: 'Follow-up & Pipeline',
            labelAr: 'المتابعة وتنظيم العملاء',
            labelKu: 'بەدواداچوون و ڕێکخستنی کڕیار',
          ),
          KpiCriterion(
            id: 'market_knowledge',
            labelEn: 'Product & Market Knowledge',
            labelAr: 'معرفة المنتج والسوق',
            labelKu: 'شارەزایی لە بەرهەم و بازاڕ',
          ),
          KpiCriterion(
            id: 'team_reporting',
            labelEn: 'Teamwork & Daily Reporting',
            labelAr: 'العمل الجماعي والتقارير اليومية',
            labelKu: 'کارکردن بە تیم و ڕاپۆرتی ڕۆژانە',
          ),
        ];
      case 'healthcare':
        return const [
          KpiCriterion(
            id: 'patient_care',
            labelEn: 'Patient / Client Care',
            labelAr: 'رعاية المرضى والعملاء',
            labelKu: 'چاودێریی نەخۆش و سەردانکەر',
          ),
          KpiCriterion(
            id: 'hygiene_protocol',
            labelEn: 'Hygiene & Protocol Compliance',
            labelAr: 'الالتزام بالنظافة والبروتوكولات',
            labelKu: 'پابەندبوون بە پاکوخاوێنی و ڕێنمایی',
          ),
          KpiCriterion(
            id: 'accuracy_docs',
            labelEn: 'Accuracy & Documentation',
            labelAr: 'الدقة والتوثيق',
            labelKu: 'وردی و تۆمارکردنی زانیاری',
          ),
          KpiCriterion(
            id: 'empathy_comm',
            labelEn: 'Communication & Empathy',
            labelAr: 'التواصل وحسن التعامل',
            labelKu: 'پەیوەندیکردن و هەڵسوکەوتی باش',
          ),
          KpiCriterion(
            id: 'team_coord',
            labelEn: 'Team Coordination',
            labelAr: 'التنسيق مع الفريق',
            labelKu: 'هاوئاهەنگی لەگەڵ تیم',
          ),
        ];
      case 'general':
      default:
        return const [
          KpiCriterion(
            id: 'work_quality',
            labelEn: 'Quality of Work',
            labelAr: 'جودة العمل',
            labelKu: 'کوالیتی و وردیی کار',
          ),
          KpiCriterion(
            id: 'teamwork',
            labelEn: 'Teamwork & Cooperation',
            labelAr: 'العمل الجماعي والتعاون',
            labelKu: 'کارکردن بە تیم و هاوکاری',
          ),
          KpiCriterion(
            id: 'initiative',
            labelEn: 'Initiative & Responsibility',
            labelAr: 'المبادرة والمسؤولية',
            labelKu: 'دەستپێشخەری و بەرپرسیارێتی',
          ),
          KpiCriterion(
            id: 'communication',
            labelEn: 'Communication',
            labelAr: 'التواصل',
            labelKu: 'پەیوەندیکردن و تێگەیشتن',
          ),
          KpiCriterion(
            id: 'time_management',
            labelEn: 'Time Management',
            labelAr: 'إدارة الوقت',
            labelKu: 'بەڕێوەبردنی کات و شەفت',
          ),
        ];
    }
  }

  static KpiConfig defaults(String companyCode) => KpiConfig(
        companyCode: companyCode.trim().toLowerCase(),
      );

  static String periodKeyFor(DateTime anchor, String cycle) {
    switch (cycle) {
      case 'quarterly':
        final q = ((anchor.month - 1) ~/ 3) + 1;
        return '${anchor.year}-Q$q';
      case 'annual':
        return '${anchor.year}';
      case 'monthly':
      default:
        return DateFormat('yyyy-MM').format(anchor);
    }
  }

  static String periodLabelFor(DateTime anchor, String cycle) {
    switch (cycle) {
      case 'quarterly':
        final q = ((anchor.month - 1) ~/ 3) + 1;
        return 'Q$q ${anchor.year}';
      case 'annual':
        return '${anchor.year}';
      case 'monthly':
      default:
        return DateFormat('MMMM yyyy').format(anchor);
    }
  }

  static DateTime shiftAnchor(DateTime anchor, String cycle, int delta) {
    switch (cycle) {
      case 'quarterly':
        return DateTime(anchor.year, anchor.month + (delta * 3), 1);
      case 'annual':
        return DateTime(anchor.year + delta, 1, 1);
      case 'monthly':
      default:
        return DateTime(anchor.year, anchor.month + delta, 1);
    }
  }

  static List<DateTime> monthsInPeriod(DateTime anchor, String cycle) {
    switch (cycle) {
      case 'quarterly':
        final qStartMonth = (((anchor.month - 1) ~/ 3) * 3) + 1;
        return List.generate(3, (i) => DateTime(anchor.year, qStartMonth + i, 1));
      case 'annual':
        return List.generate(12, (i) => DateTime(anchor.year, i + 1, 1));
      case 'monthly':
      default:
        return [DateTime(anchor.year, anchor.month, 1)];
    }
  }

  KpiConfig copyWith({
    String? companyCode,
    String? presetKey,
    String? evaluationCycle,
    double? attendanceWeight,
    double? hoursWeight,
    double? disciplineWeight,
    double? complianceWeight,
    double? supervisorWeight,
    double? bonusAPlusPercent,
    double? bonusAPercent,
    double? bonusBPercent,
    double? alertOvertimeRatioPercent,
    double? alertLowScoreThreshold,
    List<KpiCriterion>? criteria,
    DateTime? updatedAt,
  }) {
    return KpiConfig(
      companyCode: companyCode ?? this.companyCode,
      presetKey: presetKey ?? this.presetKey,
      evaluationCycle: evaluationCycle ?? this.evaluationCycle,
      attendanceWeight: attendanceWeight ?? this.attendanceWeight,
      hoursWeight: hoursWeight ?? this.hoursWeight,
      disciplineWeight: disciplineWeight ?? this.disciplineWeight,
      complianceWeight: complianceWeight ?? this.complianceWeight,
      supervisorWeight: supervisorWeight ?? this.supervisorWeight,
      bonusAPlusPercent: bonusAPlusPercent ?? this.bonusAPlusPercent,
      bonusAPercent: bonusAPercent ?? this.bonusAPercent,
      bonusBPercent: bonusBPercent ?? this.bonusBPercent,
      alertOvertimeRatioPercent:
          alertOvertimeRatioPercent ?? this.alertOvertimeRatioPercent,
      alertLowScoreThreshold:
          alertLowScoreThreshold ?? this.alertLowScoreThreshold,
      criteria: criteria ?? this.criteria,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'companyCode': companyCode.trim().toLowerCase(),
        'presetKey': presetKey,
        'evaluationCycle': evaluationCycle,
        'attendanceWeight': attendanceWeight,
        'hoursWeight': hoursWeight,
        'disciplineWeight': disciplineWeight,
        'complianceWeight': complianceWeight,
        'supervisorWeight': supervisorWeight,
        'bonusAPlusPercent': bonusAPlusPercent,
        'bonusAPercent': bonusAPercent,
        'bonusBPercent': bonusBPercent,
        'alertOvertimeRatioPercent': alertOvertimeRatioPercent,
        'alertLowScoreThreshold': alertLowScoreThreshold,
        'criteria': criteria.map((c) => c.toMap()).toList(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory KpiConfig.fromMap(Map<String, dynamic> map, [String? docId]) {
    double toD(dynamic v, double fb) =>
        v is num ? v.toDouble() : (double.tryParse(v?.toString() ?? '') ?? fb);
    final preset = (map['presetKey'] ?? 'general').toString();
    final rawCriteria = map['criteria'];
    List<KpiCriterion>? parsedCriteria;
    if (rawCriteria is List && rawCriteria.isNotEmpty) {
      parsedCriteria = rawCriteria
          .whereType<Map>()
          .map((m) => KpiCriterion.fromMap(Map<String, dynamic>.from(m)))
          .where((c) => c.id.isNotEmpty)
          .toList();
    }
    return KpiConfig(
      companyCode:
          (map['companyCode'] ?? docId ?? 'amada').toString().trim().toLowerCase(),
      presetKey: preset,
      evaluationCycle: (map['evaluationCycle'] ?? 'monthly').toString(),
      attendanceWeight: toD(map['attendanceWeight'], 25),
      hoursWeight: toD(map['hoursWeight'], 20),
      disciplineWeight: toD(map['disciplineWeight'], 10),
      complianceWeight: toD(map['complianceWeight'], 5),
      supervisorWeight: toD(map['supervisorWeight'], 40),
      bonusAPlusPercent: toD(map['bonusAPlusPercent'], 10),
      bonusAPercent: toD(map['bonusAPercent'], 5),
      bonusBPercent: toD(map['bonusBPercent'], 0),
      alertOvertimeRatioPercent: toD(map['alertOvertimeRatioPercent'], 20),
      alertLowScoreThreshold: toD(map['alertLowScoreThreshold'], 65),
      criteria: (parsedCriteria != null && parsedCriteria.isNotEmpty)
          ? parsedCriteria
          : presetCriteria(preset),
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

/// Qualitative evaluation submitted by a Supervisor or HR manager for one employee/month.
class KpiEvaluation {
  final String id;
  final String companyCode;
  final String yearMonth; // 'yyyy-MM'
  final String employeeId;
  final String structureId;
  final String evaluatorId;
  final String evaluatorName;
  final Map<String, int> ratings; // criterionId -> 1..5
  final double overallRating; // 0..100
  final String strengths;
  final String improvements;
  final String comment;
  final DateTime updatedAt;

  KpiEvaluation({
    required this.id,
    required this.companyCode,
    required this.yearMonth,
    required this.employeeId,
    this.structureId = '',
    required this.evaluatorId,
    required this.evaluatorName,
    required this.ratings,
    required this.overallRating,
    this.strengths = '',
    this.improvements = '',
    this.comment = '',
    DateTime? updatedAt,
  }) : updatedAt = updatedAt ?? DateTime.now();

  static String buildDocId(String companyCode, String yearMonth, String employeeId) {
    final c = companyCode.trim().toLowerCase().replaceAll(RegExp(r'\s+'), '_');
    final e = employeeId.trim().replaceAll('/', '_');
    return '${c}_${yearMonth}_$e';
  }

  static double computeOverallPercent(Map<String, int> ratings) {
    if (ratings.isEmpty) return 0.0;
    final values = ratings.values.where((v) => v > 0).map((v) => v.clamp(1, 5));
    if (values.isEmpty) return 0.0;
    final avg = values.reduce((a, b) => a + b) / values.length;
    return ((avg / 5.0) * 100.0).clamp(0.0, 100.0);
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'companyCode': companyCode.trim().toLowerCase(),
        'yearMonth': yearMonth,
        'employeeId': employeeId,
        'structureId': structureId,
        'evaluatorId': evaluatorId,
        'evaluatorName': evaluatorName,
        'ratings': ratings,
        'overallRating': overallRating,
        'strengths': strengths,
        'improvements': improvements,
        'comment': comment,
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory KpiEvaluation.fromMap(Map<String, dynamic> map, [String? docId]) {
    final rawRatings = map['ratings'];
    final parsedRatings = <String, int>{};
    if (rawRatings is Map) {
      rawRatings.forEach((k, v) {
        final iv = v is num ? v.round() : int.tryParse(v?.toString() ?? '');
        if (iv != null) parsedRatings[k.toString()] = iv.clamp(1, 5);
      });
    }
    final overallRaw = map['overallRating'];
    final overall = overallRaw is num
        ? overallRaw.toDouble()
        : (double.tryParse(overallRaw?.toString() ?? '') ??
            computeOverallPercent(parsedRatings));
    return KpiEvaluation(
      id: (map['id'] ?? docId ?? '').toString(),
      companyCode: (map['companyCode'] ?? 'amada').toString().trim().toLowerCase(),
      yearMonth: (map['yearMonth'] ?? '').toString(),
      employeeId: (map['employeeId'] ?? '').toString(),
      structureId: (map['structureId'] ?? '').toString(),
      evaluatorId: (map['evaluatorId'] ?? '').toString(),
      evaluatorName: (map['evaluatorName'] ?? '').toString(),
      ratings: parsedRatings,
      overallRating: overall.clamp(0.0, 100.0),
      strengths: (map['strengths'] ?? '').toString(),
      improvements: (map['improvements'] ?? '').toString(),
      comment: (map['comment'] ?? '').toString(),
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'].toString()) ?? DateTime.now()
          : DateTime.now(),
    );
  }
}

class KpiAlert {
  final String type; // 'doc_expiry' | 'doc_missing' | 'insurance_missing' | 'face_missing' | 'low_kpi' | 'high_delay' | 'high_absence'
  final String severity; // 'critical' | 'warning' | 'info'
  final String employeeId;
  final String employeeName;
  final String detail;

  const KpiAlert({
    required this.type,
    required this.severity,
    required this.employeeId,
    required this.employeeName,
    required this.detail,
  });
}

class EmployeeKpiScorecard {
  final CompanyEmployee employee;
  final String structureName;
  final String groupName;
  final String yearMonth;

  // Attendance & Hours Raw Metrics
  final int scheduledDays;
  final int presentDays;
  final int absentDays;
  final int leaveDays;
  final int delayCount;
  final int delayMinutes;
  final int earlyExitCount;
  final int earlyExitMinutes;
  final double penaltyDays;
  final double requiredHours;
  final double actualHours;
  final double deficitHours;
  final double overtimeHours;
  final double overtimeRatio; // %

  // Compliance Raw Metrics
  final int attachedDocsCount;
  final bool hasInsurance;
  final bool hasFaceId;

  // Component Scores (each 0..100)
  final double attendanceScore;
  final double hoursScore;
  final double disciplineScore;
  final double complianceScore;
  final double autoCompositeScore; // Weighted average of auto pillars (0..100)
  final double? supervisorScore; // Null when not yet evaluated
  final bool hasEvaluation;
  final KpiEvaluation? evaluation;

  // Final Result
  final double finalScore; // 0..100 (uses autoCompositeScore if eval pending)
  final String grade; // 'A+' | 'A' | 'B' | 'C' | 'D'
  final double suggestedBonusPercent;
  final double suggestedBonusAmount;
  final String suggestedBonusCurrency;
  final List<KpiAlert> alerts;

  const EmployeeKpiScorecard({
    required this.employee,
    required this.structureName,
    required this.groupName,
    required this.yearMonth,
    required this.scheduledDays,
    required this.presentDays,
    required this.absentDays,
    required this.leaveDays,
    required this.delayCount,
    required this.delayMinutes,
    required this.earlyExitCount,
    required this.earlyExitMinutes,
    required this.penaltyDays,
    required this.requiredHours,
    required this.actualHours,
    required this.deficitHours,
    required this.overtimeHours,
    required this.overtimeRatio,
    required this.attachedDocsCount,
    required this.hasInsurance,
    required this.hasFaceId,
    required this.attendanceScore,
    required this.hoursScore,
    required this.disciplineScore,
    required this.complianceScore,
    required this.autoCompositeScore,
    required this.supervisorScore,
    required this.hasEvaluation,
    required this.evaluation,
    required this.finalScore,
    required this.grade,
    required this.suggestedBonusPercent,
    required this.suggestedBonusAmount,
    required this.suggestedBonusCurrency,
    required this.alerts,
  });

  double get attendanceRate => scheduledDays <= 0
      ? 100.0
      : (((presentDays + leaveDays) / scheduledDays) * 100.0).clamp(0.0, 100.0);

  double get punctualityRate {
    final attended = presentDays <= 0 ? 0 : presentDays;
    if (attended == 0) return absentDays > 0 ? 0.0 : 100.0;
    final cleanDays = (attended - delayCount).clamp(0, attended);
    return ((cleanDays / attended) * 100.0).clamp(0.0, 100.0);
  }
}

class DepartmentKpiSummary {
  final String structureId;
  final String structureName;
  final int employeeCount;
  final int evaluatedCount;
  final double avgFinalScore;
  final double avgAutoScore;
  final double avgAttendanceRate;
  final double avgPunctualityRate;
  final double avgComplianceScore;
  final double totalOvertimeHours;
  final double totalActualHours;
  final double overtimeRatio;
  final int needsAttentionCount;
  final int alertsCount;

  const DepartmentKpiSummary({
    required this.structureId,
    required this.structureName,
    required this.employeeCount,
    required this.evaluatedCount,
    required this.avgFinalScore,
    required this.avgAutoScore,
    required this.avgAttendanceRate,
    required this.avgPunctualityRate,
    required this.avgComplianceScore,
    required this.totalOvertimeHours,
    required this.totalActualHours,
    required this.overtimeRatio,
    required this.needsAttentionCount,
    required this.alertsCount,
  });
}

/// Pure, unit-testable KPI calculation engine aligned with Kurdistan & Iraq HR rules.
class KpiCalculator {
  static String gradeForScore(double score) {
    if (score >= 92) return 'A+';
    if (score >= 85) return 'A';
    if (score >= 75) return 'B';
    if (score >= 65) return 'C';
    return 'D';
  }

  static double bonusPercentForGrade(String grade, KpiConfig config) {
    switch (grade) {
      case 'A+':
        return config.bonusAPlusPercent;
      case 'A':
        return config.bonusAPercent;
      case 'B':
        return config.bonusBPercent;
      default:
        return 0.0;
    }
  }

  static DateTime? parseFlexibleDate(String? raw) {
    if (raw == null) return null;
    final clean = raw.trim();
    if (clean.isEmpty) return null;
    final iso = DateTime.tryParse(clean);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);
    for (final fmt in const ['yyyy-MM-dd', 'dd/MM/yyyy', 'dd-MM-yyyy', 'MM/dd/yyyy']) {
      try {
        final d = DateFormat(fmt).parseStrict(clean);
        return DateTime(d.year, d.month, d.day);
      } catch (_) {}
    }
    return null;
  }

  static EmployeeKpiScorecard computeEmployeeScorecard({
    required CompanyEmployee employee,
    required String structureName,
    required String groupName,
    required DateTime month,
    required KpiConfig config,
    required int scheduledDays,
    required int presentDays,
    required int absentDays,
    required int leaveDays,
    required int delayCount,
    required int delayMinutes,
    required int earlyExitCount,
    required int earlyExitMinutes,
    required double penaltyDays,
    required double requiredHours,
    required double actualHours,
    required double deficitHours,
    required double overtimeHours,
    required double basicSalary,
    required String salaryCurrency,
    required bool hasInsurance,
    KpiEvaluation? evaluation,
    DateTime? referenceDate,
  }) {
    final now = referenceDate ?? DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yearMonth = DateFormat('yyyy-MM').format(month);

    // 1. Attendance & Punctuality Score (0..100)
    double attendanceRate;
    if (scheduledDays <= 0) {
      attendanceRate = 100.0;
    } else {
      attendanceRate =
          (((presentDays + leaveDays) / scheduledDays) * 100.0).clamp(0.0, 100.0);
    }
    final double punctualityPenalty =
        (delayCount * 3.0) + ((delayMinutes / 30.0) * 1.5) + (earlyExitCount * 2.5);
    final double punctualityScore = (100.0 - punctualityPenalty).clamp(0.0, 100.0);
    final double attendanceScore =
        ((attendanceRate * 0.65) + (punctualityScore * 0.35)).clamp(0.0, 100.0);

    // 2. Hours Fulfillment Score (0..100)
    final double hoursScore = requiredHours <= 0
        ? 100.0
        : ((actualHours / requiredHours) * 100.0).clamp(0.0, 100.0);

    // 3. Discipline Score (0..100)
    final double disciplinePenalty =
        (absentDays * 10.0) + (penaltyDays * 15.0) + (earlyExitCount * 3.0);
    final double disciplineScore = (100.0 - disciplinePenalty).clamp(0.0, 100.0);

    // 4. Compliance Score (0..100) — docs, expiry, Face ID, social security
    final attachedDocsCount = EmployeeInfoReportSchema.countAttachedDocs(employee);
    final hasFaceId = employee.faceEmbedding != null && employee.faceEmbedding!.isNotEmpty;
    double compliance = 0.0;
    // Docs up to 40 pts
    compliance += (attachedDocsCount.clamp(0, 3) / 3.0) * 40.0;
    // Face ID 20 pts
    if (hasFaceId) compliance += 20.0;
    // Social security insurance 25 pts
    if (hasInsurance) compliance += 25.0;
    // Valid (non-expired) documents 15 pts
    final alerts = <KpiAlert>[];
    bool hasExpiredDoc = false;

    void checkExpiry(String label, String? dateStr) {
      final exp = parseFlexibleDate(dateStr);
      if (exp == null) return;
      final daysLeft = exp.difference(today).inDays;
      if (daysLeft < 0) {
        hasExpiredDoc = true;
        alerts.add(
          KpiAlert(
            type: 'doc_expiry',
            severity: 'critical',
            employeeId: employee.id,
            employeeName: employee.name,
            detail: '$label expired (${DateFormat('yyyy-MM-dd').format(exp)})',
          ),
        );
      } else if (daysLeft <= 30) {
        alerts.add(
          KpiAlert(
            type: 'doc_expiry',
            severity: 'warning',
            employeeId: employee.id,
            employeeName: employee.name,
            detail: '$label expires in $daysLeft d (${DateFormat('yyyy-MM-dd').format(exp)})',
          ),
        );
      }
    }

    checkExpiry('Passport', employee.passportExpiryDate);
    checkExpiry('Residence Card', employee.residenceCardExpiryDate);
    if (!hasExpiredDoc) compliance += 15.0;
    final complianceScore = compliance.clamp(0.0, 100.0);

    if (attachedDocsCount < 3) {
      alerts.add(
        KpiAlert(
          type: 'doc_missing',
          severity: 'info',
          employeeId: employee.id,
          employeeName: employee.name,
          detail: 'Documents attached: $attachedDocsCount / 3',
        ),
      );
    }
    if (!hasInsurance) {
      alerts.add(
        KpiAlert(
          type: 'insurance_missing',
          severity: 'info',
          employeeId: employee.id,
          employeeName: employee.name,
          detail: 'Social Security not registered',
        ),
      );
    }
    if (!hasFaceId) {
      alerts.add(
        KpiAlert(
          type: 'face_missing',
          severity: 'info',
          employeeId: employee.id,
          employeeName: employee.name,
          detail: 'Face ID not enrolled',
        ),
      );
    }

    // Weighted Auto Composite Score (0..100)
    final double autoWeightSum = config.totalAutoWeight;
    final double autoCompositeScore = autoWeightSum <= 0
        ? attendanceScore
        : (((attendanceScore * config.attendanceWeight) +
                    (hoursScore * config.hoursWeight) +
                    (disciplineScore * config.disciplineWeight) +
                    (complianceScore * config.complianceWeight)) /
                autoWeightSum)
            .clamp(0.0, 100.0);

    // Final Weighted Score (0..100)
    final bool hasEval = evaluation != null;
    final double? supScore = hasEval ? evaluation.overallRating.clamp(0.0, 100.0) : null;
    final double totalW = config.totalWeight;
    final double finalScore;
    if (hasEval && totalW > 0) {
      finalScore = (((attendanceScore * config.attendanceWeight) +
                  (hoursScore * config.hoursWeight) +
                  (disciplineScore * config.disciplineWeight) +
                  (complianceScore * config.complianceWeight) +
                  (supScore! * config.supervisorWeight)) /
              totalW)
          .clamp(0.0, 100.0);
    } else {
      finalScore = autoCompositeScore;
    }

    if (finalScore < config.alertLowScoreThreshold) {
      alerts.add(
        KpiAlert(
          type: 'low_kpi',
          severity: 'critical',
          employeeId: employee.id,
          employeeName: employee.name,
          detail: 'KPI score ${finalScore.toStringAsFixed(1)}% (< ${config.alertLowScoreThreshold.toStringAsFixed(0)}%)',
        ),
      );
    }
    if (delayCount >= 3 || delayMinutes >= 90) {
      alerts.add(
        KpiAlert(
          type: 'high_delay',
          severity: 'warning',
          employeeId: employee.id,
          employeeName: employee.name,
          detail: 'Delays: $delayCount times ($delayMinutes min)',
        ),
      );
    }
    if (absentDays >= 2) {
      alerts.add(
        KpiAlert(
          type: 'high_absence',
          severity: 'warning',
          employeeId: employee.id,
          employeeName: employee.name,
          detail: 'Absences: $absentDays days',
        ),
      );
    }

    final grade = gradeForScore(finalScore);
    final bonusPct = bonusPercentForGrade(grade, config);
    final bonusAmount = (basicSalary > 0 && bonusPct > 0)
        ? (basicSalary * bonusPct / 100.0)
        : 0.0;
    final otRatio = actualHours <= 0 ? 0.0 : (overtimeHours / actualHours) * 100.0;

    return EmployeeKpiScorecard(
      employee: employee,
      structureName: structureName,
      groupName: groupName,
      yearMonth: yearMonth,
      scheduledDays: scheduledDays,
      presentDays: presentDays,
      absentDays: absentDays,
      leaveDays: leaveDays,
      delayCount: delayCount,
      delayMinutes: delayMinutes,
      earlyExitCount: earlyExitCount,
      earlyExitMinutes: earlyExitMinutes,
      penaltyDays: penaltyDays,
      requiredHours: requiredHours,
      actualHours: actualHours,
      deficitHours: deficitHours,
      overtimeHours: overtimeHours,
      overtimeRatio: otRatio,
      attachedDocsCount: attachedDocsCount,
      hasInsurance: hasInsurance,
      hasFaceId: hasFaceId,
      attendanceScore: attendanceScore,
      hoursScore: hoursScore,
      disciplineScore: disciplineScore,
      complianceScore: complianceScore,
      autoCompositeScore: autoCompositeScore,
      supervisorScore: supScore,
      hasEvaluation: hasEval,
      evaluation: evaluation,
      finalScore: finalScore,
      grade: grade,
      suggestedBonusPercent: bonusPct,
      suggestedBonusAmount: bonusAmount,
      suggestedBonusCurrency: salaryCurrency,
      alerts: alerts,
    );
  }

  static List<DepartmentKpiSummary> summarizeByDepartment(
    List<EmployeeKpiScorecard> scorecards,
    KpiConfig config,
  ) {
    final grouped = <String, List<EmployeeKpiScorecard>>{};
    final names = <String, String>{};
    for (final sc in scorecards) {
      final key = sc.employee.structureId?.isNotEmpty == true
          ? sc.employee.structureId!
          : '_unassigned';
      grouped.putIfAbsent(key, () => []).add(sc);
      names[key] = sc.structureName.isNotEmpty ? sc.structureName : '-';
    }

    final summaries = <DepartmentKpiSummary>[];
    grouped.forEach((structId, list) {
      final count = list.length;
      if (count == 0) return;
      final evalCount = list.where((s) => s.hasEvaluation).length;
      final avgFinal = list.fold(0.0, (a, b) => a + b.finalScore) / count;
      final avgAuto = list.fold(0.0, (a, b) => a + b.autoCompositeScore) / count;
      final avgAtt = list.fold(0.0, (a, b) => a + b.attendanceRate) / count;
      final avgPunc = list.fold(0.0, (a, b) => a + b.punctualityRate) / count;
      final avgComp = list.fold(0.0, (a, b) => a + b.complianceScore) / count;
      final totalOt = list.fold(0.0, (a, b) => a + b.overtimeHours);
      final totalActual = list.fold(0.0, (a, b) => a + b.actualHours);
      final otRatio = totalActual <= 0 ? 0.0 : (totalOt / totalActual) * 100.0;
      final needsAttn =
          list.where((s) => s.finalScore < config.alertLowScoreThreshold).length;
      final alertsCount = list.fold(
        0,
        (a, b) => a + b.alerts.where((al) => al.severity != 'info').length,
      );

      summaries.add(
        DepartmentKpiSummary(
          structureId: structId,
          structureName: names[structId] ?? '-',
          employeeCount: count,
          evaluatedCount: evalCount,
          avgFinalScore: avgFinal,
          avgAutoScore: avgAuto,
          avgAttendanceRate: avgAtt,
          avgPunctualityRate: avgPunc,
          avgComplianceScore: avgComp,
          totalOvertimeHours: totalOt,
          totalActualHours: totalActual,
          overtimeRatio: otRatio,
          needsAttentionCount: needsAttn,
          alertsCount: alertsCount,
        ),
      );
    });

    summaries.sort((a, b) => b.avgFinalScore.compareTo(a.avgFinalScore));
    return summaries;
  }
}
