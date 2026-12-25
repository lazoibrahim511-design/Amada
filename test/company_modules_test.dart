import 'package:flutter_test/flutter_test.dart';
import 'package:attendance_app/models/company_license.dart';

void main() {
  group('AppModules & CompanyLicense module permissions', () {
    test('legacy license with null enabledModules allows all modules', () {
      final lic = CompanyLicense(
        companyId: 'legacy',
        companyCode: 'legacy',
        companyName: 'Legacy Co',
        subscriptionStartDate: DateTime(2026, 1, 1),
        subscriptionExpiresAt: DateTime(2027, 1, 1),
      );

      expect(lic.enabledModules, isNull);
      for (final key in AppModules.allKeys) {
        expect(lic.isModuleEnabled(key), isTrue, reason: 'Expected $key enabled');
      }
      expect(lic.enabledModulesCount, AppModules.all.length);
      expect(lic.disabledModuleKeys, isEmpty);

      final map = lic.toMap();
      expect(map.containsKey('enabledModules'), isFalse);

      final restored = CompanyLicense.fromMap(map, 'legacy');
      expect(restored.enabledModules, isNull);
      expect(restored.isModuleEnabled(AppModules.payroll), isTrue);
      expect(restored.isModuleEnabled(AppModules.kpi), isTrue);
    });

    test('explicit enabledModules list restricts disabled modules across serialization', () {
      final allowed = AppModules.allKeys
          .where((k) => k != AppModules.payroll && k != AppModules.kpi)
          .toList();

      final lic = CompanyLicense(
        companyId: 'acme',
        companyCode: 'acme',
        companyName: 'Acme Corp',
        subscriptionStartDate: DateTime(2026, 1, 1),
        subscriptionExpiresAt: DateTime(2027, 1, 1),
        enabledModules: allowed,
      );

      expect(lic.isModuleEnabled(AppModules.payroll), isFalse);
      expect(lic.isModuleEnabled(AppModules.kpi), isFalse);
      expect(lic.isModuleEnabled(AppModules.dailyReport), isTrue);
      expect(lic.enabledModulesCount, AppModules.all.length - 2);
      expect(lic.disabledModuleKeys, containsAll([AppModules.payroll, AppModules.kpi]));

      final restored = CompanyLicense.fromMap(lic.toMap(), 'acme');
      expect(restored.isModuleEnabled(AppModules.payroll), isFalse);
      expect(restored.isModuleEnabled(AppModules.kpi), isFalse);
      expect(restored.isModuleEnabled(AppModules.structures), isTrue);
    });

    test('copyWith preserves enabledModules unless overrideModules is true', () {
      final base = CompanyLicense(
        companyId: 'c1',
        companyCode: 'c1',
        companyName: 'Client 1',
        subscriptionStartDate: DateTime(2026, 1, 1),
        subscriptionExpiresAt: DateTime(2027, 1, 1),
        enabledModules: const [AppModules.history, AppModules.requests],
      );

      final renamed = base.copyWith(companyName: 'Client One');
      expect(renamed.enabledModules, equals([AppModules.history, AppModules.requests]));

      final updated = base.copyWith(
        enabledModules: const [AppModules.history, AppModules.payroll],
        overrideModules: true,
      );
      expect(updated.isModuleEnabled(AppModules.payroll), isTrue);
      expect(updated.isModuleEnabled(AppModules.requests), isFalse);

      final resetAll = base.copyWith(enabledModules: null, overrideModules: true);
      expect(resetAll.enabledModules, isNull);
      expect(resetAll.isModuleEnabled(AppModules.kpi), isTrue);
    });

    test('plan presets return valid known module keys', () {
      for (final plan in const ['Starter', 'Standard', 'Professional', 'Enterprise']) {
        final preset = AppModules.presetForPlan(plan);
        expect(preset, isNotEmpty);
        for (final key in preset) {
          expect(AppModules.findByKey(key), isNotNull, reason: 'Unknown key $key in $plan');
        }
      }
      expect(AppModules.presetForPlan('Starter'), isNot(contains(AppModules.payroll)));
      expect(AppModules.presetForPlan('Starter'), isNot(contains(AppModules.kpi)));
      expect(AppModules.presetForPlan('Enterprise').length, AppModules.all.length);
    });
  });
}
