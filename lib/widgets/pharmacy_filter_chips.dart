import 'package:flutter/material.dart';

import '../core/utils/pharmacy_filter.dart';
import '../l10n/app_localizations.dart';

/// Horizontal scrollable row of pharmacy filter and sort chips shared across screens.
class PharmacyFilterChips extends StatelessWidget {
  final bool openOnly;
  final bool onDutyOnly;
  final bool wheelchairOnly;
  final ValueChanged<bool> onOpenOnlyChanged;
  final ValueChanged<bool> onOnDutyOnlyChanged;
  final ValueChanged<bool> onWheelchairOnlyChanged;
  final PharmacySortOrder? sortOrder;
  final ValueChanged<PharmacySortOrder>? onSortOrderChanged;

  const PharmacyFilterChips({
    super.key,
    required this.openOnly,
    required this.onDutyOnly,
    required this.wheelchairOnly,
    required this.onOpenOnlyChanged,
    required this.onOnDutyOnlyChanged,
    required this.onWheelchairOnlyChanged,
    this.sortOrder,
    this.onSortOrderChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDistanceSort = sortOrder == PharmacySortOrder.distanceOnly;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          FilterChip(
            label: Text(l10n.openOnly),
            selected: openOnly,
            onSelected: onOpenOnlyChanged,
          ),
          const SizedBox(width: 8),
          FilterChip(
            avatar: const Icon(Icons.nightlight_round, size: 16),
            label: Text(l10n.onDutyOnly),
            selected: onDutyOnly,
            onSelected: onOnDutyOnlyChanged,
          ),
          const SizedBox(width: 8),
          FilterChip(
            avatar: const Icon(Icons.accessible, size: 16),
            label: Text(l10n.wheelchairAccess),
            selected: wheelchairOnly,
            onSelected: onWheelchairOnlyChanged,
          ),
          if (sortOrder != null && onSortOrderChanged != null) ...[
            const SizedBox(width: 8),
            ActionChip(
              avatar: Icon(
                isDistanceSort ? Icons.near_me : Icons.schedule,
                size: 16,
              ),
              label: Text(
                isDistanceSort ? l10n.sortNearestFirst : l10n.sortOpenFirst,
              ),
              tooltip: l10n.sortOrder,
              onPressed: () {
                onSortOrderChanged!(
                  isDistanceSort
                      ? PharmacySortOrder.openFirstThenDistance
                      : PharmacySortOrder.distanceOnly,
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}
