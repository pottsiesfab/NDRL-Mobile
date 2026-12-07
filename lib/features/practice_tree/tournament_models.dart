import 'tree_models.dart';

enum TournamentStatus {
  draft,
  open,
  active,
  completed,
  cancelled,
  unknown;

  static TournamentStatus fromApi(Object? raw) {
    final value = raw?.toString().trim().toLowerCase() ?? '';
    return switch (value) {
      'draft' => TournamentStatus.draft,
      'open' => TournamentStatus.open,
      'active' => TournamentStatus.active,
      'completed' => TournamentStatus.completed,
      'cancelled' => TournamentStatus.cancelled,
      _ => TournamentStatus.unknown,
    };
  }

  String get label => switch (this) {
        TournamentStatus.draft => 'Draft',
        TournamentStatus.open => 'Open Registration',
        TournamentStatus.active => 'Active',
        TournamentStatus.completed => 'Completed',
        TournamentStatus.cancelled => 'Cancelled',
        TournamentStatus.unknown => 'Unknown',
      };

  bool get canRegister => this == TournamentStatus.open || this == TournamentStatus.active;
  bool get canSubmitRound =>
      this == TournamentStatus.open || this == TournamentStatus.active;
}

class TournamentPassRecord {
  const TournamentPassRecord({
    required this.passNumber,
    required this.reactionTimeMs,
    required this.scoredRtMs,
    required this.isRedLight,
    this.dialInMs,
    this.rawTriggerRtMs,
    this.triggeredForfeit = false,
  });

  final int passNumber;
  final int reactionTimeMs;
  final int scoredRtMs;
  final bool isRedLight;
  final int? dialInMs;
  final int? rawTriggerRtMs;
  final bool triggeredForfeit;

  String get formattedRt => PracticeRunResult.formatDragSeconds(reactionTimeMs);
  String get formattedScoredRt => PracticeRunResult.formatDragSeconds(scoredRtMs);

  Map<String, dynamic> toSubmissionJson() => <String, dynamic>{
        'pass_number': passNumber,
        'reaction_time_ms': reactionTimeMs,
        if (dialInMs != null) 'dial_in_ms': dialInMs,
        if (rawTriggerRtMs != null) 'raw_trigger_rt_ms': rawTriggerRtMs,
      };

  factory TournamentPassRecord.fromJson(
    Map<String, dynamic> json, {
    int penaltyBaseMs = 50,
    int fallbackPassNumber = 1,
  }) {
    final passNum = _parseInt(json['pass_number'], fallbackPassNumber);
    final rtMs = _parseInt(json['reaction_time_ms'] ?? json['rt_ms'], 0);
    final isRed = json['is_red_light'] is bool
        ? json['is_red_light'] as bool
        : rtMs < 0;
    final scored = json['scored_rt_ms'] != null
        ? _parseInt(json['scored_rt_ms'], isRed ? penaltyBaseMs + rtMs.abs() : rtMs)
        : (isRed ? penaltyBaseMs + rtMs.abs() : rtMs);

    return TournamentPassRecord(
      passNumber: passNum,
      reactionTimeMs: rtMs,
      scoredRtMs: scored,
      isRedLight: isRed,
      dialInMs: json['dial_in_ms'] == null ? null : _parseInt(json['dial_in_ms'], 0),
      rawTriggerRtMs: json['raw_trigger_rt_ms'] == null
          ? null
          : _parseInt(json['raw_trigger_rt_ms'], 0),
      triggeredForfeit: json['triggered_forfeit'] == true,
    );
  }
}

class PracticeTreeTournament {
  const PracticeTreeTournament({
    required this.tournamentId,
    required this.title,
    this.description,
    required this.mode,
    this.passCount = 10,
    this.maxRedLights = 2,
    this.penaltyBaseMs = 50,
    this.humanBaselineMs = 160,
    this.maxEntries,
    this.entriesCount = 0,
    this.status = TournamentStatus.open,
    this.startsAt,
    this.endsAt,
  });

