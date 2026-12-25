import 'dart:async';

import 'package:flutter/material.dart';

import '../features/practice_tree/practice_tree_api_service.dart';
import '../features/practice_tree/tournament_models.dart';
import '../features/practice_tree/tournament_session_controller.dart';
import '../features/practice_tree/tree_engine.dart';
import '../features/practice_tree/tree_models.dart';
import '../services/auth_service.dart';
import '../widgets/practice_tree_widgets.dart';
import '../widgets/sponsor_ad_widget.dart';

class TournamentRunScreen extends StatefulWidget {
  const TournamentRunScreen({
    super.key,
    required this.authService,
    required this.tournament,
    required this.contextType,
    this.matchId,
    this.initialMatch,
    this.opponentName,
    this.roundLabel,
  });

  final AuthService authService;
  final PracticeTreeTournament tournament;
  final String contextType; // 'qualifying' | 'match'
  final int? matchId;
  final TournamentMatch? initialMatch;
  final String? opponentName;
  final String? roundLabel;

  @override
  State<TournamentRunScreen> createState() => _TournamentRunScreenState();
}

class _TournamentRunScreenState extends State<TournamentRunScreen> {
  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);
  static const Color _red = Color(0xFFB91C1C);
  static const Color _green = Color(0xFF16A34A);
  static const Color _amber = Color(0xFFF59E0B);

  late final PracticeTreeApiService _api = PracticeTreeApiService(
    authService: widget.authService,
  );
  late final TournamentSessionController _controller =
      TournamentSessionController(
    api: _api,
    tournament: widget.tournament,
    contextType: widget.contextType,
    matchId: widget.matchId,
    initialMatch: widget.initialMatch,
  );

  PracticeTreeEngine? _engine;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _initSession();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _initSession() async {
    final effectiveDial = await _controller.initialize();
    if (!mounted) return;
    if (effectiveDial == null) return;

    final t = _controller.tournament;
    final engine = PracticeTreeEngine(
      authService: widget.authService,
      apiService: _api,
      initialMode: t.mode,
      config: t.toTreeConfig(),
      overrideInitialDialInMs: effectiveDial,
      competitionMode: true,
      lockMode: true,
      forceRandomizeDropDelay: t.forceRandomDropDelay,
      allowDialInAdjust: t.allowDialInAdjust,
      onRunCompleted: (run) {
        unawaited(_controller.recordRun(run));
      },
    );
    await engine.restorePersistedSettings();
    if (!mounted) {
      engine.dispose();
      return;
    }
    setState(() {
      _engine = engine;
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _engine?.dispose();
    _controller.dispose();
    _api.dispose();
    super.dispose();
  }

  int? get _myAccountId {
    final raw = widget.authService.account?['account_id'];
    if (raw is int) return raw;
    return int.tryParse(raw?.toString() ?? '');
  }

  Future<bool> _confirmLeaveMidSession() async {
    if (!_controller.isReady || _controller.isFinished) {
      return true;
    }
    final shouldLeave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _surface,
        title: const Text(
          'Leave Tournament Session?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
        ),
        content: Text(
          'Your ${_controller.passesCompleted} recorded pass${_controller.passesCompleted == 1 ? '' : 'es'} '
          'are already saved on the server. You can return and resume from Pass #${_controller.nextPassNumber} '
          'before the deadline, or an unfinished round will be scored as a DNS / Broke Bye.',
          style: const TextStyle(color: Colors.white70, height: 1.35),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Stay', style: TextStyle(color: _gold)),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: _red,
              foregroundColor: Colors.white,
            ),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    return shouldLeave == true;
  }

  @override
  Widget build(BuildContext context) {
    final titleText = widget.contextType == 'qualifying'
        ? 'OFFICIAL QUALIFYING'
        : (widget.roundLabel?.toUpperCase() ?? 'TOURNAMENT MATCH');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final canLeave = await _confirmLeaveMidSession();
        if (canLeave && context.mounted) {
          Navigator.of(context).pop(true);
        }
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          foregroundColor: Colors.white,
          title: Text(
            titleText,
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              letterSpacing: 1.1,
              fontSize: 16,
            ),
          ),
        ),
        body: ListenableBuilder(
          listenable: _controller,
          builder: (context, _) {
            if (_controller.isInitializing) {
              return const Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(color: _gold),
                    SizedBox(height: 14),
                    Text(
                      'Locking official session on server...',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                ),
              );
            }

            if (!_controller.isReady || _engine == null) {
              return Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline, color: _red, size: 48),
                      const SizedBox(height: 12),
                      Text(
                        _controller.error ?? 'Unable to start tournament session.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontSize: 15),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton(
                        onPressed: () => Navigator.of(context).pop(false),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _gold,
                          foregroundColor: Colors.black,
                        ),
                        child: const Text('Back to Tournament'),
                      ),
                    ],
                  ),
                ),
              );
            }

            return ListenableBuilder(
              listenable: _engine!,
              builder: (context, _) {
                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _sessionHudCard(),
                    const SizedBox(height: 12),
                    if (_controller.error != null || _controller.hasPendingPass) ...[
                      _syncErrorCard(),
                      const SizedBox(height: 12),
                    ],
                    if (_controller.isFinished) ...[
                      _finishedSummaryCard(),
                      const SizedBox(height: 14),
                      const NdrlSponsorAdWidget(
                        placement: 'practice_tree',
                        isActive: true,
                        heading: 'ROUND PRESENTED BY',
                      ),
                      const SizedBox(height: 14),
                    ] else ...[
                      _treeAndLaunchRow(_engine!),
                      const SizedBox(height: 12),
                      _dialInAndRulesCard(_engine!),
                      const SizedBox(height: 12),
                      _comfortPrefsCard(_engine!),
                      const SizedBox(height: 14),
                    ],
                    _passesReceiptSection(),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _sessionHudCard() {
    final t = _controller.tournament;
    final s = _controller.session!;
    final deadline = _controller.deadlineUtc;
    final remaining = deadline?.difference(DateTime.now().toUtc());
    final strikeWarning = _controller.isOnFinalRedLightWarning;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: _controller.isForfeited
              ? _red
              : (_controller.isFinished
                  ? _green
                  : (strikeWarning ? _amber : _gold.withValues(alpha: 0.45))),
          width: 1.5,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.contextType == 'qualifying'
                          ? (t.qualifyingAttemptsAllowed > 1
                              ? '${t.mode.label} · Qualifying Attempt ${s.attemptNumber} of ${t.qualifyingAttemptsAllowed}'
                              : '${t.mode.label} · Single Official Qualifying')
                          : '${t.mode.label} · vs ${widget.opponentName ?? 'Opponent'}',
                      style: const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (remaining != null && !_controller.isFinished)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: _bg,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: Text(
                    formatCountdownDuration(remaining),
                    style: const TextStyle(
                      color: _gold,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          // Pass progress dots
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: List<Widget>.generate(t.passCount, (idx) {
              final passNum = idx + 1;
              TournamentPassRecord? rec;
              for (final p in _controller.passes) {
                if (p.passNumber == passNum) {
                  rec = p;
                  break;
                }
              }
              final isCurrent = !_controller.isFinished &&
                  passNum == _controller.nextPassNumber;
              Color fill = _bg;
              Color border = Colors.white24;
              Color textCol = Colors.white54;
              if (rec != null) {
                fill = rec.isRedLight ? _red : _green;
                border = Colors.white70;
                textCol = Colors.white;
              } else if (isCurrent) {
                fill = _gold.withValues(alpha: 0.22);
                border = _gold;
                textCol = _gold;
              }
              return Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: border, width: isCurrent ? 2 : 1),
                ),
                child: Text(
                  '$passNum',
                  style: TextStyle(
                    color: textCol,
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _hudMetric(
                  'PASSES',
                  '${s.passesCompleted}/${t.passCount}',
                  Colors.white,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _hudMetric(
                  'RED LIGHTS',
                  '${s.redLightCount}/${t.maxRedLights}',
                  s.redLightCount > t.maxRedLights
                      ? _red
                      : (strikeWarning ? _amber : Colors.white),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _hudMetric(
                  'WORST-BALL AVG',
                  s.formattedAvgScored,
                  _gold,
                ),
              ),
            ],
          ),
          if (strikeWarning) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _amber.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _amber.withValues(alpha: 0.65)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.warning_amber_rounded, color: _amber, size: 18),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'FINAL WARNING: Next red light triggers an immediate Auto-Forfeit.',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (_controller.wasResumed && !_controller.isFinished) ...[
            const SizedBox(height: 8),
            Text(
              'Resumed server session at Pass #${_controller.nextPassNumber}. Previous passes are locked.',
              style: const TextStyle(color: Colors.white60, fontSize: 11.5),
            ),
          ],
        ],
      ),
    );
  }

  Widget _hudMetric(String label, String value, Color valueColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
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
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              color: valueColor,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }

  Widget _syncErrorCard() {
    final pending = _controller.pendingPass;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFF3B1111),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _red),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            _controller.error ??
                'Pass #${pending?.passNumber ?? ''} has not synced to server yet.',
            style: const TextStyle(color: Colors.white, fontSize: 13),
          ),
          if (pending != null) ...[
            const SizedBox(height: 10),
            ElevatedButton.icon(
              onPressed:
                  _controller.isSyncingPass ? null : _controller.retryPendingPass,
              icon: const Icon(Icons.cloud_upload),
              label: Text(
                _controller.isSyncingPass
                    ? 'SAVING PASS #${pending.passNumber}...'
                    : 'RETRY SAVE PASS #${pending.passNumber}',
                style: const TextStyle(fontWeight: FontWeight.w900),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: _gold,
                foregroundColor: Colors.black,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _treeAndLaunchRow(PracticeTreeEngine engine) {
    final bulbs = engine.bulbs;
    final isHolding =
        engine.phase != TreePhase.idle && engine.phase != TreePhase.finished;
    final isLeftHanded = engine.handedness == TreeHandedness.leftHanded;
    final canPress = _controller.canLaunchNextPass;

    final leftLane = isLeftHanded ? bulbs.playerLane : bulbs.opponentLane;
    final rightLane = isLeftHanded ? bulbs.opponentLane : bulbs.playerLane;

    final statusText = _controller.isSyncingPass
        ? 'SAVING PASS #${_controller.pendingPass?.passNumber ?? _controller.nextPassNumber}...'
        : _controller.hasPendingPass
            ? 'RETRY SAVE BEFORE NEXT PASS'
            : switch (engine.phase) {
                TreePhase.idle => 'HOLD TRANSBRAKE · PASS #${_controller.nextPassNumber}',
                TreePhase.waitingOpponent => 'STAGED · WATCH THE TREE',
                TreePhase.adjustingFinger => 'STAGED · WATCH THE TREE',
                TreePhase.armed => 'STAGED · WATCH THE TREE',
                TreePhase.running => 'RELEASE ON TRIGGER AMBER',
                TreePhase.delayHolding => 'DELAY BOX HOLDING',
                TreePhase.finished =>
                  'HOLD FOR PASS #${_controller.nextPassNumber}',
              };

    final subHintText = _controller.isSyncingPass
        ? 'Persisting pass to NDRL server...'
        : isHolding
            ? 'Official tournament pass — release on your trigger amber'
            : 'Every pass saves live to the server. No rolling re-tries.';

    final oppLabel = widget.contextType == 'qualifying'
        ? 'QUAL'
        : (widget.opponentName?.split(' ').first.toUpperCase() ?? 'OPP');

    final treeWidget = DragTreeGraphic(
      isLeftHanded: isLeftHanded,
      leftLane: leftLane,
      rightLane: rightLane,
      opponentLabel: oppLabel,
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
              enabled: canPress || isHolding,
              onPressDown: () {
                if (canPress && !isHolding) engine.pressTransbrake();
              },
              onRelease: () {
                if (isHolding) engine.releaseTransbrake();
              },
            ),
            const SizedBox(height: 14),
            if (_controller.isSyncingPass)
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: _gold,
                  ),
                ),
              ),
            Text(
              statusText,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 13.5,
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
                fontSize: 11.5,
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

  Widget _dialInAndRulesCard(PracticeTreeEngine engine) {
    final t = _controller.tournament;
    final isHolding =
        engine.phase != TreePhase.idle && engine.phase != TreePhase.finished;
    final canAdjust =
        t.allowDialInAdjust && !isHolding && !_controller.isSyncingPass;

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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          'DIAL-IN (MAX ±${t.formattedMaxDialIn})',
                          style: const TextStyle(
                            color: _gold,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      t.allowDialInAdjust
                          ? 'Adjustable between passes · Drop delay randomized'
                          : 'Dial-in locked for this tournament',
                      style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                engine.formattedDialIn,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          if (t.allowDialInAdjust) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _stepButton(
                  '-.010',
                  (canAdjust && engine.dialInMs > -t.maxDialInMs)
                      ? () => engine.setDialInMs(engine.dialInMs - 10)
                      : null,
                ),
                _stepButton(
                  '-.001',
                  (canAdjust && engine.dialInMs > -t.maxDialInMs)
                      ? () => engine.setDialInMs(engine.dialInMs - 1)
                      : null,
                ),
                _stepButton(
                  '+.001',
                  (canAdjust && engine.dialInMs < t.maxDialInMs)
                      ? () => engine.setDialInMs(engine.dialInMs + 1)
                      : null,
                ),
                _stepButton(
                  '+.010',
                  (canAdjust && engine.dialInMs < t.maxDialInMs)
                      ? () => engine.setDialInMs(engine.dialInMs + 10)
                      : null,
                ),
              ],
            ),
          ],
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
          color: onPressed == null ? Colors.white10 : Colors.white24,
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      ),
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
      ),
    );
  }

  Widget _comfortPrefsCard(PracticeTreeEngine engine) {
    return Container(
      padding: const EdgeInsets.all(12),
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
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.9,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: SegmentedButton<StageOrderPreference>(
                  segments: const [
                    ButtonSegment<StageOrderPreference>(
                      value: StageOrderPreference.stageFirst,
                      label: Text('Stage 1st', style: TextStyle(fontSize: 12)),
                    ),
                    ButtonSegment<StageOrderPreference>(
                      value: StageOrderPreference.stageSecond,
                      label: Text('Stage 2nd', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                  selected: <StageOrderPreference>{engine.stageOrder},
                  onSelectionChanged: (s) {
                    if (s.isNotEmpty) engine.setStageOrder(s.first);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: SegmentedButton<TreeHandedness>(
                  segments: const [
                    ButtonSegment<TreeHandedness>(
                      value: TreeHandedness.rightHanded,
                      label: Text('Right', style: TextStyle(fontSize: 12)),
                    ),
                    ButtonSegment<TreeHandedness>(
                      value: TreeHandedness.leftHanded,
                      label: Text('Left', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                  selected: <TreeHandedness>{engine.handedness},
                  onSelectionChanged: (s) {
                    if (s.isNotEmpty) engine.setHandedness(s.first);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _finishedSummaryCard() {
    final s = _controller.session!;
    final match = _controller.match;
    final myAccountId = _myAccountId;
    final mySide = match?.sideForAccount(myAccountId);
    final oppSide = match?.opponentForAccount(myAccountId);

    String headline;
    String subtext;
    Color accent;

    final t = _controller.tournament;
    final remainingAttempts =
        (t.qualifyingAttemptsAllowed - s.attemptNumber).clamp(0, 99);
    if (s.isForfeitedStatus) {
      headline = 'AUTO-FORFEIT ON PASS #${s.forfeitPassNumber ?? s.passesCompleted}';
      subtext = widget.contextType == 'qualifying' && remainingAttempts > 0
          ? 'Exceeded ${_controller.maxRedLights} red lights on Attempt #${s.attemptNumber}. Your best earlier qualifying score (if any) is preserved, and you have $remainingAttempts attempt${remainingAttempts == 1 ? '' : 's'} remaining.'
          : 'Exceeded ${_controller.maxRedLights} red lights. Your final worst-ball average is ${s.formattedAvgScored}.';
      accent = _red;
    } else if (widget.contextType == 'qualifying') {
      headline = t.qualifyingAttemptsAllowed > 1
          ? 'ATTEMPT #${s.attemptNumber} COMPLETE · ${s.formattedAvgScored}'
          : 'QUALIFYING COMPLETE · ${s.formattedAvgScored}';
      subtext = remainingAttempts > 0
          ? '${s.greenCount}/${s.passesCompleted} green · ${s.redLightCount} red. Your best qualifying attempt sets your seed — you still have $remainingAttempts attempt${remainingAttempts == 1 ? '' : 's'} left!'
          : '${s.greenCount}/${s.passesCompleted} green · ${s.redLightCount} red. Check the Qualifying tab for your ladder seed!';
      accent = _green;
    } else if (match != null && match.isCompleted && mySide != null) {
      final won = match.winnerEntryId == mySide.entryId;
      headline = won ? 'MATCH WINNER!' : 'ELIMINATED';
      final oppAvg = oppSide?.session?.formattedAvgScored ?? '--';
      subtext = won
          ? 'You defeated ${oppSide?.displayName ?? 'Opponent'} (${s.formattedAvgScored} vs $oppAvg · ${match.winReasonLabel}).'
          : '${oppSide?.displayName ?? 'Opponent'} took the win ($oppAvg vs ${s.formattedAvgScored} · ${match.winReasonLabel}).';
      accent = won ? _gold : _red;
    } else {
      headline = 'MATCH RUN COMPLETE · ${s.formattedAvgScored}';
      subtext =
          'Waiting on ${widget.opponentName ?? 'your opponent'} to finish before the daily cutoff. Results will reveal as soon as both finish.';
      accent = _green;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accent, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                s.isForfeitedStatus
                    ? Icons.cancel
                    : (accent == _gold ? Icons.emoji_events : Icons.check_circle),
                color: accent,
                size: 28,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  headline,
                  style: TextStyle(
                    color: accent,
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            subtext,
            style: const TextStyle(color: Colors.white, fontSize: 13.5, height: 1.35),
          ),
          const SizedBox(height: 14),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.arrow_back),
            label: const Text(
              'RETURN TO TOURNAMENT',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _passesReceiptSection() {
    final passes = _controller.passes.reversed.toList(growable: false);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'OFFICIAL PASSES (SERVER RECORDED)',
          style: TextStyle(
            color: _gold,
            fontSize: 12.5,
            fontWeight: FontWeight.w800,
            letterSpacing: 0.9,
          ),
        ),
        const SizedBox(height: 8),
        if (passes.isEmpty)
          const Text(
            'Hold the transbrake button above to make Pass #1.',
            style: TextStyle(color: Colors.white60),
          )
        else
          ...passes.map((p) {
            final color = p.isRedLight ? _red : _green;
            return Card(
              color: _surface,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(
                  color: p.triggeredForfeit ? _red : Colors.white12,
                ),
              ),
              child: ListTile(
                dense: true,
                leading: CircleAvatar(
                  radius: 15,
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  child: Text(
                    '#${p.passNumber}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                title: Text(
                  p.isRedLight
                      ? 'RED ${p.formattedRt}  •  Scored +${p.formattedScoredRt}${p.triggeredForfeit ? ' (FORFEIT)' : ''}'
                      : 'GREEN ${p.formattedRt}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 13.5,
                  ),
                ),
                subtitle: Text(
                  'Dial-in ${p.formattedDialIn}',
                  style: const TextStyle(color: Colors.white60, fontSize: 12),
                ),
                trailing: const Icon(
                  Icons.cloud_done,
                  color: _green,
                  size: 18,
                ),
              ),
            );
          }),
      ],
    );
  }
}
