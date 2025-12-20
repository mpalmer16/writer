import 'dart:convert';
import 'dart:io';

class WeatherLocation {
  WeatherLocation({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    this.zip,
  });

  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final String? zip;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'latitude': latitude,
        'longitude': longitude,
        'zip': zip,
      };

  factory WeatherLocation.fromJson(Map<String, dynamic> json) {
    final lat = json['latitude'];
    final lon = json['longitude'];
    if (lat is! num || lon is! num) {
      throw const FormatException('Invalid weather location coordinates.');
    }
    return WeatherLocation(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      latitude: lat.toDouble(),
      longitude: lon.toDouble(),
      zip: json['zip'] as String?,
    );
  }
}

class WeatherSnapshot {
  const WeatherSnapshot({
    required this.locationName,
    required this.currentTemperature,
    required this.currentTemperatureUnit,
    required this.currentConditions,
    required this.forecastHigh,
    required this.forecastLow,
    required this.forecastTemperatureUnit,
    required this.forecastSummary,
    required this.isDaytime,
    required this.fetchedAt,
  });

  final String locationName;
  final int? currentTemperature;
  final String currentTemperatureUnit;
  final String currentConditions;
  final int? forecastHigh;
  final int? forecastLow;
  final String forecastTemperatureUnit;
  final String forecastSummary;
  final bool isDaytime;
  final DateTime fetchedAt;
}

class WeatherService {
  WeatherService({HttpClient? client}) : _client = client ?? HttpClient();

  final HttpClient _client;

  void dispose() {
    _client.close(force: true);
  }

  Future<WeatherSnapshot> fetchCurrent(WeatherLocation location) async {
    final pointUri = Uri.parse(
      'https://api.weather.gov/points/${location.latitude},${location.longitude}',
    );
    final pointJson = await _getJson(pointUri);
    final forecastUrl = _readString(pointJson, ['properties', 'forecast']);
    final stationsUrl = _readString(pointJson, ['properties', 'observationStations']);
    if (forecastUrl.isEmpty) {
      throw const FormatException('Missing forecast URL.');
    }

    final forecastJson = await _getJson(Uri.parse(forecastUrl));
    final properties = forecastJson['properties'];
    if (properties is! Map<String, dynamic>) {
      throw const FormatException('Missing forecast properties.');
    }
    final periods = properties['periods'];
    if (periods is! List || periods.isEmpty) {
      throw const FormatException('Missing forecast periods.');
    }

    final first = periods.first;
    if (first is! Map<String, dynamic>) {
      throw const FormatException('Invalid forecast period.');
    }

    final current = await _fetchCurrentConditions(stationsUrl);
    final currentTemp = current.temperature;
    final currentUnit = current.temperatureUnit;
    final currentSummary = current.summary.isEmpty ? 'Current' : current.summary;

    final forecast = _forecastForToday(periods);

    return WeatherSnapshot(
      locationName: location.name,
      currentTemperature: currentTemp,
      currentTemperatureUnit: currentUnit,
      currentConditions: currentSummary,
      forecastHigh: forecast.high,
      forecastLow: forecast.low,
      forecastTemperatureUnit: forecast.unit,
      forecastSummary: forecast.summary,
      isDaytime: forecast.isDaytime,
      fetchedAt: DateTime.now(),
    );
  }

  _ForecastSummary _forecastForToday(List periods) {
    int? high;
    int? low;
    var summary = 'Unknown';
    var unit = 'F';
    var daytime = true;

    DateTime? today;
    _ForecastPeriod? dayPeriod;
    _ForecastPeriod? nightPeriod;

    for (final entry in periods) {
      if (entry is! Map<String, dynamic>) continue;
      final parsed = _ForecastPeriod.fromJson(entry);
      if (parsed == null) continue;
      today ??= DateTime.now();
      if (parsed.startTime.year != today.year ||
          parsed.startTime.month != today.month ||
          parsed.startTime.day != today.day) {
        if (dayPeriod != null || nightPeriod != null) break;
        continue;
      }

      if (parsed.isDaytime && dayPeriod == null) {
        dayPeriod = parsed;
      } else if (!parsed.isDaytime && nightPeriod == null) {
        nightPeriod = parsed;
      }

      if (dayPeriod != null && nightPeriod != null) break;
    }

    final fallback = periods.first is Map<String, dynamic>
        ? _ForecastPeriod.fromJson(periods.first as Map<String, dynamic>)
        : null;
    final sourceDay = dayPeriod ?? fallback;
    final sourceNight = nightPeriod ?? fallback;
    String? daySummary;
    String? nightSummary;
    if (sourceDay != null) {
      high = sourceDay.temperature;
      daySummary = sourceDay.shortForecast;
      summary = sourceDay.shortForecast;
      unit = sourceDay.temperatureUnit;
      daytime = sourceDay.isDaytime;
    }
    if (sourceNight != null) {
      low = sourceNight.temperature;
      nightSummary = sourceNight.shortForecast;
      unit = sourceNight.temperatureUnit;
    }

    if (daySummary != null && nightSummary != null && daySummary != nightSummary) {
      summary = 'Day: $daySummary · Night: $nightSummary';
    } else if (nightSummary != null && daySummary == null) {
      summary = nightSummary;
    }

    return _ForecastSummary(
      high: high,
      low: low,
      unit: unit,
      summary: summary,
      isDaytime: daytime,
    );
  }

