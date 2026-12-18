import 'package:flutter/material.dart';

import '../../features/pit_tools/drag_math.dart';
import '../../features/pit_tools/weather_service.dart';
import 'weather_fetch_sheet.dart';

const _bg = Color(0xFF080A12);
const _panel = Color(0xFF101525);
const _accent = Color(0xFFC52A35);
const _gold = Color(0xFFD1AC67);

enum PitCalculatorType {
  hp('HP Calculator', Icons.speed),
  weather('Weather & DA', Icons.thermostat),
  converter('1/8 / 1/4', Icons.swap_horiz),
  weight('Weight → ET', Icons.scale_outlined),
  gear('Gear / RPM', Icons.settings_outlined);

  const PitCalculatorType(this.label, this.icon);
  final String label;
  final IconData icon;
}

class NdrlPitCalculatorsScreen extends StatefulWidget {
  const NdrlPitCalculatorsScreen({
    super.key,
    this.initialCalculator = PitCalculatorType.hp,
    this.weatherService,
  });

  final PitCalculatorType initialCalculator;
  final PitWeatherService? weatherService;

  @override
  State<NdrlPitCalculatorsScreen> createState() =>
      _NdrlPitCalculatorsScreenState();
}

class _NdrlPitCalculatorsScreenState extends State<NdrlPitCalculatorsScreen> {
  late PitCalculatorType _active;
  late final PitWeatherService _weatherService;
  late final bool _ownsWeather;

  // --- 1. HP Calculator state ---
  RaceDistance _hpDistance = RaceDistance.quarter;
  final _hpWeightCtrl = TextEditingController(text: '3200');
  final _hpEtCtrl = TextEditingController(text: '10.50');
  final _hpMphCtrl = TextEditingController(text: '128.0');
  final _hpLossCtrl = TextEditingController(text: '15');

  // --- 2. Weather / DA & HP Adjustment state ---
  InductionType _wxInduction = InductionType.na;
  final _wxBaseHpCtrl = TextEditingController(text: '650');
  // Baseline weather
  final _wxBaseTempCtrl = TextEditingController(text: '70');
  final _wxBaseRhCtrl = TextEditingController(text: '45');
  final _wxBaseBaroCtrl = TextEditingController(text: '29.92');
  final _wxBaseElevCtrl = TextEditingController(text: '600');
  bool _wxBaseStation = true;
  // Current weather
  final _wxCurrTempCtrl = TextEditingController(text: '88');
  final _wxCurrRhCtrl = TextEditingController(text: '65');
  final _wxCurrBaroCtrl = TextEditingController(text: '29.50');
  final _wxCurrElevCtrl = TextEditingController(text: '600');
  bool _wxCurrStation = true;
  String? _wxFetchedLabel;

  // --- 3. 1/8 <-> 1/4 Converter state ---
  bool _convFromEighth = true;
  final _convEtCtrl = TextEditingController(text: '6.50');
  final _convMphCtrl = TextEditingController(text: '105.0');
  double _convEtFactor = 1.558;

  // --- 4. Weight -> ET state ---
  final _wtCurrCtrl = TextEditingController(text: '3200');
  final _wtNewCtrl = TextEditingController(text: '3100');
  final _wtEtCtrl = TextEditingController(text: '10.50');
  final _wtMphCtrl = TextEditingController(text: '128.0');

  // --- 5. Gear / RPM / Tire / MPH state ---
  String _gearSolveFor = 'rpm'; // 'rpm' | 'mph' | 'gear' | 'tire'
  final _grMphCtrl = TextEditingController(text: '130');
  final _grRpmCtrl = TextEditingController(text: '6800');
  final _grGearCtrl = TextEditingController(text: '4.10');
  final _grTireCtrl = TextEditingController(text: '29.5');
  final _grTransCtrl = TextEditingController(text: '1.00');
  final _grSlipCtrl = TextEditingController(text: '6');

  @override
  void initState() {
    super.initState();
    _active = widget.initialCalculator;
    _ownsWeather = widget.weatherService == null;
    _weatherService = widget.weatherService ?? PitWeatherService();
  }

