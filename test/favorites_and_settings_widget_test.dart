import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:saydaliati/core/services/favorites_service.dart';
import 'package:saydaliati/core/state/app_settings.dart';
import 'package:saydaliati/features/favorites/favorites_screen.dart';
import 'package:saydaliati/features/settings/settings_screen.dart';
import 'package:saydaliati/l10n/app_localizations.dart';
import 'package:saydaliati/models/pharmacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapWithProviders({
  required Widget child,
  required AppSettings settings,
  required FavoritesService favorites,
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: favorites),
    ],
    child: MaterialApp(
      locale: const Locale('en'),
      supportedLocales: const [Locale('en'), Locale('fr'), Locale('ar')],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      home: child,
    ),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const p24hAccessible = Pharmacy(
    id: '1',
    name: 'Pharmacie 24h Accessible',
    address: 'Rue Didouche Mourad',
    location: LatLng(36.754, 3.059),
    openingHoursRaw: '24/7',
    isOnDuty: false,
    wheelchair: 'yes',
  );

  const pOnDutyNotAccessible = Pharmacy(
    id: '2',
    name: 'Pharmacie De Garde',
    address: 'Hydra',
    location: LatLng(36.745, 3.040),
    openingHoursRaw: 'Mo-Su 00:00-00:00',
    isOnDuty: true,
    wheelchair: 'no',
  );

  group('FavoritesScreen widget tests', () {
    testWidgets('shows empty message when no favorites saved', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = AppSettings();
      final favorites = FavoritesService();
      await favorites.load();
      await tester.pumpWidget(
        _wrapWithProviders(
          child: const FavoritesScreen(),
          settings: settings,
          favorites: favorites,
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text(
          'No favorites yet. Tap the heart on a pharmacy to save it.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('filters saved pharmacies by open, on-duty, and wheelchair',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'favorites_v1': json.encode([
          p24hAccessible.toJson(),
          pOnDutyNotAccessible.toJson(),
        ]),
      });
      final settings = AppSettings();
      final favorites = FavoritesService();
      await favorites.load();

      await tester.pumpWidget(
        _wrapWithProviders(
          child: const FavoritesScreen(),
          settings: settings,
          favorites: favorites,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Pharmacie 24h Accessible'), findsOneWidget);
      expect(find.text('Pharmacie De Garde'), findsOneWidget);

      // Filter by wheelchair access -> only p24hAccessible remains.
      await tester.tap(find.text('Wheelchair access'));
      await tester.pumpAndSettle();
      expect(find.text('Pharmacie 24h Accessible'), findsOneWidget);
      expect(find.text('Pharmacie De Garde'), findsNothing);

      // Also enable On duty -> intersection is empty, shows reset button.
      await tester.tap(find.text('On duty'));
      await tester.pumpAndSettle();
      expect(
        find.text('No pharmacies match the active filters.'),
        findsOneWidget,
      );
      expect(find.text('Reset filters'), findsOneWidget);

      // Reset restores all favorites.
      await tester.tap(find.text('Reset filters'));
      await tester.pumpAndSettle();
      expect(find.text('Pharmacie 24h Accessible'), findsOneWidget);
      expect(find.text('Pharmacie De Garde'), findsOneWidget);
    });
  });

  group('SettingsScreen widget tests', () {
    testWidgets('toggling wheelchair access updates AppSettings',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = AppSettings();
      final favorites = FavoritesService();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );

      await tester.pumpWidget(
        _wrapWithProviders(
          child: const SettingsScreen(),
          settings: settings,
          favorites: favorites,
        ),
      );
      await tester.pumpAndSettle();

      final wheelchairTile = find.widgetWithText(
        SwitchListTile,
        'Wheelchair access',
      );
      await tester.scrollUntilVisible(wheelchairTile, 200);
      expect(wheelchairTile, findsOneWidget);
      expect(settings.wheelchairOnlyFilter, isFalse);

      await tester.tap(wheelchairTile);
      await tester.pumpAndSettle();

      expect(settings.wheelchairOnlyFilter, isTrue);
    });
  });
}
