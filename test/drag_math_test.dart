import 'package:flutter_test/flutter_test.dart';
import 'package:ndrl/features/pit_tools/drag_math.dart';

void main() {
  group('Drag Racing Physics & Calculators', () {
    test('standard sea-level atmosphere yields ~0 ft DA and ~100% RAD', () {
      final atmo = computeAtmosphere(WeatherReading.standardDay);
      expect(atmo.densityAltitudeFt, closeTo(0.0, 15.0));
      expect(atmo.relativeAirDensityPct, closeTo(100.0, 0.2));
      expect(atmo.waterGrains, closeTo(0.0, 0.1));
    });

    test('hot humid weather increases DA, water grains, and SAE CF', () {
      final atmo = computeAtmosphere(
        const WeatherReading(
          tempF: 90,
          humidityPct: 70,
          baroInHg: 29.15,
          baroIsStation: true,
        ),
      );
      expect(atmo.densityAltitudeFt, closeTo(3283, 30));
      expect(atmo.waterGrains, greaterThan(130));
      expect(atmo.saeCorrectionFactor, greaterThan(1.05));
    });

    test('altimeter pressure converts down to lower station pressure at elevation', () {
      final seaLevel = computeAtmosphere(
        const WeatherReading(
          tempF: 70,
          humidityPct: 40,
          baroInHg: 29.92,
          baroIsStation: false,
          elevationFt: 0,
        ),
      );
      final highTrack = computeAtmosphere(
        const WeatherReading(
          tempF: 70,
          humidityPct: 40,
          baroInHg: 29.92,
          baroIsStation: false,
          elevationFt: 2000,
        ),
      );
      expect(highTrack.stationPressureInHg, lessThan(seaLevel.stationPressureInHg));
      expect(highTrack.densityAltitudeFt, greaterThan(seaLevel.densityAltitudeFt + 1500));
    });

    test('HP from ET and MPH computes expected 1/4 and 1/8 mile horsepower', () {
      // Classic Wallace benchmark: 3200 lb car running 10.50 @ 128 mph in 1/4 mile
      final q = computeHpFromRun(
        weightLbs: 3200,
        distance: RaceDistance.quarter,
        et: 10.50,
        mph: 128.0,
        drivetrainLossPct: 15,
      );
      expect(q.whpFromEt, closeTo(547, 5));
      expect(q.whpFromMph, closeTo(524, 5));
      expect(q.crankHpFromEt!, greaterThan(q.whpFromEt!));
      expect(q.diagnosticNote, isNotNull);

      final eighth = computeHpFromRun(
        weightLbs: 3200,
        distance: RaceDistance.eighth,
        et: 6.74,
        mph: 102.0,
      );
      expect(eighth.whpFromEt, closeTo(547, 8));
      expect(eighth.whpFromMph, closeTo(523, 8));
    });

    test('turbo/supercharged engines react less strongly to DA than NA', () {
      const cool = WeatherReading(tempF: 60, humidityPct: 30, baroInHg: 29.95);
      const hot = WeatherReading(tempF: 95, humidityPct: 75, baroInHg: 29.30);

      final naAdj = computeWeatherHpAdjustment(
        baseHp: 700,
        baseWeather: cool,
        currentWeather: hot,
        induction: InductionType.na,
      );
      final turboAdj = computeWeatherHpAdjustment(
        baseHp: 700,
        baseWeather: cool,
        currentWeather: hot,
        induction: InductionType.turbo,
      );

      expect(naAdj.hpDelta, lessThan(0));
      expect(turboAdj.hpDelta, lessThan(0));
      // Turbo loses ~half as much HP as NA in the same hot air
      expect(turboAdj.hpDelta.abs(), closeTo(naAdj.hpDelta.abs() * 0.5, 1.0));
    });

    test('run predictor slows ET in worse air and respects custom DA factor', () {
      const baseWx = WeatherReading(tempF: 65, humidityPct: 40, baroInHg: 29.90);
      const hotWx = WeatherReading(tempF: 92, humidityPct: 65, baroInHg: 29.40);

      final physics = predictRunFromBaseline(
        baseEt: 10.000,
        baseMph: 135.0,
        distance: RaceDistance.quarter,
        baseWeather: baseWx,
        currentWeather: hotWx,
        baseWeightLbs: 3000,
        induction: InductionType.na,
      );
      expect(physics.usedCustomDaFactor, isFalse);
      expect(physics.predictedEt, greaterThan(10.000));
      expect(physics.predictedMph!, lessThan(135.0));
      expect(physics.daDeltaFt, greaterThan(1500));

      final custom = predictRunFromBaseline(
        baseEt: 10.000,
        baseMph: 135.0,
        distance: RaceDistance.quarter,
        baseWeather: baseWx,
        currentWeather: hotWx,
        customDaFactorSecPer1k: 0.100,
      );
      expect(custom.usedCustomDaFactor, isTrue);
      expect(
        custom.etDelta,
        closeTo((custom.daDeltaFt / 1000.0) * 0.100, 0.001),
      );
    });

    test('1/8 <-> 1/4 converter, weight change, and gear/RPM math', () {
      final conv = convertQuarterEighth(
        fromEighth: true,
        et: 6.50,
        mph: 105.0,
      );
      expect(conv.quarterEt, closeTo(10.127, 0.01));
      expect(conv.quarterMph, closeTo(131.775, 0.05));

      final wt = computeWeightChange(
        currentWeightLbs: 3200,
        newWeightLbs: 3100,
        currentEt: 10.50,
        currentMph: 128.0,
      );
      expect(wt.etDelta, lessThan(0));
      expect(wt.predictedMph!, greaterThan(128.0));

      final gr = computeGearRpm(
        mph: 130,
        gearRatio: 4.10,
        tireDiameterIn: 29.5,
        transRatio: 1.0,
        converterSlipPct: 6.0,
      );
      expect(gr, isNotNull);
      expect(gr!.rpm, closeTo(6460, 20));
    });
  });
}
