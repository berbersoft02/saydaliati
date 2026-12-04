import '../../models/pharmacy.dart';

/// Sort strategy for displaying pharmacy lists.
enum PharmacySortOrder {
  /// Always-open and currently-open pharmacies first, then unknown, then closed;
  /// ties are broken by ascending distance from the user.
  openFirstThenDistance,

  /// Strictly sorted by ascending distance from the user.
  distanceOnly,
}

/// Immutable filter and sort options applied to a list of pharmacies.
class PharmacyFilterCriteria {
  final bool openOnly;
  final bool includeUnknownHours;
  final bool onDutyOnly;
  final bool wheelchairAccessibleOnly;
  final PharmacySortOrder sortOrder;

  const PharmacyFilterCriteria({
    this.openOnly = false,
    this.includeUnknownHours = false,
    this.onDutyOnly = false,
    this.wheelchairAccessibleOnly = false,
    this.sortOrder = PharmacySortOrder.openFirstThenDistance,
  });

  bool get hasActiveFilters =>
      openOnly || onDutyOnly || wheelchairAccessibleOnly;

  PharmacyFilterCriteria copyWith({
    bool? openOnly,
    bool? includeUnknownHours,
    bool? onDutyOnly,
    bool? wheelchairAccessibleOnly,
    PharmacySortOrder? sortOrder,
  }) {
    return PharmacyFilterCriteria(
      openOnly: openOnly ?? this.openOnly,
      includeUnknownHours: includeUnknownHours ?? this.includeUnknownHours,
      onDutyOnly: onDutyOnly ?? this.onDutyOnly,
      wheelchairAccessibleOnly:
          wheelchairAccessibleOnly ?? this.wheelchairAccessibleOnly,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }
}

/// Pure filtering, distance calculation, and sorting utilities for [Pharmacy].
class PharmacyFilter {
  const PharmacyFilter._();

  /// Recomputes [Pharmacy.distanceMeters] relative to ([latitude], [longitude]).
  static List<Pharmacy> withDistancesFrom(
    List<Pharmacy> pharmacies, {
    required double latitude,
    required double longitude,
  }) {
    return pharmacies.map((p) {
      final d = Pharmacy.haversineDistance(
        latitude,
        longitude,
        p.location.latitude,
        p.location.longitude,
      );
      return p.copyWith(distanceMeters: d);
    }).toList();
  }

  /// Filters and sorts [pharmacies] according to [criteria] at [at] (defaults to now).
  static List<Pharmacy> apply(
    List<Pharmacy> pharmacies,
    PharmacyFilterCriteria criteria, {
    DateTime? at,
  }) {
    final now = at ?? DateTime.now();

    final filtered = pharmacies.where((p) {
      if (criteria.onDutyOnly && !p.isOnDuty) {
        return false;
      }
      if (criteria.wheelchairAccessibleOnly && p.wheelchair != 'yes') {
        return false;
      }
      if (criteria.openOnly) {
        final status = p.openStatusAt(now);
        final isOpen =
            status == OpenStatus.open || status == OpenStatus.alwaysOpen;
        if (isOpen) return true;
        if (criteria.includeUnknownHours && status == OpenStatus.unknown) {
          return true;
        }
        return false;
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      if (criteria.sortOrder == PharmacySortOrder.openFirstThenDistance) {
        final byOpen = _openRank(a.openStatusAt(now))
            .compareTo(_openRank(b.openStatusAt(now)));
        if (byOpen != 0) return byOpen;
      }
      final da = a.distanceMeters ?? double.infinity;
      final db = b.distanceMeters ?? double.infinity;
      return da.compareTo(db);
    });

    return filtered;
  }

  static int _openRank(OpenStatus status) {
    return switch (status) {
      OpenStatus.alwaysOpen => 0,
      OpenStatus.open => 1,
      OpenStatus.unknown => 2,
      OpenStatus.closed => 3,
    };
  }
}
