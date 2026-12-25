class AppModuleDefinition {
  final String key;
  final String category;
  final String translationKey;
  final String fallbackLabel;

  const AppModuleDefinition({
    required this.key,
    required this.category,
    required this.translationKey,
    required this.fallbackLabel,
  });
}

/// Central registry of all company-level feature/module toggles.
class AppModules {
  // General & Employee-facing
  static const String history = 'history';
  static const String payroll = 'payroll';
  static const String requests = 'requests';
  static const String chat = 'chat';
  static const String aiAssistant = 'ai_assistant';

  // HR Management
  static const String structures = 'structures';
  static const String shifts = 'shifts';
  static const String groups = 'groups';
  static const String employees = 'employees';
  static const String userManagement = 'user_management';
  static const String approvals = 'approvals';
  static const String holidays = 'holidays';
  static const String locations = 'locations';
  static const String device = 'device';

  // Reports & Performance
  static const String dailyReport = 'daily_report';
  static const String periodicReport = 'periodic_report';
  static const String employeeInfoReport = 'employee_info_report';
  static const String kpi = 'kpi';

  // Categories
  static const String categoryGeneral = 'general';
  static const String categoryHr = 'hr_management';
  static const String categoryReports = 'reports_and_kpi';

  static const List<AppModuleDefinition> all = [
    // General
    AppModuleDefinition(
      key: history,
      category: categoryGeneral,
      translationKey: 'history',
      fallbackLabel: 'History',
    ),
    AppModuleDefinition(
      key: payroll,
      category: categoryGeneral,
      translationKey: 'payroll',
      fallbackLabel: 'Payroll',
    ),
    AppModuleDefinition(
      key: requests,
      category: categoryGeneral,
      translationKey: 'requests',
      fallbackLabel: 'Requests',
    ),
    AppModuleDefinition(
      key: chat,
      category: categoryGeneral,
      translationKey: 'module_chat',
      fallbackLabel: 'Internal Chat',
    ),
    AppModuleDefinition(
      key: aiAssistant,
      category: categoryGeneral,
      translationKey: 'ai_assistant',
      fallbackLabel: 'AI Assistant',
    ),
    // HR Management
    AppModuleDefinition(
      key: structures,
      category: categoryHr,
      translationKey: 'structures',
      fallbackLabel: 'Structures',
    ),
    AppModuleDefinition(
      key: shifts,
      category: categoryHr,
      translationKey: 'shifts',
      fallbackLabel: 'Shifts',
    ),
    AppModuleDefinition(
      key: groups,
      category: categoryHr,
      translationKey: 'groups',
      fallbackLabel: 'Groups',
    ),
    AppModuleDefinition(
      key: employees,
      category: categoryHr,
      translationKey: 'employees',
      fallbackLabel: 'Employees',
    ),
    AppModuleDefinition(
      key: userManagement,
      category: categoryHr,
      translationKey: 'user_management',
      fallbackLabel: 'User Management',
    ),
    AppModuleDefinition(
      key: approvals,
      category: categoryHr,
      translationKey: 'approvals',
      fallbackLabel: 'Approvals',
    ),
    AppModuleDefinition(
      key: holidays,
      category: categoryHr,
      translationKey: 'holidays',
      fallbackLabel: 'Holidays',
    ),
    AppModuleDefinition(
      key: locations,
      category: categoryHr,
      translationKey: 'locations',
      fallbackLabel: 'Locations',
    ),
    AppModuleDefinition(
      key: device,
      category: categoryHr,
      translationKey: 'device',
      fallbackLabel: 'Device (ZKTeco)',
    ),
    // Reports & Performance
    AppModuleDefinition(
      key: dailyReport,
      category: categoryReports,
      translationKey: 'daily_report',
      fallbackLabel: 'Daily Report',
    ),
    AppModuleDefinition(
      key: periodicReport,
      category: categoryReports,
      translationKey: 'periodic_report',
      fallbackLabel: 'Periodic Report',
    ),
    AppModuleDefinition(
      key: employeeInfoReport,
      category: categoryReports,
      translationKey: 'employee_info_report',
      fallbackLabel: 'Employee Info Report',
    ),
    AppModuleDefinition(
      key: kpi,
      category: categoryReports,
      translationKey: 'kpi_dashboard',
      fallbackLabel: 'KPI & Performance',
    ),
  ];

