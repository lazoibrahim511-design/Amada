import 'dart:math' as math;
import 'dart:ui' show FontFeature, PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import '../../models/hr_models.dart';
import '../../models/request_model.dart';
import '../../providers/attendance_provider.dart';
import '../../services/export_service.dart';
import '../compact_date_picker_dialog.dart';

enum _ColumnGroupPreset { all, hoursAndOt, issuesAndPenalties, leaves }

class HrPeriodicReportTab extends StatefulWidget {
  final String searchQuery;

  const HrPeriodicReportTab({
    super.key,
    this.searchQuery = '',
  });

  @override
  State<HrPeriodicReportTab> createState() => _HrPeriodicReportTabState();
}

class _HrPeriodicReportTabState extends State<HrPeriodicReportTab> {
  bool _isMonthMode = true;
  late DateTime _selectedMonth;
  late DateTime _startDate;
  late DateTime _endDate;

  String? _selectedStructureId;
  String? _selectedGroupId;
  late TextEditingController _searchController;

  bool _isExporting = false;

  String _selectedMetricFilter = 'all'; // 'all', 'overtime', 'extra_time', 'deficit', 'delay', 'early_exit', 'absence', 'leave', 'penalties'
  String _filterOperator = '>='; // '>=', '<=', '>', '<', 'any'
  late TextEditingController _thresholdController;

