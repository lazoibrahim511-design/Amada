import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:file_saver/file_saver.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:bidi/bidi.dart' as bidi;
import 'package:syncfusion_flutter_xlsio/xlsio.dart' as xlsio;
import '../providers/attendance_provider.dart';
import '../models/hr_models.dart';
import '../models/employee_info_report_columns.dart';
import '../models/kpi_models.dart';
import '../models/translation_keys.dart';

class ExportService {
  static Future<void> exportPayrollToExcel(
    List<PayrollReport> reports,
    DateTime month,
    CompanyProfile? profile,
  ) async {
    final xlsio.Workbook workbook = xlsio.Workbook();
    final grouped = <String, List<PayrollReport>>{};
    for (final r in reports) {
      final cur = r.currency.trim().isNotEmpty
          ? r.currency.trim().toUpperCase()
          : 'USD';
      grouped.putIfAbsent(cur, () => []).add(r);
    }
    final currencies = grouped.isEmpty ? ['USD'] : grouped.keys.toList();

    for (int sIdx = 0; sIdx < currencies.length; sIdx++) {
      final cur = currencies[sIdx];
      final curReports = grouped[cur] ?? reports;
      final xlsio.Worksheet sheet = sIdx == 0
          ? workbook.worksheets[0]
          : workbook.worksheets.add();
      final baseName = currencies.length > 1
          ? 'Payroll_${cur}_${DateFormat('MMM_yy').format(month)}'
          : 'Payroll ${DateFormat('MMM_yyyy').format(month)}';
      sheet.name = baseName.length > 31 ? baseName.substring(0, 31) : baseName;

      _writePayrollExcelSheet(sheet, curReports, cur, profile);
    }

    final List<int> bytes = workbook.saveAsStream();
    workbook.dispose();

    final fileName = currencies.length == 1
        ? 'Payroll_${currencies.first}_${DateFormat('MMM_yyyy').format(month)}'
        : 'Payroll_${DateFormat('MMM_yyyy').format(month)}';
    await FileSaver.instance.saveFile(
      name: fileName,
      bytes: Uint8List.fromList(bytes),
      fileExtension: 'xlsx',
      mimeType: MimeType.microsoftExcel,
    );
  }

  static void _writePayrollExcelSheet(
    xlsio.Worksheet sheet,
    List<PayrollReport> reports,
    String currencyLabel,
    CompanyProfile? profile,
  ) {
    int rowOffset = 1;

    // Add Company Profile info if available
    if (profile != null) {
      final logoBytes = _decodeLogoBytes(profile.logoBase64);
      if (logoBytes != null) {
        try {
          final picture = sheet.pictures.addStream(rowOffset, 1, logoBytes);
          picture.height = 60;
          picture.width = 60;
          // Just shift row offset down a bit more
          rowOffset += 3;
        } catch (e) {
          debugPrint('Could not add image to excel: $e');
        }
      }
      sheet.getRangeByIndex(rowOffset, 1).setText(profile.name);
      sheet.getRangeByIndex(rowOffset, 1).cellStyle.bold = true;
      sheet.getRangeByIndex(rowOffset, 1).cellStyle.fontSize = 14;
      rowOffset++;

      if (profile.address.isNotEmpty) {
        sheet.getRangeByIndex(rowOffset, 1).setText(profile.address);
        rowOffset++;
      }

      if (profile.email != null && profile.email!.isNotEmpty) {
        sheet.getRangeByIndex(rowOffset, 1).setText('Email: ${profile.email}');
        rowOffset++;
      }

      if (profile.phone != null && profile.phone!.isNotEmpty) {
        sheet.getRangeByIndex(rowOffset, 1).setText('Phone: ${profile.phone}');
        rowOffset++;
      }

      rowOffset++; // empty row
    }

    // Headers
    final headers = [
      'Employee',
      'Basic Salary',
      'Salary by Day',
      'Days Worked',
      'Working Hrs',
      'Overtime (Hrs)',
      'Overtime (Val)',
      'Deficit (Hrs)',
      'Deficit (Val)',
      'Unpaid Leave (Hrs)',
      'Unpaid Leave (Val)',
      'Food Allow.',
      'Trans. Allow.',
      'Other Allow.',
      'Ins. Salary',
      'Ins. 5% (Emp)',
      'Ins. 12% (Comp)',
      'Additions',
      'Penalties',
      'Other Deduct.',
      'Gross Salary',
      'Deductions',
      'Net Earnings',
      'Currency',
    ];

    for (int col = 0; col < headers.length; col++) {
      sheet.getRangeByIndex(rowOffset, col + 1).setText(headers[col]);
      sheet.getRangeByIndex(rowOffset, col + 1).cellStyle.bold = true;
    }

    // Rows
    for (int i = 0; i < reports.length; i++) {
      final r = reports[i];
      final row = rowOffset + i + 1;
      sheet.getRangeByIndex(row, 1).setText(r.employee.name);
      sheet.getRangeByIndex(row, 2).setNumber(r.basicSalary);
      sheet.getRangeByIndex(row, 3).setNumber(r.salaryCalcByDay);
      sheet.getRangeByIndex(row, 4).setNumber(r.daysWorked.toDouble());
      sheet.getRangeByIndex(row, 5).setNumber(r.workingHours);
      sheet.getRangeByIndex(row, 6).setNumber(r.overtimeHours);
      sheet.getRangeByIndex(row, 7).setNumber(r.overtimeValue);
      sheet.getRangeByIndex(row, 8).setNumber(r.attendanceDeficitHours);
      sheet.getRangeByIndex(row, 9).setNumber(r.attendanceDeficit);
      sheet.getRangeByIndex(row, 10).setNumber(r.unpaidLeaveHours);
      sheet.getRangeByIndex(row, 11).setNumber(r.unpaidLeaveDeduction);
      sheet.getRangeByIndex(row, 12).setNumber(r.foodAllowance);
      sheet.getRangeByIndex(row, 13).setNumber(r.transportationAllowance);
      sheet.getRangeByIndex(row, 14).setNumber(r.otherAllowance);
      sheet
          .getRangeByIndex(row, 15)
          .setNumber(r.hasInsurance ? r.insuranceSalary : 0.0);
      sheet
          .getRangeByIndex(row, 16)
          .setNumber(r.hasInsurance ? r.insuranceEmployee : 0.0);
      sheet
          .getRangeByIndex(row, 17)
          .setNumber(r.hasInsurance ? r.insuranceCompany : 0.0);
      sheet.getRangeByIndex(row, 18).setNumber(r.monthlyAdditions);
      sheet.getRangeByIndex(row, 19).setNumber(r.monthlyPenalties);
      sheet.getRangeByIndex(row, 20).setNumber(r.monthlyDeductions);
      sheet.getRangeByIndex(row, 21).setNumber(r.incrementalSalary);
      sheet.getRangeByIndex(row, 22).setNumber(r.decrementalSalary);
      sheet.getRangeByIndex(row, 23).setNumber(r.netEarnings);
      sheet.getRangeByIndex(row, 24).setText(r.currency);
    }

    // Total row
    if (reports.isNotEmpty) {
      final totalRow = rowOffset + reports.length + 1;
      final totalBasicSalary = reports.fold(
        0.0,
        (sum, r) => sum + r.basicSalary,
      );
      final totalSalaryCalcByDay = reports.fold(
        0.0,
        (sum, r) => sum + r.salaryCalcByDay,
      );
      final totalDaysWorked = reports.fold(0, (sum, r) => sum + r.daysWorked);
      final totalWorkingHours = reports.fold(
        0.0,
        (sum, r) => sum + r.workingHours,
      );
      final totalOvertimeHours = reports.fold(
        0.0,
        (sum, r) => sum + r.overtimeHours,
      );
      final totalOvertimeValue = reports.fold(
        0.0,
        (sum, r) => sum + r.overtimeValue,
      );
      final totalDeficitHours = reports.fold(
        0.0,
        (sum, r) => sum + r.attendanceDeficitHours,
      );
      final totalDeficitValue = reports.fold(
        0.0,
        (sum, r) => sum + r.attendanceDeficit,
      );
      final totalUnpaidLeaveHours = reports.fold(
        0.0,
        (sum, r) => sum + r.unpaidLeaveHours,
      );
      final totalUnpaidLeaveValue = reports.fold(
        0.0,
        (sum, r) => sum + r.unpaidLeaveDeduction,
      );
      final totalMonthlyAdditions = reports.fold(
        0.0,
        (sum, r) => sum + r.monthlyAdditions,
      );
      final totalMonthlyDeductions = reports.fold(
        0.0,
        (sum, r) => sum + r.monthlyDeductions,
      );
      final totalFoodAllowance = reports.fold(
        0.0,
        (sum, r) => sum + r.foodAllowance,
      );
      final totalTransportationAllowance = reports.fold(
        0.0,
        (sum, r) => sum + r.transportationAllowance,
      );
      final totalOtherAllowance = reports.fold(
        0.0,
        (sum, r) => sum + r.otherAllowance,
      );
      final totalInsuranceSalary = reports
          .where((r) => r.hasInsurance)
          .fold(0.0, (sum, r) => sum + r.insuranceSalary);
      final totalInsurance5 = reports.fold(
        0.0,
        (sum, r) => sum + r.insuranceEmployee,
      );
      final totalInsurance12 = reports.fold(
        0.0,
        (sum, r) => sum + r.insuranceCompany,
      );
      final totalPenalties = reports.fold(
        0.0,
        (sum, r) => sum + r.monthlyPenalties,
      );
      final totalGrossSalary = reports.fold(
        0.0,
        (sum, r) => sum + r.incrementalSalary,
      );
      final totalDeductions = reports.fold(
        0.0,
        (sum, r) => sum + r.decrementalSalary,
      );
      final totalNetEarnings = reports.fold(
        0.0,
        (sum, r) => sum + r.netEarnings,
      );

      sheet.getRangeByIndex(totalRow, 1).setText('Total ($currencyLabel)');
      sheet.getRangeByIndex(totalRow, 2).setNumber(totalBasicSalary);
      sheet.getRangeByIndex(totalRow, 3).setNumber(totalSalaryCalcByDay);
      sheet.getRangeByIndex(totalRow, 4).setNumber(totalDaysWorked.toDouble());
      sheet.getRangeByIndex(totalRow, 5).setNumber(totalWorkingHours);
      sheet.getRangeByIndex(totalRow, 6).setNumber(totalOvertimeHours);
      sheet.getRangeByIndex(totalRow, 7).setNumber(totalOvertimeValue);
      sheet.getRangeByIndex(totalRow, 8).setNumber(totalDeficitHours);
      sheet.getRangeByIndex(totalRow, 9).setNumber(totalDeficitValue);
      sheet.getRangeByIndex(totalRow, 10).setNumber(totalUnpaidLeaveHours);
      sheet.getRangeByIndex(totalRow, 11).setNumber(totalUnpaidLeaveValue);
      sheet.getRangeByIndex(totalRow, 12).setNumber(totalFoodAllowance);
      sheet
          .getRangeByIndex(totalRow, 13)
          .setNumber(totalTransportationAllowance);
      sheet.getRangeByIndex(totalRow, 14).setNumber(totalOtherAllowance);
      sheet.getRangeByIndex(totalRow, 15).setNumber(totalInsuranceSalary);
      sheet.getRangeByIndex(totalRow, 16).setNumber(totalInsurance5);
      sheet.getRangeByIndex(totalRow, 17).setNumber(totalInsurance12);
      sheet.getRangeByIndex(totalRow, 18).setNumber(totalMonthlyAdditions);
      sheet.getRangeByIndex(totalRow, 19).setNumber(totalPenalties);
      sheet.getRangeByIndex(totalRow, 20).setNumber(totalMonthlyDeductions);
      sheet.getRangeByIndex(totalRow, 21).setNumber(totalGrossSalary);
      sheet.getRangeByIndex(totalRow, 22).setNumber(totalDeductions);
      sheet.getRangeByIndex(totalRow, 23).setNumber(totalNetEarnings);
      sheet.getRangeByIndex(totalRow, 24).setText(currencyLabel);

      for (int col = 1; col <= 24; col++) {
        sheet.getRangeByIndex(totalRow, col).cellStyle.bold = true;
      }
    }
  }

  static Future<void> exportPayrollToPdf(
    List<PayrollReport> reports,
    DateTime month,
    CompanyProfile? profile, [
    String? languageCode,
  ]) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final bool isKurdish = lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    final fonts = await _loadPdfFonts(lang);
    final pw.Font? baseFont = fonts['base'];
    final pw.Font? boldFont = fonts['bold'];
    final List<pw.Font> fallbacks = List<pw.Font>.from(
      fonts['fallbacks'] ?? [],
    );

    final pdfTheme = pw.ThemeData.withFont(
      base: baseFont ?? pw.Font.helvetica(),
      bold: boldFont ?? baseFont ?? pw.Font.helveticaBold(),
      fontFallback: fallbacks,
    );
    final pdf = pw.Document(theme: pdfTheme);

