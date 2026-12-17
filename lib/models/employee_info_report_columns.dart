import 'package:intl/intl.dart';
import 'hr_models.dart';

/// Logical sections inside the Employee Info Report. Users can toggle whole
/// sections or individual fields for table display, Print, PDF, and Excel.
class EmployeeInfoSectionDef {
  final String key;
  final String labelKey;
  final String labelFallback;

  const EmployeeInfoSectionDef({
    required this.key,
    required this.labelKey,
    required this.labelFallback,
  });
}

class EmployeeInfoFieldDef {
  final String key;
  final String sectionKey;
  final String labelKey;
  final String labelFallback;
  final double tableWidth;
  final double pdfFlex;
  final double excelWidth;
  final bool isNumeric;
  final bool defaultSelected;

  const EmployeeInfoFieldDef({
    required this.key,
    required this.sectionKey,
    required this.labelKey,
    required this.labelFallback,
    required this.tableWidth,
    required this.pdfFlex,
    required this.excelWidth,
    this.isNumeric = false,
    this.defaultSelected = false,
  });
}

class EmployeeInfoReportSchema {
  static const List<EmployeeInfoSectionDef> sections = [
    EmployeeInfoSectionDef(
      key: 'job_hr',
      labelKey: 'sec_job_hr',
      labelFallback: 'Job & Organization',
    ),
    EmployeeInfoSectionDef(
      key: 'contact',
      labelKey: 'sec_contact',
      labelFallback: 'Contact & Emergency',
    ),
    EmployeeInfoSectionDef(
      key: 'personal',
      labelKey: 'sec_personal',
      labelFallback: 'Personal Information',
    ),
    EmployeeInfoSectionDef(
      key: 'financial',
      labelKey: 'sec_financial',
      labelFallback: 'Salary & Insurance',
    ),
    EmployeeInfoSectionDef(
      key: 'documents',
      labelKey: 'sec_documents',
      labelFallback: 'Documents & Biometrics',
    ),
  ];

