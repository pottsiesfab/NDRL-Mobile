import 'package:flutter/material.dart';

import '../features/practice_tree/tree_engine.dart';
import '../features/practice_tree/tree_models.dart';
import '../services/auth_service.dart';
import 'login_screen.dart';
import 'practice_tree_leaderboard_screen.dart';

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
    return Scaffold(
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
              _stagingAndHandCard(),
              const SizedBox(height: 16),
              _recentRunsSection(modeRuns),
            ],
          );
        },
      ),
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

    final treeWidget = _DragTreeGraphic(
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
            _TransbrakeButton(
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
          OutlinedButton.icon(
            onPressed: _openLeaderboard,
            icon: const Icon(Icons.emoji_events, size: 18),
            label: Text(
              _engine.remoteLeaderboard.isEmpty
                  ? 'VIEW LEADERBOARD'
                  : 'VIEW LEADERBOARD (${_engine.remoteLeaderboard.length} RACERS)',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: _gold,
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

/// Realistic CNC-billet & red mushroom-cap drag racing transbrake switch.
/// Stays rock-solid (zero flickering or blinking) while held down during the tree sequence.
class _TransbrakeButton extends StatelessWidget {
  const _TransbrakeButton({
    required this.isPressed,
    required this.onPressDown,
    required this.onRelease,
  });

  final bool isPressed;
  final VoidCallback onPressDown;
  final VoidCallback onRelease;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (_) => onPressDown(),
      onPointerUp: (_) => onRelease(),
      onPointerCancel: (_) => onRelease(),
      child: SizedBox(
        width: 146,
        height: 146,
        child: CustomPaint(
          painter: _TransbrakeSwitchPainter(isPressed: isPressed),
          child: Center(
            child: Transform.translate(
              offset: Offset(0, isPressed ? 2.5 : 0),
              child: const Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'TRANS',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.6,
                      shadows: [
                        Shadow(
                          color: Colors.black87,
                          offset: Offset(0, 1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                  ),
                  Text(
                    'BRAKE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.6,
                      shadows: [
                        Shadow(
                          color: Colors.black87,
                          offset: Offset(0, 1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _TransbrakeSwitchPainter extends CustomPainter {
  const _TransbrakeSwitchPainter({required this.isPressed});

  final bool isPressed;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = size.width * 0.48;

    // 1. Subtle drop shadow under the billet mounting collar
    canvas.drawCircle(
      center.translate(0, 4),
      outerRadius,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.65)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );

    // 2. Brushed aluminum / CNC billet outer bezel ring
    final bezelPaint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color(0xFFE5E7EB),
          Color(0xFF9CA3AF),
          Color(0xFF4B5563),
          Color(0xFFD1D5DB),
        ],
        stops: [0.0, 0.35, 0.72, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: outerRadius));
    canvas.drawCircle(center, outerRadius, bezelPaint);

    // Outer metallic rim stroke
    canvas.drawCircle(
      center,
      outerRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = const Color(0xFF1F2937),
    );

    // 3. Recessed black anodized switch housing collar
    final collarRadius = outerRadius * 0.83;
    canvas.drawCircle(
      center,
      collarRadius,
      Paint()..color = const Color(0xFF121316),
    );

    // Subtle machined inner bevel highlight
    canvas.drawCircle(
      center,
      collarRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = Colors.white.withValues(alpha: 0.16),
    );

    // 4. Red anodized mushroom-cap plunger (depresses slightly without changing state/flickering)
    final capRadius = outerRadius * (isPressed ? 0.69 : 0.72);
    final capCenter = center.translate(0, isPressed ? 2.5 : -1.0);

    // Plunger rim shadow inside collar
    canvas.drawCircle(
      center.translate(0, 2.5),
      outerRadius * 0.72,
      Paint()..color = Colors.black.withValues(alpha: 0.85),
    );

    // Glossy red mushroom cap gradient
    final capPaint = Paint()
      ..shader = RadialGradient(
        center: isPressed ? const Alignment(-0.15, -0.15) : const Alignment(-0.28, -0.32),
        radius: 0.95,
        colors: isPressed
            ? const [
                Color(0xFFDC2626),
                Color(0xFF991B1B),
                Color(0xFF5C0F0F),
              ]
            : const [
                Color(0xFFF87171),
                Color(0xFFDC2626),
                Color(0xFF7F1D1D),
              ],
        stops: const [0.0, 0.55, 1.0],
      ).createShader(Rect.fromCircle(center: capCenter, radius: capRadius));
    canvas.drawCircle(capCenter, capRadius, capPaint);

    // Specular highlight arc across top of red cap
    final highlightRect = Rect.fromCircle(
      center: capCenter.translate(0, -capRadius * 0.06),
      radius: capRadius * 0.84,
    );
    canvas.drawArc(
      highlightRect,
      3.55,
      2.3,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = isPressed ? 1.5 : 2.4
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: isPressed ? 0.18 : 0.36),
    );
  }

  @override
  bool shouldRepaint(covariant _TransbrakeSwitchPainter oldDelegate) {
    return oldDelegate.isPressed != isPressed;
  }
}

/// Renders the drag-racing Christmas tree with:
/// - PRE-STAGE and STAGE crossbars with two bulbs side-by-side per lane
/// - Single bulbs extending out on left & right arms down the NDRL center mast
class _DragTreeGraphic extends StatelessWidget {
  const _DragTreeGraphic({
    required this.isLeftHanded,
    required this.leftLane,
    required this.rightLane,
    required this.amberColor,
    required this.greenColor,
    required this.redColor,
    required this.goldColor,
  });

  final bool isLeftHanded;
  final LaneBulbState leftLane;
  final LaneBulbState rightLane;
  final Color amberColor;
  final Color greenColor;
  final Color redColor;
  final Color goldColor;

  static const Color _mastBlack = Color(0xFF070708);
  static const Color _outlineWhite = Color(0xFFE5E7EB);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 172,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isLeftHanded ? 'YOU' : 'OTHER',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isLeftHanded ? goldColor : Colors.white60,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Text(
                  isLeftHanded ? 'OTHER' : 'YOU',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: isLeftHanded ? Colors.white60 : goldColor,
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          _crossbarSection(
            label: 'PRE-STAGE',
            leftActive: leftLane.preStage,
            rightActive: rightLane.preStage,
          ),
          const SizedBox(height: 4),
          _crossbarSection(
            label: 'STAGE',
            leftActive: leftLane.anyStage,
            rightActive: rightLane.anyStage,
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 6),
            decoration: BoxDecoration(
              color: _mastBlack,
              borderRadius: const BorderRadius.vertical(
                bottom: Radius.circular(8),
              ),
              border: Border.all(color: _outlineWhite.withValues(alpha: 0.35)),
            ),
            child: Column(
              children: [
                _armRow(
                  leftActive: leftLane.amber1,
                  rightActive: rightLane.amber1,
                  color: amberColor,
                  letter: 'N',
                ),
                const SizedBox(height: 5),
                _armRow(
                  leftActive: leftLane.amber2,
                  rightActive: rightLane.amber2,
                  color: amberColor,
                  letter: 'D',
                ),
                const SizedBox(height: 5),
                _armRow(
                  leftActive: leftLane.amber3,
                  rightActive: rightLane.amber3,
                  color: amberColor,
                  letter: 'R',
                ),
                const SizedBox(height: 5),
                _armRow(
                  leftActive: leftLane.green,
                  rightActive: rightLane.green,
                  color: greenColor,
                  letter: 'L',
                ),
                const SizedBox(height: 5),
                _armRow(
                  leftActive: leftLane.red,
                  rightActive: rightLane.red,
                  color: redColor,
                  letter: '',
                ),
              ],
            ),
          ),
          Container(
            width: 14,
            height: 12,
            decoration: const BoxDecoration(
              color: _mastBlack,
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(4)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _crossbarSection({
    required String label,
    required bool leftActive,
    required bool rightActive,
  }) {
    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: _mastBlack,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: _outlineWhite.withValues(alpha: 0.45)),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
              letterSpacing: 1.2,
            ),
          ),
        ),
        const SizedBox(height: 3),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                _bulb(active: leftActive, color: amberColor, size: 17),
                const SizedBox(width: 3),
                _bulb(active: leftActive, color: amberColor, size: 17),
              ],
            ),
            Container(width: 16, height: 17, color: _mastBlack),
            Row(
              children: [
                _bulb(active: rightActive, color: amberColor, size: 17),
                const SizedBox(width: 3),
                _bulb(active: rightActive, color: amberColor, size: 17),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _armRow({
    required bool leftActive,
    required bool rightActive,
    required Color color,
    required String letter,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _bulb(active: leftActive, color: color, size: 26),
        Container(width: 12, height: 6, color: const Color(0xFF27272A)),
        Container(
          width: 24,
          height: 26,
          alignment: Alignment.center,
          color: _mastBlack,
          child: Text(
            letter,
            style: TextStyle(
              color: goldColor,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              fontStyle: FontStyle.italic,
            ),
          ),
        ),
        Container(width: 12, height: 6, color: const Color(0xFF27272A)),
        _bulb(active: rightActive, color: color, size: 26),
      ],
    );
  }

  Widget _bulb({
    required bool active,
    required Color color,
    required double size,
  }) {
    const offColor = Color(0xFF3F3F46);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: active ? color : offColor,
        border: Border.all(
          color: active ? Colors.white : _outlineWhite.withValues(alpha: 0.6),
          width: 1.5,
        ),
        boxShadow: active
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.8),
                  blurRadius: 10,
                  spreadRadius: 1.5,
                ),
              ]
            : null,
      ),
    );
  }
}
