import 'package:flutter_test/flutter_test.dart';
import 'package:saydaliati/core/services/opening_hours_service.dart';

void main() {
  const service = OpeningHoursService();

  // Wednesday 2026-07-15 10:30 local
  final wedMorning = DateTime(2026, 7, 15, 10, 30);
  // Wednesday evening
  final wedEvening = DateTime(2026, 7, 15, 21, 0);
  // Sunday afternoon
  final sunAfternoon = DateTime(2026, 7, 19, 14, 0);

  group('OpeningHoursService', () {
    test('24/7 is always open', () {
      expect(
        service.evaluate('24/7', at: wedMorning),
        OpenEvaluation.alwaysOpen,
      );
    });

    test('empty / null is unknown', () {
      expect(service.evaluate(null, at: wedMorning), OpenEvaluation.unknown);
      expect(service.evaluate('', at: wedMorning), OpenEvaluation.unknown);
      expect(service.evaluate('  ', at: wedMorning), OpenEvaluation.unknown);
    });

    test('Mo-Fr range open during hours', () {
      expect(
        service.evaluate('Mo-Fr 08:00-20:00', at: wedMorning),
        OpenEvaluation.open,
      );
    });

    test('Mo-Fr range closed after hours', () {
      expect(
        service.evaluate('Mo-Fr 08:00-20:00', at: wedEvening),
        OpenEvaluation.closed,
      );
    });

    test('Mo-Fr closed on Sunday', () {
      expect(
        service.evaluate('Mo-Fr 08:00-20:00', at: sunAfternoon),
        OpenEvaluation.closed,
      );
    });

    test('split lunch hours', () {
      expect(
        service.evaluate('Mo-Fr 08:00-12:00,14:00-18:00', at: wedMorning),
        OpenEvaluation.open,
      );
      final lunch = DateTime(2026, 7, 15, 13, 0);
      expect(
        service.evaluate('Mo-Fr 08:00-12:00,14:00-18:00', at: lunch),
        OpenEvaluation.closed,
      );
    });

    test('Sunday off override', () {
      expect(
        service.evaluate('Mo-Sa 08:00-20:00; Su off', at: sunAfternoon),
        OpenEvaluation.closed,
      );
      expect(
        service.evaluate('Mo-Sa 08:00-20:00; Su off', at: wedMorning),
        OpenEvaluation.open,
      );
    });

    test('overnight hours', () {
      final late = DateTime(2026, 7, 15, 23, 30);
      final early = DateTime(2026, 7, 16, 1, 0);
      expect(
        service.evaluate('Mo-Su 22:00-02:00', at: late),
        OpenEvaluation.open,
      );
      expect(
        service.evaluate('Mo-Su 22:00-02:00', at: early),
        OpenEvaluation.open,
      );
    });

    test('isOpenNow helper', () {
      expect(service.isOpenNow('24/7', at: wedMorning), isTrue);
      expect(service.isOpenNow('Mo-Fr 08:00-20:00', at: wedEvening), isFalse);
    });

    // Regression tests for fixes made during the audit.

    test('last matching rule wins (Su off after Mo-Sa)', () {
      // The override must be CLOSED, even though Mo-Sa includes Sa.
      final saturday = DateTime(2026, 7, 18, 10, 0); // Saturday
      expect(
        service.evaluate('Mo-Sa 08:00-20:00; Su off', at: saturday),
        OpenEvaluation.open,
      );
      // On Sunday, only the override applies, so the result must come from it.
      expect(
        service.evaluate('Mo-Sa 08:00-20:00; Su off', at: sunAfternoon),
        OpenEvaluation.closed,
      );
    });

    test('last rule wins for an off override inside a weekday block', () {
      // We off should turn the whole rule CLOSED on Wednesday.
      expect(
        service.evaluate('Mo-Fr 08:00-20:00; We off', at: wedMorning),
        OpenEvaluation.closed,
      );
      // But Monday should still be open.
      final monday = DateTime(2026, 7, 13, 10, 0);
      expect(
        service.evaluate('Mo-Fr 08:00-20:00; We off', at: monday),
        OpenEvaluation.open,
      );
    });

    test('wrap-around day range Sa-Mo', () {
      final saturday = DateTime(2026, 7, 18, 10, 0);
      final sunday = DateTime(2026, 7, 19, 10, 0);
      final monday = DateTime(2026, 7, 13, 10, 0);
      final tuesday = DateTime(2026, 7, 14, 10, 0);
      const spec = 'Sa-Mo 09:00-18:00';
      expect(service.evaluate(spec, at: saturday), OpenEvaluation.open);
      expect(service.evaluate(spec, at: sunday), OpenEvaluation.open);
      expect(service.evaluate(spec, at: monday), OpenEvaluation.open);
      expect(service.evaluate(spec, at: tuesday), OpenEvaluation.closed);
    });

    test('time-only rule applies every day', () {
      final saturday = DateTime(2026, 7, 18, 10, 0);
      final tuesday = DateTime(2026, 7, 14, 10, 0);
      expect(
        service.evaluate('08:00-20:00', at: saturday),
        OpenEvaluation.open,
      );
      expect(
        service.evaluate('08:00-20:00', at: tuesday),
        OpenEvaluation.open,
      );
      final night = DateTime(2026, 7, 14, 22, 0);
      expect(
        service.evaluate('08:00-20:00', at: night),
        OpenEvaluation.closed,
      );
    });

    test('closed / off literals', () {
      expect(service.evaluate('off'), OpenEvaluation.closed);
      expect(service.evaluate('closed'), OpenEvaluation.closed);
    });

    test('garbage spec returns unknown, never lies', () {
      expect(
        service.evaluate('Mo-Fr sunrise-sunset', at: wedMorning),
        OpenEvaluation.unknown,
      );
    });

    test('out-of-range clock values return unknown safely', () {
      expect(
        service.evaluate('Mo-Fr 25:00-26:00', at: wedMorning),
        OpenEvaluation.unknown,
      );
      expect(
        service.evaluate('Mo-Fr 08:99-12:00', at: wedMorning),
        OpenEvaluation.unknown,
      );
      expect(
        service.evaluate('Mo-Fr 24:30-02:00', at: wedMorning),
        OpenEvaluation.unknown,
      );
    });

    test('supports 24:00 as end-of-day boundary', () {
      final late = DateTime(2026, 7, 15, 23, 45);
      expect(
        service.evaluate('Mo-Fr 08:00-24:00', at: late),
        OpenEvaluation.open,
      );
    });
  });

  group('OpeningHoursService.nextTransition', () {
    test('returns null for 24/7, closed/off, empty, and unknown specs', () {
      expect(service.nextTransition('24/7', at: wedMorning), isNull);
      expect(service.nextTransition('closed', at: wedMorning), isNull);
      expect(service.nextTransition('off', at: wedMorning), isNull);
      expect(service.nextTransition(null, at: wedMorning), isNull);
      expect(service.nextTransition('', at: wedMorning), isNull);
      expect(
        service.nextTransition('Mo-Fr sunrise-sunset', at: wedMorning),
        isNull,
      );
      expect(
        service.nextTransition('Mo-Su 00:00-00:00', at: wedMorning),
        isNull,
      );
      expect(
        service.nextTransition('Mo-Su 00:00-24:00', at: wedMorning),
        isNull,
      );
    });

    test('returns closing time today when currently open', () {
      final t = service.nextTransition('Mo-Fr 08:00-20:00', at: wedMorning);
      expect(t, isNotNull);
      expect(t!.isOpening, isFalse);
      expect(t.dayOffset, 0);
      expect(t.weekday, DateTime.wednesday);
      expect(t.formattedTime, '20:00');
    });

    test('merges contiguous intervals when computing closing time', () {
      final t = service.nextTransition(
        'Mo-Fr 08:00-12:00,12:00-18:30',
        at: wedMorning,
      );
      expect(t, isNotNull);
      expect(t!.isOpening, isFalse);
      expect(t.formattedTime, '18:30');
    });

    test('returns afternoon opening during lunch break', () {
      final lunch = DateTime(2026, 7, 15, 13, 0);
      final t = service.nextTransition(
        'Mo-Fr 08:00-12:00,14:00-18:00',
        at: lunch,
      );
      expect(t, isNotNull);
      expect(t!.isOpening, isTrue);
      expect(t.dayOffset, 0);
      expect(t.weekday, DateTime.wednesday);
      expect(t.formattedTime, '14:00');
    });

    test('skips closed days when finding next opening day', () {
      final satNight = DateTime(2026, 7, 18, 21, 0);
      final t = service.nextTransition(
        'Mo-Sa 08:00-20:00; Su off',
        at: satNight,
      );
      expect(t, isNotNull);
      expect(t!.isOpening, isTrue);
      expect(t.dayOffset, 2);
      expect(t.weekday, DateTime.monday);
      expect(t.formattedTime, '08:00');
    });

    test('handles overnight opening and closing transitions', () {
      final late = DateTime(2026, 7, 15, 23, 30);
      final tLate = service.nextTransition('Mo-Su 22:00-02:00', at: late);
      expect(tLate, isNotNull);
      expect(tLate!.isOpening, isFalse);
      expect(tLate.dayOffset, 1);
      expect(tLate.weekday, DateTime.thursday);
      expect(tLate.formattedTime, '02:00');

      final early = DateTime(2026, 7, 16, 1, 0);
      final tEarly = service.nextTransition('Mo-Su 22:00-02:00', at: early);
      expect(tEarly, isNotNull);
      expect(tEarly!.isOpening, isFalse);
      expect(tEarly.dayOffset, 0);
      expect(tEarly.weekday, DateTime.thursday);
      expect(tEarly.formattedTime, '02:00');

      final afternoon = DateTime(2026, 7, 15, 15, 0);
      final tAfternoon = service.nextTransition(
        'Mo-Su 22:00-02:00',
        at: afternoon,
      );
      expect(tAfternoon, isNotNull);
      expect(tAfternoon!.isOpening, isTrue);
      expect(tAfternoon.dayOffset, 0);
      expect(tAfternoon.formattedTime, '22:00');
    });
  });

  group('OpeningHoursService weeklySchedule', () {
    test('returns 7 24-hour entries for 24/7', () {
      final schedule = service.weeklySchedule('24/7');
      expect(schedule, isNotNull);
      expect(schedule!.length, 7);
      expect(schedule.every((d) => d.is24Hours && !d.isClosed), isTrue);
      expect(schedule.first.weekday, DateTime.monday);
      expect(schedule.last.weekday, DateTime.sunday);
    });

    test('builds weekday, Saturday, and Sunday override schedule', () {
      final schedule = service.weeklySchedule(
        'Mo-Fr 08:00-12:00,14:00-18:00; Sa 09:00-13:00; Su off',
      );
      expect(schedule, isNotNull);
      expect(schedule!.length, 7);

      // Monday through Friday have split shifts
      for (var i = 0; i < 5; i++) {
        expect(schedule[i].is24Hours, isFalse);
        expect(schedule[i].isClosed, isFalse);
        expect(
          schedule[i].ranges.map((r) => r.format()).toList(),
          ['08:00–12:00', '14:00–18:00'],
        );
      }

      // Saturday
      expect(
        schedule[5].ranges.map((r) => r.format()).toList(),
        ['09:00–13:00'],
      );

      // Sunday off
      expect(schedule[6].isClosed, isTrue);
      expect(schedule[6].ranges, isEmpty);
    });

    test('handles time-only spec across all 7 days', () {
      final schedule = service.weeklySchedule('08:30-20:00');
      expect(schedule, isNotNull);
      expect(schedule!.length, 7);
      for (final day in schedule) {
        expect(day.ranges.map((r) => r.format()).toList(), ['08:30–20:00']);
      }
    });

    test('returns null for null, empty, or unparseable specs', () {
      expect(service.weeklySchedule(null), isNull);
      expect(service.weeklySchedule('   '), isNull);
      expect(service.weeklySchedule('Mo-Fr sunrise-sunset'), isNull);
      expect(
        service.weeklySchedule('Mo-Fr 08:00-18:00; Sa sunrise-sunset'),
        isNull,
      );
    });

    test('evaluate treats unparseable text containing "ph" without day token as unknown',
        () {
      expect(
        service.evaluate('pharmacy hours vary', at: wedMorning),
        OpenEvaluation.unknown,
      );
    });
  });
}