  static List<String> get allKeys =>
      List.unmodifiable(all.map((m) => m.key).toList());

  static List<AppModuleDefinition> byCategory(String category) =>
      all.where((m) => m.category == category).toList();

  static AppModuleDefinition? findByKey(String key) {
    for (final m in all) {
      if (m.key == key) return m;
    }
    return null;
  }

  /// Suggested module bundles per SaaS plan tier.
  static List<String> presetForPlan(String planName) {
    switch (planName.trim().toLowerCase()) {
      case 'starter':
        return [
          history,
          requests,
          structures,
          shifts,
          groups,
          employees,
          holidays,
          locations,
          approvals,
          dailyReport,
        ];
      case 'standard':
        return [
          history,
          requests,
          chat,
          structures,
          shifts,
          groups,
          employees,
          userManagement,
          approvals,
          holidays,
          locations,
          dailyReport,
          periodicReport,
        ];
      case 'professional':
        return [
          history,
          payroll,
          requests,
          chat,
          structures,
          shifts,
          groups,
          employees,
          userManagement,
          approvals,
          holidays,
          locations,
          dailyReport,
          periodicReport,
          employeeInfoReport,
          kpi,
        ];
      case 'enterprise':
      default:
        return List<String>.from(allKeys);
    }
  }
}

class CompanyLicense {
  final String companyId;
  final String companyCode;
  final String companyName;
  final bool isActive;
  final String planName;
  final int maxActiveUsers;
  final DateTime subscriptionStartDate;
  final DateTime subscriptionExpiresAt;
  final int gracePeriodDays;
  final String? ownerEmail;
  final String? ownerPhone;
  final String? address;
  final String? logoBase64;
  final String? notes;
  /// Allowed module keys for this company.
  /// `null` preserves backward compatibility (all modules enabled).
  final List<String>? enabledModules;

  CompanyLicense({
    required this.companyId,
    required this.companyCode,
    required this.companyName,
    this.isActive = true,
    this.planName = 'Standard',
    this.maxActiveUsers = 50,
    required this.subscriptionStartDate,
    required this.subscriptionExpiresAt,
    this.gracePeriodDays = 7,
    this.ownerEmail,
    this.ownerPhone,
    this.address,
    this.logoBase64,
    this.notes,
    this.enabledModules,
  });

  /// Returns true when the given module key is allowed for this company.
  /// Legacy licenses with `enabledModules == null` have all modules enabled.
  bool isModuleEnabled(String moduleKey) {
    if (enabledModules == null) return true;
    return enabledModules!.contains(moduleKey);
  }

  int get enabledModulesCount =>
      enabledModules == null ? AppModules.all.length : AppModules.all.where((m) => enabledModules!.contains(m.key)).length;

  List<String> get disabledModuleKeys =>
      enabledModules == null ? const [] : AppModules.all.where((m) => !enabledModules!.contains(m.key)).map((m) => m.key).toList();

  bool get isExpired => DateTime.now().isAfter(subscriptionExpiresAt);

  bool get isInGracePeriod =>
      isExpired &&
      DateTime.now().isBefore(
        subscriptionExpiresAt.add(Duration(days: gracePeriodDays)),
      );

  /// Hard-locked when explicitly deactivated or when expired past grace period
  bool get isHardLocked => !isActive || (isExpired && !isInGracePeriod);

  int get daysRemaining {
    final diff = subscriptionExpiresAt.difference(DateTime.now()).inDays;
    return diff < 0 ? 0 : diff;
  }

  Map<String, dynamic> toMap() {
    return {
      'companyId': companyId,
      'companyCode': companyCode.trim().toLowerCase(),
      'companyName': companyName,
      'isActive': isActive,
      'planName': planName,
      'maxActiveUsers': maxActiveUsers,
      'subscriptionStartDate': subscriptionStartDate.toIso8601String(),
      'subscriptionExpiresAt': subscriptionExpiresAt.toIso8601String(),
      'gracePeriodDays': gracePeriodDays,
      'ownerEmail': ownerEmail,
      'ownerPhone': ownerPhone,
      'address': address,
      'logoBase64': logoBase64,
      'notes': notes,
      if (enabledModules != null) 'enabledModules': enabledModules,
    };
  }

