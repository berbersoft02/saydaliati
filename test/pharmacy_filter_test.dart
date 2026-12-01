import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:saydaliati/core/utils/pharmacy_filter.dart';
import 'package:saydaliati/models/pharmacy.dart';

void main() {
  // Wednesday 2026-07-15 10:30 local
  final wedMorning = DateTime(2026, 7, 15, 10, 30);
  // Wednesday 2026-07-15 21:30 local
  final wedNight = DateTime(2026, 7, 15, 21, 30);

  const p24hFar = Pharmacy(
    id: '1',
    name: 'Pharmacie 24h Far',
    address: 'Rue Didouche Mourad',
    location: LatLng(36.7700, 3.0700),
    distanceMeters: 2500,
    openingHoursRaw: '24/7',
    isOnDuty: true,
    wheelchair: 'yes',
  );

  const pOpenNear = Pharmacy(
    id: '2',
    name: 'Pharmacie Open Near',
    address: 'Rue Hassiba Ben Bouali',
    location: LatLng(36.7540, 3.0590),
    distanceMeters: 150,
    openingHoursRaw: 'Mo-Fr 08:00-20:00',
    isOnDuty: false,
    wheelchair: 'no',
  );

  const pClosedClosest = Pharmacy(
    id: '3',
    name: 'Pharmacie Closed Closest',
    address: 'Rue Larbi Ben Mhidi',
    location: LatLng(36.7539, 3.0589),
    distanceMeters: 50,
    openingHoursRaw: 'Mo-Tu 08:00-18:00',
    isOnDuty: true,
    wheelchair: 'yes',
  );

  const pUnknownMid = Pharmacy(
    id: '4',
    name: 'Pharmacie Unknown Mid',
    address: 'Hydra',
    location: LatLng(36.7560, 3.0600),
    distanceMeters: 600,
    openingHoursRaw: null,
    isOnDuty: false,
    wheelchair: 'yes',
  );

  final sample = [pClosedClosest, pUnknownMid, p24hFar, pOpenNear];

  group('PharmacyFilter', () {
    test('sorts openFirstThenDistance by default', () {
      final result = PharmacyFilter.apply(
        sample,
        const PharmacyFilterCriteria(),
        at: wedMorning,
      );
      expect(
        result.map((p) => p.id).toList(),
        ['1', '2', '4', '3'], // 24/7 -> open -> unknown -> closed
      );
    });

    test('sorts strictly by distanceOnly when requested', () {
      final result = PharmacyFilter.apply(
        sample,
        const PharmacyFilterCriteria(sortOrder: PharmacySortOrder.distanceOnly),
        at: wedMorning,
      );
      expect(
        result.map((p) => p.id).toList(),
        ['3', '2', '4', '1'],
      );
    });

    test('openOnly excludes closed and unknown unless includeUnknownHours is true', () {
      final strictOpen = PharmacyFilter.apply(
        sample,
        const PharmacyFilterCriteria(openOnly: true),
        at: wedMorning,
      );
      expect(strictOpen.map((p) => p.id).toList(), ['1', '2']);

      final withUnknown = PharmacyFilter.apply(
        sample,
        const PharmacyFilterCriteria(
          openOnly: true,
          includeUnknownHours: true,
        ),
        at: wedMorning,
      );
      expect(withUnknown.map((p) => p.id).toList(), ['1', '2', '4']);
    });

    test('openOnly reacts deterministically to evaluation timestamp', () {
      final atNight = PharmacyFilter.apply(
        sample,
        const PharmacyFilterCriteria(openOnly: true),
        at: wedNight,
      );
      // At 21:30, pOpenNear (08:00-20:00) is closed, leaving only 24/7.
      expect(atNight.map((p) => p.id).toList(), ['1']);
    });

    test('onDutyOnly keeps only duty pharmacies', () {
      final duty = PharmacyFilter.apply(
        sample,
        const PharmacyFilterCriteria(onDutyOnly: true),
        at: wedMorning,
      );
      expect(duty.map((p) => p.id).toList(), ['1', '3']);
    });

    test('wheelchairAccessibleOnly keeps only wheelchair == yes', () {
      final accessible = PharmacyFilter.apply(
        sample,
        const PharmacyFilterCriteria(wheelchairAccessibleOnly: true),
        at: wedMorning,
      );
      expect(accessible.map((p) => p.id).toList(), ['1', '4', '3']);
    });

    test('combines openOnly and onDutyOnly filters', () {
      final combined = PharmacyFilter.apply(
        sample,
        const PharmacyFilterCriteria(openOnly: true, onDutyOnly: true),
        at: wedMorning,
      );
      expect(combined.map((p) => p.id).toList(), ['1']);
    });

    test('withDistancesFrom computes haversine distances without mutating input', () {
      const noDist = Pharmacy(
        id: '9',
        name: 'No Dist',
        address: '',
        location: LatLng(36.7755, 3.0588),
      );
      final updated = PharmacyFilter.withDistancesFrom(
        const [noDist],
        latitude: 36.7538,
        longitude: 3.0588,
      );
      expect(noDist.distanceMeters, isNull);
      expect(updated.single.distanceMeters, greaterThan(2000));
      expect(updated.single.distanceMeters, lessThan(3000));
    });
  });
}
