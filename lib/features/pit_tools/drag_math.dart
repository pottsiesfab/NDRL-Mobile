// Pure-Dart drag racing physics, weather/DA, and calculator engine.

import 'dart:math' as math;

enum RaceDistance {
  quarter('quarter', '1/4 Mile', 1320),
  eighth('eighth', '1/8 Mile', 660);

  const RaceDistance(this.apiValue, this.label, this.feet);
  final String apiValue;
  final String label;
  final int feet;

  static RaceDistance fromApi(String? value) =>
      value?.toLowerCase().trim() == 'eighth' ? eighth : quarter;
}

enum InductionType {
  na('na', 'Naturally Aspirated', 1.00),
  nitrous('nitrous', 'Nitrous', 0.75),
  supercharged('supercharged', 'Supercharged', 0.65),
  turbo('turbo', 'Turbocharged', 0.50);

  const InductionType(this.apiValue, this.label, this.daSensitivity);
  final String apiValue;
  final String label;

  /// Fractional sensitivity of engine output to air-density shifts.
  final double daSensitivity;

  static InductionType fromApi(String? value) {
    final normalized = value?.toLowerCase().trim();
    for (final v in values) {
      if (v.apiValue == normalized) return v;
    }
    return na;
  }
}

class WeatherReading {
  const WeatherReading({
    required this.tempF,
    required this.humidityPct,
    required this.baroInHg,
    this.baroIsStation = true,
    this.elevationFt = 0,
  });

  final double tempF;
  final double humidityPct;
  final double baroInHg;

  /// True = Station/Absolute barometric pressure (Kestrel / track station).
  /// False = Altimeter / Sea-Level corrected pressure (airport / weather app).
  final bool baroIsStation;
  final double elevationFt;

  /// Standard sea-level reference day (59 F, 0% RH, 29.921 inHg, 0 ft).
  static const WeatherReading standardDay = WeatherReading(
    tempF: 59.0,
    humidityPct: 0.0,
    baroInHg: 29.92126,
    baroIsStation: true,
    elevationFt: 0,
  );
}

class AtmosphereResult {
  const AtmosphereResult({
    required this.stationPressureInHg,
    required this.vaporPressureInHg,
    required this.dryPressureInHg,
    required this.waterGrains,
    required this.relativeAirDensityPct,
    required this.densityAltitudeFt,
    required this.saeCorrectionFactor,
  });

  final double stationPressureInHg;
  final double vaporPressureInHg;
  final double dryPressureInHg;
  final double waterGrains;
  final double relativeAirDensityPct;
  final double densityAltitudeFt;
  final double saeCorrectionFactor;
}

class HpResult {
  const HpResult({
    required this.weightLbs,
    required this.distance,
    required this.drivetrainLossPct,
    this.whpFromEt,
    this.crankHpFromEt,
    this.whpFromMph,
    this.crankHpFromMph,
    this.diagnosticNote,
  });

  final double weightLbs;
  final RaceDistance distance;
  final double drivetrainLossPct;
  final double? whpFromEt;
  final double? crankHpFromEt;
  final double? whpFromMph;
  final double? crankHpFromMph;
  final String? diagnosticNote;
}

class WeatherHpAdjustmentResult {
  const WeatherHpAdjustmentResult({
    required this.baseAtmosphere,
    required this.currentAtmosphere,
    required this.baseHp,
    required this.adjustedHp,
    required this.hpDelta,
    required this.hpDeltaPct,
    required this.daDeltaFt,
    required this.effectiveHpRatio,
    required this.induction,
  });

  final AtmosphereResult baseAtmosphere;
  final AtmosphereResult currentAtmosphere;
  final double baseHp;
  final double adjustedHp;
  final double hpDelta;
  final double hpDeltaPct;
  final double daDeltaFt;
  final double effectiveHpRatio;
  final InductionType induction;
}

class RunPredictionResult {
  const RunPredictionResult({
    required this.distance,
    required this.baseEt,
    required this.predictedEt,
    required this.etDelta,
    required this.baseMph,
    required this.predictedMph,
    required this.mphDelta,
    required this.baseAtmosphere,
    required this.currentAtmosphere,
    required this.daDeltaFt,
    required this.hpDeltaPct,
    required this.estimatedBaseWhp,
    required this.estimatedCurrentWhp,
    required this.usedCustomDaFactor,
    required this.induction,
  });