  @override
  void dispose() {
    for (final c in [
      _hpWeightCtrl,
      _hpEtCtrl,
      _hpMphCtrl,
      _hpLossCtrl,
      _wxBaseHpCtrl,
      _wxBaseTempCtrl,
      _wxBaseRhCtrl,
      _wxBaseBaroCtrl,
      _wxBaseElevCtrl,
      _wxCurrTempCtrl,
      _wxCurrRhCtrl,
      _wxCurrBaroCtrl,
      _wxCurrElevCtrl,
      _convEtCtrl,
      _convMphCtrl,
      _wtCurrCtrl,
      _wtNewCtrl,
      _wtEtCtrl,
      _wtMphCtrl,
      _grMphCtrl,
      _grRpmCtrl,
      _grGearCtrl,
      _grTireCtrl,
      _grTransCtrl,
      _grSlipCtrl,
    ]) {
      c.dispose();
    }
    if (_ownsWeather) {
      _weatherService.dispose();
    }
    super.dispose();
  }

  double? _num(TextEditingController c) => double.tryParse(c.text.trim());

  Widget _numField(
    TextEditingController ctrl,
    String label, {
    String? suffix,
    bool enabled = true,
  }) => TextField(
    controller: ctrl,
    enabled: enabled,
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    style: TextStyle(color: enabled ? Colors.white : Colors.white38),
    decoration: InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white60, fontSize: 13),
      suffixText: suffix,
      suffixStyle: const TextStyle(color: Colors.white54, fontSize: 12),
      filled: true,
      fillColor: _bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    onChanged: (_) => setState(() {}),
  );

  Widget _panelCard({required Widget child, Color? borderColor}) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: _panel,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: borderColor ?? Colors.white12),
    ),
    child: child,
  );

  Widget _metricTile(String label, String value, {Color valueColor = _gold}) =>
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  color: valueColor,
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ],
        ),
      );

  // ===========================================================================
  // 1. HP CALCULATOR
  // ===========================================================================
  Widget _buildHpCalc() {
    final w = _num(_hpWeightCtrl);
    final et = _num(_hpEtCtrl);
    final mph = _num(_hpMphCtrl);
    final loss = _num(_hpLossCtrl) ?? 15.0;

    final res = (w != null && w > 0)
        ? computeHpFromRun(
            weightLbs: w,
            distance: _hpDistance,
            et: et,
            mph: mph,
            drivetrainLossPct: loss,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panelCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'HP FROM ET & MPH',
                style: TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<RaceDistance>(
                segments: const [
                  ButtonSegment(
                    value: RaceDistance.quarter,
                    label: Text('1/4 Mile'),
                  ),
                  ButtonSegment(
                    value: RaceDistance.eighth,
                    label: Text('1/8 Mile'),
                  ),
                ],
                selected: {_hpDistance},
                onSelectionChanged: (s) =>
                    setState(() => _hpDistance = s.first),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: _numField(
                      _hpWeightCtrl,
                      'Race Weight (w/ driver)',
                      suffix: 'lbs',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _numField(
                      _hpLossCtrl,
                      'Drivetrain Loss',
                      suffix: '%',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _numField(
                      _hpEtCtrl,
                      '${_hpDistance.label} ET',
                      suffix: 'sec',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _numField(
                      _hpMphCtrl,
                      '${_hpDistance.label} MPH',
                      suffix: 'mph',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (res != null && (res.whpFromEt != null || res.whpFromMph != null))
          _panelCard(
            borderColor: _gold.withValues(alpha: 0.45),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'ESTIMATED HORSEPOWER',
                  style: TextStyle(
                    color: _gold,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                if (res.whpFromEt != null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: _metricTile(
                          'WHEEL HP (FROM ET)',
                          '${res.whpFromEt!.round()} HP',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _metricTile(
                          'CRANK HP (FROM ET)',
                          '${res.crankHpFromEt!.round()} HP',
                          valueColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],
                if (res.whpFromMph != null) ...[
                  Row(
                    children: [
                      Expanded(
                        child: _metricTile(
                          'WHEEL HP (FROM MPH)',
                          '${res.whpFromMph!.round()} HP',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _metricTile(
                          'CRANK HP (FROM MPH)',
                          '${res.crankHpFromMph!.round()} HP',
                          valueColor: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ],
                if (res.diagnosticNote != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      res.diagnosticNote!,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  // ===========================================================================
  // 2. WEATHER / DA & HP ADJUSTMENT CALCULATOR
  // ===========================================================================
  Future<void> _fetchWeatherInto({required bool forCurrent}) async {
    final snap = await showLiveWeatherFetchSheet(
      context,
      weatherService: _weatherService,
    );
    if (snap == null || !mounted) return;
    setState(() {
      if (forCurrent) {
        _wxCurrTempCtrl.text = snap.reading.tempF.toStringAsFixed(1);
        _wxCurrRhCtrl.text = snap.reading.humidityPct.toStringAsFixed(0);
        _wxCurrBaroCtrl.text = snap.reading.baroInHg.toStringAsFixed(2);
        _wxCurrElevCtrl.text = snap.reading.elevationFt.round().toString();
        _wxCurrStation = snap.reading.baroIsStation;
        _wxFetchedLabel = 'Current: ${snap.locationLabel}';
      } else {
        _wxBaseTempCtrl.text = snap.reading.tempF.toStringAsFixed(1);
        _wxBaseRhCtrl.text = snap.reading.humidityPct.toStringAsFixed(0);
        _wxBaseBaroCtrl.text = snap.reading.baroInHg.toStringAsFixed(2);
        _wxBaseElevCtrl.text = snap.reading.elevationFt.round().toString();
        _wxBaseStation = snap.reading.baroIsStation;
        _wxFetchedLabel = 'Baseline: ${snap.locationLabel}';
      }
    });
  }

  Widget _weatherBlock({
    required String title,
    required TextEditingController tempCtrl,
    required TextEditingController rhCtrl,
    required TextEditingController baroCtrl,
    required TextEditingController elevCtrl,
    required bool isStation,
    required ValueChanged<bool> onStationChanged,
    required VoidCallback onFetchLive,
  }) {
    return _panelCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: _gold,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.1,
                  ),
                ),
              ),
              TextButton.icon(
                onPressed: onFetchLive,
                icon: const Icon(Icons.cloud_download_outlined, size: 18),
                label: const Text('Live Weather'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(child: _numField(tempCtrl, 'Temp', suffix: '°F')),
              const SizedBox(width: 10),
              Expanded(child: _numField(rhCtrl, 'Humidity', suffix: '%')),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: _numField(baroCtrl, 'Barometer', suffix: 'inHg')),
              const SizedBox(width: 10),
              Expanded(child: _numField(elevCtrl, 'Elevation', suffix: 'ft')),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text(
                'Pressure Type:',
                style: TextStyle(color: Colors.white60, fontSize: 12),
              ),
              ChoiceChip(
                label: const Text('Station (Kestrel)'),
                selected: isStation,
                onSelected: (_) => onStationChanged(true),
              ),
              ChoiceChip(
                label: const Text('Altimeter'),
                selected: !isStation,
                onSelected: (_) => onStationChanged(false),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWeatherCalc() {
    final baseHp = _num(_wxBaseHpCtrl) ?? 0;
    final bTemp = _num(_wxBaseTempCtrl);
    final bRh = _num(_wxBaseRhCtrl);
    final bBaro = _num(_wxBaseBaroCtrl);
    final bElev = _num(_wxBaseElevCtrl) ?? 0;

    final cTemp = _num(_wxCurrTempCtrl);
    final cRh = _num(_wxCurrRhCtrl);
    final cBaro = _num(_wxCurrBaroCtrl);
    final cElev = _num(_wxCurrElevCtrl) ?? 0;

    WeatherHpAdjustmentResult? adj;
    if (baseHp > 0 &&
        bTemp != null &&
        bRh != null &&
        bBaro != null &&
        cTemp != null &&
        cRh != null &&
        cBaro != null) {
      adj = computeWeatherHpAdjustment(
        baseHp: baseHp,
        baseWeather: WeatherReading(
          tempF: bTemp,
          humidityPct: bRh,
          baroInHg: bBaro,
          baroIsStation: _wxBaseStation,
          elevationFt: bElev,
        ),
        currentWeather: WeatherReading(
          tempF: cTemp,
          humidityPct: cRh,
          baroInHg: cBaro,
          baroIsStation: _wxCurrStation,
          elevationFt: cElev,
        ),
        induction: _wxInduction,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panelCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'ENGINE BASELINE',
                style: TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _numField(_wxBaseHpCtrl, 'Baseline HP', suffix: 'HP'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<InductionType>(
                      key: ValueKey(_wxInduction),
                      initialValue: _wxInduction,
                      isExpanded: true,
                      dropdownColor: _panel,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Induction',
                        labelStyle: const TextStyle(
                          color: Colors.white60,
                          fontSize: 13,
                        ),
                        filled: true,
                        fillColor: _bg,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: InductionType.values
                          .map(
                            (t) => DropdownMenuItem(
                              value: t,
                              child: Text(
                                t.label,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _wxInduction = v);
                      },
                    ),
                  ),
                ],
              ),
              if (_wxFetchedLabel != null) ...[
                const SizedBox(height: 8),
                Text(
                  'Loaded live weather — $_wxFetchedLabel',
                  style: const TextStyle(
                    color: Colors.greenAccent,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        _weatherBlock(
          title: 'BASELINE WEATHER',
          tempCtrl: _wxBaseTempCtrl,
          rhCtrl: _wxBaseRhCtrl,
          baroCtrl: _wxBaseBaroCtrl,
          elevCtrl: _wxBaseElevCtrl,
          isStation: _wxBaseStation,
          onStationChanged: (v) => setState(() => _wxBaseStation = v),
          onFetchLive: () => _fetchWeatherInto(forCurrent: false),
        ),
        const SizedBox(height: 12),
        _weatherBlock(
          title: 'CURRENT WEATHER',
          tempCtrl: _wxCurrTempCtrl,
          rhCtrl: _wxCurrRhCtrl,
          baroCtrl: _wxCurrBaroCtrl,
          elevCtrl: _wxCurrElevCtrl,
          isStation: _wxCurrStation,
          onStationChanged: (v) => setState(() => _wxCurrStation = v),
          onFetchLive: () => _fetchWeatherInto(forCurrent: true),
        ),
        const SizedBox(height: 14),
        if (adj != null)
          _panelCard(
            borderColor: _gold.withValues(alpha: 0.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'WEATHER-ADJUSTED HP & ATMOSPHERE',
                  style: TextStyle(
                    color: _gold,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _metricTile(
                        'ADJUSTED HP',
                        '${adj.adjustedHp.toStringAsFixed(1)} HP',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _metricTile(
                        'HP CHANGE',
                        '${adj.hpDelta >= 0 ? '+' : ''}${adj.hpDelta.toStringAsFixed(1)} (${adj.hpDeltaPct >= 0 ? '+' : ''}${adj.hpDeltaPct.toStringAsFixed(1)}%)',
                        valueColor: adj.hpDelta >= 0
                            ? Colors.greenAccent
                            : Colors.redAccent.shade100,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _metricTile(
                        'BASELINE DA',
                        '${adj.baseAtmosphere.densityAltitudeFt.round()} ft',
                        valueColor: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _metricTile(
                        'CURRENT DA',
                        '${adj.currentAtmosphere.densityAltitudeFt.round()} ft',
                        valueColor: Colors.white,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: _metricTile(
                        'WATER GRAINS',
                        adj.currentAtmosphere.waterGrains.toStringAsFixed(1),
                        valueColor: Colors.white70,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _metricTile(
                        'AIR DENSITY / SAE CF',
                        '${adj.currentAtmosphere.relativeAirDensityPct.toStringAsFixed(1)}% • ${adj.currentAtmosphere.saeCorrectionFactor.toStringAsFixed(3)}',
                        valueColor: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ===========================================================================
  // 3. 1/8 <-> 1/4 CONVERTER
  // ===========================================================================
  Widget _buildConverterCalc() {
    final et = _num(_convEtCtrl);
    final mph = _num(_convMphCtrl);
    final res = convertQuarterEighth(
      fromEighth: _convFromEighth,
      et: et,
      mph: mph,
      etFactor: _convEtFactor,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panelCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '1/8 & 1/4 MILE CONVERTER',
                style: TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: true, label: Text('1/8 → 1/4')),
                  ButtonSegment(value: false, label: Text('1/4 → 1/8')),
                ],
                selected: {_convFromEighth},
                onSelectionChanged: (s) =>
                    setState(() => _convFromEighth = s.first),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _numField(
                      _convEtCtrl,
                      _convFromEighth ? '1/8 Mile ET' : '1/4 Mile ET',
                      suffix: 'sec',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _numField(
                      _convMphCtrl,
                      _convFromEighth ? '1/8 Mile MPH' : '1/4 Mile MPH',
                      suffix: 'mph',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('Street (1.565)'),
                    selected: _convEtFactor == 1.565,
                    onSelected: (_) => setState(() => _convEtFactor = 1.565),
                  ),
                  ChoiceChip(
                    label: const Text('Race (1.558)'),
                    selected: _convEtFactor == 1.558,
                    onSelected: (_) => setState(() => _convEtFactor = 1.558),
                  ),
                  ChoiceChip(
                    label: const Text('High-HP (1.545)'),
                    selected: _convEtFactor == 1.545,
                    onSelected: (_) => setState(() => _convEtFactor = 1.545),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        _panelCard(
          borderColor: _gold.withValues(alpha: 0.45),
          child: Row(
            children: [
              Expanded(
                child: _metricTile(
                  _convFromEighth ? 'EST. 1/4 ET' : 'EST. 1/8 ET',
                  _convFromEighth
                      ? (res.quarterEt != null
                            ? '${res.quarterEt!.toStringAsFixed(3)} s'
                            : '—')
                      : (res.eighthEt != null
                            ? '${res.eighthEt!.toStringAsFixed(3)} s'
                            : '—'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _metricTile(
                  _convFromEighth ? 'EST. 1/4 MPH' : 'EST. 1/8 MPH',
                  _convFromEighth
                      ? (res.quarterMph != null
                            ? res.quarterMph!.toStringAsFixed(1)
                            : '—')
                      : (res.eighthMph != null
                            ? res.eighthMph!.toStringAsFixed(1)
                            : '—'),
                  valueColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ===========================================================================
  // 4. WEIGHT CHANGE -> ET & MPH
  // ===========================================================================
  Widget _buildWeightCalc() {
    final cw = _num(_wtCurrCtrl);
    final nw = _num(_wtNewCtrl);
    final et = _num(_wtEtCtrl);
    final mph = _num(_wtMphCtrl);

    final res = (cw != null && cw > 0 && nw != null && nw > 0 && et != null && et > 0)
        ? computeWeightChange(
            currentWeightLbs: cw,
            newWeightLbs: nw,
            currentEt: et,
            currentMph: mph,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panelCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'WEIGHT CHANGE → ET & MPH',
                style: TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _numField(_wtCurrCtrl, 'Current Weight', suffix: 'lbs'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _numField(_wtNewCtrl, 'New Weight', suffix: 'lbs'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _numField(_wtEtCtrl, 'Current ET', suffix: 'sec'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _numField(_wtMphCtrl, 'Current MPH', suffix: 'mph'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (res != null)
          _panelCard(
            borderColor: _gold.withValues(alpha: 0.45),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _metricTile(
                        'PREDICTED ET',
                        '${res.predictedEt.toStringAsFixed(3)} s',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _metricTile(
                        'ET CHANGE',
                        '${res.etDelta >= 0 ? '+' : ''}${res.etDelta.toStringAsFixed(3)} s',
                        valueColor: res.etDelta <= 0
                            ? Colors.greenAccent
                            : Colors.redAccent.shade100,
                      ),
                    ),
                  ],
                ),
                if (res.predictedMph != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _metricTile(
                          'PREDICTED MPH',
                          '${res.predictedMph!.toStringAsFixed(2)} mph',
                          valueColor: Colors.white,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _metricTile(
                          'WEIGHT CHANGE',
                          '${res.weightDeltaLbs >= 0 ? '+' : ''}${res.weightDeltaLbs.round()} lbs',
                          valueColor: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  // ===========================================================================
  // 5. GEAR / RPM / TIRE / MPH
  // ===========================================================================
  Widget _buildGearCalc() {
    final res = computeGearRpm(
      mph: _gearSolveFor == 'mph' ? null : _num(_grMphCtrl),
      rpm: _gearSolveFor == 'rpm' ? null : _num(_grRpmCtrl),
      gearRatio: _gearSolveFor == 'gear' ? null : _num(_grGearCtrl),
      tireDiameterIn: _gearSolveFor == 'tire' ? null : _num(_grTireCtrl),
      transRatio: _num(_grTransCtrl) ?? 1.0,
      converterSlipPct: _num(_grSlipCtrl) ?? 0.0,
    );

    String answerLabel = '';
    String answerValue = '—';
    if (res != null) {
      switch (_gearSolveFor) {
        case 'rpm':
          answerLabel = 'TRAP RPM';
          answerValue = '${res.rpm.round()} RPM';
          break;
        case 'mph':
          answerLabel = 'CALCULATED MPH';
          answerValue = '${res.mph.toStringAsFixed(1)} MPH';
          break;
        case 'gear':
          answerLabel = 'REQUIRED REAR GEAR';
          answerValue = '${res.gearRatio.toStringAsFixed(2)}:1';
          break;
        case 'tire':
          answerLabel = 'REQUIRED TIRE DIAMETER';
          answerValue = '${res.tireDiameterIn.toStringAsFixed(2)}"';
          break;
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _panelCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'GEAR / RPM / TIRE / MPH',
                style: TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                children: [
                  for (final entry in const [
                    ('rpm', 'Solve RPM'),
                    ('mph', 'Solve MPH'),
                    ('gear', 'Solve Gear'),
                    ('tire', 'Solve Tire'),
                  ])
                    ChoiceChip(
                      label: Text(entry.$2),
                      selected: _gearSolveFor == entry.$1,
                      onSelected: (_) =>
                          setState(() => _gearSolveFor = entry.$1),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _numField(
                      _grMphCtrl,
                      'Trap MPH',
                      enabled: _gearSolveFor != 'mph',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _numField(
                      _grRpmCtrl,
                      'Trap RPM',
                      enabled: _gearSolveFor != 'rpm',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _numField(
                      _grGearCtrl,
                      'Rear Gear',
                      enabled: _gearSolveFor != 'gear',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _numField(
                      _grTireCtrl,
                      'Tire Height',
                      suffix: 'in',
                      enabled: _gearSolveFor != 'tire',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _numField(_grTransCtrl, 'Trans Gear Ratio'),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _numField(
                      _grSlipCtrl,
                      'Converter Slip',
                      suffix: '%',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        if (answerLabel.isNotEmpty)
          _panelCard(
            borderColor: _gold.withValues(alpha: 0.45),
            child: _metricTile(answerLabel, answerValue),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'DRAG CALCULATORS',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
        backgroundColor: _bg,
        foregroundColor: Colors.white,
      ),
      body: Column(
        children: [
          SizedBox(
            height: 54,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              children: [
                for (final calc in PitCalculatorType.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      avatar: Icon(
                        calc.icon,
                        size: 16,
                        color: _active == calc ? Colors.white : _gold,
                      ),
                      label: Text(calc.label),
                      selected: _active == calc,
                      selectedColor: _accent,
                      onSelected: (_) => setState(() => _active = calc),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                switch (_active) {
                  PitCalculatorType.hp => _buildHpCalc(),
                  PitCalculatorType.weather => _buildWeatherCalc(),
                  PitCalculatorType.converter => _buildConverterCalc(),
                  PitCalculatorType.weight => _buildWeightCalc(),
                  PitCalculatorType.gear => _buildGearCalc(),
                },
              ],
            ),
          ),
        ],
      ),
    );
  }
}
