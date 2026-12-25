import 'dart:async';

import 'package:flutter/material.dart';

import '../features/practice_tree/practice_tree_api_service.dart';
import '../features/practice_tree/tournament_models.dart';
import '../services/auth_service.dart';
import '../widgets/sponsor_ad_widget.dart';
import 'login_screen.dart';
import 'tournament_run_screen.dart';

class TournamentDetailScreen extends StatefulWidget {
  const TournamentDetailScreen({
    super.key,
    required this.tournamentId,
    this.initialTitle,
    this.authService,
  });

  final int tournamentId;
  final String? initialTitle;
  final AuthService? authService;

  @override
  State<TournamentDetailScreen> createState() => _TournamentDetailScreenState();
}

class _TournamentDetailScreenState extends State<TournamentDetailScreen>
    with SingleTickerProviderStateMixin {
  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);
  static const Color _red = Color(0xFFB91C1C);
  static const Color _green = Color(0xFF16A34A);
  static const Color _amber = Color(0xFFF59E0B);

  late final PracticeTreeApiService _api = PracticeTreeApiService(
    authService: widget.authService,
  );
  late final TabController _tabController = TabController(length: 3, vsync: this);

  TournamentDetailData? _detail;
  bool _loading = true;
  bool _initialTabApplied = false;
  int? _selectedRoundNumber;
  String? _error;
  Timer? _clockTimer;

  @override
  void initState() {
    super.initState();
    _tabController.addListener(_onTabChanged);
    _loadDetail();
    _clockTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _api.dispose();
    super.dispose();
  }

  int? get _myAccountId {
    final raw = widget.authService?.account?['account_id'];
    if (raw is int) return raw;
    return int.tryParse(raw?.toString() ?? '');
  }

  Future<void> _loadDetail() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.fetchTournamentDetail(
        tournamentId: widget.tournamentId,
      );
      if (!mounted) return;
      setState(() {
        _detail = data;
        if (data.rounds.isNotEmpty) {
          final currentRoundNum = data.tournament.currentRound;
          final hasCurrent = data.rounds.any(
            (r) => r.roundNumber == currentRoundNum,
          );
          _selectedRoundNumber ??= hasCurrent
              ? currentRoundNum
              : data.rounds.last.roundNumber;
        }
        if (!_initialTabApplied) {
          _initialTabApplied = true;
          // Show Qualifying tab first while qualifying is open; Ladder tab once active/completed.
          _tabController.index =
              data.tournament.status == TournamentStatus.open ? 1 : 0;
        }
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

  Future<void> _promptSignIn() async {
    final auth = widget.authService;
    if (auth == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NdrlLoginScreen(authService: auth),
      ),
    );
    if (mounted) {
      await _loadDetail();
    }
  }

  Future<void> _launchSession({
    required String contextType,
    TournamentMatch? match,
    bool isResume = false,
  }) async {
    final detail = _detail;
    final auth = widget.authService;
    if (detail == null || auth == null || !auth.signedIn) {
      await _promptSignIn();
      return;
    }

    final t = detail.tournament;
    final usedAttempts = detail.myEntry?.qualifyingAttemptsUsed ??
        detail.myQualifyingSessions.length;
    final nextAttemptNum = usedAttempts + 1;
    if (!isResume) {
      final attemptLine = contextType == 'qualifying' &&
              t.qualifyingAttemptsAllowed > 1
          ? '• Qualifying Attempt $nextAttemptNum of ${t.qualifyingAttemptsAllowed} (your best finished attempt sets your seed)\n'
          : '';
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: _surface,
          title: Text(
            contextType == 'qualifying'
                ? (t.qualifyingAttemptsAllowed > 1
                    ? 'Start Qualifying Attempt #$nextAttemptNum?'
                    : 'Start Official Qualifying?')
                : 'Start Elimination Match?',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w900,
            ),
          ),
          content: Text(
            '$attemptLine'
            '• ${t.passCount} official passes (not rolling — every pass counts)\n'
            '• ${t.maxRedLights} red lights allowed (${t.maxRedLights + 1} red lights = instant auto-forfeit)\n'
            '• Passes save live to the server after each light (cannot reset by closing app)\n'
            '• Your Practice Tree dial-in & staging preferences carry over automatically\n'
            '• Tree Mode (${t.mode.label}) & randomized drop delay are locked',
            style: const TextStyle(color: Colors.white70, height: 1.45, fontSize: 13),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel', style: TextStyle(color: Colors.white70)),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
              ),
              child: const Text(
                'STAGE UP',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }

    final opp = match?.opponentForAccount(_myAccountId);
    final roundLabel = t.activeRoundName ??
        (match != null ? 'Round ${match.roundNumber}' : null);

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => TournamentRunScreen(
          authService: auth,
          tournament: t,
          contextType: contextType,
          matchId: match?.matchId,
          initialMatch: match,
          opponentName: opp?.displayName,
          roundLabel: roundLabel,
        ),
      ),
    );
    if (mounted) {
      await _loadDetail();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = _detail?.tournament;
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: Text(
          (t?.title ?? widget.initialTitle ?? 'TOURNAMENT').toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            letterSpacing: 0.9,
            fontSize: 16,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _loadDetail,
          ),
        ],
      ),
      body: _loading && _detail == null
          ? const Center(child: CircularProgressIndicator(color: _gold))
          : _detail == null
              ? _errorEmptyState()
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _heroHeader(_detail!),
                          const SizedBox(height: 10),
                          _myActionCard(_detail!),
                        ],
                      ),
                    ),
                    TabBar(
                      controller: _tabController,
                      indicatorColor: _gold,
                      labelColor: _gold,
                      unselectedLabelColor: Colors.white60,
                      labelStyle: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 12.5,
                        letterSpacing: 0.7,
                      ),
                      tabs: const [
                        Tab(text: 'LADDER'),
                        Tab(text: 'QUALIFYING'),
                        Tab(text: 'RULES'),
                      ],
                    ),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        children: [
                          _ladderTab(_detail!),
                          _qualifyingTab(_detail!),
                          _rulesTab(_detail!.tournament),
                        ],
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _errorEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: _red, size: 42),
            const SizedBox(height: 10),
            Text(
              _error ?? 'Unable to load tournament.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _loadDetail,
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _heroHeader(TournamentDetailData data) {
    final t = data.tournament;
    final deadline = t.currentDeadlineUtc;
    final remaining = deadline?.difference(DateTime.now().toUtc());

    final statusColor = switch (t.status) {
      TournamentStatus.active => _green,
      TournamentStatus.open => _gold,
      TournamentStatus.completed => Colors.white70,
      _ => _red,
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _chip(t.status.label.toUpperCase(), statusColor),
              const SizedBox(width: 6),
              _chip(t.mode.label.toUpperCase(), Colors.white70),
              const Spacer(),
              if (remaining != null)
                Text(
                  formatCountdownDuration(remaining),
                  style: const TextStyle(
                    color: _gold,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
            ],
          ),
          if (t.status == TournamentStatus.completed &&
              t.championDisplayName != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: _gold.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _gold),
              ),
              child: Row(
                children: [
                  const Icon(Icons.emoji_events, color: _gold, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'CHAMPION: ${t.championDisplayName!}',
                      style: const TextStyle(
                        color: _gold,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (t.description != null && t.description!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              t.description!.trim(),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
          const SizedBox(height: 8),
          Text(
            '${t.passCount} Passes · ${t.maxRedLights} Red Max · ${t.entriesCount}${t.maxEntries != null ? '/${t.maxEntries}' : ''} Racers'
            '${t.activeRoundName != null ? ' · ${t.activeRoundName}' : ''}',
            style: const TextStyle(color: Colors.white60, fontSize: 11.5),
          ),
        ],
      ),
    );
  }

  Widget _myActionCard(TournamentDetailData data) {
    final t = data.tournament;
    final signedIn = widget.authService?.signedIn ?? false;

    if (!signedIn) {
      return ElevatedButton.icon(
        onPressed: _promptSignIn,
        icon: const Icon(Icons.login),
        label: const Text(
          'SIGN IN TO QUALIFY & COMPETE',
          style: TextStyle(fontWeight: FontWeight.w900),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: _gold,
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
      );
    }

    final myEntry = data.myEntry;
    final myMatch = data.myActiveMatch;
    final mySession = data.myActiveSession;

    if (t.status == TournamentStatus.open) {
      final attemptsUsed = myEntry?.qualifyingAttemptsUsed ??
          data.myQualifyingSessions.length;
      final maxAttempts = t.qualifyingAttemptsAllowed;
      final hasMoreAttempts = attemptsUsed < maxAttempts;

      if (mySession != null && mySession.isInProgress) {
        final attemptSuffix = maxAttempts > 1
            ? ' #${mySession.attemptNumber}/$maxAttempts'
            : '';
        return ElevatedButton.icon(
          onPressed: () => _launchSession(
            contextType: 'qualifying',
            isResume: true,
          ),
          icon: const Icon(Icons.play_arrow),
          label: Text(
            'RESUME QUALIFYING$attemptSuffix (PASS ${mySession.passesCompleted + 1}/${t.passCount})',
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: _amber,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        );
      }

      if (myEntry == null ||
          myEntry.status == 'registered' ||
          attemptsUsed == 0) {
        final label = maxAttempts > 1
            ? 'START QUALIFYING · ATTEMPT 1/$maxAttempts (${t.passCount} PASSES)'
            : 'START OFFICIAL QUALIFYING (${t.passCount} PASSES)';
        return ElevatedButton.icon(
          onPressed: () => _launchSession(contextType: 'qualifying'),
          icon: const Icon(Icons.flag),
          label: Text(
            label,
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: _gold,
            foregroundColor: Colors.black,
            padding: const EdgeInsets.symmetric(vertical: 12),
          ),
        );
      }

      final bestBanner = _statusBanner(
        icon: myEntry.isForfeited ? Icons.warning_amber : Icons.check_circle,
        color: myEntry.isForfeited ? _amber : _green,
        text: myEntry.isForfeited
            ? 'Best Qualifying: Forfeit Pass #${myEntry.forfeitPassNumber} · Currently #${myEntry.rank ?? '-'}'
                '${maxAttempts > 1 ? ' ($attemptsUsed/$maxAttempts attempts used)' : ''}.'
            : 'Best Qualifying: ${myEntry.formattedAvgScored} (Currently #${myEntry.rank ?? '-'})'
                '${maxAttempts > 1 ? ' · $attemptsUsed/$maxAttempts attempts used.' : '. Ladder builds when qualifying closes.'}',
      );

      if (hasMoreAttempts) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            bestBanner,
            const SizedBox(height: 8),
            ElevatedButton.icon(
              onPressed: () => _launchSession(contextType: 'qualifying'),
              icon: const Icon(Icons.replay),
              label: Text(
                'RUN QUALIFYING ATTEMPT ${attemptsUsed + 1} OF $maxAttempts (IMPROVE SEED)',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ],
        );
      }

      return bestBanner;
    }

    if (t.status == TournamentStatus.active) {
      if (myEntry == null) {
        return _statusBanner(
          icon: Icons.visibility,
          color: Colors.white60,
          text: 'Eliminations are underway — you are spectating the ladder.',
        );
      }
      if (myEntry.eliminatedInRound != null || myEntry.status == 'dns') {
        return _statusBanner(
          icon: Icons.cancel_outlined,
          color: _red,
          text: myEntry.status == 'dns'
              ? 'Did not qualify before the qualifying deadline.'
              : 'Eliminated in Round ${myEntry.eliminatedInRound}. Follow the rest of the ladder below!',
        );
      }
      if (myMatch != null) {
        final mySide = myMatch.sideForAccount(_myAccountId);
        final oppSide = myMatch.opponentForAccount(_myAccountId);
        if (myMatch.isBye && myMatch.winnerEntryId == myEntry.entryId) {
          return _statusBanner(
            icon: Icons.fast_forward,
            color: _gold,
            text:
                '${t.activeRoundName ?? 'This Round'} BYE — you automatically advance to the next round!',
          );
        }
        if (myMatch.isCompleted) {
          final won = myMatch.winnerEntryId == myEntry.entryId;
          return _statusBanner(
            icon: won ? Icons.emoji_events : Icons.cancel,
            color: won ? _green : _red,
            text: won
                ? 'You won ${t.activeRoundName ?? 'your match'} vs ${oppSide?.displayName ?? 'Opponent'} (${myMatch.winReasonLabel})! Next round opens at cutoff.'
                : 'Eliminated by ${oppSide?.displayName ?? 'Opponent'} (${myMatch.winReasonLabel}).',
          );
        }
        if (mySession != null && mySession.isInProgress) {
          return ElevatedButton.icon(
            onPressed: () => _launchSession(
              contextType: 'match',
              match: myMatch,
              isResume: true,
            ),
            icon: const Icon(Icons.play_arrow),
            label: Text(
              'RESUME MATCH vs ${oppSide?.displayName ?? 'OPPONENT'} (PASS ${mySession.passesCompleted + 1}/${t.passCount})',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _amber,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          );
        }
        if (mySide != null && !mySide.hasFinished) {
          final oppLabel = oppSide == null
              ? 'Opponent'
              : (oppSide.hasFinished
                  ? '${oppSide.displayName} (Finished · Hidden)'
                  : oppSide.displayName);
          return ElevatedButton.icon(
            onPressed: () => _launchSession(
              contextType: 'match',
              match: myMatch,
            ),
            icon: const Icon(Icons.sports_motorsports),
            label: Text(
              'RUN ${t.activeRoundName?.toUpperCase() ?? 'MATCH'} vs $oppLabel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _green,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          );
        }
        return _statusBanner(
          icon: Icons.hourglass_top,
          color: _gold,
          text:
              'Your ${t.activeRoundName ?? 'match'} run is locked (${mySide?.session?.formattedAvgScored ?? '--'}). Waiting on ${oppSide?.displayName ?? 'opponent'} before cutoff.',
        );
      }
    }

    return const SizedBox.shrink();
  }

  Widget _statusBanner({
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.65)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _ladderTab(TournamentDetailData data) {
    if (data.rounds.isEmpty) {
      return RefreshIndicator(
        color: _gold,
        backgroundColor: _surface,
        onRefresh: _loadDetail,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: Column(
                children: [
                  const Icon(Icons.account_tree, color: _gold, size: 38),
                  const SizedBox(height: 10),
                  const Text(
                    'Elimination Ladder Pending',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Once the qualifying window closes, all qualified racers will be seeded onto the Sportsman ladder with ${data.tournament.roundDurationHours}-hour daily elimination rounds.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 13),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    final selectedRound = data.rounds.firstWhere(
      (r) => r.roundNumber == _selectedRoundNumber,
      orElse: () => data.rounds.last,
    );

    return RefreshIndicator(
      color: _gold,
      backgroundColor: _surface,
      onRefresh: _loadDetail,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: data.rounds.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final r = data.rounds[idx];
                final selected = r.roundNumber == selectedRound.roundNumber;
                return ChoiceChip(
                  label: Text(
                    r.roundName.toUpperCase(),
                    style: TextStyle(
                      color: selected ? Colors.black : Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: 11.5,
                    ),
                  ),
                  selected: selected,
                  selectedColor: _gold,
                  backgroundColor: _surface,
                  side: BorderSide(
                    color: r.isActive ? _green : Colors.white24,
                  ),
                  onSelected: (_) {
                    setState(() => _selectedRoundNumber = r.roundNumber);
                  },
                );
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Text(
                selectedRound.roundName.toUpperCase(),
                style: const TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              Text(
                selectedRound.isCompleted
                    ? 'ROUND SCORED'
                    : (selectedRound.endsAtUtc != null
                        ? formatCountdownDuration(
                            selectedRound.endsAtUtc!
                                .difference(DateTime.now().toUtc()),
                          )
                        : 'ACTIVE'),
                style: TextStyle(
                  color: selectedRound.isActive ? _green : Colors.white60,
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...selectedRound.matches.map((m) => _matchCard(m)),
          const SizedBox(height: 14),
          NdrlSponsorAdWidget(
            placement: 'practice_tree',
            isActive: _tabController.index == 0,
            heading: 'TOURNAMENT PARTNER',
          ),
        ],
      ),
    );
  }

  Widget _matchCard(TournamentMatch match) {
    final myAccount = _myAccountId;
    final isMyMatch = match.side1.accountId == myAccount ||
        match.side2.accountId == myAccount;
    final canInspect = match.scoresRevealed && !match.isBye;

    return Card(
      color: _surface,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isMyMatch ? _gold : Colors.white12,
          width: isMyMatch ? 1.6 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: canInspect ? () => _showMatchBreakdown(match) : null,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'PAIRING #${match.matchNumber}',
                    style: const TextStyle(
                      color: Colors.white54,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                    ),
                  ),
                  const Spacer(),
                  if (match.winReasonLabel.isNotEmpty)
                    _chip(
                      match.winReasonLabel,
                      match.winReason == 'broke_bye' ||
                              match.winReason == 'opponent_forfeit'
                          ? _amber
                          : _gold,
                    )
                  else if (!match.scoresRevealed)
                    _chip('BLIND MATCH', Colors.white60),
                ],
              ),
              const SizedBox(height: 8),
              _matchSideRow(
                match.side1,
                isWinner: match.winnerEntryId != null &&
                    match.winnerEntryId == match.side1.entryId,
                isSelf: myAccount != null && match.side1.accountId == myAccount,
              ),
              const Divider(color: Colors.white12, height: 14),
              _matchSideRow(
                match.side2,
                isWinner: match.winnerEntryId != null &&
                    match.winnerEntryId == match.side2.entryId,
                isSelf: myAccount != null && match.side2.accountId == myAccount,
              ),
              if (canInspect) ...[
                const SizedBox(height: 6),
                const Text(
                  'Tap to view pass-by-pass comparison',
                  textAlign: TextAlign.right,
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _matchSideRow(
    TournamentMatchSide side, {
    required bool isWinner,
    required bool isSelf,
  }) {
    String rightLabel;
    Color rightColor;

    if (side.isBye) {
      rightLabel = 'BYE';
      rightColor = Colors.white38;
    } else if (side.scoreHidden) {
      rightLabel = side.status == 'in_progress' ? 'RUNNING · HIDDEN' : 'DONE · HIDDEN';
      rightColor = _amber;
    } else if (side.session != null) {
      final s = side.session!;
      if (s.isDns) {
        rightLabel = 'DNS';
        rightColor = _red;
      } else if (s.isForfeitedStatus) {
        rightLabel = 'FOUL #${s.forfeitPassNumber ?? s.passesCompleted} (${s.formattedAvgScored})';
        rightColor = _red;
      } else if (s.isInProgress) {
        rightLabel = 'PASS ${s.passesCompleted} · ${s.formattedAvgScored}';
        rightColor = _amber;
      } else {
        rightLabel = s.formattedAvgScored;
        rightColor = isWinner ? _gold : _green;
      }
    } else {
      rightLabel = side.status == 'dns' ? 'DNS' : 'PENDING';
      rightColor = side.status == 'dns' ? _red : Colors.white54;
    }

    return Row(
      children: [
        Container(
          width: 28,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(vertical: 2),
          decoration: BoxDecoration(
            color: isWinner ? _gold : _bg,
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            side.seedNumber != null ? '#${side.seedNumber}' : '--',
            style: TextStyle(
              color: isWinner ? Colors.black : Colors.white70,
              fontSize: 11,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Row(
            children: [
              Flexible(
                child: Text(
                  side.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: side.isBye ? Colors.white38 : Colors.white,
                    fontWeight:
                        isWinner || isSelf ? FontWeight.w900 : FontWeight.w700,
                    fontSize: 14,
                  ),
                ),
              ),
              if (isSelf) ...[
                const SizedBox(width: 5),
                _chip('YOU', _gold),
              ],
              if (isWinner) ...[
                const SizedBox(width: 5),
                const Icon(Icons.check_circle, color: _gold, size: 15),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          rightLabel,
          style: TextStyle(
            color: rightColor,
            fontWeight: FontWeight.w900,
            fontSize: 13.5,
          ),
        ),
      ],
    );
  }

  Widget _qualifyingTab(TournamentDetailData data) {
    return RefreshIndicator(
      color: _gold,
      backgroundColor: _surface,
      onRefresh: _loadDetail,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (data.standings.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white12),
              ),
              child: const Text(
                'No racers have qualified yet. Be the first to stage up!',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70),
              ),
            )
          else
            ...data.standings.asMap().entries.map((kv) {
              final idx = kv.key;
              final entry = kv.value;
              final rank = entry.seedNumber ?? entry.rank ?? (idx + 1);
              final isSelf = _myAccountId != null && entry.accountId == _myAccountId;
              final canViewPasses = entry.passes.isNotEmpty;

              return Card(
                color: _surface,
                margin: const EdgeInsets.only(bottom: 8),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: isSelf
                        ? _gold
                        : (rank <= 3 && entry.status == 'completed'
                            ? _gold.withValues(alpha: 0.45)
                            : Colors.white12),
                  ),
                ),
                child: ListTile(
                  onTap: canViewPasses
                      ? () => _showEntryPassesSheet(entry)
                      : null,
                  leading: CircleAvatar(
                    backgroundColor: entry.status == 'completed' && rank <= 3
                        ? _gold
                        : _bg,
                    foregroundColor: entry.status == 'completed' && rank <= 3
                        ? Colors.black
                        : Colors.white,
                    child: Text(
                      entry.seedNumber != null ? '#${entry.seedNumber}' : '#$rank',
                      style: const TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  title: Text(
                    entry.displayName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  subtitle: Text(
                    _entrySubtitle(entry, data.tournament.qualifyingAttemptsAllowed),
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        entry.status == 'dns' || entry.status == 'registered'
                            ? entry.status.toUpperCase()
                            : switch (data.tournament.scoringStyle) {
                                TournamentScoringStyle.bestOfN =>
                                  entry.formattedBestGreen,
                                TournamentScoringStyle.consistency =>
                                  entry.formattedSpread,
                                _ => entry.formattedAvgScored,
                              },
                        style: TextStyle(
                          color: entry.isForfeited || entry.status == 'dns'
                              ? _red
                              : (entry.status == 'completed'
                                  ? _green
                                  : Colors.white60),
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (canViewPasses)
                        const Text(
                          'Tap passes',
                          style: TextStyle(color: Colors.white38, fontSize: 10),
                        ),
                    ],
                  ),
                ),
              );
            }),
          const SizedBox(height: 14),
          NdrlSponsorAdWidget(
            placement: 'practice_tree',
            isActive: _tabController.index == 1,
            heading: 'TOURNAMENT PARTNER',
          ),
        ],
      ),
    );
  }

  String _entrySubtitle(TournamentEntry e, int maxAttempts) {
    final attemptTag = maxAttempts > 1 && e.qualifyingAttemptsUsed > 0
        ? ' · Att ${e.qualifyingAttemptsUsed}/$maxAttempts'
        : '';
    if (e.status == 'dns') return 'Did not complete qualifying in time';
    if (e.status == 'registered') return 'Registered · Qualifying pending';
    if (e.status == 'in_progress') {
      return 'In progress · ${e.passesCompleted} passes run$attemptTag';
    }
    if (e.isForfeited) {
      return 'Forfeit Pass #${e.forfeitPassNumber ?? e.passesCompleted} · ${e.greenCount}G / ${e.redLightCount}R · Dial ${e.formattedDialIn}$attemptTag';
    }
    return '${e.greenCount}/${e.passesCompleted} green · ${e.redLightCount} red · Dial ${e.formattedDialIn}$attemptTag';
  }

  Widget _rulesTab(PracticeTreeTournament t) {
    final rows = <(String, String)>[
      ('Tree Mode', '${t.mode.label} (Locked)'),
      ('Play / Scoring Style', t.scoringStyle.label),
      ('Passes per Session', '${t.passCount} fixed passes (not rolling)'),
      ('Red Light Limit', '${t.maxRedLights} allowed (${t.maxRedLights + 1} = instant auto-forfeit)'),
      ('Worst-Ball Penalty', '+${t.formattedPenaltyBase} + |Red Light RT|'),
      ('Max Dial-In Cap', '±${t.formattedMaxDialIn}'),
      ('Qualifying Attempts', '${t.qualifyingAttemptsAllowed} official attempt${t.qualifyingAttemptsAllowed == 1 ? '' : 's'}'),
      ('Daily Round Window', '${t.roundDurationHours} hours per elimination round'),
      ('Dial-In Adjustment', t.allowDialInAdjust ? 'Allowed between passes (pulled from Practice Tree)' : 'Locked at session start'),
      ('Drop Delay', t.forceRandomDropDelay ? 'Randomized (Forced ON)' : 'Racer preference'),
      ('Blind Matchups', t.blindMatchups ? 'Scores hidden until both finish or round closes' : 'Scores visible live'),
      ('Seeded Byes', t.byeRunRequired ? 'Bye run required' : 'Top seeds auto-advance on Round 1 byes'),
      ('No-Show / Broke Bye', 'Unfinished or missed round loses as Broke Bye'),
      ('Double DNS Rule', t.doubleDnsRule == 'double_elim_bye' ? 'Both eliminated (next opponent gets bye)' : 'Higher seed advances'),
      ('Server Persistence', 'Every pass saved immediately to NDRL server'),
    ];

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'TOURNAMENT RULES (DB CONFIGURED)',
                style: TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  fontSize: 12,
                  letterSpacing: 0.9,
                ),
              ),
              const SizedBox(height: 10),
              ...rows.map(
                (r) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 145,
                        child: Text(
                          r.$1,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          r.$2,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  void _showEntryPassesSheet(TournamentEntry entry) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        maxChildSize: 0.9,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '${entry.displayName} · QUALIFYING PASSES',
                style: const TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Avg ${entry.formattedAvgScored} · ${entry.greenCount}/${entry.passesCompleted} Green · ${entry.redLightCount} Red',
                style: const TextStyle(color: Colors.white70, fontSize: 12.5),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: ListView.builder(
                  controller: scrollController,
                  itemCount: entry.passes.length,
                  itemBuilder: (_, i) {
                    final p = entry.passes[i];
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: p.isRedLight ? _red : _green,
                        foregroundColor: Colors.white,
                        child: Text(
                          '${p.passNumber}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                      title: Text(
                        p.isRedLight
                            ? 'RED ${p.formattedRt} → Scored +${p.formattedScoredRt}'
                            : 'GREEN ${p.formattedRt}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 13,
                        ),
                      ),
                      subtitle: Text(
                        'Dial-in ${p.formattedDialIn}',
                        style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                      ),
                      trailing: p.triggeredForfeit
                          ? _chip('FORFEIT', _red)
                          : null,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMatchBreakdown(TournamentMatch match) {
    final s1Passes = match.side1.session?.passes ?? const <TournamentPassRecord>[];
    final s2Passes = match.side2.session?.passes ?? const <TournamentPassRecord>[];
    final maxLen = s1Passes.length > s2Passes.length ? s1Passes.length : s2Passes.length;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: _surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (_, scrollController) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'PASS-BY-PASS BREAKDOWN',
                style: const TextStyle(
                  color: _gold,
                  fontWeight: FontWeight.w900,
                  fontSize: 13.5,
                  letterSpacing: 0.8,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _sideSummaryBox(
                      match.side1,
                      isWinner: match.winnerEntryId == match.side1.entryId,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _sideSummaryBox(
                      match.side2,
                      isWinner: match.winnerEntryId == match.side2.entryId,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: maxLen == 0
                    ? const Center(
                        child: Text(
                          'No passes recorded for this pairing.',
                          style: TextStyle(color: Colors.white60),
                        ),
                      )
                    : ListView.separated(
                        controller: scrollController,
                        itemCount: maxLen,
                        separatorBuilder: (_, _) =>
                            const Divider(color: Colors.white10, height: 10),
                        itemBuilder: (_, idx) {
                          final p1 = idx < s1Passes.length ? s1Passes[idx] : null;
                          final p2 = idx < s2Passes.length ? s2Passes[idx] : null;
                          return Row(
                            children: [
                              Expanded(child: _miniPassCell(p1, alignRight: false)),
                              SizedBox(
                                width: 34,
                                child: Text(
                                  '#${idx + 1}',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 11.5,
                                  ),
                                ),
                              ),
                              Expanded(child: _miniPassCell(p2, alignRight: true)),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sideSummaryBox(TournamentMatchSide side, {required bool isWinner}) {
    final s = side.session;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: isWinner ? _gold : Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            side.displayName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: isWinner ? _gold : Colors.white,
              fontWeight: FontWeight.w900,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            s == null
                ? side.status.toUpperCase()
                : (s.isForfeitedStatus
                    ? 'FOUL · ${s.formattedAvgScored}'
                    : s.formattedAvgScored),
            style: TextStyle(
              color: s?.isForfeitedStatus == true ? _red : _green,
              fontWeight: FontWeight.w900,
              fontSize: 16,
            ),
          ),
        ],
      ),
    );
  }

  Widget _miniPassCell(TournamentPassRecord? pass, {required bool alignRight}) {
    if (pass == null) {
      return Text(
        '--',
        textAlign: alignRight ? TextAlign.right : TextAlign.left,
        style: const TextStyle(color: Colors.white38, fontSize: 12),
      );
    }
    final text = pass.isRedLight
        ? 'RED ${pass.formattedRt} (+${pass.formattedScoredRt})'
        : pass.formattedRt;
    return Text(
      text,
      textAlign: alignRight ? TextAlign.right : TextAlign.left,
      style: TextStyle(
        color: pass.isRedLight ? _red : _green,
        fontWeight: FontWeight.w800,
        fontSize: 12.5,
      ),
    );
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: color.withValues(alpha: 0.65)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}