  final RaceDistance distance;
  final double baseEt;
  final double predictedEt;
  final double etDelta;
  final double? baseMph;
  final double? predictedMph;
  final double? mphDelta;
  final AtmosphereResult baseAtmosphere;
  final AtmosphereResult currentAtmosphere;
  final double daDeltaFt;
  final double hpDeltaPct;
  final double? estimatedBaseWhp;
  final double? estimatedCurrentWhp;
  final bool usedCustomDaFactor;
  final InductionType induction;
}

class QuarterEighthResult {
  const QuarterEighthResult({
    required this.eighthEt,
    required this.quarterEt,
    required this.eighthMph,
    required this.quarterMph,
    required this.etFactor,
    required this.mphFactor,
  });

  final double? eighthEt;
  final double? quarterEt;
  final double? eighthMph;
  final double? quarterMph;
  final double etFactor;
  final double mphFactor;
}

class WeightChangeResult {
  const WeightChangeResult({
    required this.weightDeltaLbs,
    required this.predictedEt,
    required this.etDelta,
    required this.predictedMph,
    required this.mphDelta,
  });

  final double weightDeltaLbs;
  final double predictedEt;
  final double etDelta;
  final double? predictedMph;
  final double? mphDelta;
}

class GearRpmResult {
  const GearRpmResult({
    required this.mph,
    required this.rpm,
    required this.gearRatio,
    required this.tireDiameterIn,
    required this.transRatio,
    required this.converterSlipPct,
  });

  final double mph;
  final double rpm;
  final double gearRatio;
  final double tireDiameterIn;
  final double transRatio;
  final double converterSlipPct;
}

/// Compute Density Altitude, Water Grains, Air Density %, and SAE J1349 CF.
AtmosphereResult computeAtmosphere(WeatherReading w) {
  final tempF = w.tempF.clamp(-40.0, 160.0);
  final rh = w.humidityPct.clamp(0.0, 100.0);
  final rawBaro = w.baroInHg.clamp(20.0, 35.0);
  final elev = w.elevationFt.clamp(-1000.0, 15000.0);

  final tempC = (tempF - 32.0) * 5.0 / 9.0;
  final tempK = tempC + 273.15;

  // Convert altimeter/sea-level barometer to local station pressure if needed
  final stationInHg = w.baroIsStation
      ? rawBaro
      : rawBaro * math.pow(1.0 - (0.0000068756 * elev), 5.2559).toDouble();

  // Magnus-Tetens saturation vapor pressure (hPa) -> inHg
  final eSatHpa = 6.1078 * math.pow(10.0, (7.5 * tempC) / (tempC + 237.3));
  final eHpa = (rh / 100.0) * eSatHpa;
  const hpaPerInHg = 33.863886666667;
  final vaporInHg = (eHpa / hpaPerInHg).clamp(0.0, stationInHg * 0.5);
  final dryInHg = math.max(10.0, stationInHg - vaporInHg);

  // Grains of water per lb of dry air (7000 * 0.62198 = 4353.86)
  final waterGrains = 4353.86 * (vaporInHg / dryInHg);

  // Virtual temperature & Relative Air Density vs ISA sea-level (288.15 K, 29.92126 inHg)
  final tvK = tempK / (1.0 - (vaporInHg / stationInHg) * (1.0 - 0.62198));
  final rad = (stationInHg / 29.92126) * (288.15 / tvK);
  final radPct = rad * 100.0;

  // Standard ISA Density Altitude (ft)
  final daFt = 145442.16 * (1.0 - math.pow(rad, 0.234969).toDouble());

  // SAE J1349 Engine Power Correction Factor (ref: 29.235 inHg dry, 298 K / 77 F)
  final saeCf =
      (1.180 * ((29.235 / dryInHg) * math.sqrt(tempK / 298.0))) - 0.180;

  return AtmosphereResult(
    stationPressureInHg: stationInHg,
    vaporPressureInHg: vaporInHg,
    dryPressureInHg: dryInHg,
    waterGrains: waterGrains,
    relativeAirDensityPct: radPct,
    densityAltitudeFt: daFt,
    saeCorrectionFactor: saeCf.clamp(0.5, 2.0),
  );
}