  static const List<EmployeeInfoFieldDef> fields = [
    // 1. Job & Organization
    EmployeeInfoFieldDef(
      key: 'id',
      sectionKey: 'job_hr',
      labelKey: 'id_label',
      labelFallback: 'Employee ID',
      tableWidth: 92,
      pdfFlex: 0.72,
      excelWidth: 14,
      isNumeric: true,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'name',
      sectionKey: 'job_hr',
      labelKey: 'employee_col',
      labelFallback: 'Employee',
      tableWidth: 200,
      pdfFlex: 1.75,
      excelWidth: 26,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'position',
      sectionKey: 'job_hr',
      labelKey: 'position_col',
      labelFallback: 'Position',
      tableWidth: 140,
      pdfFlex: 1.15,
      excelWidth: 20,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'department',
      sectionKey: 'job_hr',
      labelKey: 'branch_structure_col',
      labelFallback: 'Department',
      tableWidth: 140,
      pdfFlex: 1.15,
      excelWidth: 20,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'group',
      sectionKey: 'job_hr',
      labelKey: 'group_col',
      labelFallback: 'Group',
      tableWidth: 135,
      pdfFlex: 1.10,
      excelWidth: 18,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'shift',
      sectionKey: 'job_hr',
      labelKey: 'shift_col',
      labelFallback: 'Shift',
      tableWidth: 145,
      pdfFlex: 1.20,
      excelWidth: 22,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'role',
      sectionKey: 'job_hr',
      labelKey: 'role_col',
      labelFallback: 'Role',
      tableWidth: 105,
      pdfFlex: 0.85,
      excelWidth: 14,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'hire_date',
      sectionKey: 'job_hr',
      labelKey: 'hire_date_col',
      labelFallback: 'Hire Date',
      tableWidth: 120,
      pdfFlex: 0.95,
      excelWidth: 16,
      isNumeric: true,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'status',
      sectionKey: 'job_hr',
      labelKey: 'status',
      labelFallback: 'Status',
      tableWidth: 105,
      pdfFlex: 0.85,
      excelWidth: 14,
      defaultSelected: true,
    ),

    // 2. Contact & Emergency
    EmployeeInfoFieldDef(
      key: 'phone',
      sectionKey: 'contact',
      labelKey: 'phone',
      labelFallback: 'Phone',
      tableWidth: 135,
      pdfFlex: 1.10,
      excelWidth: 18,
      isNumeric: true,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'email',
      sectionKey: 'contact',
      labelKey: 'email_col',
      labelFallback: 'Email',
      tableWidth: 185,
      pdfFlex: 1.45,
      excelWidth: 26,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'address',
      sectionKey: 'contact',
      labelKey: 'address_col',
      labelFallback: 'Address',
      tableWidth: 165,
      pdfFlex: 1.25,
      excelWidth: 24,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'emergency_contact',
      sectionKey: 'contact',
      labelKey: 'emergency_contact_col',
      labelFallback: 'Emergency Contact',
      tableWidth: 145,
      pdfFlex: 1.10,
      excelWidth: 20,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'emergency_phone',
      sectionKey: 'contact',
      labelKey: 'emergency_phone_col',
      labelFallback: 'Emergency Phone',
      tableWidth: 135,
      pdfFlex: 1.05,
      excelWidth: 18,
      isNumeric: true,
      defaultSelected: false,
    ),

    // 3. Personal Information
    EmployeeInfoFieldDef(
      key: 'dob',
      sectionKey: 'personal',
      labelKey: 'dob_col',
      labelFallback: 'Date of Birth',
      tableWidth: 115,
      pdfFlex: 0.95,
      excelWidth: 15,
      isNumeric: true,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'gender',
      sectionKey: 'personal',
      labelKey: 'gender_col',
      labelFallback: 'Gender',
      tableWidth: 95,
      pdfFlex: 0.78,
      excelWidth: 12,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'marital_status',
      sectionKey: 'personal',
      labelKey: 'marital_status_col',
      labelFallback: 'Marital Status',
      tableWidth: 115,
      pdfFlex: 0.90,
      excelWidth: 15,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'blood_group',
      sectionKey: 'personal',
      labelKey: 'blood_group_col',
      labelFallback: 'Blood Group',
      tableWidth: 100,
      pdfFlex: 0.75,
      excelWidth: 13,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'nationality',
      sectionKey: 'personal',
      labelKey: 'nationality_col',
      labelFallback: 'Nationality',
      tableWidth: 120,
      pdfFlex: 0.95,
      excelWidth: 16,
      defaultSelected: false,
    ),

    // 4. Salary & Insurance
    EmployeeInfoFieldDef(
      key: 'basic_salary',
      sectionKey: 'financial',
      labelKey: 'basic_salary',
      labelFallback: 'Basic Salary',
      tableWidth: 130,
      pdfFlex: 1.05,
      excelWidth: 17,
      isNumeric: true,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'working_hours',
      sectionKey: 'financial',
      labelKey: 'working_hours',
      labelFallback: 'Working Hours',
      tableWidth: 115,
      pdfFlex: 0.85,
      excelWidth: 15,
      isNumeric: true,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'food_allowance',
      sectionKey: 'financial',
      labelKey: 'food_allow_short',
      labelFallback: 'Food Allow.',
      tableWidth: 115,
      pdfFlex: 0.85,
      excelWidth: 15,
      isNumeric: true,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'trans_allowance',
      sectionKey: 'financial',
      labelKey: 'trans_allow_short',
      labelFallback: 'Trans. Allow.',
      tableWidth: 115,
      pdfFlex: 0.85,
      excelWidth: 15,
      isNumeric: true,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'other_allowance',
      sectionKey: 'financial',
      labelKey: 'other_allow_short',
      labelFallback: 'Other Allow.',
      tableWidth: 115,
      pdfFlex: 0.85,
      excelWidth: 15,
      isNumeric: true,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'currency',
      sectionKey: 'financial',
      labelKey: 'currency',
      labelFallback: 'Currency',
      tableWidth: 80,
      pdfFlex: 0.65,
      excelWidth: 10,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'insurance_status',
      sectionKey: 'financial',
      labelKey: 'insurance_status_col',
      labelFallback: 'Insurance',
      tableWidth: 105,
      pdfFlex: 0.80,
      excelWidth: 14,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'insurance_salary',
      sectionKey: 'financial',
      labelKey: 'ins_salary_short',
      labelFallback: 'Ins. Salary',
      tableWidth: 120,
      pdfFlex: 0.95,
      excelWidth: 16,
      isNumeric: true,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'annual_leave',
      sectionKey: 'financial',
      labelKey: 'remaining_annual_col',
      labelFallback: 'Annual Leave',
      tableWidth: 130,
      pdfFlex: 0.95,
      excelWidth: 16,
      isNumeric: true,
      defaultSelected: true,
    ),

    // 5. Documents & Biometrics
    EmployeeInfoFieldDef(
      key: 'national_card_no',
      sectionKey: 'documents',
      labelKey: 'national_card_no_col',
      labelFallback: 'National Card No',
      tableWidth: 135,
      pdfFlex: 1.05,
      excelWidth: 18,
      isNumeric: true,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'passport_no',
      sectionKey: 'documents',
      labelKey: 'passport_no_col',
      labelFallback: 'Passport No',
      tableWidth: 125,
      pdfFlex: 0.95,
      excelWidth: 16,
      isNumeric: true,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'passport_expiry',
      sectionKey: 'documents',
      labelKey: 'passport_exp_col',
      labelFallback: 'Passport Expiry',
      tableWidth: 125,
      pdfFlex: 0.95,
      excelWidth: 16,
      isNumeric: true,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'residence_card_no',
      sectionKey: 'documents',
      labelKey: 'residence_card_no_col',
      labelFallback: 'Residence Card No',
      tableWidth: 135,
      pdfFlex: 1.05,
      excelWidth: 18,
      isNumeric: true,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'residence_expiry',
      sectionKey: 'documents',
      labelKey: 'residence_exp_col',
      labelFallback: 'Residence Expiry',
      tableWidth: 125,
      pdfFlex: 0.95,
      excelWidth: 16,
      isNumeric: true,
      defaultSelected: false,
    ),
    EmployeeInfoFieldDef(
      key: 'docs_attached',
      sectionKey: 'documents',
      labelKey: 'docs_attached_col',
      labelFallback: 'Attached Docs',
      tableWidth: 115,
      pdfFlex: 0.85,
      excelWidth: 16,
      isNumeric: true,
      defaultSelected: true,
    ),
    EmployeeInfoFieldDef(
      key: 'face_id',
      sectionKey: 'documents',
      labelKey: 'face_id',
      labelFallback: 'Face ID',
      tableWidth: 110,
      pdfFlex: 0.85,
      excelWidth: 15,
      defaultSelected: false,
    ),
  ];

