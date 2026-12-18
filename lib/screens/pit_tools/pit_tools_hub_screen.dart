import 'package:flutter/material.dart';

import '../../features/pit_tools/logbook_repository.dart';
import '../../features/pit_tools/weather_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/sponsor_ad_widget.dart';
import 'calculators_screen.dart';
import 'logbook_screen.dart';

const _bg = Color(0xFF080A12);
const _panel = Color(0xFF101525);
const _accent = Color(0xFFC52A35);
const _gold = Color(0xFFD1AC67);

class NdrlPitToolsHubScreen extends StatefulWidget {
  const NdrlPitToolsHubScreen({
    super.key,
    required this.authService,
    this.repository,
    this.weatherService,
    this.showSponsorAd = true,
  });

  final AuthService authService;
  final LogbookRepository? repository;
  final PitWeatherService? weatherService;
  final bool showSponsorAd;

  @override
  State<NdrlPitToolsHubScreen> createState() => _NdrlPitToolsHubScreenState();
}

class _NdrlPitToolsHubScreenState extends State<NdrlPitToolsHubScreen> {
  late final LogbookRepository _repo;
  late final bool _ownsRepo;
  late final PitWeatherService _weather;
  late final bool _ownsWeather;

  @override
  void initState() {
    super.initState();
    _ownsRepo = widget.repository == null;
    _repo =
        widget.repository ?? LogbookRepository(authService: widget.authService);
    _ownsWeather = widget.weatherService == null;
    _weather = widget.weatherService ?? PitWeatherService();
    _repo.addListener(_changed);
    if (!_repo.loaded) {
      _repo.load();
    }
  }

  @override
  void dispose() {
    _repo.removeListener(_changed);
    if (_ownsRepo) _repo.dispose();
    if (_ownsWeather) _weather.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _openCalc(PitCalculatorType type) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NdrlPitCalculatorsScreen(
          initialCalculator: type,
          weatherService: _weather,
        ),
      ),
    );
  }

  void _openLogbook() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NdrlLogbookScreen(
          authService: widget.authService,
          repository: _repo,
          weatherService: _weather,
        ),
      ),
    );
  }

  Widget _tile({
    required String title,
    required String subtitle,
    required IconData icon,
    required VoidCallback onTap,
    bool highlight = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: _panel,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: highlight ? _gold.withValues(alpha: 0.55) : Colors.white12,
            ),
          ),
          child: Row(
            children: [
              Icon(icon, color: _gold, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.white54),
            ],
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final carCount = _repo.cars.length;
    final runCount = _repo.totalActiveRuns;
    final logbookSub = carCount > 0
        ? '$carCount car${carCount == 1 ? '' : 's'} • $runCount timeslip${runCount == 1 ? '' : 's'} • Offline-ready & cloud synced'
        : 'Log 1/4 & 1/8 timeslips with weather and predict runs';

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        title: const Text(
          'PIT TOOLS & LOGBOOK',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
        backgroundColor: _bg,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2B0C13), Color(0xFF101525)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _accent.withValues(alpha: 0.6)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TRACKSIDE PERFORMANCE',
                  style: TextStyle(
                    color: _gold,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.8,
                  ),
                ),
                SizedBox(height: 8),
                Text(
                  'Calculators, Weather & Car Logbook',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                SizedBox(height: 6),
                Text(
                  'Works 100% offline in the pits. Track your passes, calculate HP & Density Altitude, and predict your dial-in as weather shifts.',
                  style: TextStyle(color: Colors.white70, fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'LOGBOOK & RUN PREDICTOR',
            style: TextStyle(
              color: _gold,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          _tile(
            title: 'Car Logbook & Dial-In Predictor',
            subtitle: logbookSub,
            icon: Icons.menu_book_outlined,
            highlight: true,
            onTap: _openLogbook,
          ),
          const SizedBox(height: 18),
          const Text(
            'DRAG RACING CALCULATORS',
            style: TextStyle(
              color: _gold,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
            ),
          ),
          const SizedBox(height: 10),
          _tile(
            title: 'HP Calculator (ET & MPH)',
            subtitle: '1/4 & 1/8 mile wheel & crank horsepower from weight, ET & MPH',
            icon: Icons.speed,
            onTap: () => _openCalc(PitCalculatorType.hp),
          ),
          _tile(
            title: 'Weather / DA & HP Adjustment',
            subtitle: 'Density Altitude, Water Grains, SAE CF & weather HP gain/loss',
            icon: Icons.thermostat,
            onTap: () => _openCalc(PitCalculatorType.weather),
          ),
          _tile(
            title: '1/8 & 1/4 Mile Converter',
            subtitle: 'Estimate 1/4-mile times from 1/8-mile passes or vice versa',
            icon: Icons.swap_horiz,
            onTap: () => _openCalc(PitCalculatorType.converter),
          ),
          _tile(
            title: 'Weight Change → ET & MPH',
            subtitle: 'Estimate ET and trap speed shift from adding or cutting weight',
            icon: Icons.scale_outlined,
            onTap: () => _openCalc(PitCalculatorType.weight),
          ),
          _tile(
            title: 'Gear / RPM / Tire / MPH',
            subtitle: 'Solve trap RPM, MPH, gear ratio, or tire diameter with slip',
            icon: Icons.settings_outlined,
            onTap: () => _openCalc(PitCalculatorType.gear),
          ),
          if (widget.showSponsorAd) ...[
            const SizedBox(height: 14),
            const NdrlSponsorAdWidget(
              placement: 'home_featured',
              heading: 'NDRL PIT TOOLS SPONSORS',
            ),
          ],
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}
