import 'dart:math' as math;
import 'dart:ui' show FontFeature, PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../utils/platform_helper.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';

import '../../models/attendance_record.dart';
import '../../models/hr_models.dart';
import '../../models/request_model.dart';
import '../../providers/attendance_provider.dart';
import '../../services/export_service.dart';
import '../glass_container.dart';
import '../neu_button.dart';
import '../compact_date_picker_dialog.dart';
import '../new_request_dialog.dart';
import 'employee_day_punch_dialog.dart';

enum _DailyColumnPreset { all, timesAndHours, delaysAndOt }

class HrDailyReportTab extends StatefulWidget {
  final String searchQuery;

  const HrDailyReportTab({super.key, this.searchQuery = ''});

  @override
  State<HrDailyReportTab> createState() => _HrDailyReportTabState();
}

class _HrDailyReportTabState extends State<HrDailyReportTab> {
  DateTime _selectedDate = DateTime.now();
  String? _selectedStructureId;
  String? _selectedShiftId;
  String? _selectedGroupId;
  String _statusFilter = 'all'; // 'all', 'present', 'late', 'absent', 'leave'
  late TextEditingController _searchController;
  Map<String, dynamic>? _selectedRow;
  _DailyColumnPreset _columnPreset = _DailyColumnPreset.all;
  String _sortKey = 'name';
  bool _sortAscending = true;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.searchQuery);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadRecordsForDate(_selectedDate);
    });
  }

  void _loadRecordsForDate(DateTime date) {
    if (!mounted) return;
    final provider = Provider.of<AttendanceProvider>(context, listen: false);
    // Last 28 days are already kept fresh in memory by the 30-day real-time stream
    final liveWindowCutoff = DateTime.now().subtract(const Duration(days: 28));
    final from = DateTime(
      date.year,
      date.month,
      date.day,
    ).subtract(const Duration(days: 1));
    if (!from.isBefore(liveWindowCutoff)) {
      return;
    }
    final to = DateTime(
      date.year,
      date.month,
      date.day,
      23,
      59,
      59,
    ).add(const Duration(days: 1));
    provider.loadHistoricalRecordsForRange(from, to);
  }

  @override
  void didUpdateWidget(covariant HrDailyReportTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.searchQuery != oldWidget.searchQuery &&
        widget.searchQuery != _searchController.text) {
      _searchController.text = widget.searchQuery;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  bool _matchesStructure(
    String? empStructureId,
    String? targetStructureId,
    List<OrgStructure> structures,
  ) {
    if (targetStructureId == null || targetStructureId == 'all') {
      return true;
    }
    if (empStructureId == null || empStructureId.isEmpty) {
      return false;
    }
    if (empStructureId.trim().toLowerCase() ==
        targetStructureId.trim().toLowerCase()) {
      return true;
    }
    // Check if empStructureId is a descendant/sub-branch of targetStructureId
    String? currentId = empStructureId;
    final visited = <String>{};
    while (currentId != null && !visited.contains(currentId)) {
      visited.add(currentId);
      final struct = structures.where((s) => s.id == currentId).firstOrNull;
      if (struct == null) break;
      if (struct.parentId == targetStructureId) {
        return true;
      }
      currentId = struct.parentId;
    }
    return false;
  }

  String _formatMinutes(int minutes) {
    if (minutes <= 0) return '-';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    if (h > 0) return '${h}h ${m}m';
    return '${m}m';
  }

  String _localizeStatus(String status, AttendanceProvider provider) {
    switch (status) {
      case 'Late':
        return provider.translate('late_kpi');
      case 'Present':
        return provider.translate('present');
      case 'Absent':
        return provider.translate('absent');
      case 'Day Off':
        return provider.translate('day_off_status');
      case 'Upcoming':
        return provider.translate('upcoming_status');
      case 'Active':
        return provider.translate('active_status');
      default:
        return status;
    }
  }

  String _localizeClockTime(String clockTime, AttendanceProvider provider) {
    switch (clockTime) {
      case 'No Punch':
        return provider.translate('no_punch_label');
      case 'Off Duty':
        return provider.translate('off_duty_label');
      case 'Scheduled':
        return provider.translate('scheduled_label');
      default:
        return clockTime;
    }
  }

  /// Compiles full history-like attendance analytics for a single employee on the given date
  Map<String, dynamic> _compileEmployeeDayData({
    required CompanyEmployee emp,
    required DateTime date,
    required AttendanceProvider provider,
    List<AttendanceRecord>? windowRecords,
    List<Request>? allCombinedRequests,
  }) {
    final activeGroupId = provider.getGroupIdForDate(emp, date);
    final group = provider.groups
        .where((g) => g.id == activeGroupId)
        .firstOrNull;
    final shift = provider.getShiftForDate(emp, date);
    final structure = provider.structures
        .where((s) => s.id == emp.structureId)
        .firstOrNull;

    final isWorkingDay = shift.isWorkingDay(date);
    final startTimeStr = shift.getStartTimeForDate(date);
    final endTimeStr = shift.getEndTimeForDate(date);

    final partsStart = startTimeStr.split(':');
    final partsEnd = endTimeStr.split(':');
    final shiftStartMinutes = partsStart.length >= 2
        ? int.parse(partsStart[0]) * 60 + int.parse(partsStart[1])
        : 540;
    final shiftEndMinutes = partsEnd.length >= 2
        ? int.parse(partsEnd[0]) * 60 + int.parse(partsEnd[1])
        : 1020;

    // Compile day requests
    final allRequests =
        allCombinedRequests ??
        [...provider.allCompanyRequests, ...provider.requests];

    final empRequests = allRequests.where((r) {
      return provider.matchesEmployeeRequest(r, emp);
    }).toList();

    final dateRecords = provider.getRecordsForDate(
      date,
      emp: emp,
      recordsPool: windowRecords,
      requestsPool: empRequests,
    );
    final sortedRecords = List<AttendanceRecord>.from(dateRecords)
      ..sort((a, b) => a.checkIn.compareTo(b.checkIn));

    final dateStrFormatted = DateFormat('MMMM d, yyyy').format(date);
    final shortDateStr = DateFormat('MMMM d').format(date);

    final dayRequests = <Request>[];
    bool hasFullDayLeave = false;
    String leaveType = '';
    int approvedHourlyLeaveMinutes = 0;
    bool hasApprovedOt = false;
    int approvedOtMinutes = 0;
    bool hasApprovedMissingPunch = false;

    for (var req in empRequests) {
      final reqDate = req.date;
      bool dateMatches = false;

      if (reqDate.contains(' - ')) {
        try {
          final parts = reqDate.split(' - ');
          final end = DateFormat('MMMM d, yyyy').parse(parts[1].trim());
          var startStr = parts[0].trim();
          if (!startStr.contains(',')) {
            startStr = '$startStr, ${end.year}';
          }
          final start = DateFormat('MMMM d, yyyy').parse(startStr);
          final target = DateTime(date.year, date.month, date.day);
          final sOnly = DateTime(start.year, start.month, start.day);
          final eOnly = DateTime(end.year, end.month, end.day);
          if ((target.isAtSameMomentAs(sOnly) || target.isAfter(sOnly)) &&
              (target.isAtSameMomentAs(eOnly) || target.isBefore(eOnly))) {
            dateMatches = true;
          }
        } catch (_) {}
      } else if (reqDate.contains(dateStrFormatted) ||
          reqDate.contains(shortDateStr)) {
        dateMatches = true;
      }

      if (dateMatches) {
        dayRequests.add(req);
        if (req.status == 'Approved') {
          if (req.type == 'Hourly Leave' ||
              req.type.toLowerCase().contains('hourly')) {
            final mins = parseHourlyLeaveDurationMinutes(req.duration);
            approvedHourlyLeaveMinutes += mins > 0 ? mins : 60;
          } else if (req.type.contains('Leave')) {
            hasFullDayLeave = true;
            leaveType = req.type;
          } else if (req.type == 'Missing Punch' ||
              req.type == 'Forgot to Clock In' ||
              req.type == 'Forgot to Clock Out') {
            hasApprovedMissingPunch = true;
          }
          if (req.type == 'Overtime Approval') {
            hasApprovedOt = true;
            final parsed = parseOvertimeApprovalDurationMinutes(req.duration);
            approvedOtMinutes += (parsed > 0 ? parsed : 0);
          }
        }
      }
    }

    final holiday = provider.getHolidayForEmployee(date, group?.id);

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

    final isToday = DateUtils.isSameDay(date, DateTime.now());
    final hasUnexcusedMissedPunch =
        !hasApprovedMissingPunch &&
        sortedRecords.isNotEmpty &&
        sortedRecords.any((rec) {
          if (rec.checkIn == rec.checkOut) return true;
          if (rec.checkOut == null) {
            if (!isToday) return true;
            if (DateTime.now().isAfter(shiftEnd)) return true;
          }
          return false;
        });

    int totalActualMinutes = 0;
    int dutyMinutes = 0;
    int restMinutes = 0;
    int delayMinutes = 0;
    int earlyExitMinutes = 0;
    int extraTimeMinutes = 0;
    int nightExtraMinutes = 0;
    int overtimeMinutes = 0;
    bool hasActiveSession = false;

    // 1. Session strings & actual duration
    final List<String> sessionTimes = [];
    if (sortedRecords.isNotEmpty) {
      for (var rec in sortedRecords) {
        final isMissedCheckIn = rec.checkIn == rec.checkOut;
        final startStr = isMissedCheckIn
            ? '--:--'
            : DateFormat('HH:mm').format(rec.checkIn);
        final endStr = rec.checkOut != null
            ? DateFormat('HH:mm').format(rec.checkOut!)
            : (isToday ? 'Active' : 'Missing');

        if (rec.checkOut == null && isToday) {
          hasActiveSession = true;
        }
        sessionTimes.add('$startStr - $endStr');
        if (!hasUnexcusedMissedPunch) {
          totalActualMinutes += rec.duration.inMinutes;
        }
      }
    }

    String clockTimeStr = sessionTimes.isNotEmpty
        ? sessionTimes.join('\n')
        : '-';

    if (!hasUnexcusedMissedPunch) {
      // 2. Break / Rest calculation
      if (sortedRecords.length > 1) {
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

        int totalExcusedRest = 0;
        for (int i = 0; i < sortedRecords.length - 1; i++) {
          final currentOut = sortedRecords[i].checkOut;
          final nextIn = sortedRecords[i + 1].checkIn;
          if (currentOut != null && nextIn.isAfter(currentOut)) {
            if (bStart != null && bEnd != null) {
              final intStart = currentOut.isAfter(bStart) ? currentOut : bStart;
              final intEnd = nextIn.isBefore(bEnd) ? nextIn : bEnd;
              int excused = 0;
              if (intEnd.isAfter(intStart)) {
                excused = intEnd.difference(intStart).inMinutes;
              }
              if (totalExcusedRest + excused > allowedBreakDuration) {
                excused = allowedBreakDuration - totalExcusedRest;
                if (excused < 0) excused = 0;
              }
              totalExcusedRest += excused;
              restMinutes += excused;
            }
          }
        }
      }

      // 3. Duty Time & Extra Time
      if (sortedRecords.isNotEmpty) {
        for (var rec in sortedRecords) {
          final rawStart = rec.checkIn;
          final rawEnd = rec.checkOut ?? (isToday ? DateTime.now() : rawStart);

          final sStart = DateTime(
            rawStart.year,
            rawStart.month,
            rawStart.day,
            rawStart.hour,
            rawStart.minute,
          );
          final sEnd = DateTime(
            rawEnd.year,
            rawEnd.month,
            rawEnd.day,
            rawEnd.hour,
            rawEnd.minute,
          );

          final intStart = sStart.isAfter(shiftStart) ? sStart : shiftStart;
          final intEnd = sEnd.isBefore(shiftEnd) ? sEnd : shiftEnd;
          if (intEnd.isAfter(intStart)) {
            dutyMinutes += intEnd.difference(intStart).inMinutes;
          }

          if (!isWorkingDay) {
            extraTimeMinutes += sEnd.difference(sStart).inMinutes;
            if (group?.nightOvertimeAllowed == true) {
              nightExtraMinutes += group!.calculateNightMinutes(sStart, sEnd);
            }
          } else {
            if (sStart.isBefore(shiftStart)) {
              final endBefore = sEnd.isBefore(shiftStart) ? sEnd : shiftStart;
              extraTimeMinutes += endBefore.difference(sStart).inMinutes;
              if (group?.nightOvertimeAllowed == true) {
                nightExtraMinutes += group!.calculateNightMinutes(
                  sStart,
                  endBefore,
                );
              }
            }
            if (sEnd.isAfter(shiftEnd)) {
              final startAfter = sStart.isAfter(shiftEnd) ? sStart : shiftEnd;
              extraTimeMinutes += sEnd.difference(startAfter).inMinutes;
              if (group?.nightOvertimeAllowed == true) {
                nightExtraMinutes += group!.calculateNightMinutes(
                  startAfter,
                  sEnd,
                );
              }
            }
          }
        }

        final isSpecial = shift.isSpecialShiftForDate(date);
        final dayShiftDurMins = shift.getShiftDurationMinutesForDate(date);

        if (isSpecial) {
          dutyMinutes = totalActualMinutes > dayShiftDurMins
              ? dayShiftDurMins
              : totalActualMinutes;
          extraTimeMinutes = totalActualMinutes > dayShiftDurMins
              ? (totalActualMinutes - dayShiftDurMins)
              : 0;
          if (group?.nightOvertimeAllowed == true &&
              extraTimeMinutes > 0 &&
              sortedRecords.isNotEmpty) {
            final lastRec = sortedRecords.last;
            final rawEnd =
                lastRec.checkOut ??
                (isToday ? DateTime.now() : lastRec.checkIn);
            final extraStart = rawEnd.subtract(
              Duration(minutes: extraTimeMinutes),
            );
            nightExtraMinutes = group!.calculateNightMinutes(
              extraStart,
              rawEnd,
            );
          }
          delayMinutes = 0;
          earlyExitMinutes = 0;
        } else if (isWorkingDay && !hasFullDayLeave && holiday == null) {
          final shiftRecords = sortedRecords
              .where((r) => r.checkIn.isBefore(shiftEnd))
              .toList();

          if (shiftRecords.isNotEmpty) {
            // Delay (First session arrival of shift)
            final firstRec = shiftRecords.first;
            final isMissedCheckIn = firstRec.checkIn == firstRec.checkOut;
            if (!isMissedCheckIn) {
              final diff = firstRec.checkIn.difference(shiftStart).inMinutes;
              if (diff > shift.forgivenessOfDelay) {
                delayMinutes = diff;
              }
            }

            // Early Exit (Last session departure of shift)
            final lastRec = shiftRecords.last;
            if (lastRec.checkOut != null) {
              final diff = shiftEnd.difference(lastRec.checkOut!).inMinutes;
              if (diff > shift.earlyExit) {
                earlyExitMinutes = diff;
              }
            }

            // Excuse delay / early exit with approved hourly leave
            if (approvedHourlyLeaveMinutes > 0) {
              int remainingHourly = approvedHourlyLeaveMinutes;
              if (delayMinutes > 0) {
                final excused = math.min(delayMinutes, remainingHourly);
                delayMinutes -= excused;
                remainingHourly -= excused;
              }
              if (earlyExitMinutes > 0 && remainingHourly > 0) {
                final excused = math.min(earlyExitMinutes, remainingHourly);
                earlyExitMinutes -= excused;
                remainingHourly -= excused;
              }
            }
          }
        }

        // Overtime
        if (extraTimeMinutes > 0 && hasApprovedOt) {
          final effectiveOtExtra = approvedOtMinutes > 0
              ? math.min(extraTimeMinutes, approvedOtMinutes)
              : extraTimeMinutes;

          if (effectiveOtExtra > 0) {
            final nightPortion = extraTimeMinutes > 0
                ? (nightExtraMinutes * (effectiveOtExtra / extraTimeMinutes))
                      .round()
                : 0;

            if (group != null) {
              overtimeMinutes = group.calculateOvertimeMinutes(
                dayExtraMinutes: effectiveOtExtra,
                nightExtraMinutes: nightPortion,
                isWeekend: !isWorkingDay,
                isHoliday: holiday != null,
              );
            } else {
              final baseOt = effectiveOtExtra.clamp(0, 480);
              if (!isWorkingDay) {
                overtimeMinutes = (baseOt * 1.5).toInt();
              } else {
                overtimeMinutes = baseOt;
              }
            }

            if (overtimeMinutes > 0) {
              extraTimeMinutes = math.max(
                0,
                extraTimeMinutes - effectiveOtExtra,
              );
            }
          }
        }
      }
    }

    // Status resolution
    String status = 'Present';
    Color statusColor = const Color(0xFF10B981);
    IconData statusIcon = Icons.check_circle_rounded;

    if (hasFullDayLeave) {
      status = leaveType.isNotEmpty ? leaveType : 'Leave';
      statusColor = const Color(0xFF6366F1);
      statusIcon = Icons.beach_access_rounded;
      if (clockTimeStr == '-') clockTimeStr = status;
    } else if (holiday != null) {
      status = 'Holiday';
      statusColor = const Color(0xFF00BD96);
      statusIcon = Icons.celebration_rounded;
      if (clockTimeStr == '-') clockTimeStr = holiday.name;
    } else if (hasUnexcusedMissedPunch) {
      status = 'Missing Punch';
      statusColor = const Color(0xFFEF4444);
      statusIcon = Icons.warning_amber_rounded;
    } else if (sortedRecords.isNotEmpty) {
      if (hasActiveSession) {
        status = 'Active';
        statusColor = const Color(0xFF00E5CE);
        statusIcon = Icons.timer_rounded;
      } else if (delayMinutes > 0) {
        status = 'Late';
        statusColor = const Color(0xFFFF5C5C);
        statusIcon = Icons.alarm_rounded;
      } else {
        status = 'Present';
        statusColor = const Color(0xFF10B981);
        statusIcon = Icons.check_circle_rounded;
      }
    } else {
      if (!isWorkingDay) {
        status = 'Day Off';
        statusColor = const Color(0xFF64748B);
        statusIcon = Icons.hotel_rounded;
        clockTimeStr = 'Off Duty';
      } else if (date.isAfter(DateTime.now())) {
        status = 'Upcoming';
        statusColor = const Color(0xFF94A3B8);
        statusIcon = Icons.calendar_today_rounded;
        clockTimeStr = 'Scheduled';
      } else {
        status = 'Absent';
        statusColor = const Color(0xFFEF4444);
        statusIcon = Icons.cancel_rounded;
        clockTimeStr = approvedHourlyLeaveMinutes > 0
            ? 'Hourly Leave'
            : 'No Punch';
      }
    }

    return {
      'employee': emp,
      'group': group,
      'groupName': group?.name ?? 'No Group',
      'shift': shift,
      'shiftName':
          '${shift.name} (${shift.getStartTimeForDate(date)} - ${shift.getEndTimeForDate(date)})',
      'structure': structure,
      'structureName': structure?.name ?? 'Head Office',
      'clockTime': clockTimeStr,
      'attendance': totalActualMinutes,
      'duty': dutyMinutes,
      'rest': restMinutes,
      'delay': delayMinutes,
      'earlyExit': earlyExitMinutes,
      'extraTime': extraTimeMinutes,
      'overtime': overtimeMinutes,
      'status': status,
      'statusColor': statusColor,
      'statusIcon': statusIcon,
      'hasRecord': sortedRecords.isNotEmpty,
      'hasUnexcusedMissedPunch': hasUnexcusedMissedPunch,
      'isToday': isToday,
      'isWorkingDay': isWorkingDay,
      'records': sortedRecords,
      'requests': dayRequests,
    };
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);

    final allEmployees = provider.employees;
    final structures = provider.structures;
    final shifts = provider.shifts;
    final groups = provider.groups;

    // Apply structural, shift, and group filters
    final query = _searchController.text.trim().toLowerCase();

    final filteredEmployees = allEmployees.where((emp) {
      // 1. Structure filter
      if (!_matchesStructure(
        emp.structureId,
        _selectedStructureId,
        structures,
      )) {
        return false;
      }

      // 2. Group filter
      final activeGroupId = provider.getGroupIdForDate(emp, _selectedDate);
      if (_selectedGroupId != null && _selectedGroupId != 'all') {
        if (activeGroupId != _selectedGroupId) return false;
      }

      // 3. Shift filter
      final activeShift = provider.getShiftForDate(emp, _selectedDate);
      if (_selectedShiftId != null && _selectedShiftId != 'all') {
        if (activeShift.id != _selectedShiftId) return false;
      }

      // 4. Search query
      if (query.isNotEmpty) {
        final matchesName = emp.name.toLowerCase().contains(query);
        final matchesPos = emp.position.toLowerCase().contains(query);
        final matchesId = emp.id.toLowerCase().contains(query);
        final matchesEmail = emp.email.toLowerCase().contains(query);
        if (!matchesName && !matchesPos && !matchesId && !matchesEmail) {
          return false;
        }
      }

      return true;
    }).toList();

    // Pre-filter records to +-2 days around _selectedDate ONCE per build
    final winStart = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
    ).subtract(const Duration(days: 2));
    final winEnd = DateTime(
      _selectedDate.year,
      _selectedDate.month,
      _selectedDate.day,
      23,
      59,
      59,
    ).add(const Duration(days: 2));
    final windowRecords = provider.allCompanyRecords
        .where(
          (r) => !r.checkIn.isBefore(winStart) && !r.checkIn.isAfter(winEnd),
        )
        .toList();
    final allCombinedRequests = [
      ...provider.allCompanyRequests,
      ...provider.requests,
    ];

    // Compile daily attendance data for each matching employee
    final compiledRows = filteredEmployees
        .map(
          (emp) => _compileEmployeeDayData(
            emp: emp,
            date: _selectedDate,
            provider: provider,
            windowRecords: windowRecords,
            allCombinedRequests: allCombinedRequests,
          ),
        )
        .toList();

    // KPI Metrics calculation
    final totalWorkforce = compiledRows.length;
    final presentCount = compiledRows.where((r) {
      final s = (r['status'] as String).toLowerCase();
      return s == 'present' || s == 'active';
    }).length;
    final lateCount = compiledRows.where((r) {
      final s = (r['status'] as String).toLowerCase();
      return s == 'late';
    }).length;
    final absentCount = compiledRows.where((r) {
      final s = (r['status'] as String).toLowerCase();
      return s == 'absent';
    }).length;
    final leaveCount = compiledRows.where((r) {
      final s = (r['status'] as String).toLowerCase();
      return s.contains('leave') || s == 'holiday';
    }).length;
    final offCount = compiledRows.where((r) {
      final s = (r['status'] as String).toLowerCase();
      return s == 'day off' || !(r['isWorkingDay'] as bool? ?? true);
    }).length;
    final totalLateMinutes = compiledRows.fold<int>(
      0,
      (sum, r) => sum + (r['delay'] as int),
    );

    // Apply quick status filter
    final filteredRows = compiledRows.where((row) {
      if (_statusFilter == 'all') return true;
      final s = (row['status'] as String).toLowerCase();
      final isWorking = (row['isWorkingDay'] as bool? ?? true);
      if (_statusFilter == 'off' || _statusFilter == 'day_off') {
        return s == 'day off' || !isWorking;
      }
      if (_statusFilter == 'on_duty' || _statusFilter == 'working') {
        return isWorking;
      }
      if (_statusFilter == 'present') return s == 'present' || s == 'active';
      if (_statusFilter == 'late') return s == 'late';
      if (_statusFilter == 'absent') return s == 'absent';
      if (_statusFilter == 'leave')
        return s.contains('leave') || s == 'holiday';
      return true;
    }).toList();

    final displayedRows = _sortDailyRows(filteredRows);

    return _buildDailyReportContent(
      context: context,
      provider: provider,
      isDark: isDark,
      textColor: textColor,
      structures: structures,
      shifts: shifts,
      groups: groups,
      displayedRows: displayedRows,
      totalWorkforce: totalWorkforce,
      presentCount: presentCount,
      lateCount: lateCount,
      absentCount: absentCount,
      leaveCount: leaveCount,
      offCount: offCount,
      totalLateMinutes: totalLateMinutes,
      isFullScreen: false,
      onToggleFullScreen: _openFullScreenTable,
      applyState: (fn) {
        if (mounted) setState(fn);
      },
    );
  }

  List<Map<String, dynamic>> _sortDailyRows(List<Map<String, dynamic>> input) {
    final sorted = List<Map<String, dynamic>>.from(input);
    sorted.sort((a, b) {
      final empA = a['employee'] as CompanyEmployee;
      final empB = b['employee'] as CompanyEmployee;
      int cmp;
      switch (_sortKey) {
        case 'clockTime':
          final recsA = a['records'] as List<AttendanceRecord>;
          final recsB = b['records'] as List<AttendanceRecord>;
          final tA = recsA.isNotEmpty
              ? recsA.first.checkIn.millisecondsSinceEpoch
              : 0;
          final tB = recsB.isNotEmpty
              ? recsB.first.checkIn.millisecondsSinceEpoch
              : 0;
          cmp = tA.compareTo(tB);
          break;
        case 'status':
          cmp = (a['status'] as String).toLowerCase().compareTo(
            (b['status'] as String).toLowerCase(),
          );
          break;
        case 'attendance':
          cmp = (a['attendance'] as int).compareTo(b['attendance'] as int);
          break;
        case 'rest':
          cmp = (a['rest'] as int).compareTo(b['rest'] as int);
          break;
        case 'duty':
          cmp = (a['duty'] as int).compareTo(b['duty'] as int);
          break;
        case 'delay':
          cmp = (a['delay'] as int).compareTo(b['delay'] as int);
          break;
        case 'earlyExit':
          cmp = (a['earlyExit'] as int).compareTo(b['earlyExit'] as int);
          break;
        case 'overtime':
          cmp = (a['overtime'] as int).compareTo(b['overtime'] as int);
          break;
        case 'structure':
          cmp = (a['structureName'] as String).toLowerCase().compareTo(
            (b['structureName'] as String).toLowerCase(),
          );
          break;
        case 'shift':
          cmp = (a['shiftName'] as String).toLowerCase().compareTo(
            (b['shiftName'] as String).toLowerCase(),
          );
          break;
        case 'group':
          cmp = (a['groupName'] as String).toLowerCase().compareTo(
            (b['groupName'] as String).toLowerCase(),
          );
          break;
        case 'name':
        default:
          cmp = empA.name.toLowerCase().compareTo(empB.name.toLowerCase());
          break;
      }
      if (cmp == 0) {
        cmp = empA.name.toLowerCase().compareTo(empB.name.toLowerCase());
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
        _sortAscending =
            key == 'name' ||
            key == 'structure' ||
            key == 'shift' ||
            key == 'group' ||
            key == 'status';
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
              final textColor = isDark ? Colors.white : const Color(0xFF1E293B);

              final allEmployees = provider.employees;
              final structures = provider.structures;
              final shifts = provider.shifts;
              final groups = provider.groups;
              final query = _searchController.text.trim().toLowerCase();

              final filteredEmployees = allEmployees.where((emp) {
                if (!_matchesStructure(
                  emp.structureId,
                  _selectedStructureId,
                  structures,
                )) {
                  return false;
                }
                final activeGroupId = provider.getGroupIdForDate(
                  emp,
                  _selectedDate,
                );
                if (_selectedGroupId != null && _selectedGroupId != 'all') {
                  if (activeGroupId != _selectedGroupId) return false;
                }
                final activeShift = provider.getShiftForDate(
                  emp,
                  _selectedDate,
                );
                if (_selectedShiftId != null && _selectedShiftId != 'all') {
                  if (activeShift.id != _selectedShiftId) return false;
                }
                if (query.isNotEmpty) {
                  final matchesName = emp.name.toLowerCase().contains(query);
                  final matchesPos = emp.position.toLowerCase().contains(query);
                  final matchesId = emp.id.toLowerCase().contains(query);
                  final matchesEmail = emp.email.toLowerCase().contains(query);
                  if (!matchesName &&
                      !matchesPos &&
                      !matchesId &&
                      !matchesEmail) {
                    return false;
                  }
                }
                return true;
              }).toList();

              final winStart = DateTime(
                _selectedDate.year,
                _selectedDate.month,
                _selectedDate.day,
              ).subtract(const Duration(days: 2));
              final winEnd = DateTime(
                _selectedDate.year,
                _selectedDate.month,
                _selectedDate.day,
                23,
                59,
                59,
              ).add(const Duration(days: 2));
              final windowRecords = provider.allCompanyRecords
                  .where(
                    (r) =>
                        !r.checkIn.isBefore(winStart) &&
                        !r.checkIn.isAfter(winEnd),
                  )
                  .toList();
              final allCombinedRequests = [
                ...provider.allCompanyRequests,
                ...provider.requests,
              ];

              final compiledRows = filteredEmployees
                  .map(
                    (emp) => _compileEmployeeDayData(
                      emp: emp,
                      date: _selectedDate,
                      provider: provider,
                      windowRecords: windowRecords,
                      allCombinedRequests: allCombinedRequests,
                    ),
                  )
                  .toList();

              final totalWorkforce = compiledRows.length;
              final presentCount = compiledRows.where((r) {
                final s = (r['status'] as String).toLowerCase();
                return s == 'present' || s == 'active';
              }).length;
              final lateCount = compiledRows
                  .where((r) => (r['status'] as String).toLowerCase() == 'late')
                  .length;
              final absentCount = compiledRows
                  .where(
                    (r) => (r['status'] as String).toLowerCase() == 'absent',
                  )
                  .length;
              final leaveCount = compiledRows.where((r) {
                final s = (r['status'] as String).toLowerCase();
                return s.contains('leave') || s == 'holiday';
              }).length;
              final offCount = compiledRows.where((r) {
                final s = (r['status'] as String).toLowerCase();
                return s == 'day off' || !(r['isWorkingDay'] as bool? ?? true);
              }).length;
              final totalLateMinutes = compiledRows.fold<int>(
                0,
                (sum, r) => sum + (r['delay'] as int),
              );

              final filteredRows = compiledRows.where((row) {
                if (_statusFilter == 'all') return true;
                final s = (row['status'] as String).toLowerCase();
                final isWorking = (row['isWorkingDay'] as bool? ?? true);
                if (_statusFilter == 'off' || _statusFilter == 'day_off') {
                  return s == 'day off' || !isWorking;
                }
                if (_statusFilter == 'on_duty' || _statusFilter == 'working') {
                  return isWorking;
                }
                if (_statusFilter == 'present')
                  return s == 'present' || s == 'active';
                if (_statusFilter == 'late') return s == 'late';
                if (_statusFilter == 'absent') return s == 'absent';
                if (_statusFilter == 'leave')
                  return s.contains('leave') || s == 'holiday';
                return true;
              }).toList();

              final displayedRows = _sortDailyRows(filteredRows);

              return Directionality(
                textDirection: provider.currentLanguageDirection,
                child: CallbackShortcuts(
                  bindings: <ShortcutActivator, VoidCallback>{
                    const SingleActivator(LogicalKeyboardKey.escape): () =>
                        Navigator.of(routeCtx).pop(),
                  },
                  child: Focus(
                    autofocus: true,
                    child: Scaffold(
                      backgroundColor: isDark
                          ? const Color(0xFF0B1220)
                          : const Color(0xFFF1F5F9),
                      body: SafeArea(
                        child: _buildDailyReportContent(
                          context: overlayCtx,
                          provider: provider,
                          isDark: isDark,
                          textColor: textColor,
                          structures: structures,
                          shifts: shifts,
                          groups: groups,
                          displayedRows: displayedRows,
                          totalWorkforce: totalWorkforce,
                          presentCount: presentCount,
                          lateCount: lateCount,
                          absentCount: absentCount,
                          leaveCount: leaveCount,
                          offCount: offCount,
                          totalLateMinutes: totalLateMinutes,
                          isFullScreen: true,
                          onToggleFullScreen: () =>
                              Navigator.of(routeCtx).pop(),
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

  Widget _buildDailyReportContent({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required Color textColor,
    required List<OrgStructure> structures,
    required List<WorkShift> shifts,
    required List<EmployeeGroup> groups,
    required List<Map<String, dynamic>> displayedRows,
    required int totalWorkforce,
    required int presentCount,
    required int lateCount,
    required int absentCount,
    required int leaveCount,
    required int offCount,
    required int totalLateMinutes,
    required bool isFullScreen,
    required VoidCallback onToggleFullScreen,
    required void Function(VoidCallback) applyState,
  }) {
    final bool showDesktopTable =
        isWebOrDesktopLayout(context) ||
        MediaQuery.of(context).size.width >= 780;
    final outerPad = isFullScreen
        ? const EdgeInsets.fromLTRB(6, 6, 6, 6)
        : EdgeInsets.fromLTRB(8.0, 2.0, 8.0, showDesktopTable ? 8.0 : 80.0);

    int sumAttendance = 0;
    int sumRest = 0;
    int sumDuty = 0;
    int sumDelay = 0;
    int sumEarly = 0;
    int sumOvertime = 0;
    for (final r in displayedRows) {
      sumAttendance += r['attendance'] as int;
      sumRest += r['rest'] as int;
      sumDuty += r['duty'] as int;
      sumDelay += r['delay'] as int;
      sumEarly += r['earlyExit'] as int;
      sumOvertime += r['overtime'] as int;
    }

    return Padding(
      padding: outerPad,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildCompactTopToolbar(
            context: context,
            provider: provider,
            isDark: isDark,
            textColor: textColor,
            structures: structures,
            shifts: shifts,
            groups: groups,
            isFullScreen: isFullScreen,
            onToggleFullScreen: onToggleFullScreen,
            applyState: applyState,
          ),
          const SizedBox(height: 6),
          _buildCompactStatusAndPresetRibbon(
            provider: provider,
            isDark: isDark,
            totalWorkforce: totalWorkforce,
            presentCount: presentCount,
            lateCount: lateCount,
            absentCount: absentCount,
            leaveCount: leaveCount,
            offCount: offCount,
            totalLateMinutes: totalLateMinutes,
            applyState: applyState,
          ),
          const SizedBox(height: 6),
          Expanded(
            child: displayedRows.isEmpty
                ? _buildEmptyState(context, isDark, textColor)
                : showDesktopTable
                ? _DailyDataTable(
                    rows: displayedRows,
                    provider: provider,
                    isDark: isDark,
                    preset: _columnPreset,
                    sortKey: _sortKey,
                    sortAscending: _sortAscending,
                    selectedRow: _selectedRow,
                    onSort: (key) => _toggleSort(key, applyState),
                    onRowTap: (row) {
                      applyState(() {
                        _selectedRow = _selectedRow == row ? null : row;
                      });
                    },
                    onRowDoubleTap: (emp) =>
                        _openNewRequestForEmployee(context, provider, emp),
                    onPunchTap: (row) => _showEmployeeDayDialog(context, row),
                    formatMinutes: _formatMinutes,
                    localizeClockTime: (ct) => _localizeClockTime(ct, provider),
                    localizeStatus: (st) => _localizeStatus(st, provider),
                    sumAttendance: sumAttendance,
                    sumRest: sumRest,
                    sumDuty: sumDuty,
                    sumDelay: sumDelay,
                    sumEarly: sumEarly,
                    sumOvertime: sumOvertime,
                  )
                : _buildMobileReportList(
                    context,
                    displayedRows,
                    isDark,
                    textColor,
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCompactTopToolbar({
    required BuildContext context,
    required AttendanceProvider provider,
    required bool isDark,
    required Color textColor,
    required List<OrgStructure> structures,
    required List<WorkShift> shifts,
    required List<EmployeeGroup> groups,
    required bool isFullScreen,
    required VoidCallback onToggleFullScreen,
    required void Function(VoidCallback) applyState,
  }) {
    final isToday = DateUtils.isSameDay(_selectedDate, DateTime.now());
    final formattedDate = DateFormat('EEEE, d MMMM yyyy').format(_selectedDate);
    final surfaceBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : const Color(0xFFE2E8F0);

    final bool hasActiveFilter =
        (_selectedStructureId != null && _selectedStructureId != 'all') ||
        (_selectedShiftId != null && _selectedShiftId != 'all') ||
        (_selectedGroupId != null && _selectedGroupId != 'all') ||
        _statusFilter != 'all' ||
        _searchController.text.trim().isNotEmpty;

    final dateControls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        NeuIconButton(
          size: 34,
          variant: NeuButtonVariant.whitePill,
          icon: const Icon(Icons.chevron_left_rounded, size: 20),
          onPressed: () {
            final newDate = _selectedDate.subtract(const Duration(days: 1));
            applyState(() {
              _selectedDate = newDate;
              _selectedRow = null;
            });
            _loadRecordsForDate(newDate);
          },
        ),
        const SizedBox(width: 8),

        // Date Capsule Pill
        InkWell(
          borderRadius: BorderRadius.circular(50),
          onTap: () async {
            final picked = await showCompactDatePicker(
              context: context,
              initialDate: _selectedDate,
              firstDate: DateTime(2020),
              lastDate: DateTime(2035),
            );
            if (picked != null) {
              applyState(() {
                _selectedDate = picked;
                _selectedRow = null;
              });
              _loadRecordsForDate(picked);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
            decoration: BoxDecoration(
              gradient: isDark
                  ? const LinearGradient(
                      colors: [Color(0xFF1E283C), Color(0xFF161F2E)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : const LinearGradient(
                      colors: [Colors.white, Color(0xFFF8FAFC)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
              borderRadius: BorderRadius.circular(50),
              border: Border.all(
                color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: isDark
                      ? Colors.black26
                      : const Color(0xFF0D2275).withValues(alpha: 0.06),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.calendar_month_rounded,
                  size: 16,
                  color: isDark ? const Color(0xFF00F0D8) : const Color(0xFF0A2342),
                ),
                const SizedBox(width: 7),
                Text(
                  formattedDate,
                  style: TextStyle(
                    color: textColor,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(width: 5),
                Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 17,
                  color: textColor.withValues(alpha: 0.6),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 8),

        NeuIconButton(
          size: 34,
          variant: NeuButtonVariant.whitePill,
          icon: const Icon(Icons.chevron_right_rounded, size: 20),
          onPressed: () {
            final newDate = _selectedDate.add(const Duration(days: 1));
            applyState(() {
              _selectedDate = newDate;
              _selectedRow = null;
            });
            _loadRecordsForDate(newDate);
          },
        ),

        if (!isToday) ...[
          const SizedBox(width: 8),
          NeuButton(
            label: provider.translate('today'),
            variant: NeuButtonVariant.primary,
            height: 32,
            fontSize: 11,
            padding: const EdgeInsets.symmetric(horizontal: 11),
            onPressed: () {
              final now = DateTime.now();
              applyState(() {
                _selectedDate = now;
                _selectedRow = null;
              });
              _loadRecordsForDate(now);
            },
          ),
        ],
      ],
    );

    Widget buildSmallDropdown({
      required String value,
      required IconData icon,
      required List<DropdownMenuItem<String>> items,
      required ValueChanged<String?> onChanged,
    }) {
      final isFiltered = value != 'all';
      return Container(
        height: 34,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: isFiltered
              ? const Color(0xFF00E5CE).withValues(alpha: isDark ? 0.14 : 0.08)
              : (isDark
                    ? Colors.white.withValues(alpha: 0.05)
                    : const Color(0xFFF8FAFC)),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isFiltered ? const Color(0xFF00E5CE) : borderColor,
          ),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: items.any((i) => i.value == value) ? value : 'all',
            isDense: true,
            icon: Icon(
              icon,
              size: 15,
              color: isFiltered ? const Color(0xFF10B981) : null,
            ),
            dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(12),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
            items: items,
            onChanged: onChanged,
          ),
        ),
      );
    }

    final searchBox = SizedBox(
      height: 34,
      width: 185,
      child: TextField(
        controller: _searchController,
        onChanged: (_) => applyState(() {}),
        style: TextStyle(fontSize: 12.5, color: textColor),
        decoration: InputDecoration(
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 7,
          ),
          hintText: provider.translate('search_user_hint'),
          hintStyle: TextStyle(
            fontSize: 12,
            color: isDark ? Colors.white38 : Colors.grey,
          ),
          prefixIcon: const Icon(Icons.search_rounded, size: 16),
          prefixIconConstraints: const BoxConstraints(
            minWidth: 32,
            minHeight: 32,
          ),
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
          fillColor: isDark
              ? Colors.white.withValues(alpha: 0.05)
              : const Color(0xFFF8FAFC),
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

    final actionButtons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF10B981),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            minimumSize: const Size(0, 34),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            elevation: 0,
          ),
          icon: const Icon(Icons.table_chart_rounded, size: 15),
          label: Text(
            provider.translate('excel_export_btn'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          onPressed: () => _exportReport(context, provider, isPdf: false),
        ),
        const SizedBox(width: 6),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEF4444),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            minimumSize: const Size(0, 34),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
            elevation: 0,
          ),
          icon: const Icon(Icons.picture_as_pdf_rounded, size: 15),
          label: Text(
            provider.translate('pdf_export_btn'),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          onPressed: () => _exportReport(context, provider, isPdf: true),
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
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            minimumSize: const Size(0, 34),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          icon: Icon(
            isFullScreen
                ? Icons.fullscreen_exit_rounded
                : Icons.fullscreen_rounded,
            size: 17,
          ),
          label: Text(
            provider.translate(
              isFullScreen ? 'exit_fullscreen' : 'fullscreen_table',
            ),
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12),
          ),
          onPressed: onToggleFullScreen,
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: surfaceBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          dateControls,
          Wrap(
            spacing: 7,
            runSpacing: 7,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              buildSmallDropdown(
                value: _selectedStructureId ?? 'all',
                icon: Icons.apartment_rounded,
                items: [
                  DropdownMenuItem(
                    value: 'all',
                    child: Text(provider.translate('all_branches_structures')),
                  ),
                  ...structures.map(
                    (s) => DropdownMenuItem(value: s.id, child: Text(s.name)),
                  ),
                ],
                onChanged: (val) => applyState(
                  () => _selectedStructureId = (val == 'all') ? null : val,
                ),
              ),
              buildSmallDropdown(
                value: _selectedShiftId ?? 'all',
                icon: Icons.schedule_rounded,
                items: [
                  DropdownMenuItem(
                    value: 'all',
                    child: Text(provider.translate('all_shifts')),
                  ),
                  ...shifts.map(
                    (s) => DropdownMenuItem(
                      value: s.id,
                      child: Text('${s.name} (${s.startTime}-${s.endTime})'),
                    ),
                  ),
                ],
                onChanged: (val) => applyState(
                  () => _selectedShiftId = (val == 'all') ? null : val,
                ),
              ),
              buildSmallDropdown(
                value: _selectedGroupId ?? 'all',
                icon: Icons.group_outlined,
                items: [
                  DropdownMenuItem(
                    value: 'all',
                    child: Text(provider.translate('all_groups')),
                  ),
                  ...groups.map(
                    (g) => DropdownMenuItem(value: g.id, child: Text(g.name)),
                  ),
                ],
                onChanged: (val) => applyState(
                  () => _selectedGroupId = (val == 'all') ? null : val,
                ),
              ),
              searchBox,
              if (hasActiveFilter)
                InkWell(
                  borderRadius: BorderRadius.circular(7),
                  onTap: () => applyState(() {
                    _selectedStructureId = null;
                    _selectedShiftId = null;
                    _selectedGroupId = null;
                    _statusFilter = 'all';
                    _searchController.clear();
                  }),
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 9),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.clear_all_rounded,
                          size: 15,
                          color: Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          provider.translate('clear_filters_btn'),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFEF4444),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              actionButtons,
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactStatusAndPresetRibbon({
    required AttendanceProvider provider,
    required bool isDark,
    required int totalWorkforce,
    required int presentCount,
    required int lateCount,
    required int absentCount,
    required int leaveCount,
    required int offCount,
    required int totalLateMinutes,
    required void Function(VoidCallback) applyState,
  }) {
    final surfaceBg = isDark ? const Color(0xFF141E30) : Colors.white;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : const Color(0xFFE2E8F0);

    Widget presetChip({
      required _DailyColumnPreset preset,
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
              color: isSelected
                  ? accent.withValues(alpha: 0.7)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 14,
                color: isSelected
                    ? accent
                    : (isDark ? Colors.white60 : const Color(0xFF64748B)),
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

    Widget statusPill({
      required String key,
      required String label,
      required String value,
      required Color color,
      required IconData icon,
    }) {
      final isActive = _statusFilter == key;
      return InkWell(
        onTap: () => applyState(() {
          _statusFilter = (isActive && key != 'all') ? 'all' : key;
        }),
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                presetChip(
                  preset: _DailyColumnPreset.all,
                  label: provider.translate('view_all_columns'),
                  icon: Icons.view_column_rounded,
                  accent: const Color(0xFF3B82F6),
                ),
                const SizedBox(width: 4),
                presetChip(
                  preset: _DailyColumnPreset.timesAndHours,
                  label: provider.translate('view_times_hours'),
                  icon: Icons.access_time_rounded,
                  accent: const Color(0xFF10B981),
                ),
                const SizedBox(width: 4),
                presetChip(
                  preset: _DailyColumnPreset.delaysAndOt,
                  label: provider.translate('view_delays_ot'),
                  icon: Icons.speed_rounded,
                  accent: const Color(0xFFF59E0B),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Container(width: 1, height: 22, color: borderColor),
          const SizedBox(width: 10),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  statusPill(
                    key: 'all',
                    label: provider.translate('workforce_kpi'),
                    value: '$totalWorkforce',
                    color: const Color(0xFF0284C7),
                    icon: Icons.people_outline_rounded,
                  ),
                  const SizedBox(width: 7),
                  statusPill(
                    key: 'present',
                    label: provider.translate('present'),
                    value: '$presentCount',
                    color: const Color(0xFF10B981),
                    icon: Icons.check_circle_outline_rounded,
                  ),
                  const SizedBox(width: 7),
                  statusPill(
                    key: 'late',
                    label: provider.translate('late_kpi'),
                    value: totalLateMinutes > 0
                        ? '$lateCount (${totalLateMinutes}m)'
                        : '$lateCount',
                    color: const Color(0xFFF59E0B),
                    icon: Icons.alarm_rounded,
                  ),
                  const SizedBox(width: 7),
                  statusPill(
                    key: 'absent',
                    label: provider.translate('absent'),
                    value: '$absentCount',
                    color: const Color(0xFFEF4444),
                    icon: Icons.cancel_outlined,
                  ),
                  const SizedBox(width: 7),
                  statusPill(
                    key: 'leave',
                    label: provider.translate('leave_holiday_kpi'),
                    value: '$leaveCount',
                    color: const Color(0xFF818CF8),
                    icon: Icons.beach_access_rounded,
                  ),
                  const SizedBox(width: 7),
                  statusPill(
                    key: 'off',
                    label: provider.translate('day_off_kpi'),
                    value: '$offCount',
                    color: const Color(0xFF64748B),
                    icon: Icons.hotel_rounded,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Mobile / Compact card list matching History screen cards
  Widget _buildMobileReportList(
    BuildContext context,
    List<Map<String, dynamic>> rows,
    bool isDark,
    Color textColor,
  ) {
    final provider = Provider.of<AttendanceProvider>(context, listen: false);
    return ListView.separated(
      physics: const BouncingScrollPhysics(),
      itemCount: rows.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final row = rows[index];
        final emp = row['employee'] as CompanyEmployee;
        final statusColor = row['statusColor'] as Color;
        final statusIcon = row['statusIcon'] as IconData;
        final statusText = row['status'] as String;

        return GlassContainer(
          padding: const EdgeInsets.all(16),
          child: InkWell(
            onTap: () => _showEmployeeDayDialog(context, row),
            borderRadius: BorderRadius.circular(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row: Avatar, Name, Status Badge
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: const Color(
                        0xFF00E5CE,
                      ).withValues(alpha: 0.15),
                      child: Text(
                        emp.name.isNotEmpty ? emp.name[0].toUpperCase() : 'U',
                        style: const TextStyle(
                          color: Color(0xFF00BD96),
                          fontWeight: FontWeight.bold,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            emp.name,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: textColor,
                            ),
                          ),
                          Text(
                            emp.position,
                            style: TextStyle(
                              fontSize: 12,
                              color: textColor.withValues(alpha: 0.6),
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
                        color: statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(50),
                        border: Border.all(
                          color: statusColor.withValues(alpha: 0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 12, color: statusColor),
                          const SizedBox(width: 4),
                          Text(
                            _localizeStatus(statusText, provider),
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Department & Shift Pills
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _buildMiniBadge(
                      Icons.apartment_rounded,
                      row['structureName'] as String,
                      isDark,
                    ),
                    _buildMiniBadge(
                      Icons.schedule_rounded,
                      row['shiftName'] as String,
                      isDark,
                    ),
                    _buildMiniBadge(
                      Icons.group_outlined,
                      row['groupName'] as String,
                      isDark,
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Clock Times Bar
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white10 : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        size: 16,
                        color: Color(0xFF5B9BFF),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _localizeClockTime(
                            row['clockTime'] as String,
                            provider,
                          ),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF5B9BFF),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // Metric Grid: Attendance, Duty, Delay, Overtime
                Row(
                  children: [
                    _buildMetricCol(
                      provider.translate('attendance_col'),
                      _formatMinutes(row['attendance'] as int),
                      textColor,
                    ),
                    _buildMetricCol(
                      provider.translate('duty_col'),
                      _formatMinutes(row['duty'] as int),
                      textColor,
                    ),
                    _buildMetricCol(
                      provider.translate('delay_col'),
                      (row['delay'] as int) > 0 ? '${row['delay']}m' : '-',
                      (row['delay'] as int) > 0
                          ? const Color(0xFFFF5C5C)
                          : textColor,
                    ),
                    _buildMetricCol(
                      provider.translate('overtime_col'),
                      (row['overtime'] as int) > 0
                          ? _formatMinutes(row['overtime'] as int)
                          : '-',
                      (row['overtime'] as int) > 0
                          ? const Color(0xFF00FF87)
                          : textColor,
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMiniBadge(IconData icon, String label, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isDark
            ? Colors.white.withValues(alpha: 0.06)
            : Colors.black.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(50),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: isDark ? Colors.white60 : Colors.black54),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
              color: isDark ? Colors.white70 : Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMetricCol(String label, String value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark, Color textColor) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: textColor.withValues(alpha: 0.05),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.person_search_rounded,
                size: 48,
                color: textColor.withValues(alpha: 0.35),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No Employee Attendance Records',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Try changing your date or adjusting the shift, group, or structure filters.',
              style: TextStyle(
                fontSize: 13,
                color: textColor.withValues(alpha: 0.5),
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  /// Opens the New Request dialog pre-filled with the employee and report date
  void _openNewRequestForEmployee(
    BuildContext context,
    AttendanceProvider provider,
    CompanyEmployee emp,
  ) {
    if (provider.isDateStringInClosedMonth(_selectedDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(provider.translate('cannot_modify_closed_month')),
          backgroundColor: const Color(0xFFF59E0B),
        ),
      );
      return;
    }

    showNewRequestDialog(
      context: context,
      provider: provider,
      initialEmployeeId: emp.id,
      initialDate: _selectedDate,
      onSubmitted: () {
        _loadRecordsForDate(_selectedDate);
      },
    );
  }

  /// Popup dialog displaying detailed punch sessions and day requests
  /// Popup dialog displaying detailed punch sessions and day requests
  void _showEmployeeDayDialog(BuildContext context, Map<String, dynamic> row) {
    final emp = row['employee'] as CompanyEmployee;
    showEmployeeDayPunchDialog(
      context: context,
      emp: emp,
      selectedDate: _selectedDate,
      fallbackStructureName: row['structureName'] as String?,
      fallbackShiftName: row['shiftName'] as String?,
      fallbackGroupName: row['groupName'] as String?,
      allowPunchEdits: true,
      onChanged: () {
        _loadRecordsForDate(_selectedDate);
      },
    );
  }

  void _exportReport(
    BuildContext context,
    AttendanceProvider provider, {
    required bool isPdf,
  }) async {
    final rows = provider.employees
        .map(
          (emp) => _compileEmployeeDayData(
            emp: emp,
            date: _selectedDate,
            provider: provider,
          ),
        )
        .toList();

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Generating ${isPdf ? "PDF" : "Excel"} Daily Report...'),
        duration: const Duration(seconds: 1),
      ),
    );

    try {
      if (isPdf) {
        await ExportService.exportDailyReportToPdf(
          records: rows,
          date: _selectedDate,
          profile: provider.companyProfile,
          languageCode: provider.currentLanguage,
        );
      } else {
        await ExportService.exportDailyReportToExcel(
          records: rows,
          date: _selectedDate,
          profile: provider.companyProfile,
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Export error: $e')));
      }
    }
  }
}

class _DailyColDef {
  final String key;
  final String label;
  final double width;
  final Color accent;
  final bool isNumeric;
  final Widget Function(Map<String, dynamic> row, double colWidth) cellBuilder;
  final Widget Function(double colWidth) totalBuilder;

  const _DailyColDef({
    required this.key,
    required this.label,
    required this.width,
    required this.accent,
    required this.isNumeric,
    required this.cellBuilder,
    required this.totalBuilder,
  });
}

class _DailyDataTable extends StatefulWidget {
  final List<Map<String, dynamic>> rows;
  final AttendanceProvider provider;
  final bool isDark;
  final _DailyColumnPreset preset;
  final String sortKey;
  final bool sortAscending;
  final Map<String, dynamic>? selectedRow;
  final ValueChanged<String> onSort;
  final ValueChanged<Map<String, dynamic>> onRowTap;
  final ValueChanged<CompanyEmployee> onRowDoubleTap;
  final ValueChanged<Map<String, dynamic>> onPunchTap;
  final String Function(int) formatMinutes;
  final String Function(String) localizeClockTime;
  final String Function(String) localizeStatus;
  final int sumAttendance;
  final int sumRest;
  final int sumDuty;
  final int sumDelay;
  final int sumEarly;
  final int sumOvertime;

  const _DailyDataTable({
    required this.rows,
    required this.provider,
    required this.isDark,
    required this.preset,
    required this.sortKey,
    required this.sortAscending,
    required this.selectedRow,
    required this.onSort,
    required this.onRowTap,
    required this.onRowDoubleTap,
    required this.onPunchTap,
    required this.formatMinutes,
    required this.localizeClockTime,
    required this.localizeStatus,
    required this.sumAttendance,
    required this.sumRest,
    required this.sumDuty,
    required this.sumDelay,
    required this.sumEarly,
    required this.sumOvertime,
  });

  @override
  State<_DailyDataTable> createState() => _DailyDataTableState();
}

class _DailyDataTableState extends State<_DailyDataTable> {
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
    _bodyHorizCtrl.addListener(
      () => _syncHoriz(_bodyHorizCtrl, _headerHorizCtrl, _footerHorizCtrl),
    );
    _headerHorizCtrl.addListener(
      () => _syncHoriz(_headerHorizCtrl, _bodyHorizCtrl, _footerHorizCtrl),
    );
    _footerHorizCtrl.addListener(
      () => _syncHoriz(_footerHorizCtrl, _bodyHorizCtrl, _headerHorizCtrl),
    );
  }

  void _syncHoriz(
    ScrollController src,
    ScrollController t1,
    ScrollController t2,
  ) {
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
    final target = (_bodyHorizCtrl.offset + delta).clamp(
      0.0,
      _bodyHorizCtrl.position.maxScrollExtent,
    );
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

  List<_DailyColDef> _buildColumnDefs() {
    final p = widget.provider;
    final isDark = widget.isDark;
    final minsUnit = p.translate('unit_mins_short');
    final mutedDashColor = isDark ? Colors.white24 : const Color(0xFFCBD5E1);
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final secondaryText = isDark ? Colors.white70 : const Color(0xFF475569);

    Widget dash() => Text(
      '—',
      style: TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: mutedDashColor,
      ),
    );

    Widget numCell(
      String text, {
      Color? color,
      FontWeight weight = FontWeight.w700,
      double size = 14,
    }) {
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
          color: color.withValues(
            alpha: strongBg ? (isDark ? 0.22 : 0.14) : (isDark ? 0.14 : 0.1),
          ),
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

    final colClockTime = _DailyColDef(
      key: 'clockTime',
      label: p.translate('clock_time'),
      width: 175,
      accent: const Color(0xFF3B82F6),
      isNumeric: true,
      cellBuilder: (row, _) {
        final raw = row['clockTime'] as String;
        final text = widget.localizeClockTime(raw);
        final hasPunch = row['hasRecord'] as bool? ?? false;
        return InkWell(
          onTap: () => widget.onPunchTap(row),
          borderRadius: BorderRadius.circular(7),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            decoration: BoxDecoration(
              color: hasPunch
                  ? const Color(
                      0xFF3B82F6,
                    ).withValues(alpha: isDark ? 0.15 : 0.08)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(7),
              border: Border.all(
                color: hasPunch
                    ? const Color(0xFF3B82F6).withValues(alpha: 0.3)
                    : Colors.transparent,
              ),
            ),
            child: Text(
              text,
              maxLines: 2,
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
              style: _tabularNumBase.copyWith(
                fontSize: hasPunch ? 13 : 12,
                fontWeight: hasPunch ? FontWeight.w700 : FontWeight.w500,
                color: hasPunch
                    ? const Color(0xFF2563EB)
                    : secondaryText.withValues(alpha: 0.65),
              ),
            ),
          ),
        );
      },
      totalBuilder: (_) => dash(),
    );

    final colStatus = _DailyColDef(
      key: 'status',
      label: p.translate('status'),
      width: 145,
      accent: const Color(0xFF14B8A6),
      isNumeric: true,
      cellBuilder: (row, _) {
        final statusColor = row['statusColor'] as Color;
        final statusIcon = row['statusIcon'] as IconData;
        final statusText = row['status'] as String;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: statusColor.withValues(alpha: isDark ? 0.18 : 0.12),
            borderRadius: BorderRadius.circular(50),
            border: Border.all(color: statusColor.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(statusIcon, size: 13, color: statusColor),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  widget.localizeStatus(statusText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      },
      totalBuilder: (_) => dash(),
    );

    final colAttendance = _DailyColDef(
      key: 'attendance',
      label: p.translate('attendance_col'),
      width: 112,
      accent: const Color(0xFF0F766E),
      isNumeric: true,
      cellBuilder: (row, _) {
        final mins = row['attendance'] as int;
        return mins > 0
            ? numCell(widget.formatMinutes(mins), size: 14.5)
            : dash();
      },
      totalBuilder: (_) => widget.sumAttendance > 0
          ? numCell(
              widget.formatMinutes(widget.sumAttendance),
              color: primaryText,
              size: 13.5,
            )
          : dash(),
    );

    final colRest = _DailyColDef(
      key: 'rest',
      label: p.translate('rest_col'),
      width: 98,
      accent: const Color(0xFF2EBD96),
      isNumeric: true,
      cellBuilder: (row, _) {
        final mins = row['rest'] as int;
        return mins > 0
            ? numCell(
                widget.formatMinutes(mins),
                color: const Color(0xFF10B981),
                weight: FontWeight.w600,
              )
            : dash();
      },
      totalBuilder: (_) => widget.sumRest > 0
          ? numCell(
              widget.formatMinutes(widget.sumRest),
              color: const Color(0xFF10B981),
              size: 13.5,
            )
          : dash(),
    );

    final colDuty = _DailyColDef(
      key: 'duty',
      label: p.translate('duty_col'),
      width: 110,
      accent: const Color(0xFF64748B),
      isNumeric: true,
      cellBuilder: (row, _) {
        final mins = row['duty'] as int;
        return mins > 0
            ? numCell(
                widget.formatMinutes(mins),
                color: secondaryText,
                weight: FontWeight.w600,
              )
            : dash();
      },
      totalBuilder: (_) => widget.sumDuty > 0
          ? numCell(
              widget.formatMinutes(widget.sumDuty),
              color: primaryText,
              size: 13.5,
            )
          : dash(),
    );

    final colDelay = _DailyColDef(
      key: 'delay',
      label: p.translate('delay_col'),
      width: 106,
      accent: const Color(0xFFEF4444),
      isNumeric: true,
      cellBuilder: (row, _) {
        final mins = row['delay'] as int;
        return mins > 0
            ? badgeNum(
                '$mins$minsUnit',
                const Color(0xFFEF4444),
                strongBg: true,
              )
            : dash();
      },
      totalBuilder: (_) => widget.sumDelay > 0
          ? numCell(
              '${widget.sumDelay}$minsUnit',
              color: const Color(0xFFEF4444),
              size: 13.5,
            )
          : dash(),
    );

    final colEarly = _DailyColDef(
      key: 'earlyExit',
      label: p.translate('early_exit_col'),
      width: 106,
      accent: const Color(0xFFF97316),
      isNumeric: true,
      cellBuilder: (row, _) {
        final mins = row['earlyExit'] as int;
        return mins > 0
            ? badgeNum('$mins$minsUnit', const Color(0xFFEA580C))
            : dash();
      },
      totalBuilder: (_) => widget.sumEarly > 0
          ? numCell(
              '${widget.sumEarly}$minsUnit',
              color: const Color(0xFFEA580C),
              size: 13.5,
            )
          : dash(),
    );

    final colOvertime = _DailyColDef(
      key: 'overtime',
      label: p.translate('overtime_col'),
      width: 114,
      accent: const Color(0xFF10B981),
      isNumeric: true,
      cellBuilder: (row, _) {
        final mins = row['overtime'] as int;
        return mins > 0
            ? badgeNum(
                '+${widget.formatMinutes(mins)}',
                const Color(0xFF10B981),
                strongBg: true,
              )
            : dash();
      },
      totalBuilder: (_) => widget.sumOvertime > 0
          ? numCell(
              '+${widget.formatMinutes(widget.sumOvertime)}',
              color: const Color(0xFF10B981),
              size: 13.5,
            )
          : dash(),
    );

    final colStructure = _DailyColDef(
      key: 'structure',
      label: p.translate('branch_structure_col'),
      width: 130,
      accent: const Color(0xFF64748B),
      isNumeric: false,
      cellBuilder: (row, _) => Text(
        row['structureName'] as String,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: secondaryText,
        ),
      ),
      totalBuilder: (_) => const SizedBox.shrink(),
    );

    final colShift = _DailyColDef(
      key: 'shift',
      label: p.translate('shift_timing_col'),
      width: 138,
      accent: const Color(0xFF64748B),
      isNumeric: false,
      cellBuilder: (row, _) => Text(
        row['shiftName'] as String,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: secondaryText,
        ),
      ),
      totalBuilder: (_) => const SizedBox.shrink(),
    );

    final colGroup = _DailyColDef(
      key: 'group',
      label: p.translate('group_col'),
      width: 122,
      accent: const Color(0xFF64748B),
      isNumeric: false,
      cellBuilder: (row, _) => Text(
        row['groupName'] as String,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: secondaryText,
        ),
      ),
      totalBuilder: (_) => const SizedBox.shrink(),
    );

    switch (widget.preset) {
      case _DailyColumnPreset.timesAndHours:
        return [colClockTime, colStatus, colAttendance, colRest, colDuty];
      case _DailyColumnPreset.delaysAndOt:
        return [colClockTime, colStatus, colDelay, colEarly, colOvertime];
      case _DailyColumnPreset.all:
        return [
          colClockTime,
          colStatus,
          colAttendance,
          colRest,
          colDuty,
          colDelay,
          colEarly,
          colOvertime,
          colStructure,
          colShift,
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
    final gridLine = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final hoverBg = isDark
        ? const Color(0xFF1D4ED8).withValues(alpha: 0.16)
        : const Color(0xFFEFF6FF);
    final selectedBg = isDark
        ? const Color(0xFF2E65FF).withValues(alpha: 0.25)
        : const Color(0xFFDBEAFE);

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
              final availableMetricWidth = math.max(
                0.0,
                constraints.maxWidth - frozenWidth,
              );
              final rawTotalMetricWidth = cols.fold<double>(
                0.0,
                (s, c) => s + c.width,
              );
              final needsHorizScroll =
                  rawTotalMetricWidth > availableMetricWidth + 1;
              final scale = needsHorizScroll
                  ? 1.0
                  : (availableMetricWidth / rawTotalMetricWidth);
              final effectiveWidths = cols.map((c) => c.width * scale).toList();
              final totalMetricWidth = effectiveWidths.fold<double>(
                0.0,
                (s, w) => s + w,
              );

              return Column(
                children: [
                  // 1. Sticky Header
                  Container(
                    height: _headerHeight,
                    decoration: BoxDecoration(
                      color: headerBg,
                      border: Border(
                        bottom: BorderSide(color: gridLine, width: 1.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        InkWell(
                          onTap: () => widget.onSort('name'),
                          child: Container(
                            width: frozenWidth,
                            height: _headerHeight,
                            padding: const EdgeInsetsDirectional.only(
                              start: 12,
                              end: 8,
                            ),
                            decoration: BoxDecoration(
                              border: BorderDirectional(
                                end: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.14),
                                  width: 1.5,
                                ),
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
                                            ? (widget.sortAscending
                                                  ? Icons.arrow_upward_rounded
                                                  : Icons
                                                        .arrow_downward_rounded)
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
                                      Directionality.of(context) ==
                                              TextDirection.rtl
                                          ? 280
                                          : -280,
                                    ),
                                    borderRadius: BorderRadius.circular(5),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.1,
                                        ),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: const Icon(
                                        Icons.chevron_left_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  InkWell(
                                    onTap: () => _scrollHorizontallyBy(
                                      Directionality.of(context) ==
                                              TextDirection.rtl
                                          ? -280
                                          : 280,
                                    ),
                                    borderRadius: BorderRadius.circular(5),
                                    child: Container(
                                      padding: const EdgeInsets.all(3),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.1,
                                        ),
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: const Icon(
                                        Icons.chevron_right_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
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
                                    _buildMetricHeaderCell(
                                      cols[ci],
                                      effectiveWidths[ci],
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 2. Scrollable Body (pixel-locked vertical scroll)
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
                            SizedBox(
                              width: frozenWidth,
                              child: Column(
                                children: [
                                  for (int ri = 0; ri < rows.length; ri++)
                                    _buildFrozenEmployeeCell(
                                      row: rows[ri],
                                      index: ri,
                                      width: frozenWidth,
                                      bg: widget.selectedRow == rows[ri]
                                          ? selectedBg
                                          : (_hoveredRow == ri
                                                ? hoverBg
                                                : (ri.isEven
                                                      ? frozenBg
                                                      : (isDark
                                                            ? const Color(
                                                                0xFF1A2840,
                                                              )
                                                            : const Color(
                                                                0xFFF4F7FB,
                                                              )))),
                                      gridLine: gridLine,
                                    ),
                                ],
                              ),
                            ),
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
                                            bg: widget.selectedRow == rows[ri]
                                                ? selectedBg
                                                : (_hoveredRow == ri
                                                      ? hoverBg
                                                      : (ri.isEven
                                                            ? cardBg
                                                            : (isDark
                                                                  ? Colors.white
                                                                        .withValues(
                                                                          alpha:
                                                                              0.025,
                                                                        )
                                                                  : const Color(
                                                                      0xFFF8FAFC,
                                                                    )))),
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

                  // 3. Pinned Totals Summary Footer
                  Container(
                    height: _footerHeight,
                    decoration: BoxDecoration(
                      color: footerBg,
                      border: Border(
                        top: BorderSide(color: gridLine, width: 1.5),
                      ),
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
                              const Icon(
                                Icons.functions_rounded,
                                size: 17,
                                color: Color(0xFF10B981),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${p.translate('totals_summary_row')} (${rows.length})',
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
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
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                      ),
                                      decoration: BoxDecoration(
                                        border: BorderDirectional(
                                          end: BorderSide(color: gridLine),
                                        ),
                                      ),
                                      alignment: Alignment.center,
                                      child: cols[ci].totalBuilder(
                                        effectiveWidths[ci],
                                      ),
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

  Widget _buildMetricHeaderCell(_DailyColDef col, double width) {
    final isSorted = widget.sortKey == col.key;
    return InkWell(
      onTap: () => widget.onSort(col.key),
      child: Container(
        width: width,
        height: _headerHeight,
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: col.accent, width: 3)),
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            border: BorderDirectional(
              end: BorderSide(color: Colors.white.withValues(alpha: 0.1)),
            ),
          ),
          alignment: col.isNumeric
              ? Alignment.center
              : AlignmentDirectional.centerStart,
          child: Row(
            mainAxisAlignment: col.isNumeric
                ? MainAxisAlignment.center
                : MainAxisAlignment.start,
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
                    ? (widget.sortAscending
                          ? Icons.arrow_upward_rounded
                          : Icons.arrow_downward_rounded)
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
    required Map<String, dynamic> row,
    required int index,
    required double width,
    required Color bg,
    required Color gridLine,
  }) {
    final isDark = widget.isDark;
    final emp = row['employee'] as CompanyEmployee;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredRow = index),
      onExit: (_) {
        if (_hoveredRow == index) setState(() => _hoveredRow = null);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onRowTap(row),
        onDoubleTap: () => widget.onRowDoubleTap(emp),
        child: Container(
          width: width,
          height: _rowHeight,
          decoration: BoxDecoration(
            color: bg,
            border: Border(bottom: BorderSide(color: gridLine)),
          ),
          child: Container(
            padding: const EdgeInsetsDirectional.only(start: 10, end: 6),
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
                  backgroundColor: const Color(
                    0xFF10B981,
                  ).withValues(alpha: 0.16),
                  child: Text(
                    emp.name.isNotEmpty ? emp.name[0].toUpperCase() : '?',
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
                        emp.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                          color: isDark
                              ? Colors.white
                              : const Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        '${emp.id} • ${emp.position}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark
                              ? Colors.white54
                              : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 28,
                    minHeight: 28,
                  ),
                  iconSize: 17,
                  tooltip: widget.provider.translate('clock_time'),
                  onPressed: () => widget.onPunchTap(row),
                  icon: Icon(
                    Icons.fingerprint_rounded,
                    color: _hoveredRow == index
                        ? const Color(0xFF3B82F6)
                        : (isDark ? Colors.white38 : const Color(0xFF94A3B8)),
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
    required Map<String, dynamic> row,
    required int index,
    required List<_DailyColDef> cols,
    required List<double> widths,
    required Color bg,
    required Color gridLine,
  }) {
    final emp = row['employee'] as CompanyEmployee;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hoveredRow = index),
      onExit: (_) {
        if (_hoveredRow == index) setState(() => _hoveredRow = null);
      },
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => widget.onRowTap(row),
        onDoubleTap: () => widget.onRowDoubleTap(emp),
        child: Container(
          height: _rowHeight,
          decoration: BoxDecoration(
            color: bg,
            border: Border(bottom: BorderSide(color: gridLine)),
          ),
          child: Row(
            children: [
              for (int ci = 0; ci < cols.length; ci++)
                Container(
                  width: widths[ci],
                  height: _rowHeight,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    border: BorderDirectional(end: BorderSide(color: gridLine)),
                  ),
                  alignment: cols[ci].isNumeric
                      ? Alignment.center
                      : AlignmentDirectional.centerStart,
                  child: cols[ci].cellBuilder(row, widths[ci]),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
