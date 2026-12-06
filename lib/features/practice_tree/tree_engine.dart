import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import 'tree_models.dart';

class PracticeTreeEngine extends ChangeNotifier {
  PracticeTreeEngine({
    TreeMode initialMode = TreeMode.sportsman,
    StageOrderPreference initialStageOrder = StageOrderPreference.stageFirst,
    TreeHandedness initialHandedness = TreeHandedness.rightHanded,
    int sportsmanDelayMs = 330,
    int proDelayMs = 0,
    bool randomizeDropDelay = true,
    Random? random,
  }) : _mode = initialMode,
       _stageOrder = initialStageOrder,
       _handedness = initialHandedness,
       _sportsmanDelayMs = sportsmanDelayMs,
       _proDelayMs = proDelayMs,
       _randomizeDropDelay = randomizeDropDelay,
       _random = random ?? Random();

  static const int fingerAdjustGraceMs = 250;
  static const int lastTenWindowSize = 10;

  final Random _random;
  final Stopwatch _stopwatch = Stopwatch();
  final List<Timer> _scheduledTimers = <Timer>[];
  final List<PracticeRunResult> _runs = <PracticeRunResult>[];
  final Map<TreeMode, TreeStatsSummary> _submittedLastTenByMode =
      <TreeMode, TreeStatsSummary>{};

  TreeMode _mode;
  StageOrderPreference _stageOrder;
  TreeHandedness _handedness;
  TreePhase _phase = TreePhase.idle;
  TreeBulbState _bulbs = const TreeBulbState();

  int _sportsmanDelayMs;
  int _proDelayMs;
  bool _randomizeDropDelay;

  int _firstAmberAtMs = 0;
  int _greenAtMs = 0;
  int _stimulusAtMs = 0;
  int _runCounter = 0;

  PracticeRunResult? _lastResult;

  // --- Public Getters ---

  TreeMode get mode => _mode;
  StageOrderPreference get stageOrder => _stageOrder;
  TreeHandedness get handedness => _handedness;
  TreePhase get phase => _phase;
  TreeBulbState get bulbs => _bulbs;
  PracticeRunResult? get lastResult => _lastResult;
  bool get randomizeDropDelay => _randomizeDropDelay;

  int get delayBoxMs =>
      _mode == TreeMode.sportsman ? _sportsmanDelayMs : _proDelayMs;

  String get formattedDelayBox =>
      PracticeRunResult.formatDragSeconds(delayBoxMs);

  List<PracticeRunResult> get allRuns => List.unmodifiable(_runs);

  /// Runs for the active tree mode (newest first).
  List<PracticeRunResult> get currentModeRuns =>
      _runs.where((r) => r.mode == _mode).toList(growable: false);

  /// Rolling window of up to the last 10 runs for the active tree mode.
  List<PracticeRunResult> get lastTenRuns =>
      currentModeRuns.take(lastTenWindowSize).toList(growable: false);

  /// Stats across ALL practice runs for the active tree mode.
  TreeStatsSummary get practiceSummary =>
      TreeStatsSummary.fromRuns(currentModeRuns);

  /// Rolling stats across the LAST 10 runs for the active tree mode.
  TreeStatsSummary get lastTenSummary => TreeStatsSummary.fromRuns(lastTenRuns);

  /// The Last 10 Average snapshot most recently submitted to the leaderboard
  /// for the active tree mode (null if none submitted yet).
  TreeStatsSummary? get submittedLeaderboardSummary =>
      _submittedLastTenByMode[_mode];

  bool get canSubmitLastTenAverage => lastTenRuns.isNotEmpty;

  // --- Configuration ---

  void setMode(TreeMode newMode) {
    if (_mode == newMode) return;
    resetTree();
    _mode = newMode;
    notifyListeners();
  }

  void setStageOrder(StageOrderPreference order) {
    if (_stageOrder == order) return;
    resetTree();
    _stageOrder = order;
    notifyListeners();
  }

  void setHandedness(TreeHandedness value) {
    if (_handedness == value) return;
    _handedness = value;
    notifyListeners();
  }

