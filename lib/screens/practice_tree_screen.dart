import 'dart:async';

import 'package:flutter/material.dart';

import '../features/practice_tree/tree_engine.dart';
import '../features/practice_tree/tree_models.dart';
import '../models/sponsor_ad.dart';
import '../services/auth_service.dart';
import '../widgets/practice_tree_sponsor_splash.dart';
import '../widgets/practice_tree_widgets.dart';
import '../widgets/sponsor_ad_widget.dart';
import 'live_h2h_lobby_screen.dart';
import 'login_screen.dart';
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

class _PracticeTreeScreenState extends State<PracticeTreeScreen> {
  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);
  static const Color _red = Color(0xFFB91C1C);
  static const Color _green = Color(0xFF16A34A);
  static const Color _amber = Color(0xFFF59E0B);

  late final PracticeTreeEngine _engine = PracticeTreeEngine(
    authService: widget.authService,
  );

  SponsorAd? _splashAd;

  @override
  void initState() {
    super.initState();
    unawaited(_maybeShowSponsorSplash());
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
            'Sign in with your NDRL member account to post your 10-pass worst-ball average under your verified member name.',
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
            title: const Text(
              'PRACTICE TREE',
              style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.2),
            ),
            actions: [
              IconButton(
                tooltip: 'Live Head-to-Head',
                icon: const Icon(Icons.flash_on, color: _gold),
                onPressed: _openLiveH2h,
              ),
              IconButton(
                tooltip: 'Tournaments',
                icon: const Icon(Icons.emoji_events, color: _gold),
                onPressed: _openTournaments,
              ),
              IconButton(
                tooltip: 'Leaderboard',
                icon: const Icon(Icons.leaderboard),
                onPressed: _openLeaderboard,
              ),
              IconButton(
                tooltip: 'Reset tree',
                icon: const Icon(Icons.refresh),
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
                    Row(
                      children: [
                        const Text(
                          'DIAL-IN (FROM .000)',
                          style: TextStyle(
                            color: _gold,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: _bg,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: Colors.white12),
                          ),
                          child: Text(
                            'Base ${_engine.formattedHumanBaseline}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      '+ adds time (if too fast) · - removes time (if too slow)',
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
                () => _engine.setDialInMs(_engine.dialInMs - 10),
              ),
              _stepButton(
                '-.001',
                () => _engine.setDialInMs(_engine.dialInMs - 1),
              ),
              _stepButton(
                '+.001',
                () => _engine.setDialInMs(_engine.dialInMs + 1),
              ),
              _stepButton(
                '+.010',
                () => _engine.setDialInMs(_engine.dialInMs + 10),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepButton(String label, VoidCallback onPressed) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: _gold,
        side: const BorderSide(color: Colors.white24),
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
                'Dial-in: ${run.formattedDialIn}',
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _metricTile(
                  'DIALED RT',
                  run.formattedRt,
                  rtColor,
                  subtitle: run.isRedLight
                      ? 'Worst-ball: +${run.formattedScoredRt}'
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _metricTile(
                  'TRIGGER RT',
                  run.formattedTriggerRt,
                  _gold,
                  subtitle: 'Base ${run.formattedBaseline}',
                ),
              ),
            ],
          ),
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
                      : 'From ${submittedLeaderboard.totalRuns} passes (worst-ball)',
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
                          ? 'RT ${run.formattedRt}  •  Scored +${run.formattedScoredRt}'
                          : 'RT ${run.formattedRt}  •  Trigger ${run.formattedTriggerRt}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    subtitle: Text(
                      'Dial-in ${run.formattedDialIn}  •  Trigger ${run.formattedTriggerRt}',
                      style: const TextStyle(color: Colors.white60),
                    ),
                  ),
                ),
              ),
      ],
    );
  }
}
