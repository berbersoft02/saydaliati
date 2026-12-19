import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:saydaliati/core/services/favorites_service.dart';
import 'package:saydaliati/core/state/app_settings.dart';
import 'package:saydaliati/core/utils/pharmacy_filter.dart';
import 'package:saydaliati/features/favorites/favorites_screen.dart';
import 'package:saydaliati/features/settings/settings_screen.dart';
import 'package:saydaliati/l10n/app_localizations.dart';
import 'package:saydaliati/models/pharmacy.dart';
import 'package:saydaliati/widgets/pharmacy_card.dart';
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

    testWidgets('toggling sort chip switches between open-first and nearest-first',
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
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );

      // Position right next to pOnDutyNotAccessible (36.745, 3.040).
      final userPos = Position(
        latitude: 36.745,
        longitude: 3.040,
        timestamp: DateTime(2026, 7, 15, 10, 0),
        accuracy: 10,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      );

      await tester.pumpWidget(
        _wrapWithProviders(
          child: FavoritesScreen(userPosition: userPos),
          settings: settings,
          favorites: favorites,
        ),
      );
      await tester.pumpAndSettle();

      // Open-first puts 24/7 pharmacy above closed pharmacy.
      expect(find.text('Open first'), findsOneWidget);
      final cardsBefore =
          tester.widgetList<PharmacyCard>(find.byType(PharmacyCard)).toList();
      expect(cardsBefore.first.pharmacy.id, '1');

      await tester.tap(find.text('Open first'));
      await tester.pumpAndSettle();

      expect(settings.sortOrder, PharmacySortOrder.distanceOnly);
      expect(find.text('Nearest first'), findsOneWidget);
      final cardsAfter =
          tester.widgetList<PharmacyCard>(find.byType(PharmacyCard)).toList();
      expect(cardsAfter.first.pharmacy.id, '2');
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

    testWidgets('selecting Nearest first updates AppSettings sortOrder',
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

      final nearestBtn = find.text('Nearest first');
      await tester.scrollUntilVisible(nearestBtn, 200);
      await tester.tap(nearestBtn);
      await tester.pumpAndSettle();

      expect(settings.sortOrder, PharmacySortOrder.distanceOnly);
    });
  });

  group('PharmacyCard transitionLabel', () {
    testWidgets('formats open and closed transition hints in EN and FR',
        (tester) async {
      const scheduled = Pharmacy(
        id: '3',
        name: 'Pharmacie Horaire',
        address: 'Alger',
        location: LatLng(36.754, 3.059),
        openingHoursRaw: 'Mo-Sa 08:00-20:00; Su off',
      );
      final wedMorning = DateTime(2026, 7, 15, 10, 30);
      final lunchBreak = DateTime(2026, 7, 15, 13, 0);
      const split = Pharmacy(
        id: '4',
        name: 'Pharmacie Midi',
        address: 'Alger',
        location: LatLng(36.754, 3.059),
        openingHoursRaw: 'Mo-Fr 08:00-12:00,14:00-18:00',
      );
      final sunAfternoon = DateTime(2026, 7, 19, 14, 0);

      late AppLocalizations enL10n;
      late AppLocalizations frL10n;

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          supportedLocales: const [Locale('en'), Locale('fr'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
            builder: (context) {
              enL10n = AppLocalizations.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        PharmacyCard.transitionLabel(scheduled, enL10n, at: wedMorning),
        'Closes at 20:00',
      );
      expect(
        PharmacyCard.transitionLabel(split, enL10n, at: lunchBreak),
        'Opens at 14:00',
      );
      expect(
        PharmacyCard.transitionLabel(scheduled, enL10n, at: sunAfternoon),
        'Opens Mon at 08:00',
      );

      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('fr'),
          supportedLocales: const [Locale('en'), Locale('fr'), Locale('ar')],
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: Builder(
            builder: (context) {
              frL10n = AppLocalizations.of(context);
              return const SizedBox.shrink();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        PharmacyCard.transitionLabel(scheduled, frL10n, at: wedMorning),
        'Ferme à 20:00',
      );
      expect(
        PharmacyCard.transitionLabel(scheduled, frL10n, at: sunAfternoon),
        'Ouvre lun. à 08:00',
      );
    });
  });
}