  void setDelayBoxMs(int ms) {
    final clamped = ms.clamp(0, 1500);
    if (_mode == TreeMode.sportsman) {
      if (_sportsmanDelayMs == clamped) return;
      _sportsmanDelayMs = clamped;
    } else {
      if (_proDelayMs == clamped) return;
      _proDelayMs = clamped;
    }
    notifyListeners();
  }

  void setRandomizeDropDelay(bool value) {
    if (_randomizeDropDelay == value) return;
    _randomizeDropDelay = value;
    notifyListeners();
  }

  // --- Staging, 250ms Finger Grace & Dual-Lane Flow ---

  void pressTransbrake() {
    if (_phase != TreePhase.idle && _phase != TreePhase.finished) {
      return;
    }

    _cancelTimers();
    _stopwatch
      ..reset()
      ..start();

    if (_stageOrder == StageOrderPreference.stageFirst) {
      _phase = TreePhase.waitingOpponent;
      _bulbs = const TreeBulbState(
        playerLane: LaneBulbState(
          preStage: true,
          stageTop: true,
          stageDeep: true,
        ),
        opponentLane: LaneBulbState(
          preStage: true,
          stageTop: false,
          stageDeep: false,
        ),
      );
      notifyListeners();

      final opponentStageDelayMs = 650 + _random.nextInt(1201);
      _scheduleAt(opponentStageDelayMs, _onOpponentStagesAfterPlayer);
    } else {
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
      _beginFingerGraceWindow();
    }
  }

  void _onOpponentStagesAfterPlayer() {
    if (_phase != TreePhase.waitingOpponent) return;
    _bulbs = _bulbs.copyWith(
      opponentLane: _bulbs.opponentLane.copyWith(
        preStage: true,
        stageTop: true,
        stageDeep: true,
      ),
    );
    _beginFingerGraceWindow();
  }

  void _beginFingerGraceWindow() {
    _phase = TreePhase.adjustingFinger;
    final graceEndMs = _stopwatch.elapsedMilliseconds + fingerAdjustGraceMs;
    notifyListeners();

    _scheduleAt(graceEndMs, () {
      if (_phase != TreePhase.adjustingFinger) return;
      _armAndScheduleTree();
    });
  }

  void _armAndScheduleTree() {
    _phase = TreePhase.armed;
    notifyListeners();

    final nowMs = _stopwatch.elapsedMilliseconds;
    final dropDelayMs = _randomizeDropDelay
        ? (650 + _random.nextInt(701))
        : 800;

    _firstAmberAtMs = nowMs + dropDelayMs;
    _stimulusAtMs = _firstAmberAtMs + _mode.stimulusOffsetMs;
    _greenAtMs = _firstAmberAtMs + _mode.totalAmberDurationMs;

    _scheduleAt(_firstAmberAtMs, _activateTreeSequence);
  }

  void _activateTreeSequence() {
    if (_phase != TreePhase.armed) return;
    _phase = TreePhase.running;

    if (_mode == TreeMode.sportsman) {
      _setBothLanes((lane) => lane.copyWith(amber1: true));
      notifyListeners();

      _scheduleAt(_firstAmberAtMs + 500, () {
        if (_phase != TreePhase.running && _phase != TreePhase.delayHolding) {
          return;
        }
        _setBothLanes((lane) => lane.copyWith(amber1: false, amber2: true));
        notifyListeners();
      });

      _scheduleAt(_firstAmberAtMs + 1000, () {
        if (_phase != TreePhase.running && _phase != TreePhase.delayHolding) {
          return;
        }
        _setBothLanes((lane) => lane.copyWith(amber2: false, amber3: true));
        notifyListeners();
      });
    } else {
      _setBothLanes(
        (lane) => lane.copyWith(amber1: true, amber2: true, amber3: true),
      );
      notifyListeners();
    }

    _scheduleAt(_greenAtMs, () {
      if (_phase != TreePhase.running && _phase != TreePhase.delayHolding) {
        return;
      }
      _setBothLanes(
        (lane) => lane.copyWith(
          amber1: false,
          amber2: false,
          amber3: false,
          green: true,
        ),
      );
      notifyListeners();
    });
  }

