// Live weather fetch (free keyless Open-Meteo + US ZIP lookup) and NDRL track presets cache.

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/app_config.dart';
import 'drag_math.dart';
import 'logbook_models.dart';

class LiveWeatherSnapshot {
  const LiveWeatherSnapshot({
    required this.reading,
    required this.locationLabel,
    required this.fetchedAt,
    this.altimeterInHg,
  });

  final WeatherReading reading;
  final String locationLabel;
  final DateTime fetchedAt;
  final double? altimeterInHg;
}

class WeatherFetchException implements Exception {
  const WeatherFetchException(this.message);
  final String message;
  @override
  String toString() => message;
}

class PitWeatherService {
  PitWeatherService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  static const String _tracksCacheKey = 'ndrl_pit_tools_tracks_cache_v1';
  static const String _tracksEndpoint =
      '${AppConfig.baseUrl}/mobile/api/mobile_logbook_api.php';

  final http.Client _client;
  final bool _ownsClient;

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  /// Load active NDRL tracks (with elevation & ZIP), falling back to local cache offline.
  Future<List<TrackPreset>> loadNdrlTracks() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      final uri = Uri.parse(
        _tracksEndpoint,
      ).replace(queryParameters: const {'action': 'tracks'});
      final resp = await _client
          .get(uri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        final decoded = jsonDecode(resp.body);
        if (decoded is Map &&
            decoded['success'] == true &&
            decoded['tracks'] is List) {
          final tracks = (decoded['tracks'] as List)
              .whereType<Map>()
              .map((m) => TrackPreset.fromJson(Map<String, dynamic>.from(m)))
              .where((t) => t.name.isNotEmpty)
              .toList();
          await prefs.setString(
            _tracksCacheKey,
            jsonEncode(tracks.map((t) => t.toJson()).toList()),
          );
          return tracks;
        }
      }
    } catch (_) {
      // Offline or unreachable — fall back to cached tracks below.
    }

    final cached = prefs.getString(_tracksCacheKey);
    if (cached != null && cached.isNotEmpty) {
      try {
        final list = jsonDecode(cached);
        if (list is List) {
          return list
              .whereType<Map>()
              .map((m) => TrackPreset.fromJson(Map<String, dynamic>.from(m)))
              .toList();
        }
      } catch (_) {}
    }
    return const <TrackPreset>[];
  }

  /// Fetch current weather for a US 5-digit ZIP code or city/state query via Open-Meteo.
  Future<LiveWeatherSnapshot> fetchLiveWeatherByQuery(
    String rawQuery, {
    int? overrideElevationFt,
  }) async {
    final query = rawQuery.trim();
    if (query.isEmpty) {
      throw const WeatherFetchException('Enter a US ZIP code or city name.');
    }

    final geo = await _resolveCoordinates(query);
    return fetchLiveWeatherByCoords(
      latitude: geo.lat,
      longitude: geo.lon,
      locationLabel: geo.label,
      overrideElevationFt: overrideElevationFt,
    );
  }

  Future<LiveWeatherSnapshot> fetchLiveWeatherByCoords({
    required double latitude,
    required double longitude,
    required String locationLabel,
    int? overrideElevationFt,
  }) async {
    final uri = Uri.https('api.open-meteo.com', '/v1/forecast', {
      'latitude': latitude.toStringAsFixed(4),
      'longitude': longitude.toStringAsFixed(4),
      'current':
          'temperature_2m,relative_humidity_2m,surface_pressure,pressure_msl',
      'temperature_unit': 'fahrenheit',
    });

    final resp = await _client
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 15));
    if (resp.statusCode < 200 || resp.statusCode >= 300) {
      throw WeatherFetchException(
        'Weather lookup failed (HTTP ${resp.statusCode}). Enter readings manually.',
      );
    }

    final decoded = jsonDecode(resp.body);
    if (decoded is! Map || decoded['current'] is! Map) {
      throw const WeatherFetchException(
        'Unexpected weather response. Enter readings manually.',
      );
    }
    final current = Map<String, dynamic>.from(decoded['current'] as Map);
    final tempF = _toDouble(current['temperature_2m']);
    final rh = _toDouble(current['relative_humidity_2m']);
    final surfHpa = _toDouble(current['surface_pressure']);
    final mslHpa = _toDouble(current['pressure_msl']);
    final elevMeters = _toDouble(decoded['elevation']);

    if (tempF == null || rh == null || (surfHpa == null && mslHpa == null)) {
      throw const WeatherFetchException(
        'Weather data was incomplete. Enter readings manually.',
      );
    }

    const hpaPerInHg = 33.863886666667;
    final bool hasStation = surfHpa != null && surfHpa > 500;
    final baroInHg = (hasStation ? surfHpa : mslHpa!) / hpaPerInHg;
    final altimeterInHg = mslHpa != null ? (mslHpa / hpaPerInHg) : null;
    final elevFt =
        overrideElevationFt ??
        (elevMeters != null ? (elevMeters * 3.28084).round() : 0);

    return LiveWeatherSnapshot(
      reading: WeatherReading(
        tempF: double.parse(tempF.toStringAsFixed(1)),
        humidityPct: double.parse(rh.toStringAsFixed(1)),
        baroInHg: double.parse(baroInHg.toStringAsFixed(2)),
        baroIsStation: hasStation,
        elevationFt: elevFt.toDouble(),
      ),
      locationLabel: locationLabel,
      fetchedAt: DateTime.now(),
      altimeterInHg: altimeterInHg != null
          ? double.parse(altimeterInHg.toStringAsFixed(2))
          : null,
    );
  }

  Future<({double lat, double lon, String label})> _resolveCoordinates(
    String query,
  ) async {
    // Fast exact lookup for 5-digit US ZIP codes
    if (RegExp(r'^\d{5}$').hasMatch(query)) {
      final zipUri = Uri.https('api.zippopotam.us', '/us/$query');
      final zipResp = await _client
          .get(zipUri, headers: const {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 12));
      if (zipResp.statusCode == 200) {
        final data = jsonDecode(zipResp.body);
        if (data is Map &&
            data['places'] is List &&
            (data['places'] as List).isNotEmpty) {
          final first = Map<String, dynamic>.from(
            (data['places'] as List).first as Map,
          );
          final lat = _toDouble(first['latitude']);
          final lon = _toDouble(first['longitude']);
          if (lat != null && lon != null) {
            final place = '${first['place name'] ?? ''}'.trim();
            final state = '${first['state abbreviation'] ?? ''}'.trim();
            final label = [
              if (place.isNotEmpty) place,
              if (state.isNotEmpty) state,
            ].join(', ');
            return (
              lat: lat,
              lon: lon,
              label: label.isNotEmpty ? '$label ($query)' : query,
            );
          }
        }
      }
      throw WeatherFetchException('Could not find US ZIP code $query.');
    }

    // City / State lookup via Open-Meteo Geocoding
    final geoUri = Uri.https('geocoding-api.open-meteo.com', '/v1/search', {
      'name': query,
      'count': '5',
      'language': 'en',
      'format': 'json',
    });
    final geoResp = await _client
        .get(geoUri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 12));
    if (geoResp.statusCode < 200 || geoResp.statusCode >= 300) {
      throw const WeatherFetchException(
        'Location lookup failed. Try a 5-digit US ZIP code or enter weather manually.',
      );
    }
    final decoded = jsonDecode(geoResp.body);
    final results = decoded is Map && decoded['results'] is List
        ? (decoded['results'] as List).whereType<Map>().toList()
        : <Map>[];
    if (results.isEmpty) {
      throw WeatherFetchException('No location matched "$query".');
    }
    // Prefer US result if present
    final best = Map<String, dynamic>.from(
      results.firstWhere(
        (r) => '${r['country_code'] ?? ''}'.toUpperCase() == 'US',
        orElse: () => results.first,
      ),
    );
    final lat = _toDouble(best['latitude']);
    final lon = _toDouble(best['longitude']);
    if (lat == null || lon == null) {
      throw WeatherFetchException('Coordinates unavailable for "$query".');
    }
    final name = '${best['name'] ?? query}'.trim();
    final admin1 = '${best['admin1'] ?? ''}'.trim();
    final label = admin1.isNotEmpty ? '$name, $admin1' : name;
    return (lat: lat, lon: lon, label: label);
  }

  double? _toDouble(dynamic v) =>
      v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
}
