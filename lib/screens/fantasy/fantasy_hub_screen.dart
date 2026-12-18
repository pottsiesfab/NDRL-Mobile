import 'package:flutter/material.dart';

import '../../widgets/sponsor_ad_widget.dart';

import '../../models/champion_picks_models.dart';
import '../../services/champion_picks_service.dart';
import '../../services/fantasy_service.dart';
import '../../services/auth_service.dart';
import 'fantasy_champion_picks_screen.dart';
import 'fantasy_my_team_screen.dart';
import 'fantasy_driver_research_screen.dart';
import 'fantasy_roster_screen.dart';
import 'fantasy_my_rosters_screen.dart';
import 'fantasy_standings_screen.dart';
import 'fantasy_other_teams_screen.dart';

const _background = Color(0xFF080A12);
const _panel = Color(0xFF101525);
const _accent = Color(0xFFC52A35);
const _gold = Color(0xFFD1AC67);

class NdrlFantasyHubScreen extends StatefulWidget {
  const NdrlFantasyHubScreen({super.key, required this.authService});
  final AuthService authService;

  @override
  State<NdrlFantasyHubScreen> createState() => _NdrlFantasyHubScreenState();
}

class _NdrlFantasyHubScreenState extends State<NdrlFantasyHubScreen> {
  final _service = NdrlFantasyService();
  final _championPicksService = NdrlChampionPicksService();
  List<FantasySeason> _seasons = [];
  ChampionContest? _activeChampionContest;
  int? _selectedSeasonId;
  bool _loading = true;
  String? _error;
  bool _pickerAvailable = false;
  bool _checkingPicker = false;
  int? _pickerEventId;

  @override
  void initState() {
    super.initState();
    _loadSeasons();
    _loadChampionContestSummary();
  }

  Future<void> _loadChampionContestSummary() async {
    try {
      final contests = await _championPicksService.contests(
        authService: widget.authService,
      );
      if (!mounted) return;
      setState(() {
        _activeChampionContest = contests.isEmpty ? null : contests.first;
      });
    } catch (_) {
      // Non-fatal: keep hub usable even if Champion Picks endpoint is unavailable.
    }
  }

  Future<void> _loadSeasons() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final seasons = await _service.seasons();
      if (!mounted) return;
      setState(() {
        _seasons = seasons;
        if (!seasons.any((s) => s.id == _selectedSeasonId)) {
          _selectedSeasonId = seasons.isEmpty ? null : seasons.first.id;
        }
        _loading = false;
      });
      await _checkPicker();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _checkPicker() async {
    final seasonId = _selectedSeasonId;
    setState(() {
      _pickerAvailable = false;
      _pickerEventId = null;
      _checkingPicker = true;
    });
    try {
      if (!widget.authService.signedIn || seasonId == null) return;
      final result = await _service.myRosters(
        authService: widget.authService,
        fantasySeasonId: seasonId,
      );
      if (result['has_team'] != true) return;
      final events = fantasyRosterEvents(result['rosters']);
      if (events.isEmpty) return;

      Map<String, dynamic>? editableEvent;
      for (final e in events) {
        if ((e['editing'] is Map) &&
            (e['editing'] as Map)['can_edit'] == true) {
          editableEvent = e;
          break;
        }
      }
      if (editableEvent == null) return;

      final id = fantasyEventId(editableEvent);
      final options = await _service.rosterOptions(
        authService: widget.authService,
        fantasySeasonId: seasonId,
        fantasyEventId: id,
      );
      if (!mounted || _selectedSeasonId != seasonId) return;
      setState(() {
        _pickerAvailable =
            (options['editing'] is Map) &&
            (options['editing'] as Map)['can_edit'] == true;
        _pickerEventId = _pickerAvailable ? id : null;
      });
    } catch (_) {
      // Fail closed. A failed availability check must never enable editing.
    } finally {
      if (mounted && _selectedSeasonId == seasonId) {
        setState(() => _checkingPicker = false);
      }
    }
  }

