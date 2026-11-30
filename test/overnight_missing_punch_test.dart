import 'package:flutter_test/flutter_test.dart';
import 'package:attendance_app/models/attendance_record.dart';
import 'package:attendance_app/models/hr_models.dart';
import 'package:attendance_app/models/request_model.dart';
import 'package:attendance_app/providers/attendance_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'Overnight 24h shift Missing Punch check-out on next morning appears ONLY on shift start date, not duplicated on next day',
    () {
      final provider = AttendanceProvider();

      // 24h shift on Thursday Nov 19 (08:00 - 08:00 next day, cutoff 12:00), 8h on Wed/Fri
      final shift24h = WorkShift(
        id: 'shift_24h',
        name: 'A 24h',
        startTime: '08:00',
        endTime: '16:00',
        crossMidnightCutoff: '12:00',
        companyCode: 'bestenergy',
        isRotation: true,
        rotationDays: 7,
        weeklySchedule: {
          DateTime.thursday: DayShiftConfig(
            isWorkingDay: true,
            startTime: '08:00',
            endTime: '08:00',
            isOvernight: true,
            crossMidnightCutoff: '12:00',
          ),
        },
      );
      final group = EmployeeGroup(
        id: 'grp_1',
        name: 'Test Group',
        shiftId: 'shift_24h',
        companyCode: 'bestenergy',
      );
      final emp = CompanyEmployee(
        id: 'emp_imad',
        name: 'Emad Mohammed',
        email: 'emad@test.com',
        position: 'Staff',
        companyCode: 'bestenergy',
        groupId: 'grp_1',
      );

      provider.loadCompanyLicense('bestenergy');
      provider.addShift(shift24h);
      provider.addGroup(group);
      provider.addEmployee(emp);

      // Clock-In on Nov 19 at 08:06 (no hardware check-out)
      final nov19In = AttendanceRecord(
        checkIn: DateTime(2026, 11, 19, 8, 6),
        checkOut: null,
        employeeId: 'emp_imad',
        companyCode: 'bestenergy',
      );

      // Approved Missing Punch Clock Out at 08:10 submitted on Nov 20
      final req = Request(
        id: 'req_mp_1',
        type: 'Missing Punch',
        date: 'November 20, 2026',
        duration: 'Clock Out: 08:10',
        status: 'Approved',
        employeeId: 'emp_imad',
        companyCode: 'bestenergy',
      );

      final nov19Records = provider.getRecordsForDate(
        DateTime(2026, 11, 19),
        emp: emp,
        recordsPool: [nov19In],
        requestsPool: [req],
      );

      final nov20Records = provider.getRecordsForDate(
        DateTime(2026, 11, 20),
        emp: emp,
        recordsPool: [nov19In],
        requestsPool: [req],
      );

      expect(nov19Records.length, 1);
      expect(nov19Records.first.checkIn, DateTime(2026, 11, 19, 8, 6));
      expect(nov19Records.first.checkOut, DateTime(2026, 11, 20, 8, 10));

      // Nov 20 MUST NOT duplicate 08:10 as a standalone missed-checkin record
      expect(nov20Records, isEmpty);
    },
  );
}
