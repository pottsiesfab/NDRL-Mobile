// Immutable data models for Offline-First Car Logbook & Track Presets.

import 'dart:math' as math;

import 'drag_math.dart';

final math.Random _uuidRng = math.Random.secure();

/// Generate a standard RFC-4122 v4 UUID without extra package dependencies.
String generateLogbookUuid() {
  final bytes = List<int>.generate(16, (_) => _uuidRng.nextInt(256));
  bytes[6] = (bytes[6] & 0x0f) | 0x40;
  bytes[8] = (bytes[8] & 0x3f) | 0x80;
  String hex(int v) => v.toRadixString(16).padLeft(2, '0');
  final b = bytes.map(hex).join();
  return '${b.substring(0, 8)}-${b.substring(8, 12)}-${b.substring(12, 16)}-${b.substring(16, 20)}-${b.substring(20, 32)}';
}

double? _d(dynamic v) {
  if (v == null || '$v'.trim().isEmpty) return null;
  return v is num ? v.toDouble() : double.tryParse('$v');
}

int? _i(dynamic v) {
  if (v == null || '$v'.trim().isEmpty) return null;
  return v is num ? v.toInt() : int.tryParse('$v');
}

bool _b(dynamic v, [bool fallback = true]) {
  if (v == null) return fallback;
  if (v is bool) return v;
  return v == 1 || '$v' == '1' || '$v'.toLowerCase() == 'true';
}

class TrackPreset {
  const TrackPreset({
    required this.trackId,
    required this.name,
    required this.city,
    required this.state,
    required this.zipCode,
    this.elevationFt,
    this.trackLengthFt,
  });

  final int trackId;
  final String name;
  final String city;
  final String state;
  final String zipCode;
  final int? elevationFt;
  final int? trackLengthFt;

  String get locationLabel {
    final parts = [
      if (city.isNotEmpty) city,
      if (state.isNotEmpty) state,
    ];
    return parts.join(', ');
  }

  String get weatherLookupQuery =>
      zipCode.isNotEmpty ? zipCode : locationLabel;

  factory TrackPreset.fromJson(Map<String, dynamic> json) => TrackPreset(
    trackId: _i(json['track_id']) ?? 0,
    name: '${json['name'] ?? ''}'.trim(),
    city: '${json['city'] ?? ''}'.trim(),
    state: '${json['state'] ?? ''}'.trim(),
    zipCode: '${json['zip_code'] ?? ''}'.trim(),
    elevationFt: _i(json['track_elevation']),
    trackLengthFt: _i(json['track_length']),
  );

  Map<String, dynamic> toJson() => {
    'track_id': trackId,
    'name': name,
    'city': city,
    'state': state,
    'zip_code': zipCode,
    'track_elevation': elevationFt,
    'track_length': trackLengthFt,
  };
}

class LogbookCar {
  const LogbookCar({
    required this.clientUuid,
    required this.name,
    this.portalMscId,
    this.carNumber = '',
    this.className = '',
    this.weightLbs,
    this.inductionType = InductionType.na,
    this.defaultDistance = RaceDistance.quarter,
    this.customDaFactor,
    this.notes = '',
    required this.updatedAtMs,
    this.deletedAtMs,
    this.dirty = false,
  });

  final String clientUuid;
  final int? portalMscId;
  final String name;
  final String carNumber;
  final String className;
  final double? weightLbs;
  final InductionType inductionType;
  final RaceDistance defaultDistance;

  /// Optional bracket-racer custom tuning factor: seconds change per +1,000 ft DA.
  final double? customDaFactor;
  final String notes;
  final int updatedAtMs;
  final int? deletedAtMs;
  final bool dirty;

  bool get isDeleted => deletedAtMs != null && deletedAtMs! > 0;

  LogbookCar copyWith({
    String? name,
    int? portalMscId,
    String? carNumber,
    String? className,
    double? weightLbs,
    bool clearWeight = false,
    InductionType? inductionType,
    RaceDistance? defaultDistance,
    double? customDaFactor,
    bool clearCustomDaFactor = false,
    String? notes,
    int? updatedAtMs,
    int? deletedAtMs,
    bool? dirty,
  }) => LogbookCar(
    clientUuid: clientUuid,
    portalMscId: portalMscId ?? this.portalMscId,
    name: name ?? this.name,
    carNumber: carNumber ?? this.carNumber,
    className: className ?? this.className,
    weightLbs: clearWeight ? null : (weightLbs ?? this.weightLbs),
    inductionType: inductionType ?? this.inductionType,
    defaultDistance: defaultDistance ?? this.defaultDistance,
    customDaFactor: clearCustomDaFactor
        ? null
        : (customDaFactor ?? this.customDaFactor),
    notes: notes ?? this.notes,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    deletedAtMs: deletedAtMs ?? this.deletedAtMs,
    dirty: dirty ?? this.dirty,
  );

