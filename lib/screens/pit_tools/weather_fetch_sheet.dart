import 'package:flutter/material.dart';

import '../../features/pit_tools/logbook_models.dart';
import '../../features/pit_tools/weather_service.dart';

const _bg = Color(0xFF080A12);
const _panel = Color(0xFF101525);
const _accent = Color(0xFFC52A35);
const _gold = Color(0xFFD1AC67);

/// Opens a modal bottom sheet allowing 1-tap Live Weather lookup via an NDRL Track preset
/// or any typed US ZIP code / City, State.
Future<LiveWeatherSnapshot?> showLiveWeatherFetchSheet(
  BuildContext context, {
  required PitWeatherService weatherService,
  String initialQuery = '',
}) {
  return showModalBottomSheet<LiveWeatherSnapshot>(
    context: context,
    isScrollControlled: true,
    backgroundColor: _panel,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => _LiveWeatherFetchSheet(
      weatherService: weatherService,
      initialQuery: initialQuery,
    ),
  );
}

class _LiveWeatherFetchSheet extends StatefulWidget {
  const _LiveWeatherFetchSheet({
    required this.weatherService,
    required this.initialQuery,
  });

  final PitWeatherService weatherService;
  final String initialQuery;

  @override
  State<_LiveWeatherFetchSheet> createState() => _LiveWeatherFetchSheetState();
}

class _LiveWeatherFetchSheetState extends State<_LiveWeatherFetchSheet> {
  late final TextEditingController _queryCtrl;
  List<TrackPreset> _tracks = const [];
  bool _loadingTracks = true;
  bool _fetching = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _queryCtrl = TextEditingController(text: widget.initialQuery);
    _loadTracks();
  }

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadTracks() async {
    final tracks = await widget.weatherService.loadNdrlTracks();
    if (!mounted) return;
    setState(() {
      _tracks = tracks;
      _loadingTracks = false;
    });
  }

  Future<void> _fetch(String query, {int? overrideElevationFt}) async {
    setState(() {
      _fetching = true;
      _error = null;
    });
    try {
      final snap = await widget.weatherService.fetchLiveWeatherByQuery(
        query,
        overrideElevationFt: overrideElevationFt,
      );
      if (!mounted) return;
      Navigator.of(context).pop(snap);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _fetching = false;
        _error = e.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 18,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.68,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.cloud_download_outlined, color: _gold),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'FETCH LIVE TRACK WEATHER',
                    style: TextStyle(
                      color: _gold,
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white70),
                ),
              ],
            ),
            const Text(
              'Enter a 5-digit US ZIP code or city, or tap an NDRL track below to auto-fill Temp, Humidity, Station Barometer, and Elevation.',
              style: TextStyle(color: Colors.white60, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _queryCtrl,
                    style: const TextStyle(color: Colors.white),
                    decoration: InputDecoration(
                      filled: true,
                      fillColor: _bg,
                      hintText: 'ZIP (e.g., 46112) or City, State',
                      hintStyle: const TextStyle(color: Colors.white54),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                    onSubmitted: (v) {
                      if (!_fetching && v.trim().isNotEmpty) _fetch(v);
                    },
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _accent,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 14,
                    ),
                  ),
                  onPressed: _fetching
                      ? null
                      : () => _fetch(_queryCtrl.text),
                  child: _fetching
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text('Fetch'),
                ),
              ],
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: const TextStyle(color: Colors.orangeAccent, fontSize: 12),
              ),
            ],
            const SizedBox(height: 16),
            const Text(
              'NDRL TRACK PRESETS',
              style: TextStyle(
                color: _gold,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.2,
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: _loadingTracks
                  ? const Center(
                      child: CircularProgressIndicator(color: _accent),
                    )
                  : _tracks.isEmpty
                  ? const Center(
                      child: Text(
                        'No NDRL tracks cached yet. Enter any US ZIP or city above.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Colors.white54, fontSize: 12),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _tracks.length,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: Colors.white10),
                      itemBuilder: (_, idx) {
                        final t = _tracks[idx];
                        final subParts = <String>[
                          if (t.locationLabel.isNotEmpty) t.locationLabel,
                          if (t.elevationFt != null) '${t.elevationFt} ft elev',
                          if (t.zipCode.isNotEmpty) t.zipCode,
                        ];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                          ),
                          title: Text(
                            t.name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: subParts.isNotEmpty
                              ? Text(
                                  subParts.join(' • '),
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                )
                              : null,
                          trailing: const Icon(
                            Icons.cloud_outlined,
                            color: _gold,
                          ),
                          enabled: !_fetching && t.weatherLookupQuery.isNotEmpty,
                          onTap: () => _fetch(
                            t.weatherLookupQuery,
                            overrideElevationFt: t.elevationFt,
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
