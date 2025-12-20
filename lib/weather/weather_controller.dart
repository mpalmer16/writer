import 'package:flutter/foundation.dart';

import 'weather_service.dart';

class WeatherController extends ChangeNotifier {
  WeatherController({
    required WeatherService service,
    List<WeatherLocation> locations = const [],
    String? selectedId,
  })  : _service = service,
        _locations = List<WeatherLocation>.from(locations),
        _selectedId = selectedId;

  final WeatherService _service;
  WeatherSnapshot? _weather;
  bool _loading = false;
  List<WeatherLocation> _locations;
  String? _selectedId;

  WeatherSnapshot? get weather => _weather;
  bool get loading => _loading;
  List<WeatherLocation> get locations => List<WeatherLocation>.unmodifiable(_locations);
  String? get selectedId => _selectedId;

  void updateFromConfig({
    required List<WeatherLocation> locations,
    required String? selectedId,
  }) {
    _locations = List<WeatherLocation>.from(locations);
    _selectedId = selectedId;
    notifyListeners();
  }

  WeatherLocation? resolveSelected() {
    if (_locations.isEmpty) return null;
    if (_selectedId == null || _selectedId!.isEmpty) {
      return _locations.first;
    }
    for (final location in _locations) {
      if (location.id == _selectedId) return location;
    }
    return _locations.first;
  }

  Future<void> refresh({bool initial = false, void Function(Object error)? onError}) async {
    final selected = resolveSelected();
    if (selected == null) return;
    if (_selectedId != selected.id) {
      _selectedId = selected.id;
      notifyListeners();
    }
    _loading = true;
    notifyListeners();
    try {
      final snapshot = await _service.fetchCurrent(selected);
      _weather = snapshot;
      notifyListeners();
    } catch (e) {
      if (!initial) {
        onError?.call(e);
      }
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<WeatherLocation> addLocationFromZip(
    String zip, {
    String? label,
  }) async {
    final location = await _service.locationFromZip(zip, label: label);
    final existing = _locations.indexWhere((loc) => loc.id == location.id);
    if (existing >= 0) {
      _locations[existing] = location;
    } else {
      _locations.add(location);
    }
    _selectedId = location.id;
    notifyListeners();
    return location;
  }

  void selectLocation(WeatherLocation location) {
    if (_selectedId == location.id) return;
    _selectedId = location.id;
    notifyListeners();
  }
}
