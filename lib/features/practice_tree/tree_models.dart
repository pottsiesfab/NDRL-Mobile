enum TreeMode {
  sportsman,
  pro;

  String get label => switch (this) {
    TreeMode.sportsman => 'Sportsman (.500)',
    TreeMode.pro => 'Pro (.400)',
  };

  /// Total milliseconds from first amber activation to green light.
  int get totalAmberDurationMs => switch (this) {
    TreeMode.sportsman => 1500, // 3 bulbs x 500ms
    TreeMode.pro => 400, // all 3 bulbs simultaneously for 400ms
  };

  /// Offset from first amber activation when the driver's visual trigger turns on.
  /// - Sportsman: last (3rd) amber at 1000ms.
  /// - Pro: all 3 ambers simultaneously at 0ms.
  int get stimulusOffsetMs => switch (this) {
    TreeMode.sportsman => 1000,
    TreeMode.pro => 0,
  };
}

enum StageOrderPreference { stageFirst, stageSecond }

enum TreeHandedness {
  rightHanded,
  leftHanded;

  String get label => switch (this) {
    TreeHandedness.rightHanded => 'Right-Handed',
    TreeHandedness.leftHanded => 'Left-Handed',
  };
}

enum TreePhase {
  idle, // Pre-stage lit; waiting to stage
  waitingOpponent, // Player staged first; waiting for other car to stage
  adjustingFinger, // Both staged; 250ms grace window before tree arms (release cancels cleanly)
  armed, // Tree countdown/drop delay active; release launches
  running, // Tree bulbs actively dropping; release launches
  delayHolding, // Driver released on amber; delay box counting down to car leave
  finished, // Run completed (green or red)
}

class LaneBulbState {
  const LaneBulbState({
    this.preStage = true,
    this.stageTop = false,
    this.stageDeep = false,
    this.amber1 = false,
    this.amber2 = false,
    this.amber3 = false,
    this.green = false,
    this.red = false,
  });

  final bool preStage;
  final bool stageTop;
  final bool stageDeep;
  final bool amber1;
  final bool amber2;
  final bool amber3;
  final bool green;
  final bool red;

  bool get anyStage => stageTop || stageDeep;

  LaneBulbState copyWith({
    bool? preStage,
    bool? stageTop,
    bool? stageDeep,
    bool? amber1,
    bool? amber2,
    bool? amber3,
    bool? green,
    bool? red,
  }) {
    return LaneBulbState(
      preStage: preStage ?? this.preStage,
      stageTop: stageTop ?? this.stageTop,
      stageDeep: stageDeep ?? this.stageDeep,
      amber1: amber1 ?? this.amber1,
      amber2: amber2 ?? this.amber2,
      amber3: amber3 ?? this.amber3,
      green: green ?? this.green,
      red: red ?? this.red,
    );
  }
}

class TreeBulbState {
  const TreeBulbState({
    this.playerLane = const LaneBulbState(preStage: true),
    this.opponentLane = const LaneBulbState(preStage: true),
  });

  final LaneBulbState playerLane;
  final LaneBulbState opponentLane;

  TreeBulbState copyWith({
    LaneBulbState? playerLane,
    LaneBulbState? opponentLane,
  }) {
    return TreeBulbState(
      playerLane: playerLane ?? this.playerLane,
      opponentLane: opponentLane ?? this.opponentLane,
    );
  }
}

class PracticeRunResult {
  const PracticeRunResult({
    required this.id,
    required this.mode,
    required this.reactionTimeMs,
    required this.driverStimulusRtMs,
    required this.delayBoxMs,
    required this.stageOrder,
    required this.recordedAt,
    this.committedToLeaderboard = false,
  });

  final String id;
  final TreeMode mode;

  /// Official reaction time relative to GREEN (in milliseconds).
  /// >= 0 is green (e.g., 4 = .004), < 0 is red light (e.g., -3 = -.003).
  final int reactionTimeMs;

  /// Raw human reaction time from the visual trigger (last amber on Sportsman,
  /// 3 ambers on Pro) to button release, in milliseconds.
  final int driverStimulusRtMs;

  /// Delay box setting applied on this pass, in milliseconds.
  final int delayBoxMs;

  final StageOrderPreference stageOrder;
  final DateTime recordedAt;

  /// True only if the user explicitly clicked to include this run in their
  /// leaderboard average.
  final bool committedToLeaderboard;

  bool get isRedLight => reactionTimeMs < 0;

  bool get isPerfectLight => reactionTimeMs == 0;

  String get formattedRt => formatDragSeconds(reactionTimeMs);

  String get formattedStimulusRt => formatDragSeconds(driverStimulusRtMs);

  String get formattedDelay => formatDragSeconds(delayBoxMs);

  PracticeRunResult copyWith({bool? committedToLeaderboard}) {
    return PracticeRunResult(
      id: id,
      mode: mode,
      reactionTimeMs: reactionTimeMs,
      driverStimulusRtMs: driverStimulusRtMs,
      delayBoxMs: delayBoxMs,
      stageOrder: stageOrder,
      recordedAt: recordedAt,
      committedToLeaderboard:
          committedToLeaderboard ?? this.committedToLeaderboard,
    );
  }

  /// Formats any millisecond duration as drag-strip seconds (.000 / 1.250 / -.004).
  static String formatDragSeconds(int ms) {
    final negative = ms < 0;
    final absMs = ms.abs();
    final seconds = absMs ~/ 1000;
    final thousandths = (absMs % 1000).toString().padLeft(3, '0');
    final prefix = negative ? '-' : '';
    if (seconds > 0) {
      return '$prefix$seconds.$thousandths';
    }
    return '$prefix.$thousandths';
  }
}

/// Reusable stats aggregator for Free Practice, Opt-In Leaderboard, or Tournaments.
class TreeStatsSummary {
  const TreeStatsSummary({
    required this.totalRuns,
    required this.greenRuns,
    required this.redLights,
    required this.averageGreenRtMs,
    required this.bestGreenRtMs,
    required this.averageStimulusRtMs,
  });

  final int totalRuns;
  final int greenRuns;
  final int redLights;
  final double? averageGreenRtMs;
  final int? bestGreenRtMs;
  final double? averageStimulusRtMs;

  factory TreeStatsSummary.fromRuns(Iterable<PracticeRunResult> runs) {
    final all = runs.toList();
    if (all.isEmpty) {
      return const TreeStatsSummary(
        totalRuns: 0,
        greenRuns: 0,
        redLights: 0,
        averageGreenRtMs: null,
        bestGreenRtMs: null,
        averageStimulusRtMs: null,
      );
    }

    final greens = all.where((r) => !r.isRedLight).toList();
    final reds = all.length - greens.length;

    double? avgGreen;
    int? bestGreen;
    if (greens.isNotEmpty) {
      final sum = greens.fold<int>(0, (acc, r) => acc + r.reactionTimeMs);
      avgGreen = sum / greens.length;
      bestGreen = greens
          .map((r) => r.reactionTimeMs)
          .reduce((a, b) => a < b ? a : b);
    }

    final stimSum = all.fold<int>(0, (acc, r) => acc + r.driverStimulusRtMs);
    final avgStim = stimSum / all.length;

    return TreeStatsSummary(
      totalRuns: all.length,
      greenRuns: greens.length,
      redLights: reds,
      averageGreenRtMs: avgGreen,
      bestGreenRtMs: bestGreen,
      averageStimulusRtMs: avgStim,
    );
  }
}
