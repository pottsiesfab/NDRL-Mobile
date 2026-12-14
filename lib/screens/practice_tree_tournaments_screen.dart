import 'dart:async';

import 'package:flutter/material.dart';

import '../features/practice_tree/practice_tree_api_service.dart';
import '../features/practice_tree/tournament_models.dart';
import '../features/practice_tree/tree_models.dart';
import '../services/auth_service.dart';
import '../widgets/sponsor_ad_widget.dart';
import 'tournament_detail_screen.dart';

class PracticeTreeTournamentsScreen extends StatefulWidget {
  const PracticeTreeTournamentsScreen({
    super.key,
    this.authService,
    this.initialModeFilter,
  });

  final AuthService? authService;
  final TreeMode? initialModeFilter;

  @override
  State<PracticeTreeTournamentsScreen> createState() =>
      _PracticeTreeTournamentsScreenState();
}

class _PracticeTreeTournamentsScreenState
    extends State<PracticeTreeTournamentsScreen> {
  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);
  static const Color _red = Color(0xFFB91C1C);
  static const Color _green = Color(0xFF16A34A);
  static const Color _amber = Color(0xFFF59E0B);

  late final PracticeTreeApiService _api = PracticeTreeApiService(
    authService: widget.authService,
  );

  TreeMode? _modeFilter;
  List<PracticeTreeTournament> _tournaments = const <PracticeTreeTournament>[];
  bool _loading = true;
  String? _error;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _modeFilter = widget.initialModeFilter;
    _loadTournaments();
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _api.dispose();
    super.dispose();
  }

  Future<void> _loadTournaments() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _api.fetchTournaments(mode: _modeFilter);
      if (!mounted) return;
      setState(() {
        _tournaments = list;
      });
    } on PracticeTreeApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  Future<void> _openTournament(PracticeTreeTournament tournament) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TournamentDetailScreen(
          tournamentId: tournament.tournamentId,
          initialTitle: tournament.title,
          authService: widget.authService,
        ),
      ),
    );
    if (mounted) {
      await _loadTournaments();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: const Text(
          'TREE TOURNAMENTS',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh tournaments',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _loadTournaments,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: _gold,
        backgroundColor: _surface,
        onRefresh: _loadTournaments,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            _filterRow(),
            const SizedBox(height: 12),
            _formatExplainer(),
            const SizedBox(height: 14),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B1111),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _red),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ],
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 44),
                child: Center(
                  child: CircularProgressIndicator(color: _gold),
                ),
              )
            else if (_tournaments.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: const Text(
                  'No Practice Tree tournaments are open or active right now. Check back soon!',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              )
            else
              ..._tournaments.map(_buildTournamentCard),
            const SizedBox(height: 14),
            const NdrlSponsorAdWidget(
              placement: 'practice_tree',
              heading: 'TOURNAMENT PARTNER',
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterRow() {
    return Row(
      children: [
        _filterChip('ALL', null),
        const SizedBox(width: 8),
        _filterChip('SPORTSMAN', TreeMode.sportsman),
        const SizedBox(width: 8),
        _filterChip('PRO', TreeMode.pro),
      ],
    );
  }

  Widget _filterChip(String label, TreeMode? value) {
    final selected = _modeFilter == value;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          color: selected ? Colors.black : Colors.white,
          fontWeight: FontWeight.w900,
          fontSize: 12,
        ),
      ),
      selected: selected,
      selectedColor: _gold,
      backgroundColor: _surface,
      side: const BorderSide(color: Colors.white24),
      onSelected: (_) {
        if (_modeFilter != value) {
          setState(() => _modeFilter = value);
          _loadTournaments();
        }
      },
    );
  }

  Widget _formatExplainer() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'QUALIFYING + DAILY ELIMINATION LADDER',
            style: TextStyle(
              color: _gold,
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.9,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Set your single official qualifying average during the open window, then race head-to-head on the elimination ladder—one round per day until the last racer standing wins.',
            style: TextStyle(color: Colors.white70, fontSize: 12, height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _buildTournamentCard(PracticeTreeTournament t) {
    final statusColor = switch (t.status) {
      TournamentStatus.active => _green,
      TournamentStatus.open => _gold,
      TournamentStatus.completed => Colors.white60,
      _ => _red,
    };

    final actionBadge = _actionBadgeFor(t.myActionState);
    final deadline = t.currentDeadlineUtc;
    final remaining = deadline?.difference(DateTime.now().toUtc());

    return Card(
      color: _surface,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: actionBadge != null && actionBadge.$3
              ? actionBadge.$2
              : Colors.white12,
          width: actionBadge != null && actionBadge.$3 ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _openTournament(t),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  _pill(t.status.label.toUpperCase(), statusColor),
                  const SizedBox(width: 6),
                  _pill(t.mode.label.toUpperCase(), Colors.white70),
                  const Spacer(),
                  if (remaining != null)
                    Text(
                      formatCountdownDuration(remaining),
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                t.title,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
              if (t.description != null && t.description!.trim().isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  t.description!.trim(),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${t.passCount} Passes · ${t.maxRedLights} Red Max · ${t.roundDurationHours}h Rounds · ${t.entriesCount}${t.maxEntries != null ? '/${t.maxEntries}' : ''} Racers',
                      style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                    ),
                  ),
                ],
              ),
              if (t.activeRoundName != null &&
                  t.status == TournamentStatus.active) ...[
                const SizedBox(height: 6),
                Text(
                  'Current Round: ${t.activeRoundName}',
                  style: const TextStyle(
                    color: _green,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
              if (t.status == TournamentStatus.completed &&
                  t.championDisplayName != null) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.emoji_events, color: _gold, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'Champion: ${t.championDisplayName}',
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ],
              if (actionBadge != null) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _pill(actionBadge.$1, actionBadge.$2),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Returns (label, color, highlightCardBorder)
  (String, Color, bool)? _actionBadgeFor(String? state) {
    return switch (state) {
      'my_match_ready' => ('YOUR TURN · RUN MATCH NOW', _green, true),
      'resume_match' => ('RESUME IN-PROGRESS MATCH', _amber, true),
      'can_qualify' => ('QUALIFYING OPEN · STAGE UP', _gold, true),
      'can_requalify' => ('QUALIFIED · MORE ATTEMPTS AVAILABLE', _gold, true),
      'resume_qualifying' => ('RESUME QUALIFYING SESSION', _amber, true),
      'qualified_waiting' => ('QUALIFIED · WAITING FOR LADDER', _green, false),
      'waiting_opponent' => ('RUN COMPLETE · WAITING ON OPPONENT', _gold, false),
      'bye' => ('ROUND BYE · AUTO-ADVANCED', _gold, false),
      'match_won_waiting' => ('MATCH WON · WAITING NEXT ROUND', _green, false),
      'champion' => ('TOURNAMENT CHAMPION', _gold, true),
      'eliminated' => ('ELIMINATED', _red, false),
      _ => null,
    };
  }

  Widget _pill(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.7)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