  final int tournamentId;
  final String title;
  final String? description;
  final TreeMode mode;
  final int passCount;
  final int maxRedLights;
  final int penaltyBaseMs;
  final int humanBaselineMs;
  final int? maxEntries;
  final int entriesCount;
  final TournamentStatus status;
  final String? startsAt;
  final String? endsAt;

  String get formattedPenaltyBase =>
      PracticeRunResult.formatDragSeconds(penaltyBaseMs);
  String get formattedHumanBaseline =>
      PracticeRunResult.formatDragSeconds(humanBaselineMs);

  factory PracticeTreeTournament.fromJson(Map<String, dynamic> json) {
    final modeRaw = json['tree_mode']?.toString().toLowerCase() ?? 'sportsman';
    final mode = modeRaw == 'pro' ? TreeMode.pro : TreeMode.sportsman;

    return PracticeTreeTournament(
      tournamentId: _parseInt(json['tournament_id'], 0),
      title: (json['title']?.toString() ?? 'Practice Tree Tournament').trim(),
      description: json['description']?.toString(),
      mode: mode,
      passCount: _parseInt(json['pass_count'], 10).clamp(1, 30),
      maxRedLights: _parseInt(json['max_red_lights'], 2).clamp(0, 10),
      penaltyBaseMs: _parseInt(json['penalty_base_ms'], 50).clamp(0, 2000),
      humanBaselineMs: _parseInt(json['human_baseline_ms'], 160).clamp(0, 1000),
      maxEntries: json['max_entries'] == null ? null : _parseInt(json['max_entries'], 0),
      entriesCount: _parseInt(json['entries_count'], 0),
      status: TournamentStatus.fromApi(json['status']),
      startsAt: json['starts_at']?.toString(),
      endsAt: json['ends_at']?.toString(),
    );
  }
}

class TournamentEntry {
  const TournamentEntry({
    this.rank,
    required this.entryId,
    required this.tournamentId,
    required this.accountId,
    this.memberId,
    required this.displayName,
    this.dialInMs = 0,
    this.passesCompleted = 0,
    this.greenCount = 0,
    this.redLightCount = 0,
    this.isForfeited = false,
    this.forfeitPassNumber,
    this.totalScoredMs = 0,
    this.avgScoredMs,
    this.status = 'registered',
    this.passes = const <TournamentPassRecord>[],
  });

  final int? rank;
  final int entryId;
  final int tournamentId;
  final int accountId;
  final int? memberId;
  final String displayName;
  final int dialInMs;
  final int passesCompleted;
  final int greenCount;
  final int redLightCount;
  final bool isForfeited;
  final int? forfeitPassNumber;
  final int totalScoredMs;
  final double? avgScoredMs;
  final String status;
  final List<TournamentPassRecord> passes;

  String get formattedDialIn => PracticeRunResult.formatDragSeconds(dialInMs);
  String get formattedTotalScored =>
      PracticeRunResult.formatDragSeconds(totalScoredMs);
  String get formattedAvgScored => avgScoredMs == null
      ? '--'
      : PracticeRunResult.formatDragSeconds(avgScoredMs!.round());

