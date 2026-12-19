import 'package:flutter_test/flutter_test.dart';
import 'package:saydaliati/models/pharmacy.dart';

void main() {
  group('Pharmacy', () {
    test('haversine distance Algiers landmarks roughly correct', () {
      // Grande Poste ≈ 36.7755, 3.0588 ; ~2.4 km north of default center
      final d = Pharmacy.haversineDistance(36.7538, 3.0588, 36.7755, 3.0588);
      expect(d, greaterThan(2000));
      expect(d, lessThan(3000));
    });

    test('fromOverpass parses node and open hours', () {
      final element = {
        'type': 'node',
        'id': 123,
        'lat': 36.75,
        'lon': 3.05,
        'tags': {
          'name': 'Pharmacie Test',
          'amenity': 'pharmacy',
          'opening_hours': '24/7',
          'phone': '+213555',
          'addr:street': 'Rue Didouche',
          'addr:housenumber': '12',
          'addr:city': 'Alger',
        },
      };
      final p = Pharmacy.fromOverpass(
        element,
        userLat: 36.7538,
        userLng: 3.0588,
      );
      expect(p.name, 'Pharmacie Test');
      expect(p.alwaysOpen, isTrue);
      expect(p.openStatus, OpenStatus.alwaysOpen);
      expect(p.phone, '+213555');
      expect(p.address, contains('Didouche'));
      expect(p.distanceMeters, isNotNull);
    });

    test('unknown hours stay unknown not closed', () {
      final element = {
        'type': 'node',
        'id': 1,
        'lat': 36.75,
        'lon': 3.05,
        'tags': {'name': 'No Hours', 'amenity': 'pharmacy'},
      };
      final p = Pharmacy.fromOverpass(element);
      expect(p.openStatus, OpenStatus.unknown);
      expect(p.isOpen, isFalse);
    });

    test('json roundtrip', () {
      final element = {
        'type': 'node',
        'id': 9,
        'lat': 36.7,
        'lon': 3.1,
        'tags': {
          'name': 'Fav',
          'opening_hours': 'Mo-Fr 09:00-17:00',
        },
      };
      final p = Pharmacy.fromOverpass(element);
      final back = Pharmacy.fromJson(p.toJson());
      expect(back.id, p.id);
      expect(back.name, p.name);
      expect(back.location.latitude, p.location.latitude);
    });

    test('openStatusAt evaluates deterministically for arbitrary timestamps', () {
      final element = {
        'type': 'node',
        'id': 42,
        'lat': 36.75,
        'lon': 3.05,
        'tags': {
          'name': 'Live Hours',
          'opening_hours': 'Mo-Fr 08:00-20:00',
        },
      };

      final wedMorning = DateTime(2026, 7, 15, 10, 0);
      final wedEvening = DateTime(2026, 7, 15, 21, 0);
      final sunday = DateTime(2026, 7, 19, 12, 0);

      final p = Pharmacy.fromOverpass(element, now: wedMorning);
      expect(p.fetchedAt, wedMorning);
      expect(p.openingHoursRaw, 'Mo-Fr 08:00-20:00');
      expect(p.openStatusAt(wedMorning), OpenStatus.open);
      expect(p.openStatusAt(wedEvening), OpenStatus.closed);
      expect(p.openStatusAt(sunday), OpenStatus.closed);

      final closeTransition = p.nextTransitionAt(wedMorning);
      expect(closeTransition, isNotNull);
      expect(closeTransition!.isOpening, isFalse);
      expect(closeTransition.formattedTime, '20:00');

      final openTransition = p.nextTransitionAt(sunday);
      expect(openTransition, isNotNull);
      expect(openTransition!.isOpening, isTrue);
      expect(openTransition.weekday, DateTime.monday);
      expect(openTransition.formattedTime, '08:00');
    });
  });
}
