import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:attendance_app/models/hr_models.dart';
import 'package:attendance_app/models/attendance_record.dart';
import 'package:attendance_app/models/request_model.dart';
import 'package:attendance_app/providers/attendance_provider.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('CompanyEmployee resignation / employment date helpers', () {
    final emp = CompanyEmployee(
      id: '10',
      name: 'Test Emp',
      email: 'test@example.com',
      position: 'Staff',
      startDate: '2026-12-05',
      endDate: '2026-12-15',
      companyCode: 'bestenergy',
    );

    test('isActiveOnDate is inclusive of startDate and endDate', () {
      expect(emp.isActiveOnDate(DateTime(2026, 12, 4)), isFalse);
      expect(emp.isActiveOnDate(DateTime(2026, 12, 5)), isTrue);
      expect(emp.isActiveOnDate(DateTime(2026, 12, 10)), isTrue);
      expect(emp.isActiveOnDate(DateTime(2026, 12, 15)), isTrue);
      expect(emp.isActiveOnDate(DateTime(2026, 12, 16)), isFalse);
    });

    test('isActiveInRange & isActiveInMonth hide employee after endDate month', () {
      expect(
        emp.isActiveInRange(DateTime(2026, 12, 1), DateTime(2026, 12, 31)),
        isTrue,
      );
      expect(
        emp.isActiveInRange(DateTime(2026, 12, 16), DateTime(2026, 12, 31)),
        isFalse,
      );
      expect(emp.isActiveInMonth(DateTime(2026, 11, 1)), isFalse);
      expect(emp.isActiveInMonth(DateTime(2026, 12, 1)), isTrue);
      expect(emp.isActiveInMonth(DateTime(2027, 1, 1)), isFalse);
    });
  });

  group('AttendanceProvider payroll edge cases', () {
    test('absent days and unexcused missed punches have zero deficit (no double deduction)', () {
      final provider = AttendanceProvider(
        initialCompanyCode: 'bestenergy',
        initialLoggedIn: false,
      );

      final emp = CompanyEmployee(
        id: '6',
        name: 'Jalal Test',
        email: 'jalal@example.com',
        position: 'Tech',
        startDate: '2026-12-01',
        basicSalary: 600.0,
        workingHours: 160.0,
        salaryCurrency: 'USD',
        companyCode: 'bestenergy',
      );

      final records = <AttendanceRecord>[
        // Complete day on Dec 1 (09:00 - 17:00)
        AttendanceRecord(
          employeeId: '6',
          companyCode: 'bestenergy',
          checkIn: DateTime(2026, 12, 1, 9, 0),
          checkOut: DateTime(2026, 12, 1, 17, 0),
        ),
        // Unexcused missed punch on Dec 2 (no checkOut)
        AttendanceRecord(
          employeeId: '6',
          companyCode: 'bestenergy',
          checkIn: DateTime(2026, 12, 2, 9, 0),
          checkOut: null,
        ),
      ];

      final report = provider.generatePayrollReport(
        emp,
        DateTime(2026, 12, 1),
        customRecords: records,
        customRequests: const [],
        bypassSnapshot: true,
      );

      expect(report.daysWorked, 1);
      expect(report.salaryCalcByDay, closeTo(20.0, 0.001)); // 600 / 30 = 20
      expect(report.attendanceDeficitHours, 0.0);
      expect(report.attendanceDeficit, 0.0);
      expect(report.netEarnings, closeTo(20.0, 0.001));
    });

    test('approved Annual and Sick Leave count in daysWorked with zero deficit', () {
      final provider = AttendanceProvider(
        initialCompanyCode: 'bestenergy',
        initialLoggedIn: false,
      );

      final emp = CompanyEmployee(
        id: '6',
        name: 'Jalal Test',
        email: 'jalal@example.com',
        position: 'Tech',
        startDate: '2026-12-01',
        basicSalary: 600.0,
        workingHours: 160.0,
        salaryCurrency: 'USD',
        companyCode: 'bestenergy',
      );

      final records = <AttendanceRecord>[
        AttendanceRecord(
          employeeId: '6',
          companyCode: 'bestenergy',
          checkIn: DateTime(2026, 12, 1, 9, 0), // Tuesday
          checkOut: DateTime(2026, 12, 1, 17, 0),
        ),
      ];

      final reqs = <Request>[
        Request(
          id: 'req1',
          type: 'Annual Leave',
          date: 'December 2, 2026', // Wednesday
          duration: '1 Day',
          status: 'Approved',
          employeeId: '6',
          companyCode: 'bestenergy',
        ),
        Request(
          id: 'req2',
          type: 'Sick Leave',
          date: 'December 3, 2026', // Thursday
          duration: '1 Day',
          status: 'Approved',
          employeeId: '6',
          companyCode: 'bestenergy',
        ),
      ];

      final report = provider.generatePayrollReport(
        emp,
        DateTime(2026, 12, 1),
        customRecords: records,
        customRequests: reqs,
        bypassSnapshot: true,
      );

      expect(report.daysWorked, 3);
      expect(report.salaryCalcByDay, closeTo(60.0, 0.001));
      expect(report.attendanceDeficit, 0.0);
      expect(report.netEarnings, closeTo(60.0, 0.001));
    });

    test('mid-month hire and resignation proration cuts off after endDate', () {
      final provider = AttendanceProvider(
        initialCompanyCode: 'bestenergy',
        initialLoggedIn: false,
      );

      final emp = CompanyEmployee(
        id: '7',
        name: 'Resigned Emp',
        email: 'res@example.com',
        position: 'Tech',
        startDate: '2026-12-06',
        endDate: '2026-12-10',
        basicSalary: 600.0,
        foodAllowance: 310.0, // 31 days in Dec => 5/31 * 310 = 50.0
        workingHours: 160.0,
        salaryCurrency: 'USD',
        companyCode: 'bestenergy',
      );

      final records = <AttendanceRecord>[
        AttendanceRecord(
          employeeId: '7',
          companyCode: 'bestenergy',
          checkIn: DateTime(2026, 12, 7, 9, 0),
          checkOut: DateTime(2026, 12, 7, 17, 0),
        ),
        // Record AFTER endDate must be ignored
        AttendanceRecord(
          employeeId: '7',
          companyCode: 'bestenergy',
          checkIn: DateTime(2026, 12, 15, 9, 0),
          checkOut: DateTime(2026, 12, 15, 17, 0),
        ),
      ];

      final report = provider.generatePayrollReport(
        emp,
        DateTime(2026, 12, 1),
        customRecords: records,
        customRequests: const [],
        bypassSnapshot: true,
      );

      expect(report.daysWorked, 1);
      expect(report.foodAllowance, closeTo(50.0, 0.001));
      expect(report.attendanceDeficit, 0.0);
    });
  });
}