  /// Evaluates a live or completed round in Flutter using worst-ball scoring
  /// and the 2-red-light auto-forfeit rule (3rd red light = auto forfeit).
  factory TournamentEntry.evaluateRound({
    required int entryId,
    required int tournamentId,
    required int accountId,
    int? memberId,
    required String displayName,
    required int dialInMs,
    required List<PracticeRunResult> runs,
    int passCount = 10,
    int maxRedLights = 2,
    int penaltyBaseMs = 50,
  }) {
    final cappedRuns = runs.take(passCount).toList(growable: false);
    final records = <TournamentPassRecord>[];
    var greens = 0;
    var reds = 0;
    var totalScored = 0;
    var forfeited = false;
    int? forfeitPass;

    for (var i = 0; i < cappedRuns.length; i++) {
      final passNum = i + 1;
      final run = cappedRuns[i];
      final isRed = run.isRedLight;
      final scored = isRed
          ? (penaltyBaseMs + run.reactionTimeMs.abs())
          : run.reactionTimeMs;

      var triggeredForfeit = false;
      if (isRed) {
        reds += 1;
        if (!forfeited && reds > maxRedLights) {
          forfeited = true;
          forfeitPass = passNum;
          triggeredForfeit = true;
        }
      } else {
        greens += 1;
      }

      totalScored += scored;
      records.add(
        TournamentPassRecord(
          passNumber: passNum,
          reactionTimeMs: run.reactionTimeMs,
          scoredRtMs: scored,
          isRedLight: isRed,
          dialInMs: run.dialInMs,
          rawTriggerRtMs: run.rawTriggerRtMs,
          triggeredForfeit: triggeredForfeit,
        ),
      );
    }

    final completed = records.length;
    final double? avg = completed == 0 ? null : totalScored / completed;
    final entryStatus = forfeited
        ? 'forfeited'
        : (completed >= passCount ? 'completed' : (completed > 0 ? 'in_progress' : 'registered'));

    return TournamentEntry(
      entryId: entryId,
      tournamentId: tournamentId,
      accountId: accountId,
      memberId: memberId,
      displayName: displayName,
      dialInMs: dialInMs,
      passesCompleted: completed,
      greenCount: greens,
      redLightCount: reds,
      isForfeited: forfeited,
      forfeitPassNumber: forfeitPass,
      totalScoredMs: totalScored,
      avgScoredMs: avg,
      status: entryStatus,
      passes: List.unmodifiable(records),
    );
  }

  /// Standings comparator matching backend tie-breakers:
  /// 1. Non-forfeited drivers rank ahead of forfeited drivers.
  /// 2. Among non-forfeited drivers: lower avgScoredMs wins, then lower totalScoredMs.
  /// 3. Among forfeited drivers: later forfeitPassNumber wins (higher pass number),
  ///    then lower totalScoredMs, then lower avgScoredMs.
  static int compareStandings(TournamentEntry a, TournamentEntry b) {
    if (a.isForfeited != b.isForfeited) {
      return a.isForfeited ? 1 : -1;
    }

    if (!a.isForfeited) {
      final aAvg = a.avgScoredMs ?? double.infinity;
      final bAvg = b.avgScoredMs ?? double.infinity;
      if (aAvg != bAvg) return aAvg.compareTo(bAvg);
      if (a.totalScoredMs != b.totalScoredMs) {
        return a.totalScoredMs.compareTo(b.totalScoredMs);
      }
      return a.entryId.compareTo(b.entryId);
    }

    final aPass = a.forfeitPassNumber ?? 0;
    final bPass = b.forfeitPassNumber ?? 0;
    if (aPass != bPass) return bPass.compareTo(aPass);
    if (a.totalScoredMs != b.totalScoredMs) {
      return a.totalScoredMs.compareTo(b.totalScoredMs);
    }
    final aAvg = a.avgScoredMs ?? double.infinity;
    final bAvg = b.avgScoredMs ?? double.infinity;
    if (aAvg != bAvg) return aAvg.compareTo(bAvg);
    return a.entryId.compareTo(b.entryId);
  }