  _ColumnGroupPreset _columnPreset = _ColumnGroupPreset.all;
  String _sortKey = 'name';
  bool _sortAscending = true;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _selectedMonth = DateTime(now.year, now.month, 1);
    _startDate = DateTime(now.year, now.month, 1);
    _endDate = DateTime(now.year, now.month, DateUtils.getDaysInMonth(now.year, now.month));
    _searchController = TextEditingController(text: widget.searchQuery);
    _thresholdController = TextEditingController(text: '01:00');
  }

  @override
  void didUpdateWidget(covariant HrPeriodicReportTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != oldWidget.searchQuery &&
        widget.searchQuery != _searchController.text) {
      _searchController.text = widget.searchQuery;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _thresholdController.dispose();
    super.dispose();
  }

  void _onMonthChanged(DateTime newMonth) {
    setState(() {
      _selectedMonth = DateTime(newMonth.year, newMonth.month, 1);
      _startDate = DateTime(newMonth.year, newMonth.month, 1);
      _endDate = DateTime(newMonth.year, newMonth.month, DateUtils.getDaysInMonth(newMonth.year, newMonth.month));
    });
    final provider = Provider.of<AttendanceProvider>(context, listen: false);
    final sixtyDaysAgo = DateTime.now().subtract(const Duration(days: 60));
    if (_startDate.isBefore(sixtyDaysAgo)) {
      provider.loadHistoricalRecordsForRange(_startDate, _endDate);
    }
  }

  bool _isCountMetric(String metric) {
    return metric == 'absence' || metric == 'leave';
  }

  double _parseThresholdToHours(String text) {
    final clean = text.trim();
    if (clean.isEmpty) return 0.0;
    if (clean.contains(':')) {
      final parts = clean.split(':');
      final h = double.tryParse(parts[0]) ?? 0.0;
      final m = parts.length > 1 ? (double.tryParse(parts[1]) ?? 0.0) : 0.0;
      return h + (m / 60.0);
    }
    return double.tryParse(clean) ?? 0.0;
  }

  bool _matchesMetricFilter(PeriodicReportRow row, String metric, String op, double threshold) {
    if (metric == 'all') return true;

    double value = 0.0;
    switch (metric) {
      case 'overtime':
        value = row.totalOvertimeHours;
        break;
      case 'extra_time':
        value = row.extraTimeHours;
        break;
      case 'deficit':
        value = row.deficitHours;
        break;
      case 'delay':
        value = row.delayMinutes / 60.0;
        break;
      case 'early_exit':
        value = row.earlyExitMinutes / 60.0;
        break;
      case 'absence':
        value = row.absentDays.toDouble();
        break;
      case 'leave':
        value = (row.dailyLeaveDays + (row.hourlyLeaveHours / 8.0)).toDouble();
        break;
      case 'penalties':
        value = row.penaltyDeductions;
        break;
    }

    if (op == 'any') {
      return value > 0;
    }

    switch (op) {
      case '>=':
        return value >= threshold && value > 0;
      case '<=':
        return value <= threshold && value > 0;
      case '>':
        return value > threshold;
      case '<':
        return value < threshold && value > 0;
      default:
        return value > 0;
    }
  }


  Future<void> _pickDateRange() async {
    final picked = await showCompactDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      initialDateRange: DateTimeRange(start: _startDate, end: _endDate),
    );

    if (picked != null) {
      setState(() {
        _isMonthMode = false;
        _startDate = picked.start;
        _endDate = picked.end;
      });
      if (!mounted) return;
      final provider = Provider.of<AttendanceProvider>(context, listen: false);
      final sixtyDaysAgo = DateTime.now().subtract(const Duration(days: 60));
      if (_startDate.isBefore(sixtyDaysAgo)) {
        provider.loadHistoricalRecordsForRange(_startDate, _endDate);
      }
    }
  }

  List<PeriodicReportRow> _calculateReportRows(AttendanceProvider provider) {
    final q = _searchController.text.trim().toLowerCase();

    // Filter employees
    final emps = provider.employees.where((e) {
      if (_selectedStructureId != null &&
          _selectedStructureId!.isNotEmpty &&
          e.structureId != _selectedStructureId) {
        return false;
      }
      if (_selectedGroupId != null &&
          _selectedGroupId!.isNotEmpty &&
          e.groupId != _selectedGroupId) {
        return false;
      }
      if (q.isNotEmpty) {
        final matchesName = e.name.toLowerCase().contains(q);
        final matchesId = e.id.toLowerCase().contains(q);
        final matchesEmail = e.email.toLowerCase().contains(q);
        if (!matchesName && !matchesId && !matchesEmail) return false;
      }
      return true;
    }).toList();

    final allCompanyRequests = [
      ...provider.allCompanyRequests,
      ...provider.requests,
    ];

    final cleanStart = DateTime(_startDate.year, _startDate.month, _startDate.day);
    final cleanEnd = DateTime(_endDate.year, _endDate.month, _endDate.day);
    final totalDaysCount = cleanEnd.difference(cleanStart).inDays + 1;

    final rows = <PeriodicReportRow>[];

    for (final emp in emps) {
      // Structure info
      final structure = provider.structures.firstWhere(
        (s) => s.id == emp.structureId,
        orElse: () => OrgStructure(id: '', name: '-', location: '', capacity: 0),
      );

      // Group info
      final group = provider.groups.firstWhere(
        (g) => g.id == emp.groupId,
        orElse: () => EmployeeGroup(id: '', name: '-', shiftId: ''),
      );

      // Shift info
      final defaultShift = provider.shifts.firstWhere(
        (s) => s.id == group.shiftId,
        orElse: () => WorkShift(
          id: '',
          name: '-',
          startTime: '09:00',
          endTime: '17:00',
          workingDays: [1, 2, 3, 4, 5],
        ),
      );

      final empRequests = allCompanyRequests.where((r) {
        return provider.matchesEmployeeRequest(r, emp);
      }).toList();

      final empRecords = (emp.id == provider.currentEmployee?.id && (emp.companyCode.isEmpty || emp.companyCode.toLowerCase() == provider.currentCompanyCode.toLowerCase()))
          ? provider.records
          : provider.allCompanyRecords.where((r) {
              return provider.matchesEmployeeRecord(r, emp);
            }).toList();

      int totalRequiredMinutes = 0;
      int totalActualMinutes = 0;
      int totalDeficitMinutes = 0;
      int totalDelayMinutes = 0;
      int delayCount = 0;
      int totalEarlyExitMinutes = 0;
      int earlyExitCount = 0;
      double totalPenalties = 0.0;
      int totalExtraMinutes = 0;
      int totalOvertimeMinutes = 0;
      int totalDayOtMinutes = 0;
      int totalNightOtMinutes = 0;
      int dailyLeaveDays = 0;
      double hourlyLeaveMinutes = 0.0;
      int absentDays = 0;
      int presentDays = 0;

      // Tier occurrence tracking for penalties matching attendance_provider.dart
      int delayTier1Occurrences = 0;
      int delayTier2Occurrences = 0;
      int delayTier3Occurrences = 0;
      int earlyExitTier1Occurrences = 0;
      int earlyExitTier2Occurrences = 0;
      int earlyExitTier3Occurrences = 0;

      final dailyAuditLogs = <PeriodicDailyAudit>[];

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

      for (int i = 0; i < totalDaysCount; i++) {
        final date = cleanStart.add(Duration(days: i));
        final cleanDate = DateTime(date.year, date.month, date.day);
        if (empStart != null) {
          final sOnly = DateTime(empStart.year, empStart.month, empStart.day);
          if (cleanDate.isBefore(sOnly)) continue;
        }
        if (empEnd != null) {
          final eOnly = DateTime(empEnd.year, empEnd.month, empEnd.day);
          if (cleanDate.isAfter(eOnly)) continue;
        }
        final dateStrFormatted = DateFormat('MMMM d, yyyy').format(date);
        final shortDateStr = DateFormat('MMMM d').format(date);

        final dayShift = provider.getShiftForDate(emp, date);
        final isWorkingDay = dayShift.isWorkingDay(date);

        final holiday = provider.getHolidayForEmployee(date, group.id);
        final isHoliday = holiday != null;

        final dayRecords = provider.getRecordsForDate(
          date,
          emp: emp,
          recordsPool: empRecords,
          requestsPool: empRequests,
        )..sort((a, b) => a.checkIn.compareTo(b.checkIn));

        final dayRequests = <Request>[];
        bool hasApprovedLeave = false;
        String approvedLeaveType = '';
        double dayHourlyMinutes = 0.0;
        bool hasApprovedMissingPunch = false;
        bool hasApprovedOt = false;
        int approvedOtMinutes = 0;

        for (var req in empRequests) {
          final reqDate = req.date;
          bool matches = false;
          if (reqDate.contains(' - ')) {
            try {
              final parts = reqDate.split(' - ');
              final end = DateFormat('MMMM d, yyyy').parse(parts[1].trim());
              var startStr = parts[0].trim();
              if (!startStr.contains(',')) startStr = '$startStr, ${end.year}';
              final start = DateFormat('MMMM d, yyyy').parse(startStr);
              final sOnly = DateTime(start.year, start.month, start.day);
              final eOnly = DateTime(end.year, end.month, end.day);
              if ((date.isAtSameMomentAs(sOnly) || date.isAfter(sOnly)) &&
                  (date.isAtSameMomentAs(eOnly) || date.isBefore(eOnly))) {
                matches = true;
              }
            } catch (_) {}
          } else if (reqDate.contains(dateStrFormatted) || reqDate.contains(shortDateStr)) {
            matches = true;
          }

          if (matches) {
            dayRequests.add(req);
            if (req.status == 'Approved') {
              if (req.type == 'Hourly Leave' || req.type.toLowerCase().contains('hourly')) {
                final mins = parseHourlyLeaveDurationMinutes(req.duration);
                dayHourlyMinutes += mins > 0 ? mins : 60;
              } else if (req.type.contains('Leave')) {
                hasApprovedLeave = true;
                approvedLeaveType = req.type;
              } else if (req.type == 'Missing Punch' ||
                  req.type == 'Forgot to Clock In' ||
                  req.type == 'Forgot to Clock Out') {
                hasApprovedMissingPunch = true;
              } else if (req.type == 'Overtime Approval') {
                hasApprovedOt = true;
                final mins = parseOvertimeApprovalDurationMinutes(req.duration);
                approvedOtMinutes += mins > 0 ? mins : 0;
              }
            }
          }
        }

        final startTimeStr = dayShift.getStartTimeForDate(date);
        final endTimeStr = dayShift.getEndTimeForDate(date);
        final sParts = startTimeStr.split(':');
        final eParts = endTimeStr.split(':');
        final shiftStartMins = sParts.length >= 2 ? int.parse(sParts[0]) * 60 + int.parse(sParts[1]) : 540;
        final shiftEndMins = eParts.length >= 2 ? int.parse(eParts[0]) * 60 + int.parse(eParts[1]) : 1020;
        int shiftDurationMins = dayShift.getShiftDurationMinutesForDate(date);

        final shiftStart = DateTime(
          date.year,
          date.month,
          date.day,
          shiftStartMins ~/ 60,
          shiftStartMins % 60,
        );
        var shiftEnd = DateTime(
          date.year,
          date.month,
          date.day,
          shiftEndMins ~/ 60,
          shiftEndMins % 60,
        );
        if (shiftEnd.isBefore(shiftStart) ||
            shiftEnd.isAtSameMomentAs(shiftStart)) {
          shiftEnd = shiftEnd.add(const Duration(days: 1));
        }

        final isToday = DateUtils.isSameDay(date, DateTime.now());
        final hasUnexcusedMissedPunch = !hasApprovedMissingPunch &&
            dayRecords.isNotEmpty &&
            dayRecords.any((rec) {
              if (rec.checkIn == rec.checkOut) return true;
              if (rec.checkOut == null) {
                if (!isToday) return true;
                if (DateTime.now().isAfter(shiftEnd)) return true;
              }
              return false;
            });

        int dayDelayMins = 0;
        int dayEarlyMins = 0;
        int dayActualMins = 0;
        int dayExtraMins = 0;
        int dayNightExtraMins = 0;
        int dayOtMins = 0;
        String dayStatus = 'Off Day';

        if (dayRecords.isEmpty) {
          if (isHoliday) {
            dayStatus = 'Holiday: ${holiday.name}';
          } else if (!isWorkingDay) {
            dayStatus = 'Weekend / Off Day';
          } else if (hasApprovedLeave) {
            dayStatus = approvedLeaveType;
            dailyLeaveDays++;
          } else {
            if (dayHourlyMinutes > 0) {
              hourlyLeaveMinutes += dayHourlyMinutes;
            }
            dayStatus = dayHourlyMinutes > 0
                ? 'Absent (${(dayHourlyMinutes / 60).toStringAsFixed(1)}h Leave)'
                : 'Absent';
            absentDays++;
            totalRequiredMinutes += shiftDurationMins;
            final deficit = (shiftDurationMins - dayHourlyMinutes).clamp(0, shiftDurationMins).toInt();
            totalDeficitMinutes += deficit;
          }
        } else if (hasUnexcusedMissedPunch) {
          if (isHoliday) {
            dayStatus = 'Missed Punch (Holiday)';
          } else if (!isWorkingDay) {
            dayStatus = 'Missed Punch (Off Day)';
          } else {
            if (dayHourlyMinutes > 0) {
              hourlyLeaveMinutes += dayHourlyMinutes;
            }
            dayStatus = 'Missed Punch';
            totalRequiredMinutes += shiftDurationMins;
            final deficit = (shiftDurationMins - dayHourlyMinutes).clamp(0, shiftDurationMins).toInt();
            totalDeficitMinutes += deficit;
          }
        } else {
          // Employee has valid records on this day
          presentDays++;

          for (var r in dayRecords) {
            dayActualMins += r.duration.inMinutes;
          }
          totalActualMinutes += dayActualMins;

          final isSpecial = dayShift.isSpecialShiftForDate(date);

          if (!isWorkingDay || isHoliday) {
            // Worked on Weekend or Holiday: 0 required hours, all worked time is Extra Time!
            dayExtraMins = dayActualMins;
            dayDelayMins = 0;
            dayEarlyMins = 0;

            if (group.nightOvertimeAllowed) {
              for (var r in dayRecords) {
                final cIn = r.checkIn;
                final cOut = r.checkOut ?? cIn;
                dayNightExtraMins += group.calculateNightMinutes(cIn, cOut);
              }
            }

            dayStatus = isHoliday
                ? 'Worked on Holiday (${holiday.name})'
                : 'Worked on Off Day';
          } else if (hasApprovedLeave) {
            dailyLeaveDays++;
            dayExtraMins = dayActualMins;
            dayDelayMins = 0;
            dayEarlyMins = 0;
            dayStatus = '$approvedLeaveType (Worked ${(dayActualMins / 60.0).toStringAsFixed(1)}h)';
          } else {
            // Normal working day attendance
            totalRequiredMinutes += shiftDurationMins;

            if (isSpecial) {
              // Special Shift (12h/24h): continuous, no delay/early exit penalties
              dayDelayMins = 0;
              dayEarlyMins = 0;
              if (dayActualMins > shiftDurationMins) {
                dayExtraMins = dayActualMins - shiftDurationMins;
                if (group.nightOvertimeAllowed && dayRecords.isNotEmpty) {
                  final lastRec = dayRecords.last;
                  final lastOut = lastRec.checkOut ?? lastRec.checkIn;
                  final extraStart = lastOut.subtract(Duration(minutes: dayExtraMins));
                  dayNightExtraMins = group.calculateNightMinutes(extraStart, lastOut);
                }
              }
            } else {
              // Standard shift: calculate extra time before/after shift, delay, and early exit
              for (var r in dayRecords) {
                final cIn = r.checkIn;
                final cOut = r.checkOut ?? cIn;

                if (cIn.isBefore(shiftStart)) {
                  final endBefore = cOut.isBefore(shiftStart) ? cOut : shiftStart;
                  dayExtraMins += endBefore.difference(cIn).inMinutes;
                  if (group.nightOvertimeAllowed) {
                    dayNightExtraMins += group.calculateNightMinutes(cIn, endBefore);
                  }
                }
                if (cOut.isAfter(shiftEnd)) {
                  final startAfter = cIn.isAfter(shiftEnd) ? cIn : shiftEnd;
                  dayExtraMins += cOut.difference(startAfter).inMinutes;
                  if (group.nightOvertimeAllowed) {
                    dayNightExtraMins += group.calculateNightMinutes(startAfter, cOut);
                  }
                }
              }

              // Delay calculation with forgiveness
              final shiftRecords = dayRecords.where((r) => r.checkIn.isBefore(shiftEnd)).toList();
              if (shiftRecords.isNotEmpty) {
                final firstRec = shiftRecords.first;
                final diff = firstRec.checkIn.difference(shiftStart).inMinutes;
                if (diff > dayShift.forgivenessOfDelay) {
                  dayDelayMins = diff;
                }

                // Early exit calculation with forgiveness
                final lastRec = shiftRecords.last;
                if (lastRec.checkOut != null) {
                  final diffEarly = shiftEnd.difference(lastRec.checkOut!).inMinutes;
                  if (diffEarly > dayShift.earlyExit) {
                    dayEarlyMins = diffEarly;
                  }
                }
              }
            }

            // Excuse delay & early exit with approved hourly leave
            if (dayHourlyMinutes > 0) {
              hourlyLeaveMinutes += dayHourlyMinutes;
              int remainingHourly = dayHourlyMinutes.toInt();
              if (dayDelayMins > 0) {
                final excused = math.min(dayDelayMins, remainingHourly);
                dayDelayMins -= excused;
                remainingHourly -= excused;
              }
              if (dayEarlyMins > 0 && remainingHourly > 0) {
                final excused = math.min(dayEarlyMins, remainingHourly);
                dayEarlyMins -= excused;
                remainingHourly -= excused;
              }
            }

            // Deficit on working day
            final effectiveRequiredMins = (shiftDurationMins - dayHourlyMinutes).clamp(0, shiftDurationMins).toInt();
            if (dayActualMins < effectiveRequiredMins) {
              final deficit = effectiveRequiredMins - dayActualMins;
              totalDeficitMinutes += deficit;
            }

            // Delay & Early Exit penalty evaluations per tier with forgiveness
            double delayPenalty = 0.0;
            if (dayDelayMins > 0 && group.delayPenaltiesEnabled) {
              totalDelayMinutes += dayDelayMins;
              delayCount++;
              if (dayDelayMins >= group.delayTier1Min && dayDelayMins <= group.delayTier1Max) {
                delayTier1Occurrences++;
                if (delayTier1Occurrences > group.delayTier1Forgiveness) {
                  delayPenalty = group.delayTier1Penalty;
                }
              } else if (dayDelayMins >= group.delayTier2Min && dayDelayMins <= group.delayTier2Max) {
                delayTier2Occurrences++;
                if (delayTier2Occurrences > group.delayTier2Forgiveness) {
                  delayPenalty = group.delayTier2Penalty;
                }
              } else if (dayDelayMins >= group.delayTier3Min) {
                delayTier3Occurrences++;
                if (delayTier3Occurrences > group.delayTier3Forgiveness) {
                  delayPenalty = group.delayTier3Penalty;
                }
              }
            }

            double earlyExitPenalty = 0.0;
            if (dayEarlyMins > 0 && group.earlyExitPenaltiesEnabled) {
              totalEarlyExitMinutes += dayEarlyMins;
              earlyExitCount++;
              if (dayEarlyMins >= group.earlyExitTier1Min && dayEarlyMins <= group.earlyExitTier1Max) {
                earlyExitTier1Occurrences++;
                if (earlyExitTier1Occurrences > group.earlyExitTier1Forgiveness) {
                  earlyExitPenalty = group.earlyExitTier1Penalty;
                }
              } else if (dayEarlyMins >= group.earlyExitTier2Min && dayEarlyMins <= group.earlyExitTier2Max) {
                earlyExitTier2Occurrences++;
                if (earlyExitTier2Occurrences > group.earlyExitTier2Forgiveness) {
                  earlyExitPenalty = group.earlyExitTier2Penalty;
                }
              } else if (dayEarlyMins >= group.earlyExitTier3Min) {
                earlyExitTier3Occurrences++;
                if (earlyExitTier3Occurrences > group.earlyExitTier3Forgiveness) {
                  earlyExitPenalty = group.earlyExitTier3Penalty;
                }
              }
            }

            totalPenalties += (delayPenalty + earlyExitPenalty);

            // Set day status
            if (dayDelayMins > 0 && dayEarlyMins > 0) {
              dayStatus = 'Late ($dayDelayMins m) & Early Exit ($dayEarlyMins m)';
            } else if (dayDelayMins > 0) {
              dayStatus = 'Late ($dayDelayMins m)';
            } else if (dayEarlyMins > 0) {
              dayStatus = 'Early Exit ($dayEarlyMins m)';
            } else if (dayExtraMins > 0) {
              dayStatus = 'Present (+${(dayExtraMins / 60.0).toStringAsFixed(1)}h Extra)';
            } else {
              dayStatus = 'Present';
            }
          }

          // Accumulate raw Extra Time
          totalExtraMinutes += dayExtraMins;

          // Overtime calculation with group multipliers
          if (dayExtraMins > 0) {
            final effectiveOtExtra = hasApprovedOt && approvedOtMinutes > 0
                ? math.min(dayExtraMins, approvedOtMinutes)
                : dayExtraMins;

            if (group.overtimeAllowed || hasApprovedOt) {
              final effNight = dayExtraMins > 0
                  ? (dayNightExtraMins * (effectiveOtExtra / dayExtraMins)).round()
                  : 0;

              dayOtMins = group.calculateOvertimeMinutes(
                dayExtraMinutes: effectiveOtExtra,
                nightExtraMinutes: effNight,
                isWeekend: !isWorkingDay,
                isHoliday: isHoliday,
              );

              final standardRatio = isHoliday
                  ? group.holidayOvertimeRatio
                  : (!isWorkingDay ? group.weekendOvertimeRatio : 1.0);

              if (group.nightOvertimeAllowed && effNight > 0) {
                final nightOtPart = (effectiveOtExtra * (effNight / dayExtraMins)).round();
                final dayOtPart = effectiveOtExtra - nightOtPart;
                totalDayOtMinutes += (dayOtPart * standardRatio).toInt();
                totalNightOtMinutes += (nightOtPart * group.nightOvertimeRatio).toInt();
              } else {
                totalDayOtMinutes += (effectiveOtExtra * standardRatio).toInt();
              }
              totalOvertimeMinutes += dayOtMins;
            } else {
              dayOtMins = 0;
            }
          }
        }

        dailyAuditLogs.add(PeriodicDailyAudit(
          date: date,
          dateStr: DateFormat('yyyy-MM-dd').format(date),
          dayName: DateFormat('EEEE').format(date),
          shiftName: dayShift.name,
          shiftTime: '$startTimeStr - $endTimeStr',
          isWorkingDay: isWorkingDay,
          isHoliday: isHoliday,
          holidayName: holiday?.name ?? '',
          hasRecord: dayRecords.isNotEmpty,
          checkIn: dayRecords.isNotEmpty ? DateFormat('HH:mm').format(dayRecords.first.checkIn) : '-',
          checkOut: (dayRecords.isNotEmpty && dayRecords.last.checkOut != null)
              ? DateFormat('HH:mm').format(dayRecords.last.checkOut!)
              : '-',
          delayMinutes: dayDelayMins,
          earlyExitMinutes: dayEarlyMins,
          actualMinutes: dayActualMins,
          scheduledMinutes: (isWorkingDay && !isHoliday) ? shiftDurationMins : 0,
          overtimeMinutes: dayOtMins,
          extraTimeMinutes: dayExtraMins,
          status: dayStatus,
          requests: dayRequests,
        ));
      }

      rows.add(PeriodicReportRow(
        employee: emp,
        structureName: structure.name,
        groupName: group.name,
        shiftName: defaultShift.name,
        requiredHours: totalRequiredMinutes / 60.0,
        actualWorkedHours: totalActualMinutes / 60.0,
        deficitHours: totalDeficitMinutes / 60.0,
        delayMinutes: totalDelayMinutes,
        delayCount: delayCount,
        earlyExitMinutes: totalEarlyExitMinutes,
        earlyExitCount: earlyExitCount,
        penaltyDeductions: totalPenalties,
        penaltyDays: totalPenalties.round(),
        extraTimeHours: totalExtraMinutes / 60.0,
        totalOvertimeHours: totalOvertimeMinutes / 60.0,
        dayOvertimeHours: totalDayOtMinutes / 60.0,
        nightOvertimeHours: totalNightOtMinutes / 60.0,
        dailyLeaveDays: dailyLeaveDays,
        hourlyLeaveHours: hourlyLeaveMinutes / 60.0,
        remainingAnnualHours: provider.getEffectiveAnnualLeaveBalance(emp),
        remainingAnnualDays: provider.getEffectiveAnnualLeaveBalance(emp) / 8.0,
        absentDays: absentDays,
        presentDays: presentDays,
        dailyAuditLogs: dailyAuditLogs,
      ));
    }

    List<PeriodicReportRow> result = rows;
    if (_selectedMetricFilter != 'all') {
      final threshold = _parseThresholdToHours(_thresholdController.text);
      result = rows.where((row) {
        return _matchesMetricFilter(row, _selectedMetricFilter, _filterOperator, threshold);
      }).toList();
    }

    return _sortRows(result);
  }

  List<PeriodicReportRow> _sortRows(List<PeriodicReportRow> input) {
    final sorted = List<PeriodicReportRow>.from(input);
    sorted.sort((a, b) {
      int cmp;
      switch (_sortKey) {
        case 'dept':
          cmp = a.structureName.toLowerCase().compareTo(b.structureName.toLowerCase());
          break;
        case 'group':
          cmp = a.groupName.toLowerCase().compareTo(b.groupName.toLowerCase());
          break;
        case 'required':
          cmp = a.requiredHours.compareTo(b.requiredHours);
          break;
        case 'actual':
          cmp = a.actualWorkedHours.compareTo(b.actualWorkedHours);
          break;
        case 'deficit':
          cmp = a.deficitHours.compareTo(b.deficitHours);
          break;
        case 'extra':
          cmp = a.extraTimeHours.compareTo(b.extraTimeHours);
          break;
        case 'overtime':
          cmp = a.totalOvertimeHours.compareTo(b.totalOvertimeHours);
          break;
        case 'delay':
          cmp = a.delayMinutes.compareTo(b.delayMinutes);
          break;
        case 'early':
          cmp = a.earlyExitMinutes.compareTo(b.earlyExitMinutes);
          break;
        case 'penalties':
          cmp = a.penaltyDeductions.compareTo(b.penaltyDeductions);
          break;
        case 'absences':
          cmp = a.absentDays.compareTo(b.absentDays);
          break;
        case 'daily_leaves':
          cmp = a.dailyLeaveDays.compareTo(b.dailyLeaveDays);
          break;
        case 'hourly_leaves':
          cmp = a.hourlyLeaveHours.compareTo(b.hourlyLeaveHours);
          break;
        case 'annual':
          cmp = a.remainingAnnualHours.compareTo(b.remainingAnnualHours);
          break;
        case 'name':
        default:
          cmp = a.employee.name.toLowerCase().compareTo(b.employee.name.toLowerCase());
          break;
      }
      if (cmp == 0) {
        cmp = a.employee.name.toLowerCase().compareTo(b.employee.name.toLowerCase());
      }
      return _sortAscending ? cmp : -cmp;
    });
    return sorted;
  }

  void _toggleSort(String key, void Function(VoidCallback) applyState) {
    applyState(() {
      if (_sortKey == key) {
        _sortAscending = !_sortAscending;
      } else {
        _sortKey = key;
        _sortAscending = key == 'name' || key == 'dept' || key == 'group';
      }
    });
  }

  Future<void> _openFullScreenTable() async {
    await Navigator.of(context, rootNavigator: true).push(
      PageRouteBuilder<void>(
        opaque: true,
        barrierDismissible: false,
        transitionDuration: const Duration(milliseconds: 180),
        reverseTransitionDuration: const Duration(milliseconds: 150),
        pageBuilder: (routeCtx, _, __) {
          return StatefulBuilder(
            builder: (overlayCtx, overlaySetState) {
              void applyState(VoidCallback fn) {
                if (mounted) {
                  setState(fn);
                } else {
                  fn();
                }
                overlaySetState(() {});
              }

              final provider = overlayCtx.watch<AttendanceProvider>();
              final isDark = Theme.of(overlayCtx).brightness == Brightness.dark;

              return Directionality(
                textDirection: provider.currentLanguageDirection,
                child: CallbackShortcuts(
                  bindings: <ShortcutActivator, VoidCallback>{
                    const SingleActivator(LogicalKeyboardKey.escape): () => Navigator.of(routeCtx).pop(),
                  },
                  child: Focus(
                    autofocus: true,
                    child: Scaffold(
                      backgroundColor: isDark ? const Color(0xFF0B1220) : const Color(0xFFF1F5F9),
                      body: SafeArea(
                        child: _buildReportView(
                          provider: provider,
                          isDark: isDark,
                          isFullScreen: true,
                          onToggleFullScreen: () => Navigator.of(routeCtx).pop(),
                          applyState: applyState,
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AttendanceProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return _buildReportView(
      provider: provider,
      isDark: isDark,
      isFullScreen: false,
      onToggleFullScreen: _openFullScreenTable,
      applyState: (fn) {
        if (mounted) setState(fn);
      },
    );
  }

  Widget _buildReportView({
    required AttendanceProvider provider,
    required bool isDark,
    required bool isFullScreen,
    required VoidCallback onToggleFullScreen,
    required void Function(VoidCallback) applyState,
  }) {
    final rows = _calculateReportRows(provider);

    double aggReqHours = 0;
    double aggWorkedHours = 0;
    double aggDeficitHours = 0;
    double aggExtraHours = 0;
    double aggOvertimeHours = 0;
    int aggDelayMins = 0;
    int aggDelayCount = 0;
    int aggEarlyMins = 0;
    int aggEarlyCount = 0;
    double aggPenalties = 0;
    int aggAbsences = 0;
    int aggDailyLeaves = 0;
    double aggHourlyLeaves = 0;

    for (final r in rows) {
      aggReqHours += r.requiredHours;
      aggWorkedHours += r.actualWorkedHours;
      aggDeficitHours += r.deficitHours;
      aggExtraHours += r.extraTimeHours;
      aggOvertimeHours += r.totalOvertimeHours;
      aggDelayMins += r.delayMinutes;
      aggDelayCount += r.delayCount;
      aggEarlyMins += r.earlyExitMinutes;
      aggEarlyCount += r.earlyExitCount;
      aggPenalties += r.penaltyDeductions;
      aggAbsences += r.absentDays;
      aggDailyLeaves += r.dailyLeaveDays;
      aggHourlyLeaves += r.hourlyLeaveHours;
    }

    final outerPad = isFullScreen
        ? const EdgeInsets.fromLTRB(6, 6, 6, 6)
        : const EdgeInsets.fromLTRB(8, 2, 8, 8);

    return Padding(
      padding: outerPad,
      child: Column(
        children: [
          _buildCompactToolbar(
            provider: provider,
            isDark: isDark,
            rows: rows,
            isFullScreen: isFullScreen,
            onToggleFullScreen: onToggleFullScreen,
            applyState: applyState,
          ),
          const SizedBox(height: 6),
          _buildCompactSummaryAndPresetsBar(
            provider: provider,
            isDark: isDark,
            rowCount: rows.length,
            totalDeficitHours: aggDeficitHours,
            totalExtraHours: aggExtraHours,
            totalOvertimeHours: aggOvertimeHours,
            totalDelays: aggDelayCount,
            totalEarlyExits: aggEarlyCount,
            totalPenalties: aggPenalties,
            totalAbsences: aggAbsences,
            totalLeaves: aggDailyLeaves,
            applyState: applyState,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: rows.isEmpty
                ? _buildEmptyState(isDark, provider)
                : _PeriodicDataTable(
                    rows: rows,
                    provider: provider,
                    isDark: isDark,
                    preset: _columnPreset,
                    sortKey: _sortKey,
                    sortAscending: _sortAscending,
                    onSort: (key) => _toggleSort(key, applyState),
                    onRowTap: (row) => _showAuditDialog(row, provider),
                    totalReqHours: aggReqHours,
                    totalWorkedHours: aggWorkedHours,
                    totalDeficitHours: aggDeficitHours,
                    totalExtraHours: aggExtraHours,
                    totalOvertimeHours: aggOvertimeHours,
                    totalDelayMins: aggDelayMins,
                    totalDelayCount: aggDelayCount,
                    totalEarlyMins: aggEarlyMins,
                    totalEarlyCount: aggEarlyCount,
                    totalPenalties: aggPenalties,
                    totalAbsences: aggAbsences,
                    totalDailyLeaves: aggDailyLeaves,
                    totalHourlyLeaves: aggHourlyLeaves,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactToolbar({
    required AttendanceProvider provider,
    required bool isDark,
    required List<PeriodicReportRow> rows,
    required bool isFullScreen,
    required VoidCallback onToggleFullScreen,
    required void Function(VoidCallback) applyState,
  }) {
    final surfaceBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 1100;

          final dateControls = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                decoration: BoxDecoration(
                  color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9),
                  borderRadius: BorderRadius.circular(8),
                ),
                padding: const EdgeInsets.all(2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildModeButton(
                      title: provider.translate('month_view'),
                      isSelected: _isMonthMode,
                      icon: Icons.calendar_month_outlined,
                      onTap: () => applyState(() => _isMonthMode = true),
                      isDark: isDark,
                    ),
                    _buildModeButton(
                      title: provider.translate('custom_range'),
                      isSelected: !_isMonthMode,
                      icon: Icons.date_range_outlined,
                      onTap: () => applyState(() => _isMonthMode = false),
                      isDark: isDark,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_isMonthMode) ...[
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => applyState(() {
                    _onMonthChanged(DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1));
                  }),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.chevron_left_rounded, size: 20),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: borderColor),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.calendar_today_rounded, size: 14, color: Color(0xFF10B981)),
                      const SizedBox(width: 6),
                      Text(
                        '${provider.translate('month_${_selectedMonth.month}')} ${_selectedMonth.year}',
                        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => applyState(() {
                    _onMonthChanged(DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1));
                  }),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.chevron_right_rounded, size: 20),
                  ),
                ),
              ] else
                InkWell(
                  onTap: () async {
                    await _pickDateRange();
                    applyState(() {});
                  },
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.date_range_rounded, size: 14, color: Color(0xFF10B981)),
                        const SizedBox(width: 6),
                        Text(
                          '${DateFormat('yyyy-MM-dd').format(_startDate)}  ➔  ${DateFormat('yyyy-MM-dd').format(_endDate)}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          );

          final structureDropdown = Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                value: _selectedStructureId,
                hint: Text(provider.translate('all_structures_dropdown'), style: const TextStyle(fontSize: 12)),
                icon: const Icon(Icons.apartment_rounded, size: 15),
                isDense: true,
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(provider.translate('all_structures_dropdown'), style: const TextStyle(fontSize: 12)),
                  ),
                  ...provider.structures.map((s) => DropdownMenuItem<String?>(
                        value: s.id,
                        child: Text(s.name, style: const TextStyle(fontSize: 12)),
                      )),
                ],
                onChanged: (val) => applyState(() => _selectedStructureId = val),
              ),
            ),
          );

          final groupDropdown = Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                value: _selectedGroupId,
                hint: Text(provider.translate('all_groups_dropdown'), style: const TextStyle(fontSize: 12)),
                icon: const Icon(Icons.people_alt_outlined, size: 15),
                isDense: true,
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(provider.translate('all_groups_dropdown'), style: const TextStyle(fontSize: 12)),
                  ),
                  ...provider.groups.map((g) => DropdownMenuItem<String?>(
                        value: g.id,
                        child: Text(g.name, style: const TextStyle(fontSize: 12)),
                      )),
                ],
                onChanged: (val) => applyState(() => _selectedGroupId = val),
              ),
            ),
          );

          final searchBox = SizedBox(
            height: 34,
            width: isNarrow ? 200 : 210,
            child: TextField(
              controller: _searchController,
              onChanged: (_) => applyState(() {}),
              style: const TextStyle(fontSize: 12.5),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                hintText: provider.translate('search_periodic_employee_hint'),
                hintStyle: const TextStyle(fontSize: 12),
                prefixIcon: const Icon(Icons.search_rounded, size: 16),
                prefixIconConstraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.clear_rounded, size: 15),
                        onPressed: () {
                          _searchController.clear();
                          applyState(() {});
                        },
                      )
                    : null,
                filled: true,
                fillColor: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: borderColor),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: borderColor),
                ),
              ),
            ),
          );

          final actionsRow = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.table_chart_rounded, size: 15),
                label: Text(provider.translate('excel_export_btn'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                onPressed: _isExporting ? null : () => _exportExcel(rows, provider),
              ),
              const SizedBox(width: 6),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 0,
                ),
                icon: const Icon(Icons.picture_as_pdf_rounded, size: 15),
                label: Text(provider.translate('pdf_export_btn'), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                onPressed: _isExporting ? null : () => _exportPdf(rows, provider),
              ),
              const SizedBox(width: 6),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: isFullScreen
                      ? const Color(0xFFEF4444)
                      : (isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7)),
                  side: BorderSide(
                    color: isFullScreen
                        ? const Color(0xFFEF4444).withValues(alpha: 0.5)
                        : const Color(0xFF0284C7).withValues(alpha: 0.45),
                  ),
                  backgroundColor: isFullScreen
                      ? const Color(0xFFEF4444).withValues(alpha: 0.1)
                      : const Color(0xFF0284C7).withValues(alpha: 0.08),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  minimumSize: const Size(0, 34),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: Icon(
                  isFullScreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
                  size: 17,
                ),
                label: Text(
                  provider.translate(isFullScreen ? 'exit_fullscreen' : 'fullscreen_table'),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
                ),
                onPressed: onToggleFullScreen,
              ),
            ],
          );

          return Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              dateControls,
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  structureDropdown,
                  groupDropdown,
                  _buildMetricFilterControls(isDark, provider, applyState),
                  searchBox,
                  actionsRow,
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildModeButton({
    required String title,
    required bool isSelected,
    required IconData icon,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: isSelected
              ? (isDark ? const Color(0xFF10B981).withValues(alpha: 0.25) : const Color(0xFF10B981))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 13,
              color: isSelected ? (isDark ? const Color(0xFF34D399) : Colors.white) : Colors.grey,
            ),
            const SizedBox(width: 4),
            Text(
              title,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? (isDark ? const Color(0xFF34D399) : Colors.white) : Colors.grey,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricFilterControls(
    bool isDark,
    AttendanceProvider provider,
    void Function(VoidCallback) applyState,
  ) {
    final isFiltering = _selectedMetricFilter != 'all';
    final isCount = _isCountMetric(_selectedMetricFilter);

    return Container(
      height: 34,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: isFiltering
            ? const Color(0xFF3B82F6).withValues(alpha: isDark ? 0.15 : 0.08)
            : (isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF8FAFC)),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isFiltering
              ? const Color(0xFF3B82F6).withValues(alpha: 0.5)
              : (isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.filter_alt_outlined,
            size: 15,
            color: isFiltering ? const Color(0xFF3B82F6) : (isDark ? Colors.white60 : Colors.blueGrey),
          ),
          const SizedBox(width: 5),
          DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: _selectedMetricFilter,
              isDense: true,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isFiltering ? FontWeight.bold : FontWeight.w500,
                color: isFiltering ? const Color(0xFF3B82F6) : (isDark ? Colors.white : const Color(0xFF1E293B)),
              ),
              items: [
                DropdownMenuItem(value: 'all', child: Text(provider.translate('all_employees'))),
                DropdownMenuItem(value: 'overtime', child: Text(provider.translate('overtime'))),
                DropdownMenuItem(value: 'extra_time', child: Text(provider.translate('extra_time'))),
                DropdownMenuItem(value: 'deficit', child: Text(provider.translate('attendance_deficit'))),
                DropdownMenuItem(value: 'delay', child: Text(provider.translate('late_arrival'))),
                DropdownMenuItem(value: 'early_exit', child: Text(provider.translate('early_exit'))),
                DropdownMenuItem(value: 'absence', child: Text(provider.translate('unexcused_absence'))),
                DropdownMenuItem(value: 'leave', child: Text(provider.translate('leaves_filter'))),
                DropdownMenuItem(value: 'penalties', child: Text(provider.translate('penalties'))),
              ],
              onChanged: (val) {
                if (val != null) {
                  applyState(() {
                    _selectedMetricFilter = val;
                    if (_selectedMetricFilter == 'absence' || _selectedMetricFilter == 'leave') {
                      _thresholdController.text = '1';
                    } else if (_thresholdController.text == '1') {
                      _thresholdController.text = '01:00';
                    }
                  });
                }
              },
            ),
          ),
          if (isFiltering) ...[
            const SizedBox(width: 5),
            Container(width: 1, height: 18, color: isDark ? Colors.white24 : Colors.grey.shade300),
            const SizedBox(width: 5),
            DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _filterOperator,
                isDense: true,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                items: [
                  DropdownMenuItem(value: 'any', child: Text(provider.translate('any_operator'))),
                  DropdownMenuItem(value: '>=', child: Text(provider.translate('operator_gte'))),
                  DropdownMenuItem(value: '<=', child: Text(provider.translate('operator_lte'))),
                  DropdownMenuItem(value: '>', child: Text(provider.translate('operator_gt'))),
                  DropdownMenuItem(value: '<', child: Text(provider.translate('operator_lt'))),
                ],
                onChanged: (val) {
                  if (val != null) {
                    applyState(() => _filterOperator = val);
                  }
                },
              ),
            ),
            if (_filterOperator != 'any') ...[
              const SizedBox(width: 5),
              Container(
                width: isCount ? 48 : 60,
                height: 24,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(
                    color: const Color(0xFF3B82F6).withValues(alpha: 0.5),
                  ),
                ),
                child: TextField(
                  controller: _thresholdController,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF3B82F6),
                  ),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 4, horizontal: 3),
                    border: InputBorder.none,
                    hintText: isCount ? '1' : '01:00',
                    hintStyle: TextStyle(fontSize: 10.5, color: Colors.grey.shade400),
                  ),
                  onChanged: (_) => applyState(() {}),
                ),
              ),
              PopupMenuButton<String>(
                tooltip: provider.translate('quick_values'),
                padding: EdgeInsets.zero,
                iconSize: 16,
                icon: Icon(
                  Icons.arrow_drop_down_circle_outlined,
                  size: 15,
                  color: isDark ? Colors.white60 : Colors.blueGrey.shade600,
                ),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                onSelected: (val) => applyState(() => _thresholdController.text = val),
                itemBuilder: (context) {
                  if (isCount) {
                    return [
                      PopupMenuItem(value: '1', child: Text(provider.translate('one_day'))),
                      PopupMenuItem(value: '2', child: Text(provider.translate('n_days', params: {'count': '2'}))),
                      PopupMenuItem(value: '3', child: Text(provider.translate('n_days', params: {'count': '3'}))),
                      PopupMenuItem(value: '5', child: Text(provider.translate('n_days', params: {'count': '5'}))),
                    ];
                  }
                  return [
                    PopupMenuItem(value: '00:30', child: Text('${provider.translate('n_mins', params: {'count': '30'})} (00:30)')),
                    PopupMenuItem(value: '01:00', child: Text('${provider.translate('one_hour')} (01:00)')),
                    PopupMenuItem(value: '01:30', child: const Text('01:30')),
                    PopupMenuItem(value: '02:00', child: Text('${provider.translate('n_hours', params: {'count': '2'})} (02:00)')),
                    PopupMenuItem(value: '03:00', child: Text('${provider.translate('n_hours', params: {'count': '3'})} (03:00)')),
                    PopupMenuItem(value: '05:00', child: Text('${provider.translate('n_hours', params: {'count': '5'})} (05:00)')),
                  ];
                },
              ),
            ],
            InkWell(
              onTap: () => applyState(() {
                _selectedMetricFilter = 'all';
                _filterOperator = '>=';
                _thresholdController.text = '01:00';
              }),
              borderRadius: BorderRadius.circular(10),
              child: const Padding(
                padding: EdgeInsets.all(3.0),
                child: Icon(Icons.close_rounded, size: 14, color: Colors.grey),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildCompactSummaryAndPresetsBar({
    required AttendanceProvider provider,
    required bool isDark,
    required int rowCount,
    required double totalDeficitHours,
    required double totalExtraHours,
    required double totalOvertimeHours,
    required int totalDelays,
    required int totalEarlyExits,
    required double totalPenalties,
    required int totalAbsences,
    required int totalLeaves,
    required void Function(VoidCallback) applyState,
  }) {
    final surfaceBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0);

    Widget presetChip({
      required _ColumnGroupPreset preset,
      required String label,
      required IconData icon,
      required Color accent,
    }) {
      final isSelected = _columnPreset == preset;
      return InkWell(
        onTap: () => applyState(() => _columnPreset = preset),
        borderRadius: BorderRadius.circular(8),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected
                ? accent.withValues(alpha: isDark ? 0.25 : 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? accent.withValues(alpha: 0.7) : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected ? accent : (isDark ? Colors.white60 : const Color(0xFF64748B)),
              ),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected
                      ? (isDark ? Colors.white : accent)
                      : (isDark ? Colors.white70 : const Color(0xFF475569)),
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget summaryPill({
      required String label,
      required String value,
      required Color color,
      required IconData icon,
      required VoidCallback onTap,
      bool isActive = false,
    }) {
      return InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: isActive
                ? color.withValues(alpha: 0.2)
                : color.withValues(alpha: isDark ? 0.1 : 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isActive ? color : color.withValues(alpha: 0.28),
              width: isActive ? 1.4 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
              Text(
                '$label: ',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white70 : const Color(0xFF475569),
                ),
              ),
              Text(
                value,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: color,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        children: [
          // Left: Quick Column Group Switcher (fits screen without horizontal scroll!)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                presetChip(
                  preset: _ColumnGroupPreset.all,
                  label: provider.translate('view_all_columns'),
                  icon: Icons.view_column_rounded,
                  accent: const Color(0xFF3B82F6),
                ),
                const SizedBox(width: 4),
                presetChip(
                  preset: _ColumnGroupPreset.hoursAndOt,
                  label: provider.translate('view_hours_ot'),
                  icon: Icons.schedule_rounded,
                  accent: const Color(0xFF10B981),
                ),
                const SizedBox(width: 4),
                presetChip(
                  preset: _ColumnGroupPreset.issuesAndPenalties,
                  label: provider.translate('view_issues_penalties'),
                  icon: Icons.warning_amber_rounded,
                  accent: const Color(0xFFF59E0B),
                ),
                const SizedBox(width: 4),
                presetChip(
                  preset: _ColumnGroupPreset.leaves,
                  label: provider.translate('view_leaves_balance'),
                  icon: Icons.event_available_rounded,
                  accent: const Color(0xFF0284C7),
                ),
              ],
            ),
          ),

          const SizedBox(width: 10),
          Container(width: 1, height: 22, color: borderColor),
          const SizedBox(width: 10),

          // Right: Scrollable Live Interactive KPI Summary Chips (tap to focus & sort!)
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  summaryPill(
                    label: provider.translate('employees_count_label'),
                    value: '$rowCount',
                    color: const Color(0xFF64748B),
                    icon: Icons.groups_rounded,
                    onTap: () => applyState(() {
                      _sortKey = 'name';
                      _sortAscending = true;
                    }),
                  ),
                  const SizedBox(width: 8),
                  summaryPill(
                    label: provider.translate('deficit_shortage_col'),
                    value: '${totalDeficitHours.toStringAsFixed(1)}${provider.translate('unit_hrs_short')}',
                    color: const Color(0xFFEF4444),
                    icon: Icons.hourglass_bottom_rounded,
                    isActive: _sortKey == 'deficit',
                    onTap: () => applyState(() {
                      _columnPreset = _ColumnGroupPreset.hoursAndOt;
                      _sortKey = 'deficit';
                      _sortAscending = false;
                    }),
                  ),
                  const SizedBox(width: 8),
                  summaryPill(
                    label: provider.translate('overtime'),
                    value: '${totalOvertimeHours.toStringAsFixed(1)}${provider.translate('unit_hrs_short')}',
                    color: const Color(0xFF10B981),
                    icon: Icons.bolt_rounded,
                    isActive: _sortKey == 'overtime',
                    onTap: () => applyState(() {
                      _columnPreset = _ColumnGroupPreset.hoursAndOt;
                      _sortKey = 'overtime';
                      _sortAscending = false;
                    }),
                  ),
                  const SizedBox(width: 8),
                  summaryPill(
                    label: '${provider.translate('late_arrival')} / ${provider.translate('early_exit')}',
                    value: '$totalDelays | $totalEarlyExits',
                    color: const Color(0xFFF59E0B),
                    icon: Icons.timer_outlined,
                    isActive: _sortKey == 'delay',
                    onTap: () => applyState(() {
                      _columnPreset = _ColumnGroupPreset.issuesAndPenalties;
                      _sortKey = 'delay';
                      _sortAscending = false;
                    }),
                  ),
                  const SizedBox(width: 8),
                  summaryPill(
                    label: provider.translate('penalties'),
                    value: '${totalPenalties.toStringAsFixed(1)}d',
                    color: const Color(0xFF8B5CF6),
                    icon: Icons.gavel_rounded,
                    isActive: _sortKey == 'penalties',
                    onTap: () => applyState(() {
                      _columnPreset = _ColumnGroupPreset.issuesAndPenalties;
                      _sortKey = 'penalties';
                      _sortAscending = false;
                    }),
                  ),
                  const SizedBox(width: 8),
                  summaryPill(
                    label: provider.translate('absences_col'),
                    value: '$totalAbsences | $totalLeaves ${provider.translate('unit_leaves_short')}',
                    color: const Color(0xFF0284C7),
                    icon: Icons.event_busy_rounded,
                    isActive: _sortKey == 'absences',
                    onTap: () => applyState(() {
                      _columnPreset = _ColumnGroupPreset.issuesAndPenalties;
                      _sortKey = 'absences';
                      _sortAscending = false;
                    }),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, AttendanceProvider provider) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.assessment_outlined, size: 54, color: isDark ? Colors.white24 : Colors.grey.shade400),
          const SizedBox(height: 12),
          Text(
            provider.translate('no_records_periodic'),
            style: TextStyle(fontSize: 14, color: isDark ? Colors.white54 : Colors.grey.shade600),
          ),
        ],
      ),
    );
  }

  String _localizeAuditStatus(PeriodicDailyAudit day, AttendanceProvider provider) {
    if (day.isHoliday) {
      return provider.translate('holiday_status_prefix', params: {'name': day.holidayName});
    }
    if (!day.isWorkingDay) {
      return provider.translate('weekend_off_day');
    }
    if (day.status == 'Absent') {
      return provider.translate('absent');
    }
    if (day.delayMinutes > 0 && day.earlyExitMinutes > 0) {
      return provider.translate('late_early_status', params: {
        'late': '${day.delayMinutes}',
        'early': '${day.earlyExitMinutes}',
      });
    }
    if (day.delayMinutes > 0) {
      return provider.translate('late_status', params: {'late': '${day.delayMinutes}'});
    }
    if (day.earlyExitMinutes > 0) {
      return provider.translate('early_status', params: {'early': '${day.earlyExitMinutes}'});
    }
    if (day.status == 'Present') {
      return provider.translate('present');
    }
    return day.status;
  }

  void _showAuditDialog(PeriodicReportRow row, AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    showDialog(
      context: context,
      builder: (context) {
        return Dialog(
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Container(
            width: math.min(860.0, MediaQuery.of(context).size.width * 0.94),
            height: math.min(620.0, MediaQuery.of(context).size.height * 0.88),
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.15),
                          child: Text(
                            row.employee.name.isNotEmpty ? row.employee.name[0].toUpperCase() : '?',
                            style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              row.employee.name,
                              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                            ),
                            Text(
                              'ID: ${row.employee.id} • ${row.structureName} • ${row.groupName}',
                              style: TextStyle(fontSize: 11.5, color: isDark ? Colors.white60 : Colors.grey.shade600),
                            ),
                          ],
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),

                const Divider(height: 24),

                Text(
                  provider.translate('daily_punch_audit_title', params: {
                    'start': DateFormat('yyyy-MM-dd').format(_startDate),
                    'end': DateFormat('yyyy-MM-dd').format(_endDate),
                  }),
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                ),

                const SizedBox(height: 10),

                // Table of days
                Expanded(
                  child: ListView.separated(
                    itemCount: row.dailyAuditLogs.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, idx) {
                      final day = row.dailyAuditLogs[idx];
                      final isWork = day.isWorkingDay;
                      final isHol = day.isHoliday;
                      final isAbs = day.status == 'Absent';
                      final isLate = day.delayMinutes > 0;
                      final isEarly = day.earlyExitMinutes > 0;

                      final dayOfWeekKey = DateFormat('EEEE').format(day.date).toLowerCase();
                      final translatedDayName = provider.translate(dayOfWeekKey);

                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 120,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(day.dateStr, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                  Text(translatedDayName, style: TextStyle(fontSize: 10.5, color: isDark ? Colors.white54 : Colors.grey)),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 140,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(day.shiftName, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500)),
                                  Text(day.shiftTime, style: TextStyle(fontSize: 10, color: isDark ? Colors.white54 : Colors.grey)),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 110,
                              child: Text(
                                day.hasRecord ? '${day.checkIn}  ➔  ${day.checkOut}' : '-',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                              ),
                            ),
                            SizedBox(
                              width: 100,
                              child: Text(
                                day.actualMinutes > 0
                                    ? '${(day.actualMinutes / 60.0).toStringAsFixed(1)}${provider.translate('unit_hrs_short')} ${provider.translate('worked_suffix')}'
                                    : '-',
                                style: const TextStyle(fontSize: 11),
                              ),
                            ),
                            Expanded(
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                    decoration: BoxDecoration(
                                      color: isAbs
                                          ? const Color(0xFFEF4444).withValues(alpha: 0.12)
                                          : isHol
                                              ? const Color(0xFF8B5CF6).withValues(alpha: 0.12)
                                              : (isLate || isEarly)
                                                  ? const Color(0xFFF59E0B).withValues(alpha: 0.12)
                                                  : !isWork
                                                      ? Colors.grey.withValues(alpha: 0.12)
                                                      : const Color(0xFF10B981).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      _localizeAuditStatus(day, provider),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w600,
                                        color: isAbs
                                            ? const Color(0xFFEF4444)
                                            : isHol
                                                ? const Color(0xFF8B5CF6)
                                                : (isLate || isEarly)
                                                    ? const Color(0xFFF59E0B)
                                                    : !isWork
                                                        ? Colors.grey
                                                        : const Color(0xFF10B981),
                                      ),
                                    ),
                                  ),
                                  if (day.extraTimeMinutes > 0) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF0284C7).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '+${(day.extraTimeMinutes / 60.0).toStringAsFixed(1)}${provider.translate('unit_hrs_short')} ${provider.translate('extra_time')}',
                                        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
                                      ),
                                    ),
                                  ],
                                  if (day.overtimeMinutes > 0) ...[
                                    const SizedBox(width: 6),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        '+${(day.overtimeMinutes / 60.0).toStringAsFixed(1)}${provider.translate('unit_hrs_short')} ${provider.translate('ot_suffix')}',
                                        style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _exportExcel(List<PeriodicReportRow> rows, AttendanceProvider provider) async {
    setState(() => _isExporting = true);
    try {
      await ExportService.exportPeriodicReportToExcel(
        rows: rows,
        startDate: _startDate,
        endDate: _endDate,
        profile: provider.companyProfile,
        languageCode: provider.currentLanguage,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.translate('periodic_excel_success')),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.translate('periodic_excel_failed', params: {'error': '$e'})),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _exportPdf(List<PeriodicReportRow> rows, AttendanceProvider provider) async {
    setState(() => _isExporting = true);
    try {
      await ExportService.exportPeriodicReportToPdf(
        rows: rows,
        startDate: _startDate,
        endDate: _endDate,
        profile: provider.companyProfile,
        languageCode: provider.currentLanguage,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.translate('periodic_pdf_success')),
            backgroundColor: const Color(0xFF10B981),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(provider.translate('periodic_pdf_failed', params: {'error': '$e'})),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }
}

class _ColDef {
  final String key;
  final String label;
  final double width;
  final Color accent;
  final bool isNumeric;
  final Widget Function(PeriodicReportRow row, double colWidth) cellBuilder;
  final Widget Function(double colWidth) totalBuilder;

  const _ColDef({
    required this.key,
    required this.label,
    required this.width,
    required this.accent,
    required this.isNumeric,
    required this.cellBuilder,
    required this.totalBuilder,
  });
}

class _PeriodicDataTable extends StatefulWidget {
  final List<PeriodicReportRow> rows;
  final AttendanceProvider provider;
  final bool isDark;
  final _ColumnGroupPreset preset;
  final String sortKey;
  final bool sortAscending;
  final ValueChanged<String> onSort;
  final ValueChanged<PeriodicReportRow> onRowTap;
  final double totalReqHours;
  final double totalWorkedHours;
  final double totalDeficitHours;
  final double totalExtraHours;
  final double totalOvertimeHours;
  final int totalDelayMins;
  final int totalDelayCount;
  final int totalEarlyMins;
  final int totalEarlyCount;
  final double totalPenalties;
  final int totalAbsences;
  final int totalDailyLeaves;
  final double totalHourlyLeaves;

  const _PeriodicDataTable({
    required this.rows,
    required this.provider,
    required this.isDark,
    required this.preset,
    required this.sortKey,
    required this.sortAscending,
    required this.onSort,
    required this.onRowTap,
    required this.totalReqHours,
    required this.totalWorkedHours,
    required this.totalDeficitHours,
    required this.totalExtraHours,
    required this.totalOvertimeHours,
    required this.totalDelayMins,
    required this.totalDelayCount,
    required this.totalEarlyMins,
    required this.totalEarlyCount,
    required this.totalPenalties,
    required this.totalAbsences,
    required this.totalDailyLeaves,
    required this.totalHourlyLeaves,
  });

  @override
  State<_PeriodicDataTable> createState() => _PeriodicDataTableState();
}

class _PeriodicDataTableState extends State<_PeriodicDataTable> {
  final ScrollController _vertCtrl = ScrollController();
  final ScrollController _headerHorizCtrl = ScrollController();
  final ScrollController _bodyHorizCtrl = ScrollController();
  final ScrollController _footerHorizCtrl = ScrollController();
  bool _isSyncingHoriz = false;
  int? _hoveredRow;

  static const double _headerHeight = 52.0;
  static const double _rowHeight = 56.0;
  static const double _footerHeight = 46.0;
  static const TextStyle _tabularNumBase = TextStyle(
    fontFeatures: [FontFeature.tabularFigures()],
  );

  @override
  void initState() {
    super.initState();
    _bodyHorizCtrl.addListener(() => _syncHoriz(_bodyHorizCtrl, _headerHorizCtrl, _footerHorizCtrl));
    _headerHorizCtrl.addListener(() => _syncHoriz(_headerHorizCtrl, _bodyHorizCtrl, _footerHorizCtrl));
    _footerHorizCtrl.addListener(() => _syncHoriz(_footerHorizCtrl, _bodyHorizCtrl, _headerHorizCtrl));
  }

  void _syncHoriz(ScrollController src, ScrollController t1, ScrollController t2) {
    if (_isSyncingHoriz || !src.hasClients) return;
    _isSyncingHoriz = true;
    final offset = src.offset;
    for (final t in [t1, t2]) {
      if (t.hasClients) {
        final clamped = offset.clamp(0.0, t.position.maxScrollExtent);
        if ((t.offset - clamped).abs() > 0.5) {
          t.jumpTo(clamped);
        }
      }
    }
    _isSyncingHoriz = false;
  }

  void _scrollHorizontallyBy(double delta) {
    if (!_bodyHorizCtrl.hasClients) return;
    final target = (_bodyHorizCtrl.offset + delta).clamp(0.0, _bodyHorizCtrl.position.maxScrollExtent);
    _bodyHorizCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _vertCtrl.dispose();
    _headerHorizCtrl.dispose();
    _bodyHorizCtrl.dispose();
    _footerHorizCtrl.dispose();
    super.dispose();
  }

  List<_ColDef> _buildColumnDefs() {
    final p = widget.provider;
    final hrsUnit = p.translate('unit_hrs_short');
    final daysUnit = p.translate('unit_days_short');
    final minsUnit = p.translate('unit_mins_short');
    final isDark = widget.isDark;
    final mutedDashColor = isDark ? Colors.white24 : const Color(0xFFCBD5E1);
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText = isDark ? Colors.white70 : const Color(0xFF475569);

    Widget dash() => Text(
          '—',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: mutedDashColor),
        );

    Widget numCell(String text, {Color? color, FontWeight weight = FontWeight.w700, double size = 14}) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: _tabularNumBase.copyWith(
          fontSize: size,
          fontWeight: weight,
          color: color ?? primaryText,
        ),
      );
    }

    Widget badgeNum(String text, Color color, {bool strongBg = false}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: strongBg ? (isDark ? 0.22 : 0.14) : (isDark ? 0.14 : 0.1)),
          borderRadius: BorderRadius.circular(7),
          border: Border.all(color: color.withValues(alpha: 0.32)),
        ),
        child: Text(
          text,
          maxLines: 1,
          style: _tabularNumBase.copyWith(
            fontSize: 13.5,
            fontWeight: FontWeight.bold,
            color: isDark ? color.withValues(alpha: 0.95) : color,
          ),
        ),
      );
    }

    Widget countCombo(int mins, int count, Color color) {
      if (mins <= 0) return dash();
      return Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '$mins$minsUnit',
            style: _tabularNumBase.copyWith(
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: color.withValues(alpha: isDark ? 0.2 : 0.12),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              '${count}x',
              style: _tabularNumBase.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
          ),
        ],
      );
    }

    final colReq = _ColDef(
      key: 'required',
      label: p.translate('req_hrs_col'),
      width: 112,
      accent: const Color(0xFF64748B),
      isNumeric: true,
      cellBuilder: (r, _) => numCell('${r.requiredHours.toStringAsFixed(1)}$hrsUnit', color: secondaryText, weight: FontWeight.w600),
      totalBuilder: (_) => numCell('${widget.totalReqHours.toStringAsFixed(1)}$hrsUnit', color: primaryText, size: 13.5),
    );

    final colActual = _ColDef(
      key: 'actual',
      label: p.translate('actual_hrs_col'),
      width: 118,
      accent: const Color(0xFF0F766E),
      isNumeric: true,
      cellBuilder: (r, _) => numCell('${r.actualWorkedHours.toStringAsFixed(1)}$hrsUnit', size: 14.5),
      totalBuilder: (_) => numCell('${widget.totalWorkedHours.toStringAsFixed(1)}$hrsUnit', color: primaryText, size: 14),
    );

    final colDeficit = _ColDef(
      key: 'deficit',
      label: p.translate('deficit_shortage_col'),
      width: 118,
      accent: const Color(0xFFEF4444),
      isNumeric: true,
      cellBuilder: (r, _) => r.deficitHours > 0
          ? badgeNum('-${r.deficitHours.toStringAsFixed(1)}$hrsUnit', const Color(0xFFEF4444), strongBg: true)
          : dash(),
      totalBuilder: (_) => widget.totalDeficitHours > 0
          ? numCell('-${widget.totalDeficitHours.toStringAsFixed(1)}$hrsUnit', color: const Color(0xFFEF4444), size: 13.5)
          : dash(),
    );

    final colExtra = _ColDef(
      key: 'extra',
      label: p.translate('extra_time_hrs_col'),
      width: 114,
      accent: const Color(0xFF0284C7),
      isNumeric: true,
      cellBuilder: (r, _) => r.extraTimeHours > 0
          ? badgeNum('+${r.extraTimeHours.toStringAsFixed(1)}$hrsUnit', const Color(0xFF0284C7))
          : dash(),
      totalBuilder: (_) => widget.totalExtraHours > 0
          ? numCell('+${widget.totalExtraHours.toStringAsFixed(1)}$hrsUnit', color: const Color(0xFF0284C7), size: 13.5)
          : dash(),
    );

    final colOt = _ColDef(
      key: 'overtime',
      label: p.translate('overtime_hrs_col'),
      width: 118,
      accent: const Color(0xFF10B981),
      isNumeric: true,
      cellBuilder: (r, _) => r.totalOvertimeHours > 0
          ? badgeNum('+${r.totalOvertimeHours.toStringAsFixed(1)}$hrsUnit', const Color(0xFF10B981), strongBg: true)
          : dash(),
      totalBuilder: (_) => widget.totalOvertimeHours > 0
          ? numCell('+${widget.totalOvertimeHours.toStringAsFixed(1)}$hrsUnit', color: const Color(0xFF10B981), size: 13.5)
          : dash(),
    );

    final colDelay = _ColDef(
      key: 'delay',
      label: p.translate('delay_m_col'),
      width: 124,
      accent: const Color(0xFFF59E0B),
      isNumeric: true,
      cellBuilder: (r, _) => countCombo(r.delayMinutes, r.delayCount, const Color(0xFFD97706)),
      totalBuilder: (_) => widget.totalDelayMins > 0
          ? countCombo(widget.totalDelayMins, widget.totalDelayCount, const Color(0xFFD97706))
          : dash(),
    );

    final colEarly = _ColDef(
      key: 'early',
      label: p.translate('early_exit_m_col'),
      width: 124,
      accent: const Color(0xFFF97316),
      isNumeric: true,
      cellBuilder: (r, _) => countCombo(r.earlyExitMinutes, r.earlyExitCount, const Color(0xFFEA580C)),
      totalBuilder: (_) => widget.totalEarlyMins > 0
          ? countCombo(widget.totalEarlyMins, widget.totalEarlyCount, const Color(0xFFEA580C))
          : dash(),
    );

    final colPenalties = _ColDef(
      key: 'penalties',
      label: p.translate('penalties_col'),
      width: 112,
      accent: const Color(0xFF8B5CF6),
      isNumeric: true,
      cellBuilder: (r, _) => r.penaltyDeductions > 0
          ? badgeNum('${r.penaltyDeductions.toStringAsFixed(1)} $daysUnit', const Color(0xFF8B5CF6))
          : dash(),
      totalBuilder: (_) => widget.totalPenalties > 0
          ? numCell('${widget.totalPenalties.toStringAsFixed(1)} $daysUnit', color: const Color(0xFF8B5CF6), size: 13.5)
          : dash(),
    );

    final colAbsences = _ColDef(
      key: 'absences',
      label: p.translate('absences_col'),
      width: 110,
      accent: const Color(0xFFDC2626),
      isNumeric: true,
      cellBuilder: (r, _) => r.absentDays > 0
          ? badgeNum('${r.absentDays} $daysUnit', const Color(0xFFDC2626), strongBg: true)
          : dash(),
      totalBuilder: (_) => widget.totalAbsences > 0
          ? numCell('${widget.totalAbsences} $daysUnit', color: const Color(0xFFDC2626), size: 13.5)
          : dash(),
    );

    final colDailyLeaves = _ColDef(
      key: 'daily_leaves',
      label: p.translate('daily_leaves_col'),
      width: 112,
      accent: const Color(0xFF14B8A6),
      isNumeric: true,
      cellBuilder: (r, _) => r.dailyLeaveDays > 0
          ? numCell('${r.dailyLeaveDays} $daysUnit', color: const Color(0xFF0D9488))
          : dash(),
      totalBuilder: (_) => widget.totalDailyLeaves > 0
          ? numCell('${widget.totalDailyLeaves} $daysUnit', color: const Color(0xFF0D9488), size: 13.5)
          : dash(),
    );

    final colHourlyLeaves = _ColDef(
      key: 'hourly_leaves',
      label: p.translate('hourly_perm_col'),
      width: 116,
      accent: const Color(0xFF0EA5E9),
      isNumeric: true,
      cellBuilder: (r, _) => r.hourlyLeaveHours > 0
          ? numCell('${r.hourlyLeaveHours.toStringAsFixed(1)}$hrsUnit', color: const Color(0xFF0284C7))
          : dash(),
      totalBuilder: (_) => widget.totalHourlyLeaves > 0
          ? numCell('${widget.totalHourlyLeaves.toStringAsFixed(1)}$hrsUnit', color: const Color(0xFF0284C7), size: 13.5)
          : dash(),
    );

    final colAnnual = _ColDef(
      key: 'annual',
      label: p.translate('remaining_annual_col'),
      width: 146,
      accent: const Color(0xFF2563EB),
      isNumeric: true,
      cellBuilder: (r, _) => Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${r.remainingAnnualDays.toStringAsFixed(1)} $daysUnit',
            style: _tabularNumBase.copyWith(
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: const Color(0xFF2563EB),
            ),
          ),
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF2563EB).withValues(alpha: isDark ? 0.2 : 0.1),
              borderRadius: BorderRadius.circular(5),
            ),
            child: Text(
              '${r.remainingAnnualHours.toStringAsFixed(0)}$hrsUnit',
              style: _tabularNumBase.copyWith(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF2563EB),
              ),
            ),
          ),
        ],
      ),
      totalBuilder: (_) => dash(),
    );

    final colDept = _ColDef(
      key: 'dept',
      label: p.translate('dept_col'),
      width: 130,
      accent: const Color(0xFF64748B),
      isNumeric: false,
      cellBuilder: (r, _) => Text(
        r.structureName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: secondaryText),
      ),
      totalBuilder: (_) => const SizedBox.shrink(),
    );

    final colGroup = _ColDef(
      key: 'group',
      label: p.translate('group_policy_col'),
      width: 130,
      accent: const Color(0xFF64748B),
      isNumeric: false,
      cellBuilder: (r, _) => Text(
        r.groupName,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: secondaryText),
      ),
      totalBuilder: (_) => const SizedBox.shrink(),
    );

    switch (widget.preset) {
      case _ColumnGroupPreset.hoursAndOt:
        return [colReq, colActual, colDeficit, colExtra, colOt];
      case _ColumnGroupPreset.issuesAndPenalties:
        return [colDelay, colEarly, colPenalties, colAbsences];
      case _ColumnGroupPreset.leaves:
        return [colDailyLeaves, colHourlyLeaves, colAnnual];
      case _ColumnGroupPreset.all:
        return [
          colReq,
          colActual,
          colDeficit,
          colExtra,
          colOt,
          colDelay,
          colEarly,
          colPenalties,
          colAbsences,
          colDailyLeaves,
          colHourlyLeaves,
          colAnnual,
          colDept,
          colGroup,
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final rows = widget.rows;
    final p = widget.provider;
    final cols = _buildColumnDefs();

    final cardBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final headerBg = isDark ? const Color(0xFF0F172A) : const Color(0xFF1E293B);
    final frozenBg = isDark ? const Color(0xFF162236) : const Color(0xFFFAFBFD);
    final footerBg = isDark ? const Color(0xFF18253A) : const Color(0xFFF1F5F9);
    final gridLine = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);
    final hoverBg = isDark ? const Color(0xFF1D4ED8).withValues(alpha: 0.16) : const Color(0xFFEFF6FF);

    return Container(
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: gridLine, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.05),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(11),
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
            },
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final frozenWidth = constraints.maxWidth < 700 ? 185.0 : 255.0;
              final availableMetricWidth = math.max(0.0, constraints.maxWidth - frozenWidth);
              final rawTotalMetricWidth = cols.fold<double>(0.0, (s, c) => s + c.width);
              final needsHorizScroll = rawTotalMetricWidth > availableMetricWidth + 1;
              final scale = needsHorizScroll ? 1.0 : (availableMetricWidth / rawTotalMetricWidth);
              final effectiveWidths = cols.map((c) => c.width * scale).toList();
              final totalMetricWidth = effectiveWidths.fold<double>(0.0, (s, w) => s + w);

              return Column(
                children: [
                  // 1. Sticky Header Row
                  Container(
                    height: _headerHeight,
                    decoration: BoxDecoration(
                      color: headerBg,
                      border: Border(bottom: BorderSide(color: gridLine, width: 1.2)),
                    ),
                    child: Row(
                      children: [
                        // Frozen Employee Header Cell
                        InkWell(
                          onTap: () => widget.onSort('name'),
                          child: Container(
                            width: frozenWidth,
                            height: _headerHeight,
                            padding: const EdgeInsetsDirectional.only(start: 12, end: 8),
                            decoration: BoxDecoration(
                              border: BorderDirectional(
                                end: BorderSide(color: Colors.white.withValues(alpha: 0.14), width: 1.5),
                              ),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Row(
                                    children: [
                                      Text(
                                        '#  ${p.translate('employee_col')}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 13,
                                          color: widget.sortKey == 'name'
                                              ? const Color(0xFF34D399)
                                              : Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(
                                        widget.sortKey == 'name'
                                            ? (widget.sortAscending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded)
                                            : Icons.unfold_more_rounded,
                                        size: 14,
                                        color: widget.sortKey == 'name'
                                            ? const Color(0xFF34D399)
                                            : Colors.white38,
                                      ),
                                    ],
                                  ),
                                ),
                                if (needsHorizScroll) ...[
                                  InkWell(
                                    onTap: () => _scrollHorizontallyBy(
                                      Directionality.of(context) == TextDirection.rtl ? 280 : -280,
                                    ),
                                    borderRadius: BorderRadius.circular(5),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: const Icon(Icons.chevron_left_rounded, size: 16, color: Colors.white),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: () => _scrollHorizontallyBy(
                                      Directionality.of(context) == TextDirection.rtl ? -280 : 280,
                                    ),
                                    borderRadius: BorderRadius.circular(5),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: const Icon(Icons.chevron_right_rounded, size: 16, color: Colors.white),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                        // Scrollable Metric Headers
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _headerHorizCtrl,
                            scrollDirection: Axis.horizontal,
                            physics: const ClampingScrollPhysics(),
                            child: SizedBox(
                              width: totalMetricWidth,
                              height: _headerHeight,
                              child: Row(
                                children: [
                                  for (int ci = 0; ci < cols.length; ci++)
                                    _buildMetricHeaderCell(cols[ci], effectiveWidths[ci]),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. Scrollable Table Body (vertical scroll locks frozen column & metrics together!)
                  Expanded(
                    child: Scrollbar(
                      controller: _vertCtrl,
                      thumbVisibility: true,
                      child: SingleChildScrollView(
                        controller: _vertCtrl,
                        scrollDirection: Axis.vertical,
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Frozen Employee Column Rows
                            SizedBox(
                              width: frozenWidth,
                              child: Column(
                                children: [
                                  for (int ri = 0; ri < rows.length; ri++)
                                    _buildFrozenEmployeeCell(
                                      row: rows[ri],
                                      index: ri,
                                      width: frozenWidth,
                                      bg: _hoveredRow == ri
                                          ? hoverBg
                                          : (ri.isEven
                                              ? frozenBg
                                              : (isDark ? const Color(0xFF1A2840) : const Color(0xFFF4F7FB))),
                                      gridLine: gridLine,
                                    ),
                                ],
                              ),
                            ),
                            // Scrollable Metric Body Rows
                            Expanded(
                              child: Scrollbar(
                                controller: _bodyHorizCtrl,
                                thumbVisibility: needsHorizScroll,
                                child: SingleChildScrollView(
                                  controller: _bodyHorizCtrl,
                                  scrollDirection: Axis.horizontal,
                                  physics: const ClampingScrollPhysics(),
                                  child: SizedBox(
                                    width: totalMetricWidth,
                                    child: Column(
                                      children: [
                                        for (int ri = 0; ri < rows.length; ri++)
                                          _buildMetricRow(
                                            row: rows[ri],
                                            index: ri,
                                            cols: cols,
                                            widths: effectiveWidths,
                                            bg: _hoveredRow == ri
                                                ? hoverBg
                                                : (ri.isEven
                                                    ? cardBg
                                                    : (isDark
                                                        ? Colors.white.withValues(alpha: 0.025)
                                                        : const Color(0xFFF8FAFC))),
                                            gridLine: gridLine,
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),

                  // 3. Pinned Summary Totals Footer Row
                  Container(
                    height: _footerHeight,
                    decoration: BoxDecoration(
                      color: footerBg,
                      border: Border(top: BorderSide(color: gridLine, width: 1.5)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: frozenWidth,
                          height: _footerHeight,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            border: BorderDirectional(
                              end: BorderSide(color: gridLine, width: 1.5),
                            ),
                          ),
                          alignment: AlignmentDirectional.centerStart,
                          child: Row(
                            children: [
                              const Icon(Icons.functions_rounded, size: 17, color: Color(0xFF10B981)),
                              const SizedBox(width: 8),
                              Text(
                                '${p.translate('totals_summary_row')} (${rows.length})',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: SingleChildScrollView(
                            controller: _footerHorizCtrl,
                            scrollDirection: Axis.horizontal,
                            physics: const ClampingScrollPhysics(),
                            child: SizedBox(
                              width: totalMetricWidth,
                              height: _footerHeight,
                              child: Row(
                                children: [
                                  for (int ci = 0; ci < cols.length; ci++)
                                    Container(
                                      width: effectiveWidths[ci],
                                      height: _footerHeight,
                                      padding: const EdgeInsets.symmetric(horizontal: 8),
                                      decoration: BoxDecoration(
                                        border: BorderDirectional(
                                          end: BorderSide(color: gridLine),
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: cols[ci].totalBuilder(effectiveWidths[ci]),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildMetricHeaderCell(_ColDef col, double width) {
    final isSorted = widget.sortKey == col.key;
    return InkWell(
      onTap: () => widget.onSort(col.key),
      child: Container(
        width: width,
        height: _headerHeight,
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: col.accent, width: 3),
          ),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            border: BorderDirectional(
              end: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
          ),
          alignment: col.isNumeric ? Alignment.center : AlignmentDirectional.centerStart,
          child: Row(
            mainAxisAlignment: col.isNumeric ? MainAxisAlignment.center : MainAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  col.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: col.isNumeric ? TextAlign.center : TextAlign.start,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 12,
                    height: 1.15,
                    color: isSorted ? const Color(0xFF34D399) : Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Icon(
                isSorted
                    ? (widget.sortAscending ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded)
                    : Icons.unfold_more_rounded,
                size: 13,
                color: isSorted ? const Color(0xFF34D399) : Colors.white30,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFrozenEmployeeCell({
    required PeriodicReportRow row,
    required int index,
    required double width,
    required Color bg,
    required Color gridLine,
  }) {
    final isDark = widget.isDark;
    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredRow = index),
      onExit: (_) {
        if (_hoveredRow == index) setState(() => _hoveredRow = null);
      },
      child: InkWell(
        onTap: () => widget.onRowTap(row),
        child: Container(
          width: width,
          height: _rowHeight,
          decoration: BoxDecoration(
            color: bg,
            border: Border(
              bottom: BorderSide(color: gridLine),
            ),
          ),
          child: Container(
            padding: const EdgeInsetsDirectional.only(start: 10, end: 8),
            decoration: BoxDecoration(
              border: BorderDirectional(
                end: BorderSide(color: gridLine, width: 1.5),
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 24,
                  child: Text(
                    '${index + 1}',
                    textAlign: TextAlign.center,
                    style: _tabularNumBase.copyWith(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                CircleAvatar(
                  radius: 15,
                  backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.16),
                  child: Text(
                    row.employee.name.isNotEmpty ? row.employee.name[0].toUpperCase() : '?',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF10B981),
                    ),
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row.employee.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: isDark ? Colors.white : const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        '${row.employee.id} • ${row.structureName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? Colors.white54 : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                Tooltip(
                  message: widget.provider.translate('view_daily_audit_tooltip'),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      Icons.visibility_outlined,
                      size: 17,
                      color: _hoveredRow == index
                          ? const Color(0xFF10B981)
                          : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMetricRow({
    required PeriodicReportRow row,
    required int index,
    required List<_ColDef> cols,
    required List<double> widths,
    required Color bg,
    required Color gridLine,
  }) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredRow = index),
      onExit: (_) {
        if (_hoveredRow == index) setState(() => _hoveredRow = null);
      },
      child: InkWell(
        onTap: () => widget.onRowTap(row),
        child: Container(
          height: _rowHeight,
          decoration: BoxDecoration(
            color: bg,
            border: Border(
              bottom: BorderSide(color: gridLine),
            ),
          ),
          child: Row(
            children: [
              for (int ci = 0; ci < cols.length; ci++)
                Container(
                  width: widths[ci],
                  height: _rowHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    border: BorderDirectional(
                      end: BorderSide(color: gridLine),
                    ),
                  ),
                  alignment: cols[ci].isNumeric ? Alignment.center : AlignmentDirectional.centerStart,
                  child: cols[ci].cellBuilder(row, widths[ci]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
