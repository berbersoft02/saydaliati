/// Evaluates OpenStreetMap `opening_hours` strings for common cases.
///
/// Supported (majority of pharmacy tags in practice):
/// - `24/7`
/// - `Mo-Fr 08:00-20:00`
/// - `Mo-Fr 08:00-12:00,14:00-18:00`
/// - `Mo,We,Fr 09:00-17:00`
/// - `Mo-Sa 08:00-20:00; Su off` / `Su closed`
/// - Multiple rules separated by `;`
///
/// Unsupported advanced syntax (year ranges, PH calendars, sunrise, etc.)
/// returns [OpenEvaluation.unknown] so the UI never lies.
class OpeningHoursService {
  const OpeningHoursService();

  static final _dayRuleRegex = RegExp(
    r'^((?:(?:mo|tu|we|th|fr|sa|su)(?:-(?:mo|tu|we|th|fr|sa|su))?(?:,\s*)?)+|ph|weekdays|weekends)\s*(.*)$',
    caseSensitive: false,
  );

  /// Evaluate [spec] at [at] (local time of the device).
  OpenEvaluation evaluate(String? spec, {DateTime? at}) {
    final now = at ?? DateTime.now();
    if (spec == null) return OpenEvaluation.unknown;
    final raw = spec.trim();
    if (raw.isEmpty) return OpenEvaluation.unknown;

    final normalized = raw.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized == '24/7' || normalized == 'open 24/7') {
      return OpenEvaluation.alwaysOpen;
    }
    if (normalized == 'closed' || normalized == 'off') {
      return OpenEvaluation.closed;
    }

    // Split on ';' into independent rules. Last matching day rule wins
    // for "off" overrides (e.g. Mo-Sa ...; Su off).
    final rules = _splitRules(raw);

    if (rules.isEmpty) return OpenEvaluation.unknown;

    // OSM spec: "the last matching rule wins" (not OR). This is the correct
    // semantic for overrides like `Mo-Su 08:00-20:00; Su off` or
    // `Mo-Fr 09:00-17:00; PH off` (where PH = public holidays).
    var sawApplicableRule = false;
    var sawDayTokenForToday = false;
    var result = OpenEvaluation.unknown;

    for (final rule in rules) {
      final ruleHasDay = _ruleHasDayToken(rule);
      final eval = _evaluateRule(rule, now);
      if (eval == null) {
        // Unparseable. If it had a day token and that day is today,
        // record that we don't know for today (not "closed").
        if (ruleHasDay && _ruleAppliesToday(rule, now.weekday)) {
          sawDayTokenForToday = true;
        }
        continue;
      }
      if (!eval.appliesToday) continue;
      sawApplicableRule = true;
      result = eval.isOpen ? OpenEvaluation.open : OpenEvaluation.closed;
    }

