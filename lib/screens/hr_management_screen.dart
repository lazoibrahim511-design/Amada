import 'package:flutter/material.dart';
import '../models/company_license.dart';
import '../utils/platform_helper.dart';

import 'hr_management_screen_mobile.dart';
import 'hr_management_screen_web.dart';

enum HrTab {
  structures,
  shifts,
  groups,
  employees,
  systemUsers,
  approvals,
  holidays,
  locations,
  payroll,
  dailyReport,
  periodicReport,
  employeeInfoReport,
  kpiDashboard,
  device,
}

String moduleKeyForHrTab(HrTab tab) {
  switch (tab) {
    case HrTab.structures:
      return AppModules.structures;
    case HrTab.shifts:
      return AppModules.shifts;
    case HrTab.groups:
      return AppModules.groups;
    case HrTab.employees:
      return AppModules.employees;
    case HrTab.systemUsers:
      return AppModules.userManagement;
    case HrTab.approvals:
      return AppModules.approvals;
    case HrTab.holidays:
      return AppModules.holidays;
    case HrTab.locations:
      return AppModules.locations;
    case HrTab.payroll:
      return AppModules.payroll;
    case HrTab.dailyReport:
      return AppModules.dailyReport;
    case HrTab.periodicReport:
      return AppModules.periodicReport;
    case HrTab.employeeInfoReport:
      return AppModules.employeeInfoReport;
    case HrTab.kpiDashboard:
      return AppModules.kpi;
    case HrTab.device:
      return AppModules.device;
  }
}

class HrManagementScreen extends StatelessWidget {
  final HrTab? initialTab;
  final HrTab? selectedTab;
  final ValueChanged<HrTab>? onTabChanged;
  final bool isEmbedded;

  const HrManagementScreen({
    super.key,
    this.initialTab,
    this.selectedTab,
    this.onTabChanged,
    this.isEmbedded = false,
  });

  @override
  Widget build(BuildContext context) {
    if (isWebOrDesktopLayout(context)) {
      return HrManagementScreenWeb(
        initialTab: initialTab,
        selectedTab: selectedTab,
        onTabChanged: onTabChanged,
        isEmbedded: isEmbedded,
      );
    } else {
      return HrManagementScreenMobile(
        initialTab: initialTab,
        selectedTab: selectedTab,
        onTabChanged: onTabChanged,
        isEmbedded: isEmbedded,
      );
    }
  }
}