  factory CompanyLicense.fromMap(Map<String, dynamic> map, [String? docId]) {
    final cId = (map['companyId'] ?? docId ?? 'default').toString();
    final code = (map['companyCode'] ?? cId).toString().trim().toLowerCase();
    return CompanyLicense(
      companyId: cId,
      companyCode: code.isEmpty ? cId : code,
      companyName: (map['companyName'] ?? 'Company').toString(),
      isActive: map['isActive'] == null ? true : map['isActive'] as bool,
      planName: (map['planName'] ?? 'Standard').toString(),
      maxActiveUsers: map['maxActiveUsers'] is int
          ? map['maxActiveUsers'] as int
          : int.tryParse(map['maxActiveUsers']?.toString() ?? '50') ?? 50,
      subscriptionStartDate: map['subscriptionStartDate'] != null
          ? DateTime.tryParse(map['subscriptionStartDate'].toString()) ?? DateTime.now()
          : DateTime.now(),
      subscriptionExpiresAt: map['subscriptionExpiresAt'] != null
          ? DateTime.tryParse(map['subscriptionExpiresAt'].toString()) ??
              DateTime.now().add(const Duration(days: 365))
          : DateTime.now().add(const Duration(days: 365)),
      gracePeriodDays: map['gracePeriodDays'] is int
          ? map['gracePeriodDays'] as int
          : int.tryParse(map['gracePeriodDays']?.toString() ?? '7') ?? 7,
      ownerEmail: map['ownerEmail']?.toString(),
      ownerPhone: map['ownerPhone']?.toString(),
      address: map['address']?.toString(),
      logoBase64: map['logoBase64']?.toString(),
      notes: map['notes']?.toString(),
      enabledModules: map['enabledModules'] is List
          ? (map['enabledModules'] as List)
              .map((e) => e.toString())
              .toList()
          : null,
    );
  }

  CompanyLicense copyWith({
    String? companyId,
    String? companyCode,
    String? companyName,
    bool? isActive,
    String? planName,
    int? maxActiveUsers,
    DateTime? subscriptionStartDate,
    DateTime? subscriptionExpiresAt,
    int? gracePeriodDays,
    String? ownerEmail,
    String? ownerPhone,
    String? address,
    String? logoBase64,
    bool overrideLogo = false,
    String? notes,
    List<String>? enabledModules,
    bool overrideModules = false,
  }) {
    return CompanyLicense(
      companyId: companyId ?? this.companyId,
      companyCode: companyCode ?? this.companyCode,
      companyName: companyName ?? this.companyName,
      isActive: isActive ?? this.isActive,
      planName: planName ?? this.planName,
      maxActiveUsers: maxActiveUsers ?? this.maxActiveUsers,
      subscriptionStartDate: subscriptionStartDate ?? this.subscriptionStartDate,
      subscriptionExpiresAt: subscriptionExpiresAt ?? this.subscriptionExpiresAt,
      gracePeriodDays: gracePeriodDays ?? this.gracePeriodDays,
      ownerEmail: ownerEmail ?? this.ownerEmail,
      ownerPhone: ownerPhone ?? this.ownerPhone,
      address: address ?? this.address,
      logoBase64: overrideLogo ? logoBase64 : (logoBase64 ?? this.logoBase64),
      notes: notes ?? this.notes,
      enabledModules: overrideModules
          ? enabledModules
          : (enabledModules ?? this.enabledModules),
    );
  }

  /// Default fallback license for demo or seed company mode
  static CompanyLicense defaultLicense({
    String code = 'amada',
    String name = 'Amada Trading',
    int maxUsers = 50,
  }) {
    return CompanyLicense(
      companyId: code,
      companyCode: code,
      companyName: name,
      isActive: true,
      planName: 'Enterprise',
      maxActiveUsers: maxUsers,
      subscriptionStartDate: DateTime.now().subtract(const Duration(days: 30)),
      subscriptionExpiresAt: DateTime.now().add(const Duration(days: 365)),
      gracePeriodDays: 7,
    );
  }
}
