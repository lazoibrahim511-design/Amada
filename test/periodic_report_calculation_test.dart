import 'package:flutter_test/flutter_test.dart';
import 'package:attendance_app/models/hr_models.dart';
import 'package:attendance_app/services/export_service.dart';

void main() {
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
      // Connected Kurdish ە after ن (0xFEE7) must use final form 0xFEEA
      expect(shapedKurdish.runes.contains(0xFEEA), isTrue);
      expect(shapedKurdish.runes.contains(0x06D5), isFalse);
    });
  });
}
