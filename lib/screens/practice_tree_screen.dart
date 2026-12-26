import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../features/practice_tree/tree_engine.dart';
import '../features/practice_tree/tree_models.dart';
import '../models/sponsor_ad.dart';
import '../services/auth_service.dart';
import '../widgets/practice_tree_sponsor_splash.dart';
import '../widgets/practice_tree_widgets.dart';
import '../widgets/sponsor_ad_widget.dart';
import 'live_h2h_lobby_screen.dart';
import 'login_screen.dart';
import 'practice_tree_how_to_screen.dart';
import 'practice_tree_leaderboard_screen.dart';
import 'practice_tree_tournaments_screen.dart';

class PracticeTreeScreen extends StatefulWidget {
  const PracticeTreeScreen({
    super.key,
    this.authService,
  });

  final AuthService? authService;

  @override
  State<PracticeTreeScreen> createState() => _PracticeTreeScreenState();
}

enum _SoloPlayStyle {
  lastTen,
  bestOfFive,
  greenStreak,
  spreadDrill;

  String get label => switch (this) {
    _SoloPlayStyle.lastTen => 'Last 10',
    _SoloPlayStyle.bestOfFive => 'Best of 5',
    _SoloPlayStyle.greenStreak => 'Green Streak',
    _SoloPlayStyle.spreadDrill => 'Spread (5)',
  };
}

