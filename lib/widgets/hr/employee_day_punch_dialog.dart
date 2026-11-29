import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../../models/attendance_record.dart';
import '../../models/hr_models.dart';
import '../../providers/attendance_provider.dart';
import '../neu_button.dart';
import '../new_request_dialog.dart';

/// Shared popup dialog displaying detailed punch sessions (with Delete, Split,
/// Convert, Attach to Previous Night, Move to Next Day) and day requests.
/// Used by both Daily Report and History screens.
Future<void> showEmployeeDayPunchDialog({
  required BuildContext context,
  required CompanyEmployee emp,
  required DateTime selectedDate,
  String? fallbackStructureName,
  String? fallbackShiftName,
  String? fallbackGroupName,
  bool allowPunchEdits = true,
  VoidCallback? onChanged,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  final textColor = isDark ? Colors.white : const Color(0xFF1E293B);

  return showDialog(
    context: context,
    builder: (ctx) {
      return Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 580, maxHeight: 680),
          child: Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF1E293B) : Colors.white,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.12),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Consumer<AttendanceProvider>(
              builder: (dialogCtx, liveProvider, _) {
                final activeGroupId =
                    liveProvider.getGroupIdForDate(emp, selectedDate);
                final group = liveProvider.groups
                    .where((g) => g.id == activeGroupId)
                    .firstOrNull;
                final shift = liveProvider.getShiftForDate(emp, selectedDate);
                final structure = liveProvider.structures
                    .where((s) => s.id == emp.structureId)
                    .firstOrNull;

                final structureName =
                    structure?.name ?? (fallbackStructureName ?? '-');
                final shiftName = shift.name.isNotEmpty
                    ? shift.name
                    : (fallbackShiftName ?? '-');
                final groupName = group?.name ?? (fallbackGroupName ?? '-');

                final allRequests = [
                  ...liveProvider.allCompanyRequests,
                  ...liveProvider.requests,
                ];
                final empRequests = allRequests.where((r) {
                  return liveProvider.matchesEmployeeRequest(r, emp);
                }).toList();

                final dateRecords = liveProvider.getRecordsForDate(
                  selectedDate,
                  emp: emp,
                  requestsPool: empRequests,
                );
                final sortedRecords = List<AttendanceRecord>.from(dateRecords)
                  ..sort((a, b) => a.checkIn.compareTo(b.checkIn));

                final dayRequests = empRequests.where((req) {
                  final reqDate = req.date;
                  if (reqDate.contains(' - ')) {
                    try {
                      final parts = reqDate.split(' - ');
                      final sDate =
                          DateFormat('yyyy-MM-dd').parse(parts[0].trim());
                      final eDate =
                          DateFormat('yyyy-MM-dd').parse(parts[1].trim());
                      final cur = DateTime(selectedDate.year,
                          selectedDate.month, selectedDate.day);
                      return (cur.isAfter(sDate) ||
                              cur.isAtSameMomentAs(sDate)) &&
                          (cur.isBefore(eDate) || cur.isAtSameMomentAs(eDate));
                    } catch (_) {}
                  } else {
                    try {
                      final sDate =
                          DateFormat('yyyy-MM-dd').parse(reqDate.trim());
                      return DateUtils.isSameDay(sDate, selectedDate);
                    } catch (_) {}
                  }
                  return false;
                }).toList();

                final isMonthClosed =
                    liveProvider.isDateStringInClosedMonth(selectedDate);
                final canEditPunches = allowPunchEdits && !isMonthClosed;

                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Title Row
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor:
                              const Color(0xFF00E5CE).withValues(alpha: 0.15),
                          child: Text(
                            emp.name.isNotEmpty
                                ? emp.name[0].toUpperCase()
                                : 'U',
                            style: const TextStyle(
                              color: Color(0xFF00BD96),
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                emp.name,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                  color: textColor,
                                ),
                              ),
                              Text(
                                '${emp.position} • ${DateFormat('d MMMM yyyy').format(selectedDate)}',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textColor.withValues(alpha: 0.6),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          icon: const Icon(Icons.close_rounded),
                          color: textColor.withValues(alpha: 0.6),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    const Divider(height: 1),
                    const SizedBox(height: 16),

                    Expanded(
                      child: SingleChildScrollView(
                        physics: const BouncingScrollPhysics(),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Shift & Department specs
                            Text(
                              liveProvider.translate('shift_configuration'),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: textColor.withValues(alpha: 0.8),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? Colors.white.withValues(alpha: 0.05)
                                    : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  _buildDetailRow(
                                      liveProvider.translate('structure'),
                                      structureName,
                                      textColor),
                                  const SizedBox(height: 6),
                                  _buildDetailRow(
                                      liveProvider.translate('shift'),
                                      shiftName,
                                      textColor),
                                  const SizedBox(height: 6),
                                  _buildDetailRow(
                                      liveProvider.translate('group'),
                                      groupName,
                                      textColor),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),

                            // Session Timestamps
                            Text(
                              liveProvider.translate('punch_sessions_count',
                                  params: {'count': '${sortedRecords.length}'}),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: textColor.withValues(alpha: 0.8),
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (sortedRecords.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  liveProvider
                                      .translate('no_punch_sessions_day'),
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: textColor.withValues(alpha: 0.5)),
                                ),
                              )
                            else
                              ...sortedRecords.map((r) {
                                final isMissedCheckIn = r.checkIn == r.checkOut;
                                final hasCheckIn = !isMissedCheckIn;
                                final hasCheckOut = r.checkOut != null;

                                final inStr = hasCheckIn
                                    ? DateFormat('hh:mm:ss a').format(r.checkIn)
                                    : liveProvider.translate('not_recorded');
                                final outStr = hasCheckOut
                                    ? DateFormat('hh:mm:ss a')
                                        .format(r.checkOut!)
                                    : (DateUtils.isSameDay(
                                            selectedDate, DateTime.now())
                                        ? liveProvider.translate(
                                            'ongoing_not_clocked_out')
                                        : liveProvider
                                            .translate('not_recorded'));

                                final canAttachPrevNight = canEditPunches &&
                                    hasCheckIn &&
                                    r.checkIn.hour < 12;
                                final canMoveToNextDay = canEditPunches &&
                                    hasCheckOut &&
                                    (r.checkOut!.day != r.checkIn.day ||
                                        r.checkOut!.hour < 12);

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.05)
                                        : const Color(0xFFF1F5F9),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: isDark
                                          ? Colors.white.withValues(alpha: 0.06)
                                          : const Color(0xFFE2E8F0),
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.center,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(5),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF00E5CE)
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: const Icon(Icons.fingerprint,
                                                size: 16,
                                                color: Color(0xFF00BD96)),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Wrap(
                                              spacing: 8,
                                              runSpacing: 4,
                                              alignment: WrapAlignment.start,
                                              crossAxisAlignment:
                                                  WrapCrossAlignment.center,
                                              children: [
                                                // Check-In Badge with separate delete & actions
                                                _buildPunchBadge(
                                                  context: context,
                                                  provider: liveProvider,
                                                  isDark: isDark,
                                                  textColor: textColor,
                                                  label: liveProvider.translate(
                                                      'in_time_label',
                                                      params: {'time': inStr}),
                                                  isAvailable: hasCheckIn,
                                                  badgeColor:
                                                      const Color(0xFF10B981),
                                                  icon: Icons.login_rounded,
                                                  tooltip: liveProvider.translate(
                                                      'delete_check_in_tooltip'),
                                                  onDelete: canEditPunches &&
                                                          hasCheckIn
                                                      ? () =>
                                                          _confirmDeleteCheckIn(
                                                            context,
                                                            liveProvider,
                                                            emp,
                                                            r,
                                                            inStr,
                                                            outStr,
                                                            hasCheckOut,
                                                            onChanged:
                                                                onChanged,
                                                          )
                                                      : null,
                                                  onToggleType: canEditPunches &&
                                                          hasCheckIn &&
                                                          !hasCheckOut
                                                      ? () =>
                                                          _confirmConvertCheckIn(
                                                            context,
                                                            liveProvider,
                                                            emp,
                                                            r,
                                                            inStr,
                                                            onChanged:
                                                                onChanged,
                                                          )
                                                      : null,
                                                  onAttachToPreviousNight:
                                                      canAttachPrevNight
                                                          ? () =>
                                                              _confirmAttachToPreviousNight(
                                                                context,
                                                                liveProvider,
                                                                emp,
                                                                r,
                                                                r.checkIn,
                                                                inStr,
                                                                outStr,
                                                                hasCheckOut,
                                                                onChanged:
                                                                    onChanged,
                                                              )
                                                          : null,
                                                ),

                                                // Check-Out Badge with separate delete & actions
                                                _buildPunchBadge(
                                                  context: context,
                                                  provider: liveProvider,
                                                  isDark: isDark,
                                                  textColor: textColor,
                                                  label: liveProvider.translate(
                                                      'out_time_label',
                                                      params: {'time': outStr}),
                                                  isAvailable: hasCheckOut,
                                                  badgeColor:
                                                      const Color(0xFFF59E0B),
                                                  icon: Icons.logout_rounded,
                                                  tooltip: liveProvider.translate(
                                                      'delete_check_out_tooltip'),
                                                  onDelete: canEditPunches &&
                                                          hasCheckOut
                                                      ? () =>
                                                          _confirmDeleteCheckOut(
                                                            context,
                                                            liveProvider,
                                                            emp,
                                                            r,
                                                            inStr,
                                                            outStr,
                                                            hasCheckIn,
                                                            onChanged:
                                                                onChanged,
                                                          )
                                                      : null,
                                                  onToggleType: canEditPunches &&
                                                          hasCheckOut &&
                                                          !hasCheckIn
                                                      ? () =>
                                                          _confirmConvertCheckOut(
                                                            context,
                                                            liveProvider,
                                                            emp,
                                                            r,
                                                            outStr,
                                                            onChanged:
                                                                onChanged,
                                                          )
                                                      : null,
                                                  onMoveToNextDay:
                                                      canMoveToNextDay
                                                          ? () =>
                                                              _confirmMoveToNextDay(
                                                                context,
                                                                liveProvider,
                                                                emp,
                                                                r,
                                                                outStr,
                                                                onChanged:
                                                                    onChanged,
                                                              )
                                                          : null,
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (canEditPunches) ...[
                                            const SizedBox(width: 6),
                                            // Split session button if both punches exist
                                            if (hasCheckIn && hasCheckOut) ...[
                                              IconButton(
                                                icon: const Icon(
                                                    Icons.call_split_rounded,
                                                    size: 16,
                                                    color: Color(0xFF6366F1)),
                                                tooltip: liveProvider.translate(
                                                    'split_session_btn'),
                                                padding:
                                                    const EdgeInsets.all(4),
                                                constraints:
                                                    const BoxConstraints(),
                                                splashRadius: 16,
                                                onPressed: () =>
                                                    _confirmSplitSession(
                                                  context,
                                                  liveProvider,
                                                  emp,
                                                  r,
                                                  inStr,
                                                  outStr,
                                                  onChanged: onChanged,
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                            ],
                                            IconButton(
                                              icon: const Icon(
                                                  Icons.delete_outline,
                                                  size: 16,
                                                  color: Color(0xFFEF4444)),
                                              tooltip: liveProvider.translate(
                                                  'delete_session_tooltip'),
                                              padding: const EdgeInsets.all(4),
                                              constraints:
                                                  const BoxConstraints(),
                                              splashRadius: 16,
                                              onPressed: () =>
                                                  _confirmDeleteSession(
                                                context,
                                                liveProvider,
                                                emp,
                                                r,
                                                inStr,
                                                outStr,
                                                onChanged: onChanged,
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),

                                      // Smart Suggestion Banner: Move early morning check-in to previous night
                                      if (canAttachPrevNight) ...[
                                        const SizedBox(height: 8),
                                        InkWell(
                                          onTap: () =>
                                              _confirmAttachToPreviousNight(
                                            context,
                                            liveProvider,
                                            emp,
                                            r,
                                            r.checkIn,
                                            inStr,
                                            outStr,
                                            hasCheckOut,
                                            onChanged: onChanged,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF6366F1)
                                                  .withValues(
                                                      alpha:
                                                          isDark ? 0.18 : 0.08),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: const Color(0xFF6366F1)
                                                    .withValues(
                                                        alpha: isDark
                                                            ? 0.4
                                                            : 0.25),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                    Icons.nightlight_round,
                                                    size: 14,
                                                    color: Color(0xFF6366F1)),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    liveProvider.translate(
                                                        'attach_to_previous_night_btn'),
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: Color(0xFF6366F1),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                const Icon(
                                                    Icons
                                                        .arrow_forward_ios_rounded,
                                                    size: 10,
                                                    color: Color(0xFF6366F1)),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],

                                      // Smart Suggestion Banner: Move early morning check-out back to next day
                                      if (canMoveToNextDay) ...[
                                        const SizedBox(height: 8),
                                        InkWell(
                                          onTap: () => _confirmMoveToNextDay(
                                            context,
                                            liveProvider,
                                            emp,
                                            r,
                                            outStr,
                                            onChanged: onChanged,
                                          ),
                                          borderRadius:
                                              BorderRadius.circular(8),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF59E0B)
                                                  .withValues(
                                                      alpha:
                                                          isDark ? 0.18 : 0.08),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: const Color(0xFFF59E0B)
                                                    .withValues(
                                                        alpha: isDark
                                                            ? 0.4
                                                            : 0.25),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                    Icons.wb_sunny_rounded,
                                                    size: 14,
                                                    color: Color(0xFFF59E0B)),
                                                const SizedBox(width: 6),
                                                Flexible(
                                                  child: Text(
                                                    liveProvider.translate(
                                                        'move_to_next_day_checkout_btn'),
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: Color(0xFFF59E0B),
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                const Icon(
                                                    Icons
                                                        .arrow_forward_ios_rounded,
                                                    size: 10,
                                                    color: Color(0xFFF59E0B)),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                            const SizedBox(height: 16),

                            // Requests for this day
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  liveProvider.translate('day_requests_count',
                                      params: {'count': '${dayRequests.length}'}),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: textColor.withValues(alpha: 0.8),
                                  ),
                                ),
                                if (!isMonthClosed)
                                  NeuButton(
                                    label: liveProvider.translate('new_request'),
                                    icon: const Icon(Icons.add_rounded, size: 15),
                                    variant: NeuButtonVariant.primary,
                                    height: 30,
                                    fontSize: 11.5,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                    onPressed: () {
                                      Navigator.of(ctx).pop();
                                      showNewRequestDialog(
                                        context: context,
                                        provider: liveProvider,
                                        initialEmployeeId: emp.id,
                                        initialDate: selectedDate,
                                        onSubmitted: onChanged,
                                      );
                                    },
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            if (dayRequests.isEmpty)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  liveProvider.translate('no_day_requests'),
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: textColor.withValues(alpha: 0.5)),
                                ),
                              )
                            else
                              ...dayRequests.map((req) {
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isDark
                                        ? Colors.white.withValues(alpha: 0.05)
                                        : const Color(0xFFF8FAFC),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color:
                                          req.statusColor.withValues(alpha: 0.3),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(Icons.assignment_outlined,
                                          size: 18, color: req.statusColor),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              req.type,
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.bold,
                                                color: textColor,
                                              ),
                                            ),
                                            Text(
                                              req.duration,
                                              style: TextStyle(
                                                fontSize: 11,
                                                color: textColor.withValues(
                                                    alpha: 0.6),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: req.statusColor
                                              .withValues(alpha: 0.15),
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          req.status,
                                          style: TextStyle(
                                            color: req.statusColor,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      if (canEditPunches) ...[
                                        const SizedBox(width: 6),
                                        IconButton(
                                          icon: const Icon(Icons.delete_outline,
                                              size: 16,
                                              color: Color(0xFFEF4444)),
                                          tooltip: liveProvider
                                              .translate('delete_request'),
                                          padding: const EdgeInsets.all(4),
                                          constraints: const BoxConstraints(),
                                          splashRadius: 16,
                                          onPressed: () {
                                            showDialog(
                                              context: context,
                                              builder: (delCtx) => AlertDialog(
                                                title: Row(
                                                  children: [
                                                    const Icon(
                                                        Icons
                                                            .warning_amber_rounded,
                                                        color:
                                                            Color(0xFFEF4444)),
                                                    const SizedBox(width: 8),
                                                    Text(liveProvider.translate(
                                                        'delete_request')),
                                                  ],
                                                ),
                                                content: Text(
                                                  '${liveProvider.translate('confirm_delete_request')}\n\n• ${req.type}\n• ${req.duration}',
                                                  style: const TextStyle(
                                                      fontSize: 13,
                                                      height: 1.4),
                                                ),
                                                actions: [
                                                  TextButton(
                                                    onPressed: () =>
                                                        Navigator.of(delCtx)
                                                            .pop(),
                                                    child: Text(
                                                        liveProvider.translate(
                                                            'cancel')),
                                                  ),
                                                  ElevatedButton(
                                                    style: ElevatedButton
                                                        .styleFrom(
                                                      backgroundColor:
                                                          const Color(
                                                              0xFFEF4444),
                                                      foregroundColor:
                                                          Colors.white,
                                                    ),
                                                    onPressed: () async {
                                                      Navigator.of(delCtx)
                                                          .pop();
                                                      await liveProvider
                                                          .deleteRequest(
                                                              emp.id, req.id);
                                                      onChanged?.call();
                                                      if (context.mounted) {
                                                        ScaffoldMessenger.of(
                                                                context)
                                                            .showSnackBar(
                                                          SnackBar(
                                                            content: Text(
                                                                liveProvider
                                                                    .translate(
                                                                        'delete_request')),
                                                            backgroundColor:
                                                                const Color(
                                                                    0xFF10B981),
                                                          ),
                                                        );
                                                      }
                                                    },
                                                    child: Text(
                                                        liveProvider.translate(
                                                            'delete')),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                                      ],
                                    ],
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      );
    },
  );
}

Widget _buildPunchBadge({
  required BuildContext context,
  required AttendanceProvider provider,
  required bool isDark,
  required Color textColor,
  required String label,
  required bool isAvailable,
  required Color badgeColor,
  required IconData icon,
  String? tooltip,
  VoidCallback? onDelete,
  VoidCallback? onToggleType,
  VoidCallback? onAttachToPreviousNight,
  VoidCallback? onMoveToNextDay,
}) {
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: isAvailable
          ? badgeColor.withValues(alpha: isDark ? 0.16 : 0.08)
          : (isDark
              ? Colors.white.withValues(alpha: 0.04)
              : Colors.black.withValues(alpha: 0.04)),
      borderRadius: BorderRadius.circular(6),
      border: Border.all(
        color: isAvailable
            ? badgeColor.withValues(alpha: isDark ? 0.35 : 0.25)
            : (isDark
                ? Colors.white.withValues(alpha: 0.08)
                : Colors.black.withValues(alpha: 0.08)),
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 13,
          color: isAvailable ? badgeColor : textColor.withValues(alpha: 0.35),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isAvailable ? FontWeight.w600 : FontWeight.w400,
            color: isAvailable ? textColor : textColor.withValues(alpha: 0.45),
          ),
        ),
        if (isAvailable) ...[
          if (onToggleType != null ||
              onAttachToPreviousNight != null ||
              onMoveToNextDay != null) ...[
            const SizedBox(width: 4),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
              icon: Icon(
                Icons.more_vert_rounded,
                size: 14,
                color: textColor.withValues(alpha: 0.6),
              ),
              tooltip: provider.translate('actions'),
              onSelected: (val) {
                if (val == 'prev_night' && onAttachToPreviousNight != null) {
                  onAttachToPreviousNight();
                } else if (val == 'next_day' && onMoveToNextDay != null) {
                  onMoveToNextDay();
                } else if (val == 'toggle' && onToggleType != null) {
                  onToggleType();
                } else if (val == 'delete' && onDelete != null) {
                  onDelete();
                }
              },
              itemBuilder: (ctx) => [
                if (onAttachToPreviousNight != null)
                  PopupMenuItem(
                    value: 'prev_night',
                    height: 34,
                    child: Row(
                      children: [
                        const Icon(Icons.nightlight_round,
                            size: 14, color: Color(0xFF6366F1)),
                        const SizedBox(width: 8),
                        Text(
                          provider.translate('attach_to_previous_night_btn'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                if (onMoveToNextDay != null)
                  PopupMenuItem(
                    value: 'next_day',
                    height: 34,
                    child: Row(
                      children: [
                        const Icon(Icons.wb_sunny_rounded,
                            size: 14, color: Color(0xFFF59E0B)),
                        const SizedBox(width: 8),
                        Text(
                          provider.translate('move_to_next_day_checkout_btn'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                if (onToggleType != null)
                  PopupMenuItem(
                    value: 'toggle',
                    height: 34,
                    child: Row(
                      children: [
                        Icon(
                          icon == Icons.login_rounded
                              ? Icons.logout_rounded
                              : Icons.login_rounded,
                          size: 14,
                          color: const Color(0xFF3B82F6),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          icon == Icons.login_rounded
                              ? provider.translate('convert_to_checkout_btn')
                              : provider.translate('convert_to_checkin_btn'),
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                if (onDelete != null)
                  PopupMenuItem(
                    value: 'delete',
                    height: 34,
                    child: Row(
                      children: [
                        const Icon(Icons.delete_outline,
                            size: 14, color: Color(0xFFEF4444)),
                        const SizedBox(width: 8),
                        Text(
                          icon == Icons.login_rounded
                              ? provider.translate('delete_check_in_btn')
                              : provider.translate('delete_check_out_btn'),
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFFEF4444)),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
          if (onDelete != null) ...[
            const SizedBox(width: 4),
            Tooltip(
              message:
                  tooltip ?? provider.translate('delete_punch_confirm_title'),
              child: InkWell(
                onTap: onDelete,
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.all(1),
                  child: Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: const Color(0xFFEF4444).withValues(alpha: 0.85),
                  ),
                ),
              ),
            ),
          ],
        ],
      ],
    ),
  );
}

void _confirmAttachToPreviousNight(
  BuildContext context,
  AttendanceProvider provider,
  CompanyEmployee emp,
  AttendanceRecord record,
  DateTime punchTime,
  String inStr,
  String outStr,
  bool hasCheckOut, {
  VoidCallback? onChanged,
}) {
  final prevDate = punchTime.subtract(const Duration(days: 1));
  final prevDateStr = DateFormat('EEEE, d MMMM yyyy').format(prevDate);
  final punchTimeStr = DateFormat('hh:mm a').format(punchTime);

  final extraNote = hasCheckOut
      ? provider.translate('attach_to_previous_night_note_split',
          params: {'outTime': outStr})
      : '';

  showDialog(
    context: context,
    builder: (delCtx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.nightlight_round, color: Color(0xFF6366F1)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              provider.translate('attach_to_previous_night_title'),
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
      content: Text(
        provider.translate('attach_to_previous_night_confirm', params: {
          'time': punchTimeStr,
          'prevDate': prevDateStr,
          'extraNote': extraNote,
        }),
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(delCtx).pop(),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF6366F1),
            foregroundColor: Colors.white,
          ),
          onPressed: () async {
            Navigator.of(delCtx).pop();
            final success = await provider.attachPunchToPreviousDayAsCheckOut(
              employeeId: emp.id,
              currentRecord: record,
              punchTime: punchTime,
            );
            if (success) {
              onChanged?.call();
            }
            if (context.mounted && success) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    provider.translate('attach_to_previous_night_success',
                        params: {'time': punchTimeStr}),
                  ),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
          child: Text(provider.translate('attach_to_previous_night_btn')),
        ),
      ],
    ),
  );
}

void _confirmMoveToNextDay(
  BuildContext context,
  AttendanceProvider provider,
  CompanyEmployee emp,
  AttendanceRecord record,
  String outStr, {
  VoidCallback? onChanged,
}) {
  if (record.checkOut == null) return;
  final nextDay = record.checkOut!;
  final nextDateStr = DateFormat('EEEE, d MMMM yyyy').format(nextDay);
  final punchTimeStr = DateFormat('hh:mm a').format(nextDay);

  showDialog(
    context: context,
    builder: (delCtx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.wb_sunny_rounded, color: Color(0xFFF59E0B)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              provider.translate('move_to_next_day_checkout_title'),
              style: const TextStyle(fontSize: 16),
            ),
          ),
        ],
      ),
      content: Text(
        provider.translate('move_to_next_day_checkout_confirm', params: {
          'time': punchTimeStr,
          'nextDate': nextDateStr,
        }),
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(delCtx).pop(),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFF59E0B),
            foregroundColor: Colors.white,
          ),
          onPressed: () async {
            Navigator.of(delCtx).pop();
            final success = await provider.moveCheckOutToNextDayAsCheckIn(
              employeeId: emp.id,
              record: record,
            );
            if (success) {
              onChanged?.call();
            }
            if (context.mounted && success) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    provider.translate('move_to_next_day_checkout_success',
                        params: {'time': punchTimeStr}),
                  ),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
          child: Text(provider.translate('move_to_next_day_checkout_btn')),
        ),
      ],
    ),
  );
}

void _confirmConvertCheckIn(
  BuildContext context,
  AttendanceProvider provider,
  CompanyEmployee emp,
  AttendanceRecord record,
  String inStr, {
  VoidCallback? onChanged,
}) {
  showDialog(
    context: context,
    builder: (delCtx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.swap_horiz_rounded, color: Color(0xFF3B82F6)),
          const SizedBox(width: 8),
          Text(provider.translate('convert_to_checkout_title')),
        ],
      ),
      content: Text(
        provider.translate('convert_to_checkout_confirm',
            params: {'time': inStr}),
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(delCtx).pop(),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF3B82F6),
            foregroundColor: Colors.white,
          ),
          onPressed: () async {
            Navigator.of(delCtx).pop();
            final success = await provider.convertCheckInToCheckOut(
              employeeId: emp.id,
              record: record,
            );
            if (success) {
              onChanged?.call();
            }
            if (context.mounted && success) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(provider.translate('punch_updated_success')),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
          child: Text(provider.translate('convert_to_checkout_btn')),
        ),
      ],
    ),
  );
}

void _confirmConvertCheckOut(
  BuildContext context,
  AttendanceProvider provider,
  CompanyEmployee emp,
  AttendanceRecord record,
  String outStr, {
  VoidCallback? onChanged,
}) {
  showDialog(
    context: context,
    builder: (delCtx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.swap_horiz_rounded, color: Color(0xFF3B82F6)),
          const SizedBox(width: 8),
          Text(provider.translate('convert_to_checkin_title')),
        ],
      ),
      content: Text(
        provider.translate('convert_to_checkin_confirm',
            params: {'time': outStr}),
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(delCtx).pop(),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF3B82F6),
            foregroundColor: Colors.white,
          ),
          onPressed: () async {
            Navigator.of(delCtx).pop();
            final success = await provider.convertCheckOutToCheckIn(
              employeeId: emp.id,
              record: record,
            );
            if (success) {
              onChanged?.call();
            }
            if (context.mounted && success) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(provider.translate('punch_updated_success')),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
          child: Text(provider.translate('convert_to_checkin_btn')),
        ),
      ],
    ),
  );
}

void _confirmSplitSession(
  BuildContext context,
  AttendanceProvider provider,
  CompanyEmployee emp,
  AttendanceRecord record,
  String inStr,
  String outStr, {
  VoidCallback? onChanged,
}) {
  showDialog(
    context: context,
    builder: (delCtx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.call_split_rounded, color: Color(0xFF6366F1)),
          const SizedBox(width: 8),
          Text(provider.translate('split_session_title')),
        ],
      ),
      content: Text(
        provider.translate('split_session_confirm', params: {
          'inTime': inStr,
          'outTime': outStr,
        }),
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(delCtx).pop(),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF6366F1),
            foregroundColor: Colors.white,
          ),
          onPressed: () async {
            Navigator.of(delCtx).pop();
            final success = await provider.splitPunchSession(
              employeeId: emp.id,
              record: record,
            );
            if (success) {
              onChanged?.call();
            }
            if (context.mounted && success) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(provider.translate('punch_updated_success')),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
          child: Text(provider.translate('split_session_btn')),
        ),
      ],
    ),
  );
}

void _confirmDeleteCheckIn(
  BuildContext context,
  AttendanceProvider provider,
  CompanyEmployee emp,
  AttendanceRecord record,
  String inStr,
  String outStr,
  bool hasCheckOut, {
  VoidCallback? onChanged,
}) {
  showDialog(
    context: context,
    builder: (delCtx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444)),
          const SizedBox(width: 8),
          Text(provider.translate('delete_check_in_title')),
        ],
      ),
      content: Text(
        provider.translate('delete_check_in_confirm', params: {
          'name': emp.name,
          'time': inStr,
          'outTime': hasCheckOut ? outStr : provider.translate('not_recorded'),
        }),
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(delCtx).pop(),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEF4444),
            foregroundColor: Colors.white,
          ),
          onPressed: () async {
            Navigator.of(delCtx).pop();
            await provider.deletePunchCheckInOnly(
              employeeId: emp.id,
              record: record,
              reason: 'Deleted Check-In',
            );
            onChanged?.call();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content:
                      Text(provider.translate('check_in_deleted_success')),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
          child: Text(provider.translate('delete_check_in_btn')),
        ),
      ],
    ),
  );
}

