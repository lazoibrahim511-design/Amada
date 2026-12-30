import '../utils/app_snackbar.dart';
import '../models/company_license.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../utils/platform_helper.dart';
import 'home_screen.dart';
import 'history_screen.dart';
import 'payroll_screen.dart';
import 'requests_screen.dart';
import 'clock_screen.dart';
import 'hr_management_screen.dart';
import 'profile_screen.dart';
import 'user_management_screen.dart';
import 'dart:ui';
import 'package:provider/provider.dart';
import '../providers/attendance_provider.dart';
import 'chat_list_screen.dart';
import '../widgets/web_notifications_dialog.dart';
import '../widgets/company_settings_dialog.dart';
import 'super_admin_screen.dart';
import 'ai_assistant_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  final int initialTab;
  const MainNavigationScreen({super.key, this.initialTab = 0});

  @override
  State<MainNavigationScreen> createState() => MainNavigationScreenState();
}

class MainNavigationScreenState extends State<MainNavigationScreen> {
  late int _selectedIndex;
  HrTab _activeHrTab = HrTab.structures;
  late final PageController _pageController;
  bool _isPageAnimating = false;

  // Let's create an list of pages. We can add a Clock tab that is a dedicated view,
  // or we can reuse/navigate as required.
  // The pages corresponding to tabs: Home, Clock, History, Payroll, Requests.
  // Wait! In the screenshots, the bottom tabs are: Home, Clock, History, Payroll, Requests.
  // Let's implement all of them!
  late final List<Widget Function()> _pageBuilders;
  late final List<Widget?> _builtPages;
  final Set<int> _loadedTabIndices = {};

  static const int _sharedHrSlotIndex = 5;

  static HrTab? _hrTabForNavIndex(int index) {
    switch (index) {
      case 5:
        return HrTab.structures;
      case 6:
        return HrTab.shifts;
      case 7:
        return HrTab.groups;
      case 9:
        return HrTab.holidays;
      case 10:
        return HrTab.locations;
      case 11:
        return HrTab.payroll;
      case 12:
        return HrTab.dailyReport;
      case 14:
        return HrTab.device;
      case 15:
        return HrTab.periodicReport;
      case 17:
        return HrTab.employeeInfoReport;
      case 18:
        return HrTab.kpiDashboard;
      case 19:
        return HrTab.employees;
      default:
        return null;
    }
  }

  static int _navIndexForHrTab(HrTab tab) {
    switch (tab) {
      case HrTab.structures:
        return 5;
      case HrTab.shifts:
        return 6;
      case HrTab.groups:
        return 7;
      case HrTab.employees:
        return 19;
      case HrTab.systemUsers:
        return 8;
      case HrTab.approvals:
        return 13;
      case HrTab.holidays:
        return 9;
      case HrTab.locations:
        return 10;
      case HrTab.payroll:
        return 11;
      case HrTab.dailyReport:
        return 12;
      case HrTab.periodicReport:
        return 15;
      case HrTab.employeeInfoReport:
        return 17;
      case HrTab.kpiDashboard:
        return 18;
      case HrTab.device:
        return 14;
    }
  }