class _PracticeTreeScreenState extends State<PracticeTreeScreen> {
  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);
  static const Color _red = Color(0xFFB91C1C);
  static const Color _green = Color(0xFF16A34A);
  static const Color _amber = Color(0xFFF59E0B);

  late final PracticeTreeEngine _engine = PracticeTreeEngine(
    authService: widget.authService,
    onRunCompleted: _onPracticeRunCompleted,
  );

  SponsorAd? _splashAd;
  _SoloPlayStyle _playStyle = _SoloPlayStyle.lastTen;
  final List<PracticeRunResult> _drillRuns = <PracticeRunResult>[];
  int _currentGreenStreak = 0;
  int _bestGreenStreak = 0;

  String get _bestStreakKey =>
      'ndrl_${AppConfig.environment}_practice_tree_best_green_streak_${_engine.mode.name}';

  @override
  void initState() {
    super.initState();
    unawaited(_loadBestStreak());
    unawaited(_maybeShowSponsorSplash());
  }

  Future<void> _loadBestStreak() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getInt(_bestStreakKey) ?? 0;
      if (mounted) setState(() => _bestGreenStreak = saved);
    } catch (_) {
      // Ignore storage errors.
    }
  }

  Future<void> _saveBestStreak(int value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_bestStreakKey, value);
    } catch (_) {
      // Ignore storage errors.
    }
  }

  void _onPracticeRunCompleted(PracticeRunResult run) {
    if (!mounted) return;
    setState(() {
      if (run.isRedLight) {
        _currentGreenStreak = 0;
      } else {
        _currentGreenStreak += 1;
        if (_currentGreenStreak > _bestGreenStreak) {
          _bestGreenStreak = _currentGreenStreak;
          unawaited(_saveBestStreak(_bestGreenStreak));
        }
      }

      if (_playStyle == _SoloPlayStyle.bestOfFive ||
          _playStyle == _SoloPlayStyle.spreadDrill) {
        if (_drillRuns.length >= 5) {
          _drillRuns.clear();
        }
        _drillRuns.add(run);
      }
    });
  }

  void _selectPlayStyle(_SoloPlayStyle style) {
    if (_playStyle == style) return;
    setState(() {
      _playStyle = style;
      _drillRuns.clear();
    });
  }

  void _resetDrill() {
    setState(() {
      _drillRuns.clear();
      if (_playStyle == _SoloPlayStyle.greenStreak) {
        _currentGreenStreak = 0;
      }
    });
  }

  Future<void> _maybeShowSponsorSplash() async {
    final ad = await PracticeTreeSplashCoordinator.resolveSplashAdIfEligible();
    if (!mounted || ad == null) return;
    // Never interrupt if the user already started staging on the tree.
    if (_engine.phase != TreePhase.idle && _engine.phase != TreePhase.finished) {
      return;
    }
    unawaited(PracticeTreeSplashCoordinator.markShown());
    setState(() => _splashAd = ad);
  }

  @override
  void dispose() {
    _engine.dispose();
    super.dispose();
  }

  String _formatAvg(double? ms) {
    if (ms == null) return '--';
    return PracticeRunResult.formatDragSeconds(ms.round());
  }

  Future<void> _openHowTo() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PracticeTreeHowToScreen(
          redLightPenaltyMs: _engine.redLightPenaltyMs,
          maxDialInMs: _engine.maxDialInMs,
          lastTenWindowSize: _engine.config.lastTenWindowSize,
        ),
      ),
    );
  }

  Future<void> _openLeaderboard() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PracticeTreeLeaderboardScreen(
          authService: widget.authService,
          initialMode: _engine.mode,
          currentUserLastTenSummary: _engine.lastTenSummary,
          canSubmitCurrentLastTen: _engine.canSubmitLastTenAverage,
          currentDialInMs: _engine.dialInMs,
          currentModeRuns: _engine.currentModeRuns,
        ),
      ),
    );
    if (!mounted) return;
    await _engine.refreshLeaderboard();
  }

  Future<void> _openTournaments() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PracticeTreeTournamentsScreen(
          authService: widget.authService,
        ),
      ),
    );
    if (!mounted) return;
    // Reload settings in case the racer tweaked dial-in or comfort prefs during a tournament.
    await _engine.restorePersistedSettings();
  }

  Future<void> _openLiveH2h() async {
    final auth = widget.authService;
    if (auth == null || !auth.signedIn) {
      if (!mounted) return;
      final goLogin = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: _surface,
          title: const Text(
            'Member Sign-In Required',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          content: const Text(
            'Sign in with your NDRL member account to enter Live Head-to-Head Staging Lanes and track your Overall & Head-to-Head win-loss records.',
            style: TextStyle(color: Colors.white70),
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
              child: const Text('Sign In'),
            ),
          ],
        ),
      );
      if (goLogin == true && auth != null && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => NdrlLoginScreen(authService: auth),
          ),
        );
      }
      if (auth == null || !auth.signedIn || !mounted) return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LiveH2hLobbyScreen(
          authService: auth,
          initialMode: _engine.mode,
        ),
      ),
    );
    if (!mounted) return;
    await _engine.restorePersistedSettings();
  }

  Future<void> _handleLeaderboardSubmit() async {
    if (!_engine.canSubmitLastTenAverage) return;

    if (!_engine.hasSignedInMember) {
      if (!mounted) return;
      final goLogin = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: _surface,
          title: const Text(
            'Member Sign-In Required',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
          ),
          content: const Text(
            'Sign in with your NDRL member account to post your 10-pass average under your verified member name.',
            style: TextStyle(color: Colors.white70),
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
              child: const Text('Sign In'),
            ),
          ],
        ),
      );

      if (goLogin == true && widget.authService != null && mounted) {
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => NdrlLoginScreen(authService: widget.authService!),
          ),
        );
      }
      return;
    }

    final saved = await _engine.submitLastTenToServer();
    if (!mounted) return;

    if (saved != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Posted ${saved.formattedScoredAvg} (${saved.displayName}) to ${_engine.mode.name.toUpperCase()} Leaderboard.',
          ),
        ),
      );
    } else if (_engine.lastApiError != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_engine.lastApiError!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Scaffold(
          backgroundColor: _bg,
          appBar: AppBar(
            backgroundColor: _bg,
            foregroundColor: Colors.white,
            titleSpacing: 0,
            title: const Text(
              'PRACTICE TREE',
              style: TextStyle(
                fontWeight: FontWeight.w900,
                letterSpacing: 1.0,
                fontSize: 17,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'How to Use & Scoring Guide',
                icon: const Icon(Icons.help_outline, color: _gold),
                visualDensity: VisualDensity.compact,
                onPressed: _openHowTo,
              ),
              IconButton(
                tooltip: 'Live Head-to-Head',
                icon: const Icon(Icons.flash_on, color: _gold),
                visualDensity: VisualDensity.compact,
                onPressed: _openLiveH2h,
              ),
              IconButton(
                tooltip: 'Tournaments',
                icon: const Icon(Icons.emoji_events, color: _gold),
                visualDensity: VisualDensity.compact,
                onPressed: _openTournaments,
              ),
              IconButton(
                tooltip: 'Leaderboard',
                icon: const Icon(Icons.leaderboard),
                visualDensity: VisualDensity.compact,
                onPressed: _openLeaderboard,
              ),
              IconButton(
                tooltip: 'Reset tree',
                icon: const Icon(Icons.refresh),
                visualDensity: VisualDensity.compact,
                onPressed: _engine.resetTree,
              ),
            ],
          ),
          body: ListenableBuilder(
            listenable: _engine,
            builder: (context, _) {
              final last = _engine.lastResult;
              final lastTen = _engine.lastTenSummary;
              final submittedLeaderboard = _engine.submittedLeaderboardSummary;
              final modeRuns = _engine.currentModeRuns;
              final adCanRotate = _splashAd == null &&
                  (_engine.phase == TreePhase.idle ||
                      _engine.phase == TreePhase.finished);

              return ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _modeAndDelayCard(),
                  const SizedBox(height: 14),
                  _treeAndLaunchRow(),
                  const SizedBox(height: 14),
                  if (last != null) ...[
                    _lastRunCard(last),
                    const SizedBox(height: 14),
                  ],
                  _soloPlayStyleCard(),
                  const SizedBox(height: 14),
                  _lastTenAndLeaderboardCard(lastTen, submittedLeaderboard),
                  const SizedBox(height: 14),
                  NdrlSponsorAdWidget(
                    placement: 'practice_tree',
                    isActive: adCanRotate,
                    heading: 'PRACTICE TREE PARTNER',
                  ),
                  const SizedBox(height: 14),
                  _stagingAndHandCard(),
                  const SizedBox(height: 16),
                  _recentRunsSection(modeRuns),
                ],
              );
            },
          ),
        ),
        if (_splashAd != null)
          Positioned.fill(
            child: PracticeTreeSponsorSplashOverlay(
              ad: _splashAd!,
              onDismissed: () {
                if (mounted) {
                  setState(() => _splashAd = null);
                }
              },
            ),
          ),
      ],
    );
  }

  Widget _modeAndDelayCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<TreeMode>(
            segments: const [
              ButtonSegment<TreeMode>(
                value: TreeMode.sportsman,
                label: Text('SPORTSMAN (.500)'),
              ),
              ButtonSegment<TreeMode>(
                value: TreeMode.pro,
                label: Text('PRO (.400)'),
              ),
            ],
            selected: <TreeMode>{_engine.mode},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                _engine.setMode(selection.first);
                _drillRuns.clear();
                _currentGreenStreak = 0;
                unawaited(_loadBestStreak());
              }
            },
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'DELAY (.000 – ${_engine.formattedMaxDialIn})',
                      style: const TextStyle(
                        color: _gold,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.0,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '+ adds delay (if too fast) · - removes delay (if too slow)',
                      style: TextStyle(
                        color: Colors.white70,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                _engine.formattedDialIn,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _stepButton(
                '-.010',
                _engine.dialInMs > 0
                    ? () => _engine.setDialInMs(_engine.dialInMs - 10)
                    : null,
              ),
              _stepButton(
                '-.001',
                _engine.dialInMs > 0
                    ? () => _engine.setDialInMs(_engine.dialInMs - 1)
                    : null,
              ),
              _stepButton(
                '+.001',
                _engine.dialInMs < _engine.maxDialInMs
                    ? () => _engine.setDialInMs(_engine.dialInMs + 1)
                    : null,
              ),
              _stepButton(
                '+.010',
                _engine.dialInMs < _engine.maxDialInMs
                    ? () => _engine.setDialInMs(_engine.dialInMs + 10)
                    : null,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepButton(String label, VoidCallback? onPressed) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: _gold,
        disabledForegroundColor: Colors.white24,
        side: BorderSide(
          color: onPressed != null ? Colors.white24 : Colors.white10,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
      ),
    );
  }

  Widget _treeAndLaunchRow() {
    final bulbs = _engine.bulbs;
    final isHolding =
        _engine.phase != TreePhase.idle && _engine.phase != TreePhase.finished;
    final isLeftHanded = _engine.handedness == TreeHandedness.leftHanded;

    final leftLane = isLeftHanded ? bulbs.playerLane : bulbs.opponentLane;
    final rightLane = isLeftHanded ? bulbs.opponentLane : bulbs.playerLane;

    final statusText = switch (_engine.phase) {
      TreePhase.idle => 'HOLD TRANSBRAKE TO STAGE',
      TreePhase.waitingOpponent => 'STAGED · WATCH THE TREE',
      TreePhase.adjustingFinger => 'STAGED · WATCH THE TREE',
      TreePhase.armed => 'STAGED · WATCH THE TREE',
      TreePhase.running => 'RELEASE ON TRIGGER AMBER',
      TreePhase.delayHolding => 'DELAY BOX HOLDING',
      TreePhase.finished => 'HOLD AGAIN FOR NEXT PASS',
    };

    final subHintText = isHolding
        ? 'Keep your eyes on the tree — release on your trigger light'
        : 'Pre-stage stays lit. Hold transbrake button to stage & launch';

    final treeWidget = DragTreeGraphic(
      isLeftHanded: isLeftHanded,
      leftLane: leftLane,
      rightLane: rightLane,
      amberColor: _amber,
      greenColor: _green,
      redColor: _red,
      goldColor: _gold,
    );

    final launchWidget = Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white12, width: 1.5),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            TransbrakeButton(
              isPressed: isHolding,
              onPressDown: () {
                if (!isHolding) _engine.pressTransbrake();
              },
              onRelease: () {
                if (isHolding) _engine.releaseTransbrake();
              },
            ),
            const SizedBox(height: 14),
            Text(
              statusText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.4,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              subHintText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white60,
                fontSize: 12,
                height: 1.25,
              ),
            ),
          ],
        ),
      ),
    );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: isLeftHanded
            ? [launchWidget, const SizedBox(width: 12), treeWidget]
            : [treeWidget, const SizedBox(width: 12), launchWidget],
      ),
    );
  }

  Widget _lastRunCard(PracticeRunResult run) {
    final rtColor = run.isRedLight ? _red : _green;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: rtColor, width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                run.isRedLight
                    ? 'LAST RUN · RED LIGHT FOUL'
                    : 'LAST RUN · GREEN',
                style: TextStyle(
                  color: rtColor,
                  fontWeight: FontWeight.w900,
                  fontSize: 13,
                  letterSpacing: 0.8,
                ),
              ),
              const Spacer(),
              Text(
                'Delay: ${run.formattedDialIn}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: _metricTile(
              'REACTION TIME',
              run.formattedRt,
              rtColor,
              subtitle: run.isRedLight
                  ? 'Red Light Penalty: +${run.formattedScoredRt}'
                  : null,
            ),
          ),
        ],
      ),
    );
  }

  Widget _soloPlayStyleCard() {
    final greens = _drillRuns
        .where((r) => !r.isRedLight)
        .map((r) => r.reactionTimeMs)
        .toList(growable: false);
    final bestGreenMs = greens.isEmpty
        ? null
        : greens.reduce((a, b) => a < b ? a : b);
    final spreadMs = greens.length < 2
        ? null
        : (greens.reduce((a, b) => a > b ? a : b) -
              greens.reduce((a, b) => a < b ? a : b));
    final drillAvgMs = _drillRuns.isEmpty
        ? null
        : _drillRuns
                  .map((r) => r.scoredReactionTimeMs)
                  .reduce((a, b) => a + b) /
              _drillRuns.length;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Text(
                'SOLO PLAY STYLE',
                style: TextStyle(
                  color: _gold,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
              const Spacer(),
              if (_playStyle != _SoloPlayStyle.lastTen)
                TextButton(
                  onPressed: _resetDrill,
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white60,
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(48, 26),
                  ),
                  child: const Text('RESET', style: TextStyle(fontSize: 11)),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final style in _SoloPlayStyle.values)
                ChoiceChip(
                  label: Text(
                    style.label,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: _playStyle == style ? Colors.black : Colors.white70,
                    ),
                  ),
                  selected: _playStyle == style,
                  selectedColor: _gold,
                  backgroundColor: _bg,
                  side: BorderSide(
                    color: _playStyle == style ? _gold : Colors.white12,
                  ),
                  onSelected: (_) => _selectPlayStyle(style),
                ),
            ],
          ),
          if (_playStyle == _SoloPlayStyle.bestOfFive) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _metricTile(
                    'PASSES',
                    '${_drillRuns.length} / 5',
                    _drillRuns.length >= 5 ? _gold : Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _metricTile(
                    'BEST GREEN',
                    bestGreenMs == null
                        ? '--'
                        : PracticeRunResult.formatDragSeconds(bestGreenMs),
                    _green,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _metricTile(
                    'SESSION AVG',
                    _formatAvg(drillAvgMs),
                    Colors.white,
                  ),
                ),
              ],
            ),
            if (_drillRuns.length >= 5)
              const Padding(
                padding: EdgeInsets.only(top: 6),
                child: Text(
                  '5-pass session complete! Next pass starts a fresh Best of 5.',
                  style: TextStyle(color: _gold, fontSize: 11.5),
                ),
              ),
          ] else if (_playStyle == _SoloPlayStyle.greenStreak) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _metricTile(
                    'CURRENT STREAK',
                    '$_currentGreenStreak',
                    _currentGreenStreak > 0 ? _green : Colors.white70,
                    subtitle: 'Any red light resets to 0',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _metricTile(
                    'PERSONAL BEST',
                    '$_bestGreenStreak',
                    _gold,
                    subtitle: '${_engine.mode.label} record',
                  ),
                ),
              ],
            ),
          ] else if (_playStyle == _SoloPlayStyle.spreadDrill) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _metricTile(
                    'PASSES',
                    '${_drillRuns.length} / 5',
                    _drillRuns.length >= 5 ? _gold : Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _metricTile(
                    'GREEN SPREAD',
                    spreadMs == null
                        ? '--'
                        : PracticeRunResult.formatDragSeconds(spreadMs),
                    _green,
                    subtitle: 'Max − Min green',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _metricTile(
                    'GREENS',
                    '${greens.length} / ${_drillRuns.length}',
                    Colors.white,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _lastTenAndLeaderboardCard(
    TreeStatsSummary lastTen,
    TreeStatsSummary? submittedLeaderboard,
  ) {
    final count = lastTen.totalRuns;
    final requiredPasses = _engine.config.lastTenWindowSize;
    final remaining = (requiredPasses - count).clamp(0, requiredPasses);
    final canSubmit = _engine.canSubmitLastTenAverage;
    final penaltyLabel = '+${_engine.formattedRedLightPenalty} + deep red';

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: _summaryBox(
                  title: count >= requiredPasses
                      ? 'ROLLING LAST $requiredPasses AVG'
                      : 'LAST $count/$requiredPasses AVG',
                  avgText: _formatAvg(lastTen.averageScoredRtMs),
                  subtitle: count == 0
                      ? 'Run $requiredPasses passes to unlock leaderboard'
                      : '${lastTen.greenRuns}/$count green · Red = $penaltyLabel',
                  accent: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _summaryBox(
                  title: 'LEADERBOARD AVG',
                  avgText: _formatAvg(submittedLeaderboard?.averageScoredRtMs),
                  subtitle: submittedLeaderboard == null
                      ? 'Not submitted yet'
                      : 'From ${submittedLeaderboard.totalRuns} passes (red light penalty)',
                  accent: _gold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: (canSubmit && !_engine.isSubmittingLeaderboard)
                ? _handleLeaderboardSubmit
                : null,
            icon: const Icon(Icons.leaderboard),
            label: Text(
              _engine.isSubmittingLeaderboard
                  ? 'SUBMITTING TO LEADERBOARD...'
                  : canSubmit
                      ? 'SUBMIT LAST $requiredPasses AVG TO LEADERBOARD'
                      : 'RUN $remaining MORE ${remaining == 1 ? 'PASS' : 'PASSES'} ($count/$requiredPasses)',
              style: const TextStyle(fontWeight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
              disabledBackgroundColor: Colors.white12,
              disabledForegroundColor: Colors.white38,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openLeaderboard,
                  icon: const Icon(Icons.leaderboard, size: 18),
                  label: Text(
                    _engine.remoteLeaderboard.isEmpty
                        ? 'LEADERBOARD'
                        : 'LEADERBOARD (${_engine.remoteLeaderboard.length})',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _gold,
                    side: const BorderSide(color: Colors.white24),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _openTournaments,
                  icon: const Icon(Icons.emoji_events, size: 18),
                  label: const Text(
                    'TOURNAMENTS',
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _gold,
                    side: BorderSide(color: _gold.withValues(alpha: 0.6)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _openLiveH2h,
            icon: const Icon(Icons.flash_on, size: 18),
            label: const Text(
              'LIVE HEAD-TO-HEAD STAGING LANES',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 12.5),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              backgroundColor: _red.withValues(alpha: 0.22),
              side: const BorderSide(color: _red),
              padding: const EdgeInsets.symmetric(vertical: 11),
            ),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _openHowTo,
            icon: const Icon(Icons.help_outline, size: 18),
            label: const Text(
              'HOW TO USE & SCORING GUIDE',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white70,
              side: const BorderSide(color: Colors.white24),
              padding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricTile(
    String label,
    String value,
    Color valueColor, {
    String? subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: Colors.white54,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 24,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                color: Colors.amberAccent,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryBox({
    required String title,
    required String avgText,
    required String subtitle,
    required Color accent,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(
              color: accent,
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            avgText,
            style: TextStyle(
              color: accent,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          Text(
            subtitle,
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _stagingAndHandCard() {
    final isStageFirst = _engine.stageOrder == StageOrderPreference.stageFirst;
    final isRightHanded = _engine.handedness == TreeHandedness.rightHanded;

    return Container(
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
            'STAGING & HAND SETUP',
            style: TextStyle(
              color: _gold,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 10),
          SegmentedButton<StageOrderPreference>(
            segments: const [
              ButtonSegment<StageOrderPreference>(
                value: StageOrderPreference.stageFirst,
                label: Text('Stage 1st'),
              ),
              ButtonSegment<StageOrderPreference>(
                value: StageOrderPreference.stageSecond,
                label: Text('Stage 2nd'),
              ),
            ],
            selected: <StageOrderPreference>{_engine.stageOrder},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                _engine.setStageOrder(selection.first);
              }
            },
          ),
          const SizedBox(height: 4),
          Text(
            isStageFirst
                ? 'You light Stage first; the other car pulls in randomly 0.6s–1.8s later.'
                : 'The other car stages first; the tree arms as soon as you stage.',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const SizedBox(height: 12),
          SegmentedButton<TreeHandedness>(
            segments: const [
              ButtonSegment<TreeHandedness>(
                value: TreeHandedness.rightHanded,
                label: Text('Right-Hand'),
              ),
              ButtonSegment<TreeHandedness>(
                value: TreeHandedness.leftHanded,
                label: Text('Left-Hand'),
              ),
            ],
            selected: <TreeHandedness>{_engine.handedness},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                _engine.setHandedness(selection.first);
              }
            },
          ),
          const SizedBox(height: 4),
          Text(
            isRightHanded
                ? 'Transbrake button on the right; your lane bulbs on the right side of the tree.'
                : 'Transbrake button on the left; your lane bulbs on the left side of the tree.',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          const Divider(color: Colors.white12, height: 20),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeTrackColor: _gold,
            title: const Text(
              'Randomize staging drop delay',
              style: TextStyle(color: Colors.white, fontSize: 13.5),
            ),
            subtitle: const Text(
              'Varies the pause after both cars stage before the tree drops',
              style: TextStyle(color: Colors.white60, fontSize: 11.5),
            ),
            value: _engine.randomizeDropDelay,
            onChanged: _engine.setRandomizeDropDelay,
          ),
        ],
      ),
    );
  }

  Widget _recentRunsSection(List<PracticeRunResult> runs) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'RECENT PASSES',
          style: TextStyle(
            color: _gold,
            fontSize: 13,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 8),
        if (runs.isEmpty)
          const Text(
            'No passes recorded yet in this tree mode.',
            style: TextStyle(color: Colors.white60),
          )
        else
          ...runs
              .take(10)
              .map(
                (run) => Card(
                  color: _surface,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(
                      run.isRedLight ? Icons.cancel : Icons.check_circle,
                      color: run.isRedLight ? _red : _green,
                    ),
                    title: Text(
                      run.isRedLight
                          ? 'RT ${run.formattedRt}  •  Penalty +${run.formattedScoredRt}'
                          : 'RT ${run.formattedRt}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      'Delay ${run.formattedDialIn}',
                      style: const TextStyle(color: Colors.white60),
                    ),
                  ),
                ),
              ),
      ],
    );
  }
}
