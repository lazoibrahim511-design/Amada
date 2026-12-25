import 'package:flutter_test/flutter_test.dart';
import 'package:attendance_app/models/hr_models.dart';
import 'package:attendance_app/models/kpi_models.dart';
import 'package:attendance_app/providers/attendance_provider.dart';
import 'package:attendance_app/services/export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('KPI Models & Scoring Engine', () {
    test('KpiConfig presets & round-trip serialization', () {
      final energy = KpiConfig(companyCode: 'bestenergy', presetKey: 'energy');
      expect(energy.criteria.length, 5);
      expect(energy.totalWeight, 100);
      expect(energy.criteria.first.labelKu.contains('HSE'), isTrue);
      // Verify Kurdish shift wording uses شەفت (not شێفت)
      for (final key in const ['general', 'energy', 'sales', 'healthcare']) {
        for (final c in KpiConfig.presetCriteria(key)) {
          expect(c.labelKu.contains('شێفت'), isFalse);
        }
      }

      final decoded = KpiConfig.fromMap(energy.toMap());
      expect(decoded.companyCode, 'bestenergy');
      expect(decoded.presetKey, 'energy');
      expect(decoded.criteria.length, 5);
    });

    test('Scorecard computes auto-only score fairly when eval pending, and combines with supervisor eval', () {
      final emp = CompanyEmployee(
        id: 'emp_1',
        name: 'ئارام عەلی',
        email: 'aram@bestenergy.krd',
        position: 'Engineer',
        structureId: 'eng',
        hasInsurance: true,
        faceEmbedding: const [0.1, 0.2],
        nationalCardAttachment: 'https://example.com/nc.pdf',
        passportAttachment: 'https://example.com/pp.pdf',
        residenceCardAttachment: 'https://example.com/rc.pdf',
        passportExpiryDate: '2026-12-20', // Expired relative to 2026-12-25
      );
      final cfg = KpiConfig.defaults('bestenergy');
      final refDate = DateTime(2026, 12, 25);

      // Without supervisor evaluation yet
      final pending = KpiCalculator.computeEmployeeScorecard(
        employee: emp,
        structureName: 'Engineering',
        groupName: 'Day Shift',
        month: DateTime(2026, 12, 1),
        config: cfg,
        scheduledDays: 20,
        presentDays: 20,
        absentDays: 0,
        leaveDays: 0,
        delayCount: 0,
        delayMinutes: 0,
        earlyExitCount: 0,
        earlyExitMinutes: 0,
        penaltyDays: 0,
        requiredHours: 160,
        actualHours: 160,
        deficitHours: 0,
        overtimeHours: 10,
        basicSalary: 1000000,
        salaryCurrency: 'IQD',
        hasInsurance: true,
        referenceDate: refDate,
      );

      expect(pending.hasEvaluation, isFalse);
      expect(pending.autoCompositeScore, greaterThan(95));
      expect(pending.finalScore, closeTo(pending.autoCompositeScore, 0.001));
      expect(pending.grade, 'A+');
      expect(pending.suggestedBonusAmount, closeTo(100000, 0.1)); // 10%
      expect(pending.alerts.any((a) => a.type == 'doc_expiry' && a.severity == 'critical'), isTrue);

      // With low supervisor evaluation (2/5 -> 40%)
      final eval = KpiEvaluation(
        id: KpiEvaluation.buildDocId('bestenergy', '2026-12', 'emp_1'),
        companyCode: 'bestenergy',
        yearMonth: '2026-12',
        employeeId: 'emp_1',
        evaluatorId: 'sup_1',
        evaluatorName: 'Supervisor',
        ratings: const {'work_quality': 2, 'teamwork': 2},
        overallRating: KpiEvaluation.computeOverallPercent(const {'work_quality': 2, 'teamwork': 2}),
      );
      expect(eval.overallRating, 40.0);

      final combined = KpiCalculator.computeEmployeeScorecard(
        employee: emp,
        structureName: 'Engineering',
        groupName: 'Day Shift',
        month: DateTime(2026, 12, 1),
        config: cfg,
        scheduledDays: 20,
        presentDays: 20,
        absentDays: 0,
        leaveDays: 0,
        delayCount: 0,
        delayMinutes: 0,
        earlyExitCount: 0,
        earlyExitMinutes: 0,
        penaltyDays: 0,
        requiredHours: 160,
        actualHours: 160,
        deficitHours: 0,
        overtimeHours: 10,
        basicSalary: 1000000,
        salaryCurrency: 'IQD',
        hasInsurance: true,
        evaluation: eval,
        referenceDate: refDate,
      );

      expect(combined.hasEvaluation, isTrue);
      expect(combined.supervisorScore, 40.0);
      expect(combined.finalScore, lessThan(pending.finalScore));
      expect(combined.grade, 'B');
    });

    test('Department summary calculates averages and OT ratio cleanly', () {
      final emp = CompanyEmployee(id: 'e1', name: 'Emp 1', email: 'e@test.com', position: 'Tech', structureId: 's1');
      final cfg = KpiConfig.defaults('bestenergy');
      final sc = KpiCalculator.computeEmployeeScorecard(
        employee: emp,
        structureName: 'Ops',
        groupName: 'G1',
        month: DateTime(2026, 12, 1),
        config: cfg,
        scheduledDays: 10,
        presentDays: 10,
        absentDays: 0,
        leaveDays: 0,
        delayCount: 0,
        delayMinutes: 0,
        earlyExitCount: 0,
        earlyExitMinutes: 0,
        penaltyDays: 0,
        requiredHours: 80,
        actualHours: 100,
        deficitHours: 0,
        overtimeHours: 25,
        basicSalary: 800000,
        salaryCurrency: 'IQD',
        hasInsurance: false,
      );
      final depts = KpiCalculator.summarizeByDepartment([sc], cfg);
      expect(depts.length, 1);
      expect(depts.first.overtimeRatio, closeTo(25.0, 0.01));
    });

    test('KPI Summary & Individual Scorecard PDFs render cleanly in Kurdish, Arabic, and English', () async {
      final emp = CompanyEmployee(id: 'e_pdf', name: 'ئەحمەد محەمەد', email: 'a@b.com', position: 'Tech', structureId: 's1');
      final eval = KpiEvaluation(
        id: 'bestenergy_2026-12_e_pdf',
        companyCode: 'bestenergy',
        yearMonth: '2026-12',
        employeeId: 'e_pdf',
        evaluatorId: 'sup',
        evaluatorName: 'سەرپەرشتیار',
        ratings: const {'hse_safety': 5, 'shift_handover': 4, 'equipment_care': 5, 'site_teamwork': 4, 'incident_reporting': 4},
        overallRating: 88,
        strengths: 'پابەندی تەواو بە شەفت',
        improvements: 'ڕاپۆرتی خێراتر',
        comment: 'بەردەوام بە',
      );
      for (final cycle in const ['monthly', 'quarterly', 'annual']) {
        final cfg = KpiConfig(
          companyCode: 'bestenergy',
          presetKey: 'energy',
          evaluationCycle: cycle,
        );
        final sc = KpiCalculator.computeEmployeeScorecard(
          employee: emp,
          structureName: 'تەکنیکی',
          groupName: 'شەفتی ١٢',
          month: DateTime(2026, 12, 1),
          config: cfg,
          scheduledDays: 20,
          presentDays: 19,
          absentDays: 1,
          leaveDays: 0,
          delayCount: 1,
          delayMinutes: 15,
          earlyExitCount: 0,
          earlyExitMinutes: 0,
          penaltyDays: 0,
          requiredHours: 160,
          actualHours: 152,
          deficitHours: 8,
          overtimeHours: 6,
          basicSalary: 1200000,
          salaryCurrency: 'IQD',
          hasInsurance: true,
          evaluation: eval,
        );

        for (final lang in const ['ku', 'ar', 'en']) {
          final summaryBytes = await ExportService.buildKpiSummaryPdfBytes(
            scorecards: [sc],
            month: DateTime(2026, 12, 1),
            config: cfg,
            profile: CompanyProfile(name: 'Best Energy', address: 'سلێمانی - عەربەت'),
            languageCode: lang,
          );
          expect(summaryBytes.length, greaterThan(1000));
          expect(String.fromCharCodes(summaryBytes.take(4)), '%PDF');

          final singleBytes = await ExportService.buildEmployeeKpiScorecardPdfBytes(
            scorecard: sc,
            month: DateTime(2026, 12, 1),
            config: cfg,
            profile: CompanyProfile(name: 'Best Energy', address: 'سلێمانی - عەربەت'),
            languageCode: lang,
          );
          expect(singleBytes.length, greaterThan(1000));
          expect(String.fromCharCodes(singleBytes.take(4)), '%PDF');
        }
      }
    });

    test('computeKpiScorecards evaluates mid-year hire strictly from hire date in annual & monthly cycles', () {
      final provider = AttendanceProvider();
      final empJune = CompanyEmployee(
        id: 'emp_june',
        name: 'کارمەندی مانگی ٦',
        email: 'june@bestenergy.krd',
        position: 'Engineer',
        startDate: '2026-06-01',
        groupId: 'grp_std',
        companyCode: provider.currentCompanyCode,
        basicSalary: 1000000,
        workingHours: 8,
        salaryCurrency: 'IQD',
      );
      final shift = WorkShift(
        id: 'sh_std',
        name: 'Day',
        startTime: '08:00',
        endTime: '16:00',
        workingDays: const [1, 2, 3, 4, 5],
      );
      final grp = EmployeeGroup(id: 'grp_std', name: 'Std', shiftId: 'sh_std');

      // Seed provider via public methods
      provider.addShift(shift);
      provider.addGroup(grp);
      provider.addEmployee(empJune);

      // May (monthly) -> employee NOT hired yet, must be excluded completely
      final mayCards = provider.computeKpiScorecards(DateTime(2026, 5, 1));
      expect(mayCards.where((c) => c.employee.id == 'emp_june'), isEmpty);

      // Annual 2026 -> scheduled days MUST start from 2026-06-01 (no Jan-May working days counted)
      final annualCfg = KpiConfig(
        companyCode: provider.currentCompanyCode,
        evaluationCycle: 'annual',
      );
      provider.saveKpiConfig(annualCfg);
      final annualCards = provider.computeKpiScorecards(DateTime(2026, 1, 1));
      final juneCard = annualCards.firstWhere((c) => c.employee.id == 'emp_june');

      // Mon-Fri working days from 2026-06-01 to 2026-12-25 (~149 days, NOT ~256 full-year days!)
      expect(juneCard.scheduledDays, lessThan(160));
      expect(juneCard.scheduledDays, greaterThan(120));
    });
  });
}
