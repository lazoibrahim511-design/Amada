import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/attendance_provider.dart';
import '../models/company_license.dart';
import '../models/hr_models.dart';
import '../widgets/dashboard_widgets.dart';
import '../widgets/new_request_dialog.dart';
import '../widgets/payslip_dialog.dart';
import '../widgets/avatar_image_helper.dart';
import '../screens/requests_screen.dart';
import '../screens/history_screen.dart';
import '../screens/main_navigation_screen.dart';
import '../services/web_notification_helper.dart';

class HomeScreenWeb extends StatefulWidget {
  const HomeScreenWeb({super.key});

  @override
  State<HomeScreenWeb> createState() => _HomeScreenWebState();
}

class _HomeScreenWebState extends State<HomeScreenWeb> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      requestWebNotificationPermission();
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final currentUser = provider.currentEmployee;
    final isHRorAdmin = currentUser?.role == 'hr' ||
        currentUser?.role == 'admin' ||
        provider.canEditCompanyInfo;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1550),
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.symmetric(
                horizontal: 32.0,
                vertical: 24.0,
              ),
              child: isHRorAdmin
                  ? _buildCompanyDashboard(context, provider, isDark)
                  : _buildEmployeeDashboard(context, provider, isDark),
            ),
          ),
        ),
      ),
    );
  }

  // ===========================================================================
  // EMPLOYEE SELF-SERVICE (ESS) PERSONAL DASHBOARD
  // ===========================================================================

  Widget _buildEmployeeDashboard(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final isWide = MediaQuery.of(context).size.width >= 1080;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Personal Header with Greeting & Quick Submit
        _buildEmployeeHeader(context, provider, isDark),
        const SizedBox(height: 24),

        // 2. Today's Punch & Active Shift Hero Banner
        _buildEmployeeTodayCard(context, provider, isDark),
        const SizedBox(height: 24),

        // 3. Personal KPI Metric Cards Row
        _buildEmployeeMetricCards(context, provider, isDark),
        const SizedBox(height: 28),

        // 4. Middle Section: Weekly Chart + History & Requests
        if (isWide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left Column: My Weekly Hours & Recent Attendance
              Expanded(
                flex: 5,
                child: Column(
                  children: [
                    _buildMyWeeklyHoursChart(context, provider, isDark),
                    if (provider.hasModule(AppModules.history)) ...[
                      const SizedBox(height: 24),
                      _buildMyRecentAttendance(context, provider, isDark),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 24),
              // Right Column: Quick Actions & My Recent Requests
              Expanded(
                flex: 3,
                child: Column(
                  children: [
                    if (provider.hasModule(AppModules.requests) ||
                        provider.hasModule(AppModules.payroll) ||
                        provider.hasModule(AppModules.history)) ...[
                      _buildEmployeeQuickActions(context, provider, isDark),
                      if (provider.hasModule(AppModules.requests)) const SizedBox(height: 24),
                    ],
                    if (provider.hasModule(AppModules.requests))
                      _buildMyRecentRequests(context, provider, isDark),
                  ],
                ),
              ),
            ],
          )
        else
          Column(
            children: [
              _buildMyWeeklyHoursChart(context, provider, isDark),
              if (provider.hasModule(AppModules.requests) ||
                  provider.hasModule(AppModules.payroll) ||
                  provider.hasModule(AppModules.history)) ...[
                const SizedBox(height: 24),
                _buildEmployeeQuickActions(context, provider, isDark),
              ],
              if (provider.hasModule(AppModules.history)) ...[
                const SizedBox(height: 24),
                _buildMyRecentAttendance(context, provider, isDark),
              ],
              if (provider.hasModule(AppModules.requests)) ...[
                const SizedBox(height: 24),
                _buildMyRecentRequests(context, provider, isDark),
              ],
            ],
          ),

        const SizedBox(height: 80),
      ],
    );
  }

  Widget _buildEmployeeHeader(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final currentUser = provider.currentEmployee;
    final firstName = currentUser?.name.trim().split(' ').first ?? provider.userName.split(' ').first;
    final position = currentUser?.position.isNotEmpty == true
        ? currentUser!.position
        : provider.userTitle;
    final companyName = provider.companyProfile?.name.isNotEmpty == true
        ? provider.companyProfile!.name
        : 'Company';

    final now = DateTime.now();
    final dateStr = DateFormat('EEEE, MMM d, yyyy').format(now);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Left Title & Subtitle
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${provider.translate('welcome_back')}, $firstName! 👋',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: isDark ? Colors.white : const Color(0xFF1E2022),
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      position,
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF10B981),
                      ),
                    ),
                  ),
                  Text(
                    '•',
                    style: TextStyle(
                      color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.business_rounded,
                        size: 14,
                        color: isDark ? Colors.white54 : const Color(0xFF64748B),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        companyName,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white60 : const Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),

        // Right Date Pill & Action
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                ),
                boxShadow: isDark
                    ? null
                    : [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.03),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_today_rounded,
                    size: 15,
                    color: Color(0xFF10B981),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    dateStr,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : const Color(0xFF475569),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            ElevatedButton.icon(
              onPressed: () {
                showNewRequestDialog(context: context, provider: provider);
              },
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                provider.translate('submit_request'),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF10B981),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
                elevation: 0,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildEmployeeTodayCard(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final now = DateTime.now();
    final todayRecords = provider.records.where((r) =>
        r.checkIn.year == now.year &&
        r.checkIn.month == now.month &&
        r.checkIn.day == now.day).toList();
    final todayRecord = todayRecords.isNotEmpty ? todayRecords.first : provider.activeRecord;

    final isClockedIn = provider.isClockedIn;
    final group = provider.groups.where((g) => g.id == provider.currentEmployee?.groupId).firstOrNull;
    final shift = provider.shifts.where((s) => s.id == group?.shiftId).firstOrNull;
    final shiftTitle = shift != null
        ? '${shift.name} (${shift.startTime} - ${shift.endTime})'
        : '09:00 - 17:00';

    String checkInStr = '--:--';
    String checkOutStr = '--:--';
    String durationStr = '00:00';

    if (isClockedIn && provider.activeRecord != null) {
      checkInStr = DateFormat('HH:mm').format(provider.activeRecord!.checkIn);
      final elapsed = now.difference(provider.activeRecord!.checkIn);
      final h = elapsed.inHours.toString().padLeft(2, '0');
      final m = elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
      durationStr = '$h:$m';
    } else if (todayRecord != null) {
      checkInStr = DateFormat('HH:mm').format(todayRecord.checkIn);
      if (todayRecord.checkOut != null) {
        checkOutStr = DateFormat('HH:mm').format(todayRecord.checkOut!);
        final h = todayRecord.duration.inHours.toString().padLeft(2, '0');
        final m = todayRecord.duration.inMinutes.remainder(60).toString().padLeft(2, '0');
        durationStr = '$h:$m';
      }
    }

    final borderColor = isClockedIn
        ? const Color(0xFF00BFA5).withValues(alpha: 0.45)
        : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0));
    final statusColor = isClockedIn ? const Color(0xFF10B981) : (isDark ? Colors.white60 : const Color(0xFF64748B));
    final statusText = isClockedIn
        ? provider.translate('clocked_in')
        : (todayRecord?.checkOut != null
            ? provider.translate('completed')
            : provider.translate('clocked_out'));

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: borderColor, width: isClockedIn ? 1.4 : 1),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF0A2342).withValues(alpha: isDark ? 0.25 : 0.04),
            blurRadius: 18,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isCompact = constraints.maxWidth < 740;

          final leftInfo = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: isDark ? 0.18 : 0.12),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          statusText,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF0A2342),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.06) : const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(50),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.schedule_rounded, size: 14, color: Color(0xFF00BFA5)),
                        const SizedBox(width: 5),
                        Text(
                          '${provider.translate('home_shift_label')}: $shiftTitle',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white70 : const Color(0xFF0A2342),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 10,
                runSpacing: 8,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(50),
                      border: Border.all(
                        color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.login_rounded, size: 15, color: Color(0xFF10B981)),
                        const SizedBox(width: 6),
                        Text(
                          '${provider.translate('home_check_in')}: $checkInStr',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF0A2342),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 7),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(50),
                      border: Border.all(
                        color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.logout_rounded, size: 15, color: isDark ? Colors.white54 : const Color(0xFF64748B)),
                        const SizedBox(width: 6),
                        Text(
                          '${provider.translate('home_check_out')}: $checkOutStr',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: isDark ? Colors.white70 : const Color(0xFF475569),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          );

          final elapsedDisplay = Column(
            crossAxisAlignment: isCompact ? CrossAxisAlignment.start : CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                provider.translate('home_elapsed_shift'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                durationStr,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: isDark ? Colors.white : const Color(0xFF0A2342),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          );

          if (isCompact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                leftInfo,
                const SizedBox(height: 16),
                Divider(height: 1, color: isDark ? Colors.white12 : const Color(0xFFE2E8F0)),
                const SizedBox(height: 14),
                elapsedDisplay,
              ],
            );
          }

          return Row(
            children: [
              Expanded(child: leftInfo),
              Container(
                width: 1,
                height: 54,
                margin: const EdgeInsets.symmetric(horizontal: 28),
                color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
              ),
              elapsedDisplay,
            ],
          );
        },
      ),
    );
  }

  Widget _buildEmployeeMetricCards(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final screenWidth = MediaQuery.of(context).size.width;
    final currentUser = provider.currentEmployee;

    final daysWorkedCard = _buildStitchKpiCard(
      title: provider.translate('days_worked'),
      value: '${provider.daysWorked}',
      icon: Icons.event_available_rounded,
      accent: const Color(0xFF8B5CF6),
      caption: provider.translate('home_this_month'),
      captionTinted: false,
      isDark: isDark,
    );

    final weeklyHoursCard = _buildStitchKpiCard(
      title: provider.translate('weekly_hours'),
      value: '${provider.weeklyHours.toStringAsFixed(1)}h',
      icon: Icons.schedule_rounded,
      accent: const Color(0xFF38BDF8),
      caption: '/ 40.0h',
      captionTinted: false,
      isDark: isDark,
    );

    final overtimeCard = _buildStitchKpiCard(
      title: provider.translate('overtime'),
      value: '${provider.overtimeHours.toStringAsFixed(1)}h',
      icon: Icons.more_time_rounded,
      accent: const Color(0xFFF59E0B),
      caption: provider.translate('home_approved'),
      captionTinted: provider.overtimeHours > 0,
      isDark: isDark,
    );

    final leaveBalance = currentUser != null
        ? provider.getEffectiveAnnualLeaveBalance(currentUser)
        : 0.0;
    final leaveDays = (leaveBalance / 8.0).toStringAsFixed(1);
    final leaveRatio = (leaveBalance / 160.0).clamp(0.0, 1.0);
    final leaveCard = Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0A2342).withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  provider.translate('remain_balance'),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: const Color(0xFF00BFA5).withValues(alpha: isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(Icons.beach_access_rounded, size: 20, color: Color(0xFF00BFA5)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${leaveBalance.toStringAsFixed(1)}h',
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: isDark ? Colors.white : const Color(0xFF0A2342),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                '$leaveDays d',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(50),
            child: Container(
              height: 6,
              color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF1F5F9),
              alignment: AlignmentDirectional.centerStart,
              child: FractionallySizedBox(
                widthFactor: leaveRatio,
                child: Container(
                  decoration: const BoxDecoration(
                    borderRadius: BorderRadius.all(Radius.circular(50)),
                    gradient: LinearGradient(colors: [Color(0xFF00E5CE), Color(0xFF00BFA5)]),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (screenWidth >= 1150) {
      return Row(
        children: [
          Expanded(child: daysWorkedCard),
          const SizedBox(width: 18),
          Expanded(child: weeklyHoursCard),
          const SizedBox(width: 18),
          Expanded(child: overtimeCard),
          const SizedBox(width: 18),
          Expanded(child: leaveCard),
        ],
      );
    } else if (screenWidth >= 720) {
      return Column(
        children: [
          Row(
            children: [
              Expanded(child: daysWorkedCard),
              const SizedBox(width: 16),
              Expanded(child: weeklyHoursCard),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(child: overtimeCard),
              const SizedBox(width: 16),
              Expanded(child: leaveCard),
            ],
          ),
        ],
      );
    } else {
      return Column(
        children: [
          daysWorkedCard,
          const SizedBox(height: 14),
          weeklyHoursCard,
          const SizedBox(height: 14),
          overtimeCard,
          const SizedBox(height: 14),
          leaveCard,
        ],
      );
    }
  }

  // ===========================================================================
  // MY WEEKLY HOURS CHART (PERSONAL)
  // ===========================================================================

  Widget _buildMyWeeklyHoursChart(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final sunday = monday.add(const Duration(days: 6, hours: 23, minutes: 59, seconds: 59));

    final Map<int, double> hoursPerDay = {1: 0.0, 2: 0.0, 3: 0.0, 4: 0.0, 5: 0.0, 6: 0.0, 7: 0.0};

    for (final rec in provider.records) {
      if (rec.checkIn.isAfter(monday.subtract(const Duration(seconds: 1))) &&
          rec.checkIn.isBefore(sunday.add(const Duration(seconds: 1)))) {
        final day = rec.checkIn.weekday;
        final hours = rec.duration.inMinutes / 60.0;
        hoursPerDay[day] = (hoursPerDay[day] ?? 0.0) + hours;
      }
    }

    double maxHours = 10.0;
    for (var val in hoursPerDay.values) {
      if (val > maxHours) maxHours = (val + 2).ceilToDouble();
    }

    return DashboardCard(
      title: 'My Weekly Working Hours',
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF10B981).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Text(
          'Total: ${provider.weeklyHours.toStringAsFixed(1)} hrs',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: Color(0xFF10B981),
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Hours logged each day of the current week (Target: 8h/day)',
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? Colors.white54 : const Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 220,
            child: BarChart(
              BarChartData(
                alignment: BarChartAlignment.spaceAround,
                maxY: maxHours,
                barTouchData: BarTouchData(
                  enabled: true,
                  touchTooltipData: BarTouchTooltipData(
                    getTooltipColor: (_) => isDark ? const Color(0xFF0F172A) : const Color(0xFF1E293B),
                    getTooltipItem: (group, groupIndex, rod, rodIndex) {
                      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
                      final dayName = days[group.x.toInt()];
                      return BarTooltipItem(
                        '$dayName: ${rod.toY.toStringAsFixed(1)} hrs',
                        const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                        ),
                      );
                    },
                  ),
                ),
                titlesData: FlTitlesData(
                  show: true,
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 32,
                      interval: 2,
                      getTitlesWidget: (value, meta) {
                        return Text(
                          '${value.toInt()}h',
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      getTitlesWidget: (value, meta) {
                        const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
                        if (value.toInt() >= 0 && value.toInt() < days.length) {
                          return Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Text(
                              days[value.toInt()],
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white70 : const Color(0xFF475569),
                              ),
                            ),
                          );
                        }
                        return const Text('');
                      },
                    ),
                  ),
                ),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: 2,
                  getDrawingHorizontalLine: (val) {
                    if (val == 8.0) {
                      return const FlLine(
                        color: Color(0xFF10B981),
                        strokeWidth: 1.2,
                        dashArray: [5, 4],
                      );
                    }
                    return FlLine(
                      color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.05),
                      strokeWidth: 1,
                    );
                  },
                ),
                borderData: FlBorderData(show: false),
                barGroups: List.generate(7, (i) {
                  final dayIndex = i + 1;
                  final hours = hoursPerDay[dayIndex] ?? 0.0;
                  final isToday = now.weekday == dayIndex;

                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: hours,
                        width: 22,
                        borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                        gradient: LinearGradient(
                          colors: isToday
                              ? const [Color(0xFF00F0D8), Color(0xFF00BD96)]
                              : (isDark
                                  ? const [Color(0xFF3B82F6), Color(0xFF60A5FA)]
                                  : const [Color(0xFF4F46E5), Color(0xFF818CF8)]),
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                        ),
                        backDrawRodData: BackgroundBarChartRodData(
                          show: true,
                          toY: maxHours,
                          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ===========================================================================
  // MY RECENT ATTENDANCE LIST
  // ===========================================================================

  Widget _buildMyRecentAttendance(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final recent = provider.records.take(5).toList();

    return DashboardCard(
      title: 'My Recent Attendance',
      trailing: TextButton.icon(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const HistoryScreen()),
          );
        },
        icon: const Icon(Icons.arrow_forward_rounded, size: 15),
        label: const Text(
          'View All',
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
        style: TextButton.styleFrom(
          foregroundColor: const Color(0xFF10B981),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: recent.isEmpty
          ? Container(
              padding: const EdgeInsets.symmetric(vertical: 36),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(
                    Icons.history_toggle_off_rounded,
                    size: 42,
                    color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    provider.translate('no_records'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                  ),
                ],
              ),
            )
          : ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: recent.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final rec = recent[index];
                final dateStr = DateFormat('EEE, MMM d').format(rec.checkIn);
                final inStr = DateFormat('hh:mm a').format(rec.checkIn);
                final outStr = rec.checkOut != null
                    ? DateFormat('hh:mm a').format(rec.checkOut!)
                    : 'Active';

                final isCompleted = rec.checkOut != null;

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: isCompleted
                                  ? const Color(0xFF10B981).withValues(alpha: 0.12)
                                  : const Color(0xFF3B82F6).withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              isCompleted ? Icons.check_circle_rounded : Icons.access_time_rounded,
                              size: 18,
                              color: isCompleted ? const Color(0xFF10B981) : const Color(0xFF3B82F6),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                dateStr,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF1E293B),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '$inStr  →  $outStr',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: isCompleted
                              ? (isDark ? const Color(0xFF1E293B) : Colors.white)
                              : const Color(0xFF3B82F6).withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                            color: isCompleted
                                ? (isDark ? const Color(0xFF334155) : const Color(0xFFCBD5E1))
                                : const Color(0xFF3B82F6),
                          ),
                        ),
                        child: Text(
                          rec.durationString,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: isCompleted
                                ? (isDark ? Colors.white70 : const Color(0xFF475569))
                                : const Color(0xFF3B82F6),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  // ===========================================================================
  // EMPLOYEE QUICK ACTIONS & MY RECENT REQUESTS
  // ===========================================================================

  Widget _buildEmployeeQuickActions(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    return DashboardCard(
      title: provider.translate('quick_actions'),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
      child: Column(
        children: [
          if (provider.hasModule(AppModules.requests)) ...[
            _buildQuickActionTile(
              title: provider.translate('new_request'),
              subtitle: 'Apply for Leave, Permission, Overtime',
              icon: Icons.post_add_rounded,
              color: const Color(0xFF10B981),
              isDark: isDark,
              onTap: () {
                showNewRequestDialog(context: context, provider: provider);
              },
            ),
            if (provider.hasModule(AppModules.payroll) || provider.hasModule(AppModules.history))
              const SizedBox(height: 10),
          ],
          if (provider.hasModule(AppModules.payroll)) ...[
            _buildQuickActionTile(
              title: 'My Payslip',
              subtitle: 'View your latest monthly salary breakdown',
              icon: Icons.receipt_long_rounded,
              color: const Color(0xFF10B981),
              isDark: isDark,
              onTap: () {
                if (provider.currentEmployee != null) {
                  final emp = provider.currentEmployee!;
                  final report = provider.generatePayrollReport(emp, provider.selectedMonth);
                  final structName = provider.structures
                      .cast<OrgStructure?>()
                      .firstWhere((s) => s?.id == emp.structureId, orElse: () => null)
                      ?.name;
                  final grpName = provider.groups
                      .cast<EmployeeGroup?>()
                      .firstWhere((g) => g?.id == emp.groupId, orElse: () => null)
                      ?.name;
                  showPayslipDialog(
                    context: context,
                    report: report,
                    month: provider.selectedMonth,
                    structureName: structName,
                    groupName: grpName,
                  );
                }
              },
            ),
            if (provider.hasModule(AppModules.history)) const SizedBox(height: 10),
          ],
          if (provider.hasModule(AppModules.history))
            _buildQuickActionTile(
              title: provider.translate('my_history'),
              subtitle: 'View detailed attendance logs and punches',
              icon: Icons.history_rounded,
              color: const Color(0xFFF59E0B),
              isDark: isDark,
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => const HistoryScreen()),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildQuickActionTile({
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            Icon(
              Icons.chevron_right_rounded,
              color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
              size: 20,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMyRecentRequests(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final myReqs = provider.requests.take(4).toList();

    return DashboardCard(
      title: provider.translate('my_requests'),
      trailing: TextButton(
        onPressed: () {
          Navigator.push(
            context,
            MaterialPageRoute(builder: (context) => const RequestsScreen()),
          );
        },
        child: const Text(
          'View All',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: Color(0xFF10B981),
          ),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: myReqs.isEmpty
          ? Container(
              padding: const EdgeInsets.symmetric(vertical: 28),
              alignment: Alignment.center,
              child: Column(
                children: [
                  Icon(
                    Icons.description_outlined,
                    size: 38,
                    color: isDark ? Colors.white24 : const Color(0xFFCBD5E1),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    provider.translate('no_requests'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () {
                      showNewRequestDialog(context: context, provider: provider);
                    },
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(provider.translate('submit_request')),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF10B981),
                      side: const BorderSide(color: Color(0xFF10B981)),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
            )
          : ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: myReqs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final req = myReqs[index];

                Color statusColor;
                Color statusBg;
                IconData statusIcon;

                switch (req.status.toLowerCase()) {
                  case 'approved':
                    statusColor = const Color(0xFF10B981);
                    statusBg = const Color(0xFF10B981).withValues(alpha: 0.12);
                    statusIcon = Icons.check_circle_outline_rounded;
                    break;
                  case 'rejected':
                    statusColor = const Color(0xFFEF4444);
                    statusBg = const Color(0xFFEF4444).withValues(alpha: 0.12);
                    statusIcon = Icons.cancel_outlined;
                    break;
                  default: // Pending
                    statusColor = const Color(0xFFF59E0B);
                    statusBg = const Color(0xFFF59E0B).withValues(alpha: 0.12);
                    statusIcon = Icons.hourglass_top_rounded;
                    break;
                }

                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              req.type,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : const Color(0xFF1E293B),
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              req.date,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: isDark ? Colors.white54 : const Color(0xFF64748B),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: statusBg,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(statusIcon, size: 12, color: statusColor),
                            const SizedBox(width: 4),
                            Text(
                              req.status,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: statusColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
    );
  }

  // ===========================================================================
  // EXECUTIVE & HR COMPANY DASHBOARD (FOR HR / ADMIN / SUPERVISOR)
  // ===========================================================================

  // ===========================================================================
  // COMPANY HR / ADMIN DASHBOARD (Stitch Canvas Layout, No Check-In Button)
  // ===========================================================================

  void _navigateToTab(BuildContext context, int index) {
    final nav = context.findAncestorStateOfType<MainNavigationScreenState>();
    if (nav != null) {
      nav.onTabSelected(index);
    }
  }

  bool _isRecordLate(AttendanceProvider provider, dynamic record) {
    final emp = provider.employees
        .where((e) => e.id == record.employeeId)
        .firstOrNull;
    if (emp == null) return false;
    final grp = provider.groups.where((g) => g.id == emp.groupId).firstOrNull;
    final shift = provider.shifts.where((s) => s.id == grp?.shiftId).firstOrNull;
    if (shift == null) return false;
    final parts = shift.startTime.split(':');
    if (parts.length < 2) return false;
    final sh = int.tryParse(parts[0]) ?? 9;
    final sm = int.tryParse(parts[1]) ?? 0;
    final checkIn = record.checkIn as DateTime;
    final scheduledStart = DateTime(checkIn.year, checkIn.month, checkIn.day, sh, sm);
    final grace = shift.forgivenessOfDelay;
    return checkIn.isAfter(scheduledStart.add(Duration(minutes: grace)));
  }

  Widget _buildCompanyDashboard(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final now = DateTime.now();
    final todayRecords = provider.allCompanyRecords.where((r) =>
        (r.checkIn.year == now.year &&
            r.checkIn.month == now.month &&
            r.checkIn.day == now.day) ||
        (r.checkOut == null && now.difference(r.checkIn).inHours.abs() < 24)).toList();

    final presentIds = todayRecords
        .where((r) => r.employeeId != null)
        .map((r) => r.employeeId!)
        .toSet();

    final lateIds = todayRecords
        .where((r) => r.employeeId != null && _isRecordLate(provider, r))
        .map((r) => r.employeeId!)
        .toSet();

    final onLeaveIds = provider.allCompanyRequests
        .where((req) => req.status == 'Approved' && req.employeeId != null)
        .where((req) {
          final todayStr = DateFormat('MMMM d').format(now);
          return req.date.contains(todayStr);
        })
        .map((req) => req.employeeId!)
        .toSet()
        .difference(presentIds);

    final pendingReqsCount = provider.allCompanyRequests
        .where((req) => req.status == 'Pending')
        .length;

    final startOfToday = DateTime(now.year, now.month, now.day);
    final missingCheckoutsCount = provider.allCompanyRecords
        .where((r) => r.checkOut == null && r.checkIn.isBefore(startOfToday))
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildCompanyHeader(context, provider, isDark),
        const SizedBox(height: 20),
        _buildCompanyMetricCards(
          context,
          provider,
          isDark,
          presentCount: presentIds.length,
          lateCount: lateIds.length,
          onLeaveCount: onLeaveIds.length,
        ),
        const SizedBox(height: 16),
        _buildCompanyQuickActionsStrip(context, provider, isDark, pendingReqsCount),
        const SizedBox(height: 20),
        _buildCompanyDashboardWidgets(
          context,
          provider,
          isDark,
          todayRecords: todayRecords,
          presentIds: presentIds,
          pendingReqsCount: pendingReqsCount,
          lateCount: lateIds.length,
          missingCheckoutsCount: missingCheckoutsCount,
        ),
        const SizedBox(height: 80),
      ],
    );
  }

  Widget _buildCompanyHeader(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final userName = provider.userName.split(' ').first;
    final now = DateTime.now();
    final dateStr = DateFormat('EEEE, MMM d, yyyy').format(now);

    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      runAlignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 12,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              provider.translate('attendance_management'),
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: isDark ? Colors.white : const Color(0xFF0A2342),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '${provider.translate('welcome_back')}, $userName!',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: isDark ? Colors.white60 : const Color(0xFF64748B),
              ),
            ),
          ],
        ),

        // Full capsule date pill with live green dot (Stitch Canvas)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E293B) : Colors.white,
            borderRadius: BorderRadius.circular(50),
            border: Border.all(
              color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              if (!isDark)
                BoxShadow(
                  color: const Color(0xFF0A2342).withValues(alpha: 0.04),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 9,
                height: 9,
                decoration: const BoxDecoration(
                  color: Color(0xFF10B981),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                dateStr,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white : const Color(0xFF0A2342),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCompanyMetricCards(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark, {
    required int presentCount,
    required int lateCount,
    required int onLeaveCount,
  }) {
    final totalEmployees = provider.employees.length;
    final presentPct = totalEmployees > 0 ? ((presentCount * 100) / totalEmployees).round() : 0;
    final latePct = presentCount > 0 ? ((lateCount * 100) / presentCount).round() : 0;

    final cards = [
      _buildStitchKpiCard(
        title: provider.translate('total_staff'),
        value: '$totalEmployees',
        icon: Icons.groups_outlined,
        accent: const Color(0xFF38BDF8),
        caption: provider.translate('home_today'),
        captionTinted: false,
        isDark: isDark,
      ),
      _buildStitchKpiCard(
        title: provider.translate('present_today'),
        value: '$presentCount',
        icon: Icons.check_circle_outline_rounded,
        accent: const Color(0xFF10B981),
        caption: provider
            .translate('home_of_total')
            .replaceAll('{present}', '$presentCount')
            .replaceAll('{total}', '$totalEmployees')
            .replaceAll('{pct}', '$presentPct'),
        captionTinted: true,
        isDark: isDark,
      ),
      _buildStitchKpiCard(
        title: provider.translate('home_late_arrivals'),
        value: '$lateCount',
        icon: Icons.schedule_rounded,
        accent: const Color(0xFFF59E0B),
        caption: provider.translate('home_pct_of_active').replaceAll('{pct}', '$latePct'),
        captionTinted: lateCount > 0,
        isDark: isDark,
      ),
      _buildStitchKpiCard(
        title: provider.translate('on_leave'),
        value: '$onLeaveCount',
        icon: Icons.beach_access_outlined,
        accent: const Color(0xFF8B5CF6),
        caption: provider.translate('home_today'),
        captionTinted: false,
        isDark: isDark,
      ),
    ];

    return LayoutBuilder(
      builder: (_, box) {
        if (box.maxWidth >= 1020) {
          return Row(
            children: [
              for (int i = 0; i < cards.length; i++) ...[
                Expanded(child: cards[i]),
                if (i < cards.length - 1) const SizedBox(width: 16),
              ],
            ],
          );
        } else if (box.maxWidth >= 640) {
          return Column(
            children: [
              Row(
                children: [
                  Expanded(child: cards[0]),
                  const SizedBox(width: 14),
                  Expanded(child: cards[1]),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(child: cards[2]),
                  const SizedBox(width: 14),
                  Expanded(child: cards[3]),
                ],
              ),
            ],
          );
        }
        return Column(
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              cards[i],
              if (i < cards.length - 1) const SizedBox(height: 12),
            ],
          ],
        );
      },
    );
  }

  Widget _buildStitchKpiCard({
    required String title,
    required String value,
    required IconData icon,
    required Color accent,
    required String caption,
    required bool captionTinted,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0A2342).withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, size: 20, color: accent),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.6,
                  color: isDark ? Colors.white : const Color(0xFF0A2342),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              Flexible(
                child: captionTinted
                    ? Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: isDark ? 0.2 : 0.12),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          caption,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF0A2342),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      )
                    : Text(
                        caption,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w500,
                          color: isDark ? Colors.white54 : const Color(0xFF64748B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompanyQuickActionsStrip(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
    int pendingReqsCount,
  ) {
    final actions = <(IconData, Color, String, int)>[
      if (provider.hasModule(AppModules.dailyReport))
        (Icons.summarize_outlined, const Color(0xFF00BFA5), provider.translate('daily_report'), 12),
      if (provider.hasModule(AppModules.approvals))
        (
          Icons.pending_actions_rounded,
          const Color(0xFFF59E0B),
          '${provider.translate('home_pending_approvals')} ($pendingReqsCount)',
          13,
        ),
      if (provider.hasModule(AppModules.employees))
        (Icons.badge_outlined, const Color(0xFF38BDF8), provider.translate('employees'), 19),
      if (provider.hasModule(AppModules.kpi))
        (Icons.insights_outlined, const Color(0xFF8B5CF6), provider.translate('kpi_dashboard'), 18),
      if (provider.hasModule(AppModules.periodicReport))
        (Icons.date_range_outlined, const Color(0xFF06B6D4), provider.translate('periodic_report'), 15),
    ];

    if (actions.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final (icon, color, label, tabIdx) in actions)
          InkWell(
            borderRadius: BorderRadius.circular(50),
            onTap: () => _navigateToTab(context, tabIdx),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(50),
                border: Border.all(
                  color: isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0),
                ),
                boxShadow: [
                  if (!isDark)
                    BoxShadow(
                      color: const Color(0xFF0A2342).withValues(alpha: 0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: color),
                  const SizedBox(width: 7),
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white : const Color(0xFF0A2342),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildCompanyDashboardWidgets(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark, {
    required List<dynamic> todayRecords,
    required Set<String> presentIds,
    required int pendingReqsCount,
    required int lateCount,
    required int missingCheckoutsCount,
  }) {
    final isWide = MediaQuery.of(context).size.width >= 1100;

    final leftCol = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AttendanceOverviewChart(),
        const SizedBox(height: 20),
        _buildRecentPunchesCard(context, provider, isDark, todayRecords),
      ],
    );

    final rightCol = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildNeedsAttentionCard(
          context,
          provider,
          isDark,
          pendingReqsCount: pendingReqsCount,
          lateCount: lateCount,
          missingCheckoutsCount: missingCheckoutsCount,
        ),
        const SizedBox(height: 20),
        _buildDepartmentPresenceCard(context, provider, isDark, presentIds),
      ],
    );

    if (isWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 7, child: leftCol),
          const SizedBox(width: 22),
          Expanded(flex: 5, child: rightCol),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        leftCol,
        const SizedBox(height: 20),
        rightCol,
      ],
    );
  }

  Widget _buildRecentPunchesCard(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
    List<dynamic> todayRecords,
  ) {
    final sorted = List<dynamic>.from(todayRecords)
      ..sort((a, b) => (b.checkIn as DateTime).compareTo(a.checkIn as DateTime));
    final recent = sorted.take(5).toList();
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0A2342).withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                provider.translate('home_recent_punches'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0A2342),
                ),
              ),
              if (provider.hasModule(AppModules.history))
                TextButton(
                  onPressed: () => _navigateToTab(context, 2),
                  child: Text(
                    provider.translate('home_view_all'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF00BFA5),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (recent.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text(
                  provider.translate('home_no_punches_today'),
                  style: TextStyle(
                    fontSize: 13,
                    color: isDark ? Colors.white54 : const Color(0xFF64748B),
                  ),
                ),
              ),
            )
          else
            for (int i = 0; i < recent.length; i++) ...[
              if (i > 0) Divider(height: 1, color: borderColor),
              Builder(
                builder: (_) {
                  final rec = recent[i];
                  final emp = provider.employees.where((e) => e.id == rec.employeeId).firstOrNull;
                  final name = emp?.name ?? (rec.employeeName?.toString() ?? 'Employee');
                  final dept = provider.structures
                          .where((s) => s.id == emp?.structureId)
                          .firstOrNull
                          ?.name ??
                      emp?.position ??
                      '';
                  final isLate = _isRecordLate(provider, rec);
                  final statusLbl = rec.checkOut != null
                      ? provider.translate('clocked_out')
                      : provider.translate('clocked_in');
                  final badgeColor = isLate ? const Color(0xFFF59E0B) : const Color(0xFF10B981);
                  final timeStr = DateFormat('HH:mm').format(rec.checkIn as DateTime);

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 18,
                          backgroundImage: emp != null ? getAvatarProvider(emp.avatarUrl) : null,
                          backgroundColor: const Color(0xFF00BFA5).withValues(alpha: 0.14),
                          child: (emp == null || getAvatarProvider(emp.avatarUrl) == null)
                              ? Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF00897B),
                                    fontSize: 13,
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                name,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: isDark ? Colors.white : const Color(0xFF0A2342),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              Text(
                                dept.isNotEmpty ? '$dept • $statusLbl' : statusLbl,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          timeStr,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF0A2342),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: isDark ? 0.2 : 0.12),
                            borderRadius: BorderRadius.circular(50),
                          ),
                          child: Text(
                            isLate ? provider.translate('home_late') : provider.translate('home_on_time'),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: isDark ? Colors.white : const Color(0xFF0A2342),
                            ),
                          ),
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
  }

  Widget _buildNeedsAttentionCard(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark, {
    required int pendingReqsCount,
    required int lateCount,
    required int missingCheckoutsCount,
  }) {
    final total = pendingReqsCount + lateCount + missingCheckoutsCount;
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);

    Widget buildAlertRow({
      required IconData icon,
      required Color color,
      required String title,
      required String subtitle,
      required VoidCallback onTap,
    }) {
      return InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 19, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0A2342),
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: isDark ? Colors.white54 : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: isDark ? Colors.white38 : const Color(0xFF94A3B8), size: 20),
            ],
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0A2342).withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                provider.translate('home_needs_attention'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0A2342),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                  color: (total > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981))
                      .withValues(alpha: isDark ? 0.2 : 0.12),
                  borderRadius: BorderRadius.circular(50),
                ),
                child: Text(
                  provider.translate('home_items_count').replaceAll('{count}', '$total'),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: total > 0 ? const Color(0xFFEF4444) : const Color(0xFF10B981),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (total == 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.verified_rounded, color: Color(0xFF10B981), size: 20),
                  const SizedBox(width: 8),
                  Text(
                    provider.translate('home_all_caught_up'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isDark ? Colors.white70 : const Color(0xFF0A2342),
                    ),
                  ),
                ],
              ),
            )
          else ...[
            if (pendingReqsCount > 0 && provider.hasModule(AppModules.approvals)) ...[
              buildAlertRow(
                icon: Icons.event_busy_rounded,
                color: const Color(0xFFF59E0B),
                title: provider.translate('home_pending_leave_reqs').replaceAll('{count}', '$pendingReqsCount'),
                subtitle: provider.translate('home_awaiting_hr'),
                onTap: () => _navigateToTab(context, 13),
              ),
              const SizedBox(height: 10),
            ],
            if (lateCount > 0 && provider.hasModule(AppModules.dailyReport)) ...[
              buildAlertRow(
                icon: Icons.alarm_rounded,
                color: const Color(0xFFEF4444),
                title: provider.translate('home_late_today').replaceAll('{count}', '$lateCount'),
                subtitle: provider.translate('home_grace_exceeded'),
                onTap: () => _navigateToTab(context, 12),
              ),
              const SizedBox(height: 10),
            ],
            if (missingCheckoutsCount > 0 && provider.hasModule(AppModules.dailyReport))
              buildAlertRow(
                icon: Icons.logout_rounded,
                color: const Color(0xFF8B5CF6),
                title: provider.translate('home_missing_checkouts').replaceAll('{count}', '$missingCheckoutsCount'),
                subtitle: provider.translate('home_from_prev_shift'),
                onTap: () => _navigateToTab(context, 12),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildDepartmentPresenceCard(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
    Set<String> presentIds,
  ) {
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFE2E8F0);
    final colors = [
      const Color(0xFF00BFA5),
      const Color(0xFF10B981),
      const Color(0xFF38BDF8),
      const Color(0xFF8B5CF6),
      const Color(0xFFF59E0B),
    ];

    final deptEntries = <(String, int, int)>[];
    for (final s in provider.structures) {
      final deptEmps = provider.employees.where((e) => e.structureId == s.id).toList();
      if (deptEmps.isEmpty) continue;
      final present = deptEmps.where((e) => presentIds.contains(e.id)).length;
      deptEntries.add((s.name, present, deptEmps.length));
    }
    deptEntries.sort((a, b) => b.$3.compareTo(a.$3));
    final topDepts = deptEntries.take(5).toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: borderColor),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0A2342).withValues(alpha: 0.04),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                provider.translate('home_dept_presence'),
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isDark ? Colors.white : const Color(0xFF0A2342),
                ),
              ),
              Text(
                provider.translate('home_today'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: isDark ? Colors.white54 : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (topDepts.isEmpty)
            const DepartmentAttendanceChart()
          else
            for (int i = 0; i < topDepts.length; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              Builder(
                builder: (_) {
                  final (name, present, total) = topDepts[i];
                  final ratio = total > 0 ? (present / total).clamp(0.0, 1.0) : 0.0;
                  final pct = (ratio * 100).round();
                  final barColor = colors[i % colors.length];

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: isDark ? Colors.white : const Color(0xFF0A2342),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '$present / $total ($pct%)',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: pct == 100
                                  ? const Color(0xFF10B981)
                                  : (isDark ? Colors.white60 : const Color(0xFF64748B)),
                              fontFeatures: const [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(50),
                        child: Container(
                          height: 8,
                          color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF1F5F9),
                          alignment: AlignmentDirectional.centerStart,
                          child: FractionallySizedBox(
                            widthFactor: ratio,
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(50),
                                gradient: i == 0
                                    ? const LinearGradient(colors: [Color(0xFF00E5CE), Color(0xFF00BFA5)])
                                    : null,
                                color: i == 0 ? null : barColor,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ],
        ],
      ),
    );
  }
}