/// Patrick Hale / Wallace Racing HP from ET and/or MPH (1/4 or 1/8 mile).
HpResult computeHpFromRun({
  required double weightLbs,
  required RaceDistance distance,
  double? et,
  double? mph,
  double drivetrainLossPct = 15.0,
}) {
  final clampedLoss = drivetrainLossPct.clamp(0.0, 40.0);
  final crankDivisor = 1.0 - (clampedLoss / 100.0);

  // Wallace / Hale wheel-HP constants
  final etConst = distance == RaceDistance.quarter ? 5.825 : 3.738;
  final mphConst = distance == RaceDistance.quarter ? 234.0 : 186.5;

  double? whpEt;
  double? crankEt;
  if (weightLbs > 0 && et != null && et > 0) {
    whpEt = weightLbs / math.pow(et / etConst, 3).toDouble();
    crankEt = whpEt / crankDivisor;
  }

  double? whpMph;
  double? crankMph;
  if (weightLbs > 0 && mph != null && mph > 0) {
    whpMph = weightLbs * math.pow(mph / mphConst, 3).toDouble();
    crankMph = whpMph / crankDivisor;
  }

  String? note;
  if (whpEt != null && whpMph != null && whpMph > 0) {
    final pctDiff = ((whpEt - whpMph) / whpMph) * 100.0;
    if (pctDiff >= 5.0) {
      note =
          'ET HP is ${pctDiff.toStringAsFixed(1)}% higher than MPH HP — strong launch/gearing; check top-end aero, shift points, or converter slip.';
    } else if (pctDiff <= -5.0) {
      note =
          'MPH HP is ${(-pctDiff).toStringAsFixed(1)}% higher than ET HP — strong top-end power; improving 60\' traction or launch setup can drop ET.';
    } else {
      note =
          'ET HP and MPH HP are well matched (within ${pctDiff.abs().toStringAsFixed(1)}%), indicating a balanced launch-to-stripe setup.';
    }
  }

  return HpResult(
    weightLbs: weightLbs,
    distance: distance,
    drivetrainLossPct: clampedLoss,
    whpFromEt: whpEt,
    crankHpFromEt: crankEt,
    whpFromMph: whpMph,
    crankHpFromMph: crankMph,
    diagnosticNote: note,
  );
}

/// Compute effective HP ratio moving from baseline weather to current weather.
double computeEffectiveHpRatio({
  required AtmosphereResult baseAtmosphere,
  required AtmosphereResult currentAtmosphere,
  InductionType induction = InductionType.na,
}) {
  // HP_actual = HP_std / CF  =>  HP_curr / HP_base = CF_base / CF_curr
  final naRatio =
      baseAtmosphere.saeCorrectionFactor / currentAtmosphere.saeCorrectionFactor;
  final effective = 1.0 + (naRatio - 1.0) * induction.daSensitivity;
  return effective.clamp(0.4, 2.0);
}

/// Weather-based HP adjustment from baseline conditions to current conditions.
WeatherHpAdjustmentResult computeWeatherHpAdjustment({
  required double baseHp,
  required WeatherReading baseWeather,
  required WeatherReading currentWeather,
  InductionType induction = InductionType.na,
}) {
  final baseAtmo = computeAtmosphere(baseWeather);
  final currAtmo = computeAtmosphere(currentWeather);
  final ratio = computeEffectiveHpRatio(
    baseAtmosphere: baseAtmo,
    currentAtmosphere: currAtmo,
    induction: induction,
  );
  final adjusted = baseHp * ratio;
  final delta = adjusted - baseHp;
  final deltaPct = baseHp > 0 ? (delta / baseHp) * 100.0 : 0.0;

  return WeatherHpAdjustmentResult(
    baseAtmosphere: baseAtmo,
    currentAtmosphere: currAtmo,
    baseHp: baseHp,
    adjustedHp: adjusted,
    hpDelta: delta,
    hpDeltaPct: deltaPct,
    daDeltaFt: currAtmo.densityAltitudeFt - baseAtmo.densityAltitudeFt,
    effectiveHpRatio: ratio,
    induction: induction,
  );
}