  int _resolveStackIndex(int navIndex) {
    return _hrTabForNavIndex(navIndex) != null ? _sharedHrSlotIndex : navIndex;
  }

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialTab;
    final initHrTab = _hrTabForNavIndex(_selectedIndex);
    if (initHrTab != null) {
      _activeHrTab = initHrTab;
    }
    _loadedTabIndices.add(_resolveStackIndex(_selectedIndex));
    _pageController = PageController(
      initialPage: widget.initialTab.clamp(0, 4),
    );
    _pageBuilders = [
      () => const HomeScreen(),
      () => const ClockScreen(),
      () => const HistoryScreen(),
      () => const PayrollScreen(),
      () => const RequestsScreen(),
      // Single shared embedded HR shell (slot 5) preserves all HR tab states across Home/History/HR switches
      () => HrManagementScreen(
            isEmbedded: true,
            selectedTab: _activeHrTab,
            onTabChanged: (tab) {
              if (!mounted) return;
              final mapped = _navIndexForHrTab(tab);
              if (_activeHrTab != tab || _selectedIndex != mapped) {
                setState(() {
                  _activeHrTab = tab;
                  _selectedIndex = mapped;
                });
              }
            },
          ),
      () => const SizedBox.shrink(), // slot 6 -> routed to shared HR slot 5
      () => const SizedBox.shrink(), // slot 7 -> routed to shared HR slot 5
      () => const UserManagementScreen(isEmbedded: true),
      () => const SizedBox.shrink(), // slot 9 -> routed to shared HR slot 5
      () => const SizedBox.shrink(), // slot 10 -> routed to shared HR slot 5
      () => const SizedBox.shrink(), // slot 11 -> routed to shared HR slot 5
      () => const SizedBox.shrink(), // slot 12 -> routed to shared HR slot 5
      () => const RequestsScreen(initialSubordinateTab: true), // index 13: Approvals
      () => const SizedBox.shrink(), // slot 14 -> routed to shared HR slot 5
      () => const SizedBox.shrink(), // slot 15 -> routed to shared HR slot 5
      () => const AiAssistantScreen(isEmbedded: true), // index 16: AI Assistant
      () => const SizedBox.shrink(), // slot 17 -> routed to shared HR slot 5
      () => const SizedBox.shrink(), // slot 18 -> routed to shared HR slot 5
      () => const SizedBox.shrink(), // slot 19 -> routed to shared HR slot 5
    ];
    _builtPages = List<Widget?>.filled(_pageBuilders.length, null);
  }

  /// Lazily instantiates a tab widget on first visit while keeping its state once loaded.
  Widget _getOrCreatePage(int index) {
    final slot = _resolveStackIndex(index);
    if (slot < 0 || slot >= _pageBuilders.length) {
      return const SizedBox.shrink();
    }
    _loadedTabIndices.add(slot);
    if (slot == _sharedHrSlotIndex) {
      // Rebuild shell wrapper so selectedTab propagates via didUpdateWidget while preserving State
      return HrManagementScreen(
        key: const ValueKey('shared_embedded_hr_shell'),
        isEmbedded: true,
        selectedTab: _activeHrTab,
        onTabChanged: (tab) {
          if (!mounted) return;
          final mapped = _navIndexForHrTab(tab);
          if (_activeHrTab != tab || _selectedIndex != mapped) {
            setState(() {
              _activeHrTab = tab;
              _selectedIndex = mapped;
            });
          }
        },
      );
    }
    return _builtPages[slot] ??= _pageBuilders[slot]();
  }

  /// Returns placeholder widgets for unvisited tabs so startup only mounts the active screen.
  List<Widget> _buildLazyIndexedChildren({bool secondaryOnly = false}) {
    final activeSlot = _resolveStackIndex(_selectedIndex);
    if (!secondaryOnly || activeSlot >= 5) {
      _loadedTabIndices.add(activeSlot);
    }
    return List<Widget>.generate(_pageBuilders.length, (i) {
      if (secondaryOnly && i < 5) {
        return const SizedBox.shrink();
      }
      if (!_loadedTabIndices.contains(i)) {
        return const SizedBox.shrink();
      }
      if (i == _sharedHrSlotIndex) {
        return HrManagementScreen(
          key: const ValueKey('shared_embedded_hr_shell'),
          isEmbedded: true,
          selectedTab: _activeHrTab,
          onTabChanged: (tab) {
            if (!mounted) return;
            final mapped = _navIndexForHrTab(tab);
            if (_activeHrTab != tab || _selectedIndex != mapped) {
              setState(() {
                _activeHrTab = tab;
                _selectedIndex = mapped;
              });
            }
          },
        );
      }
      return _builtPages[i] ??= _pageBuilders[i]();
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void onTabSelected(int index) async {
    final provider = Provider.of<AttendanceProvider>(context, listen: false);
    final safeIndex = _isTabAllowed(index, provider) ? index : 0;
    final hrTab = _hrTabForNavIndex(safeIndex);
    setState(() {
      _selectedIndex = safeIndex;
      if (hrTab != null) {
        _activeHrTab = hrTab;
      }
      _loadedTabIndices.add(_resolveStackIndex(safeIndex));
    });

    if (!isWebOrDesktopPlatform && _pageController.hasClients && safeIndex < 5) {
      final visible = _visibleMobileTabs(provider);
      final targetPage = visible.indexOf(safeIndex);
      if (targetPage >= 0 && (_pageController.page?.round() ?? targetPage) != targetPage) {
        _isPageAnimating = true;
        try {
          await _pageController.animateToPage(
            targetPage,
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
        } finally {
          _isPageAnimating = false;
        }
      }
    }
  }

  bool _isTabAllowed(int index, AttendanceProvider provider) {
    switch (index) {
      case 0:
      case 1:
        return true;
      case 2:
        return provider.hasModule(AppModules.history);
      case 3:
        return provider.hasModule(AppModules.payroll);
      case 4:
        return provider.hasModule(AppModules.requests);
      case 5:
        return provider.hasModule(AppModules.structures);
      case 6:
        return provider.hasModule(AppModules.shifts);
      case 7:
        return provider.hasModule(AppModules.groups);
      case 8:
        return provider.hasModule(AppModules.userManagement);
      case 9:
        return provider.hasModule(AppModules.holidays);
      case 10:
        return provider.hasModule(AppModules.locations);
      case 11:
        return provider.hasModule(AppModules.payroll);
      case 12:
        return provider.hasModule(AppModules.dailyReport);
      case 13:
        return provider.hasModule(AppModules.approvals);
      case 14:
        return provider.hasModule(AppModules.device);
      case 15:
        return provider.hasModule(AppModules.periodicReport);
      case 16:
        return provider.hasModule(AppModules.aiAssistant);
      case 17:
        return provider.hasModule(AppModules.employeeInfoReport);
      case 18:
        return provider.hasModule(AppModules.kpi);
      case 19:
        return provider.hasModule(AppModules.employees);
      default:
        return false;
    }
  }

  List<int> _visibleMobileTabs(AttendanceProvider provider) {
    return [
      0,
      if (!kIsWeb) 1,
      if (provider.hasModule(AppModules.history)) 2,
      if (provider.hasModule(AppModules.payroll)) 3,
      if (provider.hasModule(AppModules.requests)) 4,
    ];
  }

  Widget _buildModuleDisabledView(AttendanceProvider provider, bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.lock_outline_rounded, size: 40, color: Color(0xFFF59E0B)),
            ),
            const SizedBox(height: 16),
            Text(
              provider.translate('module_disabled_title'),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Text(
                provider.translate('module_disabled_msg'),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13.5,
                  color: isDark ? Colors.white70 : const Color(0xFF64748B),
                ),
              ),
            ),
            const SizedBox(height: 18),
            ElevatedButton.icon(
              onPressed: () => onTabSelected(0),
              icon: const Icon(Icons.home_rounded, size: 18),
              label: Text(provider.translate('back_to_home')),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AttendanceProvider>(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final visibleMobileTabs = _visibleMobileTabs(provider);

    if (!_isTabAllowed(_selectedIndex, provider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_isTabAllowed(_selectedIndex, provider)) {
          onTabSelected(0);
        }
      });
    }

    return Directionality(
      textDirection: provider.currentLanguageDirection,
      child: Scaffold(
        extendBody: true, // Allows the body to flow underneath the bottom bar
        body: Container(
          decoration: BoxDecoration(
            gradient: !isDark
                ? const LinearGradient(
                    colors: [Color(0xFFFCFDFD), Color(0xFFEDF2FE), Color(0xFFE0EAFF)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: isDark ? const Color(0xFF0F172A) : null,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isDesktop = isWebOrDesktopPlatform || constraints.maxWidth >= 800;
              final isMobileApp = !isDesktop;
              final showingMobilePageView = isMobileApp &&
                  _selectedIndex < 5 &&
                  visibleMobileTabs.contains(_selectedIndex);
              final secondaryStackIndex = _resolveStackIndex(_selectedIndex);

              // Ensure PageView stays synchronized if returning from embedded desktop tabs
              if (isMobileApp && _selectedIndex < 5) {
                final targetPage = visibleMobileTabs.indexOf(_selectedIndex);
                if (targetPage >= 0) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted && _pageController.hasClients && !_isPageAnimating) {
                      if (_pageController.page?.round() != targetPage) {
                        _pageController.jumpToPage(targetPage);
                      }
                    }
                  });
                }
              }

              return Stack(
                children: [
                  if (isDesktop)
                    SafeArea(
                      bottom: false,
                      child: Column(
                        children: [
                          _buildWebHeader(provider, isDark),
                          Expanded(
                            child: _isTabAllowed(_selectedIndex, provider)
                                ? IndexedStack(
                                    index: secondaryStackIndex,
                                    children: _buildLazyIndexedChildren(),
                                  )
                                : _buildModuleDisabledView(provider, isDark),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    // Keep visited embedded HR / secondary tabs mounted offstage on mobile
                    // without duplicating PageView tabs (0..4).
                    if (_loadedTabIndices.any((i) => i >= 5))
                      Offstage(
                        offstage: showingMobilePageView,
                        child: SafeArea(
                          bottom: false,
                          child: (showingMobilePageView ||
                                  _isTabAllowed(_selectedIndex, provider))
                              ? IndexedStack(
                                  index: secondaryStackIndex >= 5
                                      ? secondaryStackIndex
                                      : _sharedHrSlotIndex,
                                  children: _buildLazyIndexedChildren(
                                    secondaryOnly: true,
                                  ),
                                )
                              : _buildModuleDisabledView(provider, isDark),
                        ),
                      ),
                    Offstage(
                      offstage: !showingMobilePageView,
                      child: SafeArea(
                        bottom: false,
                        child: PageView(
                          controller: _pageController,
                          physics: const BouncingScrollPhysics(),
                          onPageChanged: (pagePos) {
                            if (!_isPageAnimating &&
                                pagePos >= 0 &&
                                pagePos < visibleMobileTabs.length) {
                              final tabIndex = visibleMobileTabs[pagePos];
                              if (_selectedIndex != tabIndex) {
                                setState(() {
                                  _selectedIndex = tabIndex;
                                  _loadedTabIndices.add(tabIndex);
                                });
                              }
                            }
                          },
                          children: visibleMobileTabs
                              .map((tabIdx) =>
                                  _KeepAlivePage(child: _getOrCreatePage(tabIdx)))
                              .toList(),
                        ),
                      ),
                    ),
                  ],

                  // Custom Glassmorphic Bottom Navigation Bar
                  if (!isDesktop)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: _buildBottomNavigationBar(provider),
                    ),

                  // Glassmorphic Loading Overlay removed per user request
                ],
              );
            },
          ),
        ),
      ),
    );
  }



  Widget _buildHeaderCircleIconBtn({
    required bool isDark,
    required IconData icon,
    required VoidCallback onTap,
    bool hasUnreadDot = false,
  }) {
    final bg = isDark ? const Color(0xFF1E293B) : Colors.white;
    final border = isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0);
    final iconColor = isDark ? Colors.white : const Color(0xFF0A2342);

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: border),
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Icon(icon, size: 19, color: iconColor),
            if (hasUnreadDot)
              Positioned(
                right: 7,
                top: 7,
                child: Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    shape: BoxShape.circle,
                    border: Border.all(color: bg, width: 1.5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildWebHeader(AttendanceProvider provider, bool isDark) {
    final headerBg = isDark ? const Color(0xFF131B2E) : Colors.white;
    final borderColor = isDark ? Colors.white.withValues(alpha: 0.1) : const Color(0xFFE2E8F0);
    final isHrSelected = _selectedIndex >= 5;
    final tealGradient = LinearGradient(
      colors: isDark
          ? const [Color(0xFF00F0D8), Color(0xFF00CBB4)]
          : const [Color(0xFF00E5CE), Color(0xFF00BFA5)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );

    return Container(
      height: 72,
      decoration: BoxDecoration(
        color: headerBg,
        border: Border(bottom: BorderSide(color: borderColor, width: 1.0)),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: const Color(0xFF0A2342).withValues(alpha: 0.03),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: Row(
              children: [
                // Brand Logo
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        gradient: tealGradient,
                        borderRadius: BorderRadius.circular(10),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFF00BFA5).withValues(alpha: 0.28),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          color: Colors.white,
                          padding: const EdgeInsets.all(2),
                          child: Image.asset(
                            'assets/images/app_logo.png',
                            fit: BoxFit.contain,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      provider.currentCompanyCode == 'all'
                          ? 'Master Network'
                          : (provider.companyProfile?.name.isNotEmpty == true
                              ? provider.companyProfile!.name
                              : 'Amada'),
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: isDark ? Colors.white : const Color(0xFF0A2342),
                      ),
                    ),
                  ],
                ),
                if (provider.isSuperAdmin) ...[
                  const SizedBox(width: 14),
                  _buildSuperAdminCompanySwitcher(context, provider, isDark),
                ],
                const SizedBox(width: 20),

                // Center Grouped Pill Navigation (Stitch Canvas)
                Expanded(
                  child: Center(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(50),
                          border: Border.all(color: borderColor),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _buildTopNavItem(0, provider.translate('home'), Icons.home_rounded),
                            if (provider.hasModule(AppModules.history))
                              _buildTopNavItem(2, provider.translate('history'), Icons.history_rounded),
                            if (provider.hasModule(AppModules.payroll))
                              _buildTopNavItem(3, provider.translate('payroll'), Icons.payments_outlined),
                            if (provider.hasModule(AppModules.requests))
                              _buildTopNavItem(4, provider.translate('requests'), Icons.event_note_outlined),

                            // HR Admin Dropdown inside the same pill group
                            if ((provider.currentEmployee?.role == 'hr' ||
                                    provider.currentEmployee?.role == 'admin' ||
                                    provider.canEditCompanyInfo) &&
                                (provider.hasAnyHrModule || provider.hasModule(AppModules.aiAssistant)))
                              Theme(
                                data: Theme.of(context).copyWith(
                                  splashColor: Colors.transparent,
                                  highlightColor: Colors.transparent,
                                ),
                                child: PopupMenuButton<int>(
                                  offset: const Offset(0, 48),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: BorderSide(color: borderColor),
                                  ),
                                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                                  elevation: 10,
                                  onSelected: (value) => onTabSelected(value),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 180),
                                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                    decoration: isHrSelected
                                        ? BoxDecoration(
                                            gradient: tealGradient,
                                            borderRadius: BorderRadius.circular(50),
                                            boxShadow: [
                                              BoxShadow(
                                                color: const Color(0xFF00BFA5).withValues(alpha: 0.3),
                                                blurRadius: 10,
                                                offset: const Offset(0, 3),
                                              ),
                                            ],
                                          )
                                        : null,
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          provider.translate('hr_admin'),
                                          style: TextStyle(
                                            color: isHrSelected
                                                ? const Color(0xFF0A2342)
                                                : (isDark ? Colors.white70 : const Color(0xFF475569)),
                                            fontWeight: isHrSelected ? FontWeight.w700 : FontWeight.w600,
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 17,
                                          color: isHrSelected
                                              ? const Color(0xFF0A2342)
                                              : (isDark ? Colors.white70 : const Color(0xFF475569)),
                                        ),
                                      ],
                                    ),
                                  ),
                                  itemBuilder: (context) => [
                                    if (provider.hasModule(AppModules.userManagement))
                                      _buildPopupMenuItem(8, provider.translate('user_management'), Icons.manage_accounts),
                                    if (provider.hasModule(AppModules.approvals))
                                      _buildPopupMenuItem(13, provider.translate('approvals'), Icons.how_to_reg),
                                    if (provider.hasModule(AppModules.structures))
                                      _buildPopupMenuItem(5, provider.translate('structures'), Icons.business),
                                    if (provider.hasModule(AppModules.shifts))
                                      _buildPopupMenuItem(6, provider.translate('shifts'), Icons.access_time),
                                    if (provider.hasModule(AppModules.groups))
                                      _buildPopupMenuItem(7, provider.translate('groups'), Icons.people),
                                    if (provider.hasModule(AppModules.employees))
                                      _buildPopupMenuItem(19, provider.translate('employees'), Icons.badge_outlined),
                                    if (provider.hasModule(AppModules.holidays))
                                      _buildPopupMenuItem(9, provider.translate('holidays'), Icons.event_available),
                                    if (provider.hasModule(AppModules.locations))
                                      _buildPopupMenuItem(10, provider.translate('locations'), Icons.location_on),
                                    if (provider.hasModule(AppModules.payroll))
                                      _buildPopupMenuItem(11, provider.translate('hr_payroll'), Icons.attach_money),
                                    if (provider.hasModule(AppModules.dailyReport))
                                      _buildPopupMenuItem(12, provider.translate('daily_report'), Icons.bar_chart),
                                    if (provider.hasModule(AppModules.periodicReport))
                                      _buildPopupMenuItem(15, provider.translate('periodic_report'), Icons.assessment_outlined),
                                    if (provider.hasModule(AppModules.employeeInfoReport))
                                      _buildPopupMenuItem(17, provider.translate('employee_info_report'), Icons.badge_outlined),
                                    if (provider.hasModule(AppModules.kpi))
                                      _buildPopupMenuItem(18, provider.translate('kpi_dashboard'), Icons.speed_outlined),
                                    if (provider.hasModule(AppModules.device))
                                      _buildPopupMenuItem(14, provider.translate('device'), Icons.fingerprint),
                                    if (provider.hasModule(AppModules.aiAssistant))
                                      _buildPopupMenuItem(16, provider.translate('ai_assistant'), Icons.auto_awesome),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                const SizedBox(width: 16),

                // Trailing Circular Action Icons
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // AI Advisor Quick Button
                    if (provider.hasModule(AppModules.aiAssistant) &&
                        (provider.currentEmployee?.role == 'hr' ||
                            provider.currentEmployee?.role == 'admin' ||
                            provider.canEditCompanyInfo)) ...[
                      Tooltip(
                        message: provider.translate('ai_assistant'),
                        child: InkWell(
                          onTap: () => onTabSelected(16),
                          borderRadius: BorderRadius.circular(24),
                          child: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              gradient: tealGradient,
                              shape: BoxShape.circle,
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFF00BFA5).withValues(alpha: 0.35),
                                  blurRadius: 10,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: const Icon(
                              Icons.auto_awesome,
                              size: 19,
                              color: Color(0xFF0A2342),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],

                    // Chat Button
                    if (provider.hasModule(AppModules.chat)) ...[
                      _buildHeaderCircleIconBtn(
                        isDark: isDark,
                        icon: Icons.chat_bubble_outline_rounded,
                        hasUnreadDot: provider.hasUnreadMessages,
                        onTap: () {
                          showDialog(
                            context: context,
                            builder: (context) => Dialog(
                              backgroundColor: Colors.transparent,
                              insetPadding: const EdgeInsets.all(24),
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 450, maxHeight: 700),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(24),
                                  child: Navigator(
                                    onGenerateRoute: (settings) {
                                      return MaterialPageRoute(
                                        builder: (context) => const ChatListScreen(),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(width: 8),
                    ],

                    // Notifications
                    _buildHeaderCircleIconBtn(
                      isDark: isDark,
                      icon: Icons.notifications_outlined,
                      hasUnreadDot: provider.unreadNotificationCount > 0,
                      onTap: () => showWebNotificationsDialog(context),
                    ),
                    const SizedBox(width: 8),

                    // Settings (Super Admin / Company Edit)
                    if (provider.canEditCompanyInfo) ...[
                      _buildHeaderCircleIconBtn(
                        isDark: isDark,
                        icon: Icons.settings_outlined,
                        onTap: () => showCompanySettingsDialog(context),
                      ),
                      const SizedBox(width: 8),
                    ],

                    // Theme toggle
                    _buildHeaderCircleIconBtn(
                      isDark: isDark,
                      icon: isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                      onTap: () => provider.toggleTheme(),
                    ),
                    const SizedBox(width: 10),

                    // Profile Avatar with teal ring
                    InkWell(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (context) => const ProfileScreen()),
                        );
                      },
                      borderRadius: BorderRadius.circular(24),
                      child: Container(
                        width: 40,
                        height: 40,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: isDark ? const Color(0xFF00F0D8) : const Color(0xFF00BFA5),
                            width: 2,
                          ),
                        ),
                        child: CircleAvatar(
                          backgroundColor: isDark ? const Color(0xFF1E293B) : const Color(0xFFE6FCF8),
                          backgroundImage: provider.avatarPath != null ? AssetImage(provider.avatarPath!) : null,
                          child: provider.avatarPath == null
                              ? Icon(
                                  Icons.person,
                                  size: 19,
                                  color: isDark ? const Color(0xFF00F0D8) : const Color(0xFF00796B),
                                )
                              : null,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
      ),
    );
  }

  PopupMenuItem<int> _buildPopupMenuItem(int value, String text, IconData icon) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return PopupMenuItem<int>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 20, color: isDark ? Colors.white70 : const Color(0xFF64748B)),
          const SizedBox(width: 12),
          Text(text, style: TextStyle(color: isDark ? Colors.white : const Color(0xFF1E293B))),
        ],
      ),
    );
  }

  Widget _buildTopNavItem(int index, String label, IconData icon) {
    final isSelected = _selectedIndex == index;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return InkWell(
      onTap: () => onTabSelected(index),
      borderRadius: BorderRadius.circular(50),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.symmetric(horizontal: isSelected ? 18 : 14, vertical: 8),
        decoration: isSelected
            ? BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? const [Color(0xFF00F0D8), Color(0xFF00CBB4)]
                      : const [Color(0xFF00E5CE), Color(0xFF00BFA5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(50),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF00BFA5).withValues(alpha: 0.3),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              )
            : null,
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? const Color(0xFF0A2342)
                : (isDark ? Colors.white70 : const Color(0xFF475569)),
            fontSize: 13.5,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ),
    );
  }





  Widget _buildBottomNavigationBar(AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return Padding(
      padding: EdgeInsets.only(
        left: 14,
        right: 14,
        bottom: bottomPadding > 0 ? bottomPadding + 8 : 14,
      ),
      child: Center(
        heightFactor: 1.0,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(50),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF1E293B).withValues(alpha: 0.96)
                      : Colors.white.withValues(alpha: 0.98),
                  borderRadius: BorderRadius.circular(50),
                  border: Border.all(
                    color: isDark
                        ? Colors.white.withValues(alpha: 0.1)
                        : const Color(0xFFE2E8F0),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF0A2342).withValues(alpha: isDark ? 0.4 : 0.14),
                      blurRadius: 28,
                      spreadRadius: -4,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _buildNavItem(
                      0,
                      Icons.home_outlined,
                      Icons.home_rounded,
                      provider.translate('home'),
                    ),
                    if (!kIsWeb)
                      _buildNavItem(
                        1,
                        Icons.schedule_outlined,
                        Icons.schedule_rounded,
                        provider.translate('clock'),
                      ),
                    if (provider.hasModule(AppModules.history))
                      _buildNavItem(
                        2,
                        Icons.history_outlined,
                        Icons.history_rounded,
                        provider.translate('history'),
                      ),
                    if (provider.hasModule(AppModules.payroll))
                      _buildNavItem(
                        3,
                        Icons.receipt_long_outlined,
                        Icons.receipt_long_rounded,
                        provider.translate('payroll'),
                      ),
                    if (provider.hasModule(AppModules.requests))
                      _buildNavItem(
                        4,
                        Icons.event_note_outlined,
                        Icons.event_note_rounded,
                        provider.translate('requests'),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNavItem(
    int index,
    IconData outlineIcon,
    IconData filledIcon,
    String label,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isSelected = _selectedIndex == index;
    final icon = isSelected ? filledIcon : outlineIcon;

    return GestureDetector(
      onTap: () {
        HapticFeedback.selectionClick();
        onTabSelected(index);
      },
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        padding: isSelected
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: isSelected
            ? BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark
                      ? const [Color(0xFF00F0D8), Color(0xFF00CBB4)]
                      : const [Color(0xFF00E5CE), Color(0xFF00BFA5)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(50),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF00BFA5).withValues(alpha: isDark ? 0.42 : 0.35),
                    blurRadius: 12,
                    offset: const Offset(0, 4),
                  ),
                ],
              )
            : null,
        child: isSelected
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: const Color(0xFF0A2342), size: 19),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    maxLines: 1,
                    style: const TextStyle(
                      color: Color(0xFF0A2342),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                    size: 19,
                  ),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      maxLines: 1,
                      style: TextStyle(
                        color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildSuperAdminCompanySwitcher(
    BuildContext context,
    AttendanceProvider provider,
    bool isDark,
  ) {
    final isAll = provider.currentCompanyCode == 'all';
    final currentLic = provider.allCompanies
        .where((c) =>
            c.companyCode.toLowerCase() ==
            provider.currentCompanyCode.toLowerCase())
        .firstOrNull;
    final currentName = isAll
        ? provider.translate('all_companies_master')
        : (currentLic?.companyName.isNotEmpty == true
            ? currentLic!.companyName
            : (provider.companyProfile?.name.isNotEmpty == true
                ? provider.companyProfile!.name
                : provider.currentCompanyCode.toUpperCase()));

    return Theme(
      data: Theme.of(context).copyWith(
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
      ),
      child: PopupMenuButton<String>(
        offset: const Offset(0, 45),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isDark ? Colors.white12 : const Color(0xFFE2E8F0),
          ),
        ),
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        elevation: 10,
        tooltip: provider.translate('switch_company'),
        onSelected: (val) async {
          if (val == '__saas_portal__') {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SuperAdminScreen()),
            );
          } else if (val != provider.currentCompanyCode) {
            await provider.setCompanyCode(val);
            if (context.mounted) {
              AppSnackBar.show(
                context,
                message: val == 'all'
                    ? provider.translate('all_companies_master')
                    : 'Workspace: ${val.toUpperCase()}',
                type: AppSnackBarType.info,
                icon: Icons.business_rounded,
                duration: const Duration(seconds: 2),
                backgroundColor: const Color(0xFF7C3AED),
              );
            }
          }
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: isAll
                ? const Color(0xFF8B5CF6).withValues(alpha: isDark ? 0.25 : 0.12)
                : const Color(0xFF00E5CE).withValues(alpha: isDark ? 0.2 : 0.1),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isAll
                  ? const Color(0xFF8B5CF6).withValues(alpha: 0.5)
                  : const Color(0xFF00E5CE).withValues(alpha: 0.4),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isAll ? Icons.public : Icons.domain,
                size: 15,
                color: isAll ? const Color(0xFF8B5CF6) : const Color(0xFF00E5CE),
              ),
              const SizedBox(width: 6),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 160),
                child: Text(
                  currentName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF1E293B),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: isDark ? Colors.white70 : const Color(0xFF64748B),
              ),
            ],
          ),
        ),
        itemBuilder: (ctx) {
          final items = <PopupMenuEntry<String>>[];

          // Header
          items.add(
            PopupMenuItem<String>(
              enabled: false,
              height: 32,
              child: Text(
                provider.translate('switch_company').toUpperCase(),
                style: const TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: Color(0xFF8B5CF6),
                ),
              ),
            ),
          );

          // All Companies (Master View)
          items.add(
            PopupMenuItem<String>(
              value: 'all',
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0xFF8B5CF6).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.public, color: Color(0xFF8B5CF6), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          provider.translate('all_companies_master'),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isAll ? FontWeight.w800 : FontWeight.w600,
                            color: isAll
                                ? const Color(0xFF8B5CF6)
                                : (isDark ? Colors.white : const Color(0xFF1E293B)),
                          ),
                        ),
                        Text(
                          provider.translate('master_network_view'),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isAll)
                    const Icon(Icons.check_circle_rounded, color: Color(0xFF8B5CF6), size: 16),
                ],
              ),
            ),
          );

          items.add(const PopupMenuDivider(height: 12));

          // Companies list
          if (provider.allCompanies.isEmpty) {
            items.add(
              PopupMenuItem<String>(
                value: 'amada',
                child: Row(
                  children: [
                    const Icon(Icons.domain, size: 18, color: Color(0xFF00E5CE)),
                    const SizedBox(width: 10),
                    const Text('Amada Trading (amada)'),
                    if (provider.currentCompanyCode == 'amada')
                      const Padding(
                        padding: EdgeInsets.only(left: 8.0),
                        child: Icon(Icons.check_circle_rounded, color: Color(0xFF00E5CE), size: 16),
                      ),
                  ],
                ),
              ),
            );
          } else {
            for (final lic in provider.allCompanies) {
              final isCurrent =
                  lic.companyCode.toLowerCase() == provider.currentCompanyCode.toLowerCase();
              items.add(
                PopupMenuItem<String>(
                  value: lic.companyCode,
                  child: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? const Color(0xFF00E5CE).withValues(alpha: 0.15)
                              : (isDark ? Colors.white10 : const Color(0xFFF1F5F9)),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.domain,
                          size: 18,
                          color: isCurrent
                              ? const Color(0xFF00E5CE)
                              : (isDark ? Colors.white70 : const Color(0xFF64748B)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              lic.companyName.isNotEmpty
                                  ? lic.companyName
                                  : lic.companyCode.toUpperCase(),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
                                color: isCurrent
                                    ? const Color(0xFF00E5CE)
                                    : (isDark ? Colors.white : const Color(0xFF1E293B)),
                              ),
                            ),
                            Text(
                              'Code: ${lic.companyCode} • ${lic.planName.toUpperCase()}',
                              style: TextStyle(
                                fontSize: 10.5,
                                color: isDark ? Colors.white54 : const Color(0xFF94A3B8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (isCurrent)
                        const Icon(Icons.check_circle_rounded, color: Color(0xFF00E5CE), size: 16),
                    ],
                  ),
                ),
              );
            }
          }

          items.add(const PopupMenuDivider(height: 12));

          // Direct jump to Master SaaS Portal
          items.add(
            PopupMenuItem<String>(
              value: '__saas_portal__',
              child: Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.admin_panel_settings_rounded,
                        color: Color(0xFFF59E0B), size: 18),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    provider.translate('super_admin_portal'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFF59E0B),
                    ),
                  ),
                ],
              ),
            ),
          );

          return items;
        },
      ),
    );
  }
}

class _KeepAlivePage extends StatefulWidget {
  final Widget child;
  const _KeepAlivePage({required this.child});

  @override
  State<_KeepAlivePage> createState() => _KeepAlivePageState();
}

class _KeepAlivePageState extends State<_KeepAlivePage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}

