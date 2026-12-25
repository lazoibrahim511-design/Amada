import '../utils/app_snackbar.dart';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../utils/platform_helper.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../providers/attendance_provider.dart';
import '../models/hr_models.dart';
import '../models/attendance_record.dart';
import '../models/request_model.dart';
import '../services/export_service.dart';
import '../widgets/new_request_dialog.dart';
import '../widgets/neu_button.dart';
import '../widgets/hr/employee_day_punch_dialog.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  String? _selectedEmployeeId;
  List<AttendanceRecord> _subordinateRecords = [];
  List<Request> _subordinateRequests = [];
  bool _isLoadingSubordinate = false;
  DateTime _reportMonth = DateTime.now();
  DateTime? _selectedDate;
  String _statusFilter = 'all';

  final ScrollController _tableHorizontalController = ScrollController();
  final ScrollController _tableVerticalController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final provider = Provider.of<AttendanceProvider>(context, listen: false);
      final subordinates = _getSubordinates(provider);
      final targetId = _resolveActiveEmployeeId(provider, subordinates);
      if (targetId.isNotEmpty) {
        if (_selectedEmployeeId != targetId) {
          setState(() {
            _selectedEmployeeId = targetId;
          });
        }
        _loadSubordinateRecords(provider, targetId);
      }
    });
  }

  String _resolveActiveEmployeeId(
    AttendanceProvider provider,
    List<CompanyEmployee> subordinates,
  ) {
    if (_selectedEmployeeId != null &&
        subordinates.any((e) => e.id == _selectedEmployeeId)) {
      return _selectedEmployeeId!;
    }
    final current = provider.currentEmployee;
    if (current != null &&
        !AttendanceProvider.isSystemAdminAccount(current) &&
        subordinates.any((e) => e.id == current.id)) {
      return current.id;
    }
    if (subordinates.isNotEmpty) {
      return subordinates.first.id;
    }
    return current?.id ?? provider.employeeId;
  }

  @override
  void dispose() {
    _tableHorizontalController.dispose();
    _tableVerticalController.dispose();
    super.dispose();
  }

  List<CompanyEmployee> _getSubordinates(AttendanceProvider provider) {
    final currentUser = provider.currentEmployee;
    if (currentUser == null) return [];

    if (currentUser.role == 'hr' || currentUser.role == 'admin' || provider.canEditCompanyInfo) {
      final list = <CompanyEmployee>[];
      if (!AttendanceProvider.isSystemAdminAccount(currentUser)) {
        list.add(currentUser);
      }
      for (var e in provider.employees) {
        if (e.id != currentUser.id) {
          list.add(e);
        }
      }
      return list;
    }

    if (currentUser.role == 'supervisor') {
      final Set<String> subordinateIds = {};
      final List<CompanyEmployee> list = [currentUser];

      // 1. Get employees in structures supervised directly by this user
      final supervisedStructures = provider.structures
          .where((s) => s.supervisorId == currentUser.id)
          .map((s) => s.id)
          .toList();

      for (var structId in supervisedStructures) {
        final emps = provider.employees.where(
          (e) => e.id != currentUser.id && e.structureId == structId,
        );
        for (var e in emps) {
          if (subordinateIds.add(e.id)) {
            list.add(e);
          }
        }
      }

      // 2. Fallback: Lookup by current user's structureId
      if (currentUser.structureId != null &&
          currentUser.structureId!.isNotEmpty) {
        final emps = provider.employees.where(
          (e) =>
              e.id != currentUser.id &&
              e.structureId == currentUser.structureId &&
              e.role == 'employee',
        );
        for (var e in emps) {
          if (subordinateIds.add(e.id)) {
            list.add(e);
          }
        }
      }

      return list;
    }

    return [currentUser];
  }

  String? _currentlyLoadingId;

  void _loadSubordinateRecords(
    AttendanceProvider provider,
    String empId,
  ) async {
    if (_isLoadingSubordinate && _currentlyLoadingId == empId) return;

    setState(() {
      _isLoadingSubordinate = true;
      _currentlyLoadingId = empId;
    });

    try {
      final records = await provider.getEmployeeRecords(empId);
      final requests = await provider.getEmployeeRequests(empId);

      if (mounted) {
        setState(() {
          _subordinateRecords = records;
          _subordinateRequests = requests;
          _isLoadingSubordinate = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoadingSubordinate = false;
        });
      }
    }
  }

  String formatMinutesHHMM(int minutes) {
    final absMins = minutes < 0 ? 0 : minutes;
    final h = absMins ~/ 60;
    final m = absMins % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  String formatMinutes(int minutes) {
    if (minutes <= 0) return '-';
    return formatMinutesHHMM(minutes);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);

    final subordinates = _getSubordinates(provider);
    final activeEmpId = _resolveActiveEmployeeId(provider, subordinates);
    if (_selectedEmployeeId != activeEmpId) {
      _selectedEmployeeId = activeEmpId;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && activeEmpId.isNotEmpty) {
          _loadSubordinateRecords(provider, activeEmpId);
        }
      });
    }

    // Monthly Report Data Compilation Logic
    List<Map<String, dynamic>> compiledData = [];
    {
      final totalDays = DateUtils.getDaysInMonth(
        _reportMonth.year,
        _reportMonth.month,
      );
      final List<DateTime> datesInPeriod = List.generate(
        totalDays,
        (index) => DateTime(_reportMonth.year, _reportMonth.month, index + 1),
      );

      final isCurrentUser = activeEmpId == provider.currentEmployee?.id ||
          activeEmpId == provider.employeeId;

      // Resolve Employee and Shift
      final emp = provider.employees.firstWhere(
        (e) => e.id == activeEmpId,
        orElse: () => provider.currentEmployee ?? CompanyEmployee(id: activeEmpId, name: 'Employee', email: '', position: ''),
      );

      // Respect Employee Start Date (Hire Date) and End Date
      DateTime? empStart;
      if (emp.startDate.isNotEmpty) {
        try {
          empStart = DateTime.parse(emp.startDate);
        } catch (_) {}
      }
      DateTime? empEnd;
      if (emp.endDate != null && emp.endDate!.isNotEmpty) {
        try {
          empEnd = DateTime.parse(emp.endDate!);
        } catch (_) {}
      }

      if (empStart != null) {
        final cleanStart = DateTime(empStart.year, empStart.month, empStart.day);
        datesInPeriod.removeWhere((d) => DateTime(d.year, d.month, d.day).isBefore(cleanStart));
      }
      if (empEnd != null) {
        final cleanEnd = DateTime(empEnd.year, empEnd.month, empEnd.day);
        datesInPeriod.removeWhere((d) => DateTime(d.year, d.month, d.day).isAfter(cleanEnd));
      }

      final List<AttendanceRecord> recordsToCompile;
      if (isCurrentUser) {
        // Current user: always prioritize live streaming records from provider.records
        if (provider.records.isNotEmpty) {
          recordsToCompile = provider.records;
        } else if (_subordinateRecords.isNotEmpty) {
          recordsToCompile = _subordinateRecords;
        } else {
          recordsToCompile = provider.allCompanyRecords
              .where((r) => provider.matchesEmployeeRecord(r, emp))
              .toList();
        }
      } else {
        // Subordinate employee: merge live company stream with direct-fetched subordinate records
        final companyRecordsForEmp = provider.allCompanyRecords
            .where((r) => provider.matchesEmployeeRecord(r, emp))
            .toList();

        if (companyRecordsForEmp.isNotEmpty && _subordinateRecords.isNotEmpty) {
          final Map<String, AttendanceRecord> recordMap = {};
          for (var r in _subordinateRecords) {
            final key = '${r.checkIn.year}-${r.checkIn.month}-${r.checkIn.day}_${r.checkIn.hour}:${r.checkIn.minute}';
            recordMap[key] = r;
          }
          // Live company records overwrite/augment with real-time stream updates
          for (var r in companyRecordsForEmp) {
            final key = '${r.checkIn.year}-${r.checkIn.month}-${r.checkIn.day}_${r.checkIn.hour}:${r.checkIn.minute}';
            recordMap[key] = r;
          }
          recordsToCompile = recordMap.values.toList()
            ..sort((a, b) => b.checkIn.compareTo(a.checkIn));
        } else if (companyRecordsForEmp.isNotEmpty) {
          recordsToCompile = companyRecordsForEmp;
        } else {
          recordsToCompile = _subordinateRecords;
        }
      }

      final List<Request> requestsToCompile;
      if (isCurrentUser) {
        // Current user: always prioritize live streaming requests from provider.requests
        if (provider.requests.isNotEmpty) {
          requestsToCompile = provider.requests;
        } else if (_subordinateRequests.isNotEmpty) {
          requestsToCompile = _subordinateRequests;
        } else {
          requestsToCompile = provider.allCompanyRequests
              .where((r) =>
                  r.employeeId != null &&
                  (r.employeeId!.trim().toLowerCase() == activeEmpId.trim().toLowerCase() ||
                   r.employeeId!.trim().toLowerCase() == emp.name.trim().toLowerCase() ||
                   r.employeeId!.trim().toLowerCase() == emp.email.trim().toLowerCase()))
              .toList();
        }
      } else {
        // Subordinate employee: merge live company requests stream with direct-fetched subordinate requests
        final companyRequestsForEmp = provider.allCompanyRequests
            .where((r) =>
                r.employeeId != null &&
                (r.employeeId!.trim().toLowerCase() == activeEmpId.trim().toLowerCase() ||
                 r.employeeId!.trim().toLowerCase() == emp.name.trim().toLowerCase() ||
                 r.employeeId!.trim().toLowerCase() == emp.email.trim().toLowerCase()))
            .toList();

        if (companyRequestsForEmp.isNotEmpty && _subordinateRequests.isNotEmpty) {
          final Map<String, Request> requestMap = {};
          for (var r in _subordinateRequests) {
            requestMap[r.id] = r;
          }
          // Live company requests overwrite/augment with real-time stream updates
          for (var r in companyRequestsForEmp) {
            requestMap[r.id] = r;
          }
          requestsToCompile = requestMap.values.toList();
        } else if (companyRequestsForEmp.isNotEmpty) {
          requestsToCompile = companyRequestsForEmp;
        } else {
          requestsToCompile = _subordinateRequests;
        }
      }

      int delayTier1Occurrences = 0;
      int delayTier2Occurrences = 0;
      int delayTier3Occurrences = 0;
      int earlyExitTier1Occurrences = 0;
      int earlyExitTier2Occurrences = 0;
      int earlyExitTier3Occurrences = 0;

      for (var date in datesInPeriod) {
        final activeGroupId = provider.getGroupIdForDate(emp, date);
        EmployeeGroup? group;
        try {
          group = provider.groups.firstWhere((g) => g.id == activeGroupId);
        } catch (_) {}
        final shift = provider.getShiftForDate(emp, date);
        final holiday = provider.getHolidayForEmployee(date, group?.id);

        final startTimeStr = shift.getStartTimeForDate(date);
        final endTimeStr = shift.getEndTimeForDate(date);
        final partsStart = startTimeStr.split(':');
        final partsEnd = endTimeStr.split(':');
        final shiftStartMinutes = partsStart.length >= 2
            ? int.parse(partsStart[0]) * 60 + int.parse(partsStart[1])
            : 540; // Default 09:00
        final shiftEndMinutes = partsEnd.length >= 2
            ? int.parse(partsEnd[0]) * 60 + int.parse(partsEnd[1])
            : 1020; // Default 17:00

        final shiftStart = DateTime(
          date.year,
          date.month,
          date.day,
          shiftStartMinutes ~/ 60,
          shiftStartMinutes % 60,
        );
        var shiftEnd = DateTime(
          date.year,
          date.month,
          date.day,
          shiftEndMinutes ~/ 60,
          shiftEndMinutes % 60,
        );
        if (shiftEnd.isBefore(shiftStart) ||
            shiftEnd.isAtSameMomentAs(shiftStart)) {
          shiftEnd = shiftEnd.add(const Duration(days: 1));
        }

        final dayShiftDurMins = shift.getShiftDurationMinutesForDate(date);
        final shiftWorkHoursStr = formatMinutes(dayShiftDurMins);

        final dateRecords = provider.getRecordsForDate(
          date,
          emp: emp,
          recordsPool: recordsToCompile,
          requestsPool: requestsToCompile,
        );

        int totalActualMinutes = 0;
        int dutyMinutes = 0;
        int restMinutes = 0;
        int unexcusedRestMinutes = 0;
        int delayMinutes = 0;
        int earlyExitMinutes = 0;
        int extraTimeMinutes = 0;
        int nightExtraMinutes = 0;
        int overtimeMinutes = 0;
        int usedHourlyForDelayAndEarly = 0;
        String clockTimeStr = '-';
        double penaltyAmount = 0.0;
        bool hasRecord = dateRecords.isNotEmpty;
        List<Request> dateApprovedRequests = [];
        bool hasFullDayLeave = false;
        int approvedHourlyLeaveMinutes = 0;
        List<HourlyLeaveTimeRange> approvedHourlyLeaveRanges = [];
        List<Request> allDayRequests = [];
        int approvedOvertimeMinutes = 0;
        bool hasApprovedOt = false;
        for (var req in requestsToCompile) {
          try {
            final dateStr = req.date;
            DateTime start;
            DateTime end;

            if (dateStr.contains(' - ')) {
              final parts = dateStr.split(' - ');
              end = DateFormat('MMMM d, yyyy').parse(parts[1].trim());
              String startStr = parts[0].trim();
              if (!startStr.contains(',')) {
                startStr = '$startStr, ${end.year}';
              }
              start = DateFormat('MMMM d, yyyy').parse(startStr);
            } else {
              start = DateFormat('MMMM d, yyyy').parse(dateStr.trim());
              end = start;
            }

            final target = DateTime(date.year, date.month, date.day);
            final startOnly = DateTime(start.year, start.month, start.day);
            final endOnly = DateTime(end.year, end.month, end.day);

            if ((target.isAtSameMomentAs(startOnly) ||
                    target.isAfter(startOnly)) &&
                (target.isAtSameMomentAs(endOnly) ||
                    target.isBefore(endOnly))) {
              allDayRequests.add(req);
              if (req.status == 'Approved' && req.type != 'Missing Punch') {
                dateApprovedRequests.add(req);
                if (req.type == 'Hourly Leave' ||
                    req.type.toLowerCase().contains('hourly')) {
                  final mins = parseHourlyLeaveDurationMinutes(req.duration);
                  approvedHourlyLeaveMinutes += mins > 0 ? mins : 60;
                  final range = parseHourlyLeaveTimeRange(req.duration);
                  if (range != null) {
                    approvedHourlyLeaveRanges.add(range);
                  }
                } else if (req.type == 'Overtime Approval') {
                  hasApprovedOt = true;
                  final mins = parseOvertimeApprovalDurationMinutes(req.duration);
                  approvedOvertimeMinutes += mins > 0 ? mins : 0;
                } else if (req.type.contains('Leave')) {
                  hasFullDayLeave = true;
                }
              }
            }
          } catch (e) {
            // Ignore parsing errors
          }
        }

        final isOvernightForMissing = shift.isOvernightForDate(date);
        final cutoffStrForMissing = shift.getCrossMidnightCutoffForDate(date);
        final cPartsForMissing = cutoffStrForMissing.split(':');
        final cutoffMinsForMissing = (int.tryParse(cPartsForMissing[0]) ?? 3) * 60 +
            (cPartsForMissing.length >= 2 ? (int.tryParse(cPartsForMissing[1]) ?? 0) : 0);

        final missingPunchReqs = requestsToCompile.where((req) {
          if (req.type != 'Missing Punch' &&
              req.type != 'Forgot to Clock In' &&
              req.type != 'Forgot to Clock Out') {
            return false;
          }
          if (req.status != 'Approved') return false;

          DateTime? rDate;
          try {
            final dStr = req.date.split(' - ').first.trim();
            if (dStr.contains(',')) {
              rDate = DateFormat('MMMM d, yyyy').parse(dStr);
            } else if (dStr.contains('/')) {
              final slashParts = dStr.split('/');
              if (slashParts.length == 3) {
                try {
                  rDate = DateFormat('dd/MM/yyyy').parse(dStr);
                } catch (_) {
                  rDate = DateFormat('MM/dd/yyyy').parse(dStr);
                }
              }
            } else {
              rDate = DateTime.tryParse(dStr);
            }
          } catch (_) {}
          if (rDate == null) return false;

          if (DateUtils.isSameDay(rDate, date)) {
            if (provider.isNextDayMissingPunchClaimedByPrevNight(req, date, emp)) {
              return false;
            }
            return true;
          }

          if (isOvernightForMissing &&
              DateUtils.isSameDay(rDate, date.add(const Duration(days: 1)))) {
            final dur = req.duration;
            final timeStr = dur.replaceAll('Clock In:', '').replaceAll('Clock Out:', '').trim();
            try {
              final parsedTime = timeStr.contains('AM') || timeStr.contains('PM')
                  ? DateFormat('hh:mm a').parse(timeStr)
                  : DateFormat('HH:mm').parse(timeStr);
              final punchMins = parsedTime.hour * 60 + parsedTime.minute;
              return punchMins <= cutoffMinsForMissing;
            } catch (_) {}
          }
          return false;
        }).toList();
        final hasApprovedMissingPunch = missingPunchReqs.isNotEmpty;

        List<String> missingPunchTimes = [];
        final timeRegex = RegExp(r'(\d{1,2}:\d{2}(?:\s*(?:AM|PM|am|pm))?)');
        for (var req in missingPunchReqs) {
          final duration = req.duration;
          final matches = timeRegex.allMatches(duration);
          for (var m in matches) {
            final tStr = m.group(1)!;
            try {
              final parsedTime = tStr.contains('AM') || tStr.contains('PM')
                  ? DateFormat('hh:mm a').parse(tStr)
                  : DateFormat('HH:mm').parse(tStr);
              missingPunchTimes.add(DateFormat('HH:mm').format(parsedTime));
            } catch (_) {}
          }
        }

        if (hasApprovedMissingPunch && !hasRecord) {
          final missingPunchReq = missingPunchReqs.first;
          final duration = missingPunchReq.duration;
          if (duration.contains('Clock In:') &&
              duration.contains('Clock Out:')) {
            final inTime = duration
                .split('Clock Out:')[0]
                .replaceAll('Clock In:', '')
                .trim();
            final outTime = duration.split('Clock Out:')[1].trim();
            clockTimeStr = '$inTime - $outTime';
          } else {
            clockTimeStr = duration;
          }
        }

        final isToday = DateUtils.isSameDay(date, DateTime.now());
        final hasUnexcusedMissedPunch = !hasApprovedMissingPunch &&
            dateRecords.isNotEmpty &&
            dateRecords.any((rec) {
              if (rec.checkIn == rec.checkOut) return true;
              if (rec.checkOut == null) {
                if (!isToday) return true;
                if (DateTime.now().isAfter(shiftEnd)) return true;
              }
              return false;
            });

        if (hasRecord) {
          final sortedRecords = List<AttendanceRecord>.from(dateRecords)
            ..sort((a, b) => a.checkIn.compareTo(b.checkIn));

          // Format session times
          final List<String> sessionTimes = [];
          for (var rec in sortedRecords) {
            final isMissedCheckIn = rec.checkIn == rec.checkOut;
            final startStr = isMissedCheckIn
                ? '--:--'
                : DateFormat('HH:mm').format(rec.checkIn);
            final endStr = rec.checkOut != null
                ? DateFormat('HH:mm').format(rec.checkOut!)
                : (isToday
                      ? provider.translate('active')
                      : provider.translate('missing'));
            sessionTimes.add('$startStr - $endStr');
          }
          clockTimeStr = sessionTimes.join('\n');

          if (!hasUnexcusedMissedPunch) {
            int totalExcusedRestMinutes = 0;

            final breakStartStr = shift.getBreakStartForDate(date);
            final breakEndStr = shift.getBreakEndForDate(date);
            final allowedBreakDuration = shift.getBreakDurationForDate(date);

          DateTime? bStart;
          DateTime? bEnd;
          if (breakStartStr.isNotEmpty &&
              breakEndStr.isNotEmpty &&
              allowedBreakDuration > 0) {
            final bsParts = breakStartStr.split(':');
            final beParts = breakEndStr.split(':');
            if (bsParts.length >= 2 && beParts.length >= 2) {
              bStart = DateTime(
                date.year,
                date.month,
                date.day,
                int.parse(bsParts[0]),
                int.parse(bsParts[1]),
              );
              bEnd = DateTime(
                date.year,
                date.month,
                date.day,
                int.parse(beParts[0]),
                int.parse(beParts[1]),
              );
              if (bEnd.isBefore(bStart)) {
                bEnd = bEnd.add(const Duration(days: 1));
              }
            }
          }

          // Calculate rest minutes (gap between sessions within shift window)
          final isWorkingDay = shift.isWorkingDay(date);
          if (sortedRecords.length > 1 && isWorkingDay) {
            for (int i = 0; i < sortedRecords.length - 1; i++) {
              final currentOut = sortedRecords[i].checkOut;
              final nextIn = sortedRecords[i + 1].checkIn;
              if (currentOut != null && nextIn.isAfter(currentOut)) {
                // If the gap starts at or after shiftEnd, it's outside shift hours (e.g. night overtime gap)
                if (currentOut.isAfter(shiftEnd) || currentOut.isAtSameMomentAs(shiftEnd)) {
                  continue;
                }
                // If the employee does not return before shiftEnd, their departure is handled by Early Exit
                if (nextIn.isAfter(shiftEnd) || nextIn.isAtSameMomentAs(shiftEnd)) {
                  continue;
                }

                final gapStart = currentOut.isAfter(shiftStart) ? currentOut : shiftStart;
                final gapEnd = nextIn.isBefore(shiftEnd) ? nextIn : shiftEnd;
                if (!gapEnd.isAfter(gapStart)) continue;

                final gapDuration = gapEnd.difference(gapStart).inMinutes;
                if (bStart != null && bEnd != null) {
                  // Find intersection of gap with break window
                  final intersectStart = gapStart.isAfter(bStart)
                      ? gapStart
                      : bStart;
                  final intersectEnd = gapEnd.isBefore(bEnd) ? gapEnd : bEnd;

                  int excusedInGap = 0;
                  if (intersectEnd.isAfter(intersectStart)) {
                    excusedInGap = intersectEnd
                        .difference(intersectStart)
                        .inMinutes;
                  }

                  // Limit total excused across all gaps to allowedBreakDuration
                  if (totalExcusedRestMinutes + excusedInGap >
                      allowedBreakDuration) {
                    excusedInGap =
                        allowedBreakDuration - totalExcusedRestMinutes;
                    if (excusedInGap < 0) excusedInGap = 0;
                  }

                  totalExcusedRestMinutes += excusedInGap;
                  restMinutes +=
                      excusedInGap; // Only count excused rest time in the UI column
                  unexcusedRestMinutes += (gapDuration - excusedInGap);
                } else {
                  unexcusedRestMinutes += gapDuration;
                }
              }
            }
          }

          // 1. Sum Attendance (all worked minutes on this day)
          for (var rec in dateRecords) {
            totalActualMinutes += rec.duration.inMinutes;
          }

          // 2. Duty Time (worked minutes that fall within the shift bounds)
          for (var rec in dateRecords) {
            final rawStart = rec.checkIn;
            final rawEnd =
                rec.checkOut ?? (isToday ? DateTime.now() : rawStart);

            final sessionStart = DateTime(
              rawStart.year,
              rawStart.month,
              rawStart.day,
              rawStart.hour,
              rawStart.minute,
            );
            final sessionEnd = DateTime(
              rawEnd.year,
              rawEnd.month,
              rawEnd.day,
              rawEnd.hour,
              rawEnd.minute,
            );



            final intersectStart = sessionStart.isAfter(shiftStart)
                ? sessionStart
                : shiftStart;
            final intersectEnd = sessionEnd.isBefore(shiftEnd)
                ? sessionEnd
                : shiftEnd;

            if (intersectEnd.isAfter(intersectStart)) {
              dutyMinutes += intersectEnd.difference(intersectStart).inMinutes;
            }

            // Calculate Extra Time
            final isWeekend = !shift.isWorkingDay(date);
            if (isWeekend) {
              extraTimeMinutes += sessionEnd.difference(sessionStart).inMinutes;
              if (group?.nightOvertimeAllowed == true) {
                nightExtraMinutes += group!.calculateNightMinutes(
                  sessionStart,
                  sessionEnd,
                );
              }
            } else {
              // Calculate Extra Time (only worked minutes outside of shift bounds)
              if (sessionStart.isBefore(shiftStart)) {
                final endForBefore = sessionEnd.isBefore(shiftStart)
                    ? sessionEnd
                    : shiftStart;
                extraTimeMinutes += endForBefore
                    .difference(sessionStart)
                    .inMinutes;
                if (group?.nightOvertimeAllowed == true) {
                  nightExtraMinutes += group!.calculateNightMinutes(
                    sessionStart,
                    endForBefore,
                  );
                }
              }
              if (sessionEnd.isAfter(shiftEnd)) {
                final startForAfter = sessionStart.isAfter(shiftEnd)
                    ? sessionStart
                    : shiftEnd;
                extraTimeMinutes += sessionEnd
                    .difference(startForAfter)
                    .inMinutes;
                if (group?.nightOvertimeAllowed == true) {
                  nightExtraMinutes += group!.calculateNightMinutes(
                    startForAfter,
                    sessionEnd,
                  );
                }
              }
            }
          }

          final isSpecial = shift.isSpecialShiftForDate(date);
          if (isSpecial) {
            dutyMinutes = totalActualMinutes > dayShiftDurMins ? dayShiftDurMins : totalActualMinutes;
            extraTimeMinutes = totalActualMinutes > dayShiftDurMins ? (totalActualMinutes - dayShiftDurMins) : 0;
            if (group?.nightOvertimeAllowed == true && extraTimeMinutes > 0 && dateRecords.isNotEmpty) {
              final lastRec = dateRecords.last;
              final rawEnd = lastRec.checkOut ?? (isToday ? DateTime.now() : lastRec.checkIn);
              final extraStart = rawEnd.subtract(Duration(minutes: extraTimeMinutes));
              nightExtraMinutes = group!.calculateNightMinutes(extraStart, rawEnd);
            }
            delayMinutes = 0;
            earlyExitMinutes = 0;
            penaltyAmount = 0.0;
          }

          final isWeekendForDelay = !shift.isWorkingDay(date);
          if (!isSpecial && !isWeekendForDelay) {
            final hasOnlyOnePunch =
                sortedRecords.length == 1 &&
                (sortedRecords.first.checkIn == sortedRecords.first.checkOut ||
                    sortedRecords.first.checkOut == null);

            final shiftRecords = sortedRecords
                .where((r) => r.checkIn.isBefore(shiftEnd))
                .toList();

            if (shiftRecords.isNotEmpty) {
              // 3. Delay Minutes (late arrival on the first session of shift)
              final firstRec = shiftRecords.first;
              final isMissedCheckIn = firstRec.checkIn == firstRec.checkOut;
              if (!isMissedCheckIn && !hasOnlyOnePunch) {
                final delay = firstRec.checkIn.difference(shiftStart).inMinutes;
                if (delay > shift.forgivenessOfDelay) {
                  delayMinutes = delay;
                }
              }

              // 4. Early Exit Minutes (leaving early on the last completed session of shift)
              final lastRec = shiftRecords.last;
              if (lastRec.checkOut != null && !hasOnlyOnePunch) {
                final earlyExit =
                    shiftEnd.difference(lastRec.checkOut!).inMinutes;
                if (earlyExit > shift.earlyExit) {
                  earlyExitMinutes = earlyExit;
                }
              }

              // Excuse delay / early exit with approved hourly leave before penalty computation
              if (approvedHourlyLeaveMinutes > 0) {
                int remainingHourly = approvedHourlyLeaveMinutes;
                if (approvedHourlyLeaveRanges.isNotEmpty) {
                  for (final r in approvedHourlyLeaveRanges) {
                    if (delayMinutes > 0 &&
                        r.startMinutes <= shiftStartMinutes + shift.forgivenessOfDelay + 30) {
                      final excused = math.min(delayMinutes, r.durationMinutes);
                      delayMinutes -= excused;
                      remainingHourly = math.max(0, remainingHourly - excused);
                      usedHourlyForDelayAndEarly += excused;
                    }
                    if (earlyExitMinutes > 0 &&
                        r.endMinutes >= shiftEndMinutes - shift.earlyExit - 30) {
                      final excused = math.min(earlyExitMinutes, r.durationMinutes);
                      earlyExitMinutes -= excused;
                      remainingHourly = math.max(0, remainingHourly - excused);
                      usedHourlyForDelayAndEarly += excused;
                    }
                  }
                } else {
                  if (delayMinutes > 0 && remainingHourly > 0) {
                    final excused = math.min(delayMinutes, remainingHourly);
                    delayMinutes -= excused;
                    remainingHourly -= excused;
                    usedHourlyForDelayAndEarly += excused;
                  }
                  if (earlyExitMinutes > 0 && remainingHourly > 0) {
                    final excused = math.min(earlyExitMinutes, remainingHourly);
                    earlyExitMinutes -= excused;
                    remainingHourly -= excused;
                    usedHourlyForDelayAndEarly += excused;
                  }
                }
              }
            }
          }

          // 5. Overtime calculation (based on extra time minutes and approved overtime requests)
          final dateStr = DateFormat('MMMM d, yyyy').format(date);
          final matchingOtReqs = requestsToCompile.where(
            (req) =>
                req.type == 'Overtime Approval' &&
                req.status == 'Approved' &&
                (req.date == dateStr || req.date.startsWith(dateStr)),
          );
          for (final req in matchingOtReqs) {
            if (!dateApprovedRequests.contains(req)) {
              hasApprovedOt = true;
              final mins = parseOvertimeApprovalDurationMinutes(req.duration);
              approvedOvertimeMinutes += mins > 0 ? mins : 0;
            }
          }

          if (extraTimeMinutes > 0 && hasApprovedOt) {
            final effectiveOtExtra = approvedOvertimeMinutes > 0
                ? math.min(extraTimeMinutes, approvedOvertimeMinutes)
                : extraTimeMinutes;

            if (effectiveOtExtra > 0) {
              final nightPortion = extraTimeMinutes > 0
                  ? (nightExtraMinutes * (effectiveOtExtra / extraTimeMinutes)).round()
                  : 0;

              if (group != null) {
                overtimeMinutes = group.calculateOvertimeMinutes(
                  dayExtraMinutes: effectiveOtExtra,
                  nightExtraMinutes: nightPortion,
                  isWeekend: !shift.isWorkingDay(date),
                  isHoliday: holiday != null,
                );
              } else {
                final baseOt = effectiveOtExtra.clamp(0, 480);
                final isWeekend = !shift.isWorkingDay(date);
                overtimeMinutes = isWeekend ? (baseOt * 1.5).toInt() : baseOt;
              }

              if (overtimeMinutes > 0) {
                extraTimeMinutes = math.max(0, extraTimeMinutes - effectiveOtExtra);
              }
            }
          }

          // 6. Penalty calculations by Group rules (with forgiveness per tier)
          double delayPenalty = 0.0;
          if (delayMinutes > 0 && (group?.delayPenaltiesEnabled ?? true)) {
            final g = group;
            if (g != null) {
              if (delayMinutes >= g.delayTier1Min &&
                  delayMinutes <= g.delayTier1Max) {
                delayTier1Occurrences++;
                if (delayTier1Occurrences > g.delayTier1Forgiveness) {
                  delayPenalty = g.delayTier1Penalty;
                }
              } else if (delayMinutes >= g.delayTier2Min &&
                  delayMinutes <= g.delayTier2Max) {
                delayTier2Occurrences++;
                if (delayTier2Occurrences > g.delayTier2Forgiveness) {
                  delayPenalty = g.delayTier2Penalty;
                }
              } else if (delayMinutes >= g.delayTier3Min) {
                delayTier3Occurrences++;
                if (delayTier3Occurrences > g.delayTier3Forgiveness) {
                  delayPenalty = g.delayTier3Penalty;
                }
              }
            }
          }

          double earlyExitPenalty = 0.0;
          if (earlyExitMinutes > 0 &&
              (group?.earlyExitPenaltiesEnabled ?? true)) {
            final g = group;
            if (g != null) {
              if (earlyExitMinutes >= g.earlyExitTier1Min &&
                  earlyExitMinutes <= g.earlyExitTier1Max) {
                earlyExitTier1Occurrences++;
                if (earlyExitTier1Occurrences > g.earlyExitTier1Forgiveness) {
                  earlyExitPenalty = g.earlyExitTier1Penalty;
                }
              } else if (earlyExitMinutes >= g.earlyExitTier2Min &&
                  earlyExitMinutes <= g.earlyExitTier2Max) {
                earlyExitTier2Occurrences++;
                if (earlyExitTier2Occurrences > g.earlyExitTier2Forgiveness) {
                  earlyExitPenalty = g.earlyExitTier2Penalty;
                }
              } else if (earlyExitMinutes >= g.earlyExitTier3Min) {
                earlyExitTier3Occurrences++;
                if (earlyExitTier3Occurrences > g.earlyExitTier3Forgiveness) {
                  earlyExitPenalty = g.earlyExitTier3Penalty;
                }
              }
            }
          }

            penaltyAmount = delayPenalty + earlyExitPenalty;
          }
        }

        if (holiday != null) {
          if (!hasRecord) {
            clockTimeStr = holiday.name;
          } else {
            clockTimeStr = '${holiday.name}\n$clockTimeStr';
          }
          delayMinutes = 0;
          earlyExitMinutes = 0;
          penaltyAmount = 0.0;
        }

        if (dateApprovedRequests.isNotEmpty) {
          final visibleReqTypes = dateApprovedRequests
              .where((r) =>
                  !provider.isNextDayMissingPunchClaimedByPrevNight(r, date, emp))
              .map((r) {
                if (r.type == 'Annual Leave') {
                  return provider.translate('vacation_leave');
                }
                if (r.type == 'Sick Leave') {
                  return provider.translate('sick_leave');
                }
                if (r.type == 'Unpaid Leave') {
                  return provider.translate('unpaid_leave');
                }
                if (r.type == 'Hourly Unpaid Leave') {
                  return provider.translate('hourly_unpaid_leave');
                }
                if (r.type == 'Overtime Approval') {
                  return provider.translate('overtime_approval');
                }
                if (r.type == 'Hourly Leave') {
                  return provider.translate('hourly_leave');
                }
                return r.type;
              })
              .join('\n');

          if (visibleReqTypes.isNotEmpty) {
            if (clockTimeStr == '-' || clockTimeStr.isEmpty) {
              clockTimeStr = visibleReqTypes;
            } else {
              clockTimeStr = '$clockTimeStr\n$visibleReqTypes';
            }
          }

          if (hasFullDayLeave) {
            delayMinutes = 0;
            earlyExitMinutes = 0;
            penaltyAmount = 0.0;
          }
        }

        int deficitMinutes = 0;
        final isWeekendDay = !shift.isWorkingDay(date);
        final isFutureDay = date.isAfter(DateTime.now());
        final isSpecialShiftDay = shift.isSpecialShiftForDate(date);

        if (hasUnexcusedMissedPunch) {
          delayMinutes = 0;
          earlyExitMinutes = 0;
          penaltyAmount = 0.0;
          if (!isWeekendDay && !hasFullDayLeave && holiday == null && !isFutureDay) {
            deficitMinutes = dayShiftDurMins;
            if (approvedHourlyLeaveMinutes > 0) {
              deficitMinutes = math.max(0, deficitMinutes - approvedHourlyLeaveMinutes);
            }
          } else {
            deficitMinutes = 0;
          }
        } else if (isSpecialShiftDay) {
          delayMinutes = 0;
          earlyExitMinutes = 0;
          penaltyAmount = 0.0;
          if (!isWeekendDay && !hasFullDayLeave && holiday == null && !isFutureDay) {
            final effectiveDur = math.max(0, dayShiftDurMins - approvedHourlyLeaveMinutes);
            if (totalActualMinutes < effectiveDur) {
              deficitMinutes = effectiveDur - totalActualMinutes;
            } else {
              deficitMinutes = 0;
            }
          }
        } else {
          final shiftRecords = dateRecords
              .where((r) => r.checkIn.isBefore(shiftEnd))
              .toList();

          if (!isWeekendDay &&
              !hasFullDayLeave &&
              holiday == null &&
              !isFutureDay) {
            deficitMinutes =
                delayMinutes + earlyExitMinutes + unexcusedRestMinutes;

            if (!hasApprovedMissingPunch) {
              int shiftDur = shiftEndMinutes - shiftStartMinutes;
              if (shiftDur < 0) shiftDur += 24 * 60;

              int missingPunchDeficit = 0;
              final hasOnlyOnePunch =
                  dateRecords.length == 1 &&
                  (dateRecords.first.checkIn == dateRecords.first.checkOut ||
                      dateRecords.first.checkOut == null);
              if (hasOnlyOnePunch) {
                missingPunchDeficit = shiftDur;
              } else if (!hasRecord || shiftRecords.isEmpty) {
                missingPunchDeficit = shiftDur;
              } else {
                for (var r in dateRecords) {
                  if (r.checkIn == r.checkOut) {
                    final outMinutes =
                        r.checkOut!.hour * 60 + r.checkOut!.minute;
                    final clampedOut = outMinutes > shiftEndMinutes
                        ? shiftEndMinutes
                        : outMinutes;
                    if (clampedOut > shiftStartMinutes) {
                      missingPunchDeficit += (clampedOut - shiftStartMinutes);
                    }
                  } else if (r.checkOut == null) {
                    final isToday = DateUtils.isSameDay(date, DateTime.now());
                    if (!isToday) {
                      final inMinutes =
                          r.checkIn.hour * 60 + r.checkIn.minute;
                      final clampedIn = inMinutes < shiftStartMinutes
                          ? shiftStartMinutes
                          : inMinutes;
                      if (shiftEndMinutes > clampedIn) {
                        missingPunchDeficit += (shiftEndMinutes - clampedIn);
                      }
                    }
                  }
                }
              }

              deficitMinutes += missingPunchDeficit;
            }

            // Deficit cannot exceed the shift duration for the day
            if (deficitMinutes > dayShiftDurMins) {
              deficitMinutes = dayShiftDurMins;
            }

            // Deduct unused approved hourly leave from deficit
            final unusedHourly = math.max(0, approvedHourlyLeaveMinutes - usedHourlyForDelayAndEarly);
            if (unusedHourly > 0) {
              deficitMinutes = math.max(0, deficitMinutes - unusedHourly);
            }
          } else {
            deficitMinutes = 0;
          }
        }

        int dayUnpaidMinutes = 0;
        for (var req in dateApprovedRequests) {
          if (req.type == 'Unpaid Leave') {
            dayUnpaidMinutes += dayShiftDurMins;
          } else if (req.type == 'Hourly Unpaid Leave') {
            final mins = parseHourlyLeaveDurationMinutes(req.duration);
            dayUnpaidMinutes += mins > 0 ? mins : 60;
          }
        }

        compiledData.add({
          'date': date,
          'hasRecord': hasRecord,
          'attendance': totalActualMinutes,
          'duty': dutyMinutes,
          'rest': restMinutes,
          'delay': delayMinutes,
          'earlyExit': earlyExitMinutes,
          'deficit': deficitMinutes,
          'extraTime': extraTimeMinutes,
          'overtime': overtimeMinutes,
          'clockTime': clockTimeStr,
          'penalty': penaltyAmount,
          'isLeave': hasFullDayLeave || holiday != null,
          'hasFullDayLeave': hasFullDayLeave,
          'hasHourlyLeave': approvedHourlyLeaveMinutes > 0,
          'hourlyLeaveMinutes': approvedHourlyLeaveMinutes,
          'unpaidLeaveMinutes': dayUnpaidMinutes,
          'hasUnpaidLeave': dayUnpaidMinutes > 0,
          'isMissingPunch': hasApprovedMissingPunch,
          'hasUnexcusedMissedPunch': hasUnexcusedMissedPunch,
          'missingPunchTimes': missingPunchTimes,
          'isWeekend': isWeekendDay,
          'requests': allDayRequests,
          'shiftName': shift.name,
          'shiftWorkHours': shiftWorkHoursStr,
          'shiftTiming': '$startTimeStr - $endTimeStr',
          'shiftDurationMinutes': dayShiftDurMins,
          'records': dateRecords,
          'shiftStart': shiftStart,
          'shiftEnd': shiftEnd,
          'breakStart': shift.getBreakStartForDate(date),
          'breakEnd': shift.getBreakEndForDate(date),
          'isFuture': isFutureDay,
          'isHoliday': holiday != null,
          'holidayName': holiday?.name ?? '',
          'hasApprovedMissingPunch': hasApprovedMissingPunch,
        });
      }
    }

    final filteredData = _statusFilter == 'all'
        ? compiledData
        : compiledData.where((r) => _matchesStatusFilter(r, _statusFilter)).toList();

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final pageBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    return Directionality(
      textDirection: provider.currentLanguageDirection,
      child: Scaffold(
        backgroundColor: pageBg,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Unified Controls Toolbar Card
              Padding(
                padding: const EdgeInsets.fromLTRB(20.0, 14.0, 20.0, 10.0),
                child: _buildUnifiedToolbar(
                  provider: provider,
                  subordinates: subordinates,
                  compiledData: compiledData,
                ),
              ),

              // Main content area
              Expanded(
                child: _isLoadingSubordinate && compiledData.isEmpty
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Color(0xFF00BFA5),
                        ),
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildSummaryCards(compiledData),
                          const SizedBox(height: 12),
                          _buildReportTable(
                            filteredData,
                            totalCount: compiledData.length,
                          ),
                        ],
                      ),
              ),
              // Spacer for mobile bottom nav bar
              if (!isWebOrDesktopLayout(context)) const SizedBox(height: 80),
            ],
          ),
        ),
      ),
    );
  }

  String _classifyDayStatus(Map<String, dynamic> row) {
    final isHoliday = row['isHoliday'] as bool? ?? false;
    final isWeekend = row['isWeekend'] as bool? ?? false;
    final isFuture = row['isFuture'] as bool? ?? false;
    final hasRecord = row['hasRecord'] as bool? ?? false;
    final hasFullDayLeave = row['hasFullDayLeave'] as bool? ?? false;
    final hasUnexcusedMissedPunch =
        row['hasUnexcusedMissedPunch'] as bool? ?? false;
    final isMissingPunch = row['isMissingPunch'] as bool? ?? false;
    final hasApprovedMissingPunch =
        row['hasApprovedMissingPunch'] as bool? ?? false;
    final delay = (row['delay'] as int?) ?? 0;
    final overtime = (row['overtime'] as int?) ?? 0;
    final date = row['date'] as DateTime;
    final isToday = DateUtils.isSameDay(date, DateTime.now());
    final records = (row['records'] as List<AttendanceRecord>?) ?? [];
    final hasOpenToday = isToday && records.any((r) => r.checkOut == null);

    if (hasFullDayLeave) return 'leave';
    if (isHoliday && !hasRecord) return 'holiday';
    if (hasUnexcusedMissedPunch) return 'missing';
    if (!hasRecord) {
      if (hasApprovedMissingPunch) return 'missing';
      if (isWeekend) return 'weekend';
      if (isFuture || isToday) return 'upcoming';
      return 'absent';
    }
    if (hasOpenToday) return 'active';
    if (delay > 0) return 'late';
    if (isMissingPunch) return 'missing';
    if (overtime > 0) return 'overtime';
    return 'on_time';
  }

  bool _matchesStatusFilter(Map<String, dynamic> row, String filter) {
    if (filter == 'all') return true;
    final delay = (row['delay'] as int?) ?? 0;
    final overtime = (row['overtime'] as int?) ?? 0;
    final hasRecord = row['hasRecord'] as bool? ?? false;
    final isWeekend = row['isWeekend'] as bool? ?? false;
    final isFuture = row['isFuture'] as bool? ?? false;
    final isHoliday = row['isHoliday'] as bool? ?? false;
    final hasFullDayLeave = row['hasFullDayLeave'] as bool? ?? false;
    final hasHourlyLeave = row['hasHourlyLeave'] as bool? ?? false;
    final hasUnpaidLeave = row['hasUnpaidLeave'] as bool? ?? false;
    final hasApprovedMissingPunch =
        row['hasApprovedMissingPunch'] as bool? ?? false;
    final hasUnexcusedMissedPunch =
        row['hasUnexcusedMissedPunch'] as bool? ?? false;
    final isMissingPunch = row['isMissingPunch'] as bool? ?? false;
    final date = row['date'] as DateTime;
    final isToday = DateUtils.isSameDay(date, DateTime.now());

    switch (filter) {
      case 'late':
        return delay > 0;
      case 'missing':
        return hasUnexcusedMissedPunch || isMissingPunch;
      case 'absent':
        return !hasRecord &&
            !isWeekend &&
            !hasFullDayLeave &&
            !isHoliday &&
            !isFuture &&
            !isToday &&
            !hasApprovedMissingPunch;
      case 'leave':
        return hasFullDayLeave || hasHourlyLeave || hasUnpaidLeave;
      case 'overtime':
        return overtime > 0;
      default:
        return true;
    }
  }

  Widget _buildUnifiedToolbar({
    required AttendanceProvider provider,
    required List<CompanyEmployee> subordinates,
    required List<Map<String, dynamic>> compiledData,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    final filterSpecs = <Map<String, dynamic>>[
      {'id': 'all', 'label': provider.translate('hist_filter_all'), 'color': const Color(0xFF00BFA5)},
      {'id': 'late', 'label': provider.translate('hist_filter_late'), 'color': const Color(0xFFEF4444)},
      {'id': 'missing', 'label': provider.translate('hist_filter_missing'), 'color': const Color(0xFFF59E0B)},
      {'id': 'absent', 'label': provider.translate('hist_filter_absent'), 'color': const Color(0xFFE11D48)},
      {'id': 'leave', 'label': provider.translate('hist_filter_leave'), 'color': const Color(0xFF8B5CF6)},
      {'id': 'overtime', 'label': provider.translate('hist_filter_overtime'), 'color': const Color(0xFF10B981)},
    ];

    int countFor(String id) {
      if (id == 'all') return compiledData.length;
      return compiledData.where((r) => _matchesStatusFilter(r, id)).length;
    }

    Widget buildFilterChips() {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: filterSpecs.map((spec) {
            final id = spec['id'] as String;
            final label = spec['label'] as String;
            final accent = spec['color'] as Color;
            final count = countFor(id);
            final isActive = _statusFilter == id;

            return Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: InkWell(
                borderRadius: BorderRadius.circular(50),
                onTap: () => setState(() => _statusFilter = id),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 160),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    gradient: isActive && id == 'all'
                        ? LinearGradient(
                            colors: isDark
                                ? const [Color(0xFF00F0D8), Color(0xFF00CBB4)]
                                : const [Color(0xFF00E5CE), Color(0xFF00BFA5)],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          )
                        : null,
                    color: isActive
                        ? (id == 'all' ? null : accent.withValues(alpha: isDark ? 0.22 : 0.14))
                        : (isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF1F5F9)),
                    borderRadius: BorderRadius.circular(50),
                    border: Border.all(
                      color: isActive
                          ? (id == 'all'
                              ? const Color(0xFF00BFA5)
                              : accent.withValues(alpha: 0.45))
                          : borderColor,
                      width: 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (id != 'all') ...[
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: isActive
                              ? (id == 'all'
                                  ? const Color(0xFF0A2342)
                                  : accent)
                              : (isDark
                                  ? Colors.white70
                                  : const Color(0xFF475569)),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isActive
                              ? (id == 'all'
                                  ? const Color(0xFF0A2342).withValues(alpha: 0.12)
                                  : accent.withValues(alpha: 0.18))
                              : (isDark
                                  ? Colors.white.withValues(alpha: 0.08)
                                  : Colors.black.withValues(alpha: 0.06)),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          '$count',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: isActive
                                ? (id == 'all'
                                    ? const Color(0xFF0A2342)
                                    : accent)
                                : (isDark
                                    ? Colors.white60
                                    : const Color(0xFF64748B)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.24 : 0.04),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth >= 920;

          if (isDesktop) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Row(
                    children: [
                      if (subordinates.isNotEmpty) ...[
                        ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 240,
                            maxWidth: 330,
                          ),
                          child: _buildEmployeeDropdown(provider, subordinates),
                        ),
                        const SizedBox(width: 14),
                      ],
                      _buildMonthSelector(),
                      const Spacer(),
                      _buildRefreshButton(provider, subordinates),
                      const SizedBox(width: 8),
                      _buildExportButton(
                        provider,
                        subordinates,
                        compiledData,
                        expanded: true,
                      ),
                      const SizedBox(width: 10),
                      _buildAddRequestButton(provider, subordinates),
                    ],
                  ),
                ),
                Divider(height: 1, thickness: 1, color: borderColor),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
                  child: Row(
                    children: [
                      Expanded(child: buildFilterChips()),
                      const SizedBox(width: 12),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF0F172A)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          provider
                              .translate('hist_records_count')
                              .replaceAll('{n}', '${countFor(_statusFilter)}'),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: isDark
                                ? Colors.white60
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          }

          // Mobile / Compact Toolbar
          return Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (subordinates.isNotEmpty) ...[
                      Expanded(
                        child: _buildEmployeeDropdown(provider, subordinates),
                      ),
                      const SizedBox(width: 8),
                    ],
                    _buildRefreshButton(provider, subordinates),
                    const SizedBox(width: 6),
                    _buildExportButton(
                      provider,
                      subordinates,
                      compiledData,
                      expanded: false,
                    ),
                    const SizedBox(width: 6),
                    _buildAddRequestButton(
                      provider,
                      subordinates,
                      isCompact: true,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Center(child: _buildMonthSelector()),
                const SizedBox(height: 10),
                buildFilterChips(),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildClockTimeWidget(
    String text,
    List<String> highlights,
    bool isLeave,
  ) {
    if (isLeave) {
      return Text(
        text,
        style: TextStyle(
          fontSize: 12,
          height: 1.2,
          color: Color(0xFF5B9BFF),
          fontWeight: FontWeight.bold,
        ),
      );
    }

    if (highlights.isEmpty) {
      return Text(
        text,
        style: TextStyle(
          fontSize: 12,
          height: 1.2,
          color:
              ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
        ),
      );
    }

    final pattern = highlights.map((t) => RegExp.escape(t)).join('|');
    final regex = RegExp('($pattern)');
    final matches = regex.allMatches(text);

    if (matches.isEmpty) {
      return Text(
        text,
        style: TextStyle(
          fontSize: 12,
          height: 1.2,
          color:
              ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
        ),
      );
    }

    int lastMatchEnd = 0;
    List<TextSpan> spans = [];

    for (var match in matches) {
      if (match.start > lastMatchEnd) {
        spans.add(TextSpan(text: text.substring(lastMatchEnd, match.start)));
      }
      spans.add(
        TextSpan(
          text: match.group(0),
          style: TextStyle(
            color: Color(0xFF5B9BFF),
            fontWeight: FontWeight.bold,
          ),
        ),
      );
      lastMatchEnd = match.end;
    }
    if (lastMatchEnd < text.length) {
      spans.add(TextSpan(text: text.substring(lastMatchEnd)));
    }

    return RichText(
      text: TextSpan(
        style: TextStyle(
          fontSize: 12,
          height: 1.2,
          color:
              ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
        ),
        children: spans,
      ),
    );
  }

  Widget _buildMonthSelector() {
    final provider = Provider.of<AttendanceProvider>(context, listen: false);
    final monthName = provider.translate('month_${_reportMonth.month}');
    final monthStr = '$monthName ${_reportMonth.year}';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0A2342);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : const Color(0xFFE2E8F0);
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(50),
              onTap: () {
                setState(() {
                  _reportMonth = DateTime(
                    _reportMonth.year,
                    _reportMonth.month - 1,
                  );
                  _selectedDate = null;
                });
              },
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 0.8),
                ),
                child: Icon(
                  isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
                  size: 20,
                  color: textColor,
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_month_rounded,
                  size: 16,
                  color: isDark ? const Color(0xFF00F0D8) : const Color(0xFF00897B),
                ),
                const SizedBox(width: 7),
                Text(
                  monthStr,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.1,
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(50),
              onTap: () {
                setState(() {
                  _reportMonth = DateTime(
                    _reportMonth.year,
                    _reportMonth.month + 1,
                  );
                  _selectedDate = null;
                });
              },
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 0.8),
                ),
                child: Icon(
                  isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                  size: 20,
                  color: textColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCards(List<Map<String, dynamic>> compiledData) {
    final provider = Provider.of<AttendanceProvider>(context);
    int totalAttendance = 0;
    int totalDuty = 0;
    int totalRest = 0;
    int totalDelay = 0;
    int totalEarlyExit = 0;
    int totalDeficit = 0;
    int totalOvertime = 0;
    double totalPenalties = 0.0;
    int activeDays = 0;

    for (var row in compiledData) {
      final hasRecord = row['hasRecord'] as bool;
      final isWeekend = row['isWeekend'] as bool;

      if (hasRecord &&
          (row['attendance'] as int) > 0 &&
          !(row['hasUnexcusedMissedPunch'] as bool? ?? false)) {
        activeDays++;
        totalAttendance += row['attendance'] as int;
        totalDuty += row['duty'] as int;
        totalRest += (row['rest'] ?? 0) as int;
        totalDelay += row['delay'] as int;
        totalEarlyExit += row['earlyExit'] as int;
        totalOvertime += row['overtime'] as int;
        totalPenalties += row['penalty'] as double;
      }

      if (!isWeekend || hasRecord) {
        totalDeficit += (row['deficit'] as int?) ?? 0;
      }
    }

    final String totalAttendanceStr = formatMinutesHHMM(totalAttendance);
    final String totalDutyStr = formatMinutesHHMM(totalDuty);
    final String totalRestStr = formatMinutesHHMM(totalRest);
    final String totalOvertimeStr = formatMinutesHHMM(totalOvertime);
    final String totalDeficitStr = formatMinutesHHMM(totalDeficit);

    int totalUnpaidLeave = 0;
    for (var row in compiledData) {
      totalUnpaidLeave += (row['unpaidLeaveMinutes'] as int?) ?? 0;
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final daysSuffix = provider.translate('hist_days_suffix');
    final penaltyStr = '${NumberFormat('#,##0').format(totalPenalties)} IQD';

    final primaryCards = [
      _buildPrimaryKpiCard(
        label: provider.translate('duty_days'),
        value: '$activeDays $daysSuffix',
        icon: Icons.event_available_rounded,
        accent: isDark ? const Color(0xFF00F0D8) : const Color(0xFF00BFA5),
      ),
      _buildPrimaryKpiCard(
        label: provider.translate('total_attendance'),
        value: totalAttendanceStr,
        icon: Icons.verified_user_outlined,
        accent: const Color(0xFF10B981),
      ),
      _buildPrimaryKpiCard(
        label: provider.translate('total_duty'),
        value: totalDutyStr,
        icon: Icons.schedule_rounded,
        accent: const Color(0xFF2E65FF),
      ),
      _buildPrimaryKpiCard(
        label: provider.translate('overtime'),
        value: totalOvertimeStr,
        icon: Icons.more_time_rounded,
        accent: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
      ),
    ];

    final secondaryMetrics = <Map<String, dynamic>>[
      {
        'label': provider.translate('rest_time'),
        'value': totalRestStr,
        'color': const Color(0xFF009688),
        'active': totalRest > 0,
      },
      {
        'label': provider.translate('delay'),
        'value': formatMinutesHHMM(totalDelay),
        'color': const Color(0xFFEF4444),
        'active': totalDelay > 0,
      },
      {
        'label': provider.translate('early_exit'),
        'value': formatMinutesHHMM(totalEarlyExit),
        'color': const Color(0xFFF59E0B),
        'active': totalEarlyExit > 0,
      },
      {
        'label': provider.translate('deficit'),
        'value': totalDeficitStr,
        'color': const Color(0xFFEF4444),
        'active': totalDeficit > 0,
      },
      {
        'label': provider.translate('penalty'),
        'value': penaltyStr,
        'color': const Color(0xFFE11D48),
        'active': totalPenalties > 0,
      },
      {
        'label': provider.translate('unpaid_leave'),
        'value': formatMinutesHHMM(totalUnpaidLeave),
        'color': const Color(0xFFF59E0B),
        'active': totalUnpaidLeave > 0,
      },
    ];

    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20.0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 900) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Tier 1: 4 Primary KPI Cards
                Row(
                  children: [
                    for (int i = 0; i < primaryCards.length; i++) ...[
                      if (i > 0) const SizedBox(width: 12),
                      Expanded(child: primaryCards[i]),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                // Tier 2: Compact Horizontal Exceptions & Deductions Strip
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: isDark
                        ? const Color(0xFF162032)
                        : const Color(0xFFFFFFFF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: borderColor, width: 1),
                  ),
                  child: Row(
                    children: [
                      for (int i = 0; i < secondaryMetrics.length; i++) ...[
                        if (i > 0)
                          Container(
                            width: 1,
                            height: 22,
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            color: borderColor,
                          ),
                        Expanded(
                          child: _buildSecondaryMetricCell(
                            label: secondaryMetrics[i]['label'] as String,
                            value: secondaryMetrics[i]['value'] as String,
                            color: secondaryMetrics[i]['color'] as Color,
                            isActive: secondaryMetrics[i]['active'] as bool,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            );
          }

          // Mobile: Horizontally scrollable compact KPI pills
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (int i = 0; i < primaryCards.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  SizedBox(width: 142, child: primaryCards[i]),
                ],
                for (final m in secondaryMetrics) ...[
                  const SizedBox(width: 8),
                  _buildMiniSummaryCard(
                    m['label'] as String,
                    m['value'] as String,
                    (m['active'] as bool)
                        ? (m['color'] as Color)
                        : (isDark ? Colors.white54 : const Color(0xFF64748B)),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildPrimaryKpiCard({
    required String label,
    required String value,
    required IconData icon,
    required Color accent,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.16 : 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 19, color: accent),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    value,
                    style: TextStyle(
                      color: isDark ? Colors.white : const Color(0xFF0A2342),
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecondaryMetricCell({
    required String label,
    required String value,
    required Color color,
    required bool isActive,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final muted = isDark ? Colors.white38 : const Color(0xFF94A3B8);

    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(
            color: isActive ? color : muted.withValues(alpha: 0.45),
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 1),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  value,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isActive ? FontWeight.w800 : FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: isActive ? color : muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMiniSummaryCard(String label, String value, Color accentColor) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              value,
              style: TextStyle(
                color: accentColor,
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeaderCell(
    String title, {
    Color? color,
    TextAlign textAlign = TextAlign.start,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10.0, vertical: 12.0),
      child: Text(
        title,
        textAlign: textAlign,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w700,
          fontSize: 11.5,
          letterSpacing: 0.1,
          color: color ??
              (isDark ? Colors.white70 : const Color(0xFF475569)),
        ),
      ),
    );
  }

  ({String label, Color color, IconData icon}) _statusMeta(
    String status,
    AttendanceProvider provider,
  ) {
    switch (status) {
      case 'on_time':
        return (
          label: provider.translate('hist_on_time'),
          color: const Color(0xFF10B981),
          icon: Icons.check_circle_rounded,
        );
      case 'late':
        return (
          label: provider.translate('hist_filter_late'),
          color: const Color(0xFFEF4444),
          icon: Icons.schedule_rounded,
        );
      case 'missing':
        return (
          label: provider.translate('hist_missing_punch'),
          color: const Color(0xFFF59E0B),
          icon: Icons.error_outline_rounded,
        );
      case 'absent':
        return (
          label: provider.translate('hist_absent'),
          color: const Color(0xFFE11D48),
          icon: Icons.cancel_outlined,
        );
      case 'leave':
        return (
          label: provider.translate('hist_leave'),
          color: const Color(0xFF8B5CF6),
          icon: Icons.beach_access_rounded,
        );
      case 'holiday':
        return (
          label: provider.translate('hist_holiday'),
          color: const Color(0xFF06B6D4),
          icon: Icons.celebration_rounded,
        );
      case 'overtime':
        return (
          label: provider.translate('hist_filter_overtime'),
          color: const Color(0xFF059669),
          icon: Icons.more_time_rounded,
        );
      case 'active':
        return (
          label: provider.translate('hist_active_now'),
          color: const Color(0xFF00BFA5),
          icon: Icons.radio_button_checked_rounded,
        );
      case 'weekend':
        return (
          label: provider.translate('hist_weekend'),
          color: const Color(0xFF94A3B8),
          icon: Icons.weekend_outlined,
        );
      default:
        return (
          label: provider.translate('hist_upcoming'),
          color: const Color(0xFF94A3B8),
          icon: Icons.more_horiz_rounded,
        );
    }
  }

  /// Renders paired IN / OUT punch pills respecting RTL (IN on right, OUT on left in Arabic/Kurdish).
  Widget _buildPairedPunchPills({
    required Map<String, dynamic> row,
    required AttendanceProvider provider,
    bool compact = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isLeave = row['isLeave'] as bool? ?? false;
    final isHoliday = row['isHoliday'] as bool? ?? false;
    final hasRecord = row['hasRecord'] as bool? ?? false;
    final records = (row['records'] as List<AttendanceRecord>?) ?? [];
    final clockTimeRaw = (row['clockTime'] as String?) ?? '-';
    final missingHighlights =
        (row['missingPunchTimes'] as List<String>?) ?? [];

    if (!hasRecord && (isLeave || isHoliday)) {
      final accent =
          isHoliday ? const Color(0xFF06B6D4) : const Color(0xFF8B5CF6);
      final label = clockTimeRaw.replaceAll('\n', ' • ');
      return Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 3 : 5,
        ),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: isDark ? 0.18 : 0.1),
          borderRadius: BorderRadius.circular(50),
          border: Border.all(
            color: accent.withValues(alpha: 0.35),
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isHoliday ? Icons.celebration_rounded : Icons.beach_access_rounded,
              size: 13,
              color: accent,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: compact ? 11 : 11.5,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (records.isNotEmpty) {
      final sorted = List<AttendanceRecord>.from(records)
        ..sort((a, b) => a.checkIn.compareTo(b.checkIn));
      final date = row['date'] as DateTime;
      final isToday = DateUtils.isSameDay(date, DateTime.now());
      final shown = compact ? sorted.take(2).toList() : sorted;

      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (int i = 0; i < shown.length; i++) ...[
            if (i > 0) const SizedBox(height: 4),
            Builder(
              builder: (context) {
                final rec = shown[i];
                final isMissedIn = rec.checkIn == rec.checkOut;
                final inStr =
                    isMissedIn ? '--:--' : DateFormat('HH:mm').format(rec.checkIn);
                final outStr = rec.checkOut != null
                    ? DateFormat('HH:mm').format(rec.checkOut!)
                    : (isToday
                        ? provider.translate('hist_active_now')
                        : provider.translate('hist_missing_punch'));
                final inMissing = isMissedIn;
                final outMissing = rec.checkOut == null && !isToday;
                final outActive = rec.checkOut == null && isToday;
                final inHighlighted = missingHighlights.contains(inStr);
                final outHighlighted = missingHighlights.contains(outStr);

                return Wrap(
                  spacing: 5,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // In RTL (Kurdish/Arabic), first child renders on the RIGHT => IN right, OUT left.
                    _buildSingleTimeChip(
                      label: provider.translate('hist_in_label'),
                      time: inStr,
                      color: inMissing
                          ? const Color(0xFFEF4444)
                          : (inHighlighted
                              ? const Color(0xFF2E65FF)
                              : (isDark
                                  ? const Color(0xFF00F0D8)
                                  : const Color(0xFF00897B))),
                      isMissing: inMissing,
                      compact: compact,
                    ),
                    Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.arrow_back_rounded
                          : Icons.arrow_forward_rounded,
                      size: 12,
                      color: isDark ? Colors.white30 : const Color(0xFFCBD5E1),
                    ),
                    _buildSingleTimeChip(
                      label: provider.translate('hist_out_label'),
                      time: outStr,
                      color: outMissing
                          ? const Color(0xFFF59E0B)
                          : (outActive
                              ? const Color(0xFF00BFA5)
                              : (outHighlighted
                                  ? const Color(0xFF2E65FF)
                                  : (isDark
                                      ? Colors.white70
                                      : const Color(0xFF334155)))),
                      isMissing: outMissing,
                      compact: compact,
                    ),
                  ],
                );
              },
            ),
          ],
          if (compact && sorted.length > 2)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '+${sorted.length - 2}',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
            ),
        ],
      );
    }

    if (clockTimeRaw == '-' || clockTimeRaw.trim().isEmpty) {
      return Text(
        '—',
        style: TextStyle(
          fontSize: 13,
          color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
          fontWeight: FontWeight.w600,
        ),
      );
    }

    return _buildClockTimeWidget(
      clockTimeRaw,
      missingHighlights,
      isLeave,
    );
  }

  Widget _buildSingleTimeChip({
    required String label,
    required String time,
    required Color color,
    required bool isMissing,
    bool compact = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3.5,
      ),
      decoration: BoxDecoration(
        color: isMissing
            ? color.withValues(alpha: isDark ? 0.2 : 0.12)
            : (isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9)),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(
          color: isMissing
              ? color.withValues(alpha: 0.45)
              : (isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : const Color(0xFFE2E8F0)),
          width: 0.8,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 9 : 9.5,
              fontWeight: FontWeight.w800,
              color: color.withValues(alpha: 0.85),
            ),
          ),
          const SizedBox(width: 4),
          Text(
            time,
            style: TextStyle(
              fontSize: compact ? 10.5 : 11.5,
              fontWeight: FontWeight.w700,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: isMissing
                  ? color
                  : (isDark ? Colors.white : const Color(0xFF0F172A)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricValueCell({
    required String text,
    required bool isHighlighted,
    required Color highlightColor,
    bool isPill = false,
    bool isBold = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMuted = text == '-' || text == '—' || text == '00:00';

    if (isMuted) {
      return Text(
        '—',
        style: TextStyle(
          fontSize: 12.5,
          color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
          fontWeight: FontWeight.w500,
        ),
      );
    }

    if (isHighlighted && isPill) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: highlightColor.withValues(alpha: isDark ? 0.2 : 0.12),
          borderRadius: BorderRadius.circular(50),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w800,
            fontFeatures: const [FontFeature.tabularFigures()],
            color: highlightColor,
          ),
        ),
      );
    }

    return Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontSize: 12.5,
        fontWeight: (isHighlighted || isBold) ? FontWeight.w700 : FontWeight.w600,
        fontFeatures: const [FontFeature.tabularFigures()],
        color: isHighlighted
            ? highlightColor
            : (isDark ? Colors.white : const Color(0xFF1E293B)),
      ),
    );
  }

  Widget _buildReportTable(
    List<Map<String, dynamic>> compiledData, {
    int totalCount = 0,
  }) {
    final provider = Provider.of<AttendanceProvider>(context);
    final subordinates = _getSubordinates(provider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final cardSurface = isDark ? const Color(0xFF141E30) : Colors.white;
    final headerBgColor =
        isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9);

    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20.0),
        child: LayoutBuilder(
          builder: (context, outerConstraints) {
            final isMobile = outerConstraints.maxWidth < 860;

            if (compiledData.isEmpty) {
              return Container(
                decoration: BoxDecoration(
                  color: cardSurface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: borderColor, width: 1),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: const Color(0xFF00BFA5)
                            .withValues(alpha: isDark ? 0.14 : 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _statusFilter != 'all'
                            ? Icons.filter_alt_off_rounded
                            : Icons.calendar_month_rounded,
                        size: 28,
                        color: isDark
                            ? const Color(0xFF00F0D8)
                            : const Color(0xFF00897B),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      _statusFilter != 'all' && totalCount > 0
                          ? provider.translate('hist_no_matching_days')
                          : provider.translate('no_records'),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: isDark ? Colors.white70 : const Color(0xFF475569),
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (_statusFilter != 'all') ...[
                      const SizedBox(height: 14),
                      NeuButton(
                        height: 36,
                        fontSize: 12.5,
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        onPressed: () => setState(() => _statusFilter = 'all'),
                        icon: const Icon(Icons.clear_all_rounded, size: 16),
                        label: provider.translate('hist_clear_filter'),
                      ),
                    ],
                  ],
                ),
              );
            }

            if (isMobile) {
              return _buildMobileDailyCards(
                compiledData: compiledData,
                provider: provider,
                subordinates: subordinates,
              );
            }

            // Desktop: Full-Width High-Readability Monthly Table
            const columnWidths = <int, TableColumnWidth>{
              0: FlexColumnWidth(1.65), // Date & Shift
              1: FlexColumnWidth(2.45), // Clock Time (IN / OUT paired pills)
              2: FlexColumnWidth(0.95), // Attendance
              3: FlexColumnWidth(0.85), // Rest
              4: FlexColumnWidth(0.95), // Duty
              5: FlexColumnWidth(0.90), // Delay
              6: FlexColumnWidth(0.90), // Early Exit
              7: FlexColumnWidth(0.90), // Deficit
              8: FlexColumnWidth(0.85), // Extra
              9: FlexColumnWidth(0.90), // Overtime
              10: FlexColumnWidth(1.15), // Penalty
              11: FixedColumnWidth(58), // Status dot + chevron
            };

            final tableWidth = math.max(outerConstraints.maxWidth, 1220.0);

            return Container(
              decoration: BoxDecoration(
                color: cardSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: borderColor, width: 1),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: isDark ? 0.28 : 0.04),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(19),
                child: Scrollbar(
                  controller: _tableHorizontalController,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _tableHorizontalController,
                    scrollDirection: Axis.horizontal,
                    physics: const ClampingScrollPhysics(),
                    child: SizedBox(
                      width: tableWidth,
                      height: outerConstraints.maxHeight,
                      child: Column(
                        children: [
                          // Sticky Header (no vertical dividers)
                          Container(
                            decoration: BoxDecoration(
                              color: headerBgColor,
                              border: Border(
                                bottom: BorderSide(
                                  color: borderColor,
                                  width: 1.0,
                                ),
                              ),
                            ),
                            child: Table(
                              columnWidths: columnWidths,
                              defaultVerticalAlignment:
                                  TableCellVerticalAlignment.middle,
                              children: [
                                TableRow(
                                  children: [
                                    _buildHeaderCell(provider.translate('date')),
                                    _buildHeaderCell(
                                      provider.translate('clock_time'),
                                      color: isDark
                                          ? const Color(0xFF00F0D8)
                                          : const Color(0xFF00796B),
                                    ),
                                    _buildHeaderCell(
                                      provider.translate('attendance'),
                                    ),
                                    _buildHeaderCell(
                                      provider.translate('rest_time'),
                                    ),
                                    _buildHeaderCell(provider.translate('duty')),
                                    _buildHeaderCell(
                                      provider.translate('delay'),
                                      color: const Color(0xFFEF4444),
                                    ),
                                    _buildHeaderCell(
                                      provider.translate('early_exit'),
                                      color: const Color(0xFFF59E0B),
                                    ),
                                    _buildHeaderCell(
                                      provider.translate('deficit'),
                                      color: const Color(0xFFEF4444),
                                    ),
                                    _buildHeaderCell(
                                      provider.translate('extra_time'),
                                    ),
                                    _buildHeaderCell(
                                      provider.translate('overtime'),
                                      color: isDark
                                          ? const Color(0xFF34D399)
                                          : const Color(0xFF059669),
                                    ),
                                    _buildHeaderCell(
                                      provider.translate('penalty'),
                                      color: const Color(0xFFE11D48),
                                    ),
                                    const SizedBox.shrink(),
                                  ],
                                ),
                              ],
                            ),
                          ),

                          // Scrollable Body with zebra striping & hover highlight
                          Expanded(
                            child: RefreshIndicator(
                              color: const Color(0xFF00BFA5),
                              onRefresh: () async {
                                final activeEmpId = _resolveActiveEmployeeId(
                                  provider,
                                  subordinates,
                                );
                                if (activeEmpId.isNotEmpty) {
                                  _loadSubordinateRecords(provider, activeEmpId);
                                }
                              },
                              child: Scrollbar(
                                controller: _tableVerticalController,
                                thumbVisibility: true,
                                child: ListView.builder(
                                  controller: _tableVerticalController,
                                  physics: const AlwaysScrollableScrollPhysics(
                                    parent: BouncingScrollPhysics(),
                                  ),
                                  itemCount: compiledData.length,
                                  itemBuilder: (context, index) {
                                    final row = compiledData[index];
                                    final date = row['date'] as DateTime;
                                    final isSelected = _selectedDate != null &&
                                        DateUtils.isSameDay(_selectedDate, date);
                                    final isWeekend =
                                        row['isWeekend'] as bool? ?? false;
                                    final isLeave =
                                        row['isLeave'] as bool? ?? false;
                                    final hasRecord =
                                        row['hasRecord'] as bool? ?? false;
                                    final dayRequests =
                                        (row['requests'] as List<Request>?) ??
                                            [];
                                    final dayNameEng = DateFormat('EEEE')
                                        .format(date)
                                        .toLowerCase();
                                    final translatedDay =
                                        provider.translate(dayNameEng);
                                    final shortDate =
                                        DateFormat('dd MMM').format(date);
                                    final shiftName =
                                        (row['shiftName'] as String?) ?? '';
                                    final shiftWorkHours =
                                        (row['shiftWorkHours'] as String?) ?? '';
                                    final status = _classifyDayStatus(row);
                                    final meta = _statusMeta(status, provider);

                                    final attendanceVal =
                                        (row['attendance'] as int?) ?? 0;
                                    final restVal = (row['rest'] as int?) ?? 0;
                                    final dutyVal = (row['duty'] as int?) ?? 0;
                                    final delayVal = (row['delay'] as int?) ?? 0;
                                    final earlyExitVal =
                                        (row['earlyExit'] as int?) ?? 0;
                                    final deficitVal =
                                        (row['deficit'] as int?) ?? 0;
                                    final extraTimeVal =
                                        (row['extraTime'] as int?) ?? 0;
                                    final overtimeVal =
                                        (row['overtime'] as int?) ?? 0;
                                    final penaltyVal =
                                        (row['penalty'] as double?) ?? 0.0;
                                    final penaltyStr = penaltyVal > 0
                                        ? '${NumberFormat('#,##0').format(penaltyVal)} IQD'
                                        : '-';

                                    // Explicit opaque base colors for smooth hover without grey flash
                                    final baseBg = isSelected
                                        ? (isDark
                                            ? const Color(0xFF0E3A3C)
                                            : const Color(0xFFE6FCF8))
                                        : (isWeekend
                                            ? (isDark
                                                ? const Color(0xFF101827)
                                                : const Color(0xFFF1F5F9))
                                            : (index.isOdd
                                                ? (isDark
                                                    ? const Color(0xFF172235)
                                                    : const Color(0xFFF8FAFC))
                                                : cardSurface));

                                    final hoverBg = isSelected
                                        ? baseBg
                                        : (isDark
                                            ? const Color(0xFF1E2D45)
                                            : const Color(0xFFECFEFA));

                                    return _HistoryTableRow(
                                      baseColor: baseBg,
                                      hoverColor: hoverBg,
                                      borderColor: borderColor,
                                      isSelected: isSelected,
                                      onTap: () {
                                        setState(() => _selectedDate = date);
                                        _showDayRequestsDialog(
                                          context,
                                          provider,
                                          row,
                                        );
                                      },
                                      child: Table(
                                        columnWidths: columnWidths,
                                        defaultVerticalAlignment:
                                            TableCellVerticalAlignment.middle,
                                        children: [
                                          TableRow(
                                            children: [
                                              // Date & Shift
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 10,
                                                ),
                                                child: Row(
                                                  children: [
                                                    if (isSelected)
                                                      Container(
                                                        width: 3.5,
                                                        height: 28,
                                                        margin:
                                                            const EdgeInsetsDirectional
                                                                .only(end: 7),
                                                        decoration: BoxDecoration(
                                                          color: const Color(
                                                            0xFF00BFA5,
                                                          ),
                                                          borderRadius:
                                                              BorderRadius
                                                                  .circular(3),
                                                        ),
                                                      ),
                                                    Expanded(
                                                      child: Column(
                                                        crossAxisAlignment:
                                                            CrossAxisAlignment
                                                                .start,
                                                        mainAxisSize:
                                                            MainAxisSize.min,
                                                        children: [
                                                          Row(
                                                            children: [
                                                              Flexible(
                                                                child: Text(
                                                                  '$translatedDay, $shortDate',
                                                                  maxLines: 1,
                                                                  overflow:
                                                                      TextOverflow
                                                                          .ellipsis,
                                                                  style: TextStyle(
                                                                    fontSize: 12.5,
                                                                    fontWeight: isSelected
                                                                        ? FontWeight.w800
                                                                        : FontWeight.w700,
                                                                    color: isSelected
                                                                        ? (isDark
                                                                            ? const Color(0xFF00F0D8)
                                                                            : const Color(0xFF00796B))
                                                                        : (isWeekend
                                                                            ? (isDark
                                                                                ? Colors.white54
                                                                                : const Color(0xFF64748B))
                                                                            : (isDark
                                                                                ? Colors.white
                                                                                : const Color(0xFF0F172A))),
                                                                  ),
                                                                ),
                                                              ),
                                                              if (dayRequests
                                                                  .isNotEmpty) ...[
                                                                const SizedBox(
                                                                    width: 6),
                                                                Container(
                                                                  padding:
                                                                      const EdgeInsets
                                                                          .symmetric(
                                                                    horizontal: 6,
                                                                    vertical: 1.5,
                                                                  ),
                                                                  decoration:
                                                                      BoxDecoration(
                                                                    color: const Color(
                                                                            0xFF2E65FF)
                                                                        .withValues(
                                                                            alpha: 0.14),
                                                                    borderRadius:
                                                                        BorderRadius
                                                                            .circular(50),
                                                                  ),
                                                                  child: Text(
                                                                    '${dayRequests.length}',
                                                                    style:
                                                                        const TextStyle(
                                                                      color: Color(
                                                                          0xFF2E65FF),
                                                                      fontSize: 10,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w800,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ],
                                                            ],
                                                          ),
                                                          if (shiftName
                                                              .isNotEmpty) ...[
                                                            const SizedBox(
                                                                height: 3),
                                                            Container(
                                                              padding:
                                                                  const EdgeInsets
                                                                      .symmetric(
                                                                horizontal: 6,
                                                                vertical: 1.5,
                                                              ),
                                                              decoration:
                                                                  BoxDecoration(
                                                                color: (isDark
                                                                        ? Colors
                                                                            .white
                                                                        : Colors
                                                                            .black)
                                                                    .withValues(
                                                                  alpha: 0.055,
                                                                ),
                                                                borderRadius:
                                                                    BorderRadius
                                                                        .circular(
                                                                  6,
                                                                ),
                                                              ),
                                                              child: Text(
                                                                shiftWorkHours
                                                                        .isNotEmpty
                                                                    ? '$shiftName • $shiftWorkHours'
                                                                    : shiftName,
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow
                                                                        .ellipsis,
                                                                style: TextStyle(
                                                                  fontSize: 10,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w600,
                                                                  color: isDark
                                                                      ? Colors
                                                                          .white60
                                                                      : const Color(
                                                                          0xFF64748B),
                                                                ),
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              // Clock Time (tapping edits punches)
                                              InkWell(
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                                onTap: () =>
                                                    _openEmployeeDayPunchDialog(
                                                  context,
                                                  provider,
                                                  subordinates,
                                                  date,
                                                  row,
                                                ),
                                                child: Padding(
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    horizontal: 10,
                                                    vertical: 8,
                                                  ),
                                                  child: _buildPairedPunchPills(
                                                    row: row,
                                                    provider: provider,
                                                  ),
                                                ),
                                              ),
                                              // Attendance
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                child: _buildMetricValueCell(
                                                  text: isLeave && !hasRecord
                                                      ? '-'
                                                      : formatMinutes(
                                                          attendanceVal),
                                                  isHighlighted: false,
                                                  highlightColor:
                                                      const Color(0xFF10B981),
                                                  isBold: attendanceVal > 0,
                                                ),
                                              ),
                                              // Rest Time
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                child: _buildMetricValueCell(
                                                  text: isLeave && !hasRecord
                                                      ? '-'
                                                      : formatMinutes(restVal),
                                                  isHighlighted: restVal > 0,
                                                  highlightColor:
                                                      const Color(0xFF009688),
                                                ),
                                              ),
                                              // Duty
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                child: _buildMetricValueCell(
                                                  text: isLeave && !hasRecord
                                                      ? '-'
                                                      : formatMinutes(dutyVal),
                                                  isHighlighted: false,
                                                  highlightColor:
                                                      const Color(0xFF2E65FF),
                                                  isBold: dutyVal > 0,
                                                ),
                                              ),
                                              // Delay
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                child: _buildMetricValueCell(
                                                  text: formatMinutes(delayVal),
                                                  isHighlighted: delayVal > 0,
                                                  highlightColor:
                                                      const Color(0xFFEF4444),
                                                  isPill: true,
                                                ),
                                              ),
                                              // Early Exit
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                child: _buildMetricValueCell(
                                                  text: formatMinutes(
                                                      earlyExitVal),
                                                  isHighlighted:
                                                      earlyExitVal > 0,
                                                  highlightColor:
                                                      const Color(0xFFF59E0B),
                                                  isPill: true,
                                                ),
                                              ),
                                              // Deficit
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                child: _buildMetricValueCell(
                                                  text:
                                                      formatMinutes(deficitVal),
                                                  isHighlighted: deficitVal > 0,
                                                  highlightColor:
                                                      const Color(0xFFEF4444),
                                                ),
                                              ),
                                              // Extra Time
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                child: _buildMetricValueCell(
                                                  text: formatMinutes(
                                                      extraTimeVal),
                                                  isHighlighted:
                                                      extraTimeVal > 0,
                                                  highlightColor:
                                                      const Color(0xFFF59E0B),
                                                ),
                                              ),
                                              // Overtime
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                child: _buildMetricValueCell(
                                                  text: formatMinutes(
                                                      overtimeVal),
                                                  isHighlighted:
                                                      overtimeVal > 0,
                                                  highlightColor: isDark
                                                      ? const Color(0xFF34D399)
                                                      : const Color(0xFF059669),
                                                  isPill: true,
                                                ),
                                              ),
                                              // Penalty
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 10,
                                                  vertical: 8,
                                                ),
                                                child: _buildMetricValueCell(
                                                  text: penaltyStr,
                                                  isHighlighted: penaltyVal > 0,
                                                  highlightColor:
                                                      const Color(0xFFE11D48),
                                                ),
                                              ),
                                              // Status dot + chevron
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 6,
                                                ),
                                                child: Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment.end,
                                                  children: [
                                                    Tooltip(
                                                      message: meta.label,
                                                      child: Container(
                                                        width: 8,
                                                        height: 8,
                                                        decoration:
                                                            BoxDecoration(
                                                          color: meta.color,
                                                          shape:
                                                              BoxShape.circle,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    Icon(
                                                      Directionality.of(context) ==
                                                              TextDirection.rtl
                                                          ? Icons
                                                              .chevron_left_rounded
                                                          : Icons
                                                              .chevron_right_rounded,
                                                      size: 18,
                                                      color: isDark
                                                          ? Colors.white30
                                                          : const Color(
                                                              0xFFCBD5E1),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    );
                                  },
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildMobileDailyCards({
    required List<Map<String, dynamic>> compiledData,
    required AttendanceProvider provider,
    required List<CompanyEmployee> subordinates,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardSurface = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);

    return RefreshIndicator(
      color: const Color(0xFF00BFA5),
      onRefresh: () async {
        final activeEmpId = _resolveActiveEmployeeId(provider, subordinates);
        if (activeEmpId.isNotEmpty) {
          _loadSubordinateRecords(provider, activeEmpId);
        }
      },
      child: ListView.separated(
        padding: const EdgeInsets.only(bottom: 12),
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        itemCount: compiledData.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) {
          final row = compiledData[index];
          final date = row['date'] as DateTime;
          final isSelected = _selectedDate != null &&
              DateUtils.isSameDay(_selectedDate, date);
          final isWeekend = row['isWeekend'] as bool? ?? false;
          final isLeave = row['isLeave'] as bool? ?? false;
          final hasRecord = row['hasRecord'] as bool? ?? false;
          final shiftName = (row['shiftName'] as String?) ?? '';
          final dutyVal = (row['duty'] as int?) ?? 0;
          final dayRequests = (row['requests'] as List<Request>?) ?? [];
          final status = _classifyDayStatus(row);
          final meta = _statusMeta(status, provider);
          final showBadge =
              status != 'on_time' && status != 'upcoming';
          final dayNameShort = provider
              .translate(DateFormat('EEEE').format(date).toLowerCase());
          final monthShort = DateFormat('MMM').format(date);

          return Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () {
                setState(() => _selectedDate = date);
                _showDayRequestsDialog(context, provider, row);
              },
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 11,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? (isDark
                          ? const Color(0xFF0E3A3C)
                          : const Color(0xFFE6FCF8))
                      : (isWeekend
                          ? (isDark
                              ? const Color(0xFF141E30)
                              : const Color(0xFFF1F5F9))
                          : cardSurface),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isSelected
                        ? const Color(0xFF00BFA5).withValues(alpha: 0.5)
                        : borderColor,
                    width: 1,
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // Date Badge
                    Container(
                      width: 50,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        color: status == 'late' ||
                                status == 'missing' ||
                                status == 'absent'
                            ? meta.color.withValues(alpha: isDark ? 0.18 : 0.1)
                            : (isDark
                                ? const Color(0xFF0F172A)
                                : const Color(0xFFF1F5F9)),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            '${date.day}',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              height: 1.1,
                              fontFeatures: const [
                                FontFeature.tabularFigures()
                              ],
                              color: status == 'late' ||
                                      status == 'missing' ||
                                      status == 'absent'
                                  ? meta.color
                                  : (isDark
                                      ? Colors.white
                                      : const Color(0xFF0A2342)),
                            ),
                          ),
                          Text(
                            monthShort,
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? Colors.white54
                                  : const Color(0xFF64748B),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 11),
                    // Center: Day name + Shift + Paired IN/OUT pills
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  dayNameShort,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.white
                                        : const Color(0xFF0F172A),
                                  ),
                                ),
                              ),
                              if (shiftName.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    '• $shiftName',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: isDark
                                          ? Colors.white54
                                          : const Color(0xFF64748B),
                                    ),
                                  ),
                                ),
                              ],
                              if (dayRequests.isNotEmpty) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2E65FF)
                                        .withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: Text(
                                    '${dayRequests.length}',
                                    style: const TextStyle(
                                      color: Color(0xFF2E65FF),
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),
                          _buildPairedPunchPills(
                            row: row,
                            provider: provider,
                            compact: true,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Trailing: Duty total + Exception badge
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isLeave && !hasRecord
                              ? '—'
                              : (dutyVal > 0 ? formatMinutesHHMM(dutyVal) : '—'),
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                            color: dutyVal > 0
                                ? (isDark
                                    ? Colors.white
                                    : const Color(0xFF0A2342))
                                : (isDark
                                    ? Colors.white24
                                    : const Color(0xFFCBD5E1)),
                          ),
                        ),
                        if (showBadge) ...[
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color:
                                  meta.color.withValues(alpha: isDark ? 0.2 : 0.12),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Text(
                              meta.label,
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: meta.color,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(width: 2),
                    Icon(
                      Directionality.of(context) == TextDirection.rtl
                          ? Icons.chevron_left_rounded
                          : Icons.chevron_right_rounded,
                      size: 18,
                      color: isDark ? Colors.white30 : const Color(0xFFCBD5E1),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmployeeDropdown(
    AttendanceProvider provider,
    List<CompanyEmployee> subordinates,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final itemTextColor = isDark ? Colors.white : const Color(0xFF0A2342);
    final mutedTextColor =
        isDark ? Colors.white54 : const Color(0xFF64748B);
    final menuBgColor = isDark ? const Color(0xFF1E293B) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : const Color(0xFFE2E8F0);
    final tealAccent =
        isDark ? const Color(0xFF00F0D8) : const Color(0xFF00897B);
    final hoverBg = isDark
        ? const Color(0xFF24344D)
        : const Color(0xFFECFEFA);
    final selectedBg = isDark
        ? const Color(0xFF0E3A3C)
        : const Color(0xFFE6FCF8);

    // Preserve the active app font (UniQaidar for Kurdish, NotoSansArabic for Arabic)
    final activeFontFamily = provider.currentLanguage == 'ku'
        ? 'UniQaidar'
        : provider.currentLanguage == 'ar'
            ? 'NotoSansArabic'
            : Theme.of(context).textTheme.bodyMedium?.fontFamily;
    const fontFallback = ['UniQaidar', 'Speda', 'NotoSansArabic', 'NotoSans'];

    final seenIds = <String>{};
    final uniqueSubordinates =
        subordinates.where((e) => seenIds.add(e.id)).toList();
    final activeId = _resolveActiveEmployeeId(provider, uniqueSubordinates);

    final baseTheme = Theme.of(context);
    final empById = {for (final e in uniqueSubordinates) e.id: e};

    String initialOf(String name) {
      final trimmed = name.trim();
      if (trimmed.isEmpty) return '?';
      return String.fromCharCode(trimmed.runes.first).toUpperCase();
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final menuWidth = math.max(constraints.maxWidth, 340.0);

        return Container(
          height: 44,
          padding: const EdgeInsetsDirectional.only(start: 10, end: 4),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: 1),
          ),
          child: Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: tealAccent.withValues(alpha: isDark ? 0.16 : 0.12),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(
                  Icons.person_outline_rounded,
                  size: 16,
                  color: tealAccent,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Theme(
                  data: baseTheme.copyWith(
                    canvasColor: menuBgColor,
                    textTheme: baseTheme.textTheme.apply(
                      fontFamily: activeFontFamily,
                      fontFamilyFallback: fontFallback,
                    ),
                    menuButtonTheme: MenuButtonThemeData(
                      style: ButtonStyle(
                        foregroundColor: WidgetStateProperty.all(itemTextColor),
                        overlayColor: WidgetStateProperty.resolveWith((states) {
                          if (states.contains(WidgetState.pressed)) {
                            return tealAccent.withValues(alpha: 0.16);
                          }
                          if (states.contains(WidgetState.hovered) ||
                              states.contains(WidgetState.focused)) {
                            return hoverBg;
                          }
                          return null;
                        }),
                      ),
                    ),
                  ),
                  child: DropdownMenu<String>(
                    key: ValueKey(
                      'emp_dropdown_${activeId}_${uniqueSubordinates.length}_${provider.currentLanguage}',
                    ),
                    initialSelection: activeId,
                    enableFilter: true,
                    enableSearch: true,
                    menuHeight: 380,
                    expandedInsets: EdgeInsets.zero,
                    trailingIcon: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      size: 20,
                      color: mutedTextColor,
                    ),
                    selectedTrailingIcon: Icon(
                      Icons.keyboard_arrow_up_rounded,
                      size: 20,
                      color: tealAccent,
                    ),
                    menuStyle: MenuStyle(
                      backgroundColor: WidgetStateProperty.all(menuBgColor),
                      surfaceTintColor:
                          WidgetStateProperty.all(Colors.transparent),
                      elevation: WidgetStateProperty.all(12),
                      shadowColor: WidgetStateProperty.all(
                        Colors.black.withValues(alpha: isDark ? 0.45 : 0.14),
                      ),
                      padding: WidgetStateProperty.all(
                        const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                      ),
                      minimumSize: WidgetStateProperty.all(Size(menuWidth, 0)),
                      maximumSize:
                          WidgetStateProperty.all(Size(menuWidth, 380)),
                      shape: WidgetStateProperty.all(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(color: borderColor, width: 1),
                        ),
                      ),
                    ),
                    inputDecorationTheme: const InputDecorationTheme(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                    textStyle: TextStyle(
                      color: itemTextColor,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      fontFamily: activeFontFamily,
                      fontFamilyFallback: fontFallback,
                    ),
                    filterCallback: (entries, filter) {
                      final q = filter.trim().toLowerCase();
                      if (q.isEmpty) return entries;
                      return entries.where((entry) {
                        final emp = empById[entry.value];
                        if (emp == null) {
                          return entry.label.toLowerCase().contains(q);
                        }
                        return emp.name.toLowerCase().contains(q) ||
                            emp.id.toLowerCase().contains(q) ||
                            emp.position.toLowerCase().contains(q);
                      }).toList();
                    },
                    dropdownMenuEntries: uniqueSubordinates.map((emp) {
                      final isSelected = emp.id == activeId;
                      final hasCode = emp.id.trim().isNotEmpty;
                      final hasPos = emp.position.trim().isNotEmpty;

                      return DropdownMenuEntry<String>(
                        value: emp.id,
                        label: hasCode ? '${emp.name}  #${emp.id}' : emp.name,
                        style: ButtonStyle(
                          minimumSize: WidgetStateProperty.all(
                            const Size(0, 50),
                          ),
                          padding: WidgetStateProperty.all(
                            const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                          ),
                          shape: WidgetStateProperty.all(
                            RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          backgroundColor:
                              WidgetStateProperty.resolveWith((states) {
                            if (isSelected) return selectedBg;
                            if (states.contains(WidgetState.hovered) ||
                                states.contains(WidgetState.focused)) {
                              return hoverBg;
                            }
                            return Colors.transparent;
                          }),
                          foregroundColor:
                              WidgetStateProperty.all(itemTextColor),
                          textStyle: WidgetStateProperty.all(
                            TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              fontFamily: activeFontFamily,
                              fontFamilyFallback: fontFallback,
                            ),
                          ),
                        ),
                        labelWidget: SizedBox(
                          width: menuWidth - 40,
                          child: Row(
                            children: [
                              Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  gradient: isSelected
                                      ? LinearGradient(
                                          colors: isDark
                                              ? const [
                                                  Color(0xFF00F0D8),
                                                  Color(0xFF00CBB4),
                                                ]
                                              : const [
                                                  Color(0xFF00E5CE),
                                                  Color(0xFF00BFA5),
                                                ],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        )
                                      : null,
                                  color: isSelected
                                      ? null
                                      : tealAccent.withValues(
                                          alpha: isDark ? 0.14 : 0.1,
                                        ),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text(
                                  initialOf(emp.name),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w800,
                                    fontFamily: activeFontFamily,
                                    fontFamilyFallback: fontFallback,
                                    color: isSelected
                                        ? const Color(0xFF0A2342)
                                        : tealAccent,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            emp.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: isSelected
                                                  ? FontWeight.w800
                                                  : FontWeight.w600,
                                              fontFamily: activeFontFamily,
                                              fontFamilyFallback: fontFallback,
                                              color: isSelected
                                                  ? (isDark
                                                      ? const Color(0xFF00F0D8)
                                                      : const Color(0xFF00695C))
                                                  : itemTextColor,
                                            ),
                                          ),
                                        ),
                                        if (hasCode) ...[
                                          const SizedBox(width: 6),
                                          Directionality(
                                            textDirection: TextDirection.ltr,
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 1.5,
                                              ),
                                              decoration: BoxDecoration(
                                                color: isSelected
                                                    ? tealAccent.withValues(
                                                        alpha: isDark
                                                            ? 0.22
                                                            : 0.16,
                                                      )
                                                    : (isDark
                                                        ? Colors.white
                                                            .withValues(
                                                            alpha: 0.08,
                                                          )
                                                        : const Color(
                                                            0xFFF1F5F9,
                                                          )),
                                                borderRadius:
                                                    BorderRadius.circular(50),
                                                border: Border.all(
                                                  color: isSelected
                                                      ? tealAccent.withValues(
                                                          alpha: 0.4,
                                                        )
                                                      : borderColor,
                                                  width: 0.8,
                                                ),
                                              ),
                                              child: Text(
                                                '#${emp.id}',
                                                style: TextStyle(
                                                  fontSize: 10.5,
                                                  fontWeight: FontWeight.w800,
                                                  fontFeatures: const [
                                                    FontFeature.tabularFigures()
                                                  ],
                                                  color: isSelected
                                                      ? tealAccent
                                                      : mutedTextColor,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                    if (hasPos) ...[
                                      const SizedBox(height: 1),
                                      Text(
                                        emp.position,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                          fontFamily: activeFontFamily,
                                          fontFamilyFallback: fontFallback,
                                          color: mutedTextColor,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              if (isSelected) ...[
                                const SizedBox(width: 6),
                                Icon(
                                  Icons.check_circle_rounded,
                                  size: 17,
                                  color: tealAccent,
                                ),
                              ],
                            ],
                          ),
                        ),
                      );
                    }).toList(),
                    onSelected: (val) {
                      if (val != null) {
                        if (_selectedEmployeeId != val) {
                          setState(() {
                            _selectedEmployeeId = val;
                            _selectedDate = null;
                            _subordinateRecords = [];
                            _subordinateRequests = [];
                          });
                          _loadSubordinateRecords(provider, val);
                        } else if (_subordinateRecords.isEmpty) {
                          _loadSubordinateRecords(provider, val);
                        }
                      }
                    },
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildRefreshButton(
    AttendanceProvider provider,
    List<CompanyEmployee> subordinates,
  ) {
    return NeuIconButton(
      size: 44,
      variant: NeuButtonVariant.whitePill,
      tooltip: provider.translate('refresh'),
      icon: _isLoadingSubordinate
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFF2E65FF),
              ),
            )
          : const Icon(Icons.refresh_rounded, size: 20),
      onPressed: _isLoadingSubordinate
          ? null
          : () async {
              final activeEmpId = _resolveActiveEmployeeId(provider, subordinates);
              if (activeEmpId.isNotEmpty) {
                _loadSubordinateRecords(provider, activeEmpId);
              }
            },
    );
  }

  Widget _buildAddRequestButton(
    AttendanceProvider provider,
    List<CompanyEmployee> subordinates, {
    bool isCompact = false,
  }) {
    final activeEmpId = _resolveActiveEmployeeId(provider, subordinates);
    final isClosed = _selectedDate != null && provider.isMonthClosed(_selectedDate!);
    if (isCompact) {
      return NeuIconButton(
        size: 44,
        variant: NeuButtonVariant.primary,
        tooltip: provider.translate('new_request'),
        icon: Icon(isClosed ? Icons.lock_outline : Icons.add, size: 20),
        onPressed: isClosed
            ? () {
                AppSnackBar.warning(
                  context,
                  provider.translate('cannot_modify_closed_month'),
                );
              }
            : () {
                showNewRequestDialog(
                  context: context,
                  provider: provider,
                  initialEmployeeId: activeEmpId,
                  initialDate: _selectedDate,
                  onSubmitted: () {
                    _loadSubordinateRecords(provider, activeEmpId);
                  },
                );
              },
      );
    }
    return NeuButton(
      onPressed: isClosed
          ? () {
              AppSnackBar.warning(
                context,
                provider.translate('cannot_modify_closed_month'),
              );
            }
          : () {
              showNewRequestDialog(
                context: context,
                provider: provider,
                initialEmployeeId: activeEmpId,
                initialDate: _selectedDate,
                onSubmitted: () {
                  _loadSubordinateRecords(provider, activeEmpId);
                },
              );
            },
      icon: Icon(isClosed ? Icons.lock_outline : Icons.add),
      label: provider.translate('new_request'),
    );
  }

  Widget _buildExportButton(
    AttendanceProvider provider,
    List<CompanyEmployee> subordinates,
    List<Map<String, dynamic>> records, {
    bool expanded = false,
  }) {
    Future<void> handleExport() async {
      final activeEmpId = _resolveActiveEmployeeId(provider, subordinates);
      final employee = provider.employees.firstWhere(
        (e) => e.id == activeEmpId,
        orElse: () =>
            provider.currentEmployee ??
            CompanyEmployee(
              id: activeEmpId,
              name: 'Employee',
              email: '',
              position: '',
            ),
      );

      AppSnackBar.info(
        context,
        provider.translate('export_to_pdf'),
      );

      await ExportService.exportHistoryToPdf(
        records: records,
        employee: employee,
        month: _reportMonth,
        profile: provider.companyProfile,
        languageCode: provider.currentLanguage,
      );
    }

    if (expanded) {
      return NeuButton(
        height: 42,
        fontSize: 13,
        variant: NeuButtonVariant.danger,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        icon: const Icon(Icons.picture_as_pdf_rounded, size: 17),
        label: provider.translate('hist_export_pdf'),
        onPressed: handleExport,
      );
    }

    return NeuIconButton(
      size: 42,
      variant: NeuButtonVariant.danger,
      tooltip: provider.translate('export_to_pdf'),
      icon: const Icon(Icons.picture_as_pdf_rounded, size: 19),
      onPressed: handleExport,
    );
  }

  void _openEmployeeDayPunchDialog(
    BuildContext context,
    AttendanceProvider provider,
    List<CompanyEmployee> subordinates,
    DateTime date,
    Map<String, dynamic> row,
  ) {
    final activeEmpId = _resolveActiveEmployeeId(provider, subordinates);
    final emp = provider.employees
            .where((e) => e.id == activeEmpId)
            .firstOrNull ??
        subordinates.where((e) => e.id == activeEmpId).firstOrNull ??
        provider.currentEmployee ??
        CompanyEmployee(
          id: activeEmpId,
          name: provider.userName,
          email: provider.email,
          position: provider.position,
        );

    final canManagePunches = provider.isHRManager ||
        AttendanceProvider.isEmployeeHROrAdmin(provider.currentEmployee) ||
        provider.canEditCompanyInfo ||
        provider.isSuperAdmin ||
        provider.currentEmployee?.role == 'hr' ||
        provider.currentEmployee?.role == 'admin';

    showEmployeeDayPunchDialog(
      context: context,
      emp: emp,
      selectedDate: date,
      fallbackShiftName: row['shiftName'] as String?,
      allowPunchEdits: canManagePunches,
      onChanged: () {
        if (mounted && activeEmpId.isNotEmpty) {
          _loadSubordinateRecords(provider, activeEmpId);
        }
      },
    );
  }

  void _showDayRequestsDialog(
    BuildContext context,
    AttendanceProvider provider,
    Map<String, dynamic> rowData,
  ) {
    final date = rowData['date'] as DateTime;
    final dayNameEng = DateFormat('EEEE').format(date).toLowerCase();
    final translatedDay = provider.translate(dayNameEng);
    final formattedDateStr =
        '$translatedDay, ${_formatLocalizedDate(date, provider)}';
    final List<Request> requests = List<Request>.from(
        (rowData['requests'] as List<Request>?) ?? []);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0A2342);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final isDayMonthClosed = provider.isMonthClosed(date) ||
        provider.isDateStringInClosedMonth(rowData['date'] ?? date);
    final status = _classifyDayStatus(rowData);
    final meta = _statusMeta(status, provider);
    final shiftName = (rowData['shiftName'] as String?) ?? '';
    final shiftWorkHours = (rowData['shiftWorkHours'] as String?) ?? '';
    final shiftTiming = (rowData['shiftTiming'] as String?) ?? '';
    final isLeave = rowData['isLeave'] as bool? ?? false;
    final hasRecord = rowData['hasRecord'] as bool? ?? false;
    final penaltyVal = (rowData['penalty'] as double?) ?? 0.0;
    final subordinates = _getSubordinates(provider);
    final isWide = MediaQuery.of(context).size.width >= 800;
    final textDirection = provider.currentLanguageDirection;

    Widget buildDrawerBody(
      BuildContext ctx,
      StateSetter setDialogState, {
      bool isSheet = false,
    }) {
      final metrics = <Map<String, dynamic>>[
        {
          'label': provider.translate('attendance'),
          'value': isLeave && !hasRecord
              ? '—'
              : formatMinutesHHMM((rowData['attendance'] as int?) ?? 0),
          'color': const Color(0xFF10B981),
          'active': ((rowData['attendance'] as int?) ?? 0) > 0,
        },
        {
          'label': provider.translate('rest_time'),
          'value': isLeave && !hasRecord
              ? '—'
              : formatMinutesHHMM((rowData['rest'] as int?) ?? 0),
          'color': const Color(0xFF009688),
          'active': ((rowData['rest'] as int?) ?? 0) > 0,
        },
        {
          'label': provider.translate('duty'),
          'value': isLeave && !hasRecord
              ? '—'
              : formatMinutesHHMM((rowData['duty'] as int?) ?? 0),
          'color': const Color(0xFF2E65FF),
          'active': ((rowData['duty'] as int?) ?? 0) > 0,
        },
        {
          'label': provider.translate('delay'),
          'value': formatMinutesHHMM((rowData['delay'] as int?) ?? 0),
          'color': const Color(0xFFEF4444),
          'active': ((rowData['delay'] as int?) ?? 0) > 0,
        },
        {
          'label': provider.translate('early_exit'),
          'value': formatMinutesHHMM((rowData['earlyExit'] as int?) ?? 0),
          'color': const Color(0xFFF59E0B),
          'active': ((rowData['earlyExit'] as int?) ?? 0) > 0,
        },
        {
          'label': provider.translate('deficit'),
          'value': formatMinutesHHMM((rowData['deficit'] as int?) ?? 0),
          'color': const Color(0xFFEF4444),
          'active': ((rowData['deficit'] as int?) ?? 0) > 0,
        },
        {
          'label': provider.translate('extra_time'),
          'value': formatMinutesHHMM((rowData['extraTime'] as int?) ?? 0),
          'color': const Color(0xFFF59E0B),
          'active': ((rowData['extraTime'] as int?) ?? 0) > 0,
        },
        {
          'label': provider.translate('overtime'),
          'value': formatMinutesHHMM((rowData['overtime'] as int?) ?? 0),
          'color': isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
          'active': ((rowData['overtime'] as int?) ?? 0) > 0,
        },
        {
          'label': provider.translate('penalty'),
          'value': penaltyVal > 0
              ? '${NumberFormat('#,##0').format(penaltyVal)} IQD'
              : '0',
          'color': const Color(0xFFE11D48),
          'active': penaltyVal > 0,
        },
      ];

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (isSheet) ...[
            const SizedBox(height: 10),
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(50),
                ),
              ),
            ),
          ],
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: meta.color.withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(meta.icon, color: meta.color, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              provider.translate('hist_day_details'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: textColor,
                                fontSize: 16.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: meta.color
                                  .withValues(alpha: isDark ? 0.2 : 0.12),
                              borderRadius: BorderRadius.circular(50),
                            ),
                            child: Text(
                              meta.label,
                              style: TextStyle(
                                color: meta.color,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formattedDateStr,
                        style: TextStyle(
                          color: isDark
                              ? Colors.white60
                              : const Color(0xFF64748B),
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (shiftName.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? const Color(0xFF0F172A)
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(50),
                            border: Border.all(color: borderColor, width: 0.9),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.schedule_rounded,
                                size: 13,
                                color: isDark
                                    ? const Color(0xFF00F0D8)
                                    : const Color(0xFF00897B),
                              ),
                              const SizedBox(width: 5),
                              Flexible(
                                child: Text(
                                  shiftTiming.isNotEmpty
                                      ? '$shiftName • $shiftTiming${shiftWorkHours.isNotEmpty && shiftWorkHours != '-' ? ' ($shiftWorkHours)' : ''}'
                                      : shiftName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? Colors.white70
                                        : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: const Icon(Icons.close_rounded),
                  splashRadius: 20,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ],
            ),
          ),

          Divider(height: 1, thickness: 1, color: borderColor),

          // Scrollable Drawer Body
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              physics: const BouncingScrollPhysics(),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Closed month warning banner
                  if (isDayMonthClosed) ...[
                    Container(
                      margin: const EdgeInsets.only(bottom: 14),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade900.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.amber.shade700.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.lock_rounded,
                            size: 16,
                            color: Colors.amber.shade400,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              provider.translate('cannot_modify_closed_month'),
                              style: TextStyle(
                                color: isDark
                                    ? Colors.amber.shade300
                                    : Colors.amber.shade900,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Punches summary + Edit Punches action
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF0F172A)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: borderColor, width: 1),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                provider.translate('clock_time'),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.white70
                                      : const Color(0xFF475569),
                                ),
                              ),
                            ),
                            InkWell(
                              borderRadius: BorderRadius.circular(50),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                _openEmployeeDayPunchDialog(
                                  context,
                                  provider,
                                  subordinates,
                                  date,
                                  rowData,
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF00BFA5)
                                      .withValues(alpha: isDark ? 0.16 : 0.12),
                                  borderRadius: BorderRadius.circular(50),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.edit_outlined,
                                      size: 13,
                                      color: isDark
                                          ? const Color(0xFF00F0D8)
                                          : const Color(0xFF00796B),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      provider.translate('hist_edit_punches'),
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? const Color(0xFF00F0D8)
                                            : const Color(0xFF00796B),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _buildPairedPunchPills(
                          row: rowData,
                          provider: provider,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 14),

                  // Visual Horizontal Day Timeline Bar
                  _DayTimelineBar(
                    date: date,
                    shiftStart: rowData['shiftStart'] as DateTime?,
                    shiftEnd: rowData['shiftEnd'] as DateTime?,
                    breakStartStr: (rowData['breakStart'] as String?) ?? '',
                    breakEndStr: (rowData['breakEnd'] as String?) ?? '',
                    records: (rowData['records'] as List<AttendanceRecord>?) ??
                        const [],
                    isDark: isDark,
                    title: provider.translate('hist_day_timeline'),
                    scheduledLabel: provider.translate('hist_scheduled'),
                    actualLabel: provider.translate('hist_actual'),
                    breakLabel: provider.translate('hist_break_window'),
                  ),

                  const SizedBox(height: 14),

                  // 3x3 Metrics Grid
                  Text(
                    provider.translate('hist_metrics_breakdown'),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: textColor,
                    ),
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: metrics.length,
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 8,
                      crossAxisSpacing: 8,
                      mainAxisExtent: 64,
                    ),
                    itemBuilder: (_, idx) {
                      final m = metrics[idx];
                      final isActive = m['active'] as bool;
                      final color = m['color'] as Color;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: isActive
                              ? color.withValues(alpha: isDark ? 0.12 : 0.06)
                              : (isDark
                                  ? const Color(0xFF0F172A)
                                  : const Color(0xFFF8FAFC)),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isActive
                                ? color.withValues(alpha: 0.28)
                                : borderColor,
                            width: 1,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              m['label'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: isDark
                                    ? Colors.white54
                                    : const Color(0xFF64748B),
                              ),
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(
                                m['value'] as String,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures()
                                  ],
                                  color: isActive
                                      ? color
                                      : (isDark
                                          ? Colors.white38
                                          : const Color(0xFF94A3B8)),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 18),

                  // Requests Section
                  Row(
                    children: [
                      Text(
                        provider.translate('hist_requests_for_date'),
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: textColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF2E65FF)
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          '${requests.length}',
                          style: const TextStyle(
                            color: Color(0xFF2E65FF),
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  if (requests.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 26,
                      ),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF0F172A)
                            : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: borderColor, width: 1),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.article_outlined,
                            size: 28,
                            color: isDark
                                ? Colors.white30
                                : const Color(0xFF94A3B8),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            provider.translate('no_requests'),
                            style: TextStyle(
                              color: textColor,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            provider.translate('no_requests_for_date'),
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: isDark
                                  ? Colors.white54
                                  : const Color(0xFF64748B),
                              fontSize: 12,
                              height: 1.4,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    for (int index = 0; index < requests.length; index++) ...[
                      if (index > 0) const SizedBox(height: 10),
                      Builder(
                        builder: (_) {
                          final req = requests[index];
                          final isReqClosed = isDayMonthClosed ||
                              provider.isDateStringInClosedMonth(req.date);
                          final canManageThis = !isReqClosed &&
                              (provider.isHRManager ||
                                  AttendanceProvider.isEmployeeHROrAdmin(
                                      provider.currentEmployee) ||
                                  provider.canEditCompanyInfo ||
                                  provider.isSuperAdmin ||
                                  provider.currentEmployee?.role == 'hr' ||
                                  provider.currentEmployee?.role == 'admin');
                          final canApprove =
                              canManageThis && req.status != 'Approved';
                          final canReject =
                              canManageThis && req.status != 'Rejected';

                          return _buildRequestDetailCard(
                            req,
                            provider,
                            isDark,
                            textColor,
                            onApprove: canApprove
                                ? () async {
                                    final activeEmpId =
                                        _resolveActiveEmployeeId(
                                            provider, _getSubordinates(provider));
                                    final empId =
                                        req.employeeId ?? activeEmpId;
                                    await provider.updateRequestStatus(
                                        empId, req.id, 'Approved');
                                    setDialogState(() {
                                      final idx = requests
                                          .indexWhere((r) => r.id == req.id);
                                      if (idx != -1) {
                                        requests[idx] = requests[idx]
                                            .copyWith(status: 'Approved');
                                        rowData['requests'] = requests;
                                      }
                                    });
                                    _loadSubordinateRecords(
                                        provider, activeEmpId);
                                    if (context.mounted) {
                                      AppSnackBar.success(
                                          context,
                                          provider
                                              .translate('request_approved'));
                                    }
                                  }
                                : null,
                            onReject: canReject
                                ? () async {
                                    final activeEmpId =
                                        _resolveActiveEmployeeId(
                                            provider, _getSubordinates(provider));
                                    final empId =
                                        req.employeeId ?? activeEmpId;
                                    await provider.updateRequestStatus(
                                        empId, req.id, 'Rejected');
                                    setDialogState(() {
                                      final idx = requests
                                          .indexWhere((r) => r.id == req.id);
                                      if (idx != -1) {
                                        requests[idx] = requests[idx]
                                            .copyWith(status: 'Rejected');
                                        rowData['requests'] = requests;
                                      }
                                    });
                                    _loadSubordinateRecords(
                                        provider, activeEmpId);
                                    if (context.mounted) {
                                      AppSnackBar.error(
                                          context,
                                          provider
                                              .translate('request_rejected'));
                                    }
                                  }
                                : null,
                            onDelete: isReqClosed
                                ? null
                                : () async {
                                    final confirm = await showDialog<bool>(
                                      context: ctx,
                                      builder: (c) => AlertDialog(
                                        backgroundColor: isDark
                                            ? const Color(0xFF1E293B)
                                            : Colors.white,
                                        shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(18),
                                        ),
                                        title: Row(
                                          children: [
                                            const Icon(
                                              Icons.delete_outline,
                                              color: Colors.redAccent,
                                            ),
                                            const SizedBox(width: 8),
                                            Flexible(
                                              child: Text(
                                                provider.translate(
                                                    'delete_request'),
                                                style: TextStyle(
                                                  color: textColor,
                                                  fontSize: 17,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        content: Text(
                                          provider.translate(
                                              'confirm_delete_request'),
                                          style: TextStyle(
                                            color: textColor.withValues(
                                                alpha: 0.8),
                                            fontSize: 14,
                                          ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(c).pop(false),
                                            child: Text(
                                              provider.translate('cancel'),
                                              style: TextStyle(
                                                color: textColor.withValues(
                                                    alpha: 0.6),
                                              ),
                                            ),
                                          ),
                                          ElevatedButton(
                                            onPressed: () =>
                                                Navigator.of(c).pop(true),
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.redAccent,
                                              foregroundColor: Colors.white,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(50),
                                              ),
                                            ),
                                            child: Text(
                                                provider.translate('delete')),
                                          ),
                                        ],
                                      ),
                                    );

                                    if (confirm != true) return;

                                    final activeEmpId =
                                        _resolveActiveEmployeeId(
                                            provider, _getSubordinates(provider));
                                    final empId =
                                        req.employeeId ?? activeEmpId;

                                    await provider.deleteRequest(empId, req.id);

                                    setDialogState(() {
                                      requests
                                          .removeWhere((r) => r.id == req.id);
                                      rowData['requests'] = requests;
                                    });

                                    _loadSubordinateRecords(
                                        provider, activeEmpId);

                                    if (context.mounted) {
                                      AppSnackBar.error(
                                        context,
                                        provider.translate('request_deleted'),
                                      );
                                    }
                                  },
                          );
                        },
                      ),
                    ],
                ],
              ),
            ),
          ),

          // Sticky Footer
          Divider(height: 1, thickness: 1, color: borderColor),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 14),
            child: Row(
              children: [
                if (!isDayMonthClosed)
                  Expanded(
                    child: NeuButton(
                      height: 42,
                      fontSize: 13,
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: provider.translate('new_request'),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        final activeEmpId = _resolveActiveEmployeeId(
                            provider, _getSubordinates(provider));
                        showNewRequestDialog(
                          context: context,
                          provider: provider,
                          initialEmployeeId: activeEmpId,
                          initialDate: date,
                          onSubmitted: () {
                            _loadSubordinateRecords(provider, activeEmpId);
                          },
                        );
                      },
                    ),
                  ),
                if (!isDayMonthClosed) const SizedBox(width: 10),
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 11,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(50),
                      side: BorderSide(color: borderColor, width: 1),
                    ),
                  ),
                  child: Text(
                    provider.translate('close'),
                    style: TextStyle(
                      color: textColor.withValues(alpha: 0.8),
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    if (isWide) {
      // Desktop: Slide-over Drawer Panel aligned to directional end
      showGeneralDialog(
        context: context,
        barrierDismissible: true,
        barrierLabel: provider.translate('close'),
        barrierColor: Colors.black.withValues(alpha: 0.42),
        transitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (ctx, _, __) {
          return Directionality(
            textDirection: textDirection,
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Material(
                color: Colors.transparent,
                child: Container(
                  width: 470,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1E293B) : Colors.white,
                    borderRadius: const BorderRadiusDirectional.only(
                      topStart: Radius.circular(24),
                      bottomStart: Radius.circular(24),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color:
                            Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
                        blurRadius: 32,
                        offset: const Offset(-6, 0),
                      ),
                    ],
                  ),
                  child: SafeArea(
                    child: StatefulBuilder(
                      builder: (dialogCtx, setDialogState) =>
                          buildDrawerBody(ctx, setDialogState),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
        transitionBuilder: (ctx, anim, _, child) {
          final isRtl = textDirection == TextDirection.rtl;
          final begin = Offset(isRtl ? -1.0 : 1.0, 0);
          final curved =
              CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
          return SlideTransition(
            position: Tween<Offset>(begin: begin, end: Offset.zero)
                .animate(curved),
            child: child,
          );
        },
      );
    } else {
      // Mobile: Rounded Bottom Sheet
      showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.transparent,
        builder: (ctx) {
          return Directionality(
            textDirection: textDirection,
            child: Container(
              height: MediaQuery.of(ctx).size.height * 0.88,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(26),
                ),
              ),
              child: SafeArea(
                top: false,
                child: StatefulBuilder(
                  builder: (dialogCtx, setDialogState) =>
                      buildDrawerBody(ctx, setDialogState, isSheet: true),
                ),
              ),
            ),
          );
        },
      );
    }
  }

  Widget _buildRequestDetailCard(
    Request req,
    AttendanceProvider provider,
    bool isDark,
    Color textColor, {
    VoidCallback? onDelete,
    VoidCallback? onApprove,
    VoidCallback? onReject,
  }) {
    final statusColor = req.statusColor;
    final statusLabel = _translateRequestStatus(req.status, provider);
    final typeLabel = _translateRequestType(req.type, provider);

    IconData typeIcon = Icons.assignment_outlined;
    if (req.type.contains('Leave')) {
      typeIcon = Icons.beach_access_rounded;
    } else if (req.type == 'Change Shift') {
      typeIcon = Icons.swap_horiz_rounded;
    } else if (req.type == 'Missing Punch' ||
        req.type == 'Forgot to Clock Out') {
      typeIcon = Icons.fingerprint;
    } else if (req.type.contains('Overtime')) {
      typeIcon = Icons.more_time_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: textColor.withValues(alpha: isDark ? 0.12 : 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Type and Status
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(typeIcon, size: 18, color: statusColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      typeLabel,
                      style: TextStyle(
                        color: textColor,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      req.date
                          .replaceAll('January', provider.translate('month_1'))
                          .replaceAll('February', provider.translate('month_2'))
                          .replaceAll('March', provider.translate('month_3'))
                          .replaceAll('April', provider.translate('month_4'))
                          .replaceAll('May', provider.translate('month_5'))
                          .replaceAll('June', provider.translate('month_6'))
                          .replaceAll('July', provider.translate('month_7'))
                          .replaceAll('August', provider.translate('month_8'))
                          .replaceAll('September', provider.translate('month_9'))
                          .replaceAll('October', provider.translate('month_10'))
                          .replaceAll('November', provider.translate('month_11'))
                          .replaceAll('December', provider.translate('month_12')),
                      style: TextStyle(
                        color: textColor.withValues(alpha: 0.5),
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: statusColor.withValues(alpha: 0.3),
                    width: 1,
                  ),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              if (onDelete != null) ...[
                const SizedBox(width: 8),
                Tooltip(
                  message: provider.translate('delete_request'),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: onDelete,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.redAccent.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Colors.redAccent.withValues(alpha: 0.25),
                          width: 1,
                        ),
                      ),
                      child: const Icon(
                        Icons.delete_outline,
                        size: 18,
                        color: Colors.redAccent,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),

          const SizedBox(height: 12),

          // Duration or Shift details
          if (req.type == 'Change Shift' && req.targetShiftId != null) ...[
            _buildDetailRow(
              icon: Icons.schedule,
              label: provider.translate('target_shift'),
              value: provider.shifts
                  .firstWhere(
                    (s) => s.id == req.targetShiftId,
                    orElse: () => WorkShift(
                      id: '',
                      name: 'Unknown',
                      startTime: '',
                      endTime: '',
                    ),
                  )
                  .name,
              textColor: textColor,
            ),
          ] else if (req.duration.isNotEmpty) ...[
            _buildDetailRow(
              icon: Icons.timer_outlined,
              label: provider.translate('duration'),
              value: req.duration
                  .replaceAll('Clock In:', provider.translate('clock_in_colon'))
                  .replaceAll('Clock Out:', provider.translate('clock_out_colon'))
                  .replaceAll(RegExp(r'\bDays\b', caseSensitive: false), provider.translate('unit_days'))
                  .replaceAll(RegExp(r'\bDay\b', caseSensitive: false), provider.translate('day_unit')),
              textColor: textColor,
            ),
          ],

          // Note
          if (req.note != null && req.note!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            _buildDetailRow(
              icon: Icons.notes_rounded,
              label: provider.translate('note'),
              value: req.note!,
              textColor: textColor,
            ),
          ],

          // Detailed Approval Workflow Timeline
          _buildWorkflowTimeline(
            req: req,
            provider: provider,
            isDark: isDark,
            textColor: textColor,
          ),

          // Action buttons: Delete / Reject / Approve
          if (onDelete != null || onReject != null || onApprove != null) ...[
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (onDelete != null)
                  TextButton.icon(
                    onPressed: onDelete,
                    icon: const Icon(
                      Icons.delete_outline,
                      size: 16,
                      color: Colors.redAccent,
                    ),
                    label: Text(
                      provider.translate('delete_request'),
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.redAccent.withValues(alpha: 0.08),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: BorderSide(
                          color: Colors.redAccent.withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox.shrink(),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (onReject != null) ...[
                      TextButton.icon(
                        onPressed: onReject,
                        icon: const Icon(
                          Icons.close_rounded,
                          size: 16,
                          color: Colors.redAccent,
                        ),
                        label: Text(
                          provider.translate('reject'),
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        style: TextButton.styleFrom(
                          backgroundColor: Colors.redAccent.withValues(alpha: 0.08),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(
                              color: Colors.redAccent.withValues(alpha: 0.25),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    if (onApprove != null)
                      ElevatedButton.icon(
                        onPressed: onApprove,
                        icon: const Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Colors.white,
                        ),
                        label: Text(
                          provider.translate('approve'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF2EBD96),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                          elevation: 0,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWorkflowTimeline({
    required Request req,
    required AttendanceProvider provider,
    required bool isDark,
    required Color textColor,
  }) {
    // 1. Submitter Resolution
    String submitterName = 'Employee';
    String submitterRole = 'Staff';
    CompanyEmployee? submitterEmp;
    if (req.employeeId != null && req.employeeId!.isNotEmpty) {
      submitterEmp = provider.employees.where(
        (e) => e.id == req.employeeId || e.email == req.employeeId,
      ).firstOrNull;
      if (submitterEmp != null) {
        submitterName = submitterEmp.name;
        submitterRole = submitterEmp.position.isNotEmpty ? submitterEmp.position : submitterEmp.role;
      } else if (provider.currentEmployee != null &&
          (provider.currentEmployee!.id == req.employeeId ||
           provider.currentEmployee!.name == req.employeeId)) {
        submitterEmp = provider.currentEmployee;
        submitterName = provider.currentEmployee!.name;
        submitterRole = provider.currentEmployee!.position;
      }
    } else if (provider.currentEmployee != null) {
      submitterEmp = provider.currentEmployee;
      submitterName = provider.currentEmployee!.name;
      submitterRole = provider.currentEmployee!.position;
    }

    // 2. Submission Date & Time
    DateTime submitDate = DateTime.now();
    if (req.createdAt != null && req.createdAt!.isNotEmpty) {
      submitDate = DateTime.tryParse(req.createdAt!) ?? submitDate;
    } else {
      try {
        if (req.date.contains(' - ')) {
          submitDate = DateFormat('MMMM d, yyyy').parse(req.date.split(' - ')[0].trim());
        } else {
          submitDate = DateFormat('MMMM d, yyyy').parse(req.date.trim());
        }
        submitDate = DateTime(submitDate.year, submitDate.month, submitDate.day, 8, 30);
      } catch (_) {}
    }
    final formattedSubmitDate = _formatLocalizedDateTime(submitDate, provider);

    // 3. Structure Supervisor Resolution
    String supervisorName = provider.translate('role_supervisor');
    String supervisorRole = provider.translate('role_supervisor');
    if (req.supervisorActionBy != null && req.supervisorActionBy!.isNotEmpty) {
      final sMatch = provider.employees.where(
        (e) => e.id == req.supervisorActionBy || e.name.toLowerCase() == req.supervisorActionBy!.toLowerCase(),
      ).firstOrNull;
      if (sMatch != null) {
        supervisorName = sMatch.name;
        supervisorRole = sMatch.position.isNotEmpty ? sMatch.position : provider.translate('role_supervisor');
      }
    } else {
      // Find supervisor of the employee's structure
      if (submitterEmp?.structureId != null && submitterEmp!.structureId!.isNotEmpty) {
        final struct = provider.structures.where((s) => s.id == submitterEmp!.structureId).firstOrNull;
        if (struct?.supervisorId != null) {
          final sMatch = provider.employees.where((e) => e.id == struct!.supervisorId).firstOrNull;
          if (sMatch != null) {
            supervisorName = sMatch.name;
            supervisorRole = sMatch.position.isNotEmpty ? sMatch.position : provider.translate('role_supervisor');
          }
        }
      }
    }
    supervisorRole = _translateRole(supervisorRole, provider);

    DateTime supervisorDate = submitDate.add(const Duration(minutes: 30));
    if (req.supervisorActionDate != null && req.supervisorActionDate!.isNotEmpty) {
      supervisorDate = DateTime.tryParse(req.supervisorActionDate!) ?? supervisorDate;
    }
    final formattedSupervisorDate = _formatLocalizedDateTime(supervisorDate, provider);

    // 4. HR Manager Resolution
    String hrName = provider.translate('role_hr_manager');
    String hrRole = provider.translate('role_hr_manager');
    final hrActionTarget = req.hrActionBy ?? (req.supervisorActionBy == null ? req.actionBy : null);
    if (hrActionTarget != null && hrActionTarget.isNotEmpty) {
      final hMatch = provider.employees.where(
        (e) => e.id == hrActionTarget || e.name.toLowerCase() == hrActionTarget.toLowerCase(),
      ).firstOrNull;
      if (hMatch != null) {
        hrName = hMatch.name;
        hrRole = hMatch.position.isNotEmpty ? hMatch.position : provider.translate('role_hr_manager');
      }
    } else {
      final hrEmp = provider.employees.where(
        (e) => (e.role == 'hr' || e.role == 'admin') && e.id != req.employeeId,
      ).firstOrNull ?? provider.employees.where((e) => e.role == 'hr' || e.role == 'admin').firstOrNull;
      if (hrEmp != null) {
        hrName = hrEmp.name;
        hrRole = hrEmp.position.isNotEmpty ? hrEmp.position : provider.translate('role_hr_manager');
      }
    }
    hrRole = _translateRole(hrRole, provider);

    DateTime hrDate = supervisorDate.add(const Duration(minutes: 30));
    final hrDateTarget = req.hrActionDate ?? (req.supervisorActionDate == null ? req.actionDate : null);
    if (hrDateTarget != null && hrDateTarget.isNotEmpty) {
      hrDate = DateTime.tryParse(hrDateTarget) ?? hrDate;
    }
    final formattedHrDate = _formatLocalizedDateTime(hrDate, provider);

    final isApproved = req.status == 'Approved';
    final isRejected = req.status == 'Rejected';

    // Badge status styling
    final Color overallColor = isApproved
        ? const Color(0xFF10B981)
        : (isRejected
            ? const Color(0xFFEF4444)
            : (req.status == 'Pending HR' ? const Color(0xFF8B5CF6) : const Color(0xFFF59E0B)));

    final IconData overallIcon = isApproved
        ? Icons.check_circle_rounded
        : (isRejected
            ? Icons.cancel_rounded
            : Icons.hourglass_top_rounded);

    // Determine Step 2 (Supervisor) State
    final bool isSupApproved = req.supervisorStatus == 'Approved' ||
        (req.supervisorActionBy != null && req.status != 'Rejected') ||
        (req.status == 'Pending HR' && req.supervisorActionBy != null);
    final bool isSupRejected = req.supervisorStatus == 'Rejected' ||
        (isRejected && req.supervisorActionBy != null && req.hrActionBy == null);
    final bool isSupPending = req.status == 'Pending Supervisor';
    final bool isSupBypassed = req.supervisorActionBy == null && (req.status == 'Pending HR' || req.status == 'Approved');

    Color supColor;
    IconData supIcon;
    String supTitle;
    String supSubtitle;

    if (isSupApproved) {
      supColor = const Color(0xFF10B981);
      supIcon = Icons.check_circle_rounded;
      supTitle = provider.translate('approved_by').replaceAll('{name}', supervisorName);
      supSubtitle = '$supervisorRole • $formattedSupervisorDate';
    } else if (isSupRejected) {
      supColor = const Color(0xFFEF4444);
      supIcon = Icons.cancel_rounded;
      supTitle = provider.translate('rejected_by').replaceAll('{name}', supervisorName);
      supSubtitle = '$supervisorRole • $formattedSupervisorDate';
    } else if (isSupPending) {
      supColor = const Color(0xFFF59E0B);
      supIcon = Icons.hourglass_top_rounded;
      supTitle = provider.translate('awaiting_supervisor_review');
      supSubtitle = provider.translate('pending_review_by')
          .replaceAll('{name}', supervisorName)
          .replaceAll('{role}', supervisorRole);
    } else if (isSupBypassed) {
      supColor = const Color(0xFF3B82F6);
      supIcon = Icons.check_circle_outline_rounded;
      supTitle = provider.translate('passed_supervisor_review');
      supSubtitle = provider.translate('no_supervisor_assigned');
    } else {
      supColor = textColor.withValues(alpha: 0.3);
      supIcon = Icons.radio_button_unchecked_rounded;
      supTitle = provider.translate('supervisor_review');
      supSubtitle = provider.translate('status_pending');
    }

    // Determine Step 3 (HR Manager) State
    final bool hasHRManager = provider.employees.any(
      (e) => (e.role == 'hr' || e.role == 'admin') && e.id != req.employeeId,
    );
    final bool isHrApproved = isApproved;
    final bool isHrRejected = isRejected && !isSupRejected;
    final bool isHrPending = req.status == 'Pending HR';

    Color hrColor;
    IconData hrIcon;
    String hrTitle;
    String hrSubtitle;

    if (isHrApproved) {
      if (req.hrActionBy == null && req.supervisorActionBy != null && !hasHRManager) {
        hrColor = const Color(0xFF10B981);
        hrIcon = Icons.check_circle_rounded;
        hrTitle = provider.translate('approved_passed_hr');
        hrSubtitle = provider.translate('no_hr_configured');
      } else if (req.hrActionBy == null && req.supervisorActionBy == null && !hasHRManager) {
        hrColor = const Color(0xFF10B981);
        hrIcon = Icons.check_circle_rounded;
        hrTitle = provider.translate('auto_approved');
        hrSubtitle = provider.translate('no_supervisor_hr_required');
      } else {
        hrColor = const Color(0xFF10B981);
        hrIcon = Icons.check_circle_rounded;
        hrTitle = provider.translate('approved_by').replaceAll('{name}', hrName);
        hrSubtitle = '$hrRole • $formattedHrDate ${provider.translate('msg_sent_employee')}';
      }
    } else if (isHrRejected) {
      hrColor = const Color(0xFFEF4444);
      hrIcon = Icons.cancel_rounded;
      hrTitle = provider.translate('rejected_by').replaceAll('{name}', hrName);
      hrSubtitle = '$hrRole • $formattedHrDate';
    } else if (isHrPending) {
      hrColor = const Color(0xFF8B5CF6);
      hrIcon = Icons.hourglass_top_rounded;
      hrTitle = provider.translate('awaiting_hr_approval');
      hrSubtitle = provider.translate('assigned_to')
          .replaceAll('{name}', hrName)
          .replaceAll('{role}', hrRole);
    } else if (isSupRejected) {
      hrColor = textColor.withValues(alpha: 0.3);
      hrIcon = Icons.block_rounded;
      hrTitle = provider.translate('hr_manager_review');
      hrSubtitle = provider.translate('terminated_supervisor_rejection');
    } else {
      hrColor = textColor.withValues(alpha: 0.3);
      hrIcon = Icons.radio_button_unchecked_rounded;
      hrTitle = provider.translate('hr_manager_review');
      hrSubtitle = provider.translate('pending_supervisor_approval');
    }

    submitterRole = _translateRole(submitterRole, provider);

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B).withValues(alpha: 0.7) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: textColor.withValues(alpha: isDark ? 0.1 : 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.alt_route_rounded,
                size: 16,
                color: Color(0xFF2E65FF),
              ),
              const SizedBox(width: 8),
              Text(
                provider.translate('approval_workflow'),
                style: TextStyle(
                  color: textColor,
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  letterSpacing: -0.2,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: overallColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(overallIcon, size: 12, color: overallColor),
                    const SizedBox(width: 4),
                    Text(
                      _translateRequestStatus(req.status, provider),
                      style: TextStyle(
                        color: overallColor,
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Step 1: Submission
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: const Color(0xFF2E65FF).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.send_rounded,
                      size: 12,
                      color: Color(0xFF2E65FF),
                    ),
                  ),
                  Container(
                    width: 2,
                    height: 28,
                    color: isDark ? Colors.white12 : Colors.black12,
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        provider.translate('registered_by_step').replaceAll('{name}', submitterName),
                        style: TextStyle(
                          color: textColor,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$submitterRole • $formattedSubmitDate',
                        style: TextStyle(
                          color: textColor.withValues(alpha: 0.55),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Step 2: Structure Supervisor Review
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: supColor.withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      supIcon,
                      size: 13,
                      color: supColor,
                    ),
                  ),
                  Container(
                    width: 2,
                    height: 28,
                    color: isDark ? Colors.white12 : Colors.black12,
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '2. $supTitle',
                        style: TextStyle(
                          color: isSupApproved || isSupRejected ? textColor : textColor.withValues(alpha: 0.75),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        supSubtitle,
                        style: TextStyle(
                          color: textColor.withValues(alpha: 0.55),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Step 3: HR Manager Final Approval
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: hrColor.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  hrIcon,
                  size: 13,
                  color: hrColor,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '3. $hrTitle',
                        style: TextStyle(
                          color: isHrApproved || isHrRejected ? textColor : textColor.withValues(alpha: 0.75),
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        hrSubtitle,
                        style: TextStyle(
                          color: textColor.withValues(alpha: 0.55),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow({
    required IconData icon,
    required String label,
    required String value,
    required Color textColor,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 14, color: textColor.withValues(alpha: 0.5)),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: TextStyle(
            color: textColor.withValues(alpha: 0.55),
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              color: textColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  String _translateRequestType(String rawType, AttendanceProvider provider) {
    switch (rawType) {
      case 'Annual Leave':
        return provider.translate('vacation_leave');
      case 'Sick Leave':
        return provider.translate('sick_leave');
      case 'Overtime Approval':
        return provider.translate('overtime_approval');
      case 'Forgot to Clock Out':
        return provider.translate('forgot_to_clock_out');
      case 'Hourly Leave':
        return provider.translate('hourly_leave') != 'hourly_leave'
            ? provider.translate('hourly_leave')
            : 'Hourly Leave';
      case 'Unpaid Leave':
        return provider.translate('unpaid_leave') != 'unpaid_leave'
            ? provider.translate('unpaid_leave')
            : 'Unpaid Leave';
      case 'Hourly Unpaid Leave':
        return provider.translate('hourly_unpaid_leave') != 'hourly_unpaid_leave'
            ? provider.translate('hourly_unpaid_leave')
            : 'Hourly Unpaid Leave';
      case 'Change Shift':
        return provider.translate('change_shift') != 'change_shift'
            ? provider.translate('change_shift')
            : 'Change Shift';
      case 'Missing Punch':
        return provider.translate('missing_punch');
      default:
        return rawType;
    }
  }

  String _translateRole(String rawRole, AttendanceProvider provider) {
    final lower = rawRole.trim().toLowerCase();
    if (lower == 'super administrator' || lower == 'super admin' || lower == 'admin') {
      return provider.translate('role_super_admin');
    }
    if (lower == 'structure supervisor' || lower == 'supervisor') {
      return provider.translate('role_supervisor');
    }
    if (lower == 'hr management' || lower == 'hr manager' || lower == 'hr') {
      return provider.translate('role_hr_manager');
    }
    if (lower == 'employee' || lower == 'staff') {
      return provider.translate('role_employee');
    }
    return rawRole;
  }

  String _formatLocalizedDate(DateTime dt, AttendanceProvider provider) {
    final monthName = provider.translate('month_${dt.month}');
    return '$monthName ${dt.day}, ${dt.year}';
  }

  String _formatLocalizedDateTime(DateTime dt, AttendanceProvider provider) {
    final monthName = provider.translate('month_${dt.month}');
    final timeStr = DateFormat('hh:mm a').format(dt);
    return '$monthName ${dt.day}, ${dt.year} • $timeStr';
  }

  String _translateRequestStatus(
    String rawStatus,
    AttendanceProvider provider,
  ) {
    switch (rawStatus) {
      case 'Approved':
        return provider.translate('status_approved');
      case 'Pending':
        return provider.translate('status_pending');
      case 'Pending Supervisor':
        return provider.translate('status_pending_supervisor');
      case 'Pending HR':
        return provider.translate('status_pending_hr');
      case 'Rejected':
        return provider.translate('status_rejected');
      default:
        return rawStatus;
    }
  }
}

/// Interactive row with smooth opaque hover highlight and horizontal divider only.
class _HistoryTableRow extends StatefulWidget {
  final Color baseColor;
  final Color hoverColor;
  final Color borderColor;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget child;

  const _HistoryTableRow({
    required this.baseColor,
    required this.hoverColor,
    required this.borderColor,
    required this.isSelected,
    required this.onTap,
    required this.child,
  });

  @override
  State<_HistoryTableRow> createState() => _HistoryTableRowState();
}

class _HistoryTableRowState extends State<_HistoryTableRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          decoration: BoxDecoration(
            color: _hovered ? widget.hoverColor : widget.baseColor,
            border: Border(
              bottom: BorderSide(color: widget.borderColor, width: 0.8),
            ),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

/// Visual horizontal timeline comparing scheduled shift window, break, and actual punches.
class _DayTimelineBar extends StatelessWidget {
  final DateTime date;
  final DateTime? shiftStart;
  final DateTime? shiftEnd;
  final String breakStartStr;
  final String breakEndStr;
  final List<AttendanceRecord> records;
  final bool isDark;
  final String title;
  final String scheduledLabel;
  final String actualLabel;
  final String breakLabel;

  const _DayTimelineBar({
    required this.date,
    required this.shiftStart,
    required this.shiftEnd,
    required this.breakStartStr,
    required this.breakEndStr,
    required this.records,
    required this.isDark,
    required this.title,
    required this.scheduledLabel,
    required this.actualLabel,
    required this.breakLabel,
  });

  DateTime? _parseBreak(String hhmm) {
    final parts = hhmm.trim().split(':');
    if (parts.length < 2) return null;
    final h = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    if (h == null || m == null) return null;
    return DateTime(date.year, date.month, date.day, h, m);
  }

  @override
  Widget build(BuildContext context) {
    final sStart = shiftStart ?? DateTime(date.year, date.month, date.day, 9);
    final sEnd = shiftEnd ?? DateTime(date.year, date.month, date.day, 17);

    // Anchor window with 1h padding around the earliest/latest events.
    DateTime winStart = sStart.subtract(const Duration(hours: 1));
    DateTime winEnd = sEnd.add(const Duration(hours: 1));
    for (final rec in records) {
      if (rec.checkIn.isBefore(winStart)) {
        winStart = rec.checkIn.subtract(const Duration(minutes: 30));
      }
      final outT = rec.checkOut ?? rec.checkIn;
      if (outT.isAfter(winEnd)) {
        winEnd = outT.add(const Duration(minutes: 30));
      }
    }
    final totalMins =
        math.max(60, winEnd.difference(winStart).inMinutes).toDouble();

    double fracOf(DateTime t) {
      final diff = t.difference(winStart).inMinutes / totalMins;
      return diff.clamp(0.0, 1.0);
    }

    DateTime? bStart = _parseBreak(breakStartStr);
    DateTime? bEnd = _parseBreak(breakEndStr);
    if (bStart != null && bEnd != null && bEnd.isBefore(bStart)) {
      bEnd = bEnd.add(const Duration(days: 1));
    }
    if (bStart != null &&
        bStart.isBefore(sStart) &&
        sEnd.difference(sStart).inHours >= 12) {
      bStart = bStart.add(const Duration(days: 1));
      if (bEnd != null) bEnd = bEnd.add(const Duration(days: 1));
    }

    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final trackColor =
        isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9);
    final scheduledColor = isDark
        ? Colors.white.withValues(alpha: 0.14)
        : const Color(0xFFCBD5E1).withValues(alpha: 0.7);
    final tealStart =
        isDark ? const Color(0xFF00F0D8) : const Color(0xFF00E5CE);
    final tealEnd =
        isDark ? const Color(0xFF00CBB4) : const Color(0xFF00BFA5);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0A2342),
                ),
              ),
              const Spacer(),
              Text(
                '${DateFormat('HH:mm').format(sStart)} – ${DateFormat('HH:mm').format(sEnd)}',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Always lay out the time axis LTR left-to-right for chronological clarity.
          Directionality(
            textDirection: TextDirection.ltr,
            child: Column(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final schedL = fracOf(sStart) * w;
                    final schedW =
                        math.max(6.0, (fracOf(sEnd) - fracOf(sStart)) * w);

                    return Container(
                      height: 26,
                      decoration: BoxDecoration(
                        color: trackColor,
                        borderRadius: BorderRadius.circular(50),
                        border: Border.all(color: borderColor, width: 0.8),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Stack(
                        children: [
                          // Scheduled window bar
                          Positioned(
                            left: schedL,
                            width: schedW,
                            top: 4,
                            bottom: 4,
                            child: Container(
                              decoration: BoxDecoration(
                                color: scheduledColor,
                                borderRadius: BorderRadius.circular(50),
                              ),
                            ),
                          ),
                          // Break window overlay
                          if (bStart != null && bEnd != null && bEnd.isAfter(bStart))
                            Positioned(
                              left: fracOf(bStart) * w,
                              width: math.max(
                                4.0,
                                (fracOf(bEnd) - fracOf(bStart)) * w,
                              ),
                              top: 4,
                              bottom: 4,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF59E0B)
                                      .withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            ),
                          // Actual punch sessions
                          for (final rec in records)
                            Builder(
                              builder: (_) {
                                final isMissed = rec.checkOut == null ||
                                    rec.checkIn == rec.checkOut;
                                if (isMissed) {
                                  final x = fracOf(rec.checkIn) * w;
                                  return Positioned(
                                    left: math.max(0.0, x - 5),
                                    top: 7,
                                    child: Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEF4444),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color: Colors.white,
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  );
                                }
                                final l = fracOf(rec.checkIn) * w;
                                final rw = math.max(
                                  6.0,
                                  (fracOf(rec.checkOut!) - fracOf(rec.checkIn)) *
                                      w,
                                );
                                return Positioned(
                                  left: l,
                                  width: rw,
                                  top: 7,
                                  bottom: 7,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: [tealStart, tealEnd],
                                      ),
                                      borderRadius: BorderRadius.circular(50),
                                    ),
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    );
                  },
                ),
                const SizedBox(height: 6),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      DateFormat('HH:mm').format(winStart),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                      ),
                    ),
                    Text(
                      DateFormat('HH:mm').format(winEnd),
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            children: [
              _legendDot(scheduledColor, scheduledLabel),
              _legendDot(tealEnd, actualLabel),
              if (bStart != null && bEnd != null && bEnd.isAfter(bStart))
                _legendDot(const Color(0xFFF59E0B), breakLabel),
            ],
          ),
        ],
      ),
    );
  }

  Widget _legendDot(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 9,
          height: 9,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: isDark ? Colors.white60 : const Color(0xFF64748B),
          ),
        ),
      ],
    );
  }
}
