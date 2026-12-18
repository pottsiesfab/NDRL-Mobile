// Offline-first Car Logbook repository backed by SharedPreferences with
// automatic Last-Write-Wins cloud sync to /mobile/api/mobile_logbook_api.php.

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/app_config.dart';
import '../../services/auth_service.dart';
import '../../services/tech_cards_service.dart';
import 'drag_math.dart';
import 'logbook_models.dart';

class LogbookSyncResponse {
  const LogbookSyncResponse({
    required this.syncedAtMs,
    required this.cars,
    required this.runs,
  });

  final int syncedAtMs;
  final List<LogbookCar> cars;
  final List<LogbookRun> runs;
}

abstract class LogbookSyncTransport {
  Future<LogbookSyncResponse> sync({
    required AuthService authService,
    required int lastSyncMs,
    required List<LogbookCar> dirtyCars,
    required List<LogbookRun> dirtyRuns,
  });
}

class HttpLogbookSyncTransport implements LogbookSyncTransport {
  const HttpLogbookSyncTransport();

  static const String endpoint =
      '${AppConfig.baseUrl}/mobile/api/mobile_logbook_api.php';

  @override
  Future<LogbookSyncResponse> sync({
    required AuthService authService,
    required int lastSyncMs,
    required List<LogbookCar> dirtyCars,
    required List<LogbookRun> dirtyRuns,
  }) async {
    final uri = Uri.parse(
      endpoint,
    ).replace(queryParameters: const {'action': 'sync'});
    final response = await authService.authorizedPost(uri, {
      'last_sync_ms': lastSyncMs,
      'cars': dirtyCars.map((c) => c.toJson()).toList(),
      'runs': dirtyRuns.map((r) => r.toJson()).toList(),
    });

    final carsRaw = response['cars'];
    final runsRaw = response['runs'];
    final cars = carsRaw is List
        ? carsRaw
              .whereType<Map>()
              .map((m) => LogbookCar.fromJson(Map<String, dynamic>.from(m)))
              .toList()
        : <LogbookCar>[];
    final runs = runsRaw is List
        ? runsRaw
              .whereType<Map>()
              .map((m) => LogbookRun.fromJson(Map<String, dynamic>.from(m)))
              .toList()
        : <LogbookRun>[];
    final syncedAtMs = response['synced_at_ms'] is num
        ? (response['synced_at_ms'] as num).toInt()
        : DateTime.now().millisecondsSinceEpoch;

    return LogbookSyncResponse(
      syncedAtMs: syncedAtMs,
      cars: cars,
      runs: runs,
    );
  }
}

class LogbookRepository extends ChangeNotifier {
  LogbookRepository({
    required this.authService,
    LogbookSyncTransport? syncTransport,
    this.techCardsService,
  }) : _syncTransport = syncTransport ?? const HttpLogbookSyncTransport();

  final AuthService authService;
  final LogbookSyncTransport _syncTransport;
  final TechCardsService? techCardsService;

  static const String _keyPrefix = 'ndrl_pit_logbook_v1_';

  final Map<String, LogbookCar> _cars = {};
  final Map<String, LogbookRun> _runs = {};

  bool _loaded = false;
  bool _syncing = false;
  int _lastSyncMs = 0;
  DateTime? _lastSyncedAt;
  String? _lastSyncError;
  String _loadedScope = '';

  bool get loaded => _loaded;
  bool get syncing => _syncing;
  DateTime? get lastSyncedAt => _lastSyncedAt;
  String? get lastSyncError => _lastSyncError;

  List<LogbookCar> get cars {
    final active = _cars.values.where((c) => !c.isDeleted).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return active;
  }

  List<LogbookRun> runsForCar(String carUuid) {
    final active =
        _runs.values
            .where((r) => !r.isDeleted && r.carClientUuid == carUuid)
            .toList()
          ..sort((a, b) => b.runAtIso.compareTo(a.runAtIso));
    return active;
  }

  int get totalActiveRuns => _runs.values.where((r) => !r.isDeleted).length;

  int get pendingSyncCount =>
      _cars.values.where((c) => c.dirty).length +
      _runs.values.where((r) => r.dirty).length;

  String _currentScope() {
    if (!authService.signedIn) return 'guest';
    final acctId = authService.account?['account_id'] ?? authService.account?['id'];
    final idStr = '${acctId ?? ''}'.trim();
    return idStr.isNotEmpty ? 'acct_$idStr' : 'signed_in';
  }

