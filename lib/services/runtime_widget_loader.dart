import 'dart:convert';

import 'package:dot_cast/dot_cast.dart';
import 'package:elastic_sdk/elastic_sdk.dart';
import 'package:http/http.dart';

import 'package:elastic_dashboard/services/log.dart';
import 'package:elastic_dashboard/services/nt_widget_registry.dart';
import 'package:elastic_dashboard/services/runtime_widget_io.dart'
    if (dart.library.js_interop) 'package:elastic_dashboard/services/runtime_widget_io_stub.dart';

/// Opt-in, zero-setup loader for AOT-safe declarative runtime widgets.
///
/// Discovers `.json` widget manifests from a local drop-in directory (Desktop)
/// or optionally from the built-in WPILib `WebServer` deploy directory when
/// present, registering valid widgets directly into `NTWidgetRegistry`.
class RuntimeWidgetLoader {
  RuntimeWidgetLoader._();

  /// Parses either a single `RuntimeWidgetSpec` JSON object or a bundle of the
  /// form `{"widgets": [ ... ]}` and registers each spec in `NTWidgetRegistry`.
  static List<RuntimeWidgetSpec> registerFromJsonString(String jsonContent) {
    final decoded = jsonDecode(jsonContent);
    final specs = <RuntimeWidgetSpec>[];

    if (decoded is Map<String, dynamic>) {
      final rawList = decoded['widgets'];
      if (rawList is List) {
        for (final entry in rawList.whereType<Map<String, dynamic>>()) {
          final spec = RuntimeWidgetSpec.fromJson(entry);
          NTWidgetRegistry.registerRuntimeSpec(spec);
          specs.add(spec);
        }
      } else {
        final spec = RuntimeWidgetSpec.fromJson(decoded);
        NTWidgetRegistry.registerRuntimeSpec(spec);
        specs.add(spec);
      }
    } else if (decoded is List) {
      for (final entry in decoded.whereType<Map<String, dynamic>>()) {
        final spec = RuntimeWidgetSpec.fromJson(entry);
        NTWidgetRegistry.registerRuntimeSpec(spec);
        specs.add(spec);
      }
    } else {
      throw const FormatException(
        'Expected a JSON object or array of runtime widget specs.',
      );
    }

    return specs;
  }

  /// Lazily loads `.json` runtime widget specs from a local drop-in directory.
  /// Returns an empty list without throwing if the directory does not exist,
  /// on Web, or if individual files are malformed.
  static Future<List<RuntimeWidgetSpec>> loadFromDirectoryPath(
    String directoryPath,
  ) async {
    final loaded = <RuntimeWidgetSpec>[];
    List<String> files;
    try {
      files = await readJsonFilesFromDirectory(directoryPath);
    } catch (error) {
      logger.warning(
        'Failed reading runtime widget directory at $directoryPath',
        error,
      );
      return const [];
    }

    for (final content in files) {
      try {
        loaded.addAll(registerFromJsonString(content));
      } catch (error) {
        logger.warning('Skipping invalid runtime widget manifest', error);
      }
    }
    return loaded;
  }

  /// Optional discovery over WPILib's built-in HTTP `WebServer` (port 5800 by
  /// default, matching `ElasticLayoutDownloader`) under `/widgets/`.
  /// Safe no-op if disconnected or if the robot does not serve `/widgets/`.
  static Future<List<RuntimeWidgetSpec>> loadFromRobotWebServer({
    required Client client,
    required TelemetryClient telemetry,
    required String robotIp,
    int port = 5800,
  }) async {
    if (!telemetry.isConnected) {
      return const [];
    }

    final indexUri = Uri.parse('http://$robotIp:$port/widgets/?format=json');
    Response indexResponse;
    try {
      indexResponse = await client.get(indexUri);
    } catch (_) {
      return const [];
    }

    if (indexResponse.statusCode < 200 || indexResponse.statusCode >= 300) {
      return const [];
    }

    Map<String, dynamic>? indexJson;
    try {
      indexJson = tryCast<Map<String, dynamic>>(jsonDecode(indexResponse.body));
    } catch (_) {
      return const [];
    }

    final files = tryCast<List<dynamic>>(indexJson?['files']);
    if (files == null) {
      return const [];
    }

    final loaded = <RuntimeWidgetSpec>[];
    for (final fileEntry in files.whereType<Map<String, dynamic>>()) {
      final fileName = tryCast<String>(fileEntry['name']);
      if (fileName == null || !fileName.toLowerCase().endsWith('.json')) {
        continue;
      }
      final fileUri = Uri.parse(
        'http://$robotIp:$port/widgets/${Uri.encodeComponent(fileName)}',
      );
      try {
        final fileResp = await client.get(fileUri);
        if (fileResp.statusCode >= 200 && fileResp.statusCode < 300) {
          loaded.addAll(registerFromJsonString(fileResp.body));
        }
      } catch (error) {
        logger.warning(
          'Skipping invalid remote runtime widget "$fileName"',
          error,
        );
      }
    }
    return loaded;
  }
}
