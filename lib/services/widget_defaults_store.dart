import 'dart:convert';

import 'package:dot_cast/dot_cast.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Centralized store for per-widget default settings (#215) so individual
/// widget models never need direct `SharedPreferences` key management.
class WidgetDefaultsStore {
  static const String keyPrefix = 'widget_defaults.';

  static const Set<String> _instanceBindingKeys = {
    'topic',
    'data_type',
    'struct_meta',
  };

  WidgetDefaultsStore._();

  static String storageKey(String canonicalWidgetType) =>
      '$keyPrefix$canonicalWidgetType';

  /// Strips topic/instance binding fields from a widget's `toJson()` payload,
  /// leaving only reusable visual and behavioral settings.
  static Map<String, dynamic> extractReusableProperties(
    Map<String, dynamic> fullWidgetJson,
  ) => {
    for (final entry in fullWidgetJson.entries)
      if (!_instanceBindingKeys.contains(entry.key)) entry.key: entry.value,
  };

  static bool hasDefaults(
    SharedPreferences preferences,
    String canonicalWidgetType,
  ) => preferences.containsKey(storageKey(canonicalWidgetType));

  static Map<String, dynamic>? getDefaults(
    SharedPreferences preferences,
    String canonicalWidgetType,
  ) {
    final raw = preferences.getString(storageKey(canonicalWidgetType));
    if (raw == null) {
      return null;
    }

    try {
      final decoded = tryCast<Map<String, dynamic>>(jsonDecode(raw));
      if (decoded == null) {
        return null;
      }
      return extractReusableProperties(decoded);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveDefaults(
    SharedPreferences preferences,
    String canonicalWidgetType,
    Map<String, dynamic> propertiesJson,
  ) async {
    final sanitized = extractReusableProperties(propertiesJson);
    await preferences.setString(
      storageKey(canonicalWidgetType),
      jsonEncode(sanitized),
    );
  }

  static Future<void> clearDefaults(
    SharedPreferences preferences,
    String canonicalWidgetType,
  ) async {
    await preferences.remove(storageKey(canonicalWidgetType));
  }
}