  static Set<String> defaultSelectedKeys() =>
      fields.where((f) => f.defaultSelected).map((f) => f.key).toSet();

  static int countAttachedDocs(CompanyEmployee emp) {
    int count = 0;
    if (emp.nationalCardAttachment != null && emp.nationalCardAttachment!.trim().isNotEmpty) {
      count++;
    }
    if (emp.passportAttachment != null && emp.passportAttachment!.trim().isNotEmpty) {
      count++;
    }
    if (emp.residenceCardAttachment != null && emp.residenceCardAttachment!.trim().isNotEmpty) {
      count++;
    }
    return count;
  }

  static String formatAmount(double amount, String currency) {
    if (amount <= 0) return '-';
    if (currency.toUpperCase() == 'USD') {
      return '\$${NumberFormat('#,##0.##').format(amount)}';
    }
    return '${NumberFormat('#,##0').format(amount.round())} $currency';
  }

  static String localizeGender(String? raw, String Function(String, [String]) t) {
    final g = (raw ?? '').trim().toLowerCase();
    if (g.isEmpty) return '-';
    if (g == 'male' || g == 'm') return t('male', 'Male');
    if (g == 'female' || g == 'f') return t('female', 'Female');
    return raw!.trim();
  }

  static String localizeMarital(String? raw, String Function(String, [String]) t) {
    final m = (raw ?? '').trim().toLowerCase();
    if (m.isEmpty) return '-';
    if (m == 'single') return t('single', 'Single');
    if (m == 'married') return t('married', 'Married');
    return raw!.trim();
  }