/// Predict next run ET & MPH from a baseline timeslip + weather shift + optional weight change.
RunPredictionResult predictRunFromBaseline({
  required double baseEt,
  double? baseMph,
  required RaceDistance distance,
  required WeatherReading baseWeather,
  required WeatherReading currentWeather,
  double? baseWeightLbs,
  double? currentWeightLbs,
  InductionType induction = InductionType.na,
  double? customDaFactorSecPer1k,
}) {
  final baseAtmo = computeAtmosphere(baseWeather);
  final currAtmo = computeAtmosphere(currentWeather);
  final daDelta = currAtmo.densityAltitudeFt - baseAtmo.densityAltitudeFt;

  final hpRatio = computeEffectiveHpRatio(
    baseAtmosphere: baseAtmo,
    currentAtmosphere: currAtmo,
    induction: induction,
  );
  final hpDeltaPct = (hpRatio - 1.0) * 100.0;

  final wBase = (baseWeightLbs != null && baseWeightLbs > 0)
      ? baseWeightLbs
      : null;
  final wCurr = (currentWeightLbs != null && currentWeightLbs > 0)
      ? currentWeightLbs
      : wBase;
  final weightRatio = (wBase != null && wCurr != null) ? (wCurr / wBase) : 1.0;

  final bool useCustom =
      customDaFactorSecPer1k != null && customDaFactorSecPer1k.isFinite;

  double predictedEt;
  if (useCustom) {
    // User's track-proven sec-per-1000ft-DA factor + cube-root weight scaling
    final daShiftEt = (daDelta / 1000.0) * customDaFactorSecPer1k;
    predictedEt =
        (baseEt + daShiftEt) * math.pow(weightRatio, 1.0 / 3.0).toDouble();
  } else {
    // Hale/Wallace cube-root scaling: ET ~ (Weight / HP)^(1/3)
    final etScale = math.pow(weightRatio / hpRatio, 1.0 / 3.0).toDouble();
    predictedEt = baseEt * etScale;
  }

  double? predictedMph;
  double? mphDelta;
  if (baseMph != null && baseMph > 0) {
    final mphScale = math.pow(hpRatio / weightRatio, 1.0 / 3.0).toDouble();
    predictedMph = baseMph * mphScale;
    mphDelta = predictedMph - baseMph;
  }

  double? estBaseWhp;
  double? estCurrWhp;
  if (wBase != null) {
    final hp = computeHpFromRun(
      weightLbs: wBase,
      distance: distance,
      et: baseEt,
      mph: baseMph,
    );
    estBaseWhp = hp.whpFromEt;
    if (estBaseWhp != null) {
      estCurrWhp = estBaseWhp * hpRatio;
    }
  }

  return RunPredictionResult(
    distance: distance,
    baseEt: baseEt,
    predictedEt: predictedEt,
    etDelta: predictedEt - baseEt,
    baseMph: baseMph,
    predictedMph: predictedMph,
    mphDelta: mphDelta,
    baseAtmosphere: baseAtmo,
    currentAtmosphere: currAtmo,
    daDeltaFt: daDelta,
    hpDeltaPct: hpDeltaPct,
    estimatedBaseWhp: estBaseWhp,
    estimatedCurrentWhp: estCurrWhp,
    usedCustomDaFactor: useCustom,
    induction: induction,
  );
}

