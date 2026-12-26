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

enum TreeHandedness { rightHanded, leftHanded }

enum TreePhase {
  idle, // Pre-stage lit; waiting to stage
  waitingOpponent, // Player staged first; waiting for other car to stage
  adjustingFinger, // Both staged; 250ms grace window before tree arms (release cancels cleanly)
  armed, // Tree countdown/drop delay active; release launches
  running, // Tree bulbs actively dropping; release launches
  delayHolding, // Optional hold before completing run
  finished, // Run completed
}

/// Configuration fetched from NDRL backend (with local defaults as fallback).
class PracticeTreeConfig {
  /// Default baseline offset (.460s = .160s average human RT + .300s positive delay shift).
  static const int defaultHumanBaselineMs = 460;

  /// Default max positive delay cap (.550s) — preserves the anti-top/middle-bulb ceiling.
  static const int defaultMaxDialInMs = 550;

  /// Default starting positive delay (.300s), matching the previous .000 feel out of the box.
  static const int defaultDialInMs = 300;

  /// Shift applied once when migrating legacy signed (±.250) saved dial-in prefs.
  static const int legacyDelayShiftMs = 300;

  const PracticeTreeConfig({
    this.humanBaselineMs = defaultHumanBaselineMs,
    this.maxDialInMs = defaultMaxDialInMs,
    this.redLightPenaltyMs = 50, // +.050s red light penalty base + |red light|
    this.lastTenWindowSize = 10,
  });

  final int humanBaselineMs;
  final int maxDialInMs;
  final int redLightPenaltyMs;
  final int lastTenWindowSize;

  String get formattedHumanBaseline =>
      PracticeRunResult.formatDragSeconds(humanBaselineMs);

  String get formattedMaxDialIn =>
      PracticeRunResult.formatDragSeconds(maxDialInMs);

  String get formattedRedLightPenalty =>
      PracticeRunResult.formatDragSeconds(redLightPenaltyMs);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'human_baseline_ms': humanBaselineMs,
    'max_dial_in_ms': maxDialInMs,
    'red_light_penalty_ms': redLightPenaltyMs,
    'last_ten_window_size': lastTenWindowSize,
  };

  factory PracticeTreeConfig.fromJson(Map<String, dynamic> json) {
    final source = json['config'] is Map<String, dynamic>
        ? json['config'] as Map<String, dynamic>
        : json;

    int parseInt(Object? raw, int fallback) {
      if (raw is int) return raw;
      if (raw is num) return raw.round();
      return int.tryParse(raw?.toString() ?? '') ?? fallback;
    }

    return PracticeTreeConfig(
      humanBaselineMs: parseInt(
        source['human_baseline_ms'],
        defaultHumanBaselineMs,
      ).clamp(0, 1000),
      maxDialInMs: parseInt(
        source['max_dial_in_ms'],
        defaultMaxDialInMs,
      ).clamp(0, 1000),
      redLightPenaltyMs: parseInt(
        source['red_light_penalty_ms'],
        50,
      ).clamp(0, 2000),
      lastTenWindowSize: parseInt(
        source['last_ten_window_size'],
        10,
      ).clamp(1, 50),
    );
  }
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
    required this.rawTriggerRtMs,
    required this.humanBaselineMs,
    required this.dialInMs,
    required this.redLightPenaltyMs,
    required this.stageOrder,
    required this.recordedAt,
  });

  final String id;
  final TreeMode mode;

  /// Reaction time relative to the trigger amber after factoring in
  /// baseline offset and positive user delay (0 to maxDialInMs).
  final int reactionTimeMs;

  /// Raw reaction time from trigger amber (last amber on Sportsman,
  /// all 3 ambers on Pro) to release, in milliseconds.
  final int rawTriggerRtMs;

  final int humanBaselineMs;
  final int dialInMs;

  /// Base penalty (e.g. 50ms = .050) added to |reactionTimeMs| on red lights.
  final int redLightPenaltyMs;

  final StageOrderPreference stageOrder;
  final DateTime recordedAt;

  bool get isRedLight => reactionTimeMs < 0;
  bool get isPerfectLight => reactionTimeMs == 0;

  /// Scored RT for averages (applying the red light penalty on fouls):
  /// - Red light: penaltyBase + |reactionTimeMs| (e.g. .050 + deep red)
  /// - Green/0: reactionTimeMs
  int get scoredReactionTimeMs =>
      isRedLight ? (redLightPenaltyMs + reactionTimeMs.abs()) : reactionTimeMs;

  String get formattedRt => formatDragSeconds(reactionTimeMs);
  String get formattedScoredRt => formatDragSeconds(scoredReactionTimeMs);
  String get formattedTriggerRt => formatDragSeconds(rawTriggerRtMs);
  String get formattedDialIn => formatDragSeconds(dialInMs);
  String get formattedBaseline => formatDragSeconds(humanBaselineMs);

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

class TreeStatsSummary {
  const TreeStatsSummary({
    required this.totalRuns,
    required this.greenRuns,
    required this.redLights,
    required this.averageScoredRtMs,
    required this.averageGreenRtMs,
    required this.bestGreenRtMs,
    required this.averageTriggerRtMs,
  });

  final int totalRuns;
  final int greenRuns;
  final int redLights;

  /// Rolling average using red light penalty scoring on all passes in the sample.
  final double? averageScoredRtMs;

  /// Reference average of clean green passes only.
  final double? averageGreenRtMs;

  final int? bestGreenRtMs;
  final double? averageTriggerRtMs;

  factory TreeStatsSummary.fromRuns(Iterable<PracticeRunResult> runs) {
    final all = runs.toList();
    if (all.isEmpty) {
      return const TreeStatsSummary(
        totalRuns: 0,
        greenRuns: 0,
        redLights: 0,
        averageScoredRtMs: null,
        averageGreenRtMs: null,
        bestGreenRtMs: null,
        averageTriggerRtMs: null,
      );
    }

    final scoredSum = all.fold<int>(
      0,
      (acc, r) => acc + r.scoredReactionTimeMs,
    );
    final avgScored = scoredSum / all.length;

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

    final trigSum = all.fold<int>(0, (acc, r) => acc + r.rawTriggerRtMs);
    final avgTrig = trigSum / all.length;

    return TreeStatsSummary(
      totalRuns: all.length,
      greenRuns: greens.length,
      redLights: reds,
      averageScoredRtMs: avgScored,
      averageGreenRtMs: avgGreen,
      bestGreenRtMs: bestGreen,
      averageTriggerRtMs: avgTrig,
    );
  }
}