  void releaseTransbrake() {
    if (_phase == TreePhase.waitingOpponent ||
        _phase == TreePhase.adjustingFinger) {
      resetTree();
      return;
    }

    if (_phase != TreePhase.armed && _phase != TreePhase.running) {
      return;
    }

    final releaseAtMs = _stopwatch.elapsedMilliseconds;
    final activeDelayMs = delayBoxMs;
    final vehicleLeaveAtMs = releaseAtMs + activeDelayMs;

    final officialRtMs = vehicleLeaveAtMs - _greenAtMs;
    final stimulusRtMs = releaseAtMs - _stimulusAtMs;
    final isRed = officialRtMs < 0;

    final remainingDelayMs = vehicleLeaveAtMs - releaseAtMs;
    if (remainingDelayMs > 15 && _phase == TreePhase.running) {
      _phase = TreePhase.delayHolding;
      notifyListeners();
      _scheduleAt(vehicleLeaveAtMs, () {
        _completeRun(
          officialRtMs: officialRtMs,
          stimulusRtMs: stimulusRtMs,
          delayBoxMs: activeDelayMs,
          isRed: isRed,
        );
      });
    } else {
      _completeRun(
        officialRtMs: officialRtMs,
        stimulusRtMs: stimulusRtMs,
        delayBoxMs: activeDelayMs,
        isRed: isRed,
      );
    }
  }

  void _completeRun({
    required int officialRtMs,
    required int stimulusRtMs,
    required int delayBoxMs,
    required bool isRed,
  }) {
    _cancelTimers();
    _stopwatch.stop();
    _phase = TreePhase.finished;

    _bulbs = TreeBulbState(
      playerLane: LaneBulbState(
        preStage: true,
        stageTop: true,
        stageDeep: true,
        green: !isRed,
        red: isRed,
      ),
      opponentLane: const LaneBulbState(
        preStage: true,
        stageTop: true,
        stageDeep: true,
        green: true,
        red: false,
      ),
    );

    _runCounter += 1;
    final result = PracticeRunResult(
      id: 'run_${DateTime.now().millisecondsSinceEpoch}_$_runCounter',
      mode: _mode,
      reactionTimeMs: officialRtMs,
      driverStimulusRtMs: stimulusRtMs,
      delayBoxMs: delayBoxMs,
      stageOrder: _stageOrder,
      recordedAt: DateTime.now(),
    );

    _lastResult = result;
    _runs.insert(0, result);
    notifyListeners();
  }

  void _setBothLanes(LaneBulbState Function(LaneBulbState current) transform) {
    _bulbs = TreeBulbState(
      playerLane: transform(_bulbs.playerLane),
      opponentLane: transform(_bulbs.opponentLane),
    );
  }

  void resetTree() {
    _cancelTimers();
    _stopwatch
      ..stop()
      ..reset();
    _phase = TreePhase.idle;
    _bulbs = const TreeBulbState(
      playerLane: LaneBulbState(
        preStage: true,
        stageTop: false,
        stageDeep: false,
      ),
      opponentLane: LaneBulbState(
        preStage: true,
        stageTop: false,
        stageDeep: false,
      ),
    );
    notifyListeners();
  }

  // --- Rolling Last-10 Leaderboard Submission ---

  /// Captures the current rolling Last 10 average for the active tree mode
  /// as the submitted leaderboard score. Returns true if submitted.
  bool submitLastTenAverageToLeaderboard() {
    if (lastTenRuns.isEmpty) return false;
    _submittedLastTenByMode[_mode] = lastTenSummary;
    notifyListeners();
    return true;
  }

  void clearPracticeHistory() {
    _runs.clear();
    _lastResult = null;
    notifyListeners();
  }

  // --- Internal Timer Helpers ---

  void _scheduleAt(int targetElapsedMs, VoidCallback callback) {
    final waitMs = max(0, targetElapsedMs - _stopwatch.elapsedMilliseconds);
    final timer = Timer(Duration(milliseconds: waitMs), callback);
    _scheduledTimers.add(timer);
  }

  void _cancelTimers() {
    for (final timer in _scheduledTimers) {
      timer.cancel();
    }
    _scheduledTimers.clear();
  }

  @override
  void dispose() {
    _cancelTimers();
    _stopwatch.stop();
    super.dispose();
  }
}