    pw.Widget smartText(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign? textAlign,
      pw.TextDirection? textDirection,
      int? maxLines,
      pw.TextOverflow? overflow,
      int? wrapAtChars,
    }) =>
        _pdfSmartText(
          text,
          isRtl: isRtl,
          preferUniQaidar: isKurdish,
          style: style,
          textAlign: textAlign,
          textDirection: textDirection,
          maxLines: maxLines,
          overflow: overflow,
          wrapAtChars: wrapAtChars,
        );

    String fmtAmt(double v, {bool dashOnZero = false}) {
      if (v.abs() < 0.005 && dashOnZero) return '-';
      if ((v - v.roundToDouble()).abs() < 0.01) {
        return NumberFormat('#,##0').format(v.round());
      }
      return NumberFormat('#,##0.00').format(v);
    }

    final localizedMonth = t('month_${month.month}', DateFormat('MMMM').format(month));
    final monthDisplay = '$localizedMonth ${month.year}';
    final genDateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final genLabel = t(
      'generated_date',
      isRtl ? (isKurdish ? 'بەرواری دەرچوون' : 'تاريخ الإنشاء') : 'Generated',
    );
    final contactParts = <String>[
      if (profile?.phone != null && profile!.phone!.isNotEmpty) profile.phone!,
      if (profile?.email != null && profile!.email!.isNotEmpty) profile.email!,
    ];

    final logoWidget = _decodePdfLogo(profile, size: 38);

    // Group reports by currency so USD and IQD NEVER mix in PDF KPIs or totals!
    final groupedByCurrency = <String, List<PayrollReport>>{};
    for (final r in reports) {
      final cur = r.currency.trim().isNotEmpty
          ? r.currency.trim().toUpperCase()
          : 'USD';
      groupedByCurrency.putIfAbsent(cur, () => []).add(r);
    }
    final currencyGroups = groupedByCurrency.isEmpty
        ? <MapEntry<String, List<PayrollReport>>>[MapEntry('USD', reports)]
        : groupedByCurrency.entries.toList();

    for (final entry in currencyGroups) {
      final cur = entry.key;
      final curReports = entry.value;

      final hasAnyInsurance = curReports.any((r) => r.hasInsurance);
      final hasAnyUnpaid = curReports.any(
        (r) => r.unpaidLeaveHours > 0 || r.unpaidLeaveDeduction > 0,
      );

      final totalBasicSalary = curReports.fold(0.0, (s, r) => s + r.basicSalary);
      final totalSalaryCalcByDay = curReports.fold(0.0, (s, r) => s + r.salaryCalcByDay);
      final totalDaysWorked = curReports.fold(0, (s, r) => s + r.daysWorked);
      final totalWorkingHours = curReports.fold(0.0, (s, r) => s + r.workingHours);
      final totalOvertimeHours = curReports.fold(0.0, (s, r) => s + r.overtimeHours);
      final totalOvertimeValue = curReports.fold(0.0, (s, r) => s + r.overtimeValue);
      final totalDeficitHours = curReports.fold(0.0, (s, r) => s + r.attendanceDeficitHours);
      final totalDeficitValue = curReports.fold(0.0, (s, r) => s + r.attendanceDeficit);
      final totalUnpaidHours = curReports.fold(0.0, (s, r) => s + r.unpaidLeaveHours);
      final totalUnpaidValue = curReports.fold(0.0, (s, r) => s + r.unpaidLeaveDeduction);
      final totalFoodAllowance = curReports.fold(0.0, (s, r) => s + r.foodAllowance);
      final totalTransportationAllowance = curReports.fold(0.0, (s, r) => s + r.transportationAllowance);
      final totalOtherAllowance = curReports.fold(0.0, (s, r) => s + r.otherAllowance);
      final totalInsuranceSalary = curReports.where((r) => r.hasInsurance).fold(0.0, (s, r) => s + r.insuranceSalary);
      final totalInsurance5 = curReports.fold(0.0, (s, r) => s + r.insuranceEmployee);
      final totalInsurance12 = curReports.fold(0.0, (s, r) => s + r.insuranceCompany);
      final totalMonthlyAdditions = curReports.fold(0.0, (s, r) => s + r.monthlyAdditions);
      final totalPenalties = curReports.fold(0.0, (s, r) => s + r.monthlyPenalties);
      final totalMonthlyDeductions = curReports.fold(0.0, (s, r) => s + r.monthlyDeductions);
      final totalGrossSalary = curReports.fold(0.0, (s, r) => s + r.incrementalSalary);
      final totalDeductions = curReports.fold(0.0, (s, r) => s + r.decrementalSalary);
      final totalNetEarnings = curReports.fold(0.0, (s, r) => s + r.netEarnings);

      String fmtWithCur(double v) => cur == 'USD' ? '\$${fmtAmt(v)}' : '${fmtAmt(v)} $cur';

      final kpiStrip = _buildPdfKpiStrip(
        [
          (label: t('workforce_kpi', 'Employees'), value: '${curReports.length}', accent: PdfColors.blueGrey800, bg: const PdfColor.fromInt(0xFFF8FAFC)),
          (label: t('basic_salary', 'Basic Salary'), value: fmtWithCur(totalBasicSalary), accent: PdfColors.indigo800, bg: const PdfColor.fromInt(0xFFEEF2FF)),
          (label: t('overtime', 'Overtime'), value: fmtWithCur(totalOvertimeValue), accent: PdfColors.teal800, bg: const PdfColor.fromInt(0xFFF0FDFA)),
          (label: t('additions', 'Additions'), value: fmtWithCur(totalMonthlyAdditions), accent: PdfColors.green800, bg: const PdfColor.fromInt(0xFFECFDF5)),
          (label: t('deductions', 'Deductions'), value: fmtWithCur(totalDeductions), accent: PdfColors.red800, bg: const PdfColor.fromInt(0xFFFEF2F2)),
          (label: t('net_earnings', 'Net Earnings'), value: fmtWithCur(totalNetEarnings), accent: PdfColors.teal900, bg: const PdfColor.fromInt(0xFFE6FFFA)),
        ],
        isRtl: isRtl,
        isKurdish: isKurdish,
        compact: true,
      );

      final colDefs = <({String header, double flex})>[
        (header: '#', flex: 0.42),
        (header: t('employee_col', t('employee', 'Employee')), flex: 1.95),
        (header: t('basic_salary', 'Basic'), flex: 0.98),
        (header: t('salary_by_day', 'Sal/Day'), flex: 0.95),
        (header: t('days_worked', 'Days'), flex: 0.65),
        (header: t('working_hrs', 'Hrs'), flex: 0.85),
        (header: t('overtime_hrs', 'OT Hrs'), flex: 0.85),
        (header: t('overtime_val', 'OT Val'), flex: 0.92),
        (header: t('deficit_hrs', 'Def Hrs'), flex: 0.85),
        (header: t('deficit_val', 'Def Val'), flex: 0.92),
        if (hasAnyUnpaid) ...[
          (header: t('unpaid_leave_hrs', 'Unpaid Hrs'), flex: 0.85),
          (header: t('unpaid_leave_val', 'Unpaid Val'), flex: 0.92),
        ],
        (header: t('food_allow_short', 'Food'), flex: 0.82),
        (header: t('trans_allow_short', 'Trans.'), flex: 0.82),
        (header: t('other_allow_short', 'Other'), flex: 0.82),
        if (hasAnyInsurance) ...[
          (header: t('ins_salary_short', 'Ins.Sal'), flex: 0.92),
          (header: t('ins_5_short', 'Ins.5%'), flex: 0.82),
          (header: t('ins_12_short', 'Ins.12%'), flex: 0.82),
        ],
        (header: t('additions', 'Add.'), flex: 0.82),
        (header: t('penalties', 'Penal.'), flex: 0.82),
        (header: t('other_deduct', 'Other Ded.'), flex: 0.85),
        (header: t('gross_salary', 'Gross'), flex: 0.98),
        (header: t('deductions', 'Ded.'), flex: 0.95),
        (header: t('net_earnings', 'Net'), flex: 1.08),
        (header: t('currency', 'Cur.'), flex: 0.55),
      ];

      List<T> orderCols<T>(List<T> list) => isRtl ? list.reversed.toList() : list;
      final orderedDefs = orderCols(colDefs);
      final columnWidths = <int, pw.TableColumnWidth>{
        for (int i = 0; i < orderedDefs.length; i++) i: pw.FlexColumnWidth(orderedDefs[i].flex),
      };

      const headerBg = PdfColor.fromInt(0xFF0F172A);
      const zebraBg = PdfColor.fromInt(0xFFF8FAFC);
      const footerRowBg = PdfColor.fromInt(0xFFEEF2F7);

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4.landscape.copyWith(
            marginLeft: 10,
            marginRight: 10,
            marginTop: 12,
            marginBottom: 14,
          ),
          textDirection: pw.TextDirection.ltr,
          theme: pdfTheme,
          footer: (ctx) => _buildExecutivePdfFooter(
            ctx,
            dict: dict,
            isRtl: isRtl,
            isKurdish: isKurdish,
          ),
          build: (pw.Context context) {
            return [
              _buildExecutivePdfHeader(
                profile: profile,
                logoWidget: logoWidget,
                reportTitle: '${t('hr_payroll', isKurdish ? 'مووچەی کارمەندان' : (isRtl ? 'رواتب الموظفين' : 'Payroll Report'))} ($cur)',
                subtitleWidget: smartText(
                  '${t('month_label', isKurdish ? 'مانگ' : (isRtl ? 'الشهر' : 'Month'))}: $monthDisplay  •  $cur',
                  textAlign: isRtl ? pw.TextAlign.left : pw.TextAlign.right,
                  style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey900),
                ),
                extraInfoWidget: contactParts.isEmpty
                    ? null
                    : pw.Text(
                        contactParts.join('  |  '),
                        textDirection: pw.TextDirection.ltr,
                        style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                      ),
                genLabel: genLabel,
                genDateStr: genDateStr,
                isRtl: isRtl,
                isKurdish: isKurdish,
              ),
              pw.SizedBox(height: 6),
              kpiStrip,
              pw.SizedBox(height: 6),

              // Executive Payroll Table (horizontal row lines only)
              pw.Table(
                columnWidths: columnWidths,
                defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
                border: const pw.TableBorder(
                  top: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                  bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                  horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.4),
                ),
                children: [
                  // Repeating Header Row
                  pw.TableRow(
                    repeat: true,
                    decoration: const pw.BoxDecoration(color: headerBg),
                    children: orderedDefs
                        .map(
                          (d) => pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 1.8, vertical: 4),
                            child: smartText(
                              d.header,
                              textAlign: pw.TextAlign.center,
                              wrapAtChars: d.flex >= 1.5 ? 20 : 11,
                              style: pw.TextStyle(
                                fontSize: (d.header.length > 13 && d.flex < 1.1) ? 5.8 : 6.4,
                                fontWeight: pw.FontWeight.bold,
                                color: PdfColors.white,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),

                  // Employee Rows
                  for (int ri = 0; ri < curReports.length; ri++)
                    () {
                      final r = curReports[ri];
                      pw.Widget cellPad(pw.Widget child) => pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 1.8, vertical: 3.4),
                            child: child,
                          );
                      pw.Widget numCell(
                        String txt, {
                        PdfColor color = PdfColors.blueGrey900,
                        bool bold = false,
                        double fontSize = 6.3,
                      }) =>
                          cellPad(
                            pw.Text(
                              txt,
                              textAlign: pw.TextAlign.center,
                              textDirection: pw.TextDirection.ltr,
                              style: pw.TextStyle(
                                fontSize: fontSize,
                                fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
                                color: txt == '-' ? PdfColors.grey500 : color,
                              ),
                            ),
                          );

                      final cells = <pw.Widget>[
                        numCell('${ri + 1}', color: PdfColors.grey700, fontSize: 6.1),
                        cellPad(
                          pw.Column(
                            crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
                            mainAxisSize: pw.MainAxisSize.min,
                            children: [
                              smartText(
                                r.employee.name,
                                wrapAtChars: 22,
                                style: pw.TextStyle(fontSize: 6.7, fontWeight: pw.FontWeight.bold, color: headerBg),
                              ),
                              if (r.employee.position.isNotEmpty)
                                smartText(
                                  r.employee.position,
                                  wrapAtChars: 22,
                                  style: const pw.TextStyle(fontSize: 5.7, color: PdfColors.grey600),
                                ),
                            ],
                          ),
                        ),
                        numCell(fmtAmt(r.basicSalary), bold: true, color: headerBg),
                        numCell(fmtAmt(r.salaryCalcByDay), color: PdfColors.blueGrey700),
                        numCell('${r.daysWorked}', color: PdfColors.blueGrey800),
                        numCell(_formatPdfHoursHHMM(r.workingHours, dashOnZero: false), color: PdfColors.blueGrey800),
                        numCell(_formatPdfHoursHHMM(r.overtimeHours), color: PdfColors.teal800, bold: r.overtimeHours > 0),
                        numCell(fmtAmt(r.overtimeValue, dashOnZero: true), color: PdfColors.teal800, bold: r.overtimeValue > 0),
                        numCell(r.attendanceDeficitHours > 0 ? _formatPdfHoursHHMM(r.attendanceDeficitHours) : '-', color: PdfColors.red800, bold: r.attendanceDeficitHours > 0),
                        numCell(fmtAmt(r.attendanceDeficit, dashOnZero: true), color: PdfColors.red800, bold: r.attendanceDeficit > 0),
                        if (hasAnyUnpaid) ...[
                          numCell(_formatPdfHoursHHMM(r.unpaidLeaveHours), color: PdfColors.red800),
                          numCell(fmtAmt(r.unpaidLeaveDeduction, dashOnZero: true), color: PdfColors.red800),
                        ],
                        numCell(fmtAmt(r.foodAllowance, dashOnZero: true), color: PdfColors.blue800),
                        numCell(fmtAmt(r.transportationAllowance, dashOnZero: true), color: PdfColors.blue800),
                        numCell(fmtAmt(r.otherAllowance, dashOnZero: true), color: PdfColors.blue800),
                        if (hasAnyInsurance) ...[
                          numCell(r.hasInsurance ? fmtAmt(r.insuranceSalary) : '-', color: PdfColors.indigo800),
                          numCell(r.hasInsurance ? fmtAmt(r.insuranceEmployee, dashOnZero: true) : '-', color: PdfColors.red800),
                          numCell(r.hasInsurance ? fmtAmt(r.insuranceCompany, dashOnZero: true) : '-', color: PdfColors.teal800),
                        ],
                        numCell(fmtAmt(r.monthlyAdditions, dashOnZero: true), color: PdfColors.green800, bold: r.monthlyAdditions > 0),
                        numCell(fmtAmt(r.monthlyPenalties, dashOnZero: true), color: PdfColors.purple800, bold: r.monthlyPenalties > 0),
                        numCell(fmtAmt(r.monthlyDeductions, dashOnZero: true), color: PdfColors.red800),
                        numCell(fmtAmt(r.incrementalSalary), color: PdfColors.teal900, bold: true),
                        numCell(fmtAmt(r.decrementalSalary, dashOnZero: true), color: PdfColors.red800, bold: r.decrementalSalary > 0),
                        numCell(fmtAmt(r.netEarnings), color: PdfColors.green900, bold: true, fontSize: 6.7),
                        numCell(r.currency, color: PdfColors.grey700, fontSize: 6.0),
                      ];

                      return pw.TableRow(
                        decoration: pw.BoxDecoration(
                          color: ri.isEven ? PdfColors.white : zebraBg,
                        ),
                        children: orderCols(cells),
                      );
                    }(),

                  // Totals Row for THIS currency only
                  if (curReports.isNotEmpty)
                    () {
                      pw.Widget totCell(String txt, {PdfColor color = headerBg, bool ltr = true}) => pw.Padding(
                            padding: const pw.EdgeInsets.symmetric(horizontal: 1.8, vertical: 4.5),
                            child: smartText(
                              txt,
                              textAlign: pw.TextAlign.center,
                              textDirection: ltr ? pw.TextDirection.ltr : null,
                              style: pw.TextStyle(fontSize: 6.5, fontWeight: pw.FontWeight.bold, color: color),
                            ),
                          );
                      final totalCells = <pw.Widget>[
                        totCell('${curReports.length}'),
                        totCell('${t('totals_summary_row', t('total', 'TOTAL'))} ($cur)', ltr: false),
                        totCell(fmtAmt(totalBasicSalary)),
                        totCell(fmtAmt(totalSalaryCalcByDay)),
                        totCell('$totalDaysWorked'),
                        totCell(_formatPdfHoursHHMM(totalWorkingHours, dashOnZero: false)),
                        totCell(_formatPdfHoursHHMM(totalOvertimeHours), color: PdfColors.teal800),
                        totCell(fmtAmt(totalOvertimeValue, dashOnZero: true), color: PdfColors.teal800),
                        totCell(_formatPdfHoursHHMM(totalDeficitHours), color: PdfColors.red800),
                        totCell(fmtAmt(totalDeficitValue, dashOnZero: true), color: PdfColors.red800),
                        if (hasAnyUnpaid) ...[
                          totCell(_formatPdfHoursHHMM(totalUnpaidHours), color: PdfColors.red800),
                          totCell(fmtAmt(totalUnpaidValue, dashOnZero: true), color: PdfColors.red800),
                        ],
                        totCell(fmtAmt(totalFoodAllowance, dashOnZero: true), color: PdfColors.blue800),
                        totCell(fmtAmt(totalTransportationAllowance, dashOnZero: true), color: PdfColors.blue800),
                        totCell(fmtAmt(totalOtherAllowance, dashOnZero: true), color: PdfColors.blue800),
                        if (hasAnyInsurance) ...[
                          totCell(fmtAmt(totalInsuranceSalary, dashOnZero: true), color: PdfColors.indigo800),
                          totCell(fmtAmt(totalInsurance5, dashOnZero: true), color: PdfColors.red800),
                          totCell(fmtAmt(totalInsurance12, dashOnZero: true), color: PdfColors.teal800),
                        ],
                        totCell(fmtAmt(totalMonthlyAdditions, dashOnZero: true), color: PdfColors.green800),
                        totCell(fmtAmt(totalPenalties, dashOnZero: true), color: PdfColors.purple800),
                        totCell(fmtAmt(totalMonthlyDeductions, dashOnZero: true), color: PdfColors.red800),
                        totCell(fmtAmt(totalGrossSalary), color: PdfColors.teal900),
                        totCell(fmtAmt(totalDeductions, dashOnZero: true), color: PdfColors.red800),
                        totCell(fmtAmt(totalNetEarnings), color: PdfColors.green900),
                        totCell(cur, color: PdfColors.grey700),
                      ];
                      return pw.TableRow(
                        decoration: const pw.BoxDecoration(color: footerRowBg),
                        children: orderCols(totalCells),
                      );
                    }(),
                ],
              ),
            ];
          },
        ),
      );
    }

    final bytes = await pdf.save();
    final fileName = currencyGroups.length == 1
        ? 'Payroll_${currencyGroups.first.key}_${DateFormat('MM_yyyy').format(month)}.pdf'
        : 'Payroll_${DateFormat('MM_yyyy').format(month)}.pdf';

    await FileSaver.instance.saveFile(
      name: fileName,
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  /// Formats History/Daily `clockTime` strings so RTL exports display `outTime - inTime`
  /// visually matching the app UI (`18:39 - 06:13`), while LTR stays `inTime - outTime`.
  static List<String> formatHistoryClockLines(
    String rawClock, {
    required bool isRtl,
    String noPunchLabel = 'No Punch',
    String offDutyLabel = 'Off Duty',
    String scheduledLabel = 'Scheduled',
    String hourlyLeaveLabel = 'Hourly Leave',
    String activeLabel = 'Active',
    String missingLabel = 'Missing',
  }) {
    final trimmed = rawClock.trim();
    if (trimmed.isEmpty || trimmed == '-') return const ['-'];
    switch (trimmed) {
      case 'No Punch':
        return [noPunchLabel];
      case 'Off Duty':
        return [offDutyLabel];
      case 'Scheduled':
        return [scheduledLabel];
      case 'Hourly Leave':
        return [hourlyLeaveLabel];
    }
    return trimmed
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .map((line) {
          final localized = line
              .replaceAll('Active', activeLabel)
              .replaceAll('Missing', missingLabel);
          if (isRtl && localized.contains(' - ')) {
            final parts = localized.split(' - ');
            if (parts.length == 2) {
              return '${parts[1].trim()} - ${parts[0].trim()}';
            }
          }
          return localized;
        })
        .toList();
  }

  static pw.Widget _buildPdfClockCellWidget(
    String rawClock, {
    required Map<String, String> dict,
    required bool isRtl,
    required bool isKurdish,
    required bool hasRecord,
    double fontSize = 7.1,
    PdfColor punchColor = const PdfColor.fromInt(0xFF0F172A),
  }) {
    String t(String key, String fallback) => dict[key] ?? fallback;
    final lines = formatHistoryClockLines(
      rawClock,
      isRtl: isRtl,
      noPunchLabel: t('no_punch_label', 'No Punch'),
      offDutyLabel: t('off_duty_label', 'Off Duty'),
      scheduledLabel: t('scheduled_label', 'Scheduled'),
      hourlyLeaveLabel: t('hourly_leave', 'Hourly Leave'),
      activeLabel: t('active', 'Active'),
      missingLabel: t('missing', 'Missing'),
    );
    final isNumeric = lines.any((l) => RegExp(r'\d').hasMatch(l));
    final isPunch = hasRecord && isNumeric;
    final baseStyle = pw.TextStyle(
      fontSize: fontSize,
      fontWeight: isPunch ? pw.FontWeight.bold : pw.FontWeight.normal,
      color: isPunch ? punchColor : PdfColors.grey600,
    );

    pw.Widget st(String s) => _pdfSmartText(
          s,
          isRtl: isRtl,
          preferUniQaidar: isKurdish,
          textAlign: pw.TextAlign.center,
          style: baseStyle,
        );

    pw.Widget buildLine(String line) {
      if (!_hasArabicOrKurdish(line)) {
        return pw.Text(
          line,
          textAlign: pw.TextAlign.center,
          textDirection: pw.TextDirection.ltr,
          style: baseStyle,
        );
      }
      if (line.contains(' - ')) {
        final parts = line.split(' - ');
        if (parts.length == 2) {
          pw.Widget seg(String s) => _hasArabicOrKurdish(s)
              ? st(s)
              : pw.Text(s, textDirection: pw.TextDirection.ltr, style: baseStyle);
          return pw.Row(
            mainAxisSize: pw.MainAxisSize.min,
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              seg(parts[0].trim()),
              pw.Text(' - ', textDirection: pw.TextDirection.ltr, style: baseStyle),
              seg(parts[1].trim()),
            ],
          );
        }
      }
      return st(line);
    }

    if (lines.length == 1) {
      return pw.Center(child: buildLine(lines.first));
    }
    return pw.Column(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        for (int li = 0; li < lines.length; li++) ...[
          if (li > 0) pw.SizedBox(height: 1),
          buildLine(lines[li]),
        ],
      ],
    );
  }

  static Future<void> exportHistoryToPdf({
    required List<Map<String, dynamic>> records,
    required CompanyEmployee employee,
    required DateTime month,
    required CompanyProfile? profile,
    String? languageCode,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final bool isKurdish = lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    final fonts = await _loadPdfFonts(lang);
    final pw.Font? baseFont = fonts['base'];
    final pw.Font? boldFont = fonts['bold'];
    final List<pw.Font> fallbacks = List<pw.Font>.from(
      fonts['fallbacks'] ?? [],
    );

    final pdfTheme = pw.ThemeData.withFont(
      base: baseFont ?? pw.Font.helvetica(),
      bold: boldFont ?? baseFont ?? pw.Font.helveticaBold(),
      fontFallback: fallbacks,
    );
    final pdf = pw.Document(theme: pdfTheme);

    pw.Widget smartText(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign? textAlign,
      pw.TextDirection? textDirection,
      int? maxLines,
      pw.TextOverflow? overflow,
      int? wrapAtChars,
    }) =>
        _pdfSmartText(
          text,
          isRtl: isRtl,
          preferUniQaidar: isKurdish,
          style: style,
          textAlign: textAlign,
          textDirection: textDirection,
          maxLines: maxLines,
          overflow: overflow,
          wrapAtChars: wrapAtChars,
        );

    int sumAttendance = 0;
    int sumDuty = 0;
    int sumDelay = 0;
    int sumEarly = 0;
    int sumDeficit = 0;
    int sumExtra = 0;
    int sumOvertime = 0;
    double sumPenalty = 0.0;

    for (final r in records) {
      sumAttendance += (r['attendance'] as int? ?? 0);
      sumDuty += (r['duty'] as int? ?? 0);
      sumDelay += (r['delay'] as int? ?? 0);
      sumEarly += (r['earlyExit'] as int? ?? 0);
      sumDeficit += (r['deficit'] as int? ?? 0);
      sumExtra += (r['extraTime'] as int? ?? 0);
      sumOvertime += (r['overtime'] as int? ?? 0);
      sumPenalty += (r['penalty'] as num? ?? 0).toDouble();
    }

    final localizedMonth = t('month_${month.month}', DateFormat('MMMM').format(month));
    final monthDisplay = '$localizedMonth ${month.year}';
    final genDateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final genLabel = t(
      'generated_date',
      isRtl ? (isKurdish ? 'بەرواری دەرچوون' : 'تاريخ الإنشاء') : 'Generated',
    );
    final empLine =
        '${t('employee', 'Employee')}: ${employee.name}${employee.position.isNotEmpty ? " (${employee.position})" : ""}';
    final currencyUnit = t('iqd', isKurdish ? 'د.ع' : (isRtl ? 'د.ع' : 'IQD'));

    final logoWidget = _decodePdfLogo(profile, size: 34);
    final kpiStrip = _buildPdfKpiStrip(
      [
        (label: t('total_attendance', 'Attendance'), value: _formatPdfMinsHHMM(sumAttendance, dashOnZero: false), accent: PdfColors.teal800, bg: const PdfColor.fromInt(0xFFF0FDFA)),
        (label: t('total_duty', 'Duty'), value: _formatPdfMinsHHMM(sumDuty, dashOnZero: false), accent: PdfColors.blueGrey800, bg: const PdfColor.fromInt(0xFFF8FAFC)),
        (label: t('deficit', 'Deficit'), value: _formatPdfMinsHHMM(sumDeficit, dashOnZero: false), accent: PdfColors.red800, bg: const PdfColor.fromInt(0xFFFEF2F2)),
        (label: t('delay', 'Delay'), value: _formatPdfMinsHHMM(sumDelay, dashOnZero: false), accent: PdfColors.amber800, bg: const PdfColor.fromInt(0xFFFFFBEB)),
        (label: t('overtime', 'Overtime'), value: _formatPdfMinsHHMM(sumOvertime, dashOnZero: false), accent: PdfColors.green800, bg: const PdfColor.fromInt(0xFFECFDF5)),
        (label: t('penalty', 'Penalty'), value: sumPenalty > 0 ? '${NumberFormat('#,##0').format(sumPenalty)} $currencyUnit' : '0', accent: PdfColors.purple800, bg: const PdfColor.fromInt(0xFFF5F3FF)),
      ],
      isRtl: isRtl,
      isKurdish: isKurdish,
      compact: true,
    );

    final double rowVertPad = records.length <= 28
        ? 4.0
        : (records.length == 29 ? 3.8 : (records.length == 30 ? 3.6 : 3.2));

    final colDefs = <({String header, double flex})>[
      (header: t('date', 'Date'), flex: 1.40),
      (header: t('single_shift', isKurdish ? 'شەفت' : (isRtl ? 'الوردية' : 'Shift')), flex: 1.45),
      (header: t('clock_time', 'Clock Time'), flex: 1.45),
      (header: t('attendance', 'Attendance'), flex: 0.85),
      (header: t('duty', 'Duty'), flex: 0.78),
      (header: t('delay', 'Delay'), flex: 0.78),
      (header: t('early_exit', 'Early Exit'), flex: 1.05),
      (header: t('deficit', 'Deficit'), flex: 0.95),
      (header: t('extra_time', 'Extra Time'), flex: 0.82),
      (header: t('overtime', 'Overtime'), flex: 0.82),
      (header: t('penalty', 'Penalty'), flex: 0.95),
    ];

    List<T> orderCols<T>(List<T> list) => isRtl ? list.reversed.toList() : list;
    final orderedDefs = orderCols(colDefs);
    final columnWidths = <int, pw.TableColumnWidth>{
      for (int i = 0; i < orderedDefs.length; i++) i: pw.FlexColumnWidth(orderedDefs[i].flex),
    };

    const headerBg = PdfColor.fromInt(0xFF0F172A);
    const zebraBg = PdfColor.fromInt(0xFFF8FAFC);
    const footerRowBg = PdfColor.fromInt(0xFFEEF2F7);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.copyWith(
          marginLeft: 12,
          marginRight: 12,
          marginTop: 10,
          marginBottom: 10,
        ),
        textDirection: pw.TextDirection.ltr,
        theme: pdfTheme,
        footer: (ctx) => _buildExecutivePdfFooter(
          ctx,
          dict: dict,
          isRtl: isRtl,
          isKurdish: isKurdish,
        ),
        build: (pw.Context context) {
          return [
            _buildExecutivePdfHeader(
              profile: profile,
              logoWidget: logoWidget,
              reportTitle: t(
                'attendance_history',
                isKurdish ? 'مێژووی ئامادەبوون' : (isRtl ? 'سجل الحضور' : 'Attendance History'),
              ),
              subtitleWidget: smartText(
                empLine,
                textAlign: isRtl ? pw.TextAlign.left : pw.TextAlign.right,
                style: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.blueGrey900),
              ),
              extraInfoWidget: smartText(
                '${t('month_label', isKurdish ? 'مانگ' : (isRtl ? 'الشهر' : 'Month'))}: $monthDisplay',
                textAlign: isRtl ? pw.TextAlign.left : pw.TextAlign.right,
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.blueGrey700),
              ),
              genLabel: genLabel,
              genDateStr: genDateStr,
              isRtl: isRtl,
              isKurdish: isKurdish,
            ),
            pw.SizedBox(height: 5),
            kpiStrip,
            pw.SizedBox(height: 5),

            pw.Table(
              columnWidths: columnWidths,
              defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
              border: const pw.TableBorder(
                top: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.4),
              ),
              children: [
                // Repeating Header Row
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: headerBg),
                  children: orderedDefs
                      .map(
                        (d) => pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 2.5, vertical: 3.8),
                          child: smartText(
                            d.header,
                            textAlign: pw.TextAlign.center,
                            wrapAtChars: d.flex >= 1.2 ? 16 : 12,
                            style: pw.TextStyle(
                              fontSize: (d.header.length > 14 && d.flex < 1.15) ? 6.3 : 6.9,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),

                // Daily History Rows
                for (int ri = 0; ri < records.length; ri++)
                  () {
                    final r = records[ri];
                    final date = r['date'] as DateTime;
                    final weekdayKey = DateFormat('EEEE').format(date).toLowerCase();
                    final weekdayStr = t(weekdayKey, DateFormat('EEE').format(date));
                    final shiftName = (r['shiftName'] as String?) ?? '';

                    final attMins = r['attendance'] as int? ?? 0;
                    final dutyMins = r['duty'] as int? ?? 0;
                    final delayMins = r['delay'] as int? ?? 0;
                    final earlyMins = r['earlyExit'] as int? ?? 0;
                    final deficitMins = r['deficit'] as int? ?? 0;
                    final extraMins = r['extraTime'] as int? ?? 0;
                    final otMins = r['overtime'] as int? ?? 0;
                    final penaltyVal = (r['penalty'] as num? ?? 0).toDouble();

                    pw.Widget cellPad(pw.Widget child) => pw.Padding(
                          padding: pw.EdgeInsets.symmetric(horizontal: 2.5, vertical: rowVertPad),
                          child: child,
                        );

                    final ddMm = DateFormat('dd-MM').format(date);
                    final cells = <pw.Widget>[
                      // Date + Weekday (compact 1-line layout to fit 31 days on 1 A4 Portrait page)
                      cellPad(
                        pw.Row(
                          mainAxisAlignment: pw.MainAxisAlignment.center,
                          mainAxisSize: pw.MainAxisSize.min,
                          children: isRtl
                              ? [
                                  smartText(
                                    weekdayStr,
                                    style: const pw.TextStyle(fontSize: 6.4, color: PdfColors.grey700),
                                  ),
                                  pw.SizedBox(width: 3),
                                  pw.Text(
                                    ddMm,
                                    textDirection: pw.TextDirection.ltr,
                                    style: pw.TextStyle(fontSize: 7.0, fontWeight: pw.FontWeight.bold, color: headerBg),
                                  ),
                                ]
                              : [
                                  pw.Text(
                                    ddMm,
                                    textDirection: pw.TextDirection.ltr,
                                    style: pw.TextStyle(fontSize: 7.0, fontWeight: pw.FontWeight.bold, color: headerBg),
                                  ),
                                  pw.SizedBox(width: 3),
                                  smartText(
                                    weekdayStr,
                                    style: const pw.TextStyle(fontSize: 6.4, color: PdfColors.grey700),
                                  ),
                                ],
                        ),
                      ),
                      // Shift (single compact cell; shift hours already match Duty)
                      cellPad(
                        shiftName.isEmpty
                            ? smartText('-', textAlign: pw.TextAlign.center, style: const pw.TextStyle(fontSize: 7.1, color: PdfColors.grey500))
                            : smartText(
                                shiftName,
                                textAlign: pw.TextAlign.center,
                                wrapAtChars: 17,
                                style: const pw.TextStyle(fontSize: 6.7),
                              ),
                      ),
                      // Clock Time
                      cellPad(
                        _buildPdfClockCellWidget(
                          r['clockTime']?.toString() ?? '-',
                          dict: dict,
                          isRtl: isRtl,
                          isKurdish: isKurdish,
                          hasRecord: r['hasRecord'] as bool? ?? false,
                          fontSize: 7.1,
                          punchColor: headerBg,
                        ),
                      ),
                      // Attendance
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(attMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(fontSize: 7.2, fontWeight: pw.FontWeight.bold, color: headerBg),
                        ),
                      ),
                      // Duty
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(dutyMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: const pw.TextStyle(fontSize: 7.1, color: PdfColors.blueGrey700),
                        ),
                      ),
                      // Delay
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(delayMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.1,
                            fontWeight: delayMins > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: delayMins > 0 ? PdfColors.amber900 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Early Exit
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(earlyMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.1,
                            fontWeight: earlyMins > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: earlyMins > 0 ? PdfColors.deepOrange800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Deficit
                      cellPad(
                        smartText(
                          deficitMins > 0 ? '-${_formatPdfMinsHHMM(deficitMins)}' : '-',
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.1,
                            fontWeight: deficitMins > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: deficitMins > 0 ? PdfColors.red800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Extra Time
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(extraMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.1,
                            fontWeight: extraMins > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: extraMins > 0 ? PdfColors.teal800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Overtime
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(otMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.1,
                            fontWeight: otMins > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: otMins > 0 ? PdfColors.green800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Penalty
                      cellPad(
                        smartText(
                          penaltyVal > 0 ? '${NumberFormat('#,##0').format(penaltyVal)} $currencyUnit' : '-',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            fontSize: 6.8,
                            fontWeight: penaltyVal > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: penaltyVal > 0 ? PdfColors.purple800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                    ];

                    return pw.TableRow(
                      decoration: pw.BoxDecoration(
                        color: ri.isEven ? PdfColors.white : zebraBg,
                      ),
                      children: orderCols(cells),
                    );
                  }(),

                // Totals Row
                () {
                  pw.Widget totCell(String txt, {PdfColor color = headerBg, bool ltr = true}) => pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 2.5, vertical: 3.8),
                        child: smartText(
                          txt,
                          textAlign: pw.TextAlign.center,
                          textDirection: ltr ? pw.TextDirection.ltr : null,
                          style: pw.TextStyle(fontSize: 7.2, fontWeight: pw.FontWeight.bold, color: color),
                        ),
                      );
                  final totalCells = <pw.Widget>[
                    totCell('${t('totals_summary_row', 'TOTAL')} (${records.length})', ltr: false),
                    totCell('-'),
                    totCell('-'),
                    totCell(_formatPdfMinsHHMM(sumAttendance, dashOnZero: false)),
                    totCell(_formatPdfMinsHHMM(sumDuty, dashOnZero: false)),
                    totCell(_formatPdfMinsHHMM(sumDelay), color: PdfColors.amber900),
                    totCell(_formatPdfMinsHHMM(sumEarly), color: PdfColors.deepOrange800),
                    totCell(sumDeficit > 0 ? '-${_formatPdfMinsHHMM(sumDeficit)}' : '-', color: PdfColors.red800),
                    totCell(_formatPdfMinsHHMM(sumExtra), color: PdfColors.teal800),
                    totCell(_formatPdfMinsHHMM(sumOvertime), color: PdfColors.green800),
                    totCell(sumPenalty > 0 ? '${NumberFormat('#,##0').format(sumPenalty)} $currencyUnit' : '-', color: PdfColors.purple800, ltr: false),
                  ];
                  return pw.TableRow(
                    decoration: const pw.BoxDecoration(color: footerRowBg),
                    children: orderCols(totalCells),
                  );
                }(),
              ],
            ),
          ];
        },
      ),
    );

    final bytes = await pdf.save();
    final fileName =
        'Attendance_${employee.name.replaceAll(" ", "_")}_${DateFormat('MM_yyyy').format(month)}.pdf';

    await FileSaver.instance.saveFile(
      name: fileName,
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  static const Set<int> _connectsToLeftVisual = <int>{
    0x0640, 0x06B5, 0x06CE, 0x06BE,
    0xE005, 0xE006, 0xE008, 0xE009,
    0xFB58, 0xFB59, 0xFB6C, 0xFB6D, 0xFB7C, 0xFB7D, 0xFB90, 0xFB91,
    0xFB94, 0xFB95, 0xFBAB, 0xFBAC, 0xFBAD, 0xFBE6, 0xFBE7, 0xFBFE, 0xFBFF,
    0xFE8B, 0xFE8C, 0xFE91, 0xFE92, 0xFE97, 0xFE98, 0xFE9B, 0xFE9C,
    0xFE9F, 0xFEA0, 0xFEA3, 0xFEA4, 0xFEA7, 0xFEA8, 0xFEB3, 0xFEB4,
    0xFEB7, 0xFEB8, 0xFEBB, 0xFEBC, 0xFEBF, 0xFEC0, 0xFEC3, 0xFEC4,
    0xFEC7, 0xFEC8, 0xFECB, 0xFECC, 0xFECF, 0xFED0, 0xFED3, 0xFED4,
    0xFED7, 0xFED8, 0xFEDB, 0xFEDC, 0xFEDF, 0xFEE0, 0xFEE3, 0xFEE4,
    0xFEE7, 0xFEE8, 0xFEEB, 0xFEEC, 0xFEF3, 0xFEF4,
  };

  static bool _connectsToRightVisual(int rune) {
    if (rune == 0x0640) return true;
    if (rune >= 0x0622 && rune <= 0x064A) return true;
    if (rune >= 0x0671 && rune <= 0x06D5) return true;
    if (rune >= 0xFB50 && rune <= 0xFBB1) return true;
    if (rune >= 0xFBD3 && rune <= 0xFD3D) return true;
    if (rune >= 0xFE81 && rune <= 0xFEFC) return true;
    if (rune >= 0xE000 && rune <= 0xE009) return true;
    return false;
  }

  /// Wraps logical RTL text into lines BEFORE bidi conversion so multiline
  /// cells never reverse line order when rendered left-to-right in PDF.
  static String _wrapLogicalLines(String text, int maxCharsPerLine) {
    if (maxCharsPerLine <= 0 || text.length <= maxCharsPerLine) return text;
    final paragraphs = text.split('\n');
    final out = <String>[];
    for (final p in paragraphs) {
      if (p.length <= maxCharsPerLine) {
        out.add(p);
        continue;
      }
      final words = p.trim().split(RegExp(r'\s+'));
      var current = '';
      for (final word in words) {
        if (current.isEmpty) {
          current = word;
        } else if (current.length + 1 + word.length <= maxCharsPerLine) {
          current = '$current $word';
        } else {
          out.add(current);
          current = word;
        }
      }
      if (current.isNotEmpty) out.add(current);
    }
    return out.join('\n');
  }

  /// Isolated Arabic/Kurdish Presentation Forms missing from UniQaidar's cmap
  /// mapped back to their base Unicode isolated glyphs (all present in UniQaidar).
  static const Map<int, int> _uniQaidarIsolatedMap = <int, int>{
    0xFB56: 0x067E,
    0xFB6A: 0x06A4,
    0xFB7A: 0x0686,
    0xFB8A: 0x0698,
    0xFB8E: 0x06A9,
    0xFB92: 0x06AF,
    0xFBD9: 0x06C6,
    0xFBFC: 0x06CC,
    0xFE81: 0x0622,
    0xFE83: 0x0623,
    0xFE85: 0x0624,
    0xFE87: 0x0625,
    0xFE89: 0x0626,
    0xFE8D: 0x0627,
    0xFE8F: 0x0628,
    0xFE93: 0x0629,
    0xFE95: 0x062A,
    0xFE99: 0x062B,
    0xFE9D: 0x062C,
    0xFEA1: 0x062D,
    0xFEA5: 0x062E,
    0xFEA9: 0x062F,
    0xFEAB: 0x0630,
    0xFEAD: 0x0631,
    0xFEAF: 0x0632,
    0xFEB1: 0x0633,
    0xFEB5: 0x0634,
    0xFEB9: 0x0635,
    0xFEBD: 0x0636,
    0xFEC1: 0x0637,
    0xFEC5: 0x0638,
    0xFEC9: 0x0639,
    0xFECD: 0x063A,
    0xFED1: 0x0641,
    0xFED5: 0x0642,
    0xFED9: 0x0643,
    0xFEDD: 0x0644,
    0xFEE1: 0x0645,
    0xFEE5: 0x0646,
    0xFEE9: 0x0647,
    0xFEED: 0x0648,
    0xFEEF: 0x0649,
    0xFEF1: 0x064A,
  };

  static bool _hasArabicOrKurdish(String text) {
    for (final rune in text.runes) {
      if ((rune >= 0x0600 && rune <= 0x06FF) ||
          (rune >= 0x0750 && rune <= 0x077F) ||
          (rune >= 0x08A0 && rune <= 0x08FF) ||
          (rune >= 0xFB50 && rune <= 0xFDFF) ||
          (rune >= 0xFE70 && rune <= 0xFEFF)) {
        return true;
      }
    }
    return false;
  }

  static String shapePdfVisualText(String input, {bool preferUniQaidar = false}) {
    if (input.isEmpty) return input;
    final b = bidi.BidiString.fromLogical(input);
    final buffer = StringBuffer();
    for (final p in b.paragraphs) {
      final endsWithNewLine = p.separator == 10;
      final endIndex = p.bidiText.length - (endsWithNewLine ? 1 : 0);
      final runes = List<int>.from(p.bidiText.sublist(0, endIndex));

      // Iterate visual LTR runes right-to-left (logical order) so newly shaped
      // left-joining forms (e.g. هـ -> 0x06BE / 0xFBAB, ێـ -> 0xE005 / 0xE006)
      // inform the logically next character at index i - 1.
      for (int i = runes.length - 1; i >= 0; i--) {
        final r = runes[i];
        final prevJoinsLeft =
            i + 1 < runes.length && _connectsToLeftVisual.contains(runes[i + 1]);
        final nextJoinsRight =
            i - 1 >= 0 && _connectsToRightVisual(runes[i - 1]);

        if (r == 0x06CE) {
          if (preferUniQaidar) {
            if (prevJoinsLeft && nextJoinsRight) {
              runes[i] = 0xE006; // medi ـێـ
            } else if (prevJoinsLeft) {
              runes[i] = 0xE004; // fina ـێ
            } else if (nextJoinsRight) {
              runes[i] = 0xE005; // init ێـ
            }
          }
        } else if (r == 0x06B5) {
          if (preferUniQaidar) {
            if (prevJoinsLeft && nextJoinsRight) {
              runes[i] = 0xE009; // medi ـڵـ
            } else if (prevJoinsLeft) {
              runes[i] = 0xE007; // fina ـڵ
            } else if (nextJoinsRight) {
              runes[i] = 0xE008; // init ڵـ
            }
          }
        } else if (r == 0x0695) {
          if (preferUniQaidar && prevJoinsLeft) {
            runes[i] = 0xE001; // fina ـڕ
          }
        } else if (r == 0x06D5) {
          if (prevJoinsLeft) {
            runes[i] = preferUniQaidar ? 0xE000 : 0xFEEA; // fina ـە
          }
        } else if (preferUniQaidar && r == 0xFEEB) {
          runes[i] = 0x06BE; // UniQaidar init هـ
        } else if (preferUniQaidar && r == 0xFEEC) {
          runes[i] = 0xFBAB; // UniQaidar medi ـهـ
        } else if (preferUniQaidar) {
          final mapped = _uniQaidarIsolatedMap[r];
          if (mapped != null) {
            runes[i] = mapped;
          }
        }
      }

      buffer.write(String.fromCharCodes(runes));
      if (endsWithNewLine) buffer.writeln();
    }
    return buffer.toString();
  }

  static pw.Widget _pdfSmartText(
    String text, {
    required bool isRtl,
    required bool preferUniQaidar,
    pw.TextStyle? style,
    pw.TextAlign? textAlign,
    pw.TextDirection? textDirection,
    int? maxLines,
    pw.TextOverflow? overflow,
    int? wrapAtChars,
  }) {
    if (text.isEmpty) return pw.SizedBox();
    if (textDirection == pw.TextDirection.ltr) {
      return pw.Text(
        text,
        style: style,
        textAlign: textAlign ?? pw.TextAlign.left,
        textDirection: pw.TextDirection.ltr,
        maxLines: maxLines,
        overflow: overflow,
      );
    }
    if (_hasArabicOrKurdish(text)) {
      final logicalText = (wrapAtChars != null && wrapAtChars > 0)
          ? _wrapLogicalLines(text, wrapAtChars)
          : text;
      final visualText = shapePdfVisualText(
        logicalText,
        preferUniQaidar: preferUniQaidar,
      );
      return pw.Text(
        visualText,
        style: style,
        textAlign: textAlign ?? (isRtl ? pw.TextAlign.right : pw.TextAlign.left),
        textDirection: pw.TextDirection.ltr,
        maxLines: maxLines,
        overflow: overflow,
      );
    }
    return pw.Text(
      text,
      style: style,
      textAlign: textAlign ?? pw.TextAlign.left,
      textDirection: pw.TextDirection.ltr,
      maxLines: maxLines,
      overflow: overflow,
    );
  }

  static String _formatPdfMinsHHMM(int mins, {bool dashOnZero = true}) {
    if (mins <= 0 && dashOnZero) return '-';
    final safe = mins < 0 ? 0 : mins;
    final h = safe ~/ 60;
    final m = safe % 60;
    return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  }

  static String _formatPdfHoursHHMM(double hours, {bool dashOnZero = true}) {
    final mins = (hours * 60).round().abs();
    return _formatPdfMinsHHMM(mins, dashOnZero: dashOnZero);
  }

  static Uint8List? _decodeLogoBytes(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      var cleaned = raw.trim();
      final commaIdx = cleaned.indexOf('base64,');
      if (commaIdx != -1) {
        cleaned = cleaned.substring(commaIdx + 7);
      }
      cleaned = cleaned.replaceAll(RegExp(r'\s+'), '');
      if (cleaned.isEmpty) return null;
      return base64Decode(cleaned);
    } catch (e) {
      debugPrint('Could not decode logo bytes: $e');
      return null;
    }
  }

  static pw.Widget? _decodePdfLogo(CompanyProfile? profile, {double size = 40}) {
    final bytes = _decodeLogoBytes(profile?.logoBase64);
    if (bytes == null) return null;
    try {
      return pw.Image(pw.MemoryImage(bytes), width: size, height: size);
    } catch (e) {
      debugPrint('Could not decode pdf logo: $e');
      return null;
    }
  }

  static pw.Widget _buildExecutivePdfHeader({
    required CompanyProfile? profile,
    required pw.Widget? logoWidget,
    required String reportTitle,
    required pw.Widget subtitleWidget,
    required String genLabel,
    required String genDateStr,
    required bool isRtl,
    required bool isKurdish,
    pw.Widget? extraInfoWidget,
  }) {
    const headerBg = PdfColor.fromInt(0xFF0F172A);
    pw.Widget st(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign? textAlign,
      pw.TextDirection? textDirection,
    }) =>
        _pdfSmartText(
          text,
          isRtl: isRtl,
          preferUniQaidar: isKurdish,
          style: style,
          textAlign: textAlign,
          textDirection: textDirection,
        );

    final companyTextCol = pw.Column(
      crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
      children: [
        st(
          profile?.name.isNotEmpty == true ? profile!.name : 'Amada',
          style: pw.TextStyle(fontSize: 14.5, fontWeight: pw.FontWeight.bold, color: headerBg),
        ),
        if (profile != null && profile.address.isNotEmpty) ...[
          pw.SizedBox(height: 2),
          st(
            profile.address,
            style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
          ),
        ],
      ],
    );

    final companyBlock = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      mainAxisSize: pw.MainAxisSize.min,
      children: isRtl
          ? [
              companyTextCol,
              if (logoWidget != null) ...[
                pw.SizedBox(width: 10),
                logoWidget,
              ],
            ]
          : [
              if (logoWidget != null) ...[
                logoWidget,
                pw.SizedBox(width: 10),
              ],
              companyTextCol,
            ],
    );

    final titleBlock = pw.Column(
      crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.start : pw.CrossAxisAlignment.end,
      children: [
        st(
          reportTitle,
          textAlign: isRtl ? pw.TextAlign.left : pw.TextAlign.right,
          style: pw.TextStyle(
            fontSize: 14,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.teal800,
          ),
        ),
        pw.SizedBox(height: 2),
        subtitleWidget,
        if (extraInfoWidget != null) ...[
          pw.SizedBox(height: 1.5),
          extraInfoWidget,
        ],
        pw.SizedBox(height: 1.5),
        isRtl
            ? pw.Row(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(
                    genDateStr,
                    textDirection: pw.TextDirection.ltr,
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                  pw.SizedBox(width: 4),
                  st(
                    '$genLabel:',
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                ],
              )
            : st(
                '$genLabel: $genDateStr',
                textAlign: pw.TextAlign.right,
                style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
              ),
      ],
    );

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: pw.BoxDecoration(
        color: const PdfColor.fromInt(0xFFF8FAFC),
        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
        border: pw.Border.all(color: PdfColors.grey300, width: 0.6),
      ),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: isRtl ? [titleBlock, companyBlock] : [companyBlock, titleBlock],
      ),
    );
  }

  static pw.Widget _buildPdfKpiStrip(
    List<({String label, String value, PdfColor accent, PdfColor bg})> items, {
    required bool isRtl,
    required bool isKurdish,
    bool compact = false,
  }) {
    final boxes = items
        .map(
          (item) => pw.Expanded(
            child: pw.Container(
              padding: pw.EdgeInsets.symmetric(
                horizontal: compact ? 4.5 : 6,
                vertical: compact ? 3 : 5,
              ),
              decoration: pw.BoxDecoration(
                color: item.bg,
                borderRadius: pw.BorderRadius.all(pw.Radius.circular(compact ? 4 : 5)),
                border: pw.Border.all(color: item.accent, width: 0.6),
              ),
              child: pw.Column(
                crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
                children: [
                  _pdfSmartText(
                    item.label,
                    isRtl: isRtl,
                    preferUniQaidar: isKurdish,
                    style: pw.TextStyle(
                      fontSize: compact ? 6.1 : 7,
                      color: PdfColors.blueGrey700,
                      fontWeight: pw.FontWeight.bold,
                    ),
                    maxLines: 1,
                  ),
                  pw.SizedBox(height: compact ? 1 : 2),
                  _pdfSmartText(
                    item.value,
                    isRtl: isRtl,
                    preferUniQaidar: isKurdish,
                    textDirection: pw.TextDirection.ltr,
                    style: pw.TextStyle(
                      fontSize: compact ? 8.6 : 10.5,
                      fontWeight: pw.FontWeight.bold,
                      color: item.accent,
                    ),
                  ),
                ],
              ),
            ),
          ),
        )
        .toList();
    final ordered = isRtl ? boxes.reversed.toList() : boxes;
    final gap = compact ? 4.5 : 6.0;
    return pw.Row(
      children: [
        for (int i = 0; i < ordered.length; i++) ...[
          if (i > 0) pw.SizedBox(width: gap),
          ordered[i],
        ],
      ],
    );
  }

  static pw.Widget _buildExecutivePdfFooter(
    pw.Context ctx, {
    required Map<String, String> dict,
    required bool isRtl,
    required bool isKurdish,
  }) {
    String t(String key, String fallback) => dict[key] ?? fallback;
    final pageStr = pw.Text(
      '${ctx.pageNumber} / ${ctx.pagesCount}',
      textDirection: pw.TextDirection.ltr,
      style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
    );
    final signStr = _pdfSmartText(
      '${t('prepared_by_label', 'Prepared By')}: ________________    ${t('approved_by_label', 'Approved By')}: ________________',
      isRtl: isRtl,
      preferUniQaidar: isKurdish,
      style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.only(top: 6),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: isRtl ? [pageStr, signStr] : [signStr, pageStr],
      ),
    );
  }

  static Future<void> exportDailyReportToPdf({
    required List<Map<String, dynamic>> records,
    required DateTime date,
    required CompanyProfile? profile,
    String? languageCode,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final bool isKurdish = lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    final fonts = await _loadPdfFonts(lang);
    final pw.Font? baseFont = fonts['base'];
    final pw.Font? boldFont = fonts['bold'];
    final List<pw.Font> fallbacks = List<pw.Font>.from(
      fonts['fallbacks'] ?? [],
    );

    final pdfTheme = pw.ThemeData.withFont(
      base: baseFont ?? pw.Font.helvetica(),
      bold: boldFont ?? baseFont ?? pw.Font.helveticaBold(),
      fontFallback: fallbacks,
    );
    final pdf = pw.Document(theme: pdfTheme);

    String localizeStatus(String rawStatus) {
      switch (rawStatus) {
        case 'Late':
          return t('late_kpi', 'Late');
        case 'Present':
          return t('present', 'Present');
        case 'Absent':
          return t('absent', 'Absent');
        case 'Day Off':
          return t('day_off_status', 'Day Off');
        case 'Upcoming':
          return t('upcoming_status', 'Upcoming');
        case 'Active':
          return t('active_status', 'Active');
        default:
          return rawStatus;
      }
    }

    pw.Widget smartText(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign? textAlign,
      pw.TextDirection? textDirection,
      int? maxLines,
      pw.TextOverflow? overflow,
      int? wrapAtChars,
    }) =>
        _pdfSmartText(
          text,
          isRtl: isRtl,
          preferUniQaidar: isKurdish,
          style: style,
          textAlign: textAlign,
          textDirection: textDirection,
          maxLines: maxLines,
          overflow: overflow,
          wrapAtChars: wrapAtChars,
        );

    final weekdayKey = DateFormat('EEEE').format(date).toLowerCase();
    final localizedWeekday = t(weekdayKey, DateFormat('EEEE').format(date));
    final localizedMonth = t('month_${date.month}', DateFormat('MMMM').format(date));
    final dateFormatted = '$localizedWeekday, ${date.day} $localizedMonth ${date.year}';
    final genDateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final genLabel = t(
      'generated_date',
      isRtl ? (isKurdish ? 'بەرواری دەرچوون' : 'تاريخ الإنشاء') : 'Generated',
    );
    final reportTitle = t('daily_report', 'Daily Attendance Report');

    int presentCount = 0;
    int lateCount = 0;
    int absentCount = 0;
    int leaveCount = 0;
    int offCount = 0;
    int sumAttendance = 0;
    int sumDuty = 0;
    int sumDelay = 0;
    int sumEarly = 0;
    int sumOvertime = 0;

    for (final r in records) {
      final st = (r['status']?.toString() ?? '').toLowerCase();
      final isWorking = r['isWorkingDay'] as bool? ?? true;
      if (st == 'present' || st == 'active') {
        presentCount++;
      } else if (st == 'late') {
        lateCount++;
      } else if (st == 'absent') {
        absentCount++;
      } else if (st.contains('leave') || st == 'holiday') {
        leaveCount++;
      } else if (st == 'day off' || !isWorking) {
        offCount++;
      }
      sumAttendance += r['attendance'] as int? ?? 0;
      sumDuty += r['duty'] as int? ?? 0;
      sumDelay += r['delay'] as int? ?? 0;
      sumEarly += r['earlyExit'] as int? ?? 0;
      sumOvertime += r['overtime'] as int? ?? 0;
    }

    final logoWidget = _decodePdfLogo(profile, size: 42);

    pw.Widget buildKpiBox(String label, String value, PdfColor accent, PdfColor bg) {
      return pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          decoration: pw.BoxDecoration(
            color: bg,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(5)),
            border: pw.Border.all(color: accent, width: 0.6),
          ),
          child: pw.Column(
            crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
            children: [
              smartText(
                label,
                style: pw.TextStyle(fontSize: 7, color: PdfColors.blueGrey700, fontWeight: pw.FontWeight.bold),
                maxLines: 1,
              ),
              pw.SizedBox(height: 2),
              smartText(
                value,
                textDirection: pw.TextDirection.ltr,
                style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold, color: accent),
              ),
            ],
          ),
        ),
      );
    }

    final kpiBoxes = <pw.Widget>[
      buildKpiBox(t('workforce_kpi', 'Workforce'), '${records.length}', PdfColors.blueGrey800, PdfColor.fromInt(0xFFF8FAFC)),
      buildKpiBox(t('present', 'Present'), '$presentCount', PdfColors.green800, PdfColor.fromInt(0xFFECFDF5)),
      buildKpiBox(t('late_kpi', 'Late'), '$lateCount', PdfColors.amber800, PdfColor.fromInt(0xFFFFFBEB)),
      buildKpiBox(t('absent', 'Absent'), '$absentCount', PdfColors.red800, PdfColor.fromInt(0xFFFEF2F2)),
      buildKpiBox(t('leave_holiday_kpi', 'Leave'), '$leaveCount / $offCount', PdfColors.indigo800, PdfColor.fromInt(0xFFEEF2FF)),
      buildKpiBox(t('attendance_col', 'Attendance'), _formatPdfMinsHHMM(sumAttendance, dashOnZero: false), PdfColors.teal800, PdfColor.fromInt(0xFFF0FDFA)),
    ];
    final orderedKpiBoxes = isRtl ? kpiBoxes.reversed.toList() : kpiBoxes;

    // Logical column definitions (LTR index 0..11; automatically reversed when isRtl)
    final colDefs = <({String header, double flex})>[
      (header: '#', flex: 0.45),
      (header: t('employee_col', 'Employee'), flex: 1.93),
      (header: t('branch_structure_col', 'Branch'), flex: 1.2),
      (header: t('shift_timing_col', 'Shift'), flex: 1.38),
      (header: t('group_col', 'Group'), flex: 1.1),
      (header: t('clock_time', 'Clock Time'), flex: 1.37),
      (header: t('attendance_col', 'Attendance'), flex: 0.85),
      (header: t('duty_col', 'Duty'), flex: 0.85),
      (header: t('delay_col', 'Delay'), flex: 0.78),
      (header: t('early_exit_col', 'Early Exit'), flex: 1.02),
      (header: t('overtime_col', 'Overtime'), flex: 0.85),
      (header: t('status', 'Status'), flex: 1.05),
    ];

    List<T> orderCols<T>(List<T> list) => isRtl ? list.reversed.toList() : list;
    final orderedDefs = orderCols(colDefs);
    final columnWidths = <int, pw.TableColumnWidth>{
      for (int i = 0; i < orderedDefs.length; i++) i: pw.FlexColumnWidth(orderedDefs[i].flex),
    };

    const headerBg = PdfColor.fromInt(0xFF0F172A);
    const zebraBg = PdfColor.fromInt(0xFFF8FAFC);
    const footerRowBg = PdfColor.fromInt(0xFFEEF2F7);

    final companyBlock = pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.center,
      mainAxisSize: pw.MainAxisSize.min,
      children: isRtl
          ? [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  smartText(
                    profile?.name.isNotEmpty == true ? profile!.name : 'Amada',
                    style: pw.TextStyle(fontSize: 14.5, fontWeight: pw.FontWeight.bold, color: headerBg),
                  ),
                  if (profile != null && profile.address.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    smartText(
                      profile.address,
                      style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                    ),
                  ],
                ],
              ),
              if (logoWidget != null) ...[
                pw.SizedBox(width: 10),
                logoWidget,
              ],
            ]
          : [
              if (logoWidget != null) ...[
                logoWidget,
                pw.SizedBox(width: 10),
              ],
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  smartText(
                    profile?.name.isNotEmpty == true ? profile!.name : 'Amada',
                    style: pw.TextStyle(fontSize: 14.5, fontWeight: pw.FontWeight.bold, color: headerBg),
                  ),
                  if (profile != null && profile.address.isNotEmpty) ...[
                    pw.SizedBox(height: 2),
                    smartText(
                      profile.address,
                      style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700),
                    ),
                  ],
                ],
              ),
            ],
    );

    final titleBlock = pw.Column(
      crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.start : pw.CrossAxisAlignment.end,
      children: [
        smartText(
          reportTitle,
          textAlign: isRtl ? pw.TextAlign.left : pw.TextAlign.right,
          style: pw.TextStyle(
            fontSize: 14,
            fontWeight: pw.FontWeight.bold,
            color: PdfColors.teal800,
          ),
        ),
        pw.SizedBox(height: 2),
        smartText(
          dateFormatted,
          textAlign: isRtl ? pw.TextAlign.left : pw.TextAlign.right,
          style: const pw.TextStyle(fontSize: 9.5, color: PdfColors.blueGrey800),
        ),
        pw.SizedBox(height: 1),
        isRtl
            ? pw.Row(
                mainAxisSize: pw.MainAxisSize.min,
                children: [
                  pw.Text(
                    genDateStr,
                    textDirection: pw.TextDirection.ltr,
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                  pw.SizedBox(width: 4),
                  smartText(
                    '$genLabel:',
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                ],
              )
            : smartText(
                '$genLabel: $genDateStr',
                textAlign: pw.TextAlign.right,
                style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
              ),
      ],
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape.copyWith(
          marginLeft: 16,
          marginRight: 16,
          marginTop: 14,
          marginBottom: 16,
        ),
        textDirection: pw.TextDirection.ltr,
        theme: pdfTheme,
        footer: (pw.Context ctx) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 6),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              smartText(
                '${t('prepared_by_label', 'Prepared By')}: ________________    ${t('approved_by_label', 'Approved By')}: ________________',
                style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
              ),
              smartText(
                '${ctx.pageNumber} / ${ctx.pagesCount}',
                textDirection: pw.TextDirection.ltr,
                style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
              ),
            ],
          ),
        ),
        build: (pw.Context context) {
          return [
            // Executive Header Container
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: pw.BoxDecoration(
                color: const PdfColor.fromInt(0xFFF8FAFC),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                border: pw.Border.all(color: PdfColors.grey300, width: 0.6),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: isRtl ? [titleBlock, companyBlock] : [companyBlock, titleBlock],
              ),
            ),
            pw.SizedBox(height: 8),

            // Summary KPI Strip
            pw.Row(
              children: [
                for (int i = 0; i < orderedKpiBoxes.length; i++) ...[
                  if (i > 0) pw.SizedBox(width: 6),
                  orderedKpiBoxes[i],
                ],
              ],
            ),
            pw.SizedBox(height: 8),

            // Clean Styled Attendance Table (horizontal row lines only)
            pw.Table(
              columnWidths: columnWidths,
              defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
              border: const pw.TableBorder(
                top: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.45),
              ),
              children: [
                // Header Row
                pw.TableRow(
                  decoration: const pw.BoxDecoration(color: headerBg),
                  children: orderedDefs
                      .map(
                        (d) => pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                          child: smartText(
                            d.header,
                            textAlign: pw.TextAlign.center,
                            wrapAtChars: d.flex >= 1.2 ? 20 : 14,
                            style: pw.TextStyle(
                              fontSize: (d.header.length > 15 && d.flex < 1.15) ? 7.3 : 8,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),

                // Employee Rows
                for (int ri = 0; ri < records.length; ri++)
                  () {
                    final r = records[ri];
                    final emp = r['employee'] as CompanyEmployee;
                    final rawStatus = r['status']?.toString() ?? '-';
                    final statusLabel = localizeStatus(rawStatus);
                    final stLower = rawStatus.toLowerCase();
                    final PdfColor statusColor = stLower == 'absent'
                        ? PdfColors.red800
                        : stLower == 'late'
                            ? PdfColors.amber900
                            : (stLower == 'present' || stLower == 'active')
                                ? PdfColors.green800
                                : stLower.contains('leave') || stLower == 'holiday'
                                    ? PdfColors.indigo800
                                    : PdfColors.blueGrey600;

                    final attMins = r['attendance'] as int? ?? 0;
                    final dutyMins = r['duty'] as int? ?? 0;
                    final delayMins = r['delay'] as int? ?? 0;
                    final earlyMins = r['earlyExit'] as int? ?? 0;
                    final otMins = r['overtime'] as int? ?? 0;
                    final hasRecord = r['hasRecord'] as bool? ?? false;

                    pw.Widget cellPad(pw.Widget child) => pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: child,
                        );

                    final cells = <pw.Widget>[
                      // #
                      cellPad(
                        smartText(
                          '${ri + 1}',
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey700),
                        ),
                      ),
                      // Employee
                      cellPad(
                        pw.Column(
                          crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
                          children: [
                            smartText(
                              emp.name,
                              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: headerBg),
                            ),
                            if (emp.position.isNotEmpty)
                              smartText(
                                emp.position,
                                style: const pw.TextStyle(fontSize: 6.8, color: PdfColors.grey600),
                              ),
                          ],
                        ),
                      ),
                      // Branch
                      cellPad(
                        smartText(
                          r['structureName']?.toString() ?? '-',
                          textAlign: pw.TextAlign.center,
                          wrapAtChars: 16,
                          style: const pw.TextStyle(fontSize: 7.5),
                        ),
                      ),
                      // Shift
                      cellPad(
                        () {
                          final rawShift = r['shiftName']?.toString() ?? '-';
                          final match = RegExp(r'^(.+?)\s*(\([^()]+\))$').firstMatch(rawShift.trim());
                          if (match != null) {
                            return pw.Column(
                              mainAxisSize: pw.MainAxisSize.min,
                              children: [
                                smartText(
                                  match.group(1)!.trim(),
                                  textAlign: pw.TextAlign.center,
                                  wrapAtChars: 18,
                                  style: const pw.TextStyle(fontSize: 7.2),
                                ),
                                pw.SizedBox(height: 1),
                                pw.Text(
                                  match.group(2)!.trim(),
                                  textAlign: pw.TextAlign.center,
                                  textDirection: pw.TextDirection.ltr,
                                  style: const pw.TextStyle(fontSize: 6.6, color: PdfColors.grey700),
                                ),
                              ],
                            );
                          }
                          return smartText(
                            rawShift,
                            textAlign: pw.TextAlign.center,
                            wrapAtChars: 18,
                            style: const pw.TextStyle(fontSize: 7.2),
                          );
                        }(),
                      ),
                      // Group
                      cellPad(
                        smartText(
                          r['groupName']?.toString() ?? '-',
                          textAlign: pw.TextAlign.center,
                          wrapAtChars: 15,
                          style: const pw.TextStyle(fontSize: 7.5),
                        ),
                      ),
                      // Clock Time
                      cellPad(
                        _buildPdfClockCellWidget(
                          r['clockTime']?.toString() ?? '-',
                          dict: dict,
                          isRtl: isRtl,
                          isKurdish: isKurdish,
                          hasRecord: hasRecord,
                          fontSize: 7.8,
                          punchColor: PdfColors.blue900,
                        ),
                      ),
                      // Attendance
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(attMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 8,
                            fontWeight: attMins > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                          ),
                        ),
                      ),
                      // Duty
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(dutyMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: const pw.TextStyle(fontSize: 7.8),
                        ),
                      ),
                      // Delay
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(delayMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.8,
                            fontWeight: delayMins > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: delayMins > 0 ? PdfColors.red800 : PdfColors.grey600,
                          ),
                        ),
                      ),
                      // Early Exit
                      cellPad(
                        smartText(
                          _formatPdfMinsHHMM(earlyMins),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.8,
                            fontWeight: earlyMins > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: earlyMins > 0 ? PdfColors.orange900 : PdfColors.grey600,
                          ),
                        ),
                      ),
                      // Overtime
                      cellPad(
                        smartText(
                          otMins > 0 ? '+${_formatPdfMinsHHMM(otMins)}' : '-',
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.8,
                            fontWeight: otMins > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: otMins > 0 ? PdfColors.green800 : PdfColors.grey600,
                          ),
                        ),
                      ),
                      // Status
                      cellPad(
                        smartText(
                          statusLabel,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            fontSize: 7.8,
                            fontWeight: pw.FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ];

                    return pw.TableRow(
                      decoration: pw.BoxDecoration(
                        color: ri.isEven ? PdfColors.white : zebraBg,
                      ),
                      children: orderCols(cells),
                    );
                  }(),

                // Totals Row
                () {
                  pw.Widget totCell(String text, {PdfColor? color}) => pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                        child: smartText(
                          text,
                          textAlign: pw.TextAlign.center,
                          textDirection: text == '-' ? null : pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 8,
                            fontWeight: pw.FontWeight.bold,
                            color: color ?? headerBg,
                          ),
                        ),
                      );
                  final totCells = <pw.Widget>[
                    totCell('${records.length}'),
                    pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                      child: smartText(
                        t('totals_summary_row', 'Total'),
                        style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: headerBg),
                      ),
                    ),
                    totCell('-'),
                    totCell('-'),
                    totCell('-'),
                    totCell('-'),
                    totCell(_formatPdfMinsHHMM(sumAttendance)),
                    totCell(_formatPdfMinsHHMM(sumDuty)),
                    totCell(_formatPdfMinsHHMM(sumDelay), color: sumDelay > 0 ? PdfColors.red800 : null),
                    totCell(_formatPdfMinsHHMM(sumEarly), color: sumEarly > 0 ? PdfColors.orange900 : null),
                    totCell(sumOvertime > 0 ? '+${_formatPdfMinsHHMM(sumOvertime)}' : '-', color: sumOvertime > 0 ? PdfColors.green800 : null),
                    totCell('-'),
                  ];
                  return pw.TableRow(
                    decoration: const pw.BoxDecoration(color: footerRowBg),
                    children: orderCols(totCells),
                  );
                }(),
              ],
            ),
          ];
        },
      ),
    );

    final bytes = await pdf.save();
    final fileName =
        'Daily_Report_${DateFormat('yyyy_MM_dd').format(date)}.pdf';

    await FileSaver.instance.saveFile(
      name: fileName,
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  static Future<void> exportDailyReportToExcel({
    required List<Map<String, dynamic>> records,
    required DateTime date,
    required CompanyProfile? profile,
  }) async {
    final xlsio.Workbook workbook = xlsio.Workbook();
    final xlsio.Worksheet sheet = workbook.worksheets[0];
    sheet.name = 'Daily ${DateFormat('yyyy_MM_dd').format(date)}';

    int row = 1;
    if (profile != null) {
      final logoBytes = _decodeLogoBytes(profile.logoBase64);
      if (logoBytes != null) {
        try {
          final picture = sheet.pictures.addStream(row, 1, logoBytes);
          picture.height = 54;
          picture.width = 54;
          row += 3;
        } catch (e) {
          debugPrint('Could not add image to excel: $e');
        }
      }
      if (profile.name.isNotEmpty) {
        sheet.getRangeByIndex(row, 1).setText(profile.name);
        sheet.getRangeByIndex(row, 1).cellStyle.bold = true;
        sheet.getRangeByIndex(row, 1).cellStyle.fontSize = 13;
        row++;
      }
      if (profile.address.isNotEmpty) {
        sheet.getRangeByIndex(row, 1).setText(profile.address);
        sheet.getRangeByIndex(row, 1).cellStyle.fontSize = 10;
        row++;
      }
    }

    sheet
        .getRangeByIndex(row, 1)
        .setText(
          'Daily Attendance Report - ${DateFormat('yyyy-MM-dd').format(date)}',
        );
    sheet.getRangeByIndex(row, 1).cellStyle.bold = true;
    sheet.getRangeByIndex(row, 1).cellStyle.fontSize = 11;
    row += 2;

    final headers = [
      'Employee Name',
      'Position',
      'Structure',
      'Shift',
      'Group',
      'Clock Time',
      'Attendance (Minutes)',
      'Duty (Minutes)',
      'Delay (Minutes)',
      'Early Exit (Minutes)',
      'Overtime (Minutes)',
      'Status',
    ];

    for (int col = 0; col < headers.length; col++) {
      final cell = sheet.getRangeByIndex(row, col + 1);
      cell.setText(headers[col]);
      cell.cellStyle.bold = true;
    }
    row++;

    for (var r in records) {
      final emp = r['employee'] as CompanyEmployee;
      sheet.getRangeByIndex(row, 1).setText(emp.name);
      sheet.getRangeByIndex(row, 2).setText(emp.position);
      sheet
          .getRangeByIndex(row, 3)
          .setText(r['structureName']?.toString() ?? '-');
      sheet.getRangeByIndex(row, 4).setText(r['shiftName']?.toString() ?? '-');
      sheet.getRangeByIndex(row, 5).setText(r['groupName']?.toString() ?? '-');
      sheet
          .getRangeByIndex(row, 6)
          .setText(r['clockTime']?.toString().replaceAll('\n', ' / ') ?? '-');
      sheet
          .getRangeByIndex(row, 7)
          .setNumber((r['attendance'] as int? ?? 0).toDouble());
      sheet
          .getRangeByIndex(row, 8)
          .setNumber((r['duty'] as int? ?? 0).toDouble());
      sheet
          .getRangeByIndex(row, 9)
          .setNumber((r['delay'] as int? ?? 0).toDouble());
      sheet
          .getRangeByIndex(row, 10)
          .setNumber((r['earlyExit'] as int? ?? 0).toDouble());
      sheet
          .getRangeByIndex(row, 11)
          .setNumber((r['overtime'] as int? ?? 0).toDouble());
      sheet.getRangeByIndex(row, 12).setText(r['status']?.toString() ?? '-');
      row++;
    }

    final List<int> bytes = workbook.saveAsStream();
    workbook.dispose();

    final fileName =
        'Daily_Report_${DateFormat('yyyy_MM_dd').format(date)}.xlsx';
    await FileSaver.instance.saveFile(
      name: fileName,
      bytes: Uint8List.fromList(bytes),
      fileExtension: 'xlsx',
      mimeType: MimeType.microsoftExcel,
    );
  }

  static Future<Map<String, dynamic>> _loadPdfFonts([String? languageCode]) async {
    pw.Font? baseFont;
    pw.Font? boldFont;
    final List<pw.Font> fallbacks = [];
    final bool isKurdish = languageCode == 'ku';

    try {
      if (isKurdish) {
        // Authentic Kurdish typography: UniQaidar as primary base & bold font
        final fontDataUni = await rootBundle.load(
          'assets/fonts/UniQAIDAR_NewsHeadLine_025.ttf',
        );
        final uniFont = pw.Font.ttf(fontDataUni);
        baseFont = uniFont;
        boldFont = uniFont;

        // Classic Kurdish secondary fallback: Speda
        try {
          final fontDataSpeda = await rootBundle.load(
            'assets/fonts/Speda.ttf',
          );
          fallbacks.add(pw.Font.ttf(fontDataSpeda));
        } catch (_) {}

        // Fallbacks for Arabic Presentation Forms and Latin characters
        final fontDataArabic = await rootBundle.load(
          'assets/fonts/NotoSansArabic-Regular.ttf',
        );
        final fontDataArabicBold = await rootBundle.load(
          'assets/fonts/NotoSansArabic-Bold.ttf',
        );
        fallbacks.add(pw.Font.ttf(fontDataArabic));
        fallbacks.add(pw.Font.ttf(fontDataArabicBold));

        final fontDataLatin = await rootBundle.load(
          'assets/fonts/NotoSans-Regular.ttf',
        );
        final fontDataLatinBold = await rootBundle.load(
          'assets/fonts/NotoSans-Bold.ttf',
        );
        fallbacks.add(pw.Font.ttf(fontDataLatin));
        fallbacks.add(pw.Font.ttf(fontDataLatinBold));
      } else {
        final fontDataArabic = await rootBundle.load(
          'assets/fonts/NotoSansArabic-Regular.ttf',
        );
        final fontDataArabicBold = await rootBundle.load(
          'assets/fonts/NotoSansArabic-Bold.ttf',
        );
        baseFont = pw.Font.ttf(fontDataArabic);
        boldFont = pw.Font.ttf(fontDataArabicBold);

        try {
          final fontDataUni = await rootBundle.load(
            'assets/fonts/UniQAIDAR_NewsHeadLine_025.ttf',
          );
          fallbacks.add(pw.Font.ttf(fontDataUni));
        } catch (_) {}

        try {
          final fontDataSpeda = await rootBundle.load(
            'assets/fonts/Speda.ttf',
          );
          fallbacks.add(pw.Font.ttf(fontDataSpeda));
        } catch (_) {}

        final fontDataLatin = await rootBundle.load(
          'assets/fonts/NotoSans-Regular.ttf',
        );
        final fontDataLatinBold = await rootBundle.load(
          'assets/fonts/NotoSans-Bold.ttf',
        );
        fallbacks.add(pw.Font.ttf(fontDataLatin));
        fallbacks.add(pw.Font.ttf(fontDataLatinBold));
      }
    } catch (e) {
      debugPrint(
        'Could not load custom fonts for PDF: $e',
      );
      try {
        final fontDataUni = await rootBundle.load(
          'assets/fonts/UniQAIDAR_NewsHeadLine_025.ttf',
        );
        final uniFont = pw.Font.ttf(fontDataUni);
        baseFont ??= uniFont;
        boldFont ??= uniFont;
      } catch (_) {}
    }
    return {'base': baseFont, 'bold': boldFont, 'fallbacks': fallbacks};
  }

  static Future<void> exportSinglePayslipToPdf({
    required PayrollReport report,
    required DateTime month,
    required CompanyProfile? profile,
    String? structureName,
    String? groupName,
    String? languageCode,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final fonts = await _loadPdfFonts(lang);
    final pw.Font? baseFont = fonts['base'];
    final pw.Font? boldFont = fonts['bold'];
    final List<pw.Font> fallbacks = List<pw.Font>.from(
      fonts['fallbacks'] ?? [],
    );

    final pdfTheme = pw.ThemeData.withFont(
      base: baseFont ?? pw.Font.helvetica(),
      bold: boldFont ?? baseFont ?? pw.Font.helveticaBold(),
      fontFallback: fallbacks,
    );
    final pdf = pw.Document(theme: pdfTheme);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(24),
        textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
        theme: pdfTheme,
        build: (pw.Context context) {
          return pw.Directionality(
            textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
            child: _buildPayslipPdfPage(
              report: report,
              month: month,
              profile: profile,
              structureName: structureName,
              groupName: groupName,
              languageCode: lang,
              baseFont: baseFont,
              boldFont: boldFont,
            ),
          );
        },
      ),
    );

    final bytes = await pdf.save();
    final cleanName = report.employee.name.trim().replaceAll(
      RegExp(r'\s+'),
      '_',
    );
    final fileName =
        'Payslip_${cleanName}_${DateFormat('MM_yyyy').format(month)}.pdf';

    await FileSaver.instance.saveFile(
      name: fileName,
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  static Future<void> exportAllPayslipsToPdf({
    required List<PayrollReport> reports,
    required DateTime month,
    required CompanyProfile? profile,
    required List<OrgStructure> structures,
    required List<EmployeeGroup> groups,
    String? languageCode,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final fonts = await _loadPdfFonts(lang);
    final pw.Font? baseFont = fonts['base'];
    final pw.Font? boldFont = fonts['bold'];
    final List<pw.Font> fallbacks = List<pw.Font>.from(
      fonts['fallbacks'] ?? [],
    );

    final pdfTheme = pw.ThemeData.withFont(
      base: baseFont ?? pw.Font.helvetica(),
      bold: boldFont ?? baseFont ?? pw.Font.helveticaBold(),
      fontFallback: fallbacks,
    );
    final pdf = pw.Document(theme: pdfTheme);

    for (final report in reports) {
      final struct = structures
          .where((s) => s.id == report.employee.structureId)
          .firstOrNull;
      final group = groups
          .where((g) => g.id == report.employee.groupId)
          .firstOrNull;

      pdf.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(24),
          textDirection: isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr,
          theme: pdfTheme,
          build: (pw.Context context) {
            return pw.Directionality(
              textDirection: isRtl
                  ? pw.TextDirection.rtl
                  : pw.TextDirection.ltr,
              child: _buildPayslipPdfPage(
                report: report,
                month: month,
                profile: profile,
                structureName: struct?.name,
                groupName: group?.name,
                languageCode: lang,
                baseFont: baseFont,
                boldFont: boldFont,
              ),
            );
          },
        ),
      );
    }

    final bytes = await pdf.save();
    final fileName = 'All_Payslips_${DateFormat('MMM_yyyy').format(month)}.pdf';

    await FileSaver.instance.saveFile(
      name: fileName,
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  static pw.Widget _buildPayslipPdfPage({
    required PayrollReport report,
    required DateTime month,
    required CompanyProfile? profile,
    String? structureName,
    String? groupName,
    String? languageCode,
    pw.Font? baseFont,
    pw.Font? boldFont,
  }) {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) {
      return dict[key] ?? TranslationKeys.translations['en']?[key] ?? fallback;
    }

    final monthName = t(
      'month_${month.month}',
      DateFormat('MMMM').format(month),
    );
    final monthStr = '$monthName ${month.year}';

    String formatPdfAmount(double amount, String currency) {
      if (currency == 'USD') {
        return '\$${NumberFormat('#,##0.00').format(amount)}';
      } else {
        return '${NumberFormat('#,##0').format(amount)} $currency';
      }
    }

    final logoWidget = _decodePdfLogo(profile, size: 44);

    pw.Widget smartText(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign? textAlign,
      pw.TextDirection? textDirection,
      int? maxLines,
      pw.TextOverflow? overflow,
    }) =>
        _pdfSmartText(
          text,
          isRtl: isRtl,
          preferUniQaidar: lang == 'ku',
          style: style,
          textAlign: textAlign,
          textDirection: textDirection,
          maxLines: maxLines,
          overflow: overflow,
        );

    pw.Widget buildTableRow(
      String label,
      String value, {
      bool isBold = false,
      PdfColor? color,
    }) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2.5),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            smartText(
              label,
              style: pw.TextStyle(
                fontSize: 8.5,
                color: isBold ? PdfColors.black : PdfColors.grey800,
                fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
            smartText(
              value,
              textDirection: pw.TextDirection.ltr,
              style: pw.TextStyle(
                fontSize: 8.5,
                color: color ?? (isBold ? PdfColors.black : PdfColors.grey900),
                fontWeight: isBold ? pw.FontWeight.bold : pw.FontWeight.normal,
              ),
            ),
          ],
        ),
      );
    }

    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        // Company & Document Header
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (logoWidget != null) ...[logoWidget, pw.SizedBox(width: 10)],
                pw.Column(
                  crossAxisAlignment: isRtl
                      ? pw.CrossAxisAlignment.end
                      : pw.CrossAxisAlignment.start,
                  children: [
                    smartText(
                      profile?.name.isNotEmpty == true
                          ? profile!.name
                          : t('app_title', 'COMPANY NAME'),
                      style: pw.TextStyle(
                        fontSize: 14,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('#0F172A'),
                      ),
                    ),
                    if (profile?.address.isNotEmpty == true)
                      smartText(
                        profile!.address,
                        style: const pw.TextStyle(
                          fontSize: 8,
                          color: PdfColors.grey700,
                        ),
                      ),
                    if (profile?.email != null && profile!.email!.isNotEmpty)
                      pw.Row(
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          smartText(
                            '${t('email', 'Email')}: ',
                            style: const pw.TextStyle(
                              fontSize: 8,
                              color: PdfColors.grey700,
                            ),
                          ),
                          smartText(
                            profile.email!,
                            textDirection: pw.TextDirection.ltr,
                            style: const pw.TextStyle(
                              fontSize: 8,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ],
                      ),
                    if (profile?.phone != null && profile!.phone!.isNotEmpty)
                      pw.Row(
                        mainAxisSize: pw.MainAxisSize.min,
                        children: [
                          smartText(
                            '${t('phone', 'Phone')}: ',
                            style: const pw.TextStyle(
                              fontSize: 8,
                              color: PdfColors.grey700,
                            ),
                          ),
                          smartText(
                            profile.phone!,
                            textDirection: pw.TextDirection.ltr,
                            style: const pw.TextStyle(
                              fontSize: 8,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 8,
              ),
              decoration: pw.BoxDecoration(
                color: PdfColor.fromHex('#F8FAFC'),
                borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                border: pw.Border.all(
                  color: PdfColor.fromHex('#CBD5E1'),
                  width: 1,
                ),
              ),
              child: pw.Column(
                crossAxisAlignment: isRtl
                    ? pw.CrossAxisAlignment.start
                    : pw.CrossAxisAlignment.end,
                children: [
                  smartText(
                    t('salary_payslip', 'PAYSLIP'),
                    style: pw.TextStyle(
                      fontSize: 12,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#1E3A8A'),
                    ),
                  ),
                  pw.SizedBox(height: 2),
                  pw.Row(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      smartText(
                        '${t('pay_period', 'Period')}: ',
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.black,
                        ),
                      ),
                      smartText(
                        monthStr,
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.black,
                        ),
                      ),
                    ],
                  ),
                  pw.Row(
                    mainAxisSize: pw.MainAxisSize.min,
                    children: [
                      smartText(
                        '${t('payment_date', 'Date')}: ',
                        style: const pw.TextStyle(
                          fontSize: 7.5,
                          color: PdfColors.grey600,
                        ),
                      ),
                      smartText(
                        DateFormat('yyyy-MM-dd').format(DateTime.now()),
                        textDirection: pw.TextDirection.ltr,
                        style: const pw.TextStyle(
                          fontSize: 7.5,
                          color: PdfColors.grey600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),

        pw.SizedBox(height: 12),
        pw.Divider(thickness: 1, color: PdfColor.fromHex('#E2E8F0')),
        pw.SizedBox(height: 8),

        // Employee Info Box
        pw.Container(
          padding: const pw.EdgeInsets.all(10),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#F8FAFC'),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            border: pw.Border.all(color: PdfColor.fromHex('#E2E8F0'), width: 1),
          ),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    smartText(
                      t('employee_details', 'EMPLOYEE DETAILS'),
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('#64748B'),
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Row(
                      children: [
                        pw.SizedBox(
                          width: 80,
                          child: smartText(
                            '${t('name_label', 'Name')}:',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: smartText(
                            report.employee.name,
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 2),
                    pw.Row(
                      children: [
                        pw.SizedBox(
                          width: 80,
                          child: smartText(
                            '${t('id_label', 'Employee ID')}:',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: smartText(
                            report.employee.id,
                            textDirection: pw.TextDirection.ltr,
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 2),
                    pw.Row(
                      children: [
                        pw.SizedBox(
                          width: 80,
                          child: smartText(
                            '${t('position', 'Position')}:',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: smartText(
                            report.employee.position.isNotEmpty
                                ? report.employee.position
                                : '-',
                            style: const pw.TextStyle(fontSize: 8.5),
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 2),
                    pw.Row(
                      children: [
                        pw.SizedBox(
                          width: 80,
                          child: smartText(
                            '${t('department', 'Department')}:',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: smartText(
                            structureName ?? '-',
                            style: const pw.TextStyle(fontSize: 8.5),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              pw.SizedBox(width: 14),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    smartText(
                      t('attendance_summary', 'ATTENDANCE & SUMMARY'),
                      style: pw.TextStyle(
                        fontSize: 8,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('#64748B'),
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Row(
                      children: [
                        pw.SizedBox(
                          width: 85,
                          child: smartText(
                            '${t('group', 'Group')}:',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: smartText(
                            groupName ?? '-',
                            style: const pw.TextStyle(fontSize: 8.5),
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 2),
                    pw.Row(
                      children: [
                        pw.SizedBox(
                          width: 85,
                          child: smartText(
                            '${t('currency_label', 'Currency')}:',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: smartText(
                            report.currency,
                            textDirection: pw.TextDirection.ltr,
                            style: pw.TextStyle(
                              fontSize: 8.5,
                              fontWeight: pw.FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 2),
                    pw.Row(
                      children: [
                        pw.SizedBox(
                          width: 85,
                          child: smartText(
                            '${t('days_worked', 'Days Worked')}:',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: pw.Row(
                            mainAxisSize: pw.MainAxisSize.min,
                            children: [
                              smartText(
                                '${report.daysWorked} ',
                                textDirection: pw.TextDirection.ltr,
                                style: pw.TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                              smartText(
                                t('unit_days', 'days'),
                                style: pw.TextStyle(
                                  fontSize: 8.5,
                                  fontWeight: pw.FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    pw.SizedBox(height: 2),
                    pw.Row(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.SizedBox(
                          width: 85,
                          child: smartText(
                            '${t('working_hrs', 'Hours')}:',
                            style: const pw.TextStyle(
                              fontSize: 8.5,
                              color: PdfColors.grey700,
                            ),
                          ),
                        ),
                        pw.Expanded(
                          child: pw.Column(
                            crossAxisAlignment: isRtl
                                ? pw.CrossAxisAlignment.end
                                : pw.CrossAxisAlignment.start,
                            children: [
                              pw.Row(
                                mainAxisSize: pw.MainAxisSize.min,
                                children: [
                                  smartText(
                                    '${report.workingHours.toStringAsFixed(1)} ',
                                    textDirection: pw.TextDirection.ltr,
                                    style: pw.TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                  smartText(
                                    t('unit_hrs', 'h'),
                                    style: pw.TextStyle(
                                      fontSize: 8.5,
                                      fontWeight: pw.FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                              if (report.overtimeHours > 0 ||
                                  report.attendanceDeficitHours > 0) ...[
                                pw.SizedBox(height: 1),
                                pw.Row(
                                  mainAxisSize: pw.MainAxisSize.min,
                                  children: [
                                    smartText(
                                      '${t('overtime', 'OT')}: ',
                                      style: const pw.TextStyle(
                                        fontSize: 7.5,
                                        color: PdfColors.grey600,
                                      ),
                                    ),
                                    smartText(
                                      '${report.overtimeHours.toStringAsFixed(1)}h',
                                      textDirection: pw.TextDirection.ltr,
                                      style: const pw.TextStyle(
                                        fontSize: 7.5,
                                        color: PdfColors.grey600,
                                      ),
                                    ),
                                    smartText(
                                      '  |  ',
                                      style: const pw.TextStyle(
                                        fontSize: 7.5,
                                        color: PdfColors.grey400,
                                      ),
                                    ),
                                    smartText(
                                      '${t('deficit', 'Def')}: ',
                                      style: const pw.TextStyle(
                                        fontSize: 7.5,
                                        color: PdfColors.grey600,
                                      ),
                                    ),
                                    smartText(
                                      '${report.attendanceDeficitHours.toStringAsFixed(1)}h',
                                      textDirection: pw.TextDirection.ltr,
                                      style: const pw.TextStyle(
                                        fontSize: 7.5,
                                        color: PdfColors.grey600,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),

        pw.SizedBox(height: 12),

        // Earnings and Deductions Columns
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // EARNINGS
            pw.Expanded(
              child: pw.Container(
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1')),
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(8),
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('#F1F5F9'),
                        borderRadius: const pw.BorderRadius.only(
                          topLeft: pw.Radius.circular(7),
                          topRight: pw.Radius.circular(7),
                        ),
                      ),
                      child: smartText(
                        t('earnings', 'EARNINGS & ADDITIONS'),
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromHex('#0F172A'),
                        ),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Column(
                        children: [
                          buildTableRow(
                            t(
                              'base_salary_calc_by_day',
                              'Base Salary / Calc by Day',
                            ),
                            formatPdfAmount(
                              report.salaryCalcByDay > 0
                                  ? report.salaryCalcByDay
                                  : report.basicSalary,
                              report.currency,
                            ),
                          ),
                          buildTableRow(
                            t('overtime_pay', 'Overtime Pay'),
                            report.overtimeValue > 0
                                ? formatPdfAmount(
                                    report.overtimeValue,
                                    report.currency,
                                  )
                                : '-',
                          ),
                          buildTableRow(
                            t('food_allowance', 'Food Allowance'),
                            report.foodAllowance > 0
                                ? formatPdfAmount(
                                    report.foodAllowance,
                                    report.currency,
                                  )
                                : '-',
                          ),
                          buildTableRow(
                            t(
                              'transportation_allowance',
                              'Transportation Allowance',
                            ),
                            report.transportationAllowance > 0
                                ? formatPdfAmount(
                                    report.transportationAllowance,
                                    report.currency,
                                  )
                                : '-',
                          ),
                          buildTableRow(
                            t('other_allowance', 'Other Allowance'),
                            report.otherAllowance > 0
                                ? formatPdfAmount(
                                    report.otherAllowance,
                                    report.currency,
                                  )
                                : '-',
                          ),
                          buildTableRow(
                            t(
                              'monthly_additions_bonuses',
                              'Monthly Additions / Bonuses',
                            ),
                            report.monthlyAdditions > 0
                                ? formatPdfAmount(
                                    report.monthlyAdditions,
                                    report.currency,
                                  )
                                : '-',
                          ),
                          pw.SizedBox(height: 6),
                          pw.Divider(
                            thickness: 0.8,
                            color: PdfColor.fromHex('#E2E8F0'),
                          ),
                          pw.SizedBox(height: 4),
                          buildTableRow(
                            t('total_gross_earnings', 'TOTAL GROSS EARNINGS'),
                            formatPdfAmount(
                              report.incrementalSalary,
                              report.currency,
                            ),
                            isBold: true,
                            color: PdfColor.fromHex('#059669'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            pw.SizedBox(width: 12),

            // DEDUCTIONS
            pw.Expanded(
              child: pw.Container(
                decoration: pw.BoxDecoration(
                  border: pw.Border.all(color: PdfColor.fromHex('#CBD5E1')),
                  borderRadius: const pw.BorderRadius.all(
                    pw.Radius.circular(8),
                  ),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                  children: [
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: pw.BoxDecoration(
                        color: PdfColor.fromHex('#F1F5F9'),
                        borderRadius: const pw.BorderRadius.only(
                          topLeft: pw.Radius.circular(7),
                          topRight: pw.Radius.circular(7),
                        ),
                      ),
                      child: smartText(
                        t('deductions_title', 'DEDUCTIONS'),
                        style: pw.TextStyle(
                          fontSize: 9,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColor.fromHex('#0F172A'),
                        ),
                      ),
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(10),
                      child: pw.Column(
                        children: [
                          buildTableRow(
                            t(
                              'attendance_deficit_deduction',
                              'Attendance Deficit',
                            ),
                            report.attendanceDeficit > 0
                                ? '-${formatPdfAmount(report.attendanceDeficit, report.currency)}'
                                : '-',
                          ),
                          buildTableRow(
                            t(
                              'penalties_delay_early_exit',
                              'Penalties (Delay/Early Exit)',
                            ),
                            report.monthlyPenalties > 0
                                ? '-${formatPdfAmount(report.monthlyPenalties, report.currency)}'
                                : '-',
                          ),
                          buildTableRow(
                            t(
                              'loans_other_deductions',
                              'Loans / Other Deductions',
                            ),
                            report.monthlyDeductions > 0
                                ? '-${formatPdfAmount(report.monthlyDeductions, report.currency)}'
                                : '-',
                          ),
                          buildTableRow(
                            t(
                              'social_insurance_5_employee',
                              'Social Insurance (5% Employee)',
                            ),
                            report.hasInsurance
                                ? '-${formatPdfAmount(report.insuranceEmployee, report.currency)}'
                                : '-',
                            color: report.hasInsurance
                                ? PdfColor.fromHex('#DC2626')
                                : null,
                          ),
                          if (report.unpaidLeaveDeduction > 0)
                            buildTableRow(
                              '${t('unpaid_leave_deduction', 'Unpaid Leave Deduction')} (${report.unpaidLeaveHours.toStringAsFixed(1)}${t('unit_hrs', 'h')})',
                              '-${formatPdfAmount(report.unpaidLeaveDeduction, report.currency)}',
                              color: PdfColor.fromHex('#DC2626'),
                            ),
                          pw.SizedBox(height: 6),
                          pw.Divider(
                            thickness: 0.8,
                            color: PdfColor.fromHex('#E2E8F0'),
                          ),
                          pw.SizedBox(height: 4),
                          buildTableRow(
                            t('total_deductions', 'TOTAL DEDUCTIONS'),
                            '-${formatPdfAmount(report.decrementalSalary, report.currency)}',
                            isBold: true,
                            color: PdfColor.fromHex('#DC2626'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),

        // Social Insurance Section (if active)
        if (report.hasInsurance) ...[
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.all(8),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#F0F9FF'),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
              border: pw.Border.all(
                color: PdfColor.fromHex('#BAE6FD'),
                width: 1,
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    smartText(
                      t(
                        'social_insurance_box_title',
                        'SOCIAL INSURANCE (SOCIAL SECURITY)',
                      ),
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColor.fromHex('#0369A1'),
                      ),
                    ),
                    pw.Row(
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        smartText(
                          '${t('ins_base_label', 'Ins. Base')}: ',
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#0369A1'),
                          ),
                        ),
                        smartText(
                          formatPdfAmount(
                            report.insuranceSalary,
                            report.currency,
                          ),
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColor.fromHex('#0369A1'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 4),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Row(
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        smartText(
                          '• ${t('ins_emp_contrib_5_desc', 'Employee Contribution (5%): Deducted from salary')}: ',
                          style: const pw.TextStyle(
                            fontSize: 8,
                            color: PdfColors.grey800,
                          ),
                        ),
                        smartText(
                          '-${formatPdfAmount(report.insuranceEmployee, report.currency)}',
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 8,
                            color: PdfColors.grey800,
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                    pw.Row(
                      mainAxisSize: pw.MainAxisSize.min,
                      children: [
                        smartText(
                          '• ${t('ins_comp_contrib_12_desc', 'Company Contribution (12%): Employer Paid (Informational)')}: ',
                          style: pw.TextStyle(
                            fontSize: 8,
                            color: PdfColor.fromHex('#0284C7'),
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                        smartText(
                          formatPdfAmount(
                            report.insuranceCompany,
                            report.currency,
                          ),
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 8,
                            color: PdfColor.fromHex('#0284C7'),
                            fontWeight: pw.FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],

        pw.SizedBox(height: 12),

        // Net Payable Banner
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: pw.BoxDecoration(
            color: PdfColor.fromHex('#ECFDF5'),
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            border: pw.Border.all(
              color: PdfColor.fromHex('#10B981'),
              width: 1.2,
            ),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  smartText(
                    t('net_payable_salary', 'NET PAYABLE SALARY'),
                    style: pw.TextStyle(
                      fontSize: 11,
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColor.fromHex('#047857'),
                    ),
                  ),
                  smartText(
                    t(
                      'gross_minus_deductions_desc',
                      'Gross Earnings - Total Deductions',
                    ),
                    style: const pw.TextStyle(
                      fontSize: 8,
                      color: PdfColors.grey700,
                    ),
                  ),
                ],
              ),
              smartText(
                formatPdfAmount(report.netEarnings, report.currency),
                textDirection: pw.TextDirection.ltr,
                style: pw.TextStyle(
                  fontSize: 18,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColor.fromHex('#065F46'),
                ),
              ),
            ],
          ),
        ),

        pw.SizedBox(height: 24),

        // Signatures
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                smartText(
                  t('employee_signature', 'Employee Signature'),
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.SizedBox(height: 30),
                pw.Container(width: 140, height: 1, color: PdfColors.grey400),
                pw.SizedBox(height: 3),
                smartText(
                  report.employee.name,
                  style: pw.TextStyle(
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                smartText(
                  t('official_stamp_title', 'Authorized HR / Management Stamp'),
                  style: const pw.TextStyle(
                    fontSize: 8.5,
                    color: PdfColors.grey700,
                  ),
                ),
                pw.SizedBox(height: 30),
                pw.Container(width: 160, height: 1, color: PdfColors.grey400),
                pw.SizedBox(height: 3),
                smartText(
                  profile?.name.isNotEmpty == true
                      ? profile!.name
                      : t('administration_title', 'Administration'),
                  style: pw.TextStyle(
                    fontSize: 8,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ],
            ),
          ],
        ),

        pw.Spacer(),

        // Footer note
        pw.Center(
          child: pw.Row(
            mainAxisSize: pw.MainAxisSize.min,
            children: [
              smartText(
                '${t('computer_generated_note', 'This is an official computer-generated payslip.')} - ',
                style: const pw.TextStyle(
                  fontSize: 7,
                  color: PdfColors.grey500,
                ),
              ),
              smartText(
                DateFormat('yyyy-MM-dd - hh:mm a').format(DateTime.now()),
                textDirection: pw.TextDirection.ltr,
                style: const pw.TextStyle(
                  fontSize: 7,
                  color: PdfColors.grey500,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  static Future<void> exportPeriodicReportToExcel({
    required List<PeriodicReportRow> rows,
    required DateTime startDate,
    required DateTime endDate,
    required CompanyProfile? profile,
    String? languageCode,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    final xlsio.Workbook workbook = xlsio.Workbook();
    final xlsio.Worksheet sheet = workbook.worksheets[0];
    sheet.name = t('periodic_report', 'Periodic Report');
    if (isRtl) {
      sheet.isRightToLeft = true;
    }

    int row = 1;
    if (profile != null) {
      final logoBytes = _decodeLogoBytes(profile.logoBase64);
      if (logoBytes != null) {
        try {
          final picture = sheet.pictures.addStream(row, 1, logoBytes);
          picture.height = 54;
          picture.width = 54;
          row += 3;
        } catch (e) {
          debugPrint('Could not add image to excel: $e');
        }
      }
      if (profile.name.isNotEmpty) {
        sheet.getRangeByIndex(row, 1).setText(profile.name);
        sheet.getRangeByIndex(row, 1).cellStyle.bold = true;
        sheet.getRangeByIndex(row, 1).cellStyle.fontSize = 14;
        row++;
      }
      if (profile.address.isNotEmpty) {
        sheet.getRangeByIndex(row, 1).setText(profile.address);
        sheet.getRangeByIndex(row, 1).cellStyle.fontSize = 10;
        row++;
      }
    }

    final startStr = DateFormat('yyyy-MM-dd').format(startDate);
    final endStr = DateFormat('yyyy-MM-dd').format(endDate);
    final reportTitle = t(
      'periodic_report_title',
      'Periodic Attendance & Deficit Report',
    );
    final toWord = t('date_to', isRtl ? (lang == 'ku' ? 'بۆ' : 'إلى') : 'to');
    sheet.getRangeByIndex(row, 1).setText('$reportTitle: $startStr $toWord $endStr');
    sheet.getRangeByIndex(row, 1).cellStyle.bold = true;
    sheet.getRangeByIndex(row, 1).cellStyle.fontSize = 11;
    row += 2;

    final countStr = t('count_col', lang == 'ar' ? 'العدد' : lang == 'ku' ? 'ژمارە' : 'Count');
    final headers = [
      t('id_label', 'ID'),
      t('employee_col', 'Employee Name'),
      t('dept_col', 'Department'),
      t('group_policy_col', 'Group Policy'),
      t('req_hrs_col', 'Required (Hrs)'),
      t('actual_hrs_col', 'Actual (Hrs)'),
      t('deficit_shortage_col', 'Deficit (Hrs)'),
      t('delay_m_col', 'Delay (Mins)'),
      '${t('delay_col', 'Delay')} ($countStr)',
      t('early_exit_m_col', 'Early Exit (Mins)'),
      '${t('early_exit_col', 'Early Exit')} ($countStr)',
      t('penalties_col', 'Penalties'),
      t('extra_time_hrs_col', 'Extra Time (Hrs)'),
      t('overtime_hrs_col', 'Overtime (Hrs)'),
      t('daily_leaves_col', 'Daily Leaves'),
      t('hourly_perm_col', 'Hourly Leaves (Hrs)'),
      t('remaining_annual_col', 'Remaining Annual (Days)'),
      t('absences_col', 'Absences'),
      t('present_days_col', isRtl ? (lang == 'ku' ? 'ڕۆژانی ئامادەبوون' : 'أيام الحضور') : 'Present Days'),
    ];

    for (int col = 0; col < headers.length; col++) {
      final cell = sheet.getRangeByIndex(row, col + 1);
      cell.setText(headers[col]);
      cell.cellStyle.bold = true;
      cell.cellStyle.backColor = '#1E293B';
      cell.cellStyle.fontColor = '#FFFFFF';
    }
    row++;

    double totalReq = 0;
    double totalAct = 0;
    double totalDef = 0;
    int totalDelM = 0;
    int totalDelC = 0;
    int totalEarM = 0;
    int totalEarC = 0;
    double totalPen = 0;
    double totalExtra = 0;
    double totalOt = 0;
    int totalDailyL = 0;
    double totalHourL = 0;
    int totalAbs = 0;
    int totalPres = 0;

    for (var r in rows) {
      sheet.getRangeByIndex(row, 1).setText(r.employee.id);
      sheet.getRangeByIndex(row, 2).setText(r.employee.name);
      sheet.getRangeByIndex(row, 3).setText(r.structureName);
      sheet.getRangeByIndex(row, 4).setText(r.groupName);
      sheet
          .getRangeByIndex(row, 5)
          .setNumber(double.parse(r.requiredHours.toStringAsFixed(1)));
      sheet
          .getRangeByIndex(row, 6)
          .setNumber(double.parse(r.actualWorkedHours.toStringAsFixed(1)));
      sheet
          .getRangeByIndex(row, 7)
          .setNumber(double.parse(r.deficitHours.toStringAsFixed(1)));
      sheet.getRangeByIndex(row, 8).setNumber(r.delayMinutes.toDouble());
      sheet.getRangeByIndex(row, 9).setNumber(r.delayCount.toDouble());
      sheet.getRangeByIndex(row, 10).setNumber(r.earlyExitMinutes.toDouble());
      sheet.getRangeByIndex(row, 11).setNumber(r.earlyExitCount.toDouble());
      sheet
          .getRangeByIndex(row, 12)
          .setNumber(double.parse(r.penaltyDeductions.toStringAsFixed(1)));
      sheet
          .getRangeByIndex(row, 13)
          .setNumber(double.parse(r.extraTimeHours.toStringAsFixed(1)));
      sheet
          .getRangeByIndex(row, 14)
          .setNumber(double.parse(r.totalOvertimeHours.toStringAsFixed(1)));
      sheet.getRangeByIndex(row, 15).setNumber(r.dailyLeaveDays.toDouble());
      sheet
          .getRangeByIndex(row, 16)
          .setNumber(double.parse(r.hourlyLeaveHours.toStringAsFixed(1)));
      sheet
          .getRangeByIndex(row, 17)
          .setNumber(double.parse(r.remainingAnnualDays.toStringAsFixed(1)));
      sheet.getRangeByIndex(row, 18).setNumber(r.absentDays.toDouble());
      sheet.getRangeByIndex(row, 19).setNumber(r.presentDays.toDouble());

      totalReq += r.requiredHours;
      totalAct += r.actualWorkedHours;
      totalDef += r.deficitHours;
      totalDelM += r.delayMinutes;
      totalDelC += r.delayCount;
      totalEarM += r.earlyExitMinutes;
      totalEarC += r.earlyExitCount;
      totalPen += r.penaltyDeductions;
      totalExtra += r.extraTimeHours;
      totalOt += r.totalOvertimeHours;
      totalDailyL += r.dailyLeaveDays;
      totalHourL += r.hourlyLeaveHours;
      totalAbs += r.absentDays;
      totalPres += r.presentDays;

      row++;
    }

    // Totals row
    sheet.getRangeByIndex(row, 1).setText(t('total', 'TOTAL'));
    sheet.getRangeByIndex(row, 1).cellStyle.bold = true;
    sheet
        .getRangeByIndex(row, 5)
        .setNumber(double.parse(totalReq.toStringAsFixed(1)));
    sheet.getRangeByIndex(row, 5).cellStyle.bold = true;
    sheet
        .getRangeByIndex(row, 6)
        .setNumber(double.parse(totalAct.toStringAsFixed(1)));
    sheet.getRangeByIndex(row, 6).cellStyle.bold = true;
    sheet
        .getRangeByIndex(row, 7)
        .setNumber(double.parse(totalDef.toStringAsFixed(1)));
    sheet.getRangeByIndex(row, 7).cellStyle.bold = true;
    sheet.getRangeByIndex(row, 8).setNumber(totalDelM.toDouble());
    sheet.getRangeByIndex(row, 9).setNumber(totalDelC.toDouble());
    sheet.getRangeByIndex(row, 10).setNumber(totalEarM.toDouble());
    sheet.getRangeByIndex(row, 11).setNumber(totalEarC.toDouble());
    sheet
        .getRangeByIndex(row, 12)
        .setNumber(double.parse(totalPen.toStringAsFixed(1)));
    sheet.getRangeByIndex(row, 12).cellStyle.bold = true;
    sheet
        .getRangeByIndex(row, 13)
        .setNumber(double.parse(totalExtra.toStringAsFixed(1)));
    sheet.getRangeByIndex(row, 13).cellStyle.bold = true;
    sheet
        .getRangeByIndex(row, 14)
        .setNumber(double.parse(totalOt.toStringAsFixed(1)));
    sheet.getRangeByIndex(row, 14).cellStyle.bold = true;
    sheet.getRangeByIndex(row, 15).setNumber(totalDailyL.toDouble());
    sheet
        .getRangeByIndex(row, 16)
        .setNumber(double.parse(totalHourL.toStringAsFixed(1)));
    sheet.getRangeByIndex(row, 18).setNumber(totalAbs.toDouble());
    sheet.getRangeByIndex(row, 18).cellStyle.bold = true;
    sheet.getRangeByIndex(row, 19).setNumber(totalPres.toDouble());
    sheet.getRangeByIndex(row, 19).cellStyle.bold = true;

    for (int col = 1; col <= headers.length; col++) {
      sheet.autoFitColumn(col);
    }

    final List<int> bytes = workbook.saveAsStream();
    workbook.dispose();

    final fileName = 'Periodic_Report_${startStr}_to_$endStr.xlsx';
    await FileSaver.instance.saveFile(
      name: fileName,
      bytes: Uint8List.fromList(bytes),
      fileExtension: 'xlsx',
      mimeType: MimeType.microsoftExcel,
    );
  }

  static Future<void> exportPeriodicReportToPdf({
    required List<PeriodicReportRow> rows,
    required DateTime startDate,
    required DateTime endDate,
    required CompanyProfile? profile,
    String? languageCode,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final bool isKurdish = lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    String stripParensUnit(String raw) =>
        raw.replaceAll(RegExp(r'\s*\([^)]*\)'), '').trim();

    final startStr = DateFormat('yyyy-MM-dd').format(startDate);
    final endStr = DateFormat('yyyy-MM-dd').format(endDate);

    final fontMap = await _loadPdfFonts(lang);
    final pw.Font? arabicFont = fontMap['base'];
    final pw.Font? boldArabicFont = fontMap['bold'];
    final List<pw.Font> fontFallbacks = List<pw.Font>.from(fontMap['fallbacks'] ?? []);

    final pdfTheme = pw.ThemeData.withFont(
      base: arabicFont ?? pw.Font.helvetica(),
      bold: boldArabicFont ?? arabicFont ?? pw.Font.helveticaBold(),
      fontFallback: fontFallbacks,
    );
    final pdf = pw.Document(theme: pdfTheme);

    pw.Widget smartText(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign? textAlign,
      pw.TextDirection? textDirection,
      int? maxLines,
      pw.TextOverflow? overflow,
      int? wrapAtChars,
    }) =>
        _pdfSmartText(
          text,
          isRtl: isRtl,
          preferUniQaidar: isKurdish,
          style: style,
          textAlign: textAlign,
          textDirection: textDirection,
          maxLines: maxLines,
          overflow: overflow,
          wrapAtChars: wrapAtChars,
        );

    final logoWidget = _decodePdfLogo(profile, size: 42);
    final toWord = t('date_to', isRtl ? (isKurdish ? 'بۆ' : 'إلى') : 'to');
    final reportTitle = t(
      'periodic_report_title',
      'Periodic Attendance & Deficit Report',
    );
    final genDateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final genLabel = t(
      'generated_date',
      isRtl ? (isKurdish ? 'بەرواری دەرچوون' : 'تاريخ الإنشاء') : 'Generated',
    );
    final daysUnit = t('unit_days_short', 'd');

    double totalReq = 0;
    double totalAct = 0;
    double totalDef = 0;
    int totalDelM = 0;
    int totalDelC = 0;
    int totalEarM = 0;
    int totalEarC = 0;
    double totalPen = 0;
    double totalExtra = 0;
    double totalOt = 0;
    int totalDailyL = 0;
    int totalAbs = 0;

    for (final r in rows) {
      totalReq += r.requiredHours;
      totalAct += r.actualWorkedHours;
      totalDef += r.deficitHours;
      totalDelM += r.delayMinutes;
      totalDelC += r.delayCount;
      totalEarM += r.earlyExitMinutes;
      totalEarC += r.earlyExitCount;
      totalPen += r.penaltyDeductions;
      totalExtra += r.extraTimeHours;
      totalOt += r.totalOvertimeHours;
      totalDailyL += r.dailyLeaveDays;
      totalAbs += r.absentDays;
    }

    final kpiStrip = _buildPdfKpiStrip(
      [
        (label: t('total_deficit_card', 'Total Deficit'), value: _formatPdfHoursHHMM(totalDef, dashOnZero: false), accent: PdfColors.red800, bg: const PdfColor.fromInt(0xFFFEF2F2)),
        (label: t('total_overtime_card', 'Total Overtime'), value: _formatPdfHoursHHMM(totalOt, dashOnZero: false), accent: PdfColors.green800, bg: const PdfColor.fromInt(0xFFECFDF5)),
        (label: t('delays_early_exits_card', 'Delays & Early Exits'), value: '${_formatPdfMinsHHMM(totalDelM, dashOnZero: false)} / ${_formatPdfMinsHHMM(totalEarM, dashOnZero: false)}', accent: PdfColors.amber800, bg: const PdfColor.fromInt(0xFFFFFBEB)),
        (label: t('penalties_deductions_card', 'Penalties'), value: totalPen > 0 ? '${totalPen.toStringAsFixed(1)} $daysUnit' : '0', accent: PdfColors.purple800, bg: const PdfColor.fromInt(0xFFF5F3FF)),
        (label: t('absences_leaves_card', 'Absences / Leaves'), value: '$totalAbs / $totalDailyL', accent: PdfColors.indigo800, bg: const PdfColor.fromInt(0xFFEEF2FF)),
        (label: t('workforce_kpi', 'Employees'), value: '${rows.length}', accent: PdfColors.blueGrey800, bg: const PdfColor.fromInt(0xFFF8FAFC)),
      ],
      isRtl: isRtl,
      isKurdish: isKurdish,
    );

    final colDefs = <({String header, double flex})>[
      (header: '#', flex: 0.45),
      (header: t('employee_col', 'Employee'), flex: 1.95),
      (header: t('dept_col', 'Department'), flex: 1.25),
      (header: stripParensUnit(t('req_hrs_col', 'Req.')), flex: 0.85),
      (header: stripParensUnit(t('actual_hrs_col', 'Actual')), flex: 0.85),
      (header: t('deficit_shortage_col', 'Deficit'), flex: 1.0),
      (header: stripParensUnit(t('extra_time_hrs_col', 'Extra')), flex: 0.85),
      (header: stripParensUnit(t('overtime_hrs_col', 'Overtime')), flex: 0.9),
      (header: stripParensUnit(t('delay_m_col', 'Delay')), flex: 1.0),
      (header: stripParensUnit(t('early_exit_m_col', 'Early Exit')), flex: 1.05),
      (header: t('penalties_col', 'Penalties'), flex: 0.85),
      (header: t('daily_leaves_col', 'Leaves'), flex: 0.85),
      (header: t('absences_col', 'Absences'), flex: 0.85),
    ];

    List<T> orderCols<T>(List<T> list) => isRtl ? list.reversed.toList() : list;
    final orderedDefs = orderCols(colDefs);
    final columnWidths = <int, pw.TableColumnWidth>{
      for (int i = 0; i < orderedDefs.length; i++) i: pw.FlexColumnWidth(orderedDefs[i].flex),
    };

    const headerBg = PdfColor.fromInt(0xFF0F172A);
    const zebraBg = PdfColor.fromInt(0xFFF8FAFC);
    const footerRowBg = PdfColor.fromInt(0xFFEEF2F7);

    final dateRangeSubtitle = pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: isRtl
          ? [
              pw.Text(
                endStr,
                textDirection: pw.TextDirection.ltr,
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.blueGrey800),
              ),
              pw.SizedBox(width: 4),
              smartText(
                toWord,
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.blueGrey800),
              ),
              pw.SizedBox(width: 4),
              pw.Text(
                startStr,
                textDirection: pw.TextDirection.ltr,
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.blueGrey800),
              ),
            ]
          : [
              pw.Text(
                startStr,
                textDirection: pw.TextDirection.ltr,
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.blueGrey800),
              ),
              pw.SizedBox(width: 4),
              smartText(
                toWord,
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.blueGrey800),
              ),
              pw.SizedBox(width: 4),
              pw.Text(
                endStr,
                textDirection: pw.TextDirection.ltr,
                style: const pw.TextStyle(fontSize: 9, color: PdfColors.blueGrey800),
              ),
            ],
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape.copyWith(
          marginLeft: 16,
          marginRight: 16,
          marginTop: 14,
          marginBottom: 16,
        ),
        textDirection: pw.TextDirection.ltr,
        theme: pdfTheme,
        footer: (ctx) => _buildExecutivePdfFooter(
          ctx,
          dict: dict,
          isRtl: isRtl,
          isKurdish: isKurdish,
        ),
        build: (pw.Context context) {
          return [
            _buildExecutivePdfHeader(
              profile: profile,
              logoWidget: logoWidget,
              reportTitle: reportTitle,
              subtitleWidget: dateRangeSubtitle,
              genLabel: genLabel,
              genDateStr: genDateStr,
              isRtl: isRtl,
              isKurdish: isKurdish,
            ),
            pw.SizedBox(height: 8),
            kpiStrip,
            pw.SizedBox(height: 8),

            // Clean Executive Table (horizontal row lines only)
            pw.Table(
              columnWidths: columnWidths,
              defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
              border: const pw.TableBorder(
                top: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.45),
              ),
              children: [
                // Repeating Header Row
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: headerBg),
                  children: orderedDefs
                      .map(
                        (d) => pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                          child: smartText(
                            d.header,
                            textAlign: pw.TextAlign.center,
                            wrapAtChars: d.flex >= 1.2 ? 18 : 13,
                            style: pw.TextStyle(
                              fontSize: (d.header.length > 14 && d.flex < 1.15) ? 7.2 : 7.8,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),

                // Employee Rows
                for (int ri = 0; ri < rows.length; ri++)
                  () {
                    final r = rows[ri];
                    pw.Widget cellPad(pw.Widget child) => pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                          child: child,
                        );

                    final cells = <pw.Widget>[
                      // #
                      cellPad(
                        pw.Text(
                          '${ri + 1}',
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: const pw.TextStyle(fontSize: 7.4, color: PdfColors.grey700),
                        ),
                      ),
                      // Employee
                      cellPad(
                        pw.Column(
                          crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
                          mainAxisSize: pw.MainAxisSize.min,
                          children: [
                            smartText(
                              r.employee.name,
                              wrapAtChars: 26,
                              style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: headerBg),
                            ),
                            if (r.employee.position.isNotEmpty)
                              smartText(
                                r.employee.position,
                                wrapAtChars: 26,
                                style: const pw.TextStyle(fontSize: 6.7, color: PdfColors.grey600),
                              ),
                          ],
                        ),
                      ),
                      // Department
                      cellPad(
                        smartText(
                          r.structureName.isNotEmpty ? r.structureName : '-',
                          textAlign: pw.TextAlign.center,
                          wrapAtChars: 16,
                          style: const pw.TextStyle(fontSize: 7.4, color: PdfColors.blueGrey800),
                        ),
                      ),
                      // Required
                      cellPad(
                        pw.Text(
                          _formatPdfHoursHHMM(r.requiredHours, dashOnZero: false),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.blueGrey700),
                        ),
                      ),
                      // Actual
                      cellPad(
                        pw.Text(
                          _formatPdfHoursHHMM(r.actualWorkedHours, dashOnZero: false),
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(fontSize: 7.6, fontWeight: pw.FontWeight.bold, color: headerBg),
                        ),
                      ),
                      // Deficit
                      cellPad(
                        pw.Text(
                          r.deficitHours > 0 ? '-${_formatPdfHoursHHMM(r.deficitHours, dashOnZero: false)}' : '-',
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: r.deficitHours > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: r.deficitHours > 0 ? PdfColors.red800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Extra Time
                      cellPad(
                        pw.Text(
                          r.extraTimeHours > 0 ? '+${_formatPdfHoursHHMM(r.extraTimeHours, dashOnZero: false)}' : '-',
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: r.extraTimeHours > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: r.extraTimeHours > 0 ? PdfColors.teal800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Overtime
                      cellPad(
                        pw.Text(
                          r.totalOvertimeHours > 0 ? '+${_formatPdfHoursHHMM(r.totalOvertimeHours, dashOnZero: false)}' : '-',
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: r.totalOvertimeHours > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: r.totalOvertimeHours > 0 ? PdfColors.green800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Delay
                      cellPad(
                        pw.Text(
                          r.delayMinutes > 0 ? '${_formatPdfMinsHHMM(r.delayMinutes)} (${r.delayCount}x)' : '-',
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.4,
                            fontWeight: r.delayMinutes > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: r.delayMinutes > 0 ? PdfColors.amber900 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Early Exit
                      cellPad(
                        pw.Text(
                          r.earlyExitMinutes > 0 ? '${_formatPdfMinsHHMM(r.earlyExitMinutes)} (${r.earlyExitCount}x)' : '-',
                          textAlign: pw.TextAlign.center,
                          textDirection: pw.TextDirection.ltr,
                          style: pw.TextStyle(
                            fontSize: 7.4,
                            fontWeight: r.earlyExitMinutes > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: r.earlyExitMinutes > 0 ? PdfColors.deepOrange800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Penalties
                      cellPad(
                        smartText(
                          r.penaltyDeductions > 0 ? '${r.penaltyDeductions.toStringAsFixed(1)} $daysUnit' : '-',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            fontSize: 7.4,
                            fontWeight: r.penaltyDeductions > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: r.penaltyDeductions > 0 ? PdfColors.purple800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Daily Leaves
                      cellPad(
                        smartText(
                          r.dailyLeaveDays > 0 ? '${r.dailyLeaveDays} $daysUnit' : '-',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            fontSize: 7.4,
                            color: r.dailyLeaveDays > 0 ? PdfColors.indigo800 : PdfColors.grey500,
                          ),
                        ),
                      ),
                      // Absences
                      cellPad(
                        smartText(
                          r.absentDays > 0 ? '${r.absentDays} $daysUnit' : '-',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            fontSize: 7.4,
                            fontWeight: r.absentDays > 0 ? pw.FontWeight.bold : pw.FontWeight.normal,
                            color: r.absentDays > 0 ? PdfColors.red900 : PdfColors.grey500,
                          ),
                        ),
                      ),
                    ];

                    return pw.TableRow(
                      decoration: pw.BoxDecoration(
                        color: ri.isEven ? PdfColors.white : zebraBg,
                      ),
                      children: orderCols(cells),
                    );
                  }(),

                // Totals Row
                () {
                  pw.Widget totCell(String txt, {PdfColor color = headerBg, bool ltr = true}) => pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                        child: smartText(
                          txt,
                          textAlign: pw.TextAlign.center,
                          textDirection: ltr ? pw.TextDirection.ltr : null,
                          style: pw.TextStyle(fontSize: 7.7, fontWeight: pw.FontWeight.bold, color: color),
                        ),
                      );
                  final totalCells = <pw.Widget>[
                    totCell('${rows.length}'),
                    totCell(t('totals_summary_row', t('total', 'TOTAL')), ltr: false),
                    totCell('-'),
                    totCell(_formatPdfHoursHHMM(totalReq, dashOnZero: false)),
                    totCell(_formatPdfHoursHHMM(totalAct, dashOnZero: false)),
                    totCell(totalDef > 0 ? '-${_formatPdfHoursHHMM(totalDef, dashOnZero: false)}' : '-', color: PdfColors.red800),
                    totCell(totalExtra > 0 ? '+${_formatPdfHoursHHMM(totalExtra, dashOnZero: false)}' : '-', color: PdfColors.teal800),
                    totCell(totalOt > 0 ? '+${_formatPdfHoursHHMM(totalOt, dashOnZero: false)}' : '-', color: PdfColors.green800),
                    totCell(totalDelM > 0 ? '${_formatPdfMinsHHMM(totalDelM)} (${totalDelC}x)' : '-', color: PdfColors.amber900),
                    totCell(totalEarM > 0 ? '${_formatPdfMinsHHMM(totalEarM)} (${totalEarC}x)' : '-', color: PdfColors.deepOrange800),
                    totCell(totalPen > 0 ? '${totalPen.toStringAsFixed(1)} $daysUnit' : '-', color: PdfColors.purple800, ltr: false),
                    totCell(totalDailyL > 0 ? '$totalDailyL $daysUnit' : '-', color: PdfColors.indigo800, ltr: false),
                    totCell(totalAbs > 0 ? '$totalAbs $daysUnit' : '-', color: PdfColors.red900, ltr: false),
                  ];
                  return pw.TableRow(
                    decoration: const pw.BoxDecoration(color: footerRowBg),
                    children: orderCols(totalCells),
                  );
                }(),
              ],
            ),
            pw.SizedBox(height: 14),

            // Signatures Section
            () {
              final prepCol = pw.Column(
                crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.end : pw.CrossAxisAlignment.start,
                children: [
                  smartText(
                    '${t('prepared_by_label', 'Prepared By')}: ___________________',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                  pw.SizedBox(height: 3),
                  smartText(
                    t('hr_department_label', 'HR Department'),
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                ],
              );
              final appCol = pw.Column(
                crossAxisAlignment: isRtl ? pw.CrossAxisAlignment.start : pw.CrossAxisAlignment.end,
                children: [
                  smartText(
                    '${t('approved_by_label', 'Approved By')}: ___________________',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                  pw.SizedBox(height: 3),
                  smartText(
                    t('general_manager_label', 'General Manager'),
                    style: const pw.TextStyle(fontSize: 7.5, color: PdfColors.grey600),
                  ),
                ],
              );
              return pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: isRtl ? [appCol, prepCol] : [prepCol, appCol],
              );
            }(),
          ];
        },
      ),
    );

    final List<int> bytes = await pdf.save();
    final fileName = 'Periodic_Report_${startStr}_to_$endStr.pdf';
    await FileSaver.instance.saveFile(
      name: fileName,
      bytes: Uint8List.fromList(bytes),
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  /// Builds the Employee Info Report PDF bytes containing ONLY [selectedFieldKeys]
  /// in the user-configured section/field order (reused by both PDF save and Print).
  static Future<Uint8List> buildEmployeeInfoPdfBytes({
    required List<Map<String, String>> rows,
    required List<EmployeeInfoFieldDef> selectedFields,
    required CompanyProfile? profile,
    String? languageCode,
    String? filterSummary,
    int totalEmployees = 0,
    int activeCount = 0,
    int insuredCount = 0,
    int completeDocsCount = 0,
    int faceEnrolledCount = 0,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final bool isKurdish = lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    final fontMap = await _loadPdfFonts(lang);
    final pw.Font? baseFont = fontMap['base'];
    final pw.Font? boldFont = fontMap['bold'];
    final List<pw.Font> fallbacks = List<pw.Font>.from(fontMap['fallbacks'] ?? []);

    final pdfTheme = pw.ThemeData.withFont(
      base: baseFont ?? pw.Font.helvetica(),
      bold: boldFont ?? baseFont ?? pw.Font.helveticaBold(),
      fontFallback: fallbacks,
    );
    final pdf = pw.Document(theme: pdfTheme);

    pw.Widget smartText(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign? textAlign,
      pw.TextDirection? textDirection,
      int? maxLines,
      pw.TextOverflow? overflow,
      int? wrapAtChars,
    }) =>
        _pdfSmartText(
          text,
          isRtl: isRtl,
          preferUniQaidar: isKurdish,
          style: style,
          textAlign: textAlign,
          textDirection: textDirection,
          maxLines: maxLines,
          overflow: overflow,
          wrapAtChars: wrapAtChars,
        );

    final fieldsToRender = selectedFields.isEmpty
        ? EmployeeInfoReportSchema.fields.where((f) => f.defaultSelected).toList()
        : selectedFields;

    // Auto-scale typography cleanly when many optional fields are checked
    final colCount = fieldsToRender.length;
    final double headerFontSize = colCount > 18 ? 5.9 : (colCount > 13 ? 6.6 : 7.4);
    final double cellFontSize = colCount > 18 ? 5.7 : (colCount > 13 ? 6.4 : 7.2);
    final double cellHPad = colCount > 16 ? 2.0 : 3.2;

    final genDateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final genLabel = t(
      'generated_date',
      isRtl ? (isKurdish ? 'بەرواری دەرچوون' : 'تاريخ الإنشاء') : 'Generated',
    );
    final logoWidget = _decodePdfLogo(profile, size: 40);

    final kpiStrip = _buildPdfKpiStrip(
      [
        (label: t('workforce_kpi', 'Employees'), value: '$totalEmployees', accent: PdfColors.blueGrey800, bg: const PdfColor.fromInt(0xFFF8FAFC)),
        (label: t('active_status', 'Active'), value: '$activeCount', accent: PdfColors.green800, bg: const PdfColor.fromInt(0xFFECFDF5)),
        (label: t('insured_only', 'Insured'), value: '$insuredCount', accent: PdfColors.indigo800, bg: const PdfColor.fromInt(0xFFEEF2FF)),
        (label: t('docs_complete_filter', 'Complete Docs'), value: '$completeDocsCount', accent: PdfColors.teal800, bg: const PdfColor.fromInt(0xFFF0FDFA)),
        (label: t('face_enrolled_filter', 'Face ID'), value: '$faceEnrolledCount', accent: PdfColors.blue800, bg: const PdfColor.fromInt(0xFFEFF6FF)),
      ],
      isRtl: isRtl,
      isKurdish: isKurdish,
      compact: true,
    );

    final List<({String header, double flex, EmployeeInfoFieldDef? def})> colDefs = [
      (header: '#', flex: 0.42, def: null),
      for (final f in fieldsToRender)
        (header: t(f.labelKey, f.labelFallback), flex: f.pdfFlex, def: f),
    ];

    List<T> orderCols<T>(List<T> list) => isRtl ? list.reversed.toList() : list;
    final orderedDefs = orderCols(colDefs);
    final columnWidths = <int, pw.TableColumnWidth>{
      for (int i = 0; i < orderedDefs.length; i++)
        i: pw.FlexColumnWidth(orderedDefs[i].flex),
    };

    const headerBg = PdfColor.fromInt(0xFF0F172A);
    const zebraBg = PdfColor.fromInt(0xFFF8FAFC);

    final subtitleText = (filterSummary != null && filterSummary.trim().isNotEmpty)
        ? filterSummary.trim()
        : t('emp_info_report_subtitle', 'Employee Info Report');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape.copyWith(
          marginLeft: 12,
          marginRight: 12,
          marginTop: 12,
          marginBottom: 14,
        ),
        textDirection: pw.TextDirection.ltr,
        theme: pdfTheme,
        footer: (ctx) => _buildExecutivePdfFooter(
          ctx,
          dict: dict,
          isRtl: isRtl,
          isKurdish: isKurdish,
        ),
        build: (pw.Context context) {
          return [
            _buildExecutivePdfHeader(
              profile: profile,
              logoWidget: logoWidget,
              reportTitle: t('employee_info_report', 'Employee Info Report'),
              subtitleWidget: smartText(
                subtitleText,
                textAlign: isRtl ? pw.TextAlign.left : pw.TextAlign.right,
                style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.blueGrey700),
              ),
              genLabel: genLabel,
              genDateStr: genDateStr,
              isRtl: isRtl,
              isKurdish: isKurdish,
            ),
            pw.SizedBox(height: 6),
            kpiStrip,
            pw.SizedBox(height: 6),
            pw.Table(
              columnWidths: columnWidths,
              defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
              border: const pw.TableBorder(
                top: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
                horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.4),
              ),
              children: [
                pw.TableRow(
                  repeat: true,
                  decoration: const pw.BoxDecoration(color: headerBg),
                  children: orderedDefs
                      .map(
                        (d) => pw.Padding(
                          padding: pw.EdgeInsets.symmetric(horizontal: cellHPad, vertical: 4.5),
                          child: smartText(
                            d.header,
                            textAlign: pw.TextAlign.center,
                            wrapAtChars: d.flex >= 1.3 ? 18 : 12,
                            style: pw.TextStyle(
                              fontSize: headerFontSize,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                for (int ri = 0; ri < rows.length; ri++)
                  pw.TableRow(
                    decoration: pw.BoxDecoration(
                      color: ri.isEven ? PdfColors.white : zebraBg,
                    ),
                    children: [
                      for (final d in orderedDefs)
                        pw.Padding(
                          padding: pw.EdgeInsets.symmetric(horizontal: cellHPad, vertical: 3.5),
                          child: () {
                            if (d.def == null) {
                              return pw.Text(
                                '${ri + 1}',
                                textAlign: pw.TextAlign.center,
                                textDirection: pw.TextDirection.ltr,
                                style: pw.TextStyle(fontSize: cellFontSize, color: PdfColors.grey700),
                              );
                            }
                            final val = rows[ri][d.def!.key] ?? '-';
                            final hasRtlChars = _hasArabicOrKurdish(val);
                            final isPureLtr = !hasRtlChars &&
                                (d.def!.isNumeric ||
                                    d.def!.key == 'email' ||
                                    d.def!.key == 'currency');
                            return smartText(
                              val,
                              textAlign: d.def!.key == 'name'
                                  ? (isRtl ? pw.TextAlign.right : pw.TextAlign.left)
                                  : pw.TextAlign.center,
                              textDirection: isPureLtr ? pw.TextDirection.ltr : null,
                              wrapAtChars: d.def!.key == 'name' || d.def!.key == 'address'
                                  ? 22
                                  : (d.def!.key == 'email' ? null : 16),
                              style: pw.TextStyle(
                                fontSize: cellFontSize,
                                fontWeight: d.def!.key == 'name'
                                    ? pw.FontWeight.bold
                                    : pw.FontWeight.normal,
                                color: val == '-'
                                    ? PdfColors.grey500
                                    : (d.def!.key == 'name' ? headerBg : PdfColors.blueGrey900),
                              ),
                            );
                          }(),
                        ),
                    ],
                  ),
              ],
            ),
          ];
        },
      ),
    );

    return Uint8List.fromList(await pdf.save());
  }

  static Future<void> exportEmployeeInfoToPdf({
    required List<Map<String, String>> rows,
    required List<EmployeeInfoFieldDef> selectedFields,
    required CompanyProfile? profile,
    String? languageCode,
    String? filterSummary,
    int totalEmployees = 0,
    int activeCount = 0,
    int insuredCount = 0,
    int completeDocsCount = 0,
    int faceEnrolledCount = 0,
  }) async {
    final bytes = await buildEmployeeInfoPdfBytes(
      rows: rows,
      selectedFields: selectedFields,
      profile: profile,
      languageCode: languageCode,
      filterSummary: filterSummary,
      totalEmployees: totalEmployees,
      activeCount: activeCount,
      insuredCount: insuredCount,
      completeDocsCount: completeDocsCount,
      faceEnrolledCount: faceEnrolledCount,
    );
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await FileSaver.instance.saveFile(
      name: 'Employee_Info_Report_$stamp',
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  static Future<void> printEmployeeInfoReport({
    required List<Map<String, String>> rows,
    required List<EmployeeInfoFieldDef> selectedFields,
    required CompanyProfile? profile,
    String? languageCode,
    String? filterSummary,
    int totalEmployees = 0,
    int activeCount = 0,
    int insuredCount = 0,
    int completeDocsCount = 0,
    int faceEnrolledCount = 0,
  }) async {
    final bytes = await buildEmployeeInfoPdfBytes(
      rows: rows,
      selectedFields: selectedFields,
      profile: profile,
      languageCode: languageCode,
      filterSummary: filterSummary,
      totalEmployees: totalEmployees,
      activeCount: activeCount,
      insuredCount: insuredCount,
      completeDocsCount: completeDocsCount,
      faceEnrolledCount: faceEnrolledCount,
    );
    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await Printing.layoutPdf(
      onLayout: (_) async => bytes,
      name: 'Employee_Info_Report_$stamp.pdf',
    );
  }

  static Future<void> exportEmployeeInfoToExcel({
    required List<Map<String, String>> rows,
    required List<EmployeeInfoFieldDef> selectedFields,
    required CompanyProfile? profile,
    String? languageCode,
    String? filterSummary,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    final fieldsToRender = selectedFields.isEmpty
        ? EmployeeInfoReportSchema.fields.where((f) => f.defaultSelected).toList()
        : selectedFields;

    final workbook = xlsio.Workbook();
    final sheet = workbook.worksheets[0];
    final sheetTitle = t('employee_info_report', 'Employee Info');
    sheet.name = sheetTitle.length > 30 ? sheetTitle.substring(0, 30) : sheetTitle;
    sheet.isRightToLeft = isRtl;

    int rowOffset = 1;
    final totalCols = fieldsToRender.length + 1;

    final logoBytes = _decodeLogoBytes(profile?.logoBase64);
    if (logoBytes != null) {
      try {
        final picture = sheet.pictures.addStream(rowOffset, 1, logoBytes);
        picture.height = 54;
        picture.width = 54;
        rowOffset += 3;
      } catch (e) {
        debugPrint('Could not add image to excel: $e');
      }
    }

    final titleRange = sheet.getRangeByIndex(rowOffset, 1, rowOffset, totalCols);
    titleRange.merge();
    titleRange.setText(
      '${profile?.name.isNotEmpty == true ? "${profile!.name} — " : ""}$sheetTitle',
    );
    titleRange.cellStyle.bold = true;
    titleRange.cellStyle.fontSize = 14;
    titleRange.cellStyle.fontColor = '#0F172A';
    rowOffset++;

    if (profile != null && profile.address.isNotEmpty) {
      final addrRange = sheet.getRangeByIndex(rowOffset, 1, rowOffset, totalCols);
      addrRange.merge();
      addrRange.setText(profile.address);
      addrRange.cellStyle.fontSize = 10;
      addrRange.cellStyle.fontColor = '#475569';
      rowOffset++;
    }

    final metaRange = sheet.getRangeByIndex(rowOffset, 1, rowOffset, totalCols);
    metaRange.merge();
    final genStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    metaRange.setText(
      filterSummary != null && filterSummary.trim().isNotEmpty
          ? '$filterSummary   |   $genStr'
          : genStr,
    );
    metaRange.cellStyle.fontSize = 10;
    metaRange.cellStyle.fontColor = '#475569';
    rowOffset += 2;

    // Header Row
    final headers = <String>['#', ...fieldsToRender.map((f) => t(f.labelKey, f.labelFallback))];
    for (int c = 0; c < headers.length; c++) {
      final cell = sheet.getRangeByIndex(rowOffset, c + 1);
      cell.setText(headers[c]);
      cell.cellStyle.bold = true;
      cell.cellStyle.backColor = '#0F172A';
      cell.cellStyle.fontColor = '#FFFFFF';
      cell.cellStyle.hAlign = xlsio.HAlignType.center;
      cell.cellStyle.vAlign = xlsio.VAlignType.center;
      cell.columnWidth = c == 0 ? 6 : fieldsToRender[c - 1].excelWidth;
    }
    sheet.setRowHeightInPixels(rowOffset, 28);
    rowOffset++;

    for (int i = 0; i < rows.length; i++) {
      final r = rows[i];
      final rowColor = i.isEven ? '#FFFFFF' : '#F8FAFC';

      final numCell = sheet.getRangeByIndex(rowOffset, 1);
      numCell.setNumber((i + 1).toDouble());
      numCell.cellStyle.hAlign = xlsio.HAlignType.center;
      numCell.cellStyle.backColor = rowColor;

      for (int c = 0; c < fieldsToRender.length; c++) {
        final field = fieldsToRender[c];
        final val = r[field.key] ?? '-';
        final cell = sheet.getRangeByIndex(rowOffset, c + 2);
        cell.setText(val);
        cell.cellStyle.backColor = rowColor;
        cell.cellStyle.vAlign = xlsio.VAlignType.center;
        cell.cellStyle.hAlign = field.key == 'name'
            ? (isRtl ? xlsio.HAlignType.right : xlsio.HAlignType.left)
            : xlsio.HAlignType.center;
      }
      sheet.setRowHeightInPixels(rowOffset, 22);
      rowOffset++;
    }

    final List<int> bytes = workbook.saveAsStream();
    workbook.dispose();

    final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());
    await FileSaver.instance.saveFile(
      name: 'Employee_Info_Report_$stamp',
      bytes: Uint8List.fromList(bytes),
      fileExtension: 'xlsx',
      mimeType: MimeType.microsoftExcel,
    );
  }

  // --- KPI Summary & Individual Employee Scorecard Exports (Web/Windows HR) ---
  static Future<Uint8List> buildKpiSummaryPdfBytes({
    required List<EmployeeKpiScorecard> scorecards,
    required DateTime month,
    required KpiConfig config,
    required CompanyProfile? profile,
    String? languageCode,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final bool isKurdish = lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    final fontMap = await _loadPdfFonts(lang);
    final pw.Font? baseFont = fontMap['base'];
    final pw.Font? boldFont = fontMap['bold'];
    final List<pw.Font> fallbacks = List<pw.Font>.from(fontMap['fallbacks'] ?? []);

    final pdfTheme = pw.ThemeData.withFont(
      base: baseFont ?? pw.Font.helvetica(),
      bold: boldFont ?? baseFont ?? pw.Font.helveticaBold(),
      fontFallback: fallbacks,
    );
    final pdf = pw.Document(theme: pdfTheme);

    pw.Widget st(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign? textAlign,
      pw.TextDirection? textDirection,
      int? maxLines,
    }) =>
        _pdfSmartText(
          text,
          isRtl: isRtl,
          preferUniQaidar: isKurdish,
          style: style,
          textAlign: textAlign,
          textDirection: textDirection,
          maxLines: maxLines,
        );

    final localizedMonth =
        t('month_${month.month}', DateFormat('MMMM').format(month));
    final String periodDisplay;
    if (config.evaluationCycle == 'quarterly') {
      final q = ((month.month - 1) ~/ 3) + 1;
      periodDisplay = isKurdish
          ? 'چارەکی $q - ${month.year}'
          : (isRtl ? 'الربع $q - ${month.year}' : 'Q$q ${month.year}');
    } else if (config.evaluationCycle == 'annual') {
      periodDisplay = isKurdish
          ? 'ساڵانە - ${month.year}'
          : (isRtl ? 'سنوي - ${month.year}' : '${month.year}');
    } else {
      periodDisplay = '$localizedMonth ${month.year}';
    }
    final genDateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final genLabel = t(
      'generated_date',
      isRtl ? (isKurdish ? 'بەرواری دەرچوون' : 'تاريخ الإنشاء') : 'Generated',
    );
    final logoWidget = _decodePdfLogo(profile, size: 40);

    final count = scorecards.length;
    final avgFinal = count == 0
        ? 0.0
        : scorecards.fold(0.0, (a, b) => a + b.finalScore) / count;
    final avgAtt = count == 0
        ? 0.0
        : scorecards.fold(0.0, (a, b) => a + b.attendanceRate) / count;
    final evalCount = scorecards.where((s) => s.hasEvaluation).length;
    final attnCount = scorecards
        .where((s) => s.finalScore < config.alertLowScoreThreshold)
        .length;

    final kpiStrip = _buildPdfKpiStrip(
      [
        (label: t('workforce_kpi', 'Employees'), value: '$count', accent: PdfColors.blueGrey800, bg: const PdfColor.fromInt(0xFFF8FAFC)),
        (label: t('kpi_avg_score', 'Avg KPI'), value: '${avgFinal.toStringAsFixed(1)}%', accent: PdfColors.teal800, bg: const PdfColor.fromInt(0xFFF0FDFA)),
        (label: t('kpi_attendance_rate', 'Attendance'), value: '${avgAtt.toStringAsFixed(1)}%', accent: PdfColors.blue800, bg: const PdfColor.fromInt(0xFFEFF6FF)),
        (label: t('kpi_evaluated', 'Evaluated'), value: '$evalCount / $count', accent: PdfColors.indigo800, bg: const PdfColor.fromInt(0xFFEEF2FF)),
        (label: t('kpi_needs_attention', 'Attention'), value: '$attnCount', accent: PdfColors.red800, bg: const PdfColor.fromInt(0xFFFEF2F2)),
      ],
      isRtl: isRtl,
      isKurdish: isKurdish,
      compact: true,
    );

    final colDefs = <({String header, double flex})>[
      (header: '#', flex: 0.42),
      (header: t('employee_col', 'Employee'), flex: 1.9),
      (header: t('dept_col', 'Department'), flex: 1.2),
      (header: t('kpi_attendance_rate', 'Att %'), flex: 0.78),
      (header: t('kpi_hours_score', 'Hours'), flex: 0.78),
      (header: t('kpi_discipline_score', 'Disc.'), flex: 0.78),
      (header: t('kpi_compliance_score', 'Comp.'), flex: 0.78),
      (header: t('kpi_supervisor_score', 'Sup.'), flex: 0.8),
      (header: t('kpi_final_score', 'Final'), flex: 0.85),
      (header: t('kpi_grade', 'Grade'), flex: 0.65),
    ];

    List<T> orderCols<T>(List<T> list) => isRtl ? list.reversed.toList() : list;
    final orderedDefs = orderCols(colDefs);
    final columnWidths = <int, pw.TableColumnWidth>{
      for (int i = 0; i < orderedDefs.length; i++)
        i: pw.FlexColumnWidth(orderedDefs[i].flex),
    };

    const headerBg = PdfColor.fromInt(0xFF0F172A);
    const zebraBg = PdfColor.fromInt(0xFFF8FAFC);

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.landscape.copyWith(
          marginLeft: 14,
          marginRight: 14,
          marginTop: 14,
          marginBottom: 14,
        ),
        textDirection: pw.TextDirection.ltr,
        theme: pdfTheme,
        footer: (ctx) => _buildExecutivePdfFooter(
          ctx,
          dict: dict,
          isRtl: isRtl,
          isKurdish: isKurdish,
        ),
        build: (_) => [
          _buildExecutivePdfHeader(
            profile: profile,
            logoWidget: logoWidget,
            reportTitle: t('kpi_dashboard', 'KPI & Performance Report'),
            subtitleWidget: st(
              periodDisplay,
              textAlign: isRtl ? pw.TextAlign.left : pw.TextAlign.right,
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.blueGrey700),
            ),
            genLabel: genLabel,
            genDateStr: genDateStr,
            isRtl: isRtl,
            isKurdish: isKurdish,
          ),
          pw.SizedBox(height: 6),
          kpiStrip,
          pw.SizedBox(height: 6),
          pw.Table(
            columnWidths: columnWidths,
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            border: const pw.TableBorder(
              top: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
              bottom: pw.BorderSide(color: PdfColors.grey400, width: 0.7),
              horizontalInside: pw.BorderSide(color: PdfColors.grey300, width: 0.4),
            ),
            children: [
              pw.TableRow(
                repeat: true,
                decoration: const pw.BoxDecoration(color: headerBg),
                children: orderedDefs
                    .map(
                      (d) => pw.Padding(
                        padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                        child: st(
                          d.header,
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            fontSize: 7.5,
                            fontWeight: pw.FontWeight.bold,
                            color: PdfColors.white,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              ...scorecards.asMap().entries.map((entry) {
                final i = entry.key;
                final sc = entry.value;
                final rowValues = <String>[
                  '${i + 1}',
                  sc.employee.name,
                  sc.structureName,
                  '${sc.attendanceScore.toStringAsFixed(0)}%',
                  '${sc.hoursScore.toStringAsFixed(0)}%',
                  '${sc.disciplineScore.toStringAsFixed(0)}%',
                  '${sc.complianceScore.toStringAsFixed(0)}%',
                  sc.hasEvaluation
                      ? '${sc.supervisorScore!.toStringAsFixed(0)}%'
                      : '-',
                  '${sc.finalScore.toStringAsFixed(1)}%',
                  sc.grade,
                ];
                final orderedVals = orderCols(rowValues);
                return pw.TableRow(
                  decoration: i.isOdd ? const pw.BoxDecoration(color: zebraBg) : null,
                  children: orderedVals.asMap().entries.map((ce) {
                    final isName = (isRtl ? ce.key == rowValues.length - 2 : ce.key == 1);
                    final isDept = (isRtl ? ce.key == rowValues.length - 3 : ce.key == 2);
                    final isFinal = (isRtl ? ce.key == 1 : ce.key == rowValues.length - 2);
                    final isTextCol = isName || isDept;
                    return pw.Padding(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                      child: st(
                        ce.value,
                        textAlign: isName
                            ? (isRtl ? pw.TextAlign.right : pw.TextAlign.left)
                            : pw.TextAlign.center,
                        textDirection: isTextCol ? null : pw.TextDirection.ltr,
                        style: pw.TextStyle(
                          fontSize: 7.2,
                          fontWeight: (isName || isFinal)
                              ? pw.FontWeight.bold
                              : pw.FontWeight.normal,
                          color: PdfColors.grey900,
                        ),
                      ),
                    );
                  }).toList(),
                );
              }),
            ],
          ),
        ],
      ),
    );

    return Uint8List.fromList(await pdf.save());
  }

  static Future<void> exportKpiSummaryToPdf({
    required List<EmployeeKpiScorecard> scorecards,
    required DateTime month,
    required KpiConfig config,
    required CompanyProfile? profile,
    String? languageCode,
  }) async {
    final bytes = await buildKpiSummaryPdfBytes(
      scorecards: scorecards,
      month: month,
      config: config,
      profile: profile,
      languageCode: languageCode,
    );
    final stamp = DateFormat('yyyyMM').format(month);
    await FileSaver.instance.saveFile(
      name: 'KPI_Summary_$stamp',
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  static Future<Uint8List> buildEmployeeKpiScorecardPdfBytes({
    required EmployeeKpiScorecard scorecard,
    required DateTime month,
    required KpiConfig config,
    required CompanyProfile? profile,
    String? languageCode,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final bool isKurdish = lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    final fontMap = await _loadPdfFonts(lang);
    final pw.Font? baseFont = fontMap['base'];
    final pw.Font? boldFont = fontMap['bold'];
    final List<pw.Font> fallbacks = List<pw.Font>.from(fontMap['fallbacks'] ?? []);

    final pdfTheme = pw.ThemeData.withFont(
      base: baseFont ?? pw.Font.helvetica(),
      bold: boldFont ?? baseFont ?? pw.Font.helveticaBold(),
      fontFallback: fallbacks,
    );
    final pdf = pw.Document(theme: pdfTheme);

    pw.Widget st(
      String text, {
      pw.TextStyle? style,
      pw.TextAlign? textAlign,
      pw.TextDirection? textDirection,
    }) =>
        _pdfSmartText(
          text,
          isRtl: isRtl,
          preferUniQaidar: isKurdish,
          style: style,
          textAlign: textAlign,
          textDirection: textDirection,
        );

    final logoWidget = _decodePdfLogo(profile, size: 42);
    final localizedMonth =
        t('month_${month.month}', DateFormat('MMMM').format(month));
    final String periodDisplay;
    if (config.evaluationCycle == 'quarterly') {
      final q = ((month.month - 1) ~/ 3) + 1;
      periodDisplay = isKurdish
          ? 'چارەکی $q - ${month.year}'
          : (isRtl ? 'الربع $q - ${month.year}' : 'Q$q ${month.year}');
    } else if (config.evaluationCycle == 'annual') {
      periodDisplay = isKurdish
          ? 'ساڵانە - ${month.year}'
          : (isRtl ? 'سنوي - ${month.year}' : '${month.year}');
    } else {
      periodDisplay = '$localizedMonth ${month.year}';
    }
    final genDateStr = DateFormat('yyyy-MM-dd HH:mm').format(DateTime.now());
    final genLabel = t(
      'generated_date',
      isRtl ? (isKurdish ? 'بەرواری دەرچوون' : 'تاريخ الإنشاء') : 'Generated',
    );
    final yesStr = t('yes_label', isKurdish ? 'بەڵێ' : (isRtl ? 'نعم' : 'Yes'));
    final noStr = t('no_label', isKurdish ? 'نەخێر' : (isRtl ? 'لا' : 'No'));
    final dayUnit = isKurdish ? 'ڕۆژ' : (isRtl ? 'يوم' : 'd');
    final hrUnit = isKurdish ? 'کاتژمێر' : (isRtl ? 'ساعة' : 'h');
    final lateLabel = t('late_kpi', isKurdish ? 'دواکەوتن' : (isRtl ? 'تأخير' : 'late'));
    final absentLabel = t('absent', isKurdish ? 'نەهاتوو' : (isRtl ? 'غياب' : 'absent'));
    final penLabel = t('penalties_col', isKurdish ? 'سزا' : (isRtl ? 'عقوبات' : 'penalty'));
    final docsLabel = t('docs_attached_col', isKurdish ? 'دۆکیومێنت' : (isRtl ? 'الوثائق' : 'Docs'));
    final insLabel = isKurdish ? 'دڵنیایی' : (isRtl ? 'ضمان' : 'Ins');
    final faceLabel = t('face_id', 'Face ID');

    final eval = scorecard.evaluation;
    final kpiStrip = _buildPdfKpiStrip(
      [
        (label: t('kpi_final_score', 'Final KPI'), value: '${scorecard.finalScore.toStringAsFixed(1)}%', accent: PdfColors.teal900, bg: const PdfColor.fromInt(0xFFE6FFFA)),
        (label: t('kpi_grade', 'Grade'), value: scorecard.grade, accent: PdfColors.indigo900, bg: const PdfColor.fromInt(0xFFEEF2FF)),
        (label: t('kpi_auto_score', 'Auto'), value: '${scorecard.autoCompositeScore.toStringAsFixed(1)}%', accent: PdfColors.blue900, bg: const PdfColor.fromInt(0xFFEFF6FF)),
        (label: t('kpi_supervisor_score', 'Supervisor'), value: eval != null ? '${eval.overallRating.toStringAsFixed(1)}%' : '-', accent: PdfColors.amber900, bg: const PdfColor.fromInt(0xFFFFFBEB)),
      ],
      isRtl: isRtl,
      isKurdish: isKurdish,
    );

    pw.TableRow metricRow(
      String label,
      String val, {
      String? subDetail,
      bool isHeader = false,
    }) {
      final cells = [
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: pw.Column(
            crossAxisAlignment: isRtl
                ? pw.CrossAxisAlignment.end
                : pw.CrossAxisAlignment.start,
            children: [
              st(
                label,
                textAlign: isRtl ? pw.TextAlign.right : pw.TextAlign.left,
                style: pw.TextStyle(
                  fontSize: 9,
                  fontWeight: isHeader ? pw.FontWeight.bold : pw.FontWeight.normal,
                  color: isHeader ? PdfColors.white : PdfColors.grey900,
                ),
              ),
              if (subDetail != null && subDetail.isNotEmpty) ...[
                pw.SizedBox(height: 1.5),
                st(
                  subDetail,
                  textAlign: isRtl ? pw.TextAlign.right : pw.TextAlign.left,
                  style: const pw.TextStyle(
                    fontSize: 7.5,
                    color: PdfColors.blueGrey600,
                  ),
                ),
              ],
            ],
          ),
        ),
        pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: st(
            val,
            textAlign: pw.TextAlign.center,
            textDirection: pw.TextDirection.ltr,
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: isHeader ? PdfColors.white : PdfColors.blueGrey900,
            ),
          ),
        ),
      ];
      return pw.TableRow(
        decoration: isHeader
            ? const pw.BoxDecoration(color: PdfColor.fromInt(0xFF0F172A))
            : null,
        children: isRtl ? cells.reversed.toList() : cells,
      );
    }

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4.copyWith(
          marginLeft: 20,
          marginRight: 20,
          marginTop: 20,
          marginBottom: 20,
        ),
        textDirection: pw.TextDirection.ltr,
        theme: pdfTheme,
        footer: (ctx) => _buildExecutivePdfFooter(
          ctx,
          dict: dict,
          isRtl: isRtl,
          isKurdish: isKurdish,
        ),
        build: (_) => [
          _buildExecutivePdfHeader(
            profile: profile,
            logoWidget: logoWidget,
            reportTitle: t('kpi_scorecard_pdf', 'Employee KPI Scorecard'),
            subtitleWidget: st(
              '${scorecard.employee.name} (${scorecard.structureName})  |  $periodDisplay',
              textAlign: isRtl ? pw.TextAlign.left : pw.TextAlign.right,
              style: const pw.TextStyle(fontSize: 9, color: PdfColors.blueGrey700),
            ),
            genLabel: genLabel,
            genDateStr: genDateStr,
            isRtl: isRtl,
            isKurdish: isKurdish,
          ),
          pw.SizedBox(height: 10),
          kpiStrip,
          pw.SizedBox(height: 12),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.6),
            columnWidths: isRtl
                ? const {0: pw.FlexColumnWidth(1.0), 1: pw.FlexColumnWidth(3.0)}
                : const {0: pw.FlexColumnWidth(3.0), 1: pw.FlexColumnWidth(1.0)},
            children: [
              metricRow(
                t('kpi_auto_score', 'Auto Performance Pillars'),
                '${scorecard.autoCompositeScore.toStringAsFixed(1)}%',
                isHeader: true,
              ),
              metricRow(
                '${t('kpi_attendance_rate', 'Attendance & Punctuality')} (${config.attendanceWeight.toStringAsFixed(0)}%)',
                '${scorecard.attendanceScore.toStringAsFixed(1)}%',
                subDetail: '${scorecard.presentDays}/${scorecard.scheduledDays} $dayUnit  |  $lateLabel: ${scorecard.delayCount}',
              ),
              metricRow(
                '${t('kpi_hours_score', 'Hours Fulfillment')} (${config.hoursWeight.toStringAsFixed(0)}%)',
                '${scorecard.hoursScore.toStringAsFixed(1)}%',
                subDetail: '${scorecard.actualHours.toStringAsFixed(1)} / ${scorecard.requiredHours.toStringAsFixed(1)} $hrUnit',
              ),
              metricRow(
                '${t('kpi_discipline_score', 'Discipline')} (${config.disciplineWeight.toStringAsFixed(0)}%)',
                '${scorecard.disciplineScore.toStringAsFixed(1)}%',
                subDetail: '$absentLabel: ${scorecard.absentDays} $dayUnit  |  $penLabel: ${scorecard.penaltyDays.toStringAsFixed(1)} $dayUnit',
              ),
              metricRow(
                '${t('kpi_compliance_score', 'Compliance & Documents')} (${config.complianceWeight.toStringAsFixed(0)}%)',
                '${scorecard.complianceScore.toStringAsFixed(1)}%',
                subDetail: '$docsLabel: ${scorecard.attachedDocsCount}/3  |  $insLabel: ${scorecard.hasInsurance ? yesStr : noStr}  |  $faceLabel: ${scorecard.hasFaceId ? yesStr : noStr}',
              ),
            ],
          ),
          if (eval != null) ...[
            pw.SizedBox(height: 14),
            pw.Table(
              border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.6),
              columnWidths: isRtl
                  ? const {0: pw.FlexColumnWidth(1.0), 1: pw.FlexColumnWidth(3.0)}
                  : const {0: pw.FlexColumnWidth(3.0), 1: pw.FlexColumnWidth(1.0)},
              children: [
                metricRow(
                  '${t('kpi_supervisor_score', 'Supervisor Evaluation')} (${config.supervisorWeight.toStringAsFixed(0)}%) - ${eval.evaluatorName}',
                  '${eval.overallRating.toStringAsFixed(1)}%',
                  isHeader: true,
                ),
                ...config.criteria.map((c) {
                  final r = eval.ratings[c.id] ?? 0;
                  return metricRow(c.labelFor(lang), '$r / 5');
                }),
              ],
            ),
            if (eval.strengths.isNotEmpty || eval.improvements.isNotEmpty || eval.comment.isNotEmpty) ...[
              pw.SizedBox(height: 10),
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(10),
                decoration: pw.BoxDecoration(
                  color: const PdfColor.fromInt(0xFFF8FAFC),
                  borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                  border: pw.Border.all(color: PdfColors.grey300, width: 0.6),
                ),
                child: pw.Column(
                  crossAxisAlignment: isRtl
                      ? pw.CrossAxisAlignment.end
                      : pw.CrossAxisAlignment.start,
                  children: [
                    if (eval.strengths.isNotEmpty) ...[
                      st(
                        '${t('kpi_strengths', 'Strengths')}: ${eval.strengths}',
                        textAlign: isRtl ? pw.TextAlign.right : pw.TextAlign.left,
                        style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey900),
                      ),
                      if (eval.improvements.isNotEmpty || eval.comment.isNotEmpty)
                        pw.SizedBox(height: 4),
                    ],
                    if (eval.improvements.isNotEmpty) ...[
                      st(
                        '${t('kpi_improvements', 'Improvements')}: ${eval.improvements}',
                        textAlign: isRtl ? pw.TextAlign.right : pw.TextAlign.left,
                        style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey900),
                      ),
                      if (eval.comment.isNotEmpty) pw.SizedBox(height: 4),
                    ],
                    if (eval.comment.isNotEmpty)
                      st(
                        '${t('kpi_comment', 'Notes')}: ${eval.comment}',
                        textAlign: isRtl ? pw.TextAlign.right : pw.TextAlign.left,
                        style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey900),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );

    return Uint8List.fromList(await pdf.save());
  }

  static Future<void> exportEmployeeKpiScorecardToPdf({
    required EmployeeKpiScorecard scorecard,
    required DateTime month,
    required KpiConfig config,
    required CompanyProfile? profile,
    String? languageCode,
  }) async {
    final bytes = await buildEmployeeKpiScorecardPdfBytes(
      scorecard: scorecard,
      month: month,
      config: config,
      profile: profile,
      languageCode: languageCode,
    );
    final stamp = DateFormat('yyyyMM').format(month);
    final safeName = scorecard.employee.name.replaceAll(RegExp(r'[^\w\-]+'), '_');
    await FileSaver.instance.saveFile(
      name: 'KPI_Scorecard_${safeName}_$stamp',
      bytes: bytes,
      fileExtension: 'pdf',
      mimeType: MimeType.pdf,
    );
  }

  static Future<void> exportKpiReportToExcel({
    required List<EmployeeKpiScorecard> scorecards,
    required DateTime month,
    required CompanyProfile? profile,
    String? languageCode,
  }) async {
    final lang = languageCode ?? 'en';
    final bool isRtl = lang == 'ar' || lang == 'ku';
    final dict =
        TranslationKeys.translations[lang] ??
        TranslationKeys.translations['en']!;
    String t(String key, [String fallback = '']) => dict[key] ?? fallback;

    final workbook = xlsio.Workbook();
    final sheet = workbook.worksheets[0];
    sheet.name = 'KPI ${DateFormat('MMM_yyyy').format(month)}';
    sheet.isRightToLeft = isRtl;

    int row = 1;
    final logoBytes = _decodeLogoBytes(profile?.logoBase64);
    if (logoBytes != null) {
      try {
        final pic = sheet.pictures.addStream(row, 1, logoBytes);
        pic.height = 54;
        pic.width = 54;
        row += 3;
      } catch (e) {
        debugPrint('Could not add logo to KPI excel: $e');
      }
    }
    if (profile != null && profile.name.isNotEmpty) {
      sheet.getRangeByIndex(row, 1).setText(profile.name);
      sheet.getRangeByIndex(row, 1).cellStyle.bold = true;
      sheet.getRangeByIndex(row, 1).cellStyle.fontSize = 14;
      row++;
    }
    sheet
        .getRangeByIndex(row, 1)
        .setText('${t('kpi_dashboard', 'KPI & Performance')} - ${DateFormat('MMMM yyyy').format(month)}');
    sheet.getRangeByIndex(row, 1).cellStyle.bold = true;
    row += 2;

    final headers = [
      '#',
      t('employee_col', 'Employee'),
      t('dept_col', 'Department'),
      t('kpi_attendance_rate', 'Attendance Score %'),
      t('kpi_hours_score', 'Hours Score %'),
      t('kpi_discipline_score', 'Discipline Score %'),
      t('kpi_compliance_score', 'Compliance Score %'),
      t('kpi_auto_score', 'Auto Score %'),
      t('kpi_supervisor_score', 'Supervisor %'),
      t('kpi_final_score', 'Final KPI %'),
      t('kpi_grade', 'Grade'),
      t('present', 'Present Days'),
      t('absent', 'Absent Days'),
      t('delay_col', 'Delay Mins'),
      t('overtime_col', 'OT Hours'),
      t('kpi_suggest_bonus', 'Suggested Bonus'),
    ];
    for (int c = 0; c < headers.length; c++) {
      final cell = sheet.getRangeByIndex(row, c + 1);
      cell.setText(headers[c]);
      cell.cellStyle.bold = true;
      cell.cellStyle.backColor = '#0F172A';
      cell.cellStyle.fontColor = '#FFFFFF';
      cell.cellStyle.hAlign = xlsio.HAlignType.center;
      cell.columnWidth = c == 1 ? 26 : (c == 2 ? 20 : 14);
    }
    row++;

    for (int i = 0; i < scorecards.length; i++) {
      final sc = scorecards[i];
      sheet.getRangeByIndex(row, 1).setNumber((i + 1).toDouble());
      sheet.getRangeByIndex(row, 2).setText(sc.employee.name);
      sheet.getRangeByIndex(row, 3).setText(sc.structureName);
      sheet.getRangeByIndex(row, 4).setNumber(double.parse(sc.attendanceScore.toStringAsFixed(1)));
      sheet.getRangeByIndex(row, 5).setNumber(double.parse(sc.hoursScore.toStringAsFixed(1)));
      sheet.getRangeByIndex(row, 6).setNumber(double.parse(sc.disciplineScore.toStringAsFixed(1)));
      sheet.getRangeByIndex(row, 7).setNumber(double.parse(sc.complianceScore.toStringAsFixed(1)));
      sheet.getRangeByIndex(row, 8).setNumber(double.parse(sc.autoCompositeScore.toStringAsFixed(1)));
      if (sc.hasEvaluation) {
        sheet.getRangeByIndex(row, 9).setNumber(double.parse(sc.supervisorScore!.toStringAsFixed(1)));
      } else {
        sheet.getRangeByIndex(row, 9).setText('-');
      }
      sheet.getRangeByIndex(row, 10).setNumber(double.parse(sc.finalScore.toStringAsFixed(1)));
      sheet.getRangeByIndex(row, 11).setText(sc.grade);
      sheet.getRangeByIndex(row, 12).setNumber(sc.presentDays.toDouble());
      sheet.getRangeByIndex(row, 13).setNumber(sc.absentDays.toDouble());
      sheet.getRangeByIndex(row, 14).setNumber(sc.delayMinutes.toDouble());
      sheet.getRangeByIndex(row, 15).setNumber(double.parse(sc.overtimeHours.toStringAsFixed(1)));
      sheet.getRangeByIndex(row, 16).setText(
            sc.suggestedBonusAmount > 0
                ? '${NumberFormat('#,##0').format(sc.suggestedBonusAmount.round())} ${sc.suggestedBonusCurrency}'
                : '-',
          );
      row++;
    }

    final bytes = workbook.saveAsStream();
    workbook.dispose();
    final stamp = DateFormat('yyyyMM').format(month);
    await FileSaver.instance.saveFile(
      name: 'KPI_Report_$stamp',
      bytes: Uint8List.fromList(bytes),
      fileExtension: 'xlsx',
      mimeType: MimeType.microsoftExcel,
    );
  }
}
