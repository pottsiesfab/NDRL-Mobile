import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ndrl/features/pit_tools/drag_math.dart';
import 'package:ndrl/features/pit_tools/logbook_models.dart';
import 'package:ndrl/features/pit_tools/logbook_repository.dart';
import 'package:ndrl/screens/pit_tools/calculators_screen.dart';
import 'package:ndrl/screens/pit_tools/logbook_screen.dart';
import 'package:ndrl/services/auth_service.dart';
import 'package:ndrl/services/device_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeAuthService extends AuthService {
  _FakeAuthService() : super(deviceService: DeviceService());
  @override
  bool get signedIn => false;
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('HP Calculator displays live wheel and crank HP', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: const NdrlPitCalculatorsScreen(
          initialCalculator: PitCalculatorType.hp,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('HP FROM ET & MPH'), findsOneWidget);
    expect(find.text('WHEEL HP (FROM ET)'), findsOneWidget);
    expect(find.text('546 HP'), findsOneWidget);

    // Switch to Weather & DA calculator
    await tester.tap(find.text('Weather & DA'));
    await tester.pumpAndSettle();
    expect(find.text('WEATHER-ADJUSTED HP & ATMOSPHERE'), findsOneWidget);
    expect(find.text('ADJUSTED HP'), findsOneWidget);
  });

  testWidgets('Car Logbook predicts run from logged timeslip + weather', (
    tester,
  ) async {
    final repo = LogbookRepository(authService: _FakeAuthService());
    await repo.load(autoSync: false);
    final car = await repo.saveCar(
      const LogbookCar(
        clientUuid: '44444444-4444-4444-8444-444444444444',
        name: '67 Camaro',
        carNumber: '67',
        weightLbs: 3100,
        inductionType: InductionType.na,
        defaultDistance: RaceDistance.quarter,
        updatedAtMs: 1000,
      ),
      triggerSync: false,
    );
    await repo.saveRun(
      LogbookRun(
        clientUuid: '55555555-5555-4555-8555-555555555555',
        carClientUuid: car.clientUuid,
        runAtIso: '2026-12-18T12:00:00Z',
        trackName: 'Beech Bend',
        distance: RaceDistance.quarter,
        et1320: 10.200,
        mph1320: 132.0,
        weightLbs: 3100,
        tempF: 68,
        humidityPct: 40,
        baroInHg: 29.85,
        baroIsStation: true,
        elevationFt: 550,
        updatedAtMs: 2000,
      ),
      triggerSync: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: NdrlLogbookScreen(
          authService: _FakeAuthService(),
          repository: repo,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('67 Camaro'), findsOneWidget);
    await tester.tap(find.text('67 Camaro'));
    await tester.pumpAndSettle();

    expect(find.text('10.200'), findsOneWidget);
    expect(find.text('Predict From Run'), findsOneWidget);

    await tester.tap(find.text('Predict From Run'));
    await tester.pumpAndSettle();

    expect(find.text('PREDICTED 1/4 MILE RUN'), findsOneWidget);
    expect(find.textContaining('DA Shift:'), findsOneWidget);
  });

  testWidgets('all 5 calculators render with zero overflow on narrow 360dp phone', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: const NdrlPitCalculatorsScreen(
          initialCalculator: PitCalculatorType.weather,
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Switch across all calculator chips at 360dp width and verify zero overflow errors
    for (final label in const [
      'HP Calculator',
      'Weather & DA',
      '1/8 / 1/4',
      'Weight → ET',
      'Gear / RPM',
    ]) {
      final chip = find.text(label);
      if (chip.evaluate().isNotEmpty) {
        await tester.ensureVisible(chip.first);
        await tester.tap(chip.first);
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }
  });
}
