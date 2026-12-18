import 'package:flutter_test/flutter_test.dart';
import 'package:ndrl/features/pit_tools/drag_math.dart';
import 'package:ndrl/features/pit_tools/logbook_models.dart';
import 'package:ndrl/features/pit_tools/logbook_repository.dart';
import 'package:ndrl/services/auth_service.dart';
import 'package:ndrl/services/device_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService extends AuthService {
  _FakeAuthService({required this.isSignedIn, this.accountId = 42})
    : super(deviceService: DeviceService());

  final bool isSignedIn;
  final int accountId;

  @override
  bool get signedIn => isSignedIn;

  @override
  Map<String, dynamic>? get account =>
      isSignedIn ? {'account_id': accountId, 'display_name': 'Racer'} : null;
}

class _FakeSyncTransport implements LogbookSyncTransport {
  LogbookSyncResponse Function(
    int lastSyncMs,
    List<LogbookCar> dirtyCars,
    List<LogbookRun> dirtyRuns,
  )?
  onSync;

  int callCount = 0;

  @override
  Future<LogbookSyncResponse> sync({
    required AuthService authService,
    required int lastSyncMs,
    required List<LogbookCar> dirtyCars,
    required List<LogbookRun> dirtyRuns,
  }) async {
    callCount++;
    if (onSync != null) {
      return onSync!(lastSyncMs, dirtyCars, dirtyRuns);
    }
    return LogbookSyncResponse(
      syncedAtMs: DateTime.now().millisecondsSinceEpoch,
      cars: dirtyCars,
      runs: dirtyRuns,
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('offline CRUD persists locally and computes DA on run save', () async {
    final auth = _FakeAuthService(isSignedIn: false);
    final repo = LogbookRepository(authService: auth);
    await repo.load(autoSync: false);

    final car = await repo.saveCar(
      LogbookCar(
        clientUuid: generateLogbookUuid(),
        name: '1965 Chevy II',
        carNumber: '1965',
        weightLbs: 3150,
        updatedAtMs: 1000,
      ),
      triggerSync: false,
    );
    expect(repo.cars.length, 1);
    expect(repo.pendingSyncCount, 1);

    final run = await repo.saveRun(
      LogbookRun(
        clientUuid: generateLogbookUuid(),
        carClientUuid: car.clientUuid,
        runAtIso: '2026-12-18T14:00:00Z',
        trackName: 'Lucas Oil',
        distance: RaceDistance.quarter,
        et1320: 9.850,
        mph1320: 136.5,
        tempF: 84,
        humidityPct: 55,
        baroInHg: 29.40,
        baroIsStation: true,
        updatedAtMs: 2000,
      ),
      triggerSync: false,
    );

    expect(run.densityAltitudeFt, isNotNull);
    expect(run.densityAltitudeFt!, greaterThan(2000));
    expect(repo.runsForCar(car.clientUuid).length, 1);

    // Reload from SharedPreferences to verify persistence
    final repo2 = LogbookRepository(authService: auth);
    await repo2.load(autoSync: false);
    expect(repo2.cars.single.name, '1965 Chevy II');
    expect(repo2.runsForCar(car.clientUuid).single.et1320, 9.850);
  });

  test('Last-Write-Wins sync clears dirty flags and merges newer server edits', () async {
    final auth = _FakeAuthService(isSignedIn: true);
    final transport = _FakeSyncTransport();
    final repo = LogbookRepository(
      authService: auth,
      syncTransport: transport,
    );
    await repo.load(autoSync: false);

    final localCar = await repo.saveCar(
      LogbookCar(
        clientUuid: '11111111-1111-4111-8111-111111111111',
        name: 'Old Name',
        updatedAtMs: 1000,
      ),
      triggerSync: false,
    );

    final remoteCar = localCar.copyWith(
      name: 'Newer Server Name',
      updatedAtMs: localCar.updatedAtMs + 5000,
      dirty: false,
    );
    final secondDeviceCar = const LogbookCar(
      clientUuid: '22222222-2222-4222-8222-222222222222',
      name: 'Second Device Car',
      updatedAtMs: 9999999999999,
    );

    transport.onSync = (lastSyncMs, dirtyCars, dirtyRuns) {
      expect(dirtyCars.length, 1);
      return LogbookSyncResponse(
        syncedAtMs: localCar.updatedAtMs + 6000,
        cars: [remoteCar, secondDeviceCar],
        runs: const [],
      );
    };

    final ok = await repo.syncNow();
    expect(ok, isTrue);
    expect(repo.pendingSyncCount, 0);
    expect(repo.cars.length, 2);
    expect(
      repo.cars.firstWhere((c) => c.clientUuid == localCar.clientUuid).name,
      'Newer Server Name',
    );
    expect(
      repo.cars.any((c) => c.name == 'Second Device Car'),
      isTrue,
    );
  });

  test('guest entries merge into signed-in account on load', () async {
    // 1. Save a car while logged out (guest)
    final guestRepo = LogbookRepository(
      authService: _FakeAuthService(isSignedIn: false),
    );
    await guestRepo.load(autoSync: false);
    await guestRepo.saveCar(
      const LogbookCar(
        clientUuid: '33333333-3333-4333-8333-333333333333',
        name: 'Guest Bracket Car',
        updatedAtMs: 5000,
      ),
      triggerSync: false,
    );

    // 2. Load while signed in -> guest car should be merged and marked dirty
    final signedInRepo = LogbookRepository(
      authService: _FakeAuthService(isSignedIn: true, accountId: 77),
      syncTransport: _FakeSyncTransport(),
    );
    await signedInRepo.load(autoSync: false);

    expect(signedInRepo.cars.length, 1);
    expect(signedInRepo.cars.single.name, 'Guest Bracket Car');
    expect(signedInRepo.pendingSyncCount, 1);
  });
}