  factory LogbookCar.fromJson(Map<String, dynamic> json) => LogbookCar(
    clientUuid: '${json['client_uuid'] ?? generateLogbookUuid()}',
    portalMscId: _i(json['portal_msc_id']),
    name: '${json['name'] ?? 'Race Car'}'.trim(),
    carNumber: '${json['car_number'] ?? ''}'.trim(),
    className: '${json['class_name'] ?? ''}'.trim(),
    weightLbs: _d(json['weight_lbs']),
    inductionType: InductionType.fromApi('${json['induction_type'] ?? 'na'}'),
    defaultDistance: RaceDistance.fromApi(
      '${json['default_distance'] ?? 'quarter'}',
    ),
    customDaFactor: _d(json['custom_da_factor']),
    notes: '${json['notes'] ?? ''}',
    updatedAtMs: _i(json['updated_at_ms']) ?? DateTime.now().millisecondsSinceEpoch,
    deletedAtMs: _i(json['deleted_at_ms']),
    dirty: _b(json['dirty'], false),
  );

  Map<String, dynamic> toJson({bool includeLocalFlags = false}) => {
    'client_uuid': clientUuid,
    'portal_msc_id': portalMscId,
    'name': name,
    'car_number': carNumber,
    'class_name': className,
    'weight_lbs': weightLbs,
    'induction_type': inductionType.apiValue,
    'default_distance': defaultDistance.apiValue,
    'custom_da_factor': customDaFactor,
    'notes': notes,
    'updated_at_ms': updatedAtMs,
    'deleted_at_ms': deletedAtMs,
    if (includeLocalFlags) 'dirty': dirty,
  };
}

class LogbookRun {
  const LogbookRun({
    required this.clientUuid,
    required this.carClientUuid,
    required this.runAtIso,
    this.trackName = '',
    this.distance = RaceDistance.quarter,
    this.lane = '',
    this.dialIn,
    this.rt,
    this.et60,
    this.et330,
    this.et660,
    this.mph660,
    this.et1000,
    this.et1320,
    this.mph1320,
    this.weightLbs,
    this.tempF,
    this.humidityPct,
    this.baroInHg,
    this.baroIsStation = true,
    this.elevationFt,
    this.densityAltitudeFt,
    this.correctionFactor,
    this.notes = '',
    required this.updatedAtMs,
    this.deletedAtMs,
    this.dirty = false,
  });

  final String clientUuid;
  final String carClientUuid;
  final String runAtIso;
  final String trackName;
  final RaceDistance distance;
  final String lane;
  final double? dialIn;
  final double? rt;
  final double? et60;
  final double? et330;
  final double? et660;
  final double? mph660;
  final double? et1000;
  final double? et1320;
  final double? mph1320;
  final double? weightLbs;
  final double? tempF;
  final double? humidityPct;
  final double? baroInHg;
  final bool baroIsStation;
  final int? elevationFt;
  final int? densityAltitudeFt;
  final double? correctionFactor;
  final String notes;
  final int updatedAtMs;
  final int? deletedAtMs;
  final bool dirty;

  bool get isDeleted => deletedAtMs != null && deletedAtMs! > 0;

  double? get primaryEt =>
      distance == RaceDistance.quarter ? (et1320 ?? et660) : (et660 ?? et1320);

  double? get primaryMph => distance == RaceDistance.quarter
      ? (mph1320 ?? mph660)
      : (mph660 ?? mph1320);

  bool get hasWeather =>
      tempF != null && humidityPct != null && baroInHg != null;

  WeatherReading? get weatherReading => hasWeather
      ? WeatherReading(
          tempF: tempF!,
          humidityPct: humidityPct!,
          baroInHg: baroInHg!,
          baroIsStation: baroIsStation,
          elevationFt: (elevationFt ?? 0).toDouble(),
        )
      : null;