  static String localizeRole(String raw, String Function(String, [String]) t) {
    switch (raw.toLowerCase()) {
      case 'hr':
        return t('hr_admin', 'HR');
      case 'supervisor':
        return t('supervisor', 'Supervisor');
      case 'admin':
        return t('admin', 'Admin');
      default:
        return t('employee', 'Employee');
    }
  }

  /// Extracts formatted cell value for any [fieldKey] consistently for Table UI,
  /// Print, PDF, and Excel exports.
  static String extractValue({
    required String fieldKey,
    required CompanyEmployee emp,
    required String structureName,
    required String groupName,
    required String shiftName,
    required SalaryHistoryEntry salaryConfig,
    required double effectiveAnnualHours,
    required String Function(String key, [String fallback]) t,
  }) {
    String nonEmpty(String? v) => (v != null && v.trim().isNotEmpty) ? v.trim() : '-';
    final cur = salaryConfig.currency.isNotEmpty ? salaryConfig.currency : emp.salaryCurrency;

    switch (fieldKey) {
      case 'id':
        return emp.id;
      case 'name':
        return emp.name;
      case 'position':
        return nonEmpty(emp.position);
      case 'department':
        return structureName.isNotEmpty ? structureName : '-';
      case 'group':
        return groupName.isNotEmpty ? groupName : '-';
      case 'shift':
        return shiftName.isNotEmpty ? shiftName : '-';
      case 'role':
        return localizeRole(emp.role, t);
      case 'hire_date':
        return nonEmpty(emp.startDate);
      case 'status':
        return emp.disabled ? t('disabled_status', 'Disabled') : t('active_status', 'Active');
      case 'phone':
        return nonEmpty(emp.phoneNumber);
      case 'email':
        return nonEmpty(emp.email);
      case 'address':
        return nonEmpty(emp.address);
      case 'emergency_contact':
        return nonEmpty(emp.emergencyContact);
      case 'emergency_phone':
        return nonEmpty(emp.emergencyPhone);
      case 'dob':
        return nonEmpty(emp.dateOfBirth);
      case 'gender':
        return localizeGender(emp.gender, t);
      case 'marital_status':
        return localizeMarital(emp.maritalStatus, t);
      case 'blood_group':
        return nonEmpty(emp.bloodGroup);
      case 'nationality':
        return nonEmpty(emp.nationality);
      case 'basic_salary':
        return formatAmount(salaryConfig.basicSalary, cur);
      case 'working_hours':
        return salaryConfig.workingHours > 0
            ? '${salaryConfig.workingHours.toStringAsFixed(0)} ${t('unit_hrs_short', 'h')}'
            : '-';
      case 'food_allowance':
        return formatAmount(salaryConfig.foodAllowance, cur);
      case 'trans_allowance':
        return formatAmount(salaryConfig.transportationAllowance, cur);
      case 'other_allowance':
        return formatAmount(salaryConfig.otherAllowance, cur);
      case 'currency':
        return cur.isNotEmpty ? cur : '-';
      case 'insurance_status':
        return salaryConfig.hasInsurance ? t('yes_label', 'Yes') : t('no_label', 'No');
      case 'insurance_salary':
        if (!salaryConfig.hasInsurance) return '-';
        final insBase = salaryConfig.insuranceSalary > 0
            ? salaryConfig.insuranceSalary
            : salaryConfig.basicSalary;
        return formatAmount(insBase, cur);
      case 'annual_leave':
        return '${effectiveAnnualHours.toStringAsFixed(1)} ${t('unit_hrs_short', 'h')}';
      case 'national_card_no':
        return nonEmpty(emp.nationalCardNo);
      case 'passport_no':
        return nonEmpty(emp.passportNo);
      case 'passport_expiry':
        return nonEmpty(emp.passportExpiryDate);
      case 'residence_card_no':
        return nonEmpty(emp.residenceCardNo);
      case 'residence_expiry':
        return nonEmpty(emp.residenceCardExpiryDate);
      case 'docs_attached':
        return '${countAttachedDocs(emp)} / 3';
      case 'face_id':
        return (emp.faceEmbedding != null && emp.faceEmbedding!.isNotEmpty)
            ? t('face_id_enrolled', 'Enrolled')
            : t('face_id_not_enrolled', 'Not Enrolled');
      default:
        return '-';
    }
  }
}