  @override
  void dispose() {
    _service.dispose();
    _championPicksService.dispose();
    super.dispose();
  }

  void _openStandings({required bool showEvents}) {
    final season = _seasons.where((s) => s.id == _selectedSeasonId).firstOrNull;
    if (season == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NdrlFantasyStandingsScreen(
          season: season,
          showEventsInitially: showEvents,
        ),
      ),
    );
  }

  void _openOtherTeams() {
    final season = _seasons.where((s) => s.id == _selectedSeasonId).firstOrNull;
    if (season == null) return;
    if (!widget.authService.signedIn) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Sign in to explore Fantasy teams.')),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NdrlFantasyOtherTeamsScreen(
          authService: widget.authService,
          season: season,
        ),
      ),
    );
  }

  void _openDestination(String title) {
    if (title == 'Champion Picks') {
      Navigator.of(context)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => NdrlFantasyChampionPicksScreen(
                authService: widget.authService,
                initialContestId: _activeChampionContest?.contestId,
              ),
            ),
          )
          .then((_) {
            if (mounted) _loadChampionContestSummary();
          });
      return;
    }
    if (title == 'Other Teams') {
      _openOtherTeams();
      return;
    }
    if (title == 'Season Standings' || title == 'Events') {
      _openStandings(showEvents: title == 'Events');
      return;
    }

    if (title == 'Driver Pricing' || title == 'Driver Stats') {
      final season = _seasons
          .where((s) => s.id == _selectedSeasonId)
          .firstOrNull;
      if (season == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a Fantasy season first.')),
        );
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => NdrlFantasyDriverResearchScreen(season: season),
        ),
      );
      return;
    }
    if (title == 'My Rosters' || title == 'Roster Picker') {
      final season = _seasons
          .where((s) => s.id == _selectedSeasonId)
          .firstOrNull;
      if (season == null) return;
      if (title == 'Roster Picker' && !_pickerAvailable) return;
      Navigator.of(context)
          .push(
            MaterialPageRoute<void>(
              builder: (_) => title == 'My Rosters'
                  ? NdrlFantasyMyRostersScreen(
                      authService: widget.authService,
                      season: season,
                    )
                  : NdrlFantasyRosterScreen(
                      authService: widget.authService,
                      season: season,
                      initialEventId: _pickerEventId,
                    ),
            ),
          )
          .then((_) {
            if (mounted) _checkPicker();
          });
      return;
    }
    if (title == 'My Team') {
      final season = _seasons
          .where((s) => s.id == _selectedSeasonId)
          .firstOrNull;
      if (season == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select a Fantasy season first.')),
        );
        return;
      }
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => NdrlFantasyMyTeamScreen(
            authService: widget.authService,
            season: season,
          ),
        ),
      );
      return;
    }
    final season = _seasons.where((s) => s.id == _selectedSeasonId).firstOrNull;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: _background,
          appBar: AppBar(title: Text(title), backgroundColor: _background),
          body: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.construction_outlined, color: _gold, size: 38),
                const SizedBox(height: 18),
                Text(
                  title,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Selected season: ${season?.name ?? 'None'}',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 12),
                const Text(
                  'This section is ready for its Fantasy API integration.',
                  style: TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final season = _seasons.where((s) => s.id == _selectedSeasonId).firstOrNull;
    return Scaffold(
      backgroundColor: _background,
      appBar: AppBar(
        title: const Text(
          'NDRL FANTASY',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
        ),
        backgroundColor: _background,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            tooltip: 'Refresh seasons',
            onPressed: _loading ? null : _loadSeasons,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([_loadSeasons(), _loadChampionContestSummary()]);
        },
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF2B0C13), Color(0xFF10101C)],
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _accent.withValues(alpha: .6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'FANTASY RACING',
                    style: TextStyle(
                      color: _gold,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Your Fantasy League Headquarters',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Manage your team, pick drivers, follow events and chase the championship.',
                    style: TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 22),
                  const Text(
                    'FANTASY SEASON',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_loading)
                    const LinearProgressIndicator(color: _accent)
                  else if (_error != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Unable to load Fantasy seasons.',
                          style: TextStyle(color: Colors.white),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _error!,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12,
                          ),
                        ),
                        TextButton(
                          onPressed: _loadSeasons,
                          child: const Text('Retry'),
                        ),
                      ],
                    )
                  else if (_seasons.isEmpty)
                    const Text(
                      'No Fantasy seasons available.',
                      style: TextStyle(color: Colors.white70),
                    )
                  else
                    DropdownButtonFormField<int>(
                      key: ValueKey(_selectedSeasonId),
                      initialValue: _selectedSeasonId,
                      dropdownColor: _panel,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: _panel,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      items: _seasons
                          .map(
                            (s) => DropdownMenuItem<int>(
                              value: s.id,
                              child: Text(
                                '${s.year} — ${s.name}',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                          .toList(),
                      onChanged: (value) {
                        setState(() => _selectedSeasonId = value);
                        _checkPicker();
                      },
                    ),
                  if (season != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        'Season status: ${season.status}',
                        style: const TextStyle(
                          color: Colors.white54,
                          fontSize: 12,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            const NdrlSponsorAdWidget(
              placement: 'fantasy_banner',
              heading: 'FANTASY LEAGUE SPONSORS',
            ),
            const SizedBox(height: 24),
            const Text(
              'MY FANTASY',
              style: TextStyle(
                color: _gold,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            _tile(
              'My Team',
              'Dashboard and season performance',
              Icons.dashboard_outlined,
            ),
            _tile(
              'My Rosters',
              'Current selections and roster history',
              Icons.groups_outlined,
            ),
            _tile(
              'Roster Picker',
              _checkingPicker
                  ? 'Checking event availability…'
                  : (_pickerAvailable
                        ? 'Choose drivers and your captain'
                        : 'No open roster available'),
              Icons.edit_note_outlined,
              enabled: _pickerAvailable,
            ),
            _tile(
              'Champion Picks',
              _championPicksSubtitle(),
              Icons.military_tech_outlined,
            ),
            const SizedBox(height: 20),
            const Text(
              'LEAGUE & RESEARCH',
              style: TextStyle(
                color: _gold,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.5,
              ),
            ),
            const SizedBox(height: 12),
            _tile(
              'Season Standings',
              'Championship rankings and points',
              Icons.emoji_events_outlined,
            ),
            _tile(
              'Events',
              'Schedule, results and event standings',
              Icons.event_outlined,
            ),
            _tile(
              'Driver Pricing',
              'Prices and price movement by class',
              Icons.attach_money,
            ),
            _tile(
              'Other Teams',
              'Explore teams and eligible public rosters',
              Icons.people_outline,
            ),
            _tile(
              'Driver Stats',
              'Fantasy driver performance research',
              Icons.query_stats_outlined,
            ),
            const SizedBox(height: 18),
          ],
        ),
      ),
    );
  }

  String _championPicksSubtitle() {
    final c = _activeChampionContest;
    if (c == null) {
      return 'Predict every class champion for the season award';
    }
    if (c.canSubmit) {
      return c.hasSubmitted
          ? '${c.name} • Submitted (editable until cutoff)'
          : '${c.name} • Open for picks';
    }
    if (c.isScored) {
      return '${c.name} • Final results & leaderboard';
    }
    if (c.isLocked) {
      return '${c.name} • Locked (view picks & leaderboard)';
    }
    return '${c.name} • Opening soon';
  }

  Widget _tile(
    String title,
    String subtitle,
    IconData icon, {
    bool enabled = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Material(
      color: _panel,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: enabled ? () => _openDestination(title) : null,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Row(
            children: [
              Icon(icon, color: enabled ? _gold : Colors.white30, size: 28),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        color: enabled ? Colors.white : Colors.white38,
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
}