  LogbookRun copyWith({
    String? runAtIso,
    String? trackName,
    RaceDistance? distance,
    String? lane,
    double? dialIn,
    double? rt,
    double? et60,
    double? et330,
    double? et660,
    double? mph660,
    double? et1000,
    double? et1320,
    double? mph1320,
    double? weightLbs,
    double? tempF,
    double? humidityPct,
    double? baroInHg,
    bool? baroIsStation,
    int? elevationFt,
    int? densityAltitudeFt,
    double? correctionFactor,
    String? notes,
    int? updatedAtMs,
    int? deletedAtMs,
    bool? dirty,
  }) => LogbookRun(
    clientUuid: clientUuid,
    carClientUuid: carClientUuid,
    runAtIso: runAtIso ?? this.runAtIso,
    trackName: trackName ?? this.trackName,
    distance: distance ?? this.distance,
    lane: lane ?? this.lane,
    dialIn: dialIn ?? this.dialIn,
    rt: rt ?? this.rt,
    et60: et60 ?? this.et60,
    et330: et330 ?? this.et330,
    et660: et660 ?? this.et660,
    mph660: mph660 ?? this.mph660,
    et1000: et1000 ?? this.et1000,
    et1320: et1320 ?? this.et1320,
    mph1320: mph1320 ?? this.mph1320,
    weightLbs: weightLbs ?? this.weightLbs,
    tempF: tempF ?? this.tempF,
    humidityPct: humidityPct ?? this.humidityPct,
    baroInHg: baroInHg ?? this.baroInHg,
    baroIsStation: baroIsStation ?? this.baroIsStation,
    elevationFt: elevationFt ?? this.elevationFt,
    densityAltitudeFt: densityAltitudeFt ?? this.densityAltitudeFt,
    correctionFactor: correctionFactor ?? this.correctionFactor,
    notes: notes ?? this.notes,
    updatedAtMs: updatedAtMs ?? this.updatedAtMs,
    deletedAtMs: deletedAtMs ?? this.deletedAtMs,
    dirty: dirty ?? this.dirty,
  );

  factory LogbookRun.fromJson(Map<String, dynamic> json) => LogbookRun(
    clientUuid: '${json['client_uuid'] ?? generateLogbookUuid()}',
    carClientUuid: '${json['car_client_uuid'] ?? ''}',
    runAtIso: '${json['run_at_iso'] ?? DateTime.now().toIso8601String()}',
    trackName: '${json['track_name'] ?? ''}'.trim(),
    distance: RaceDistance.fromApi('${json['distance'] ?? 'quarter'}'),
    lane: '${json['lane'] ?? ''}'.trim(),
    dialIn: _d(json['dial_in']),
    rt: _d(json['rt']),
    et60: _d(json['et_60']),
    et330: _d(json['et_330']),
    et660: _d(json['et_660']),
    mph660: _d(json['mph_660']),
    et1000: _d(json['et_1000']),
    et1320: _d(json['et_1320']),
    mph1320: _d(json['mph_1320']),
    weightLbs: _d(json['weight_lbs']),
    tempF: _d(json['temp_f']),
    humidityPct: _d(json['humidity_pct']),
    baroInHg: _d(json['baro_inhg']),
    baroIsStation: _b(json['baro_is_station'], true),
    elevationFt: _i(json['elevation_ft']),
    densityAltitudeFt: _i(json['density_altitude_ft']),
    correctionFactor: _d(json['correction_factor']),
    notes: '${json['notes'] ?? ''}',
    updatedAtMs: _i(json['updated_at_ms']) ?? DateTime.now().millisecondsSinceEpoch,
    deletedAtMs: _i(json['deleted_at_ms']),
    dirty: _b(json['dirty'], false),
  );

  Map<String, dynamic> toJson({bool includeLocalFlags = false}) => {
    'client_uuid': clientUuid,
    'car_client_uuid': carClientUuid,
    'run_at_iso': runAtIso,
    'track_name': trackName,
    'distance': distance.apiValue,
    'lane': lane,
    'dial_in': dialIn,
    'rt': rt,
    'et_60': et60,
    'et_330': et330,
    'et_660': et660,
    'mph_660': mph660,
    'et_1000': et1000,
    'et_1320': et1320,
    'mph_1320': mph1320,
    'weight_lbs': weightLbs,
    'temp_f': tempF,
    'humidity_pct': humidityPct,
    'baro_inhg': baroInHg,
    'baro_is_station': baroIsStation,
    'elevation_ft': elevationFt,
    'density_altitude_ft': densityAltitudeFt,
    'correction_factor': correctionFactor,
    'notes': notes,
    'updated_at_ms': updatedAtMs,
    'deleted_at_ms': deletedAtMs,
    if (includeLocalFlags) 'dirty': dirty,
  };
}