/// Convert ET & MPH between 1/8-mile and 1/4-mile.
QuarterEighthResult convertQuarterEighth({
  required bool fromEighth,
  double? et,
  double? mph,
  double etFactor = 1.558,
  double mphFactor = 1.255,
}) {
  double? eighthEt;
  double? quarterEt;
  if (et != null && et > 0) {
    if (fromEighth) {
      eighthEt = et;
      quarterEt = et * etFactor;
    } else {
      quarterEt = et;
      eighthEt = et / etFactor;
    }
  }

  double? eighthMph;
  double? quarterMph;
  if (mph != null && mph > 0) {
    if (fromEighth) {
      eighthMph = mph;
      quarterMph = mph * mphFactor;
    } else {
      quarterMph = mph;
      eighthMph = mph / mphFactor;
    }
  }

  return QuarterEighthResult(
    eighthEt: eighthEt,
    quarterEt: quarterEt,
    eighthMph: eighthMph,
    quarterMph: quarterMph,
    etFactor: etFactor,
    mphFactor: mphFactor,
  );
}

/// Predict ET & MPH shift when adding or removing weight (cube-root law).
WeightChangeResult computeWeightChange({
  required double currentWeightLbs,
  required double newWeightLbs,
  required double currentEt,
  double? currentMph,
}) {
  final ratio = newWeightLbs / currentWeightLbs;
  final predictedEt = currentEt * math.pow(ratio, 1.0 / 3.0).toDouble();
  double? predictedMph;
  double? mphDelta;
  if (currentMph != null && currentMph > 0) {
    predictedMph = currentMph / math.pow(ratio, 1.0 / 3.0).toDouble();
    mphDelta = predictedMph - currentMph;
  }
  return WeightChangeResult(
    weightDeltaLbs: newWeightLbs - currentWeightLbs,
    predictedEt: predictedEt,
    etDelta: predictedEt - currentEt,
    predictedMph: predictedMph,
    mphDelta: mphDelta,
  );
}

/// Solve for the single omitted variable among (mph, rpm, gearRatio, tireDiameterIn).
/// RPM = (MPH * gearRatio * transRatio * 336.13 / tireDiameterIn) / (1 - slip)
GearRpmResult? computeGearRpm({
  double? mph,
  double? rpm,
  double? gearRatio,
  double? tireDiameterIn,
  double transRatio = 1.0,
  double converterSlipPct = 0.0,
}) {
  final slipFactor = 1.0 - (converterSlipPct.clamp(0.0, 25.0) / 100.0);
  if (transRatio <= 0 || slipFactor <= 0) return null;
  const k = 336.13;

  final hasMph = mph != null && mph > 0;
  final hasRpm = rpm != null && rpm > 0;
  final hasGear = gearRatio != null && gearRatio > 0;
  final hasTire = tireDiameterIn != null && tireDiameterIn > 0;

  if (!hasRpm && hasMph && hasGear && hasTire) {
    final solvedRpm =
        (mph * gearRatio * transRatio * k / tireDiameterIn) / slipFactor;
    return GearRpmResult(
      mph: mph,
      rpm: solvedRpm,
      gearRatio: gearRatio,
      tireDiameterIn: tireDiameterIn,
      transRatio: transRatio,
      converterSlipPct: converterSlipPct,
    );
  }
  if (!hasMph && hasRpm && hasGear && hasTire) {
    final solvedMph =
        (rpm * slipFactor * tireDiameterIn) / (gearRatio * transRatio * k);
    return GearRpmResult(
      mph: solvedMph,
      rpm: rpm,
      gearRatio: gearRatio,
      tireDiameterIn: tireDiameterIn,
      transRatio: transRatio,
      converterSlipPct: converterSlipPct,
    );
  }
  if (!hasGear && hasRpm && hasMph && hasTire) {
    final solvedGear =
        (rpm * slipFactor * tireDiameterIn) / (mph * transRatio * k);
    return GearRpmResult(
      mph: mph,
      rpm: rpm,
      gearRatio: solvedGear,
      tireDiameterIn: tireDiameterIn,
      transRatio: transRatio,
      converterSlipPct: converterSlipPct,
    );
  }
  if (!hasTire && hasRpm && hasMph && hasGear) {
    final solvedTire =
        (mph * gearRatio * transRatio * k) / (rpm * slipFactor);
    return GearRpmResult(
      mph: mph,
      rpm: rpm,
      gearRatio: gearRatio,
      tireDiameterIn: solvedTire,
      transRatio: transRatio,
      converterSlipPct: converterSlipPct,
    );
  }
  return null;
}
