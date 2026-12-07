import 'package:flutter_test/flutter_test.dart';
import 'package:xloop_invoice/features/vehicle/domain/entities/maintenance_service_type.dart';

void main() {
  group('MaintenanceServiceType.renamed', () {
    test('renames records of the old type, ignoring case and spaces', () {
      expect(
        MaintenanceServiceType.renamed(
          ' tyre CHANGE ',
          'Tyre change',
          'Tyre change (4 Wheels)',
        ),
        'Tyre change (4 Wheels)',
      );
    });

    test('renames extension audit rows and keeps their prefix', () {
      expect(
        MaintenanceServiceType.renamed(
          'Extension: Tyre change',
          'Tyre change',
          'Tyre change (4 Wheels)',
        ),
        'Extension: Tyre change (4 Wheels)',
      );
    });

    test('leaves records of other types alone', () {
      expect(
        MaintenanceServiceType.renamed(
          'Tyre Rotation',
          'Tyre change',
          'Tyre change (4 Wheels)',
        ),
        isNull,
      );
      expect(
        MaintenanceServiceType.renamed(
          'Extension: Tyre Rotation',
          'Tyre change',
          'Tyre change (4 Wheels)',
        ),
        isNull,
      );
    });

    test('old engine-oil names move with the engine-oil type', () {
      for (final old in ['Engine Oil', 'Oil filter', 'Engine Oil & Filter']) {
        expect(
          MaintenanceServiceType.renamed(
            old,
            'Engine Oil & Filter',
            'Engine Oil & Filter (Synthetic)',
          ),
          'Engine Oil & Filter (Synthetic)',
        );
      }
    });
  });

  group('MaintenanceServiceType.renameInHistory', () {
    test('rewrites only matching records and keeps their other fields', () {
      final history = <dynamic>[
        {'serviceType': 'Tyre change', 'mileage': 1000, 'cost': 50.0},
        {'serviceType': 'Extension: Tyre change', 'mileage': 1200},
        {'serviceType': 'Gear Oil', 'mileage': 1500},
        {'mileage': 1600},
      ];

      final out = MaintenanceServiceType.renameInHistory(
        history,
        'Tyre change',
        'Tyre change (4 Wheels)',
      )!;

      expect(out[0], {
        'serviceType': 'Tyre change (4 Wheels)',
        'mileage': 1000,
        'cost': 50.0,
      });
      expect(out[1]['serviceType'], 'Extension: Tyre change (4 Wheels)');
      expect(identical(out[2], history[2]), isTrue);
      expect(identical(out[3], history[3]), isTrue);
      // The stored list itself is not modified
      expect((history[0] as Map)['serviceType'], 'Tyre change');
    });

    test('returns null when nothing belongs to the type', () {
      expect(
        MaintenanceServiceType.renameInHistory(
          [
            {'serviceType': 'Gear Oil'},
          ],
          'Tyre change',
          'Tyre change (4 Wheels)',
        ),
        isNull,
      );
      expect(
        MaintenanceServiceType.renameInHistory(null, 'a', 'b'),
        isNull,
      );
    });
  });
}
