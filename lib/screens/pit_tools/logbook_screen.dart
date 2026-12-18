import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/pit_tools/drag_math.dart';
import '../../features/pit_tools/logbook_models.dart';
import '../../features/pit_tools/logbook_repository.dart';
import '../../features/pit_tools/weather_service.dart';
import '../../services/auth_service.dart';
import 'weather_fetch_sheet.dart';

const _bg = Color(0xFF080A12);
const _panel = Color(0xFF101525);
const _accent = Color(0xFFC52A35);
const _gold = Color(0xFFD1AC67);

class NdrlLogbookScreen extends StatefulWidget {
  const NdrlLogbookScreen({
    super.key,
    required this.authService,
    this.repository,
    this.weatherService,
  });

  final AuthService authService;
  final LogbookRepository? repository;
  final PitWeatherService? weatherService;

  @override
  State<NdrlLogbookScreen> createState() => _NdrlLogbookScreenState();
}

class _NdrlLogbookScreenState extends State<NdrlLogbookScreen> {
  late final LogbookRepository _repo;
  late final bool _ownsRepo;
  late final PitWeatherService _weather;
  late final bool _ownsWeather;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    _ownsRepo = widget.repository == null;
    _repo =
        widget.repository ?? LogbookRepository(authService: widget.authService);
    _ownsWeather = widget.weatherService == null;
    _weather = widget.weatherService ?? PitWeatherService();
    _repo.addListener(_onChanged);
    if (!_repo.loaded) {
      _repo.load();
    }
  }

  @override
  void dispose() {
    _repo.removeListener(_onChanged);
    if (_ownsRepo) _repo.dispose();
    if (_ownsWeather) _weather.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openCarEditor({LogbookCar? existing}) async {
    final saved = await showModalBottomSheet<LogbookCar>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _CarEditorSheet(existing: existing),
    );
    if (saved != null) {
      await _repo.saveCar(saved);
    }
  }

  Future<void> _confirmDeleteCar(LogbookCar car) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _panel,
        title: const Text('Delete Car?', style: TextStyle(color: Colors.white)),
        content: Text(
          'Delete "${car.name}" and all of its logged timeslips?',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _accent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await _repo.deleteCar(car.clientUuid);
    }
  }

  Future<void> _importNdrlVehicles() async {
    if (_importing || !widget.authService.signedIn) return;
    setState(() => _importing = true);
    try {
      final count = await _repo.importNdrlVehicles();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count > 0
                ? 'Imported $count NDRL vehicle(s) into your logbook.'
                : 'All registered NDRL vehicles are already in your logbook.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not import vehicles: $e')),
      );
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _copyBackup() async {
    final json = _repo.exportBackupJson();
    await Clipboard.setData(ClipboardData(text: json));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Logbook JSON backup copied to clipboard.'),
      ),
    );
  }

  Widget _buildSyncBanner() {
    final signedIn = widget.authService.signedIn;
    final pending = _repo.pendingSyncCount;
    IconData icon;
    Color color;
    String text;

    if (!signedIn) {
      icon = Icons.phone_android;
      color = Colors.white70;
      text = 'Saved offline on device • Sign in to enable cloud sync';
    } else if (_repo.syncing) {
      icon = Icons.sync;
      color = _gold;
      text = 'Syncing logbook with NDRL cloud…';
    } else if (pending > 0) {
      icon = Icons.cloud_off;
      color = Colors.orangeAccent;
      text = '$pending change(s) pending cloud sync (saved locally)';
    } else {
      icon = Icons.cloud_done_outlined;
      color = Colors.greenAccent;
      text = 'Synced to NDRL cloud & available offline';
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(color: color, fontSize: 12),
            ),
          ),
          if (signedIn)
            TextButton(
              onPressed: _repo.syncing ? null : () => _repo.syncNow(),
              child: const Text('Sync'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cars = _repo.cars;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'CAR LOGBOOK',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Copy JSON backup',
            onPressed: cars.isEmpty ? null : _copyBackup,
            icon: const Icon(Icons.copy_all_outlined),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        onPressed: () => _openCarEditor(),
        icon: const Icon(Icons.add),
        label: const Text('Add Car'),
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          if (widget.authService.signedIn) {
            await _repo.syncNow();
          } else {
            await _repo.load(autoSync: false);
          }
        },
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            _buildSyncBanner(),
            const SizedBox(height: 12),
            if (widget.authService.signedIn) ...[
              OutlinedButton.icon(
                onPressed: _importing ? null : _importNdrlVehicles,
                icon: const Icon(Icons.download_outlined, color: _gold),
                label: Text(
                  _importing
                      ? 'Importing NDRL Vehicles…'
                      : 'Import My Registered NDRL Vehicles',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (!_repo.loaded)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(child: CircularProgressIndicator(color: _accent)),
              )
            else if (cars.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: _panel,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: Colors.white12),
                ),
                child: const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No Cars in Your Logbook Yet',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Add your race car to log 1/4 or 1/8 mile timeslips with track weather and predict your next run as conditions change.',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              )
            else
              for (final car in cars) _buildCarCard(car),
          ],
        ),
      ),
    );
  }

  Widget _buildCarCard(LogbookCar car) {
    final runs = _repo.runsForCar(car.clientUuid);
    double? bestEt;
    for (final r in runs) {
      final et = r.primaryEt;
      if (et != null && (bestEt == null || et < bestEt)) {
        bestEt = et;
      }
    }
    final meta = <String>[
      if (car.carNumber.isNotEmpty) '#${car.carNumber}',
      if (car.className.isNotEmpty) car.className,
      car.inductionType.label,
      if (car.weightLbs != null) '${car.weightLbs!.round()} lbs',
    ];

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => NdrlLogbookCarScreen(
                repository: _repo,
                weatherService: _weather,
                carUuid: car.clientUuid,
              ),
            ),
          ),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.directions_car_filled_outlined,
                      color: _gold,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        car.name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    PopupMenuButton<String>(
                      color: _panel,
                      iconColor: Colors.white60,
                      onSelected: (v) {
                        if (v == 'edit') _openCarEditor(existing: car);
                        if (v == 'delete') _confirmDeleteCar(car);
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit Car')),
                        PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Delete Car',
                            style: TextStyle(color: Colors.redAccent),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                if (meta.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    meta.join(' • '),
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                ],
                const SizedBox(height: 10),
                Row(
                  children: [
                    _smallPill('${runs.length} Runs', Colors.white70),
                    const SizedBox(width: 8),
                    if (bestEt != null)
                      _smallPill(
                        'Best: ${bestEt.toStringAsFixed(3)}s',
                        _gold,
                      ),
                    const Spacer(),
                    const Icon(Icons.chevron_right, color: Colors.white54),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _smallPill(String label, Color color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: _bg,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white12),
    ),
    child: Text(
      label,
      style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );
}

// =============================================================================
// CAR DETAIL SCREEN: TIMESLIPS + RUN PREDICTOR (DIAL-IN)
// =============================================================================

class NdrlLogbookCarScreen extends StatefulWidget {
  const NdrlLogbookCarScreen({
    super.key,
    required this.repository,
    required this.weatherService,
    required this.carUuid,
  });

  final LogbookRepository repository;
  final PitWeatherService weatherService;
  final String carUuid;

  @override
  State<NdrlLogbookCarScreen> createState() => _NdrlLogbookCarScreenState();
}

class _NdrlLogbookCarScreenState extends State<NdrlLogbookCarScreen> {
  int _tab = 0; // 0 = Timeslips, 1 = Run Predictor

  // Predictor state
  String? _selectedBaselineRunUuid;
  bool _averageMode = false;
  final Set<String> _averagedRunUuids = {};
  final _predTempCtrl = TextEditingController(text: '82');
  final _predRhCtrl = TextEditingController(text: '55');
  final _predBaroCtrl = TextEditingController(text: '29.65');
  final _predElevCtrl = TextEditingController(text: '600');
  final _predWeightCtrl = TextEditingController();
  bool _predStation = true;
  String? _predFetchedLabel;

  @override
  void initState() {
    super.initState();
    widget.repository.addListener(_onRepoChanged);
    _syncDefaultBaseline();
  }

  @override
  void dispose() {
    widget.repository.removeListener(_onRepoChanged);
    _predTempCtrl.dispose();
    _predRhCtrl.dispose();
    _predBaroCtrl.dispose();
    _predElevCtrl.dispose();
    _predWeightCtrl.dispose();
    super.dispose();
  }

  void _onRepoChanged() {
    if (mounted) {
      _syncDefaultBaseline();
      setState(() {});
    }
  }

  LogbookCar? get _car => widget.repository.cars
      .where((c) => c.clientUuid == widget.carUuid)
      .firstOrNull;

  List<LogbookRun> get _runs => widget.repository.runsForCar(widget.carUuid);

  List<LogbookRun> get _predictableRuns =>
      _runs.where((r) => r.primaryEt != null && r.hasWeather).toList();

  void _syncDefaultBaseline() {
    final car = _car;
    if (car != null && _predWeightCtrl.text.isEmpty && car.weightLbs != null) {
      _predWeightCtrl.text = car.weightLbs!.round().toString();
    }
    final eligible = _predictableRuns;
    if (eligible.isEmpty) {
      _selectedBaselineRunUuid = null;
      return;
    }
    if (_selectedBaselineRunUuid == null ||
        !eligible.any((r) => r.clientUuid == _selectedBaselineRunUuid)) {
      _selectedBaselineRunUuid = eligible.first.clientUuid;
    }
  }

  Future<void> _openRunEditor({LogbookRun? existing}) async {
    final car = _car;
    if (car == null) return;
    final saved = await showModalBottomSheet<LogbookRun>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _RunEditorSheet(
        car: car,
        existing: existing,
        weatherService: widget.weatherService,
      ),
    );
    if (saved != null) {
      await widget.repository.saveRun(saved);
    }
  }

  Future<void> _fetchPredictorWeather() async {
    final snap = await showLiveWeatherFetchSheet(
      context,
      weatherService: widget.weatherService,
    );
    if (snap == null || !mounted) return;
    setState(() {
      _predTempCtrl.text = snap.reading.tempF.toStringAsFixed(1);
      _predRhCtrl.text = snap.reading.humidityPct.toStringAsFixed(0);
      _predBaroCtrl.text = snap.reading.baroInHg.toStringAsFixed(2);
      _predElevCtrl.text = snap.reading.elevationFt.round().toString();
      _predStation = snap.reading.baroIsStation;
      _predFetchedLabel = snap.locationLabel;
    });
  }

  void _jumpToPredict(LogbookRun run) {
    setState(() {
      _averageMode = false;
      _selectedBaselineRunUuid = run.clientUuid;
      if (run.elevationFt != null) {
        _predElevCtrl.text = '${run.elevationFt}';
      }
      if (run.weightLbs != null) {
        _predWeightCtrl.text = run.weightLbs!.round().toString();
      }
      _tab = 1;
    });
  }

  String _shortDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final m = dt.minute.toString().padLeft(2, '0');
    final ap = dt.hour >= 12 ? 'PM' : 'AM';
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year} • $h:$m $ap';
  }

  Widget _buildTimeslipsTab(LogbookCar car) {
    final runs = _runs;
    if (runs.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'No Timeslips Logged Yet',
              style: TextStyle(
                color: Colors.white,
                fontSize: 17,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Log a 1/4 or 1/8 mile pass with weather conditions to unlock the Run / Dial-In Predictor for this car.',
              style: TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _accent),
              onPressed: () => _openRunEditor(),
              icon: const Icon(Icons.add),
              label: const Text('Log First Timeslip'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        for (final run in runs) _buildRunCard(run),
      ],
    );
  }

  Widget _buildRunCard(LogbookRun run) {
    final et = run.primaryEt;
    final mph = run.primaryMph;
    final splits = <String>[
      if (run.rt != null) 'RT ${run.rt!.toStringAsFixed(3)}',
      if (run.et60 != null) '60\' ${run.et60!.toStringAsFixed(3)}',
      if (run.et330 != null) '330\' ${run.et330!.toStringAsFixed(3)}',
      if (run.distance == RaceDistance.quarter && run.et660 != null)
        '1/8 ${run.et660!.toStringAsFixed(3)}',
      if (run.dialIn != null) 'Dial ${run.dialIn!.toStringAsFixed(2)}',
    ];

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  run.distance.label.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  run.trackName.isNotEmpty
                      ? run.trackName
                      : _shortDate(run.runAtIso),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (run.densityAltitudeFt != null)
                Text(
                  'DA ${run.densityAltitudeFt} ft',
                  style: const TextStyle(
                    color: _gold,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                et != null ? et.toStringAsFixed(3) : '—',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (mph != null) ...[
                const SizedBox(width: 8),
                Text(
                  '@ ${mph.toStringAsFixed(2)} mph',
                  style: const TextStyle(
                    color: _gold,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ],
          ),
          if (splits.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              splits.join('  •  '),
              style: const TextStyle(color: Colors.white60, fontSize: 12),
            ),
          ],
          if (run.hasWeather) ...[
            const SizedBox(height: 4),
            Text(
              '${run.tempF!.toStringAsFixed(1)}°F • ${run.humidityPct!.toStringAsFixed(0)}% RH • ${run.baroInHg!.toStringAsFixed(2)} inHg',
              style: const TextStyle(color: Colors.white54, fontSize: 11),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            children: [
              if (run.primaryEt != null && run.hasWeather)
                FilledButton.tonalIcon(
                  onPressed: () => _jumpToPredict(run),
                  icon: const Icon(Icons.auto_graph, size: 16),
                  label: const Text('Predict From Run'),
                ),
              const Spacer(),
              IconButton(
                tooltip: 'Edit run',
                onPressed: () => _openRunEditor(existing: run),
                icon: const Icon(Icons.edit_outlined, color: Colors.white70),
              ),
              IconButton(
                tooltip: 'Delete run',
                onPressed: () => widget.repository.deleteRun(run.clientUuid),
                icon: const Icon(
                  Icons.delete_outline,
                  color: Colors.redAccent,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPredictorTab(LogbookCar car) {
    final eligible = _predictableRuns;
    if (eligible.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: const Text(
          'Log at least one timeslip with an ET and Weather readings (Temp, Humidity, Barometer) on the Timeslips tab to predict your next run.',
          style: TextStyle(color: Colors.white70),
        ),
      );
    }

    // Build effective baseline from either single run or averaged runs
    double? baseEt;
    double? baseMph;
    RaceDistance baseDist = car.defaultDistance;
    WeatherReading? baseWeather;
    double? baseWeight = car.weightLbs;

    if (!_averageMode) {
      final run = eligible.firstWhere(
        (r) => r.clientUuid == _selectedBaselineRunUuid,
        orElse: () => eligible.first,
      );
      baseEt = run.primaryEt;
      baseMph = run.primaryMph;
      baseDist = run.distance;
      baseWeather = run.weatherReading;
      baseWeight = run.weightLbs ?? car.weightLbs;
    } else {
      final chosen = eligible
          .where((r) => _averagedRunUuids.contains(r.clientUuid))
          .toList();
      final list = chosen.isEmpty ? [eligible.first] : chosen;
      baseDist = list.first.distance;
      final sameDist = list.where((r) => r.distance == baseDist).toList();
      baseEt =
          sameDist.map((r) => r.primaryEt!).reduce((a, b) => a + b) /
          sameDist.length;
      final mphs = sameDist
          .where((r) => r.primaryMph != null)
          .map((r) => r.primaryMph!)
          .toList();
      if (mphs.isNotEmpty) {
        baseMph = mphs.reduce((a, b) => a + b) / mphs.length;
      }
      // Average station-pressure weather across selected runs
      double sumT = 0, sumRh = 0, sumBaro = 0, sumElev = 0;
      for (final r in sameDist) {
        final atmo = computeAtmosphere(r.weatherReading!);
        sumT += r.tempF!;
        sumRh += r.humidityPct!;
        sumBaro += atmo.stationPressureInHg;
        sumElev += (r.elevationFt ?? 0).toDouble();
      }
      final n = sameDist.length;
      baseWeather = WeatherReading(
        tempF: sumT / n,
        humidityPct: sumRh / n,
        baroInHg: sumBaro / n,
        baroIsStation: true,
        elevationFt: sumElev / n,
      );
    }

    final currTemp = double.tryParse(_predTempCtrl.text.trim());
    final currRh = double.tryParse(_predRhCtrl.text.trim());
    final currBaro = double.tryParse(_predBaroCtrl.text.trim());
    final currElev = double.tryParse(_predElevCtrl.text.trim()) ?? 0;
    final currWeight = double.tryParse(_predWeightCtrl.text.trim());

    RunPredictionResult? pred;
    if (baseEt != null &&
        baseWeather != null &&
        currTemp != null &&
        currRh != null &&
        currBaro != null) {
      pred = predictRunFromBaseline(
        baseEt: baseEt,
        baseMph: baseMph,
        distance: baseDist,
        baseWeather: baseWeather,
        currentWeather: WeatherReading(
          tempF: currTemp,
          humidityPct: currRh,
          baroInHg: currBaro,
          baroIsStation: _predStation,
          elevationFt: currElev,
        ),
        baseWeightLbs: baseWeight,
        currentWeightLbs: currWeight ?? baseWeight,
        induction: car.inductionType,
        customDaFactorSecPer1k: car.customDaFactor,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Baseline Selector Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'BASELINE RUN',
                      style: TextStyle(
                        color: _gold,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  if (eligible.length > 1)
                    ChoiceChip(
                      label: const Text('Average Runs'),
                      selected: _averageMode,
                      onSelected: (v) => setState(() {
                        _averageMode = v;
                        if (v && _averagedRunUuids.isEmpty) {
                          _averagedRunUuids.addAll(
                            eligible.take(3).map((r) => r.clientUuid),
                          );
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              if (!_averageMode)
                DropdownButtonFormField<String>(
                  key: ValueKey(_selectedBaselineRunUuid),
                  initialValue: _selectedBaselineRunUuid,
                  isExpanded: true,
                  dropdownColor: _panel,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    filled: true,
                    fillColor: _bg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  items: eligible
                      .map(
                        (r) => DropdownMenuItem<String>(
                          value: r.clientUuid,
                          child: Text(
                            '${r.primaryEt!.toStringAsFixed(3)}s (${r.distance.label}) • DA ${r.densityAltitudeFt ?? '—'} ft${r.trackName.isNotEmpty ? ' • ${r.trackName}' : ''}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) =>
                      setState(() => _selectedBaselineRunUuid = v),
                )
              else
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final r in eligible)
                      FilterChip(
                        label: Text(
                          '${r.primaryEt!.toStringAsFixed(3)}s (DA ${r.densityAltitudeFt ?? '—'})',
                        ),
                        selected: _averagedRunUuids.contains(r.clientUuid),
                        onSelected: (sel) => setState(() {
                          if (sel) {
                            _averagedRunUuids.add(r.clientUuid);
                          } else if (_averagedRunUuids.length > 1) {
                            _averagedRunUuids.remove(r.clientUuid);
                          }
                        }),
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Current Track Weather Input Card
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'CURRENT WEATHER',
                      style: TextStyle(
                        color: _gold,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _fetchPredictorWeather,
                    icon: const Icon(Icons.cloud_download_outlined, size: 18),
                    label: const Text('Live Weather'),
                  ),
                ],
              ),
              if (_predFetchedLabel != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    'Loaded live weather: $_predFetchedLabel',
                    style: const TextStyle(
                      color: Colors.greenAccent,
                      fontSize: 12,
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(child: _pField(_predTempCtrl, 'Temp °F')),
                  const SizedBox(width: 8),
                  Expanded(child: _pField(_predRhCtrl, 'Humidity %')),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(child: _pField(_predBaroCtrl, 'Baro inHg')),
                  const SizedBox(width: 8),
                  Expanded(child: _pField(_predElevCtrl, 'Elevation ft')),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _pField(
                      _predWeightCtrl,
                      'Current Weight (lbs, opt)',
                    ),
                  ),
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(_predStation ? 'Station' : 'Altimeter'),
                    selected: true,
                    onSelected: (_) =>
                        setState(() => _predStation = !_predStation),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Big Prediction Readout Card
        if (pred != null)
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2B0C13), Color(0xFF101525)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _gold.withValues(alpha: 0.7)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'PREDICTED ${pred.distance.label.toUpperCase()} RUN',
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 12,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.4,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      pred.usedCustomDaFactor
                          ? 'Custom DA Factor'
                          : pred.induction.label,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      pred.predictedEt.toStringAsFixed(3),
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 40,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'sec',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 16,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: _bg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${pred.etDelta >= 0 ? '+' : ''}${pred.etDelta.toStringAsFixed(3)} s',
                        style: TextStyle(
                          color: pred.etDelta <= 0
                              ? Colors.greenAccent
                              : Colors.orangeAccent,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (pred.predictedMph != null)
                  Text(
                    'Predicted MPH: ${pred.predictedMph!.toStringAsFixed(2)} mph (${pred.mphDelta! >= 0 ? '+' : ''}${pred.mphDelta!.toStringAsFixed(2)})',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                const SizedBox(height: 8),
                Text(
                  'DA Shift: ${pred.baseAtmosphere.densityAltitudeFt.round()} ft → ${pred.currentAtmosphere.densityAltitudeFt.round()} ft (${pred.daDeltaFt >= 0 ? '+' : ''}${pred.daDeltaFt.round()} ft)',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
                const SizedBox(height: 4),
                Text(
                  pred.estimatedBaseWhp != null &&
                          pred.estimatedCurrentWhp != null
                      ? 'Est. Power Shift: ${pred.estimatedBaseWhp!.round()} → ${pred.estimatedCurrentWhp!.round()} WHP (${pred.hpDeltaPct >= 0 ? '+' : ''}${pred.hpDeltaPct.toStringAsFixed(1)}%)'
                      : 'Est. HP Change: ${pred.hpDeltaPct >= 0 ? '+' : ''}${pred.hpDeltaPct.toStringAsFixed(1)}%',
                  style: const TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _pField(TextEditingController c, String label) => TextField(
    controller: c,
    keyboardType: const TextInputType.numberWithOptions(
      decimal: true,
      signed: true,
    ),
    style: const TextStyle(color: Colors.white),
    decoration: InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
      filled: true,
      fillColor: _bg,
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
    ),
    onChanged: (_) => setState(() {}),
  );

  @override
  Widget build(BuildContext context) {
    final car = _car;
    if (car == null) {
      return Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(backgroundColor: _bg),
        body: const Center(
          child: Text('Car not found.', style: TextStyle(color: Colors.white70)),
        ),
      );
    }

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: Text(
          car.name,
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        backgroundColor: _bg,
        foregroundColor: Colors.white,
      ),
      floatingActionButton: _tab == 0
          ? FloatingActionButton.extended(
              backgroundColor: _accent,
              foregroundColor: Colors.white,
              onPressed: () => _openRunEditor(),
              icon: const Icon(Icons.add),
              label: const Text('Log Timeslip'),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [
          SegmentedButton<int>(
            segments: [
              ButtonSegment<int>(
                value: 0,
                label: Text('Timeslips (${_runs.length})'),
                icon: const Icon(Icons.receipt_long_outlined),
              ),
              const ButtonSegment<int>(
                value: 1,
                label: Text('Run Predictor'),
                icon: Icon(Icons.auto_graph),
              ),
            ],
            selected: {_tab},
            onSelectionChanged: (s) => setState(() => _tab = s.first),
          ),
          const SizedBox(height: 16),
          if (_tab == 0) _buildTimeslipsTab(car) else _buildPredictorTab(car),
        ],
      ),
    );
  }
}

// =============================================================================
// CAR EDITOR MODAL SHEET
// =============================================================================

class _CarEditorSheet extends StatefulWidget {
  const _CarEditorSheet({this.existing});
  final LogbookCar? existing;

  @override
  State<_CarEditorSheet> createState() => _CarEditorSheetState();
}

class _CarEditorSheetState extends State<_CarEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _numCtrl;
  late final TextEditingController _classCtrl;
  late final TextEditingController _weightCtrl;
  late final TextEditingController _daFactorCtrl;
  late InductionType _induction;
  late RaceDistance _distance;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _numCtrl = TextEditingController(text: e?.carNumber ?? '');
    _classCtrl = TextEditingController(text: e?.className ?? '');
    _weightCtrl = TextEditingController(
      text: e?.weightLbs != null ? e!.weightLbs!.round().toString() : '',
    );
    _daFactorCtrl = TextEditingController(
      text: e?.customDaFactor != null
          ? e!.customDaFactor!.toStringAsFixed(3)
          : '',
    );
    _induction = e?.inductionType ?? InductionType.na;
    _distance = e?.defaultDistance ?? RaceDistance.quarter;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _numCtrl.dispose();
    _classCtrl.dispose();
    _weightCtrl.dispose();
    _daFactorCtrl.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final weight = double.tryParse(_weightCtrl.text.trim());
    final daFactor = double.tryParse(_daFactorCtrl.text.trim());
    final car = widget.existing != null
        ? widget.existing!.copyWith(
            name: _nameCtrl.text.trim(),
            carNumber: _numCtrl.text.trim(),
            className: _classCtrl.text.trim(),
            weightLbs: weight,
            clearWeight: weight == null,
            inductionType: _induction,
            defaultDistance: _distance,
            customDaFactor: daFactor,
            clearCustomDaFactor: daFactor == null,
            updatedAtMs: nowMs,
            dirty: true,
          )
        : LogbookCar(
            clientUuid: generateLogbookUuid(),
            name: _nameCtrl.text.trim(),
            carNumber: _numCtrl.text.trim(),
            className: _classCtrl.text.trim(),
            weightLbs: weight,
            inductionType: _induction,
            defaultDistance: _distance,
            customDaFactor: daFactor,
            updatedAtMs: nowMs,
            dirty: true,
          );
    Navigator.of(context).pop(car);
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 20,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'ADD RACE CAR' : 'EDIT RACE CAR',
                style: const TextStyle(
                  color: _gold,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.2,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Car Name *',
                  hintText: 'e.g., 1965 Chevy II Nova',
                  filled: true,
                  fillColor: _bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'Enter a car name' : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _numCtrl,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Car #',
                        filled: true,
                        fillColor: _bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      controller: _weightCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Race Weight (lbs)',
                        filled: true,
                        fillColor: _bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _classCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Class (optional)',
                  filled: true,
                  fillColor: _bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<InductionType>(
                key: ValueKey(_induction),
                initialValue: _induction,
                isExpanded: true,
                dropdownColor: _panel,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Induction Type',
                  filled: true,
                  fillColor: _bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: InductionType.values
                    .map(
                      (t) => DropdownMenuItem(value: t, child: Text(t.label)),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _induction = v);
                },
              ),
              const SizedBox(height: 10),
              SegmentedButton<RaceDistance>(
                segments: const [
                  ButtonSegment(
                    value: RaceDistance.quarter,
                    label: Text('Default 1/4 Mile'),
                  ),
                  ButtonSegment(
                    value: RaceDistance.eighth,
                    label: Text('Default 1/8 Mile'),
                  ),
                ],
                selected: {_distance},
                onSelectionChanged: (s) => setState(() => _distance = s.first),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _daFactorCtrl,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'Custom DA Factor (sec per 1,000 ft, optional)',
                  hintText: 'Leave blank to use HP physics model',
                  filled: true,
                  fillColor: _bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _accent,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                onPressed: _save,
                child: const Text('Save Car'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// =============================================================================
// TIMESLIP + WEATHER EDITOR MODAL SHEET
// =============================================================================

class _RunEditorSheet extends StatefulWidget {
  const _RunEditorSheet({
    required this.car,
    required this.weatherService,
    this.existing,
  });

  final LogbookCar car;
  final PitWeatherService weatherService;
  final LogbookRun? existing;

  @override
  State<_RunEditorSheet> createState() => _RunEditorSheetState();
}

class _RunEditorSheetState extends State<_RunEditorSheet> {
  late RaceDistance _distance;
  late bool _baroStation;
  late final TextEditingController _trackCtrl;
  late final TextEditingController _laneCtrl;
  late final TextEditingController _dialCtrl;
  late final TextEditingController _rtCtrl;
  late final TextEditingController _et60Ctrl;
  late final TextEditingController _et330Ctrl;
  late final TextEditingController _et660Ctrl;
  late final TextEditingController _mph660Ctrl;
  late final TextEditingController _et1000Ctrl;
  late final TextEditingController _et1320Ctrl;
  late final TextEditingController _mph1320Ctrl;
  late final TextEditingController _weightCtrl;
  late final TextEditingController _tempCtrl;
  late final TextEditingController _rhCtrl;
  late final TextEditingController _baroCtrl;
  late final TextEditingController _elevCtrl;
  late final TextEditingController _notesCtrl;
  String? _error;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _distance = e?.distance ?? widget.car.defaultDistance;
    _baroStation = e?.baroIsStation ?? true;
    _trackCtrl = TextEditingController(text: e?.trackName ?? '');
    _laneCtrl = TextEditingController(text: e?.lane ?? '');
    _dialCtrl = TextEditingController(text: _fmt(e?.dialIn));
    _rtCtrl = TextEditingController(text: _fmt(e?.rt));
    _et60Ctrl = TextEditingController(text: _fmt(e?.et60));
    _et330Ctrl = TextEditingController(text: _fmt(e?.et330));
    _et660Ctrl = TextEditingController(text: _fmt(e?.et660));
    _mph660Ctrl = TextEditingController(text: _fmt(e?.mph660));
    _et1000Ctrl = TextEditingController(text: _fmt(e?.et1000));
    _et1320Ctrl = TextEditingController(text: _fmt(e?.et1320));
    _mph1320Ctrl = TextEditingController(text: _fmt(e?.mph1320));
    _weightCtrl = TextEditingController(
      text: _fmt(e?.weightLbs ?? widget.car.weightLbs),
    );
    _tempCtrl = TextEditingController(text: _fmt(e?.tempF));
    _rhCtrl = TextEditingController(text: _fmt(e?.humidityPct));
    _baroCtrl = TextEditingController(text: _fmt(e?.baroInHg));
    _elevCtrl = TextEditingController(
      text: e?.elevationFt != null ? '${e!.elevationFt}' : '',
    );
    _notesCtrl = TextEditingController(text: e?.notes ?? '');
  }

  String _fmt(double? v) => v == null ? '' : v.toString();

  @override
  void dispose() {
    for (final c in [
      _trackCtrl,
      _laneCtrl,
      _dialCtrl,
      _rtCtrl,
      _et60Ctrl,
      _et330Ctrl,
      _et660Ctrl,
      _mph660Ctrl,
      _et1000Ctrl,
      _et1320Ctrl,
      _mph1320Ctrl,
      _weightCtrl,
      _tempCtrl,
      _rhCtrl,
      _baroCtrl,
      _elevCtrl,
      _notesCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  double? _d(TextEditingController c) => double.tryParse(c.text.trim());

  Future<void> _fetchLive() async {
    final snap = await showLiveWeatherFetchSheet(
      context,
      weatherService: widget.weatherService,
    );
    if (snap == null || !mounted) return;
    setState(() {
      _tempCtrl.text = snap.reading.tempF.toStringAsFixed(1);
      _rhCtrl.text = snap.reading.humidityPct.toStringAsFixed(0);
      _baroCtrl.text = snap.reading.baroInHg.toStringAsFixed(2);
      _elevCtrl.text = snap.reading.elevationFt.round().toString();
      _baroStation = snap.reading.baroIsStation;
      if (_trackCtrl.text.trim().isEmpty) {
        _trackCtrl.text = snap.locationLabel;
      }
    });
  }

  void _save() {
    final et1320 = _d(_et1320Ctrl);
    final et660 = _d(_et660Ctrl);
    if (_distance == RaceDistance.quarter && et1320 == null) {
      setState(() => _error = 'Enter your 1/4 Mile ET.');
      return;
    }
    if (_distance == RaceDistance.eighth && et660 == null) {
      setState(() => _error = 'Enter your 1/8 Mile ET.');
      return;
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final run = LogbookRun(
      clientUuid: widget.existing?.clientUuid ?? generateLogbookUuid(),
      carClientUuid: widget.car.clientUuid,
      runAtIso: widget.existing?.runAtIso ?? DateTime.now().toIso8601String(),
      trackName: _trackCtrl.text.trim(),
      distance: _distance,
      lane: _laneCtrl.text.trim(),
      dialIn: _d(_dialCtrl),
      rt: _d(_rtCtrl),
      et60: _d(_et60Ctrl),
      et330: _d(_et330Ctrl),
      et660: et660,
      mph660: _d(_mph660Ctrl),
      et1000: _d(_et1000Ctrl),
      et1320: et1320,
      mph1320: _d(_mph1320Ctrl),
      weightLbs: _d(_weightCtrl),
      tempF: _d(_tempCtrl),
      humidityPct: _d(_rhCtrl),
      baroInHg: _d(_baroCtrl),
      baroIsStation: _baroStation,
      elevationFt: int.tryParse(_elevCtrl.text.trim()),
      notes: _notesCtrl.text.trim(),
      updatedAtMs: nowMs,
      dirty: true,
    );
    Navigator.of(context).pop(run);
  }

  Widget _f(TextEditingController c, String label, {bool numeric = true}) =>
      TextField(
        controller: c,
        keyboardType: numeric
            ? const TextInputType.numberWithOptions(decimal: true, signed: true)
            : TextInputType.text,
        style: const TextStyle(color: Colors.white),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: Colors.white60, fontSize: 12),
          filled: true,
          fillColor: _bg,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 10,
            vertical: 10,
          ),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        ),
        onChanged: (_) => setState(() => _error = null),
      );

  @override
  Widget build(BuildContext context) {
    final t = _d(_tempCtrl);
    final rh = _d(_rhCtrl);
    final baro = _d(_baroCtrl);
    final elev = _d(_elevCtrl) ?? 0;
    final previewAtmo = (t != null && rh != null && baro != null)
        ? computeAtmosphere(
            WeatherReading(
              tempF: t,
              humidityPct: rh,
              baroInHg: baro,
              baroIsStation: _baroStation,
              elevationFt: elev,
            ),
          )
        : null;

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.84,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  widget.existing == null ? 'LOG TIMESLIP' : 'EDIT TIMESLIP',
                  style: const TextStyle(
                    color: _gold,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.2,
                  ),
                ),
                const Spacer(),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white70),
                ),
              ],
            ),
            Expanded(
              child: ListView(
                children: [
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
                    selected: {_distance},
                    onSelectionChanged: (s) =>
                        setState(() => _distance = s.first),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        flex: 2,
                        child: _f(_trackCtrl, 'Track Name', numeric: false),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: _f(_laneCtrl, 'Lane (L/R)', numeric: false)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _f(_dialCtrl, 'Dial-In')),
                      const SizedBox(width: 8),
                      Expanded(child: _f(_rtCtrl, 'Reaction Time')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _f(_et60Ctrl, '60\' ET')),
                      const SizedBox(width: 8),
                      Expanded(child: _f(_et330Ctrl, '330\' ET')),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: _f(
                          _et660Ctrl,
                          _distance == RaceDistance.eighth
                              ? '1/8 Mile ET *'
                              : '1/8 Mile ET',
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: _f(_mph660Ctrl, '1/8 Mile MPH')),
                    ],
                  ),
                  if (_distance == RaceDistance.quarter) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: _f(_et1000Ctrl, '1000\' ET')),
                        const SizedBox(width: 8),
                        Expanded(child: _f(_weightCtrl, 'Weight (lbs)')),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: _f(_et1320Ctrl, '1/4 Mile ET *')),
                        const SizedBox(width: 8),
                        Expanded(child: _f(_mph1320Ctrl, '1/4 Mile MPH')),
                      ],
                    ),
                  ] else ...[
                    const SizedBox(height: 10),
                    _f(_weightCtrl, 'Race Weight (lbs)'),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'WEATHER AT RUN TIME',
                          style: TextStyle(
                            color: _gold,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.2,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _fetchLive,
                        icon: const Icon(
                          Icons.cloud_download_outlined,
                          size: 18,
                        ),
                        label: const Text('Live Weather'),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Expanded(child: _f(_tempCtrl, 'Temp °F')),
                      const SizedBox(width: 8),
                      Expanded(child: _f(_rhCtrl, 'Humidity %')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(child: _f(_baroCtrl, 'Baro inHg')),
                      const SizedBox(width: 8),
                      Expanded(child: _f(_elevCtrl, 'Elevation ft')),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ChoiceChip(
                        label: Text(
                          _baroStation ? 'Station Pressure' : 'Altimeter Pressure',
                        ),
                        selected: true,
                        onSelected: (_) =>
                            setState(() => _baroStation = !_baroStation),
                      ),
                      if (previewAtmo != null)
                        Text(
                          'DA: ${previewAtmo.densityAltitudeFt.round()} ft',
                          style: const TextStyle(
                            color: _gold,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _f(_notesCtrl, 'Notes (tire pressure, jetting, shift RPM…)', numeric: false),
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _error!,
                      style: const TextStyle(color: Colors.orangeAccent),
                    ),
                  ],
                  const SizedBox(height: 14),
                ],
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: _accent,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              onPressed: _save,
              child: const Text('Save Timeslip'),
            ),
          ],
        ),
      ),
    );
  }
}