  Future<void> load({bool autoSync = true}) async {
    final scope = _currentScope();
    final prefs = await SharedPreferences.getInstance();

    _cars.clear();
    _runs.clear();
    _lastSyncMs = 0;
    _lastSyncError = null;

    _readFromPrefs(prefs, '$_keyPrefix$scope');
    _loadedScope = scope;

    // If user signed in and previously saved local guest records, merge them in cleanly.
    if (scope != 'guest') {
      final guestRaw = prefs.getString('${_keyPrefix}guest');
      if (guestRaw != null && guestRaw.isNotEmpty) {
        final mergedGuest = _mergeGuestIntoCurrent(guestRaw);
        if (mergedGuest) {
          await _persist(prefs);
          await prefs.remove('${_keyPrefix}guest');
        }
      }
    }

    _loaded = true;
    notifyListeners();

    if (autoSync && authService.signedIn) {
      unawaited(syncNow());
    }
  }

  void _readFromPrefs(SharedPreferences prefs, String key) {
    final raw = prefs.getString(key);
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return;
      _lastSyncMs = decoded['last_sync_ms'] is num
          ? (decoded['last_sync_ms'] as num).toInt()
          : 0;
      if (_lastSyncMs > 0) {
        _lastSyncedAt = DateTime.fromMillisecondsSinceEpoch(_lastSyncMs);
      }
      if (decoded['cars'] is List) {
        for (final item in (decoded['cars'] as List).whereType<Map>()) {
          final car = LogbookCar.fromJson(Map<String, dynamic>.from(item));
          _cars[car.clientUuid] = car;
        }
      }
      if (decoded['runs'] is List) {
        for (final item in (decoded['runs'] as List).whereType<Map>()) {
          final run = LogbookRun.fromJson(Map<String, dynamic>.from(item));
          _runs[run.clientUuid] = run;
        }
      }
    } catch (_) {
      // Corrupt local cache — start fresh rather than crashing.
    }
  }

  bool _mergeGuestIntoCurrent(String guestRaw) {
    try {
      final decoded = jsonDecode(guestRaw);
      if (decoded is! Map) return false;
      bool changed = false;
      if (decoded['cars'] is List) {
        for (final item in (decoded['cars'] as List).whereType<Map>()) {
          final car = LogbookCar.fromJson(
            Map<String, dynamic>.from(item),
          ).copyWith(dirty: true);
          if (!car.isDeleted && !_cars.containsKey(car.clientUuid)) {
            _cars[car.clientUuid] = car;
            changed = true;
          }
        }
      }
      if (decoded['runs'] is List) {
        for (final item in (decoded['runs'] as List).whereType<Map>()) {
          final run = LogbookRun.fromJson(
            Map<String, dynamic>.from(item),
          ).copyWith(dirty: true);
          if (!run.isDeleted && !_runs.containsKey(run.clientUuid)) {
            _runs[run.clientUuid] = run;
            changed = true;
          }
        }
      }
      return changed;
    } catch (_) {
      return false;
    }
  }

  Future<void> _persist([SharedPreferences? existingPrefs]) async {
    final prefs = existingPrefs ?? await SharedPreferences.getInstance();
    final scope = _loadedScope.isEmpty ? _currentScope() : _loadedScope;
    final payload = jsonEncode({
      'last_sync_ms': _lastSyncMs,
      'cars': _cars.values
          .map((c) => c.toJson(includeLocalFlags: true))
          .toList(),
      'runs': _runs.values
          .map((r) => r.toJson(includeLocalFlags: true))
          .toList(),
    });
    await prefs.setString('$_keyPrefix$scope', payload);
  }

  Future<LogbookCar> saveCar(LogbookCar car, {bool triggerSync = true}) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final stamped = car.copyWith(updatedAtMs: nowMs, dirty: true);
    _cars[stamped.clientUuid] = stamped;
    await _persist();
    notifyListeners();
    if (triggerSync && authService.signedIn) {
      unawaited(syncNow());
    }
    return stamped;
  }

  Future<void> deleteCar(String carUuid, {bool triggerSync = true}) async {
    final existing = _cars[carUuid];
    if (existing == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _cars[carUuid] = existing.copyWith(
      updatedAtMs: nowMs,
      deletedAtMs: nowMs,
      dirty: true,
    );
    // Soft-delete associated runs as well
    for (final run in _runs.values.where((r) => r.carClientUuid == carUuid).toList()) {
      _runs[run.clientUuid] = run.copyWith(
        updatedAtMs: nowMs,
        deletedAtMs: nowMs,
        dirty: true,
      );
    }
    await _persist();
    notifyListeners();
    if (triggerSync && authService.signedIn) {
      unawaited(syncNow());
    }
  }

  Future<LogbookRun> saveRun(LogbookRun run, {bool triggerSync = true}) async {
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    int? computedDa = run.densityAltitudeFt;
    double? computedCf = run.correctionFactor;
    if (run.hasWeather) {
      final atmo = computeAtmosphere(run.weatherReading!);
      computedDa = atmo.densityAltitudeFt.round();
      computedCf = double.parse(atmo.saeCorrectionFactor.toStringAsFixed(4));
    }
    final stamped = run.copyWith(
      densityAltitudeFt: computedDa,
      correctionFactor: computedCf,
      updatedAtMs: nowMs,
      dirty: true,
    );
    _runs[stamped.clientUuid] = stamped;
    await _persist();
    notifyListeners();
    if (triggerSync && authService.signedIn) {
      unawaited(syncNow());
    }
    return stamped;
  }

  Future<void> deleteRun(String runUuid, {bool triggerSync = true}) async {
    final existing = _runs[runUuid];
    if (existing == null) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    _runs[runUuid] = existing.copyWith(
      updatedAtMs: nowMs,
      deletedAtMs: nowMs,
      dirty: true,
    );
    await _persist();
    notifyListeners();
    if (triggerSync && authService.signedIn) {
      unawaited(syncNow());
    }
  }

  /// Bidirectional Last-Write-Wins sync with NDRL-Site. Fails gracefully offline.
  Future<bool> syncNow() async {
    if (!authService.signedIn || _syncing) return false;
    _syncing = true;
    _lastSyncError = null;
    notifyListeners();

    try {
      final dirtyCars = _cars.values.where((c) => c.dirty).toList();
      final dirtyRuns = _runs.values.where((r) => r.dirty).toList();
      final pushedCarTimestamps = {
        for (final c in dirtyCars) c.clientUuid: c.updatedAtMs,
      };
      final pushedRunTimestamps = {
        for (final r in dirtyRuns) r.clientUuid: r.updatedAtMs,
      };

      final res = await _syncTransport.sync(
        authService: authService,
        lastSyncMs: _lastSyncMs,
        dirtyCars: dirtyCars,
        dirtyRuns: dirtyRuns,
      );

      // Clear dirty on pushed items if not edited again while sync was in-flight
      for (final entry in pushedCarTimestamps.entries) {
        final cur = _cars[entry.key];
        if (cur != null && cur.updatedAtMs == entry.value) {
          _cars[entry.key] = cur.copyWith(dirty: false);
        }
      }
      for (final entry in pushedRunTimestamps.entries) {
        final cur = _runs[entry.key];
        if (cur != null && cur.updatedAtMs == entry.value) {
          _runs[entry.key] = cur.copyWith(dirty: false);
        }
      }

      // Merge server deltas (Last-Write-Wins by updatedAtMs)
      for (final srvCar in res.cars) {
        final local = _cars[srvCar.clientUuid];
        if (local == null || srvCar.updatedAtMs >= local.updatedAtMs) {
          _cars[srvCar.clientUuid] = srvCar.copyWith(dirty: false);
        }
      }
      for (final srvRun in res.runs) {
        final local = _runs[srvRun.clientUuid];
        if (local == null || srvRun.updatedAtMs >= local.updatedAtMs) {
          _runs[srvRun.clientUuid] = srvRun.copyWith(dirty: false);
        }
      }

      _lastSyncMs = res.syncedAtMs;
      _lastSyncedAt = DateTime.fromMillisecondsSinceEpoch(res.syncedAtMs);
      await _persist();
      return true;
    } catch (e) {
      _lastSyncError = e.toString();
      return false;
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  /// Import signed-in user's registered NDRL vehicles into the Logbook.
  Future<int> importNdrlVehicles() async {
    if (!authService.signedIn) return 0;
    final techService = techCardsService ?? TechCardsService(authService);
    final vehicles = await techService.vehicles();
    final existingMscIds = _cars.values
        .where((c) => !c.isDeleted && c.portalMscId != null)
        .map((c) => c.portalMscId!)
        .toSet();

    int added = 0;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    for (final v in vehicles) {
      if (v.vehicleId <= 0 || existingMscIds.contains(v.vehicleId)) continue;
      final label = v.carNumber.isNotEmpty
          ? '${v.className} #${v.carNumber}'
          : v.className;
      final car = LogbookCar(
        clientUuid: generateLogbookUuid(),
        portalMscId: v.vehicleId,
        name: label,
        carNumber: v.carNumber,
        className: v.className,
        updatedAtMs: nowMs + added,
        dirty: true,
      );
      _cars[car.clientUuid] = car;
      added++;
    }
    if (added > 0) {
      await _persist();
      notifyListeners();
      unawaited(syncNow());
    }
    return added;
  }

  String exportBackupJson() {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert({
      'exported_at': DateTime.now().toIso8601String(),
      'cars': cars.map((c) => c.toJson()).toList(),
      'runs': _runs.values
          .where((r) => !r.isDeleted)
          .map((r) => r.toJson())
          .toList(),
    });
  }
}