    if (!sawApplicableRule) {
      if (sawDayTokenForToday) {
        // We saw "Mo-Fr sunrise-sunset" on a Wednesday — we know the day
        // was scheduled, but the times are nonsense. Don't lie: return unknown.
        return OpenEvaluation.unknown;
      }
      // No applicable rule and no day-specific garbage for today.
      // If we saw any day token, the day is closed by default
      // (e.g. `Mo-Fr` on a Saturday → closed).
      // If we saw no day token at all (e.g. `08:00-20:00` only),
      // there's nothing to default to → unknown.
      final anyDayToken = rules.any(_ruleHasDayToken);
      return anyDayToken ? OpenEvaluation.closed : OpenEvaluation.unknown;
    }
    return result;
  }

  /// Convenience: true only when confidently open (incl. 24/7).
  bool isOpenNow(String? spec, {DateTime? at}) {
    final e = evaluate(spec, at: at);
    return e == OpenEvaluation.open || e == OpenEvaluation.alwaysOpen;
  }

  /// Returns a structured Monday–Sunday schedule for [spec], or `null` when
  /// [spec] is missing, empty, or contains unparseable syntax.
  List<DaySchedule>? weeklySchedule(String? spec) {
    if (spec == null) return null;
    final raw = spec.trim();
    if (raw.isEmpty) return null;

    final normalized = raw.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (normalized == '24/7' || normalized == 'open 24/7') {
      return List.generate(
        7,
        (i) => DaySchedule(
          weekday: DateTime.monday + i,
          is24Hours: true,
          ranges: const [],
        ),
      );
    }
    if (normalized == 'closed' || normalized == 'off') {
      return List.generate(
        7,
        (i) => DaySchedule(
          weekday: DateTime.monday + i,
          is24Hours: false,
          ranges: const [],
        ),
      );
    }

    final rules = _splitRules(raw);
    if (rules.isEmpty) return null;

    final schedule = <DaySchedule>[];
    for (var weekday = DateTime.monday; weekday <= DateTime.sunday; weekday++) {
      final ranges = _effectiveRangesForWeekday(rules, weekday);
      if (ranges == null) return null;
      final valid = _validOpeningRanges(ranges);
      final is24h =
          valid.length == 1 && valid.first.start == 0 && valid.first.end == 1440;
      schedule.add(
        DaySchedule(
          weekday: weekday,
          is24Hours: is24h,
          ranges: is24h
              ? const []
              : valid
                  .map(
                    (r) => ScheduleRange(
                      startMinutes: r.start,
                      endMinutes: r.end,
                    ),
                  )
                  .toList(),
        ),
      );
    }
    return schedule;
  }

  /// Computes the next open/close transition from [spec] relative to [at].
  ///
  /// Returns `null` for `24/7`, static `closed`/`off`, `null`/empty specs,
  /// or unparseable syntax.
  OpeningTransition? nextTransition(String? spec, {DateTime? at}) {
    final now = at ?? DateTime.now();
    final eval = evaluate(spec, at: now);
    if (eval == OpenEvaluation.alwaysOpen || eval == OpenEvaluation.unknown) {
      return null;
    }

    final rules = _splitRules(spec!.trim());
    if (rules.isEmpty) return null;

    final todayRanges = _effectiveRangesForWeekday(rules, now.weekday);
    if (todayRanges == null) return null;

    final nowMinutes = now.hour * 60 + now.minute;

    if (eval == OpenEvaluation.open) {
      // Check overnight early-morning tail first (e.g. 22:00-02:00 at 01:00).
      for (final r in todayRanges) {
        if (r.end < r.start && nowMinutes < r.end) {
          return OpeningTransition(
            isOpening: false,
            weekday: now.weekday,
            dayOffset: 0,
            minuteOfDay: r.end,
          );
        }
      }

      // Check overnight opening side (e.g. 22:00-02:00 at 23:30).
      for (final r in todayRanges) {
        if (r.end < r.start && nowMinutes >= r.start) {
          final tomorrow = now.add(const Duration(days: 1));
          return OpeningTransition(
            isOpening: false,
            weekday: tomorrow.weekday,
            dayOffset: 1,
            minuteOfDay: r.end,
          );
        }
      }

      // Merge contiguous/overlapping same-day ranges (e.g. 08:00-12:00,12:00-18:00).
      final sameDay = _mergeSameDayRanges(todayRanges);
      for (final r in sameDay) {
        if (nowMinutes >= r.start && nowMinutes < r.end) {
          if (r.end == 1440) {
            return _findContinuousClosing(rules, now);
          }
          return OpeningTransition(
            isOpening: false,
            weekday: now.weekday,
            dayOffset: 0,
            minuteOfDay: r.end,
          );
        }
      }
      return null;
    }

    // Currently closed: find the next non-empty interval starting later today
    // or in the upcoming 7 days.
    final todayOpenings = _validOpeningRanges(todayRanges);
    for (final r in todayOpenings) {
      if (r.start > nowMinutes) {
        return OpeningTransition(
          isOpening: true,
          weekday: now.weekday,
          dayOffset: 0,
          minuteOfDay: r.start,
        );
      }
    }

    for (var offset = 1; offset <= 7; offset++) {
      final date = now.add(Duration(days: offset));
      final ranges = _effectiveRangesForWeekday(rules, date.weekday);
      if (ranges == null) continue;
      final openings = _validOpeningRanges(ranges);
      if (openings.isNotEmpty) {
        return OpeningTransition(
          isOpening: true,
          weekday: date.weekday,
          dayOffset: offset,
          minuteOfDay: openings.first.start,
        );
      }
    }
    return null;
  }

  List<String> _splitRules(String raw) {
    return raw
        .split(';')
        .map((r) => r.trim())
        .where((r) => r.isNotEmpty)
        .toList();
  }

  OpeningTransition? _findContinuousClosing(List<String> rules, DateTime now) {
    for (var offset = 1; offset <= 7; offset++) {
      final date = now.add(Duration(days: offset));
      final ranges = _effectiveRangesForWeekday(rules, date.weekday);
      if (ranges == null) return null;
      final merged = _mergeSameDayRanges(ranges);
      if (merged.isEmpty || merged.first.start != 0) {
        return OpeningTransition(
          isOpening: false,
          weekday: date.weekday,
          dayOffset: offset,
          minuteOfDay: 0,
        );
      }
      if (merged.first.end < 1440) {
        return OpeningTransition(
          isOpening: false,
          weekday: date.weekday,
          dayOffset: offset,
          minuteOfDay: merged.first.end,
        );
      }
    }
    return null;
  }

  List<_TimeRange>? _effectiveRangesForWeekday(
    List<String> rules,
    int weekday,
  ) {
    List<_TimeRange>? effective;
    for (final rule in rules) {
      final r = rule.trim();
      if (r.isEmpty) continue;
      if (r.toLowerCase() == '24/7') {
        effective = const [_TimeRange(0, 1440)];
        continue;
      }

      final dayMatch = _dayRuleRegex.firstMatch(r);

      if (dayMatch == null) {
        final times = _parseTimeRanges(r);
        if (times == null) return null;
        effective = times;
        continue;
      }

      final dayPart = dayMatch.group(1)!.trim();
      final rest = dayMatch.group(2)!.trim();
      if (!_dayApplies(dayPart, weekday)) continue;

      if (rest.isEmpty) return null;
      final restLower = rest.toLowerCase();
      if (restLower == 'off' || restLower == 'closed') {
        effective = const [];
        continue;
      }

      final times = _parseTimeRanges(rest);
      if (times == null) return null;
      effective = times;
    }

    if (effective == null) {
      return rules.any(_ruleHasDayToken) ? const [] : null;
    }
    return effective;
  }

  List<_TimeRange> _mergeSameDayRanges(List<_TimeRange> ranges) {
    final sorted = ranges.where((r) => r.end > r.start).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    if (sorted.isEmpty) return const [];
    final merged = <_TimeRange>[sorted.first];
    for (var i = 1; i < sorted.length; i++) {
      final cur = sorted[i];
      final last = merged.last;
      if (cur.start <= last.end) {
        merged[merged.length - 1] = _TimeRange(
          last.start,
          cur.end > last.end ? cur.end : last.end,
        );
      } else {
        merged.add(cur);
      }
    }
    return merged;
  }

  List<_TimeRange> _validOpeningRanges(List<_TimeRange> ranges) {
    return ranges.where((r) => r.start != r.end).toList()
      ..sort((a, b) => a.start.compareTo(b.start));
  }

  _RuleResult? _evaluateRule(String rule, DateTime now) {
    var r = rule.trim();
    if (r.isEmpty) return null;

    // "24/7" as a sub-rule
    if (r.toLowerCase() == '24/7') {
      return const _RuleResult(appliesToday: true, isOpen: true);
    }

    // Day part + optional time part
    // Examples: "Mo-Fr 08:00-20:00", "Su off", "Sa 09:00-13:00"
    // Extract days token(s) at the start.
    final dayMatch = _dayRuleRegex.firstMatch(r);

    if (dayMatch == null) {
      // Time-only rule like "08:00-20:00" → every day
      final times = _parseTimeRanges(r);
      if (times == null) return null;
      return _RuleResult(
        appliesToday: true,
        isOpen: _isNowInRanges(now, times),
      );
    }

    final dayPart = dayMatch.group(1)!.trim();
    final rest = dayMatch.group(2)!.trim();
    final applies = _dayApplies(dayPart, now.weekday);
    if (!applies) {
      return const _RuleResult(appliesToday: false, isOpen: false);
    }

    final restLower = rest.toLowerCase();
    if (rest.isEmpty) {
      // Day listed with no times — treat as unknown for that day
      return null;
    }
    if (restLower == 'off' || restLower == 'closed') {
      // "Su off" / "Su closed"
      return const _RuleResult(appliesToday: true, isOpen: false);
    }

    final times = _parseTimeRanges(rest);
    if (times == null) return null;
    return _RuleResult(
      appliesToday: true,
      isOpen: _isNowInRanges(now, times),
    );
  }

  bool _dayApplies(String dayPart, int weekday) {
    // weekday: DateTime.monday=1 ... sunday=7
    final token = dayPart.toLowerCase().replaceAll(' ', '');
    if (token == 'ph') return false; // public holidays: ignore (no calendar)
    if (token == 'weekdays') {
      return weekday >= DateTime.monday && weekday <= DateTime.friday;
    }
    if (token == 'weekends') {
      return weekday == DateTime.saturday || weekday == DateTime.sunday;
    }

    final days = <int>{};
    for (final piece in token.split(',')) {
      if (piece.isEmpty) continue;
      if (piece.contains('-')) {
        final parts = piece.split('-');
        if (parts.length != 2) continue;
        final a = _dayIndex(parts[0]);
        final b = _dayIndex(parts[1]);
        if (a == null || b == null) continue;
        var d = a;
        // Inclusive range, wrap not expected for Mo-Fr style
        while (true) {
          days.add(d);
          if (d == b) break;
          d = d == 7 ? 1 : d + 1;
          // safety
          if (days.length > 7) break;
        }
      } else {
        final d = _dayIndex(piece);
        if (d != null) days.add(d);
      }
    }
    return days.contains(weekday);
  }

  int? _dayIndex(String s) {
    switch (s.toLowerCase()) {
      case 'mo':
        return DateTime.monday;
      case 'tu':
        return DateTime.tuesday;
      case 'we':
        return DateTime.wednesday;
      case 'th':
        return DateTime.thursday;
      case 'fr':
        return DateTime.friday;
      case 'sa':
        return DateTime.saturday;
      case 'su':
        return DateTime.sunday;
      default:
        return null;
    }
  }

  /// Parse "08:00-12:00,14:00-18:00" or "08:00-20:00".
  List<_TimeRange>? _parseTimeRanges(String input) {
    final cleaned = input.trim();
    if (cleaned.isEmpty) return null;
    final ranges = <_TimeRange>[];
    for (final part in cleaned.split(',')) {
      final p = part.trim();
      if (p.isEmpty) continue;
      final m = RegExp(
        r'^(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})$',
      ).firstMatch(p);
      if (m == null) return null;
      final startHour = int.parse(m.group(1)!);
      final startMin = int.parse(m.group(2)!);
      final endHour = int.parse(m.group(3)!);
      final endMin = int.parse(m.group(4)!);
      if (!_isValidClock(startHour, startMin) ||
          !_isValidClock(endHour, endMin)) {
        return null;
      }
      final start = startHour * 60 + startMin;
      final end = endHour * 60 + endMin;
      // Overnight e.g. 22:00-02:00
      ranges.add(_TimeRange(start, end));
    }
    return ranges.isEmpty ? null : ranges;
  }

  bool _isValidClock(int hour, int minute) {
    if (hour < 0 || hour > 24 || minute < 0 || minute > 59) return false;
    if (hour == 24 && minute != 0) return false;
    return true;
  }

  bool _isNowInRanges(DateTime now, List<_TimeRange> ranges) {
    final minutes = now.hour * 60 + now.minute;
    for (final r in ranges) {
      if (r.end < r.start) {
        // overnight
        if (minutes >= r.start || minutes < r.end) return true;
      } else {
        if (minutes >= r.start && minutes < r.end) return true;
      }
    }
    return false;
  }

  /// True if [rule] starts with a day-of-week token (or ph/weekdays/weekends),
  /// as opposed to a bare time range like "08:00-20:00".
  bool _ruleHasDayToken(String rule) {
    return RegExp(
      r'^\s*(?:(?:(?:mo|tu|we|th|fr|sa|su)(?:-(?:mo|tu|we|th|fr|sa|su))?(?:,\s*)?)+|(?:ph|weekdays|weekends)\b)',
      caseSensitive: false,
    ).hasMatch(rule);
  }

  /// True if [rule]'s leading day token covers [weekday]. Used so we can
  /// distinguish "rule didn't apply" from "rule applied but times are garbage".
  bool _ruleAppliesToday(String rule, int weekday) {
    final dayMatch = RegExp(
      r'^\s*((?:(?:mo|tu|we|th|fr|sa|su)(?:-(?:mo|tu|we|th|fr|sa|su))?(?:,\s*)?)+|ph|weekdays|weekends)',
      caseSensitive: false,
    ).firstMatch(rule);
    if (dayMatch == null) return false;
    return _dayApplies(dayMatch.group(1)!.trim(), weekday);
  }
}

