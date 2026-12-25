import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';
import '../features/practice_tree/live_h2h_api_service.dart';
import '../features/practice_tree/live_h2h_models.dart';
import '../features/practice_tree/practice_tree_api_service.dart';
import '../features/practice_tree/tree_engine.dart';
import '../features/practice_tree/tree_models.dart';
import '../services/auth_service.dart';
import '../widgets/practice_tree_widgets.dart';

class LiveH2hMatchScreen extends StatefulWidget {
  const LiveH2hMatchScreen({
    super.key,
    required this.authService,
    required this.roomId,
    this.initialRoom,
  });

  final AuthService authService;
  final int roomId;
  final LiveRoomSnapshot? initialRoom;

  @override
  State<LiveH2hMatchScreen> createState() => _LiveH2hMatchScreenState();
}

class _LiveH2hMatchScreenState extends State<LiveH2hMatchScreen>
    with WidgetsBindingObserver {
  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);
  static const Color _red = Color(0xFFB91C1C);
  static const Color _green = Color(0xFF16A34A);
  static const Color _amber = Color(0xFFF59E0B);

  late final LiveH2hApiService _liveApi = LiveH2hApiService(
    authService: widget.authService,
  );
  late final PracticeTreeApiService _ptApi = PracticeTreeApiService(
    authService: widget.authService,
  );

  final Stopwatch _stopwatch = Stopwatch();
  final List<Timer> _treeTimers = <Timer>[];
  Timer? _pollTimer;
  bool _pollInFlight = false;
  bool _leaving = false;
  bool _rematchActionBusy = false;

  LiveRoomSnapshot? _room;
  PracticeTreeConfig _config = const PracticeTreeConfig();
  int _dialInMs = PracticeTreeConfig.defaultDialInMs;
  TreeHandedness _handedness = TreeHandedness.rightHanded;

  // Local tree execution state
  TreePhase _localPhase = TreePhase.idle;
  TreeBulbState _bulbs = const TreeBulbState();
  bool _isFingerDown = false;
  int? _activeTreeRoundId;
  int? _lastSeenRoundId;
  int _firstAmberAtMs = 0;
  int _stimulusAtMs = 0;
  bool _submittingResult = false;
  String? _statusError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _room = widget.initialRoom;
    _lastSeenRoundId = widget.initialRoom?.round?.roundId;
    unawaited(_initSettingsAndLoad());
  }

  int get _effectiveMaxDialInMs => _room?.maxDialInMs ?? _config.maxDialInMs;

  Future<void> _initSettingsAndLoad() async {
    final mode = _room?.treeMode ?? TreeMode.sportsman;
    try {
      final cfg = await _ptApi.fetchConfig();
      if (mounted) _config = cfg;
    } catch (_) {
      // Keep default PracticeTreeConfig if offline/cached.
    }
    _dialInMs = await PracticeTreeEngine.loadSavedDialInMs(
      mode,
      maxDialInMs: _effectiveMaxDialInMs,
    );
    await _loadHandedness();
    if (!mounted) return;
    setState(() {});
    await _pollRoomState();
    // If initial room had a different mode or stricter dial cap, reload & clamp dial-in.
    final resolvedMode = _room?.treeMode;
    if (resolvedMode != null) {
      final saved = await PracticeTreeEngine.loadSavedDialInMs(
        resolvedMode,
        maxDialInMs: _effectiveMaxDialInMs,
      );
      if (mounted) setState(() => _dialInMs = saved);
    }
    _schedulePolling();
  }

  Future<void> _loadHandedness() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = 'ndrl_${AppConfig.environment}_practice_tree_handedness';
      final raw = prefs.getString(key);
      if (raw == TreeHandedness.leftHanded.name) {
        _handedness = TreeHandedness.leftHanded;
      }
    } catch (_) {
      // Keep default rightHanded.
    }
  }

  Future<void> _saveDialIn(int newDialMs) async {
    final limit = _effectiveMaxDialInMs;
    final clamped = newDialMs.clamp(0, limit);
    setState(() => _dialInMs = clamped);
    try {
      final mode = _room?.treeMode ?? TreeMode.sportsman;
      final prefs = await SharedPreferences.getInstance();
      final prefix = 'ndrl_${AppConfig.environment}_practice_tree_';
      final key = mode == TreeMode.sportsman
          ? '${prefix}sportsman_dial_ms'
          : '${prefix}pro_dial_ms';
      await prefs.setBool(PracticeTreeEngine.positiveDelayMigratedKey, true);
      await prefs.setInt(key, clamped);
    } catch (_) {
      // Ignore storage errors.
    }
  }

  void _schedulePolling() {
    _pollTimer?.cancel();
    if (_leaving || !mounted) return;
    if (_room?.isClosed == true) return;
    // Pause network polling while the local tree sequence is actively dropping!
    if (_localPhase == TreePhase.adjustingFinger ||
        _localPhase == TreePhase.armed ||
        _localPhase == TreePhase.running) {
      return;
    }

    final roundStatus = _room?.round?.status ?? 'staging';
    final intervalMs = roundStatus == 'completed' ? 1400 : 600;
    _pollTimer = Timer.periodic(Duration(milliseconds: intervalMs), (_) {
      unawaited(_pollRoomState());
    });
  }

  Future<void> _pollRoomState() async {
    if (_pollInFlight || _leaving || !mounted) return;
    if (_localPhase == TreePhase.adjustingFinger ||
        _localPhase == TreePhase.armed ||
        _localPhase == TreePhase.running) {
      return;
    }
    _pollInFlight = true;
    try {
      final snap = await _liveApi.fetchRoomState(roomId: widget.roomId);
      if (!mounted) return;
      _applyRoomSnapshot(snap);
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      setState(() => _statusError = e.message);
    } finally {
      _pollInFlight = false;
    }
  }

  void _applyRoomSnapshot(LiveRoomSnapshot snap) {
    final prevStatus = _room?.round?.status;
    final round = snap.round;

    // Detect brand-new round (e.g., rematch confirmed!) -> reset local tree cleanly.
    if (round != null && round.roundId != _lastSeenRoundId) {
      _lastSeenRoundId = round.roundId;
      _resetLocalTreeForNewRound();
    }

    _room = snap;
    _statusError = null;

    if (snap.isClosed) {
      _cancelTreeTimers();
      _pollTimer?.cancel();
      _pollTimer = null;
      setState(() {});
      return;
    }

    if (round != null) {
      if (round.status == 'staging') {
        _bulbs = TreeBulbState(
          playerLane: LaneBulbState(
            preStage: true,
            stageTop: _isFingerDown || round.myStaged,
            stageDeep: _isFingerDown || round.myStaged,
          ),
          opponentLane: LaneBulbState(
            preStage: true,
            stageTop: round.opponentStaged,
            stageDeep: round.opponentStaged,
          ),
        );
      } else if (round.status == 'tree_active' &&
          !round.mySubmitted &&
          _activeTreeRoundId != round.roundId) {
        // BOTH RACERS STAGED -> ACTIVATE LOCAL PRECISION TREE!
        _activeTreeRoundId = round.roundId;
        if (_isFingerDown) {
          _startLocalTreeSequence(round);
        } else {
          // Released right as opponent staged -> early red-light foul!
          _localPhase = TreePhase.finished;
          _bulbs = const TreeBulbState(
            playerLane: LaneBulbState(
              preStage: true,
              stageTop: true,
              stageDeep: true,
              red: true,
            ),
            opponentLane: LaneBulbState(
              preStage: true,
              stageTop: true,
              stageDeep: true,
            ),
          );
          unawaited(
            _submitLocalResult(
              round: round,
              dialedRtMs: -400,
              rawTriggerMs: -400,
              isRed: true,
            ),
          );
        }
      } else if (round.status == 'completed') {
        _cancelTreeTimers();
        _stopwatch.stop();
        _localPhase = TreePhase.finished;
        _isFingerDown = false;
        final myRed = round.myResult?.isRed ?? (round.winReason == 'stage_timeout' && round.myOutcome == 'loss');
        final oppRed = round.opponentResult?.isRed ?? (round.winReason == 'stage_timeout' && round.myOutcome == 'win');
        _bulbs = TreeBulbState(
          playerLane: LaneBulbState(
            preStage: true,
            stageTop: true,
            stageDeep: true,
            green: !myRed && round.myResult != null,
            red: myRed,
          ),
          opponentLane: LaneBulbState(
            preStage: true,
            stageTop: true,
            stageDeep: true,
            green: !oppRed && round.opponentResult != null,
            red: oppRed,
          ),
        );
        if (prevStatus != 'completed') {
          unawaited(HapticFeedback.heavyImpact());
          _schedulePolling();
        }
      }
    }

    if (mounted) setState(() {});
  }

  void _resetLocalTreeForNewRound() {
    _cancelTreeTimers();
    _stopwatch
      ..stop()
      ..reset();
    _localPhase = TreePhase.idle;
    _isFingerDown = false;
    _activeTreeRoundId = null;
    _submittingResult = false;
    _bulbs = const TreeBulbState();
    _schedulePolling();
  }

  void _onPressTransbrake() {
    final room = _room;
    final round = room?.round;
    if (room == null || room.isClosed || round == null) return;
    if (round.status != 'staging') return;
    if (_isFingerDown) return;

    _isFingerDown = true;
    _localPhase = TreePhase.waitingOpponent;
    _bulbs = _bulbs.copyWith(
      playerLane: const LaneBulbState(
        preStage: true,
        stageTop: true,
        stageDeep: true,
      ),
    );
    unawaited(HapticFeedback.lightImpact());
    setState(() {});

    unawaited(_sendStageChange(round.roundId, true));
  }

  void _onReleaseTransbrake() {
    if (!_isFingerDown) return;
    _isFingerDown = false;

    final round = _room?.round;
    if (round == null) return;

    // Released while still waiting for opponent to stage -> clean unstage!
    if (_localPhase == TreePhase.waitingOpponent && round.status == 'staging') {
      _localPhase = TreePhase.idle;
      _bulbs = _bulbs.copyWith(
        playerLane: const LaneBulbState(
          preStage: true,
          stageTop: false,
          stageDeep: false,
        ),
      );
      setState(() {});
      unawaited(_sendStageChange(round.roundId, false));
      return;
    }

    // Released during active tree sequence -> compute 100% local RT math!
    if (_localPhase == TreePhase.adjustingFinger ||
        _localPhase == TreePhase.armed ||
        _localPhase == TreePhase.running) {
      final releaseAtMs = _stopwatch.elapsedMilliseconds;
      final rawTriggerMs = releaseAtMs - _stimulusAtMs;
      final dialedRtMs = (rawTriggerMs - _config.humanBaselineMs) + _dialInMs;
      final isRed = dialedRtMs < 0;

      _cancelTreeTimers();
      _stopwatch.stop();
      _localPhase = TreePhase.finished;
      _bulbs = _bulbs.copyWith(
        playerLane: LaneBulbState(
          preStage: true,
          stageTop: true,
          stageDeep: true,
          green: !isRed,
          red: isRed,
        ),
      );
      setState(() {});

      unawaited(
        _submitLocalResult(
          round: round,
          dialedRtMs: dialedRtMs,
          rawTriggerMs: rawTriggerMs,
          isRed: isRed,
        ),
      );
    }
  }

  Future<void> _sendStageChange(int roundId, bool staged) async {
    try {
      final snap = await _liveApi.setStaged(
        roomId: widget.roomId,
        roundId: roundId,
        staged: staged,
      );
      if (!mounted) return;
      _applyRoomSnapshot(snap);
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      setState(() => _statusError = e.message);
    }
  }

  void _startLocalTreeSequence(LiveRoundState round) {
    _pollTimer?.cancel();
    _pollTimer = null;
    _cancelTreeTimers();

    final mode = round.treeMode;
    final dropDelayMs = round.dropDelayMs ?? 900;

    _stopwatch
      ..stop()
      ..reset()
      ..start();

    _localPhase = TreePhase.adjustingFinger;
    _bulbs = const TreeBulbState(
      playerLane: LaneBulbState(
        preStage: true,
        stageTop: true,
        stageDeep: true,
      ),
      opponentLane: LaneBulbState(
        preStage: true,
        stageTop: true,
        stageDeep: true,
      ),
    );

    final graceMs = PracticeTreeEngine.fingerAdjustGraceMs;
    _firstAmberAtMs = graceMs + dropDelayMs;
    _stimulusAtMs = _firstAmberAtMs + mode.stimulusOffsetMs;

    _scheduleAt(graceMs, () {
      if (!mounted || _localPhase != TreePhase.adjustingFinger) return;
      setState(() => _localPhase = TreePhase.armed);
    });

    _scheduleAt(_firstAmberAtMs, () {
      if (!mounted || _localPhase != TreePhase.armed) return;
      _localPhase = TreePhase.running;

      if (mode == TreeMode.sportsman) {
        _setBothLanes((l) => l.copyWith(amber1: true));
        setState(() {});

        _scheduleAt(_firstAmberAtMs + 500, () {
          if (!mounted || _localPhase != TreePhase.running) return;
          _setBothLanes((l) => l.copyWith(amber1: false, amber2: true));
          setState(() {});
        });

        _scheduleAt(_firstAmberAtMs + 1000, () {
          if (!mounted || _localPhase != TreePhase.running) return;
          _setBothLanes((l) => l.copyWith(amber2: false, amber3: true));
          setState(() {});
        });
      } else {
        _setBothLanes(
          (l) => l.copyWith(amber1: true, amber2: true, amber3: true),
        );
        setState(() {});
      }

      final greenAtMs = _firstAmberAtMs + mode.totalAmberDurationMs;
      _scheduleAt(greenAtMs, () {
        if (!mounted || _localPhase != TreePhase.running) return;
        _setBothLanes(
          (l) => l.copyWith(
            amber1: false,
            amber2: false,
            amber3: false,
            green: true,
          ),
        );
        setState(() {});
      });
    });

    setState(() {});
  }

  Future<void> _submitLocalResult({
    required LiveRoundState round,
    required int dialedRtMs,
    required int rawTriggerMs,
    required bool isRed,
  }) async {
    if (_submittingResult) return;
    _submittingResult = true;
    setState(() {});
    try {
      final snap = await _liveApi.submitRoundResult(
        roomId: widget.roomId,
        roundId: round.roundId,
        reactionTimeMs: dialedRtMs,
        rawTriggerRtMs: rawTriggerMs,
        dialInMs: _dialInMs,
        isRedLight: isRed,
      );
      if (!mounted) return;
      _applyRoomSnapshot(snap);
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      setState(() => _statusError = e.message);
    } finally {
      _submittingResult = false;
      if (mounted) {
        setState(() {});
        _schedulePolling();
      }
    }
  }

  Future<void> _requestRematch() async {
    if (_rematchActionBusy) return;
    setState(() => _rematchActionBusy = true);
    try {
      final snap = await _liveApi.rematchRequest(roomId: widget.roomId);
      if (!mounted) return;
      _applyRoomSnapshot(snap);
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _rematchActionBusy = false);
    }
  }

  Future<void> _respondRematch(bool accept) async {
    if (_rematchActionBusy) return;
    setState(() => _rematchActionBusy = true);
    try {
      final snap = await _liveApi.rematchRespond(
        roomId: widget.roomId,
        accept: accept,
      );
      if (!mounted) return;
      if (!accept) {
        _leaving = true;
        _pollTimer?.cancel();
        Navigator.of(context).pop();
        return;
      }
      _applyRoomSnapshot(snap);
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _rematchActionBusy = false);
    }
  }

  Future<void> _leaveToLobby() async {
    if (_leaving) return;
    _leaving = true;
    _pollTimer?.cancel();
    _cancelTreeTimers();
    try {
      await _liveApi.roomLeave(roomId: widget.roomId);
    } catch (_) {
      // Best-effort cleanup on exit.
    }
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  void _setBothLanes(LaneBulbState Function(LaneBulbState current) fn) {
    _bulbs = TreeBulbState(
      playerLane: fn(_bulbs.playerLane),
      opponentLane: fn(_bulbs.opponentLane),
    );
  }

  void _scheduleAt(int targetElapsedMs, VoidCallback cb) {
    final waitMs = max(0, targetElapsedMs - _stopwatch.elapsedMilliseconds);
    _treeTimers.add(Timer(Duration(milliseconds: waitMs), cb));
  }

  void _cancelTreeTimers() {
    for (final t in _treeTimers) {
      t.cancel();
    }
    _treeTimers.clear();
  }

  @override
  void dispose() {
    _leaving = true;
    _pollTimer?.cancel();
    _cancelTreeTimers();
    _stopwatch.stop();
    WidgetsBinding.instance.removeObserver(this);
    _ptApi.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final room = _room;
    final round = room?.round;
    final isLeftHanded = _handedness == TreeHandedness.leftHanded;
    final leftLane = isLeftHanded ? _bulbs.playerLane : _bulbs.opponentLane;
    final rightLane = isLeftHanded ? _bulbs.opponentLane : _bulbs.playerLane;

    final canAdjustDial = room != null &&
        !room.isClosed &&
        !_isFingerDown &&
        (round == null ||
            round.status == 'completed' ||
            (round.status == 'staging' && !round.myStaged));

    final canPressBrake = room != null &&
        !room.isClosed &&
        round != null &&
        (round.status == 'staging' ||
            _localPhase == TreePhase.adjustingFinger ||
            _localPhase == TreePhase.armed ||
            _localPhase == TreePhase.running);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_leaveToLobby());
        }
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _bg,
          foregroundColor: Colors.white,
          leading: IconButton(
            tooltip: 'Back to Waiting Room',
            icon: const Icon(Icons.arrow_back),
            onPressed: _leaveToLobby,
          ),
          title: Text(
            room == null
                ? 'LIVE MATCH'
                : 'ROUND ${room.currentRoundNumber} · ${room.treeMode == TreeMode.pro ? 'PRO .400' : 'SPORTSMAN .500'}',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              fontSize: 15,
              letterSpacing: 0.8,
            ),
          ),
          actions: [
            TextButton.icon(
              onPressed: _leaveToLobby,
              icon: const Icon(Icons.exit_to_app, color: Colors.white70, size: 18),
              label: const Text(
                'LOBBY',
                style: TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
          ],
        ),
        body: room == null
            ? const Center(child: CircularProgressIndicator(color: _gold))
            : ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  _buildScoreboardHeader(room),
                  const SizedBox(height: 10),
                  if (room.isClosed)
                    _buildClosedRoomBanner(room)
                  else ...[
                    // Fixed-height banner stays mounted across ALL round phases
                    // so the Tree + Transbrake NEVER shift vertically under your finger.
                    _buildLiveStatusBanner(room, round),
                    const SizedBox(height: 10),
                    _buildTreeAndBrakeRow(
                      room: room,
                      round: round,
                      isLeftHanded: isLeftHanded,
                      leftLane: leftLane,
                      rightLane: rightLane,
                      canPressBrake: canPressBrake,
                    ),
                    if (_statusError != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _red.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _statusError!,
                          style: const TextStyle(color: Colors.white, fontSize: 12.5),
                        ),
                      ),
                    ],
                    if (round != null && round.status == 'completed') ...[
                      const SizedBox(height: 12),
                      _buildRoundResultCard(room, round),
                      const SizedBox(height: 12),
                      _buildRematchControls(room),
                    ],
                    const SizedBox(height: 12),
                    _buildDialInBar(canAdjustDial),
                  ],
                ],
              ),
      ),
    );
  }

  Widget _buildScoreboardHeader(LiveRoomSnapshot room) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'YOU',
                      style: TextStyle(
                        color: _gold,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      room.myDisplayName,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'Overall ${room.myOverallStats.recordLabel}',
                      style: const TextStyle(color: Colors.white54, fontSize: 11),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _bg,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: _gold.withValues(alpha: 0.4)),
                ),
                child: Column(
                  children: [
                    Text(
                      room.isSeriesMode
                          ? 'BEST OF ${room.seriesBestOf}'
                          : 'SESSION',
                      style: const TextStyle(
                        color: Colors.white54,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      room.isSeriesMode
                          ? room.seriesScoreLabel
                          : room.sessionScore.label,
                      style: const TextStyle(
                        color: _gold,
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    const Text(
                      'OPPONENT',
                      style: TextStyle(
                        color: Colors.white54,
                        fontSize: 10,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1,
                      ),
                    ),
                    Text(
                      room.opponentDisplayName,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w900,
                        fontSize: 14,
                      ),
                    ),
                    Text(
                      'All-Time H2H ${room.h2hRecord.recordLabel}',
                      style: const TextStyle(color: _gold, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Always rendered at a fixed height (68px) across staging, tree_active, and
  /// completed phases so the Transbrake button stays locked to the exact same
  /// screen coordinates when the opponent stages and activates the tree.
  Widget _buildLiveStatusBanner(LiveRoomSnapshot room, LiveRoundState? round) {
    Color bgColor = _surface;
    Color borderColor = Colors.white12;
    IconData icon = Icons.sports_score;
    Color iconColor = _gold;
    String message =
        'Hold TRANSBRAKE to stage. Opponent has 15s to stage once you light the bulbs.';

    if (round == null) {
      message = 'Syncing Staging Lanes...';
    } else if (round.status == 'tree_active') {
      if (_submittingResult || (round.mySubmitted && !round.opponentSubmitted)) {
        bgColor = _surface;
        borderColor = _gold.withValues(alpha: 0.6);
        icon = Icons.hourglass_top;
        iconColor = _gold;
        message =
            'Pass locked in! Waiting for ${room.opponentDisplayName} to finish...';
      } else {
        bgColor = _green.withValues(alpha: 0.18);
        borderColor = _green;
        icon = Icons.flash_on;
        iconColor = _green;
        message = 'BOTH STAGED — TREE ACTIVE! Keep holding until your trigger amber!';
      }
    } else if (round.status == 'completed') {
      final outcome = round.myOutcome ?? 'tie';
      bgColor = switch (outcome) {
        'win' => _green.withValues(alpha: 0.2),
        'loss' => _red.withValues(alpha: 0.2),
        _ => _amber.withValues(alpha: 0.18),
      };
      borderColor = switch (outcome) {
        'win' => _green,
        'loss' => _red,
        _ => _amber,
      };
      icon = outcome == 'win' ? Icons.emoji_events : Icons.flag;
      iconColor = borderColor;
      message = switch (outcome) {
        'win' => 'WIN LIGHT! Check your times below — tap Race Again or Back to Lobby.',
        'loss' => 'PASS COMPLETE — See result below to Race Again or return to Lobby.',
        _ => 'DEAD HEAT TIE! See result below to run it back.',
      };
    } else {
      // round.status == 'staging'
      final sec = round.stageSecondsRemaining;
      if (round.opponentStaged && !round.myStaged && !_isFingerDown) {
        bgColor = _red.withValues(alpha: 0.25);
        borderColor = _red;
        icon = Icons.timer;
        iconColor = Colors.redAccent;
        message =
            '${room.opponentDisplayName} IS STAGED! Hold Transbrake now — ${sec ?? 15}s or foul out!';
      } else if ((round.myStaged || _isFingerDown) && !round.opponentStaged) {
        bgColor = _amber.withValues(alpha: 0.18);
        borderColor = _amber;
        icon = Icons.hourglass_bottom;
        iconColor = _amber;
        message =
            'YOU ARE STAGED — Keep holding! Waiting for ${room.opponentDisplayName} (${sec ?? 15}s clock).';
      }
    }

    return SizedBox(
      height: 68,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor, width: 1.5),
        ),
        child: Row(
          children: [
            Icon(icon, color: iconColor, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 12.5,
                  height: 1.25,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTreeAndBrakeRow({
    required LiveRoomSnapshot room,
    required LiveRoundState? round,
    required bool isLeftHanded,
    required LaneBulbState leftLane,
    required LaneBulbState rightLane,
    required bool canPressBrake,
  }) {
    String statusTitle;
    String statusSub;

    if (round == null) {
      statusTitle = 'PREPARING LANE...';
      statusSub = 'Syncing with Staging Lanes';
    } else if (round.status == 'completed') {
      statusTitle = 'PASS COMPLETE';
      statusSub = 'Choose Race Again or Back to Lobby below';
    } else if (_submittingResult || (round.mySubmitted && !round.opponentSubmitted)) {
      statusTitle = 'WAITING FOR OPPONENT';
      statusSub = 'Your pass is locked in — awaiting ${room.opponentDisplayName}';
    } else if (_localPhase == TreePhase.running) {
      statusTitle = 'RELEASE ON TRIGGER AMBER!';
      statusSub = 'Local precision stopwatch active';
    } else if (_localPhase == TreePhase.adjustingFinger ||
        _localPhase == TreePhase.armed) {
      statusTitle = 'BOTH STAGED · TREE ARMED!';
      statusSub = 'Hold steady — eyes on the bulbs!';
    } else if (_isFingerDown || round.myStaged) {
      statusTitle = 'STAGED · HOLD TRANSBRAKE';
      statusSub = 'Tree activates the moment opponent stages';
    } else {
      statusTitle = 'HOLD TRANSBRAKE TO STAGE';
      statusSub = round.opponentStaged
          ? 'Opponent staged — press & hold now!'
          : 'Pre-staged — press & hold to stage';
    }

    final treeWidget = DragTreeGraphic(
      isLeftHanded: isLeftHanded,
      leftLane: leftLane,
      rightLane: rightLane,
      amberColor: _amber,
      greenColor: _green,
      redColor: _red,
      goldColor: _gold,
    );

    final brakeWidget = Expanded(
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
              isPressed: _isFingerDown,
              enabled: canPressBrake,
              onPressDown: _onPressTransbrake,
              onRelease: _onReleaseTransbrake,
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 68,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.start,
                children: [
                  Text(
                    statusTitle,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 0.3,
                      height: 1.15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    statusSub,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white60,
                      fontSize: 11.5,
                      height: 1.2,
                    ),
                  ),
                ],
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
            ? [brakeWidget, const SizedBox(width: 12), treeWidget]
            : [treeWidget, const SizedBox(width: 12), brakeWidget],
      ),
    );
  }

  Widget _buildRoundResultCard(LiveRoomSnapshot room, LiveRoundState round) {
    final outcome = round.myOutcome ?? 'tie';
    final color = switch (outcome) {
      'win' => _green,
      'loss' => _red,
      _ => _amber,
    };

    String headline;
    String reasonText;
    switch (round.winReason) {
      case 'stage_timeout':
        headline = outcome == 'win'
            ? 'AUTO-WIN! OPPONENT STAGING FOUL'
            : 'LOSS · 15s STAGING FOUL-OUT';
        reasonText = outcome == 'win'
            ? '${room.opponentDisplayName} did not stage within 15 seconds.'
            : 'You did not stage within 15 seconds of ${room.opponentDisplayName}.';
        break;
      case 'opponent_red':
        headline = outcome == 'win' ? 'WIN! OPPONENT RED LIGHT' : 'LOSS · RED LIGHT FOUL';
        reasonText = outcome == 'win'
            ? 'Clean green light wins over opponent red light.'
            : 'You left early on the tree.';
        break;
      case 'double_red':
        headline = outcome == 'win'
            ? 'WIN! DOUBLE RED (LESS EARLY)'
            : 'LOSS · DOUBLE RED (FOULED FIRST)';
        reasonText = 'Both racers turned it red — worst/earliest red light loses.';
        break;
      case 'opponent_timeout':
        headline = outcome == 'win' ? 'WIN! OPPONENT TIMED OUT' : 'LOSS · RESULT TIMEOUT';
        reasonText = 'Opponent failed to complete the pass in time.';
        break;
      case 'tie':
        headline = 'DEAD HEAT TIE!';
        reasonText = 'Identical reaction times to the millisecond.';
        break;
      case 'no_contest':
      case 'double_timeout':
        headline = 'NO CONTEST';
        reasonText = 'Neither pass was received in time.';
        break;
      default:
        headline = outcome == 'win' ? 'WIN LIGHT!' : 'OPPONENT TOOK THE STRIPE';
        if (round.myResult != null && round.opponentResult != null) {
          final marginMs =
              (round.myResult!.rtMs - round.opponentResult!.rtMs).abs();
          reasonText =
              'Margin of victory: ${PracticeRunResult.formatDragSeconds(marginMs)}s';
        } else {
          reasonText = 'Head-to-head reaction time victory.';
        }
    }

    final myRtText = round.myResult?.formattedRt ??
        (round.winReason == 'stage_timeout' && outcome == 'win' ? 'STAGED' : 'FOUL');
    final oppRtText = round.opponentResult?.formattedRt ??
        (round.winReason == 'stage_timeout' && outcome == 'loss' ? 'STAGED' : 'FOUL');

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            headline,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w900,
              fontSize: 17,
              letterSpacing: 0.7,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            reasonText,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _resultLaneTile(
                  label: 'YOU',
                  rtText: myRtText,
                  isRed: round.myResult?.isRed ?? (outcome == 'loss'),
                  isWinner: outcome == 'win',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _resultLaneTile(
                  label: room.opponentDisplayName.toUpperCase(),
                  rtText: oppRtText,
                  isRed: round.opponentResult?.isRed ?? (outcome == 'win'),
                  isWinner: outcome == 'loss',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _resultLaneTile({
    required String label,
    required String rtText,
    required bool isRed,
    required bool isWinner,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isWinner ? _gold : Colors.white12,
          width: isWinner ? 1.5 : 1,
        ),
      ),
      child: Column(
        children: [
          Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white60,
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            rtText,
            style: TextStyle(
              color: isRed ? _red : _green,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          if (isWinner)
            const Text(
              '★ WIN',
              style: TextStyle(
                color: _gold,
                fontSize: 10.5,
                fontWeight: FontWeight.w900,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildRematchControls(LiveRoomSnapshot room) {
    if (room.rematchState == 'requested_by_opponent') {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _gold, width: 1.8),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${room.opponentDisplayName} WANTS TO RUN IT BACK!',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: _gold,
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _rematchActionBusy
                        ? null
                        : () => _respondRematch(true),
                    icon: const Icon(Icons.check_circle_outline),
                    label: const Text(
                      'CONFIRM RACE',
                      style: TextStyle(fontWeight: FontWeight.w900),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _rematchActionBusy
                        ? null
                        : () => _respondRematch(false),
                    icon: const Icon(Icons.exit_to_app),
                    label: const Text(
                      'DENY / LOBBY',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    if (room.rematchState == 'requested_by_me') {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _amber),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: _amber),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Waiting for ${room.opponentDisplayName} to confirm the next pass...',
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
              ),
            ),
            TextButton(
              onPressed: _leaveToLobby,
              child: const Text(
                'LOBBY',
                style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
    }

    final isMidSeries = room.isSeriesMode && !room.seriesComplete;
    final continueLabel = isMidSeries
        ? 'NEXT PASS (${room.seriesScoreLabel})'
        : (room.isSeriesMode ? 'REMATCH BEST OF ${room.seriesBestOf}' : 'RACE AGAIN');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (room.isSeriesMode && room.seriesComplete) ...[
          Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            margin: const EdgeInsets.only(bottom: 10),
            decoration: BoxDecoration(
              color: (room.iWonSeries ? _green : _red).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: room.iWonSeries ? _green : _red,
                width: 1.5,
              ),
            ),
            child: Text(
              room.iWonSeries
                  ? 'SERIES VICTORY! You won the Best of ${room.seriesBestOf} (${room.seriesScoreLabel})'
                  : '${room.opponentDisplayName} won the Best of ${room.seriesBestOf} (${room.seriesScoreLabel})',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: room.iWonSeries ? _green : Colors.redAccent,
                fontWeight: FontWeight.w900,
                fontSize: 13.5,
              ),
            ),
          ),
        ],
        Row(
          children: [
            Expanded(
              child: ElevatedButton.icon(
                onPressed: _rematchActionBusy ? null : _requestRematch,
                icon: const Icon(Icons.replay),
                label: Text(
                  continueLabel,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _gold,
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _leaveToLobby,
                icon: const Icon(Icons.exit_to_app),
                label: const Text(
                  'BACK TO LOBBY',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: const BorderSide(color: Colors.white24),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildDialInBar(bool enabled) {
    final limit = _effectiveMaxDialInMs;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'DELAY (.000 – ${PracticeRunResult.formatDragSeconds(limit)})',
                style: const TextStyle(
                  color: _gold,
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.6,
                ),
              ),
              Text(
                PracticeRunResult.formatDragSeconds(_dialInMs),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ],
          ),
          const Spacer(),
          _dialStepBtn('-10', -10, enabled && _dialInMs > 0),
          const SizedBox(width: 6),
          _dialStepBtn('-1', -1, enabled && _dialInMs > 0),
          const SizedBox(width: 6),
          _dialStepBtn('+1', 1, enabled && _dialInMs < limit),
          const SizedBox(width: 6),
          _dialStepBtn('+10', 10, enabled && _dialInMs < limit),
        ],
      ),
    );
  }

  Widget _dialStepBtn(String label, int delta, bool enabled) {
    return OutlinedButton(
      onPressed: enabled ? () => _saveDialIn(_dialInMs + delta) : null,
      style: OutlinedButton.styleFrom(
        foregroundColor: _gold,
        disabledForegroundColor: Colors.white24,
        side: BorderSide(color: enabled ? Colors.white24 : Colors.white10),
        minimumSize: const Size(44, 34),
        padding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      child: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
      ),
    );
  }

  Widget _buildClosedRoomBanner(LiveRoomSnapshot room) {
    final msg = switch (room.closeReason) {
      'rematch_declined' =>
        '${room.opponentDisplayName} declined the rematch and returned to the Waiting Room.',
      'left_to_lobby' =>
        '${room.opponentDisplayName} returned to the Waiting Room.',
      'disconnect' => 'Connection timed out while waiting for opponent.',
      _ => 'This live matchup has ended.',
    };

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
      ),
      child: Column(
        children: [
          const Icon(Icons.flag_circle_outlined, color: _gold, size: 42),
          const SizedBox(height: 10),
          const Text(
            'MATCH ENDED',
            style: TextStyle(
              color: _gold,
              fontWeight: FontWeight.w900,
              fontSize: 16,
              letterSpacing: 1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            msg,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 13.5),
          ),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            onPressed: () {
              _leaving = true;
              Navigator.of(context).pop();
            },
            icon: const Icon(Icons.groups_outlined),
            label: const Text(
              'RETURN TO WAITING ROOM',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
            ),
          ),
        ],
      ),
    );
  }
}
