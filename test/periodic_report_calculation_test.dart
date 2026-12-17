import 'package:flutter_test/flutter_test.dart';
import 'package:attendance_app/models/attendance_record.dart';
import 'package:attendance_app/models/company_license.dart';
import 'package:attendance_app/models/employee_info_report_columns.dart';
import 'package:attendance_app/models/hr_models.dart';
import 'package:attendance_app/models/request_model.dart';
import 'package:attendance_app/providers/attendance_provider.dart';
import 'package:attendance_app/services/export_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('Periodic Report Row & Audit Calculations', () {
    test('PeriodicDailyAudit holds extraTimeMinutes correctly', () {
      final audit = PeriodicDailyAudit(
        date: DateTime(2026, 11, 15),
        dateStr: '2026-11-15',
        dayName: 'Sunday',
        shiftName: 'Normal Shift',
        shiftTime: '09:00 - 17:00',
        isWorkingDay: true,
        hasRecord: true,
        checkIn: '08:30',
        checkOut: '18:00',
        delayMinutes: 0,
        earlyExitMinutes: 0,
        actualMinutes: 570,
        scheduledMinutes: 480,
        overtimeMinutes: 90,
        extraTimeMinutes: 90,
        status: 'Present (+1.5h Extra)',
      );

      expect(audit.extraTimeMinutes, 90);
      expect(audit.overtimeMinutes, 90);
      expect(audit.actualMinutes, 570);
    });

    test('PeriodicReportRow holds extraTimeHours and nightOvertimeHours', () {
      final emp = CompanyEmployee(id: '1', name: 'Test Employee', email: 'test@example.com', position: 'Staff');
      final row = PeriodicReportRow(
        employee: emp,
        structureName: 'IT',
        groupName: 'HQ Group',
        shiftName: 'Standard',
        requiredHours: 40.0,
        actualWorkedHours: 46.5,
        deficitHours: 0.0,
        delayMinutes: 0,
        delayCount: 0,
        earlyExitMinutes: 0,
        earlyExitCount: 0,
        penaltyDeductions: 0.0,
        penaltyDays: 0,
        extraTimeHours: 6.5,
        totalOvertimeHours: 9.75, // 6.5 * 1.5
        dayOvertimeHours: 6.75,
        nightOvertimeHours: 3.0,
        dailyLeaveDays: 0,
        hourlyLeaveHours: 0.0,
        remainingAnnualHours: 120.0,
        remainingAnnualDays: 15.0,
        absentDays: 0,
        presentDays: 5,
      );

      expect(row.extraTimeHours, 6.5);
      expect(row.totalOvertimeHours, 9.75);
      expect(row.nightOvertimeHours, 3.0);
      expect(row.dayOvertimeHours, 6.75);
    });

    test('Weekend / Holiday 100% Extra Time rule logic', () {
      // When an employee works on an off-day (scheduled = 0):
      int getScheduled(bool working) => working ? 480 : 0;
      int getExtra(bool working, bool holiday, int worked) =>
          (!working || holiday) ? worked : 0;

      expect(getScheduled(false), 0);
      expect(getExtra(false, false, 360), 360);
    });

    test('Overnight shift comparison with DateTime handles cross-midnight correctly', () {
      final shiftStart = DateTime(2026, 11, 15, 17, 0); // 17:00
      var shiftEnd = DateTime(2026, 11, 15, 1, 0); // 01:00
      if (shiftEnd.isBefore(shiftStart)) {
        shiftEnd = shiftEnd.add(const Duration(days: 1)); // 2026-11-16 01:00
      }

      // CheckIn at 17:15
      final checkIn = DateTime(2026, 11, 15, 17, 15);
      final checkOut = DateTime(2026, 11, 16, 2, 0); // Extra 1 hour after shift

      expect(checkIn.isBefore(shiftEnd), isTrue);

      final delay = checkIn.difference(shiftStart).inMinutes;
      expect(delay, 15);

      final extraAfter = checkOut.difference(shiftEnd).inMinutes;
      expect(extraAfter, 60);
    });

    test('Kurdish PDF text shaping connects ە and normalizes UniQaidar isolated glyphs', () {
      final shapedName = ExportService.shapePdfVisualText(
        'عیماد محمد سعید',
        preferUniQaidar: true,
      );
      // Visual LTR order places the last word ('سعید') first and shapes initial ع (0xFECB)
      expect(shapedName.contains('\uFECB'), isTrue);
      // Isolated د uses base 0x062F supported by UniQaidar rather than missing 0xFEA9
      expect(shapedName.runes.contains(0xFEA9), isFalse);

      final shapedKurdish = ExportService.shapePdfVisualText(
        'ڕاپۆرتی ڕۆژانە',
        preferUniQaidar: true,
      );
      // Connected Kurdish ە after ن (0xFEE7) uses UniQaidar's final form 0xE000
      expect(shapedKurdish.runes.contains(0xE000), isTrue);
      expect(shapedKurdish.runes.contains(0x06D5), isFalse);

      // Non-UniQaidar fallback still maps connected ە to 0xFEEA
      final shapedFallback = ExportService.shapePdfVisualText(
        'ڕۆژانە',
        preferUniQaidar: false,
      );
      expect(shapedFallback.runes.contains(0xFEEA), isTrue);

      // Kurdish ێ (0x06CE): medial in پێشەنگ, initial in رێک, final in بێ
      final medialYe = ExportService.shapePdfVisualText('پێشەنگ', preferUniQaidar: true);
      expect(medialYe.runes.contains(0xE006), isTrue);
      expect(medialYe.runes.contains(0xE000), isTrue);

      final initYe = ExportService.shapePdfVisualText('رێک', preferUniQaidar: true);
      expect(initYe.runes.contains(0xE005), isTrue);

      final finalYe = ExportService.shapePdfVisualText('بێ', preferUniQaidar: true);
      expect(finalYe.runes.contains(0xE004), isTrue);

      // Kurdish ڵ (0x06B5), ڕ (0x0695), and initial هـ (0x06BE)
      final lam = ExportService.shapePdfVisualText('مۆڵەت', preferUniQaidar: true);
      expect(lam.runes.contains(0xE008), isTrue);
      expect(lam.runes.contains(0xE000), isTrue);

      final rraConnected = ExportService.shapePdfVisualText('بڕیار', preferUniQaidar: true);
      expect(rraConnected.runes.contains(0xE001), isTrue);

      final rraAfterO = ExportService.shapePdfVisualText('کۆڕ', preferUniQaidar: true);
      expect(rraAfterO.runes.contains(0x0695), isTrue);
      expect(rraAfterO.runes.contains(0xE001), isFalse);

      final heh = ExportService.shapePdfVisualText('هەڤاڵ', preferUniQaidar: true);
      expect(heh.runes.contains(0x06BE), isTrue);
      expect(heh.runes.contains(0xE000), isTrue);
      expect(heh.runes.contains(0x06B5), isTrue); // isolated ڵ after ا

      final medialAndFinalLam = ExportService.shapePdfVisualText('سڵاو چڵ', preferUniQaidar: true);
      expect(medialAndFinalLam.runes.contains(0xE009), isTrue); // medial ـڵـ in سڵاو
      expect(medialAndFinalLam.runes.contains(0xE007), isTrue); // final ـڵ in چڵ
    });

    test('History PDF clock-time order reverses for RTL and preserves LTR', () {
      expect(
        ExportService.formatHistoryClockLines('06:13 - 18:39', isRtl: true),
        equals(['18:39 - 06:13']),
      );
      expect(
        ExportService.formatHistoryClockLines('06:13 - 18:39', isRtl: false),
        equals(['06:13 - 18:39']),
      );
      expect(
        ExportService.formatHistoryClockLines(
          '06:13 - Active\n13:00 - 17:00',
          isRtl: true,
          activeLabel: 'چالاک',
        ),
        equals(['چالاک - 06:13', '17:00 - 13:00']),
      );
    });

    test('Approved Sick Leave and Annual Leave pay daily salary in generatePayrollReport', () {
      final provider = AttendanceProvider();
      provider.loadCompanyLicense('bestenergy');

      final shift = WorkShift(
        id: 'shift_std',
        name: 'Standard',
        startTime: '08:00',
        endTime: '16:00',
        companyCode: 'bestenergy',
        workingDays: const [
          DateTime.saturday,
          DateTime.sunday,
          DateTime.monday,
          DateTime.tuesday,
          DateTime.wednesday,
          DateTime.thursday,
        ],
      );
      final group = EmployeeGroup(
        id: 'grp_std',
        name: 'Standard Group',
        shiftId: 'shift_std',
        companyCode: 'bestenergy',
      );
      final emp = CompanyEmployee(
        id: 'emp_leave',
        name: 'Test Employee',
        email: 'test@test.com',
        position: 'Staff',
        companyCode: 'bestenergy',
        groupId: 'grp_std',
        salaryHistory: [
          SalaryHistoryEntry(
            basicSalary: 3000000, // 100,000 IQD per day (3,000,000 / 30)
            workingHours: 240,
            currency: 'IQD',
            startDate: '2026-01-01',
          ),
        ],
      );

      provider.addShift(shift);
      provider.addGroup(group);
      provider.addEmployee(emp);

      // Dec 1, 2026 (Tue) = worked physically
      final dec1Work = AttendanceRecord(
        checkIn: DateTime(2026, 12, 1, 8, 0),
        checkOut: DateTime(2026, 12, 1, 16, 0),
        employeeId: 'emp_leave',
        companyCode: 'bestenergy',
      );

      // Dec 2 (Wed) = Sick Leave, Dec 10-12 (Thu working, Fri off, Sat working) = Annual Leave
      final requests = [
        Request(
          id: 'req_sick',
          type: 'Sick Leave',
          date: 'December 2, 2026',
          duration: '1 Day',
          status: 'Approved',
          employeeId: 'emp_leave',
          companyCode: 'bestenergy',
        ),
        Request(
          id: 'req_annual',
          type: 'Annual Leave',
          date: 'December 10 - December 12, 2026',
          duration: '3 Days',
          status: 'Approved',
          employeeId: 'emp_leave',
          companyCode: 'bestenergy',
        ),
      ];

      expect(provider.doesRequestCoverDate('December 1, 2026', DateTime(2026, 12, 10)), isFalse);
      expect(provider.doesRequestCoverDate('December 10 - December 12, 2026', DateTime(2026, 12, 11)), isTrue);

      final report = provider.generatePayrollReport(
        emp,
        DateTime(2026, 12, 1),
        customRecords: [dec1Work],
        customRequests: requests,
        bypassSnapshot: true,
      );

      // 1 worked day + 1 Sick Leave working day + 2 Annual Leave working days (Thu + Sat; Fri is weekend off) = 4 paid days
      expect(report.daysWorked, 4);
      expect(report.salaryCalcByDay, closeTo(400000.0, 0.01));
      expect(report.attendanceDeficit, 0.0);
      expect(report.unpaidLeaveDeduction, 0.0);
      expect(report.netEarnings, closeTo(400000.0, 0.01));
    });

    test('Employee Info Report schema & customizable PDF export with Kurdish shaping', () async {
      final emp = CompanyEmployee(
        id: 'emp_info_1',
        name: 'ئەحمەد محەمەد',
        email: 'ahmad@bestenergy.krd',
        phoneNumber: '07701234567',
        position: 'Senior Engineer',
        gender: 'Male',
        bloodGroup: 'O+',
        hasInsurance: true,
        nationalCardNo: 'NC-554433',
        nationalCardAttachment: 'https://example.com/nc.pdf',
        passportNo: 'P-998877',
        passportAttachment: 'https://example.com/pp.jpg',
        faceEmbedding: const [0.1, 0.2],
      );

      expect(EmployeeInfoReportSchema.countAttachedDocs(emp), 2);

      String t(String k, [String fallback = '']) => fallback.isEmpty ? k : fallback;
      final salaryCfg = SalaryHistoryEntry(
        basicSalary: 1500000,
        workingHours: 8.0,
        currency: 'IQD',
        startDate: '2026-01-01',
        hasInsurance: true,
      );

      expect(
        EmployeeInfoReportSchema.extractValue(
          fieldKey: 'docs_attached',
          emp: emp,
          structureName: 'Engineering',
          groupName: 'HQ',
          shiftName: 'Morning',
          salaryConfig: salaryCfg,
          effectiveAnnualHours: 144,
          t: t,
        ),
        '2 / 3',
      );
      expect(
        EmployeeInfoReportSchema.extractValue(
          fieldKey: 'insurance_salary',
          emp: emp,
          structureName: 'Engineering',
          groupName: 'HQ',
          shiftName: 'Morning',
          salaryConfig: salaryCfg,
          effectiveAnnualHours: 144,
          t: t,
        ),
        '1,500,000 IQD',
      );

      final customFields = EmployeeInfoReportSchema.fields
          .where((f) => const {'name', 'department', 'phone', 'docs_attached', 'basic_salary'}.contains(f.key))
          .toList();
      final rowMap = <String, String>{
        for (final f in customFields)
          f.key: EmployeeInfoReportSchema.extractValue(
            fieldKey: f.key,
            emp: emp,
            structureName: 'بەشی ئەندازیاری',
            groupName: 'HQ',
            shiftName: 'شەفتی بەیانی',
            salaryConfig: salaryCfg,
            effectiveAnnualHours: 144,
            t: t,
          ),
      };

      final pdfBytes = await ExportService.buildEmployeeInfoPdfBytes(
        rows: [rowMap],
        selectedFields: customFields,
        profile: CompanyProfile(name: 'Best Energy', address: 'Sulaymaniyah'),
        languageCode: 'ku',
        totalEmployees: 1,
        activeCount: 1,
        insuredCount: 1,
        completeDocsCount: 0,
        faceEnrolledCount: 1,
      );

      expect(pdfBytes.length, greaterThan(1000));
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
    });

    test('Multi-tenant CompanyProfile resolution uses license branding and decodes data-URI logo', () async {
      // 1x1 transparent PNG in base64 with data-URI prefix
      const tinyPngB64 =
          'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=';

      final bestLic = CompanyLicense(
        companyId: 'bestenergy',
        companyCode: 'bestenergy',
        companyName: 'Best Energy',
        address: 'Sulaymaniyah - Arbat',
        ownerEmail: 'hr@bestenergy.krd',
        ownerPhone: '07701234567',
        logoBase64: tinyPngB64,
        subscriptionStartDate: DateTime(2026, 1, 1),
        subscriptionExpiresAt: DateTime(2027, 1, 1),
      );

      // Even if scoped settings doc doesn't exist yet (null), tenant must use its license branding
      final resolved = AttendanceProvider.resolveEffectiveCompanyProfile(
        companyCode: 'bestenergy',
        license: bestLic,
        settingsProfile: null,
      );

      expect(resolved, isNotNull);
      expect(resolved!.name, 'Best Energy');
      expect(resolved.address, 'Sulaymaniyah - Arbat');
      expect(resolved.logoBase64, tinyPngB64);

      // Ensure data-URI logo renders inside PDF export without error
      final fields = EmployeeInfoReportSchema.fields
          .where((f) => const {'name', 'department'}.contains(f.key))
          .toList();
      final pdfBytes = await ExportService.buildEmployeeInfoPdfBytes(
        rows: const [
          {'name': 'کارمەند ١', 'department': 'تەکنیکی'},
        ],
        selectedFields: fields,
        profile: resolved,
        languageCode: 'ku',
        totalEmployees: 1,
        activeCount: 1,
      );

      expect(pdfBytes.length, greaterThan(1000));
      expect(String.fromCharCodes(pdfBytes.take(4)), '%PDF');
    });
  });
}