void _confirmDeleteCheckOut(
  BuildContext context,
  AttendanceProvider provider,
  CompanyEmployee emp,
  AttendanceRecord record,
  String inStr,
  String outStr,
  bool hasCheckIn, {
  VoidCallback? onChanged,
}) {
  showDialog(
    context: context,
    builder: (delCtx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444)),
          const SizedBox(width: 8),
          Text(provider.translate('delete_check_out_title')),
        ],
      ),
      content: Text(
        provider.translate('delete_check_out_confirm', params: {
          'name': emp.name,
          'time': outStr,
          'inTime': hasCheckIn ? inStr : provider.translate('not_recorded'),
        }),
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(delCtx).pop(),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEF4444),
            foregroundColor: Colors.white,
          ),
          onPressed: () async {
            Navigator.of(delCtx).pop();
            await provider.deletePunchCheckOutOnly(
              employeeId: emp.id,
              record: record,
              reason: 'Deleted Check-Out',
            );
            onChanged?.call();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content:
                      Text(provider.translate('check_out_deleted_success')),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
          child: Text(provider.translate('delete_check_out_btn')),
        ),
      ],
    ),
  );
}

void _confirmDeleteSession(
  BuildContext context,
  AttendanceProvider provider,
  CompanyEmployee emp,
  AttendanceRecord record,
  String inStr,
  String outStr, {
  VoidCallback? onChanged,
}) {
  showDialog(
    context: context,
    builder: (delCtx) => AlertDialog(
      title: Row(
        children: [
          const Icon(Icons.warning_amber_rounded, color: Color(0xFFEF4444)),
          const SizedBox(width: 8),
          Text(provider.translate('delete_entire_session_title')),
        ],
      ),
      content: Text(
        provider.translate('delete_punch_session_confirm', params: {
          'name': emp.name,
          'inTime': inStr,
          'outTime': outStr,
        }),
        style: const TextStyle(fontSize: 13, height: 1.4),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(delCtx).pop(),
          child: Text(provider.translate('cancel')),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFFEF4444),
            foregroundColor: Colors.white,
          ),
          onPressed: () async {
            Navigator.of(delCtx).pop();
            await provider.deletePunchSession(
              employeeId: emp.id,
              record: record,
              reason: 'Deleted session',
            );
            onChanged?.call();
            if (context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                      provider.translate('punch_deleted_blacklist_success')),
                  backgroundColor: const Color(0xFF10B981),
                ),
              );
            }
          },
          child: Text(provider.translate('delete_session_btn')),
        ),
      ],
    ),
  );
}

Widget _buildDetailRow(String label, String value, Color textColor) {
  return Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        label,
        style:
            TextStyle(fontSize: 12, color: textColor.withValues(alpha: 0.6)),
      ),
      Text(
        value,
        style: TextStyle(
            fontSize: 12, fontWeight: FontWeight.bold, color: textColor),
      ),
    ],
  );
}
