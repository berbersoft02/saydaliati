import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import 'package:saydaliati/core/services/favorites_service.dart';
import 'package:saydaliati/core/state/app_settings.dart';
import 'package:saydaliati/features/pharmacy_details/pharmacy_details_screen.dart';
import 'package:saydaliati/features/search/search_screen.dart';
import 'package:saydaliati/l10n/app_localizations.dart';
import 'package:saydaliati/models/pharmacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapWithProviders({
  required Widget child,
  required AppSettings settings,
  required FavoritesService favorites,
  Locale locale = const Locale('en'),
}) {
  return MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: settings),
      ChangeNotifierProvider.value(value: favorites),
    ],
    child: MaterialApp(
      locale: locale,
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

  group('PharmacyDetailsScreen weekly schedule', () {
    testWidgets('renders localized 7-day schedule and highlights Today',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = AppSettings();
      final favorites = FavoritesService();
      await favorites.load();

      const pharmacy = Pharmacy(
        id: '10',
        name: 'Pharmacie El Afia',
        address: 'Alger Centre',
        location: LatLng(36.7538, 3.0588),
        openingHoursRaw: 'Mo-Fr 08:00-12:00,14:00-18:00; Sa 09:00-13:00; Su off',
        openingHours: ['Mo-Fr 08:00-12:00,14:00-18:00; Sa 09:00-13:00; Su off'],
      );

      // Wednesday 10:00
      final wednesday = DateTime(2026, 7, 15, 10, 0);

      await tester.pumpWidget(
        _wrapWithProviders(
          child: PharmacyDetailsScreen(
            pharmacy: pharmacy,
            currentTime: wednesday,
          ),
          settings: settings,
          favorites: favorites,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('08:00–12:00, 14:00–18:00'), findsNWidgets(5));
      expect(find.text('09:00–13:00'), findsOneWidget);
      expect(find.text('Closed'), findsOneWidget);
      expect(find.text('Wed'), findsOneWidget);
    });

    testWidgets('falls back to raw opening hours text when spec is unparseable',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      final settings = AppSettings();
      final favorites = FavoritesService();
      await favorites.load();

      const pharmacy = Pharmacy(
        id: '11',
        name: 'Pharmacie Soleil',
        address: 'Oran',
        location: LatLng(35.6971, -0.6308),
        openingHoursRaw: 'sunrise-sunset',
        openingHours: ['sunrise-sunset'],
      );

      await tester.pumpWidget(
        _wrapWithProviders(
          child: PharmacyDetailsScreen(
            pharmacy: pharmacy,
            currentTime: DateTime(2026, 7, 15, 10, 0),
          ),
          settings: settings,
          favorites: favorites,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Today'), findsNothing);
      expect(find.text('sunrise-sunset'), findsOneWidget);
    });
  });

  group('SearchScreen recent searches', () {
    testWidgets('displays recent searches and allows removing one item',
        (tester) async {
      SharedPreferences.setMockInitialValues({
        'recent_searches_v1': ['Hydra', 'Didouche'],
      });
      final settings = AppSettings();
      final favorites = FavoritesService();
      await favorites.load();

      await tester.pumpWidget(
        _wrapWithProviders(
          child: const SearchScreen(),
          settings: settings,
          favorites: favorites,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Hydra'), findsOneWidget);
      expect(find.text('Didouche'), findsOneWidget);

      final removeButtons = find.byTooltip('Remove');
      expect(removeButtons, findsNWidgets(2));

      // Remove first recent search ('Hydra')
      await tester.tap(removeButtons.first);
      await tester.pumpAndSettle();

      expect(find.text('Hydra'), findsNothing);
      expect(find.text('Didouche'), findsOneWidget);
      expect(favorites.recentSearches, ['Didouche']);
    });
  });
}