enum OpenEvaluation {
  open,
  closed,
  alwaysOpen,
  unknown,
}

/// Next scheduled opening or closing boundary derived from OSM `opening_hours`.
class OpeningTransition {
  /// True when currently closed and opening next; false when open and closing next.
  final bool isOpening;

  /// ISO weekday (`DateTime.monday`..`DateTime.sunday`) of the transition.
  final int weekday;

  /// Days from the reference timestamp (`0` = today, `1` = tomorrow, etc.).
  final int dayOffset;

  /// Minutes since midnight on the transition day (`0..1439`).
  final int minuteOfDay;

  const OpeningTransition({
    required this.isOpening,
    required this.weekday,
    required this.dayOffset,
    required this.minuteOfDay,
  });

  /// 24-hour clock string such as `08:00` or `20:30`.
  String get formattedTime {
    final normalized = minuteOfDay % 1440;
    final h = (normalized ~/ 60).toString().padLeft(2, '0');
    final m = (normalized % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }
}

/// Structured opening schedule for a single ISO weekday (`1` = Monday .. `7` = Sunday).
class DaySchedule {
  final int weekday;
  final bool is24Hours;
  final List<ScheduleRange> ranges;

  const DaySchedule({
    required this.weekday,
    required this.is24Hours,
    required this.ranges,
  });

  bool get isClosed => !is24Hours && ranges.isEmpty;
}

/// Single open interval within a day (minutes since midnight).
class ScheduleRange {
  final int startMinutes;
  final int endMinutes;

  const ScheduleRange({
    required this.startMinutes,
    required this.endMinutes,
  });

  /// Formats this range as `HH:mm–HH:mm` (for example `08:00–12:00`).
  String format() => '${_formatClock(startMinutes)}–${_formatClock(endMinutes)}';

  static String _formatClock(int minutes) {
    final h = (minutes ~/ 60).toString().padLeft(2, '0');
    final m = (minutes % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }
}

class _RuleResult {
  final bool appliesToday;
  final bool isOpen;
  const _RuleResult({required this.appliesToday, required this.isOpen});
}

class _TimeRange {
  final int start; // minutes from midnight
  final int end;
  const _TimeRange(this.start, this.end);
}
