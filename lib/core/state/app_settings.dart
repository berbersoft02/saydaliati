import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../utils/pharmacy_filter.dart';

/// Persists user preferences and broadcasts changes.
class AppSettings extends ChangeNotifier {
  static const _kLocale = 'locale';
  static const _kOpenOnly = 'open_only';
  static const _kOnDutyOnly = 'on_duty_only';
  static const _kWheelchairOnly = 'wheelchair_only';
  static const _kIncludeUnknown = 'include_unknown_open';
  static const _kSortOrder = 'sort_order';
  static const _kThemeMode = 'theme_mode';
  static const _kRadius = 'search_radius_m';

  Locale _locale = const Locale('fr');
  bool _openOnlyFilter = false;
  bool _onDutyOnlyFilter = false;
  bool _wheelchairOnlyFilter = false;
  bool _includeUnknownWhenOpenOnly = false;
  PharmacySortOrder _sortOrder = PharmacySortOrder.openFirstThenDistance;
  ThemeMode _themeMode = ThemeMode.system;
  int _searchRadiusMeters = AppConfig.searchRadiusMeters;
  bool _loaded = false;

  Locale get locale => _locale;
  bool get openOnlyFilter => _openOnlyFilter;
  bool get onDutyOnlyFilter => _onDutyOnlyFilter;
  bool get wheelchairOnlyFilter => _wheelchairOnlyFilter;
  bool get includeUnknownWhenOpenOnly => _includeUnknownWhenOpenOnly;
  PharmacySortOrder get sortOrder => _sortOrder;
  ThemeMode get themeMode => _themeMode;
  int get searchRadiusMeters => _searchRadiusMeters;
  bool get isLoaded => _loaded;

  AppSettings() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_kLocale);
    if (code != null) {
      _locale = Locale(code);
    }
    _openOnlyFilter = prefs.getBool(_kOpenOnly) ?? false;
    _onDutyOnlyFilter = prefs.getBool(_kOnDutyOnly) ?? false;
    _wheelchairOnlyFilter = prefs.getBool(_kWheelchairOnly) ?? false;
    _includeUnknownWhenOpenOnly = prefs.getBool(_kIncludeUnknown) ?? false;
    final sort = prefs.getString(_kSortOrder);
    _sortOrder = switch (sort) {
      'distance' => PharmacySortOrder.distanceOnly,
      _ => PharmacySortOrder.openFirstThenDistance,
    };
    final theme = prefs.getString(_kThemeMode);
    _themeMode = switch (theme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    _searchRadiusMeters =
        prefs.getInt(_kRadius) ?? AppConfig.searchRadiusMeters;
    if (!AppConfig.radiusOptionsMeters.contains(_searchRadiusMeters)) {
      _searchRadiusMeters = AppConfig.searchRadiusMeters;
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setLocale(Locale locale) async {
    _locale = locale;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLocale, locale.languageCode);
  }

  Future<void> setOpenOnlyFilter(bool value) async {
    _openOnlyFilter = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOpenOnly, value);
  }

  Future<void> setOnDutyOnlyFilter(bool value) async {
    _onDutyOnlyFilter = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kOnDutyOnly, value);
  }

  Future<void> setWheelchairOnlyFilter(bool value) async {
    _wheelchairOnlyFilter = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kWheelchairOnly, value);
  }

  Future<void> setIncludeUnknownWhenOpenOnly(bool value) async {
    _includeUnknownWhenOpenOnly = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kIncludeUnknown, value);
  }

  Future<void> setSortOrder(PharmacySortOrder order) async {
    _sortOrder = order;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final value = switch (order) {
      PharmacySortOrder.openFirstThenDistance => 'open_first',
      PharmacySortOrder.distanceOnly => 'distance',
    };
    await prefs.setString(_kSortOrder, value);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    final value = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_kThemeMode, value);
  }

  Future<void> setSearchRadiusMeters(int meters) async {
    _searchRadiusMeters = meters;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_kRadius, meters);
  }
}
