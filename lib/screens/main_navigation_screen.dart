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

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialTab;
    _loadedTabIndices.add(_selectedIndex);
    _pageController = PageController(
      initialPage: widget.initialTab.clamp(0, 4),
    );
    _pageBuilders = [
      () => const HomeScreen(),
      () => const ClockScreen(),
      () => const HistoryScreen(),
      () => const PayrollScreen(),
      () => const RequestsScreen(),
      // HR Tabs Embedded
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.structures),
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.shifts),
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.groups),
      () => const UserManagementScreen(isEmbedded: true),
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.holidays),
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.locations),
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.payroll),
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.dailyReport),
      () => const RequestsScreen(initialSubordinateTab: true), // index 13: Approvals
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.device), // index 14: Device (ZKTeco)
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.periodicReport), // index 15: Periodic Report
      () => const AiAssistantScreen(isEmbedded: true), // index 16: AI Assistant
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.employeeInfoReport), // index 17: Employee Info Report
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.kpiDashboard), // index 18: HR KPI Dashboard (Web/Windows)
      () => const HrManagementScreen(isEmbedded: true, initialTab: HrTab.employees), // index 19: Employees
    ];
    _builtPages = List<Widget?>.filled(_pageBuilders.length, null);
  }

  /// Lazily instantiates a tab widget on first visit while keeping its state once loaded.
  Widget _getOrCreatePage(int index) {
    if (index < 0 || index >= _pageBuilders.length) {
      return const SizedBox.shrink();
    }
    _loadedTabIndices.add(index);
    return _builtPages[index] ??= _pageBuilders[index]();
  }

  /// Returns placeholder widgets for unvisited tabs so startup only mounts the active screen.
  List<Widget> _buildLazyIndexedChildren() {
    _loadedTabIndices.add(_selectedIndex);
    return List<Widget>.generate(_pageBuilders.length, (i) {
      if (!_loadedTabIndices.contains(i)) {
        return const SizedBox.shrink();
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
    setState(() {
      _selectedIndex = safeIndex;
      _loadedTabIndices.add(safeIndex);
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
                                    index: _selectedIndex,
                                    children: _buildLazyIndexedChildren(),
                                  )
                                : _buildModuleDisabledView(provider, isDark),
                          ),
                        ],
                      ),
                    )
                  else if (isMobileApp && _selectedIndex < 5 && visibleMobileTabs.contains(_selectedIndex))
                    // Fluid, interactive swipable PageView only in mobile app
                    SafeArea(
                      bottom: false,
                      child: PageView(
                        controller: _pageController,
                        physics: const BouncingScrollPhysics(),
                        onPageChanged: (pagePos) {
                          if (!_isPageAnimating && pagePos >= 0 && pagePos < visibleMobileTabs.length) {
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
                            .map((tabIdx) => _KeepAlivePage(child: _getOrCreatePage(tabIdx)))
                            .toList(),
                      ),
                    )
                  else
                    // Fallback / Web mobile / Embedded HR tabs
                    SafeArea(
                      bottom: false,
                      child: _isTabAllowed(_selectedIndex, provider)
                          ? IndexedStack(
                              index: _selectedIndex,
                              children: _buildLazyIndexedChildren(),
                            )
                          : _buildModuleDisabledView(provider, isDark),
                    ),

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



  Widget _buildWebHeader(AttendanceProvider provider, bool isDark) {
    final isNativeDesktop = isDesktopPlatform;
    final borderRadiusVal = isNativeDesktop ? BorderRadius.zero : BorderRadius.circular(35);

    return Padding(
      padding: isNativeDesktop 
          ? EdgeInsets.zero 
          : const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Container(
        height: isNativeDesktop ? 64 : 70,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: isDark 
              ? (isNativeDesktop ? const Color(0xFF131B2E) : const Color(0xFF1E293B).withValues(alpha: 0.8))
              : Colors.white.withValues(alpha: isNativeDesktop ? 0.98 : 0.9),
          borderRadius: borderRadiusVal,
          border: isNativeDesktop
              ? Border(bottom: BorderSide(color: isDark ? Colors.white12 : const Color(0xFFE2E8F0), width: 1.0))
              : null,
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: isNativeDesktop ? 10 : 20,
                offset: const Offset(0, 2),
              ),
          ],
        ),
        child: ClipRRect(
          borderRadius: borderRadiusVal,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Row(
            children: [
              // Logo
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF20B3A7).withValues(alpha: 0.2),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    provider.currentCompanyCode == 'all'
                        ? 'Master Network'
                        : (provider.companyProfile?.name.isNotEmpty == true
                            ? provider.companyProfile!.name
                            : 'Amada'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                      color: isDark ? Colors.white : const Color(0xFF1E293B),
                    ),
                  ),
                ],
              ),
              if (provider.isSuperAdmin) ...[
                const SizedBox(width: 14),
                _buildSuperAdminCompanySwitcher(context, provider, isDark),
              ],
              const SizedBox(width: 24),
              
              // Center Navigation Links
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _buildTopNavItem(0, provider.translate('home'), Icons.home_filled),
                      if (provider.hasModule(AppModules.history))
                        _buildTopNavItem(2, provider.translate('history'), Icons.history),
                      if (provider.hasModule(AppModules.payroll))
                        _buildTopNavItem(3, provider.translate('payroll'), Icons.attach_money),
                      if (provider.hasModule(AppModules.requests))
                        _buildTopNavItem(4, provider.translate('requests'), Icons.description),
                      
                      // Dropdown for HR Admin if they have access
                      if ((provider.currentEmployee?.role == 'hr' || provider.currentEmployee?.role == 'admin' || provider.canEditCompanyInfo) &&
                          (provider.hasAnyHrModule || provider.hasModule(AppModules.aiAssistant)))
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Theme(
                            data: Theme.of(context).copyWith(
                              splashColor: Colors.transparent,
                              highlightColor: Colors.transparent,
                            ),
                            child: PopupMenuButton<int>(
                              offset: const Offset(0, 50),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                              color: isDark ? const Color(0xFF1E293B) : Colors.white,
                              elevation: 8,
                              onSelected: (value) => onTabSelected(value),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                child: Text(
                                  '${provider.translate('hr_admin')} ▾',
                                  style: TextStyle(
                                    color: isDark ? Colors.white70 : const Color(0xFF64748B),
                                    fontWeight: FontWeight.w600,
                                    fontSize: 14,
                                  ),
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
                        ),
                    ],
                  ),
                ),
              ),

              const SizedBox(width: 16),

              // AI Advisor Quick Button
              if (provider.hasModule(AppModules.aiAssistant) &&
                  (provider.currentEmployee?.role == 'hr' || provider.currentEmployee?.role == 'admin' || provider.canEditCompanyInfo)) ...[
                Tooltip(
                  message: provider.translate('ai_assistant'),
                  child: InkWell(
                    onTap: () => onTabSelected(16),
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: isDark
                              ? const [Color(0xFF00F0D8), Color(0xFF00CBB4)]
                              : const [Color(0xFF00E5CE), Color(0xFF00BFA5)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: (isDark ? const Color(0xFF00F0D8) : const Color(0xFF00E5CE))
                                .withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        size: 20,
                        color: Color(0xFF0A2342),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              
              // Chat Button
              if (provider.hasModule(AppModules.chat)) ...[
              InkWell(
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
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                    shape: BoxShape.circle,
                  ),
                  child: Stack(
                    children: [
                      Icon(
                        Icons.chat_bubble_outline,
                        size: 20,
                        color: isDark ? Colors.white : const Color(0xFF64748B),
                      ),
                      if (provider.hasUnreadMessages)
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ],
              
              // Notification
              InkWell(
                onTap: () {
                  showWebNotificationsDialog(context);
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                    shape: BoxShape.circle,
                  ),
                  child: Stack(
                    children: [
                      Icon(
                        Icons.notifications_outlined,
                        size: 20,
                        color: isDark ? Colors.white : const Color(0xFF64748B),
                      ),
                      if (provider.unreadNotificationCount > 0)
                        Positioned(
                          right: 0,
                          top: 0,
                          child: Container(
                            width: 8,
                            height: 8,
                            decoration: const BoxDecoration(
                              color: Color(0xFFEF4444),
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Settings button (Super Admin only)
              if (provider.canEditCompanyInfo) ...[
                InkWell(
                  onTap: () {
                    showCompanySettingsDialog(context);
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.settings_outlined,
                      size: 20,
                      color: isDark ? Colors.white : const Color(0xFF64748B),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],

              // Theme toggle
              InkWell(
                onTap: () => provider.toggleTheme(),
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white.withValues(alpha: 0.05) : const Color(0xFFF1F5F9),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                    size: 20,
                    color: isDark ? Colors.white : const Color(0xFF64748B),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              
              // Profile (Circular Gradient Avatar)
              InkWell(
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (context) => const ProfileScreen()),
                  );
                },
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      colors: [Color(0xFF3B82F6), Color(0xFF8B5CF6)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: CircleAvatar(
                    radius: 18,
                    backgroundColor: isDark ? const Color(0xFF0F172A) : Colors.white,
                    backgroundImage: provider.avatarPath != null ? AssetImage(provider.avatarPath!) : null,
                    child: provider.avatarPath == null
                        ? Icon(Icons.person, size: 20, color: isDark ? Colors.white70 : const Color(0xFF3B82F6))
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ));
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
    
    if (isSelected) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: isDark ? Colors.white : const Color(0xFF111827),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: isDark ? const Color(0xFF111827) : Colors.white),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  color: isDark ? const Color(0xFF111827) : Colors.white,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: InkWell(
          onTap: () => onTabSelected(index),
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                color: isDark ? Colors.white70 : const Color(0xFF64748B),
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      );
    }
  }





  Widget _buildBottomNavigationBar(AttendanceProvider provider) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomPadding = MediaQuery.of(context).padding.bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.only(
        topLeft: Radius.circular(28),
        topRight: Radius.circular(28),
      ),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 25, sigmaY: 25),
        child: Container(
          padding: EdgeInsets.only(
            left: 10,
            right: 10,
            top: 10,
            bottom: bottomPadding > 0 ? bottomPadding + 6 : 14,
          ),
          decoration: BoxDecoration(
            color: isDark
                ? const Color(0xFF0F172A).withValues(alpha: 0.92)
                : Colors.white.withValues(alpha: 0.94),
            borderRadius: const BorderRadius.only(
              topLeft: Radius.circular(28),
              topRight: Radius.circular(28),
            ),
            border: Border(
              top: BorderSide(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : const Color(0xFFE2E8F0).withValues(alpha: 0.9),
                width: 1,
              ),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.06),
                blurRadius: 20,
                offset: const Offset(0, -4),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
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
                  Icons.access_time_outlined,
                  Icons.access_time_filled,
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
                  Icons.attach_money_outlined,
                  Icons.attach_money,
                  provider.translate('payroll'),
                ),
              if (provider.hasModule(AppModules.requests))
                _buildNavItem(
                  4,
                  Icons.description_outlined,
                  Icons.description,
                  provider.translate('requests'),
                ),
            ],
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
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 220),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, anim) => FadeTransition(
          opacity: anim,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.90, end: 1.0).animate(anim),
            child: child,
          ),
        ),
        child: isSelected
            ? Container(
                key: ValueKey('nav_sel_$index'),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF00F0D8), Color(0xFF00BD96)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.35),
                    width: 1,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF00BD96).withValues(alpha: isDark ? 0.40 : 0.30),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      icon,
                      color: const Color(0xFF0A2342),
                      size: 19,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      label,
                      style: const TextStyle(
                        color: Color(0xFF0A2342),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                      ),
                    ),
                  ],
                ),
              )
            : Padding(
                key: ValueKey('nav_unsel_$index'),
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      icon,
                      color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                      size: 22,
                    ),
                    const SizedBox(height: 3),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        label,
                        maxLines: 1,
                        style: TextStyle(
                          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                  ],
                ),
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

