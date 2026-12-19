import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../../core/services/directions_service.dart';
import '../../core/services/favorites_service.dart';
import '../../core/state/app_settings.dart';
import '../../core/utils/pharmacy_filter.dart';
import '../../l10n/app_localizations.dart';
import '../../widgets/pharmacy_card.dart';
import '../../widgets/pharmacy_filter_chips.dart';
import '../pharmacy_details/pharmacy_details_screen.dart';

class FavoritesScreen extends StatefulWidget {
  final Position? userPosition;

  const FavoritesScreen({super.key, this.userPosition});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  final _directions = const DirectionsService();
  bool _openOnly = false;
  bool _onDutyOnly = false;
  bool _wheelchairOnly = false;

  void _resetFilters() {
    setState(() {
      _openOnly = false;
      _onDutyOnly = false;
      _wheelchairOnly = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final favorites = context.watch<FavoritesService>();
    final settings = context.watch<AppSettings>();
    final withDistances = widget.userPosition == null
        ? favorites.favorites
        : PharmacyFilter.withDistancesFrom(
            favorites.favorites,
            latitude: widget.userPosition!.latitude,
            longitude: widget.userPosition!.longitude,
          );
    final filtered = PharmacyFilter.apply(
      withDistances,
      PharmacyFilterCriteria(
        openOnly: _openOnly,
        includeUnknownHours: settings.includeUnknownWhenOpenOnly,
        onDutyOnly: _onDutyOnly,
        wheelchairAccessibleOnly: _wheelchairOnly,
        sortOrder: settings.sortOrder,
      ),
    );

    return Scaffold(
      appBar: AppBar(title: Text(l10n.favorites)),
      body: favorites.favorites.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.favorite_border,
                      size: 56,
                      color: Theme.of(context).hintColor,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      l10n.noFavorites,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                  child: PharmacyFilterChips(
                    openOnly: _openOnly,
                    onDutyOnly: _onDutyOnly,
                    wheelchairOnly: _wheelchairOnly,
                    sortOrder: settings.sortOrder,
                    onOpenOnlyChanged: (v) => setState(() => _openOnly = v),
                    onOnDutyOnlyChanged: (v) =>
                        setState(() => _onDutyOnly = v),
                    onWheelchairOnlyChanged: (v) =>
                        setState(() => _wheelchairOnly = v),
                    onSortOrderChanged: (order) =>
                        context.read<AppSettings>().setSortOrder(order),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  l10n.noMatchingPharmacies,
                                  textAlign: TextAlign.center,
                                ),
                                const SizedBox(height: 12),
                                FilledButton.tonal(
                                  onPressed: _resetFilters,
                                  child: Text(l10n.resetFilters),
                                ),
                              ],
                            ),
                          ),
                        )
                      : ListView.builder(
                          itemCount: filtered.length,
                          itemBuilder: (context, i) {
                            final p = filtered[i];
                            return PharmacyCard(
                              pharmacy: p,
                              isFavorite: true,
                              onFavoriteToggle: () => favorites.toggle(p),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute(
                                    builder: (_) => PharmacyDetailsScreen(
                                      pharmacy: p,
                                      userPosition: widget.userPosition,
                                    ),
                                  ),
                                );
                              },
                              onDirections: () async {
                                final ok = await _directions.openDirections(p);
                                if (!ok && context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(l10n.noMapsApp)),
                                  );
                                }
                              },
                            );
                          },
                        ),
                ),
              ],
            ),
    );
  }
}