  factory TournamentEntry.fromJson(Map<String, dynamic> json) {
    final avgRaw = json['avg_scored_ms'];
    double? parsedAvg;
    if (avgRaw is num) {
      parsedAvg = avgRaw.toDouble();
    } else if (avgRaw != null) {
      parsedAvg = double.tryParse(avgRaw.toString());
    }

    final rawPasses = json['passes'];
    final parsedPasses = <TournamentPassRecord>[];
    if (rawPasses is List) {
      for (var i = 0; i < rawPasses.length; i++) {
        final item = rawPasses[i];
        if (item is Map<String, dynamic>) {
          parsedPasses.add(
            TournamentPassRecord.fromJson(item, fallbackPassNumber: i + 1),
          );
        } else if (item is Map) {
          parsedPasses.add(
            TournamentPassRecord.fromJson(
              Map<String, dynamic>.from(item),
              fallbackPassNumber: i + 1,
            ),
          );
        }
      }
    }

    return TournamentEntry(
      rank: json['rank'] == null ? null : _parseInt(json['rank'], 0),
      entryId: _parseInt(json['entry_id'], 0),
      tournamentId: _parseInt(json['tournament_id'], 0),
      accountId: _parseInt(json['account_id'], 0),
      memberId: json['member_id'] == null ? null : _parseInt(json['member_id'], 0),
      displayName: (json['display_name']?.toString() ?? 'NDRL Racer').trim(),
      dialInMs: _parseInt(json['dial_in_ms'], 0),
      passesCompleted: _parseInt(json['passes_completed'], 0),
      greenCount: _parseInt(json['green_count'], 0),
      redLightCount: _parseInt(json['red_light_count'], 0),
      isForfeited: json['is_forfeited'] == true || _parseInt(json['is_forfeited'], 0) == 1,
      forfeitPassNumber: json['forfeit_pass_number'] == null
          ? null
          : _parseInt(json['forfeit_pass_number'], 0),
      totalScoredMs: _parseInt(json['total_scored_ms'], 0),
      avgScoredMs: parsedAvg,
      status: json['status']?.toString() ?? 'registered',
      passes: List.unmodifiable(parsedPasses),
    );
  }
}

class TournamentDetailData {
  const TournamentDetailData({
    required this.tournament,
    required this.standings,
  });

  final PracticeTreeTournament tournament;
  final List<TournamentEntry> standings;
}

class LeaderboardEntry {
  const LeaderboardEntry({
    required this.rank,
    required this.accountId,
    this.memberId,
    required this.displayName,
    required this.mode,
    required this.sampleSize,
    required this.greenCount,
    required this.redLightCount,
    required this.dialInMs,
    required this.scoredAvgMs,
    this.rawAvgMs,
    this.bestGreenMs,
    this.submittedAt,
  });

  final int rank;
  final int accountId;
  final int? memberId;
  final String displayName;
  final TreeMode mode;
  final int sampleSize;
  final int greenCount;
  final int redLightCount;
  final int dialInMs;
  final double scoredAvgMs;
  final double? rawAvgMs;
  final int? bestGreenMs;
  final String? submittedAt;

  String get formattedScoredAvg =>
      PracticeRunResult.formatDragSeconds(scoredAvgMs.round());
  String get formattedDialIn => PracticeRunResult.formatDragSeconds(dialInMs);

  factory LeaderboardEntry.fromJson(Map<String, dynamic> json) {
    final modeRaw = json['tree_mode']?.toString().toLowerCase() ?? 'sportsman';
    final scoredRaw = json['scored_avg_ms'];
    final scored = scoredRaw is num
        ? scoredRaw.toDouble()
        : (double.tryParse(scoredRaw?.toString() ?? '') ?? 0.0);

    final rawAvgRaw = json['raw_avg_ms'];
    final rawAvg = rawAvgRaw is num
        ? rawAvgRaw.toDouble()
        : (rawAvgRaw == null ? null : double.tryParse(rawAvgRaw.toString()));

    return LeaderboardEntry(
      rank: _parseInt(json['rank'], 1),
      accountId: _parseInt(json['account_id'], 0),
      memberId: json['member_id'] == null ? null : _parseInt(json['member_id'], 0),
      displayName: (json['display_name']?.toString() ?? 'NDRL Racer').trim(),
      mode: modeRaw == 'pro' ? TreeMode.pro : TreeMode.sportsman,
      sampleSize: _parseInt(json['sample_size'], 10),
      greenCount: _parseInt(json['green_count'], 0),
      redLightCount: _parseInt(json['red_light_count'], 0),
      dialInMs: _parseInt(json['dial_in_ms'], 0),
      scoredAvgMs: scored,
      rawAvgMs: rawAvg,
      bestGreenMs: json['best_green_ms'] == null
          ? null
          : _parseInt(json['best_green_ms'], 0),
      submittedAt: json['submitted_at']?.toString(),
    );
  }
}

int _parseInt(Object? raw, int fallback) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  if (raw == null) return fallback;
  return int.tryParse(raw.toString().trim()) ?? fallback;
}
