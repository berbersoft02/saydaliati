import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// Horizontal scrollable row of pharmacy filter chips shared across screens.
class PharmacyFilterChips extends StatelessWidget {
  final bool openOnly;
  final bool onDutyOnly;
  final bool wheelchairOnly;
  final ValueChanged<bool> onOpenOnlyChanged;
  final ValueChanged<bool> onOnDutyOnlyChanged;
  final ValueChanged<bool> onWheelchairOnlyChanged;

  const PharmacyFilterChips({
    super.key,
    required this.openOnly,
    required this.onDutyOnly,
    required this.wheelchairOnly,
    required this.onOpenOnlyChanged,
    required this.onOnDutyOnlyChanged,
    required this.onWheelchairOnlyChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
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
        ],
      ),
    );
  }
}
