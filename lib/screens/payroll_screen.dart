import '../utils/app_snackbar.dart';
import 'dart:ui' show PointerDeviceKind;
import 'package:flutter/material.dart';
import '../utils/platform_helper.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:provider/provider.dart';
import '../providers/attendance_provider.dart';
import '../widgets/glass_container.dart';
import '../models/hr_models.dart';
import '../services/export_service.dart';
import '../widgets/payroll_adjustment_dialog.dart';
import '../widgets/neu_button.dart';
import '../widgets/payslip_dialog.dart';

class PayrollScreen extends StatefulWidget {
  const PayrollScreen({super.key});

  @override
  State<PayrollScreen> createState() => _PayrollScreenState();
}

class _PayrollScreenState extends State<PayrollScreen> {
  String? _selectedStructureId;
  String _selectedCurrencyFilter = 'all'; // 'all', 'USD', 'IQD'
  final ScrollController _tableHorizontalScrollController = ScrollController();
  final ScrollController _tableVerticalScrollController = ScrollController();

  @override
  void dispose() {
    _tableHorizontalScrollController.dispose();
    _tableVerticalScrollController.dispose();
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
    if (empStructureId.trim().toLowerCase() == targetStructureId.trim().toLowerCase()) {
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

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);

    // Dynamic calculations from Provider
    final hourlyRate = provider.hourlyRate;
    final totalEarnings = provider.monthlyEarnings;

    // Days worked count
    final daysWorked = provider.daysWorked;

    final incrementalSalary = provider.incrementalSalary;
    final salaryCalcByDay = provider.salaryCalcByDay;
    final overtimeValue = provider.overtimeValue;
    final overtimeHours = provider.overtimeHours;
    final attendanceDeficit = provider.attendanceDeficit;
    final penalties = provider.monthlyPenalties;
    
    final foodAllowance = provider.foodAllowance;
    final transportAllowance = provider.transportationAllowance;
    final otherAllowance = provider.otherAllowance;

    final currentReport = provider.currentEmployee != null
        ? provider.generatePayrollReport(provider.currentEmployee!, provider.selectedMonth)
        : null;
    final currentMonthlyAdditions = currentReport?.monthlyAdditions ?? 0.0;
    final currentMonthlyDeductions = currentReport?.monthlyDeductions ?? 0.0;
    final unpaidLeaveHours = currentReport?.unpaidLeaveHours ?? provider.unpaidLeaveHours;
    final unpaidLeaveDeduction = currentReport?.unpaidLeaveDeduction ?? provider.unpaidLeaveDeduction;

    final activeConfig = provider.currentEmployee != null 
        ? provider.getActiveSalaryConfig(provider.currentEmployee!, provider.selectedMonth)
        : null;
    final basicSalary = activeConfig?.basicSalary ?? 0.0;
    final workingHours = activeConfig?.workingHours ?? 0.0;
    final unpaidHourlyRate = ((basicSalary / 8.0) / 30.0);

    final numberFormat = NumberFormat('#,##0.00');
    final String currency = activeConfig?.currency ?? provider.currentEmployee?.salaryCurrency ?? 'USD';
    
    String formatAmount(double amount) {
      if (currency == 'USD') {
        return '\$${numberFormat.format(amount)}';
      } else {
        return '${NumberFormat('#,##0').format(amount)} $currency';
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);

    final currentUser = provider.currentEmployee;
    final bool isHrOrAdmin = currentUser != null && (
      currentUser.role == 'hr' ||
      currentUser.role == 'admin' ||
      currentUser.email == 'admin@company.com' ||
      currentUser.position.toLowerCase().contains('hr') ||
      provider.isHRManager
    );

    final pageBg = isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);
    final toolbarBg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final toolbarBorder = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final isClosed = provider.isMonthClosed(provider.selectedMonth);
    final statusColor =
        isClosed ? const Color(0xFFF59E0B) : const Color(0xFF10B981);

    Widget buildMonthStatusPill() {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: statusColor.withValues(alpha: isDark ? 0.16 : 0.11),
          borderRadius: BorderRadius.circular(50),
          border: Border.all(
            color: statusColor.withValues(alpha: 0.35),
            width: 0.9,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isClosed ? Icons.lock_rounded : Icons.lock_open_rounded,
              size: 12.5,
              color: statusColor,
            ),
            const SizedBox(width: 5),
            Text(
              provider.translate(isClosed ? 'pr_month_closed' : 'pr_month_open'),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: statusColor,
              ),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: pageBg,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Unified Controls Toolbar Card
            Padding(
              padding: const EdgeInsets.fromLTRB(20.0, 14.0, 20.0, 10.0),
              child: Container(
                decoration: BoxDecoration(
                  color: toolbarBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: toolbarBorder, width: 1),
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
                    if (constraints.maxWidth >= 920) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: Row(
                              children: [
                                Text(
                                  provider.translate('payroll_details'),
                                  style: TextStyle(
                                    color: textColor,
                                    fontSize: 19,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.4,
                                  ),
                                ),
                                const SizedBox(width: 10),
                                buildMonthStatusPill(),
                                if (isHrOrAdmin) ...[
                                  const SizedBox(width: 14),
                                  _buildStructureFilter(context, provider),
                                ],
                                const Spacer(),
                                _buildMonthSelector(context, provider),
                                const Spacer(),
                                if (isHrOrAdmin) ...[
                                  _buildCloseMonthButton(context, provider),
                                  const SizedBox(width: 10),
                                ],
                                _buildExportButton(context, provider),
                              ],
                            ),
                          ),
                          if (isHrOrAdmin) ...[
                            Divider(height: 1, thickness: 1, color: toolbarBorder),
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 9, 16, 9),
                              child: Row(
                                children: [
                                  _buildAdjustmentButtons(context, provider),
                                  const Spacer(),
                                  _buildCurrencyFilter(context, provider),
                                ],
                              ),
                            ),
                          ],
                        ],
                      );
                    }
                    return Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      provider.translate('payroll_details'),
                                      style: TextStyle(
                                        color: textColor,
                                        fontSize: 18,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: -0.3,
                                      ),
                                    ),
                                    buildMonthStatusPill(),
                                  ],
                                ),
                              ),
                              _buildExportButton(context, provider),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Center(
                            child: _buildMonthSelector(context, provider),
                          ),
                          if (isHrOrAdmin) ...[
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              alignment: WrapAlignment.center,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                _buildCloseMonthButton(context, provider),
                                _buildStructureFilter(context, provider),
                                _buildCurrencyFilter(context, provider),
                                _buildAdjustmentButtons(context, provider),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),

            Expanded(
              child: isWebOrDesktopLayout(context)
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(20.0, 0, 20.0, 16.0),
                      child: _buildWebPayrollTable(context, provider),
                    )
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Main Earnings Card
                            GlassContainer(
                      child: Column(
                        children: [
                          Text(
                            provider.translate('est_earnings'),
                            style: TextStyle(
                              color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.6)),
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          SizedBox(height: 8),
                          Text(
                            formatAmount(totalEarnings),
                            style: TextStyle(
                              color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
                              fontSize: 38,
                              fontWeight: FontWeight.bold,
                              letterSpacing: -1,
                            ),
                          ),
                          SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(
                                    0xFF2EBD96,
                                  ).withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: const Color(
                                      0xFF2EBD96,
                                    ).withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Text(
                                  '${provider.translate('rate_label')}: ${formatAmount(hourlyRate)}/hr',
                                  style: TextStyle(
                                    color: Color(0xFF2EBD96),
                                    fontSize: 12,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    SizedBox(height: 24),

                    // Salary Config Row
                    Row(
                      children: [
                        Expanded(
                          child: GlassContainer(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  provider.translate('basic_salary'),
                                  style: TextStyle(
                                    color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.5)),
                                    fontSize: 12,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  formatAmount(basicSalary),
                                  style: TextStyle(
                                    color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          child: GlassContainer(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  provider.translate('working_hours'),
                                  style: TextStyle(
                                    color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.5)),
                                    fontSize: 12,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  '${workingHours.toStringAsFixed(1)} ${provider.translate('unit_hrs')}',
                                  style: TextStyle(
                                    color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (provider.hasInsurance) ...[
                      SizedBox(height: 16),
                      GlassContainer(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: const Color(0xFF5B9BFF).withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFF5B9BFF).withValues(alpha: 0.3)),
                              ),
                              child: const Icon(Icons.shield_outlined, color: Color(0xFF5B9BFF), size: 22),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        provider.translate('social_insurance_title'),
                                        style: TextStyle(
                                          color: textColor,
                                          fontWeight: FontWeight.bold,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF10B981).withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(20),
                                        ),
                                        child: Text(
                                          provider.translate('insurance_active_badge'),
                                          style: const TextStyle(
                                            color: Color(0xFF10B981),
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${provider.translate('insurance_salary_label')}: ${formatAmount(provider.insuranceSalary)}',
                                    style: TextStyle(
                                      color: textColor.withValues(alpha: 0.6),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '5%: -${formatAmount(provider.insuranceEmployee)}',
                                  style: const TextStyle(
                                    color: Color(0xFFFF5C5C),
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '12%: ${formatAmount(provider.insuranceCompany)}',
                                  style: const TextStyle(
                                    color: Color(0xFF00E5CE),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                    SizedBox(height: 16),

                    // Hours Summary Row (2 columns)
                    Row(
                      children: [
                        Expanded(
                          child: GlassContainer(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  provider.translate('incremental_salary'),
                                  style: TextStyle(
                                    color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.5)),
                                    fontSize: 12,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  formatAmount(incrementalSalary),
                                  style: TextStyle(
                                    color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        SizedBox(width: 16),
                        Expanded(
                          child: GlassContainer(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  provider.translate('days_active'),
                                  style: TextStyle(
                                    color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.5)),
                                    fontSize: 12,
                                  ),
                                ),
                                SizedBox(height: 4),
                                Text(
                                  '$daysWorked ${provider.translate('unit_days')}',
                                  style: TextStyle(
                                    color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 24),

                    // Earnings Breakdown List
                    Text(
                      provider.translate('breakdown'),
                      style: TextStyle(
                        color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.7)),
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 12),
                    GlassContainer(
                      padding: EdgeInsets.zero,
                      child: Column(
                        children: [
                          _buildBreakdownRow(context, 
                            label: provider.translate('salary_by_day'),
                            details: provider.translate('days_active_count').replaceAll('{count}', daysWorked.toString()),
                            amount: formatAmount(salaryCalcByDay),
                            color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
                          ),
                          Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                          _buildBreakdownRow(context, 
                            label: provider.translate('overtime'),
                            details:
                                '${overtimeHours.toStringAsFixed(1)} ${provider.translate('unit_hrs')} @ ${formatAmount(hourlyRate)}/${provider.translate('unit_hrs')}',
                            amount:
                                formatAmount(overtimeValue),
                            color: const Color(0xFF00FF87),
                          ),
                          if (foodAllowance > 0) ...[
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('food_allowance'),
                              details: provider.translate('monthly_food_allowance'),
                              amount: '+${formatAmount(foodAllowance)}',
                              color: const Color(0xFF00FF87),
                            ),
                          ],
                          if (transportAllowance > 0) ...[
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('transportation_allowance'),
                              details: provider.translate('monthly_transportation_allowance'),
                              amount: '+${formatAmount(transportAllowance)}',
                              color: const Color(0xFF00FF87),
                            ),
                          ],
                          if (otherAllowance > 0) ...[
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('other_allowance'),
                              details: provider.translate('monthly_other_allowance'),
                              amount: '+${formatAmount(otherAllowance)}',
                              color: const Color(0xFF00FF87),
                            ),
                          ],
                          if (currentMonthlyAdditions > 0) ...[
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('additions_bonuses_desc'),
                              details: provider.translate('approved_monthly_additions'),
                              amount: '+${formatAmount(currentMonthlyAdditions)}',
                              color: const Color(0xFF10B981),
                            ),
                          ],
                          if (currentMonthlyDeductions > 0) ...[
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('loans_deductions_desc'),
                              details: provider.translate('approved_monthly_deductions'),
                              amount: '-${formatAmount(currentMonthlyDeductions)}',
                              color: const Color(0xFFFF5C5C),
                            ),
                          ],
                          if (attendanceDeficit > 0) ...[
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('attendance_deficit'),
                              details: '${provider.attendanceDeficitHours.toStringAsFixed(1)} ${provider.translate('unit_hrs')} @ ${formatAmount(hourlyRate)}/${provider.translate('unit_hrs')}',
                              amount: '-${formatAmount(attendanceDeficit)}',
                              color: const Color(0xFFFF5C5C),
                            ),
                          ],
                          if (penalties > 0) ...[
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('attendance_penalties'),
                              details: '${provider.translate('delay_early_exit_penalties')} (${NumberFormat('#,##0').format(penalties)} IQD)',
                              amount: currency == 'USD' 
                                  ? '-${formatAmount(penalties / 1500.0)}'
                                  : '-${formatAmount(penalties)}',
                              color: const Color(0xFFFF5C5C),
                            ),
                          ],
                          if (unpaidLeaveDeduction > 0) ...[
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('unpaid_leave_deduction'),
                              details: '${unpaidLeaveHours.toStringAsFixed(1)} ${provider.translate('unit_hrs')} @ ${formatAmount(unpaidHourlyRate)}/${provider.translate('unit_hrs')}',
                              amount: '-${formatAmount(unpaidLeaveDeduction)}',
                              color: const Color(0xFFFF5C5C),
                            ),
                          ],
                          if (provider.hasInsurance) ...[
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('insurance_deduction_5'),
                              details: '${provider.translate('insurance_salary_label')}: ${formatAmount(provider.insuranceSalary)} (${provider.translate('insurance_5_desc')})',
                              amount: '-${formatAmount(provider.insuranceEmployee)}',
                              color: const Color(0xFFFF5C5C),
                            ),
                            Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                            _buildBreakdownRow(context, 
                              label: provider.translate('insurance_company_12'),
                              details: provider.translate('insurance_company_note'),
                              amount: formatAmount(provider.insuranceCompany),
                              color: const Color(0xFF00E5CE),
                            ),
                          ],
                          Divider(color: (Theme.of(context).brightness == Brightness.dark ? Colors.white10 : Colors.black12), height: 1),
                          Container(
                            color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.04)),
                            child: _buildBreakdownRow(context, 
                              label: provider.translate('gross_earnings'),
                              details: provider.translate('tax_note'),
                              amount: formatAmount(totalEarnings),
                              color: const Color(0xFF2EBD96),
                              isBold: true,
                            ),
                          ),
                        ],
                      ),
                    ),

                    if (currentReport != null) ...[
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          icon: const Icon(Icons.receipt_long_rounded),
                          label: Text(
                            provider.translate('view_payslip'),
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                          ),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            backgroundColor: const Color(0xFF102B94),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            elevation: 2,
                          ),
                          onPressed: () {
                            final structName = provider.structures
                                .cast<OrgStructure?>()
                                .firstWhere(
                                  (s) => s?.id == currentReport.employee.structureId,
                                  orElse: () => null,
                                )
                                ?.name;
                            final grpName = provider.groups
                                .cast<EmployeeGroup?>()
                                .firstWhere(
                                  (g) => g?.id == currentReport.employee.groupId,
                                  orElse: () => null,
                                )
                                ?.name;
                            showPayslipDialog(
                              context: context,
                              report: currentReport,
                              month: provider.selectedMonth,
                              structureName: structName,
                              groupName: grpName,
                            );
                          },
                        ),
                      ),
                    ],

                      const SizedBox(height: 120),
                    ],
                  ),
                ),
              ),
      ),
    ],
  ),
),
);
}

  Widget _buildWebPayrollTable(BuildContext context, AttendanceProvider provider) {
    List<CompanyEmployee> visibleEmployees = [];
    final currentUser = provider.currentEmployee;
    final bool isHrOrAdmin = currentUser != null && (
      currentUser.role == 'hr' ||
      currentUser.role == 'admin' ||
      currentUser.email == 'admin@company.com' ||
      currentUser.position.toLowerCase().contains('hr') ||
      provider.isHRManager
    );

    if (currentUser != null) {
      if (isHrOrAdmin) {
        visibleEmployees = provider.employees;
      } else if (currentUser.role == 'supervisor') {
        visibleEmployees = [currentUser, ...provider.getSubordinates(currentUser)];
      } else {
        visibleEmployees = [currentUser];
      }
    }

    final payrollEmployees = visibleEmployees
        .where((emp) =>
            emp.isActiveInMonth(provider.selectedMonth) &&
            (emp.basicSalary > 0 || emp.salaryHistory.isNotEmpty))
        .toList();
    final activeVisibleEmployees = visibleEmployees
        .where((emp) => emp.isActiveInMonth(provider.selectedMonth))
        .toList();
    final allPayrollEmployees =
        payrollEmployees.isNotEmpty ? payrollEmployees : activeVisibleEmployees;
    final effectiveStructureId = isHrOrAdmin ? _selectedStructureId : null;
    final targetEmployees = allPayrollEmployees
        .where((emp) => _matchesStructure(emp.structureId, effectiveStructureId, provider.structures))
        .toList();
    final allReports = targetEmployees
        .map((emp) => provider.generatePayrollReport(emp, provider.selectedMonth))
        .toList();
    final reports = _selectedCurrencyFilter == 'all'
        ? allReports
        : allReports
            .where((r) =>
                (r.currency.trim().isNotEmpty
                        ? r.currency.trim().toUpperCase()
                        : 'USD') ==
                _selectedCurrencyFilter.toUpperCase())
            .toList();

    if (reports.isEmpty) {
      final selectedStruct = provider.structures
          .where((s) => s.id == effectiveStructureId)
          .firstOrNull;
      final structName = selectedStruct?.name;

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 48.0),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                structName != null ? Icons.apartment_rounded : Icons.monetization_on_outlined,
                size: 48,
                color: (Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.3),
              ),
              const SizedBox(height: 12),
              Text(
                structName != null
                    ? provider.translate('no_payroll_records_for').replaceAll('{name}', structName)
                    : provider.translate('no_payroll_records_title'),
                style: TextStyle(
                  color: (Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black),
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                structName != null
                    ? provider.translate('no_payroll_desc_structure').replaceAll('{name}', structName)
                    : provider.translate('no_payroll_desc_general'),
                style: TextStyle(
                  color: (Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.5),
                  fontSize: 13,
                ),
              ),
              if (structName != null) ...[
                const SizedBox(height: 16),
                NeuButton(
                  onPressed: () => setState(() => _selectedStructureId = null),
                  icon: const Icon(Icons.clear_all_rounded, size: 16),
                  label: provider.translate('show_all_branches'),
                  variant: NeuButtonVariant.primary,
                  height: 38,
                  fontSize: 13,
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final numberFormat = NumberFormat('#,##0.00');

    String formatEmpAmount(double amount, String currency) {
      if (currency == 'USD') {
        return '\$${numberFormat.format(amount)}';
      } else {
        return '${NumberFormat('#,##0').format(amount)} $currency';
      }
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0A2342);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.08)
        : const Color(0xFFE2E8F0);
    final cardSurface = isDark ? const Color(0xFF141E30) : Colors.white;
    final mutedColor = isDark ? Colors.white24 : const Color(0xFFCBD5E1);
    final tealAccent =
        isDark ? const Color(0xFF00F0D8) : const Color(0xFF00897B);

    final double totalUnpaidLeaveValue = reports.fold(0.0, (sum, r) => sum + r.unpaidLeaveDeduction);
    final double totalMonthlyAdditions = reports.fold(0.0, (sum, r) => sum + r.monthlyAdditions);
    final double totalAllAllowances = reports.fold(
      0.0,
      (sum, r) =>
          sum +
          r.foodAllowance +
          r.transportationAllowance +
          r.otherAllowance,
    );
    final double totalInsurance5 = reports.fold(0.0, (sum, r) => sum + r.insuranceEmployee);
    final double totalPenalties = reports.fold(0.0, (sum, r) => sum + r.monthlyPenalties);

    const List<double> colWidths = [
      245.0, // 0: Employee (+ ID + Position + Resigned badge)
      120.0, // 1: Basic Salary
      120.0, // 2: Salary by Day
      95.0,  // 3: Days Worked
      95.0,  // 4: Working Hrs
      95.0,  // 5: Overtime Hrs
      115.0, // 6: Overtime Val
      95.0,  // 7: Deficit Hrs
      115.0, // 8: Deficit Val
      105.0, // 9: Unpaid Leave Hrs
      115.0, // 10: Unpaid Leave Val
      110.0, // 11: Food Allow
      110.0, // 12: Trans Allow
      110.0, // 13: Other Allow
      115.0, // 14: Ins Salary
      105.0, // 15: Ins 5%
      105.0, // 16: Ins 12%
      110.0, // 17: Additions
      105.0, // 18: Penalties
      110.0, // 19: Other Deduct
      125.0, // 20: Gross Salary
      120.0, // 21: Deductions
      135.0, // 22: Net Earnings
      165.0, // 23: Actions
    ];
    final double totalTableWidth = colWidths.reduce((a, b) => a + b);

    double spanWidth(int from, int to) {
      double s = 0;
      for (int i = from; i <= to; i++) {
        s += colWidths[i];
      }
      return s;
    }

    Widget buildSuperHeaderCell(double width, String label, Color accent) {
      return SizedBox(
        width: width,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Container(
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: label.isEmpty
                  ? Colors.transparent
                  : accent.withValues(alpha: isDark ? 0.14 : 0.08),
              borderRadius: BorderRadius.circular(50),
            ),
            child: label.isEmpty
                ? const SizedBox.shrink()
                : Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.2,
                      color: accent,
                    ),
                  ),
          ),
        ),
      );
    }

    Widget buildHeaderCell(int index, String label, {Color? color}) {
      return SizedBox(
        width: colWidths[index],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color ?? (isDark ? Colors.white70 : const Color(0xFF475569)),
              fontWeight: FontWeight.w700,
              fontSize: 11.5,
            ),
          ),
        ),
      );
    }

    Widget buildDataTextCell(
      int index,
      String text, {
      Color? color,
      FontWeight fontWeight = FontWeight.w600,
      double fontSize = 12,
      bool isZero = false,
    }) {
      return SizedBox(
        width: colWidths[index],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            isZero ? '—' : text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isZero ? mutedColor : (color ?? textColor),
              fontWeight: isZero ? FontWeight.w500 : fontWeight,
              fontSize: fontSize,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }

    Widget buildTotalTextCell(int index, String text, {Color? color, bool isBold = false}) {
      return SizedBox(
        width: colWidths[index],
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: color ?? textColor,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
              fontSize: isBold ? 13 : 12,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      );
    }

    Widget buildPrimaryKpiCard({
      required String label,
      required String value,
      required IconData icon,
      required Color accent,
    }) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
                        color: textColor,
                        fontSize: 16.5,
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

    Widget buildSecondaryChip(String label, String value, Color accent, bool active) {
      final muted = isDark ? Colors.white38 : const Color(0xFF94A3B8);
      return Expanded(
        child: Row(
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: active ? accent : muted.withValues(alpha: 0.45),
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
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      value,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: active ? accent : muted,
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

    Widget buildRow(int rowIndex, PayrollReport r) {
      final empInitial = r.employee.name.trim().isNotEmpty
          ? String.fromCharCode(r.employee.name.trim().runes.first).toUpperCase()
          : '?';
      return _PayrollTableRow(
        key: ValueKey(r.employee.id),
        index: rowIndex,
        isDark: isDark,
        child: Row(
          children: [
            // 0: Employee (+ #ID + Position + Resigned badge)
            SizedBox(
              width: colWidths[0],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: tealAccent.withValues(alpha: isDark ? 0.16 : 0.12),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        empInitial,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: tealAccent,
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  r.employee.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: textColor,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 5),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF2E65FF).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: Text(
                                    '#${r.employee.id}',
                                    style: const TextStyle(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF2E65FF),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              if (r.employee.position.trim().isNotEmpty)
                                Flexible(
                                  child: Text(
                                    r.employee.position,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: isDark ? Colors.white54 : const Color(0xFF64748B),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              if (r.employee.hasEndDate) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF59E0B).withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(50),
                                  ),
                                  child: Text(
                                    provider
                                        .translate('resigned_on')
                                        .replaceAll('{date}', r.employee.endDate ?? ''),
                                    style: const TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFFD97706),
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // 1: Basic Salary
            buildDataTextCell(1, formatEmpAmount(r.basicSalary, r.currency), isZero: r.basicSalary == 0),
            // 2: Salary by Day
            buildDataTextCell(2, formatEmpAmount(r.salaryCalcByDay, r.currency), color: const Color(0xFF2E65FF), isZero: r.salaryCalcByDay == 0),
            // 3: Days Worked
            buildDataTextCell(3, '${r.daysWorked} ${provider.translate('unit_days')}', fontWeight: FontWeight.w700, isZero: r.daysWorked == 0),
            // 4: Working Hrs
            buildDataTextCell(4, '${r.workingHours.toStringAsFixed(1)} ${provider.translate('unit_hrs')}', isZero: r.workingHours == 0),
            // 5: Overtime Hrs
            buildDataTextCell(5, '${r.overtimeHours.toStringAsFixed(1)} ${provider.translate('unit_hrs')}', color: const Color(0xFF059669), isZero: r.overtimeHours == 0),
            // 6: Overtime Val
            buildDataTextCell(6, formatEmpAmount(r.overtimeValue, r.currency), color: const Color(0xFF059669), fontWeight: FontWeight.w700, isZero: r.overtimeValue == 0),
            // 7: Deficit Hrs
            buildDataTextCell(7, '${r.attendanceDeficitHours.toStringAsFixed(1)} ${provider.translate('unit_hrs')}', color: const Color(0xFFEF4444), isZero: r.attendanceDeficitHours == 0),
            // 8: Deficit Val
            buildDataTextCell(8, formatEmpAmount(r.attendanceDeficit, r.currency), color: const Color(0xFFEF4444), isZero: r.attendanceDeficit == 0),
            // 9: Unpaid Leave Hrs
            buildDataTextCell(9, '${r.unpaidLeaveHours.toStringAsFixed(1)} ${provider.translate('unit_hrs')}', color: const Color(0xFFF59E0B), isZero: r.unpaidLeaveHours == 0),
            // 10: Unpaid Leave Val
            buildDataTextCell(10, formatEmpAmount(r.unpaidLeaveDeduction, r.currency), color: const Color(0xFFF59E0B), isZero: r.unpaidLeaveDeduction == 0),
            // 11: Food Allow
            buildDataTextCell(11, formatEmpAmount(r.foodAllowance, r.currency), isZero: r.foodAllowance == 0),
            // 12: Trans Allow
            buildDataTextCell(12, formatEmpAmount(r.transportationAllowance, r.currency), isZero: r.transportationAllowance == 0),
            // 13: Other Allow
            buildDataTextCell(13, formatEmpAmount(r.otherAllowance, r.currency), isZero: r.otherAllowance == 0),
            // 14: Ins Salary
            buildDataTextCell(
              14,
              r.hasInsurance ? formatEmpAmount(r.insuranceSalary, r.currency) : '-',
              color: const Color(0xFF2E65FF),
              isZero: !r.hasInsurance,
            ),
            // 15: Ins 5%
            buildDataTextCell(
              15,
              r.hasInsurance ? '-${formatEmpAmount(r.insuranceEmployee, r.currency)}' : '-',
              color: const Color(0xFFEF4444),
              isZero: !r.hasInsurance,
            ),
            // 16: Ins 12%
            buildDataTextCell(
              16,
              r.hasInsurance ? formatEmpAmount(r.insuranceCompany, r.currency) : '-',
              color: tealAccent,
              isZero: !r.hasInsurance,
            ),
            // 17: Additions
            buildDataTextCell(17, formatEmpAmount(r.monthlyAdditions, r.currency), color: const Color(0xFF10B981), fontWeight: FontWeight.w700, isZero: r.monthlyAdditions == 0),
            // 18: Penalties
            buildDataTextCell(18, formatEmpAmount(r.monthlyPenalties, r.currency), color: const Color(0xFFEF4444), isZero: r.monthlyPenalties == 0),
            // 19: Other Deduct
            buildDataTextCell(19, formatEmpAmount(r.monthlyDeductions, r.currency), color: const Color(0xFFE11D48), fontWeight: FontWeight.w700, isZero: r.monthlyDeductions == 0),
            // 20: Gross Salary
            buildDataTextCell(20, formatEmpAmount(r.incrementalSalary, r.currency), color: tealAccent, fontWeight: FontWeight.w700, isZero: r.incrementalSalary == 0),
            // 21: Deductions
            buildDataTextCell(21, formatEmpAmount(r.decrementalSalary, r.currency), color: const Color(0xFFEF4444), fontWeight: FontWeight.w700, isZero: r.decrementalSalary == 0),
            // 22: Net Earnings
            buildDataTextCell(
              22,
              formatEmpAmount(r.netEarnings, r.currency),
              color: isDark ? const Color(0xFF00F0D8) : const Color(0xFF00796B),
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
            // 23: Actions (all 4 inline buttons preserved!)
            SizedBox(
              width: colWidths[23],
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (isHrOrAdmin) ...[
                      Tooltip(
                        message: provider.translate('add_addition_for').replaceAll('{name}', r.employee.name),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(50),
                            onTap: () => showPayrollAdjustmentDialog(
                              context: context,
                              employee: r.employee,
                              initialType: 'addition',
                              initialMonth: provider.selectedMonth,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFF00BFA5).withValues(alpha: isDark ? 0.16 : 0.12),
                                border: Border.all(
                                  color: const Color(0xFF00BFA5).withValues(alpha: 0.35),
                                  width: 1,
                                ),
                              ),
                              child: Icon(Icons.add_rounded, color: tealAccent, size: 15),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: provider.translate('add_deduction_for').replaceAll('{name}', r.employee.name),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(50),
                            onTap: () => showPayrollAdjustmentDialog(
                              context: context,
                              employee: r.employee,
                              initialType: 'deduction',
                              initialMonth: provider.selectedMonth,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: const Color(0xFFEF4444).withValues(alpha: isDark ? 0.16 : 0.12),
                                border: Border.all(
                                  color: const Color(0xFFEF4444).withValues(alpha: 0.35),
                                  width: 1,
                                ),
                              ),
                              child: const Icon(Icons.remove_rounded, color: Color(0xFFEF4444), size: 15),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: provider.translate('view_adjustments_for').replaceAll('{name}', r.employee.name),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(50),
                            onTap: () => showManageAdjustmentsDialog(
                              context: context,
                              targetMonth: provider.selectedMonth,
                              filterEmployee: r.employee,
                            ),
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: isDark ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFF1F5F9),
                                border: Border.all(color: borderColor, width: 1),
                              ),
                              child: Icon(Icons.receipt_long_outlined, color: isDark ? Colors.white70 : const Color(0xFF475569), size: 15),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Tooltip(
                      message: provider.translate('view_payslip'),
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(50),
                          onTap: () {
                            final structName = provider.structures
                                .cast<OrgStructure?>()
                                .firstWhere((s) => s?.id == r.employee.structureId, orElse: () => null)
                                ?.name;
                            final grpName = provider.groups
                                .cast<EmployeeGroup?>()
                                .firstWhere((g) => g?.id == r.employee.groupId, orElse: () => null)
                                ?.name;
                            showPayslipDialog(
                              context: context,
                              report: r,
                              month: provider.selectedMonth,
                              structureName: structName,
                              groupName: grpName,
                            );
                          },
                          child: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: const Color(0xFF2E65FF).withValues(alpha: isDark ? 0.18 : 0.12),
                              border: Border.all(
                                color: const Color(0xFF2E65FF).withValues(alpha: 0.35),
                                width: 1,
                              ),
                            ),
                            child: const Icon(Icons.badge_outlined, color: Color(0xFF2E65FF), size: 15),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Group reports by currency so USD and IQD totals NEVER mix!
    final Map<String, List<PayrollReport>> groupedByCurrency = {};
    for (final r in reports) {
      final cur = r.currency.trim().isNotEmpty
          ? r.currency.trim().toUpperCase()
          : 'USD';
      groupedByCurrency.putIfAbsent(cur, () => []).add(r);
    }
    final currencyEntries = groupedByCurrency.entries.toList();

    String formatMultiCurrency(double Function(List<PayrollReport>) selector) {
      if (currencyEntries.isEmpty) return formatEmpAmount(0, 'USD');
      return currencyEntries
          .map((e) => formatEmpAmount(selector(e.value), e.key))
          .join('\n');
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Two-Tier Compact KPI Summary Strip (split cleanly by currency!)
        LayoutBuilder(
          builder: (context, kpiConstraints) {
            if (kpiConstraints.maxWidth >= 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: buildPrimaryKpiCard(
                          label: provider.translate('total_payroll_payout'),
                          value: formatMultiCurrency(
                            (list) => list.fold(0.0, (s, r) => s + r.netEarnings),
                          ),
                          icon: Icons.account_balance_wallet_outlined,
                          accent: tealAccent,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: buildPrimaryKpiCard(
                          label: provider.translate('employees'),
                          value: currencyEntries.length > 1
                              ? currencyEntries
                                  .map((e) => '${e.value.length} ${e.key}')
                                  .join('  •  ')
                              : '${reports.length}',
                          icon: Icons.groups_outlined,
                          accent: const Color(0xFF2E65FF),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: buildPrimaryKpiCard(
                          label: provider.translate('overtime'),
                          value: formatMultiCurrency(
                            (list) => list.fold(0.0, (s, r) => s + r.overtimeValue),
                          ),
                          icon: Icons.more_time_rounded,
                          accent: const Color(0xFF10B981),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: buildPrimaryKpiCard(
                          label: provider.translate('deductions'),
                          value: formatMultiCurrency(
                            (list) => list.fold(0.0, (s, r) => s + r.decrementalSalary),
                          ),
                          icon: Icons.trending_down_rounded,
                          accent: const Color(0xFFEF4444),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF162032) : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: borderColor, width: 1),
                    ),
                    child: Row(
                      children: [
                        buildSecondaryChip(
                          provider.translate('pr_allowances_total'),
                          formatMultiCurrency(
                            (list) => list.fold(
                              0.0,
                              (s, r) =>
                                  s +
                                  r.foodAllowance +
                                  r.transportationAllowance +
                                  r.otherAllowance,
                            ),
                          ),
                          const Color(0xFF2E65FF),
                          totalAllAllowances > 0,
                        ),
                        Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 10), color: borderColor),
                        buildSecondaryChip(
                          provider.translate('additions'),
                          formatMultiCurrency(
                            (list) => list.fold(0.0, (s, r) => s + r.monthlyAdditions),
                          ),
                          const Color(0xFF10B981),
                          totalMonthlyAdditions > 0,
                        ),
                        Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 10), color: borderColor),
                        buildSecondaryChip(
                          provider.translate('unpaid_leave'),
                          formatMultiCurrency(
                            (list) => list.fold(0.0, (s, r) => s + r.unpaidLeaveDeduction),
                          ),
                          const Color(0xFFF59E0B),
                          totalUnpaidLeaveValue > 0,
                        ),
                        Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 10), color: borderColor),
                        buildSecondaryChip(
                          provider.translate('ins_5_short'),
                          formatMultiCurrency(
                            (list) => list.fold(0.0, (s, r) => s + r.insuranceEmployee),
                          ),
                          const Color(0xFFEF4444),
                          totalInsurance5 > 0,
                        ),
                        Container(width: 1, height: 22, margin: const EdgeInsets.symmetric(horizontal: 10), color: borderColor),
                        buildSecondaryChip(
                          provider.translate('penalties'),
                          formatMultiCurrency(
                            (list) => list.fold(0.0, (s, r) => s + r.monthlyPenalties),
                          ),
                          const Color(0xFFE11D48),
                          totalPenalties > 0,
                        ),
                      ],
                    ),
                  ),
                ],
              );
            }
            return const SizedBox.shrink();
          },
        ),
        const SizedBox(height: 12),

        // 24-Column Full-Width Payroll Table
        Expanded(
          child: Container(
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
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final double tableHeight = constraints.maxHeight.isFinite
                      ? constraints.maxHeight
                      : 560.0;

                  return ScrollConfiguration(
                    behavior: ScrollConfiguration.of(context).copyWith(
                      dragDevices: {
                        PointerDeviceKind.touch,
                        PointerDeviceKind.mouse,
                        PointerDeviceKind.trackpad,
                        PointerDeviceKind.stylus,
                        PointerDeviceKind.invertedStylus,
                      },
                    ),
                    child: Scrollbar(
                      controller: _tableHorizontalScrollController,
                      thumbVisibility: true,
                      trackVisibility: true,
                      thickness: 8,
                      radius: const Radius.circular(4),
                      notificationPredicate: (notification) => notification.depth == 0,
                      child: SingleChildScrollView(
                        controller: _tableHorizontalScrollController,
                        scrollDirection: Axis.horizontal,
                        physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                        child: SizedBox(
                          width: totalTableWidth,
                          height: tableHeight,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // 0. GROUPED SUPER-HEADERS (makes scanning 24 columns effortless!)
                              Container(
                                height: 30,
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                                  border: Border(
                                    bottom: BorderSide(color: borderColor, width: 0.8),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    buildSuperHeaderCell(colWidths[0], '', tealAccent),
                                    buildSuperHeaderCell(spanWidth(1, 4), provider.translate('pr_grp_salary_time'), const Color(0xFF2E65FF)),
                                    buildSuperHeaderCell(spanWidth(5, 6), provider.translate('overtime'), const Color(0xFF059669)),
                                    buildSuperHeaderCell(spanWidth(7, 8), provider.translate('deficit'), const Color(0xFFEF4444)),
                                    buildSuperHeaderCell(spanWidth(9, 10), provider.translate('unpaid_leave'), const Color(0xFFF59E0B)),
                                    buildSuperHeaderCell(spanWidth(11, 13), provider.translate('pr_grp_allowances'), const Color(0xFF2E65FF)),
                                    buildSuperHeaderCell(spanWidth(14, 16), provider.translate('pr_grp_insurance'), tealAccent),
                                    buildSuperHeaderCell(spanWidth(17, 19), provider.translate('pr_grp_adjustments'), const Color(0xFFE11D48)),
                                    buildSuperHeaderCell(spanWidth(20, 22), provider.translate('pr_grp_totals'), isDark ? const Color(0xFF00F0D8) : const Color(0xFF00796B)),
                                    buildSuperHeaderCell(colWidths[23], '', tealAccent),
                                  ],
                                ),
                              ),

                              // 1. LOCKED HEADER (Sticky at top, no vertical dividers!)
                              Container(
                                height: 42,
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9),
                                  border: Border(
                                    bottom: BorderSide(color: borderColor, width: 1.2),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    buildHeaderCell(0, provider.translate('employee')),
                                    buildHeaderCell(1, provider.translate('basic_salary')),
                                    buildHeaderCell(2, provider.translate('salary_by_day'), color: const Color(0xFF2E65FF)),
                                    buildHeaderCell(3, provider.translate('days_worked')),
                                    buildHeaderCell(4, provider.translate('working_hrs')),
                                    buildHeaderCell(5, provider.translate('overtime_hrs'), color: const Color(0xFF059669)),
                                    buildHeaderCell(6, provider.translate('overtime_val'), color: const Color(0xFF059669)),
                                    buildHeaderCell(7, provider.translate('deficit_hrs'), color: const Color(0xFFEF4444)),
                                    buildHeaderCell(8, provider.translate('deficit_val'), color: const Color(0xFFEF4444)),
                                    buildHeaderCell(9, provider.translate('unpaid_leave_hrs'), color: const Color(0xFFF59E0B)),
                                    buildHeaderCell(10, provider.translate('unpaid_leave_val'), color: const Color(0xFFF59E0B)),
                                    buildHeaderCell(11, provider.translate('food_allow_short'), color: const Color(0xFF2E65FF)),
                                    buildHeaderCell(12, provider.translate('trans_allow_short'), color: const Color(0xFF2E65FF)),
                                    buildHeaderCell(13, provider.translate('other_allow_short'), color: const Color(0xFF2E65FF)),
                                    buildHeaderCell(14, provider.translate('ins_salary_short'), color: const Color(0xFF2E65FF)),
                                    buildHeaderCell(15, provider.translate('ins_5_short'), color: const Color(0xFFEF4444)),
                                    buildHeaderCell(16, provider.translate('ins_12_short'), color: tealAccent),
                                    buildHeaderCell(17, provider.translate('additions'), color: const Color(0xFF10B981)),
                                    buildHeaderCell(18, provider.translate('penalties'), color: const Color(0xFFEF4444)),
                                    buildHeaderCell(19, provider.translate('other_deduct'), color: const Color(0xFFE11D48)),
                                    buildHeaderCell(20, provider.translate('gross_salary'), color: tealAccent),
                                    buildHeaderCell(21, provider.translate('deductions'), color: const Color(0xFFEF4444)),
                                    buildHeaderCell(22, provider.translate('net_earnings'), color: isDark ? const Color(0xFF00F0D8) : const Color(0xFF00796B)),
                                    buildHeaderCell(23, provider.translate('actions')),
                                  ],
                                ),
                              ),

                              // 2. SCROLLABLE BODY
                              Expanded(
                                child: Scrollbar(
                                  controller: _tableVerticalScrollController,
                                  thumbVisibility: true,
                                  trackVisibility: true,
                                  thickness: 8,
                                  radius: const Radius.circular(4),
                                  notificationPredicate: (notification) => notification.depth == 0,
                                  child: SingleChildScrollView(
                                    controller: _tableVerticalScrollController,
                                    scrollDirection: Axis.vertical,
                                    physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                                    child: Column(
                                      children: [
                                        for (int i = 0; i < reports.length; i++)
                                          buildRow(i, reports[i]),
                                      ],
                                    ),
                                  ),
                                ),
                              ),

                              // 3. LOCKED TOTAL SUMMARY ROW(S) — one row PER currency so USD & IQD never mix!
                              for (int cIdx = 0; cIdx < currencyEntries.length; cIdx++)
                                () {
                                  final cur = currencyEntries[cIdx].key;
                                  final list = currencyEntries[cIdx].value;
                                  final cBasic = list.fold(0.0, (s, r) => s + r.basicSalary);
                                  final cByDay = list.fold(0.0, (s, r) => s + r.salaryCalcByDay);
                                  final cDays = list.fold(0, (s, r) => s + r.daysWorked);
                                  final cWorkH = list.fold(0.0, (s, r) => s + r.workingHours);
                                  final cOtH = list.fold(0.0, (s, r) => s + r.overtimeHours);
                                  final cOtV = list.fold(0.0, (s, r) => s + r.overtimeValue);
                                  final cDefH = list.fold(0.0, (s, r) => s + r.attendanceDeficitHours);
                                  final cDefV = list.fold(0.0, (s, r) => s + r.attendanceDeficit);
                                  final cUnpH = list.fold(0.0, (s, r) => s + r.unpaidLeaveHours);
                                  final cUnpV = list.fold(0.0, (s, r) => s + r.unpaidLeaveDeduction);
                                  final cFood = list.fold(0.0, (s, r) => s + r.foodAllowance);
                                  final cTrans = list.fold(0.0, (s, r) => s + r.transportationAllowance);
                                  final cOther = list.fold(0.0, (s, r) => s + r.otherAllowance);
                                  final cInsSal = list.where((r) => r.hasInsurance).fold(0.0, (s, r) => s + r.insuranceSalary);
                                  final cIns5 = list.fold(0.0, (s, r) => s + r.insuranceEmployee);
                                  final cIns12 = list.fold(0.0, (s, r) => s + r.insuranceCompany);
                                  final cAdd = list.fold(0.0, (s, r) => s + r.monthlyAdditions);
                                  final cPen = list.fold(0.0, (s, r) => s + r.monthlyPenalties);
                                  final cDed = list.fold(0.0, (s, r) => s + r.monthlyDeductions);
                                  final cGross = list.fold(0.0, (s, r) => s + r.incrementalSalary);
                                  final cTotDed = list.fold(0.0, (s, r) => s + r.decrementalSalary);
                                  final cNet = list.fold(0.0, (s, r) => s + r.netEarnings);

                                  final isIqd = cur == 'IQD';
                                  final rowBg = isIqd
                                      ? (isDark ? const Color(0xFF172554) : const Color(0xFFEFF6FF))
                                      : (isDark ? const Color(0xFF0E3A3C) : const Color(0xFFE6FCF8));
                                  final topBorderColor = isIqd
                                      ? const Color(0xFF2E65FF).withValues(alpha: 0.4)
                                      : tealAccent.withValues(alpha: 0.45);

                                  return Container(
                                    height: currencyEntries.length > 1 ? 42 : 50,
                                    decoration: BoxDecoration(
                                      color: rowBg,
                                      border: Border(
                                        top: BorderSide(
                                          color: topBorderColor,
                                          width: cIdx == 0 ? 1.5 : 0.8,
                                        ),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        buildTotalTextCell(
                                          0,
                                          provider
                                              .translate('pr_total_currency')
                                              .replaceAll('{cur}', cur),
                                          isBold: true,
                                          color: isIqd
                                              ? (isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8))
                                              : textColor,
                                        ),
                                        buildTotalTextCell(1, formatEmpAmount(cBasic, cur)),
                                        buildTotalTextCell(2, formatEmpAmount(cByDay, cur), color: const Color(0xFF2E65FF)),
                                        buildTotalTextCell(3, '$cDays ${provider.translate('unit_days')}'),
                                        buildTotalTextCell(4, '${cWorkH.toStringAsFixed(1)} ${provider.translate('unit_hrs')}'),
                                        buildTotalTextCell(5, '${cOtH.toStringAsFixed(1)} ${provider.translate('unit_hrs')}', color: const Color(0xFF059669)),
                                        buildTotalTextCell(6, formatEmpAmount(cOtV, cur), color: const Color(0xFF059669)),
                                        buildTotalTextCell(7, '${cDefH.toStringAsFixed(1)} ${provider.translate('unit_hrs')}', color: const Color(0xFFEF4444)),
                                        buildTotalTextCell(8, formatEmpAmount(cDefV, cur), color: const Color(0xFFEF4444)),
                                        buildTotalTextCell(9, '${cUnpH.toStringAsFixed(1)} ${provider.translate('unit_hrs')}', color: const Color(0xFFF59E0B)),
                                        buildTotalTextCell(10, formatEmpAmount(cUnpV, cur), color: const Color(0xFFF59E0B)),
                                        buildTotalTextCell(11, formatEmpAmount(cFood, cur)),
                                        buildTotalTextCell(12, formatEmpAmount(cTrans, cur)),
                                        buildTotalTextCell(13, formatEmpAmount(cOther, cur)),
                                        buildTotalTextCell(14, formatEmpAmount(cInsSal, cur), color: const Color(0xFF2E65FF)),
                                        buildTotalTextCell(15, '-${formatEmpAmount(cIns5, cur)}', color: const Color(0xFFEF4444)),
                                        buildTotalTextCell(16, formatEmpAmount(cIns12, cur), color: tealAccent),
                                        buildTotalTextCell(17, formatEmpAmount(cAdd, cur), color: const Color(0xFF10B981)),
                                        buildTotalTextCell(18, formatEmpAmount(cPen, cur), color: const Color(0xFFEF4444)),
                                        buildTotalTextCell(19, formatEmpAmount(cDed, cur), color: const Color(0xFFE11D48)),
                                        buildTotalTextCell(20, formatEmpAmount(cGross, cur), color: tealAccent),
                                        buildTotalTextCell(21, formatEmpAmount(cTotDed, cur), color: const Color(0xFFEF4444)),
                                        buildTotalTextCell(
                                          22,
                                          formatEmpAmount(cNet, cur),
                                          color: isIqd
                                              ? (isDark ? const Color(0xFF93C5FD) : const Color(0xFF1D4ED8))
                                              : (isDark ? const Color(0xFF00F0D8) : const Color(0xFF00695C)),
                                          isBold: true,
                                        ),
                                        SizedBox(width: colWidths[23]),
                                      ],
                                    ),
                                  );
                                }(),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildMonthSelector(BuildContext context, AttendanceProvider provider) {
    final monthName = provider.translate('month_${provider.selectedMonth.month}');
    final monthStr = '$monthName ${provider.selectedMonth.year}';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF0A2342);
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : const Color(0xFFE2E8F0);
    final isRtl = Directionality.of(context) == TextDirection.rtl;

    return Container(
      height: 40,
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
                final current = provider.selectedMonth;
                provider.setSelectedMonth(DateTime(current.year, current.month - 1));
              },
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 0.8),
                ),
                child: Icon(
                  isRtl ? Icons.chevron_right_rounded : Icons.chevron_left_rounded,
                  size: 19,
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
                  size: 15,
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
                final current = provider.selectedMonth;
                provider.setSelectedMonth(DateTime(current.year, current.month + 1));
              },
              child: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: borderColor, width: 0.8),
                ),
                child: Icon(
                  isRtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                  size: 19,
                  color: textColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }


  Widget _buildCloseMonthButton(BuildContext context, AttendanceProvider provider) {
    final isClosed = provider.isMonthClosed(provider.selectedMonth);
    if (!isClosed) {
      return NeuButton(
        onPressed: () => _showCloseMonthDialog(context, provider),
        variant: NeuButtonVariant.primary,
        height: 38,
        fontSize: 12.5,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        icon: const Icon(Icons.lock_clock_rounded, size: 15),
        label: provider.translate('close_month'),
      );
    } else {
      return NeuButton(
        onPressed: () => _showReopenMonthDialog(context, provider),
        variant: NeuButtonVariant.warning,
        height: 38,
        fontSize: 12.5,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        icon: const Icon(Icons.lock_open_rounded, size: 15),
        label: provider.translate('reopen_month'),
      );
    }
  }

  Future<void> _showCloseMonthDialog(BuildContext context, AttendanceProvider provider) async {
    final ym = DateFormat('yyyy-MM').format(provider.selectedMonth);
    final monthName = provider.translate('month_${provider.selectedMonth.month}');
    final monthStr = '$monthName ${provider.selectedMonth.year}';
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // 1. Calculate pre-closing checks
    final pendingRequests = provider.allCompanyRequests.where((req) {
      if (req.status != 'Pending Supervisor' && req.status != 'Pending HR') return false;
      final clean = req.date.split(' - ').first.trim();
      final d = DateTime.tryParse(clean);
      if (d == null) return false;
      return DateFormat('yyyy-MM').format(d) == ym;
    }).toList();

    final openPunches = provider.allCompanyRecords.where((r) {
      if (r.checkOut != null) return false;
      return DateFormat('yyyy-MM').format(r.checkIn) == ym;
    }).toList();

    // Calculate total net payroll grouped cleanly by currency (never mix USD & IQD!)
    final activeMonthEmployees = provider.employees
        .where((emp) => emp.isActiveInMonth(provider.selectedMonth))
        .toList();
    final payoutByCurrency = <String, double>{};
    for (var emp in activeMonthEmployees) {
      final rep = provider.generatePayrollReport(emp, provider.selectedMonth, bypassSnapshot: true);
      final cur = rep.currency.trim().isNotEmpty ? rep.currency.trim().toUpperCase() : 'USD';
      payoutByCurrency[cur] = (payoutByCurrency[cur] ?? 0.0) + rep.netEarnings;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFF10B981).withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_outline_rounded, color: Color(0xFF10B981), size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${provider.translate('confirm_close_month_title')} ($monthStr)',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    provider.translate('confirm_close_month_desc'),
                    style: TextStyle(
                      fontSize: 13,
                      color: isDark ? Colors.white70 : const Color(0xFF64748B),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Summary Card
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              provider.translate('total_payroll_payout'),
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white70 : const Color(0xFF64748B),
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: payoutByCurrency.isEmpty
                                  ? const [
                                      Text(
                                        '\$0.00',
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF10B981),
                                        ),
                                      ),
                                    ]
                                  : payoutByCurrency.entries.map((e) {
                                      final formatted = e.key == 'USD'
                                          ? '\$${NumberFormat('#,##0.00').format(e.value)}'
                                          : '${NumberFormat('#,##0').format(e.value)} ${e.key}';
                                      return Text(
                                        formatted,
                                        style: const TextStyle(
                                          fontSize: 15.5,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF10B981),
                                        ),
                                      );
                                    }).toList(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              provider.translate('employees'),
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.white70 : const Color(0xFF64748B),
                              ),
                            ),
                            Text(
                              '${activeMonthEmployees.length}',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: isDark ? Colors.white : const Color(0xFF1E293B),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Checklist item: Pending Requests
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: pendingRequests.isEmpty
                          ? const Color(0xFF10B981).withValues(alpha: 0.1)
                          : const Color(0xFFEF4444).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: pendingRequests.isEmpty
                            ? const Color(0xFF10B981).withValues(alpha: 0.3)
                            : const Color(0xFFEF4444).withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          pendingRequests.isEmpty ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                          color: pendingRequests.isEmpty ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            pendingRequests.isEmpty
                                ? provider.translate('no_pending_requests')
                                : provider.translate('pending_requests_warning').replaceAll('{count}', '${pendingRequests.length}'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: pendingRequests.isEmpty
                                  ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
                                  : (isDark ? const Color(0xFFF87171) : const Color(0xFFB91C1C)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),

                  // Checklist item: Open Punches
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: openPunches.isEmpty
                          ? const Color(0xFF10B981).withValues(alpha: 0.1)
                          : const Color(0xFFF59E0B).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: openPunches.isEmpty
                            ? const Color(0xFF10B981).withValues(alpha: 0.3)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          openPunches.isEmpty ? Icons.check_circle_rounded : Icons.warning_amber_rounded,
                          color: openPunches.isEmpty ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            openPunches.isEmpty
                                ? provider.translate('all_punches_completed')
                                : provider.translate('open_punches_warning').replaceAll('{count}', '${openPunches.length}'),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: openPunches.isEmpty
                                  ? (isDark ? const Color(0xFF34D399) : const Color(0xFF047857))
                                  : (isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                provider.translate('cancel'),
                style: TextStyle(
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
            ),
            NeuButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              variant: NeuButtonVariant.primary,
              height: 40,
              icon: const Icon(Icons.lock_rounded, size: 16),
              label: provider.translate('lock_period_btn'),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      final success = await provider.closeMonth(
        month: provider.selectedMonth,
        closedBy: provider.currentEmployee?.name ?? 'HR Manager',
        closedByEmail: provider.currentEmployee?.email,
      );
      if (context.mounted && success) {
        AppSnackBar.success(
          context,
          provider.translate('month_closed_success'),
        );
      }
    }
  }

  Future<void> _showReopenMonthDialog(BuildContext context, AttendanceProvider provider) async {
    final monthName = provider.translate('month_${provider.selectedMonth.month}');
    final monthStr = '$monthName ${provider.selectedMonth.year}';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final reasonController = TextEditingController();
    String? errorText;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            return AlertDialog(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
              title: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.lock_open_rounded, color: Color(0xFFF59E0B), size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      '${provider.translate('confirm_reopen_month_title')} ($monthStr)',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF1E293B),
                      ),
                    ),
                  ),
                ],
              ),
              content: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      provider.translate('confirm_reopen_month_desc'),
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.white70 : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: reasonController,
                      maxLines: 3,
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: provider.translate('reopen_reason_hint'),
                        hintStyle: TextStyle(
                          color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
                          fontSize: 13,
                        ),
                        errorText: errorText,
                        filled: true,
                        fillColor: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0),
                          ),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: Color(0xFFF59E0B), width: 1.5),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(ctx).pop(false),
                  child: Text(
                    provider.translate('cancel'),
                    style: TextStyle(
                      color: isDark ? Colors.white60 : const Color(0xFF64748B),
                    ),
                  ),
                ),
                NeuButton(
                  onPressed: () {
                    if (reasonController.text.trim().isEmpty) {
                      setState(() {
                        errorText = provider.translate('reopen_reason_required');
                      });
                      return;
                    }
                    Navigator.of(ctx).pop(true);
                  },
                  variant: NeuButtonVariant.warning,
                  height: 40,
                  icon: const Icon(Icons.lock_open_rounded, size: 16),
                  label: provider.translate('unlock_period_btn'),
                ),
              ],
            );
          },
        );
      },
    );

    if (confirmed == true && reasonController.text.trim().isNotEmpty) {
      final success = await provider.reopenMonth(
        month: provider.selectedMonth,
        reopenedBy: provider.currentEmployee?.name ?? 'HR Manager',
        reason: reasonController.text.trim(),
      );
      if (context.mounted && success) {
        AppSnackBar.success(
          context,
          provider.translate('month_reopened_success'),
        );
      }
    }
  }

  Widget _buildExportButton(BuildContext context, AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? Colors.white : const Color(0xFF1E293B);

    return Theme(
      data: Theme.of(context).copyWith(
        hoverColor: isDark ? Colors.white10 : Colors.black12,
      ),
      child: PopupMenuButton<String>(
        tooltip: provider.translate('export_payroll'),
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
        ),
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        elevation: 10,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(50),
            gradient: const LinearGradient(
              colors: [Color(0xFFFF4B4B), Color(0xFFE11D48)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFEF4444).withValues(alpha: 0.3),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.file_download_outlined,
                color: Colors.white,
                size: 17,
              ),
              const SizedBox(width: 6),
              Text(
                provider.translate('pr_export_btn'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
        onSelected: (String value) async {
          final currentUser = provider.currentEmployee;
          final bool isHrOrAdmin = currentUser != null && (
            currentUser.role == 'hr' ||
            currentUser.role == 'admin' ||
            currentUser.email == 'admin@company.com' ||
            currentUser.position.toLowerCase().contains('hr') ||
            provider.isHRManager
          );
          List<CompanyEmployee> visibleEmployees = [];
          if (currentUser != null) {
            if (isHrOrAdmin) {
              visibleEmployees = provider.employees;
            } else if (currentUser.role == 'supervisor') {
              visibleEmployees = [currentUser, ...provider.getSubordinates(currentUser)];
            } else {
              visibleEmployees = [currentUser];
            }
          }
          final payrollEmployees = visibleEmployees
              .where((emp) =>
                  emp.isActiveInMonth(provider.selectedMonth) &&
                  (emp.basicSalary > 0 || emp.salaryHistory.isNotEmpty))
              .toList();
          final activeVisibleEmployees = visibleEmployees
              .where((emp) => emp.isActiveInMonth(provider.selectedMonth))
              .toList();
          final allPayrollEmployees =
              payrollEmployees.isNotEmpty ? payrollEmployees : activeVisibleEmployees;
          final effectiveStructureId = isHrOrAdmin ? _selectedStructureId : null;
          final targetEmployees = allPayrollEmployees
              .where((emp) => _matchesStructure(emp.structureId, effectiveStructureId, provider.structures))
              .toList();
          final allReports = targetEmployees
              .map((emp) => provider.generatePayrollReport(emp, provider.selectedMonth))
              .toList();
          final reports = _selectedCurrencyFilter == 'all'
              ? allReports
              : allReports
                  .where((r) =>
                      (r.currency.trim().isNotEmpty
                              ? r.currency.trim().toUpperCase()
                              : 'USD') ==
                      _selectedCurrencyFilter.toUpperCase())
                  .toList();
          if (reports.isEmpty) {
            AppSnackBar.warning(
              context,
              provider.translate('no_payroll_export'),
            );
            return;
          }
          try {
            if (value == 'excel') {
              await ExportService.exportPayrollToExcel(
                reports,
                provider.selectedMonth,
                provider.companyProfile,
              );
            } else if (value == 'pdf') {
              await ExportService.exportPayrollToPdf(
                reports,
                provider.selectedMonth,
                provider.companyProfile,
                provider.currentLanguage,
              );
            } else if (value == 'pdf_usd') {
              final usdOnly = allReports
                  .where((r) => r.currency.trim().toUpperCase() == 'USD')
                  .toList();
              if (usdOnly.isEmpty) {
                AppSnackBar.warning(context, provider.translate('no_payroll_export'));
                return;
              }
              await ExportService.exportPayrollToPdf(
                usdOnly,
                provider.selectedMonth,
                provider.companyProfile,
                provider.currentLanguage,
              );
            } else if (value == 'pdf_iqd') {
              final iqdOnly = allReports
                  .where((r) => r.currency.trim().toUpperCase() == 'IQD')
                  .toList();
              if (iqdOnly.isEmpty) {
                AppSnackBar.warning(context, provider.translate('no_payroll_export'));
                return;
              }
              await ExportService.exportPayrollToPdf(
                iqdOnly,
                provider.selectedMonth,
                provider.companyProfile,
                provider.currentLanguage,
              );
            } else if (value == 'all_payslips') {
              await ExportService.exportAllPayslipsToPdf(
                reports: reports,
                month: provider.selectedMonth,
                profile: provider.companyProfile,
                structures: provider.structures,
                groups: provider.groups,
                languageCode: provider.currentLanguage,
              );
            }
            if (context.mounted) {
              AppSnackBar.success(
                context,
                value == 'all_payslips'
                    ? provider.translate('all_payslips_downloaded')
                    : provider.translate('export_success'),
              );
            }
          } catch (e) {
            if (context.mounted) {
              AppSnackBar.error(
                context,
                '${provider.translate('export_failed')}$e',
              );
            }
          }
        },
        itemBuilder: (BuildContext context) => <PopupMenuEntry<String>>[
          PopupMenuItem<String>(
            value: 'excel',
            child: Row(
              children: [
                const Icon(
                  Icons.table_chart_outlined,
                  size: 18,
                  color: Color(0xFF00E5CE),
                ),
                const SizedBox(width: 10),
                Text(
                  provider.translate('pr_export_excel_all'),
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'pdf',
            child: Row(
              children: [
                const Icon(
                  Icons.picture_as_pdf_outlined,
                  size: 18,
                  color: Color(0xFFFF4B4B),
                ),
                const SizedBox(width: 10),
                Text(
                  provider.translate('pr_export_pdf_all'),
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'pdf_usd',
            child: Row(
              children: [
                const Icon(
                  Icons.attach_money_rounded,
                  size: 18,
                  color: Color(0xFF10B981),
                ),
                const SizedBox(width: 10),
                Text(
                  provider.translate('pr_export_pdf_cur').replaceAll('{cur}', 'USD'),
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'pdf_iqd',
            child: Row(
              children: [
                const Icon(
                  Icons.payments_outlined,
                  size: 18,
                  color: Color(0xFF2E65FF),
                ),
                const SizedBox(width: 10),
                Text(
                  provider.translate('pr_export_pdf_cur').replaceAll('{cur}', 'IQD'),
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          PopupMenuItem<String>(
            value: 'all_payslips',
            child: Row(
              children: [
                const Icon(
                  Icons.receipt_long_outlined,
                  size: 18,
                  color: Color(0xFF5B9BFF),
                ),
                const SizedBox(width: 10),
                Text(
                  provider.translate('all_payslips'),
                  style: TextStyle(
                    color: textColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBreakdownRow(BuildContext context, {
    required String label,
    required String details,
    required String amount,
    required Color color,
    bool isBold = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 14.0),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  color: isBold ? color : ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black)),
                  fontSize: 14,
                  fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
                ),
              ),
              SizedBox(height: 2),
              Text(
                details,
                style: TextStyle(
                  color: ((Theme.of(context).textTheme.bodyLarge?.color ?? Colors.black).withValues(alpha: 0.5)),
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          Text(
            amount,
            style: TextStyle(
              color: color,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAdjustmentButtons(BuildContext context, AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final targetMonthStr = DateFormat('yyyy-MM').format(provider.selectedMonth);
    final isClosed = provider.isMonthClosed(provider.selectedMonth);
    final count = provider.payrollAdjustments.where((adj) {
      return adj.month == targetMonthStr ||
          (adj.date.length >= 7 && adj.date.substring(0, 7) == targetMonthStr);
    }).length;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        // Manage / View adjustments button (Sleek pill matching reference)
        Tooltip(
          message: '${provider.translate('manage_monthly_adjustments')} ($count)',
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: () => showManageAdjustmentsDialog(
                context: context,
                targetMonth: provider.selectedMonth,
              ),
              borderRadius: BorderRadius.circular(50),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                height: 38,
                padding: const EdgeInsets.symmetric(horizontal: 14),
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
                      color: isDark ? Colors.black38 : const Color(0xFF0D2275).withValues(alpha: 0.08),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.tune_rounded,
                      size: 15,
                      color: isDark ? const Color(0xFF00F0D8) : const Color(0xFF102B94),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      provider.translate('adjustments'),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: isDark ? const Color(0xFF00F0D8) : const Color(0xFF102B94),
                        letterSpacing: 0.2,
                      ),
                    ),
                    if (count > 0) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFF1E3DB8), Color(0xFF122684)],
                          ),
                          borderRadius: BorderRadius.circular(50),
                        ),
                        child: Text(
                          '$count',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),

        // + Addition Button
        Tooltip(
          message: isClosed
              ? provider.translate('cannot_modify_closed_month')
              : provider.translate('add_bonus_addition'),
          child: NeuButton(
            onPressed: isClosed
                ? () {
                    AppSnackBar.warning(
                      context,
                      provider.translate('cannot_modify_closed_month'),
                    );
                  }
                : () => showPayrollAdjustmentDialog(
                    context: context,
                    initialType: 'addition',
                    initialMonth: provider.selectedMonth,
                  ),
            icon: const Icon(Icons.add_circle_outline_rounded, size: 15),
            label: provider.translate('addition'),
            variant: isClosed ? NeuButtonVariant.whitePill : NeuButtonVariant.primary,
            height: 38,
            fontSize: 12.5,
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
        ),

        // - Deduction Button
        Tooltip(
          message: isClosed
              ? provider.translate('cannot_modify_closed_month')
              : provider.translate('add_loan_deduction'),
          child: NeuButton(
            onPressed: isClosed
                ? () {
                    AppSnackBar.warning(
                      context,
                      provider.translate('cannot_modify_closed_month'),
                    );
                  }
                : () => showPayrollAdjustmentDialog(
                    context: context,
                    initialType: 'deduction',
                    initialMonth: provider.selectedMonth,
                  ),
            icon: const Icon(Icons.remove_circle_outline_rounded, size: 15),
            label: provider.translate('deduction'),
            variant: isClosed ? NeuButtonVariant.whitePill : NeuButtonVariant.danger,
            height: 38,
            fontSize: 12.5,
            padding: const EdgeInsets.symmetric(horizontal: 14),
          ),
        ),
      ],
    );
  }

  Widget _buildCurrencyFilter(BuildContext context, AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? Colors.white.withValues(alpha: 0.1)
        : const Color(0xFFE2E8F0);
    final options = <({String id, String label})>[
      (id: 'all', label: provider.translate('pr_currency_all')),
      (id: 'USD', label: provider.translate('pr_currency_usd')),
      (id: 'IQD', label: provider.translate('pr_currency_iqd')),
    ];

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(50),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: options.map((opt) {
          final isActive = _selectedCurrencyFilter == opt.id;
          final activeBg = opt.id == 'IQD'
              ? const Color(0xFF2E65FF)
              : null;
          return InkWell(
            borderRadius: BorderRadius.circular(50),
            onTap: () => setState(() => _selectedCurrencyFilter = opt.id),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                gradient: isActive && opt.id != 'IQD'
                    ? LinearGradient(
                        colors: isDark
                            ? const [Color(0xFF00F0D8), Color(0xFF00CBB4)]
                            : const [Color(0xFF00E5CE), Color(0xFF00BFA5)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                color: isActive ? activeBg : Colors.transparent,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Text(
                opt.label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: isActive
                      ? (opt.id == 'IQD'
                          ? Colors.white
                          : const Color(0xFF0A2342))
                      : (isDark ? Colors.white60 : const Color(0xFF475569)),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildStructureFilter(BuildContext context, AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? const Color(0xFF00F0D8) : const Color(0xFF102B94);
    final structures = provider.structures;
    final isFiltered = _selectedStructureId != null && _selectedStructureId != 'all';

    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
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
          color: isFiltered
              ? const Color(0xFF00E5CE)
              : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: isFiltered
                ? const Color(0xFF00E5CE).withValues(alpha: 0.25)
                : (isDark ? Colors.black38 : const Color(0xFF0D2275).withValues(alpha: 0.08)),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: (isFiltered && structures.any((s) => s.id == _selectedStructureId))
              ? _selectedStructureId
              : 'all',
          icon: Icon(Icons.arrow_drop_down, size: 20, color: textColor),
          dropdownColor: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          style: TextStyle(
            color: textColor,
            fontSize: 13,
            fontWeight: FontWeight.w700,
          ),
          items: [
            DropdownMenuItem<String>(
              value: 'all',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.business_outlined,
                    size: 16,
                    color: !isFiltered
                        ? const Color(0xFF00E5CE)
                        : (isDark ? Colors.white60 : Colors.black54),
                  ),
                  const SizedBox(width: 8),
                  Text(provider.translate('all_branches_offices')),
                ],
              ),
            ),
            ...structures.map((s) {
              final count = provider.employees
                  .where((e) =>
                      e.isActiveInMonth(provider.selectedMonth) &&
                      _matchesStructure(e.structureId, s.id, structures))
                  .length;
              return DropdownMenuItem<String>(
                value: s.id,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.apartment_rounded,
                      size: 16,
                      color: _selectedStructureId == s.id
                          ? const Color(0xFF00E5CE)
                          : (isDark ? Colors.white60 : Colors.black54),
                    ),
                    const SizedBox(width: 8),
                    Text(s.name),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                      decoration: BoxDecoration(
                        color: isDark ? Colors.white10 : Colors.black.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(50),
                      ),
                      child: Text(
                        '$count',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: isDark ? Colors.white70 : Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
          onChanged: (val) {
            setState(() {
              _selectedStructureId = (val == 'all') ? null : val;
            });
          },
        ),
      ),
    );
  }
}

class _PayrollTableRow extends StatefulWidget {
  final int index;
  final bool isDark;
  final Widget child;

  const _PayrollTableRow({
    super.key,
    required this.index,
    required this.isDark,
    required this.child,
  });

  @override
  State<_PayrollTableRow> createState() => _PayrollTableRowState();
}

class _PayrollTableRowState extends State<_PayrollTableRow> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    Color bg;
    if (_isHovered) {
      bg = widget.isDark
          ? const Color(0xFF1E2D45)
          : const Color(0xFFECFEFA);
    } else if (widget.index.isEven) {
      bg = widget.isDark ? const Color(0xFF141E30) : Colors.white;
    } else {
      bg = widget.isDark ? const Color(0xFF172235) : const Color(0xFFF8FAFC);
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          color: bg,
          border: Border(
            bottom: BorderSide(
              color: widget.isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : const Color(0xFFE2E8F0),
              width: 1,
            ),
          ),
        ),
        child: widget.child,
      ),
    );
  }
}
