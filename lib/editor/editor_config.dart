import 'dart:convert';
import 'dart:io';

import '../weather/weather_service.dart';
import 'editor_storage.dart';

class EditorConfig {
  const EditorConfig({
    required this.writingFolder,
    required this.recentFiles,
    required this.weatherLocations,
    required this.weatherSelectedId,
    required this.themeIndex,
  });

  final String writingFolder;
  final List<String> recentFiles;
  final List<WeatherLocation> weatherLocations;
  final String? weatherSelectedId;
  final int themeIndex;

  EditorConfig copyWith({
    String? writingFolder,
    List<String>? recentFiles,
    List<WeatherLocation>? weatherLocations,
    String? weatherSelectedId,
    int? themeIndex,
  }) {
    return EditorConfig(
      writingFolder: writingFolder ?? this.writingFolder,
      recentFiles: recentFiles ?? this.recentFiles,
      weatherLocations: weatherLocations ?? this.weatherLocations,
      weatherSelectedId: weatherSelectedId ?? this.weatherSelectedId,
      themeIndex: themeIndex ?? this.themeIndex,
    );
  }
}

class EditorConfigStore {
  const EditorConfigStore();

  String configPath() {
    final home = Platform.environment['HOME'] ?? '';
    if (home.isEmpty) return '.writer/config.json';
    return '$home${Platform.pathSeparator}.writer${Platform.pathSeparator}config.json';
  }

  String defaultDocumentsPath(String fileName) {
    final home = Platform.environment['HOME'];
    if (home == null || home.isEmpty) return fileName;
    return '$home${Platform.pathSeparator}Documents${Platform.pathSeparator}$fileName';
  }

  String defaultWritingFolder() {
    final home = Platform.environment['HOME'] ?? '';
    if (home.isEmpty) return defaultDocumentsPath('Writing/Lists');
    return '$home${Platform.pathSeparator}Documents${Platform.pathSeparator}Writing${Platform.pathSeparator}Lists';
  }

  Future<EditorConfig> load() async {
    final configFile = File(configPath());
    if (!await configFile.exists()) {
      return const EditorConfig(
        writingFolder: '',
        recentFiles: [],
        weatherLocations: [],
        weatherSelectedId: null,
        themeIndex: 1,
      );
    }

    try {
      final raw = await configFile.readAsString();
      final data = jsonDecode(raw) as Map<String, dynamic>;
      final folder = data['writingFolder'] as String?;
      final recent = (data['recentFiles'] as List<dynamic>?)?.whereType<String>().toList() ?? [];
      final rawWeather = data['weatherLocations'] as List<dynamic>?;
      final weatherLocations = <WeatherLocation>[];
      if (rawWeather != null) {
        for (final entry in rawWeather) {
          if (entry is Map<String, dynamic>) {
            try {
              weatherLocations.add(WeatherLocation.fromJson(entry));
            } catch (_) {}
          }
        }
      }
      final weatherSelected = data['weatherSelected'] as String?;
      final themeIndex = data['themeIndex'] as int?;
      return EditorConfig(
        writingFolder: folder?.trim().isNotEmpty == true ? normalizePath(folder!.trim()) : '',
        recentFiles: recent,
        weatherLocations: weatherLocations,
        weatherSelectedId: weatherSelected,
        themeIndex: themeIndex ?? 1,
      );
    } catch (_) {
      return const EditorConfig(
        writingFolder: '',
        recentFiles: [],
        weatherLocations: [],
        weatherSelectedId: null,
        themeIndex: 1,
      );
    }
  }

  Future<void> save(EditorConfig config) async {
    final configFile = File(configPath());
    await configFile.parent.create(recursive: true);
    final payload = <String, dynamic>{
      'writingFolder': config.writingFolder,
      'recentFiles': config.recentFiles,
      'weatherLocations': config.weatherLocations.map((loc) => loc.toJson()).toList(),
      'weatherSelected': config.weatherSelectedId,
      'themeIndex': config.themeIndex,
    };
    await configFile.writeAsString(jsonEncode(payload));
  }
}