  Future<_CurrentConditions> _fetchCurrentConditions(String stationsUrl) async {
    if (stationsUrl.isEmpty) {
      return const _CurrentConditions.empty();
    }

    try {
      final stationsJson = await _getJson(Uri.parse(stationsUrl));
      final features = stationsJson['features'];
      if (features is! List || features.isEmpty) {
        return const _CurrentConditions.empty();
      }

      final first = features.first;
      if (first is! Map<String, dynamic>) {
        return const _CurrentConditions.empty();
      }

      final stationUrl = _readString(first, ['id']);
      if (stationUrl.isEmpty) {
        return const _CurrentConditions.empty();
      }

      final observationUrl = Uri.parse('$stationUrl/observations/latest');
      final observationJson = await _getJson(observationUrl);
      final properties = observationJson['properties'];
      if (properties is! Map<String, dynamic>) {
        return const _CurrentConditions.empty();
      }

      final temp = properties['temperature'];
      final summary = properties['textDescription'] as String? ?? '';
      if (temp is! Map<String, dynamic>) {
        return _CurrentConditions(summary: summary);
      }

      final value = temp['value'];
      final unit = temp['unitCode'] as String? ?? '';
      if (value is! num) {
        return _CurrentConditions(summary: summary);
      }

      final fahrenheit = _toFahrenheit(value.toDouble(), unit);
      if (fahrenheit == null) {
        return _CurrentConditions(summary: summary);
      }

      return _CurrentConditions(
        temperature: fahrenheit.round(),
        temperatureUnit: 'F',
        summary: summary,
      );
    } catch (_) {
      return const _CurrentConditions.empty();
    }
  }

  Future<WeatherLocation> locationFromZip(String zip, {String? label}) async {
    final cleaned = zip.trim();
    if (cleaned.isEmpty) {
      throw const FormatException('Zip code is required.');
    }

    final zipJson = await _getJson(Uri.parse('https://api.zippopotam.us/us/$cleaned'));
    final places = zipJson['places'];
    if (places is! List || places.isEmpty) {
      throw const FormatException('Zip code not found.');
    }

    final first = places.first;
    if (first is! Map<String, dynamic>) {
      throw const FormatException('Invalid zip response.');
    }

    final latStr = first['latitude'];
    final lonStr = first['longitude'];
    if (latStr is! String || lonStr is! String) {
      throw const FormatException('Missing zip coordinates.');
    }
    final lat = double.tryParse(latStr);
    final lon = double.tryParse(lonStr);
    if (lat == null || lon == null) {
      throw const FormatException('Invalid zip coordinates.');
    }

    final place = first['place name'] as String? ?? '';
    final state = first['state abbreviation'] as String? ?? '';
    final fallback = place.isEmpty ? cleaned : '$place, $state'.trim();
    final name = (label?.trim().isNotEmpty == true) ? label!.trim() : fallback;

    return WeatherLocation(
      id: _locationId(lat, lon, cleaned),
      name: name,
      latitude: lat,
      longitude: lon,
      zip: cleaned,
    );
  }

  static String _locationId(double lat, double lon, String? zip) {
    final z = zip ?? '';
    return '$z:${lat.toStringAsFixed(4)},${lon.toStringAsFixed(4)}';
  }

  Future<Map<String, dynamic>> _getJson(Uri uri) async {
    final request = await _client.getUrl(uri);
    request.headers.set('User-Agent', 'Writer/1.0 (weather)');
    request.headers.set('Accept', 'application/geo+json, application/json');
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    if (response.statusCode != 200) {
      throw HttpException('Weather request failed (${response.statusCode}).');
    }
    final decoded = jsonDecode(body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Unexpected response.');
    }
    return decoded;
  }

  String _readString(Map<String, dynamic> json, List<String> path) {
    dynamic current = json;
    for (final key in path) {
      if (current is Map<String, dynamic>) {
        current = current[key];
      } else {
        return '';
      }
    }
    return current is String ? current : '';
  }

  double? _toFahrenheit(double value, String unitCode) {
    if (unitCode.contains('degC')) {
      return (value * 9 / 5) + 32;
    }
    if (unitCode.contains('degF')) {
      return value;
    }
    return null;
  }
}

class _ForecastSummary {
  const _ForecastSummary({
    required this.high,
    required this.low,
    required this.unit,
    required this.summary,
    required this.isDaytime,
  });

  final int? high;
  final int? low;
  final String unit;
  final String summary;
  final bool isDaytime;
}

class _ForecastPeriod {
  _ForecastPeriod({
    required this.temperature,
    required this.temperatureUnit,
    required this.shortForecast,
    required this.isDaytime,
    required this.startTime,
  });

  final int temperature;
  final String temperatureUnit;
  final String shortForecast;
  final bool isDaytime;
  final DateTime startTime;

  static _ForecastPeriod? fromJson(Map<String, dynamic> json) {
    final temperature = json['temperature'];
    final temperatureUnit = json['temperatureUnit'];
    final shortForecast = json['shortForecast'];
    final isDaytime = json['isDaytime'];
    final startTime = json['startTime'];
    if (temperature is! num ||
        temperatureUnit is! String ||
        shortForecast is! String ||
        isDaytime is! bool ||
        startTime is! String) {
      return null;
    }
    final parsedStart = DateTime.tryParse(startTime);
    if (parsedStart == null) return null;
    return _ForecastPeriod(
      temperature: temperature.toInt(),
      temperatureUnit: temperatureUnit,
      shortForecast: shortForecast,
      isDaytime: isDaytime,
      startTime: parsedStart,
    );
  }
}

class _CurrentConditions {
  const _CurrentConditions({
    this.temperature,
    this.temperatureUnit = 'F',
    this.summary = '',
  });

  final int? temperature;
  final String temperatureUnit;
  final String summary;

  const _CurrentConditions.empty()
      : temperature = null,
        temperatureUnit = 'F',
        summary = '';
}
