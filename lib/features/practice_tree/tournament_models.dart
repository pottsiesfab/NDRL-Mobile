import 'tree_models.dart';

enum TournamentScoringStyle {
  avg,
  bestOfN,
  consistency,
  matchPlay;

  static TournamentScoringStyle fromApi(Object? raw) {
    final v = raw?.toString().trim().toLowerCase() ?? '';
    return switch (v) {
      'best_of_n' => TournamentScoringStyle.bestOfN,
      'consistency' => TournamentScoringStyle.consistency,
      'match_play' => TournamentScoringStyle.matchPlay,
      _ => TournamentScoringStyle.avg,
    };
  }

  String get label => switch (this) {
        TournamentScoringStyle.avg => 'Average of N',
        TournamentScoringStyle.bestOfN => 'Best Light of N',
        TournamentScoringStyle.consistency => 'Tightest Spread',
        TournamentScoringStyle.matchPlay => 'Match Play (Pass vs Pass)',
      };

  String get shortLabel => switch (this) {
        TournamentScoringStyle.avg => 'AVG',
        TournamentScoringStyle.bestOfN => 'BEST LIGHT',
        TournamentScoringStyle.consistency => 'SPREAD',
        TournamentScoringStyle.matchPlay => 'MATCH PLAY',
      };
}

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
        TournamentStatus.open => 'Qualifying Open',
        TournamentStatus.active => 'Eliminations Live',
        TournamentStatus.completed => 'Completed',
        TournamentStatus.cancelled => 'Cancelled',
        TournamentStatus.unknown => 'Unknown',
      };

  bool get canRegister => this == TournamentStatus.open;
  bool get isQualifyingOpen => this == TournamentStatus.open;
  bool get isEliminationsActive => this == TournamentStatus.active;
  bool get canSubmitRound => this == TournamentStatus.open;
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
    this.clientPassUuid,
    this.recordedAt,
  });

  final int passNumber;
  final int reactionTimeMs;
  final int scoredRtMs;
  final bool isRedLight;
  final int? dialInMs;
  final int? rawTriggerRtMs;
  final bool triggeredForfeit;
  final String? clientPassUuid;
  final String? recordedAt;

  String get formattedRt => PracticeRunResult.formatDragSeconds(reactionTimeMs);
  String get formattedScoredRt => PracticeRunResult.formatDragSeconds(scoredRtMs);
  String get formattedDialIn => dialInMs == null
      ? '--'
      : PracticeRunResult.formatDragSeconds(dialInMs!);
  String get formattedTriggerRt => rawTriggerRtMs == null
      ? '--'
      : PracticeRunResult.formatDragSeconds(rawTriggerRtMs!);

  Map<String, dynamic> toSubmissionJson() => <String, dynamic>{
        'pass_number': passNumber,
        'reaction_time_ms': reactionTimeMs,
        if (dialInMs != null) 'dial_in_ms': dialInMs,
        if (rawTriggerRtMs != null) 'raw_trigger_rt_ms': rawTriggerRtMs,
        if (clientPassUuid != null) 'client_pass_uuid': clientPassUuid,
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
        : (json['is_red_light'] is num
            ? (json['is_red_light'] as num) == 1
            : rtMs < 0);
    final scored = json['scored_rt_ms'] != null
        ? _parseInt(
            json['scored_rt_ms'],
            isRed ? penaltyBaseMs + rtMs.abs() : rtMs,
          )
        : (isRed ? penaltyBaseMs + rtMs.abs() : rtMs);

    return TournamentPassRecord(
      passNumber: passNum,
      reactionTimeMs: rtMs,
      scoredRtMs: scored,
      isRedLight: isRed,
      dialInMs:
          json['dial_in_ms'] == null ? null : _parseInt(json['dial_in_ms'], 0),
      rawTriggerRtMs: json['raw_trigger_rt_ms'] == null
          ? null
          : _parseInt(json['raw_trigger_rt_ms'], 0),
      triggeredForfeit: _parseBool(json['triggered_forfeit'], false),
      clientPassUuid: json['client_pass_uuid']?.toString(),
      recordedAt: json['recorded_at']?.toString(),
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
    this.scoringStyle = TournamentScoringStyle.avg,
    this.maxRedLights = 2,
    this.penaltyBaseMs = 50,
    this.humanBaselineMs = PracticeTreeConfig.defaultHumanBaselineMs,
    this.maxDialInMs = PracticeTreeConfig.defaultMaxDialInMs,
    this.qualifyingAttemptsAllowed = 1,
    this.roundDurationHours = 24,
    this.roundCutoffTimeUtc,
    this.allowDialInAdjust = true,
    this.forceRandomDropDelay = true,
    this.blindMatchups = true,
    this.byeRunRequired = false,
    this.doubleDnsRule = 'higher_seed',
    this.advanceEarlyWhenRoundComplete = false,
    this.maxEntries,
    this.entriesCount = 0,
    this.status = TournamentStatus.open,
    this.bracketSize,
    this.totalRounds = 0,
    this.currentRound = 0,
    this.championEntryId,
    this.championDisplayName,
    this.activeRoundName,
    this.activeRoundEndsAt,
    this.registrationOpensAt,
    this.qualifyingStartsAt,
    this.qualifyingEndsAt,
    this.startsAt,
    this.endsAt,
    this.completedAt,
    this.myActionState,
  });

  final int tournamentId;
  final String title;
  final String? description;
  final TreeMode mode;
  final int passCount;
  final TournamentScoringStyle scoringStyle;
  final int maxRedLights;
  final int penaltyBaseMs;
  final int humanBaselineMs;
  final int maxDialInMs;
  final int qualifyingAttemptsAllowed;
  final int roundDurationHours;
  final String? roundCutoffTimeUtc;
  final bool allowDialInAdjust;
  final bool forceRandomDropDelay;
  final bool blindMatchups;
  final bool byeRunRequired;
  final String doubleDnsRule;
  final bool advanceEarlyWhenRoundComplete;
  final int? maxEntries;
  final int entriesCount;
  final TournamentStatus status;
  final int? bracketSize;
  final int totalRounds;
  final int currentRound;
  final int? championEntryId;
  final String? championDisplayName;
  final String? activeRoundName;
  final String? activeRoundEndsAt;
  final String? registrationOpensAt;
  final String? qualifyingStartsAt;
  final String? qualifyingEndsAt;
  final String? startsAt;
  final String? endsAt;
  final String? completedAt;
  final String? myActionState;

  String get formattedPenaltyBase =>
      PracticeRunResult.formatDragSeconds(penaltyBaseMs);
  String get formattedHumanBaseline =>
      PracticeRunResult.formatDragSeconds(humanBaselineMs);
  String get formattedMaxDialIn =>
      PracticeRunResult.formatDragSeconds(maxDialInMs);

  DateTime? get currentDeadlineUtc {
    if (status == TournamentStatus.open) {
      return parseTournamentUtc(qualifyingEndsAt ?? endsAt);
    }
    if (status == TournamentStatus.active) {
      return parseTournamentUtc(activeRoundEndsAt);
    }
    return null;
  }

  PracticeTreeConfig toTreeConfig() => PracticeTreeConfig(
        humanBaselineMs: humanBaselineMs,
        maxDialInMs: maxDialInMs,
        redLightPenaltyMs: penaltyBaseMs,
        lastTenWindowSize: passCount,
      );

  factory PracticeTreeTournament.fromJson(Map<String, dynamic> json) {
    final modeRaw = json['tree_mode']?.toString().toLowerCase() ?? 'sportsman';
    final mode = modeRaw == 'pro' ? TreeMode.pro : TreeMode.sportsman;

    return PracticeTreeTournament(
      tournamentId: _parseInt(json['tournament_id'], 0),
      title: (json['title']?.toString() ?? 'Practice Tree Tournament').trim(),
      description: json['description']?.toString(),
      mode: mode,
      passCount: _parseInt(json['pass_count'], 10).clamp(1, 30),
      scoringStyle: TournamentScoringStyle.fromApi(json['scoring_style']),
      maxRedLights: _parseInt(json['max_red_lights'], 2).clamp(0, 10),
      penaltyBaseMs: _parseInt(json['penalty_base_ms'], 50).clamp(0, 2000),
      humanBaselineMs: _parseInt(
        json['human_baseline_ms'],
        PracticeTreeConfig.defaultHumanBaselineMs,
      ).clamp(0, 1000),
      maxDialInMs: _parseInt(
        json['max_dial_in_ms'],
        PracticeTreeConfig.defaultMaxDialInMs,
      ).clamp(0, 1000),
      qualifyingAttemptsAllowed:
          _parseInt(json['qualifying_attempts_allowed'], 1).clamp(1, 20),
      roundDurationHours:
          _parseInt(json['round_duration_hours'], 24).clamp(1, 168),
      roundCutoffTimeUtc: json['round_cutoff_time_utc']?.toString(),
      allowDialInAdjust: _parseBool(json['allow_dial_in_adjust'], true),
      forceRandomDropDelay: _parseBool(json['force_random_drop_delay'], true),
      blindMatchups: _parseBool(json['blind_matchups'], true),
      byeRunRequired: _parseBool(json['bye_run_required'], false),
      doubleDnsRule:
          (json['double_dns_rule']?.toString() ?? 'higher_seed').trim(),
      advanceEarlyWhenRoundComplete:
          _parseBool(json['advance_early_when_round_complete'], false),
      maxEntries: json['max_entries'] == null
          ? null
          : _parseInt(json['max_entries'], 0),
      entriesCount: _parseInt(json['entries_count'], 0),
      status: TournamentStatus.fromApi(json['status']),
      bracketSize: json['bracket_size'] == null
          ? null
          : _parseInt(json['bracket_size'], 0),
      totalRounds: _parseInt(json['total_rounds'], 0),
      currentRound: _parseInt(json['current_round'], 0),
      championEntryId: json['champion_entry_id'] == null
          ? null
          : _parseInt(json['champion_entry_id'], 0),
      championDisplayName: json['champion_display_name']?.toString(),
      activeRoundName: json['active_round_name']?.toString(),
      activeRoundEndsAt: json['active_round_ends_at']?.toString(),
      registrationOpensAt: json['registration_opens_at']?.toString(),
      qualifyingStartsAt: json['qualifying_starts_at']?.toString(),
      qualifyingEndsAt: json['qualifying_ends_at']?.toString(),
      startsAt: json['starts_at']?.toString(),
      endsAt: json['ends_at']?.toString(),
      completedAt: json['completed_at']?.toString(),
      myActionState: json['my_action_state']?.toString(),
    );
  }
}

class TournamentSession {
  const TournamentSession({
    required this.sessionId,
    required this.tournamentId,
    required this.entryId,
    required this.accountId,
    required this.contextType,
    this.matchId,
    this.attemptNumber = 1,
    this.startingDialInMs = 0,
    this.lastDialInMs = 0,
    this.passesCompleted = 0,
    this.greenCount = 0,
    this.redLightCount = 0,
    this.isForfeited = false,
    this.forfeitPassNumber,
    this.totalScoredMs = 0,
    this.avgScoredMs,
    this.bestGreenMs,
    this.spreadMs,
    this.status = 'in_progress',
    this.startedAt,
    this.completedAt,
    this.passes = const <TournamentPassRecord>[],
  });

  final int sessionId;
  final int tournamentId;
  final int entryId;
  final int accountId;
  final String contextType; // 'qualifying' | 'match'
  final int? matchId;
  final int attemptNumber;
  final int startingDialInMs;
  final int lastDialInMs;
  final int passesCompleted;
  final int greenCount;
  final int redLightCount;
  final bool isForfeited;
  final int? forfeitPassNumber;
  final int totalScoredMs;
  final double? avgScoredMs;
  final int? bestGreenMs;
  final int? spreadMs;
  final String status; // 'in_progress' | 'completed' | 'forfeited' | 'dns'
  final String? startedAt;
  final String? completedAt;
  final List<TournamentPassRecord> passes;

  bool get isInProgress => status == 'in_progress';
  bool get isCompleted => status == 'completed';
  bool get isForfeitedStatus => status == 'forfeited' || isForfeited;
  bool get isDns => status == 'dns';
  bool get isFinished => !isInProgress;

  String get formattedAvgScored => avgScoredMs == null
      ? '--'
      : PracticeRunResult.formatDragSeconds(avgScoredMs!.round());
  String get formattedTotalScored =>
      PracticeRunResult.formatDragSeconds(totalScoredMs);
  String get formattedLastDialIn =>
      PracticeRunResult.formatDragSeconds(lastDialInMs);
  String get formattedBestGreen => bestGreenMs == null
      ? '--'
      : PracticeRunResult.formatDragSeconds(bestGreenMs!);
  String get formattedSpread => spreadMs == null
      ? '--'
      : PracticeRunResult.formatDragSeconds(spreadMs!);

  factory TournamentSession.fromJson(
    Map<String, dynamic> json, {
    int penaltyBaseMs = 50,
  }) {
    final parsedPasses = _parsePassList(
      json['passes'],
      penaltyBaseMs: penaltyBaseMs,
    );
    return TournamentSession(
      sessionId: _parseInt(json['session_id'], 0),
      tournamentId: _parseInt(json['tournament_id'], 0),
      entryId: _parseInt(json['entry_id'], 0),
      accountId: _parseInt(json['account_id'], 0),
      contextType: (json['context_type']?.toString() ?? 'qualifying').trim(),
      matchId: json['match_id'] == null ? null : _parseInt(json['match_id'], 0),
      attemptNumber: _parseInt(json['attempt_number'], 1),
      startingDialInMs: _parseInt(json['starting_dial_in_ms'], 0),
      lastDialInMs: _parseInt(json['last_dial_in_ms'], 0),
      passesCompleted: _parseInt(json['passes_completed'], parsedPasses.length),
      greenCount: _parseInt(json['green_count'], 0),
      redLightCount: _parseInt(json['red_light_count'], 0),
      isForfeited: _parseBool(json['is_forfeited'], false),
      forfeitPassNumber: json['forfeit_pass_number'] == null
          ? null
          : _parseInt(json['forfeit_pass_number'], 0),
      totalScoredMs: _parseInt(json['total_scored_ms'], 0),
      avgScoredMs: _parseDouble(json['avg_scored_ms']),
      bestGreenMs: json['best_green_ms'] == null
          ? null
          : _parseInt(json['best_green_ms'], 0),
      spreadMs: json['spread_ms'] == null
          ? null
          : _parseInt(json['spread_ms'], 0),
      status: (json['status']?.toString() ?? 'in_progress').trim(),
      startedAt: json['started_at']?.toString(),
      completedAt: json['completed_at']?.toString(),
      passes: List.unmodifiable(parsedPasses),
    );
  }
}

class TournamentMatchSide {
  const TournamentMatchSide({
    this.entryId,
    this.accountId,
    required this.displayName,
    this.seedNumber,
    required this.status,
    this.scoreHidden = false,
    this.session,
  });

  final int? entryId;
  final int? accountId;
  final String displayName;
  final int? seedNumber;
  final String status; // 'pending' | 'in_progress' | 'completed' | 'forfeited' | 'dns' | 'bye'
  final bool scoreHidden;
  final TournamentSession? session;

  bool get isBye => entryId == null || status == 'bye';
  bool get hasFinished =>
      status == 'completed' || status == 'forfeited' || status == 'dns';

  factory TournamentMatchSide.fromJson(
    Map<String, dynamic> json, {
    int penaltyBaseMs = 50,
  }) {
    final rawSession = json['session'];
    return TournamentMatchSide(
      entryId: json['entry_id'] == null ? null : _parseInt(json['entry_id'], 0),
      accountId:
          json['account_id'] == null ? null : _parseInt(json['account_id'], 0),
      displayName: (json['display_name']?.toString() ?? 'TBD').trim(),
      seedNumber: json['seed_number'] == null
          ? null
          : _parseInt(json['seed_number'], 0),
      status: (json['status']?.toString() ?? 'pending').trim(),
      scoreHidden: _parseBool(json['score_hidden'], false),
      session: rawSession is Map
          ? TournamentSession.fromJson(
              Map<String, dynamic>.from(rawSession),
              penaltyBaseMs: penaltyBaseMs,
            )
          : null,
    );
  }
}

class TournamentMatch {
  const TournamentMatch({
    required this.matchId,
    required this.tournamentId,
    required this.roundId,
    required this.roundNumber,
    required this.matchNumber,
    required this.status,
    this.winnerEntryId,
    this.winReason,
    this.entry1PassWins,
    this.entry2PassWins,
    this.passTies,
    this.resolvedAt,
    this.scoresRevealed = false,
    required this.side1,
    required this.side2,
  });

  final int matchId;
  final int tournamentId;
  final int roundId;
  final int roundNumber;
  final int matchNumber;
  final String status; // 'pending' | 'active' | 'completed'
  final int? winnerEntryId;
  final String? winReason;
  final int? entry1PassWins;
  final int? entry2PassWins;
  final int? passTies;
  final String? resolvedAt;
  final bool scoresRevealed;
  final TournamentMatchSide side1;
  final TournamentMatchSide side2;

  bool get isCompleted => status == 'completed';
  bool get isBye => side1.isBye || side2.isBye;

  String? get matchPlayScoreLabel {
    if (entry1PassWins == null || entry2PassWins == null) return null;
    final t = passTies ?? 0;
    return t > 0
        ? '$entry1PassWins - $entry2PassWins ($t T)'
        : '$entry1PassWins - $entry2PassWins';
  }

  String get winReasonLabel => switch (winReason) {
        'match_play' =>
            matchPlayScoreLabel != null ? 'MATCH PLAY $matchPlayScoreLabel' : 'MATCH PLAY',
        'score' => 'BETTER SCORE',
        'tiebreaker' => 'TIEBREAKER',
        'opponent_forfeit' => 'OPP FOUL',
        'forfeit_tiebreaker' => 'FOUL TIEBREAK',
        'broke_bye' => 'BROKE BYE',
        'bye' => 'BYE',
        'double_dns_seed' => 'DOUBLE DNS',
        'double_dns_bye' => 'DOUBLE DNS',
        _ => '',
      };

  TournamentMatchSide? sideForAccount(int? accountId) {
    if (accountId == null) return null;
    if (side1.accountId == accountId) return side1;
    if (side2.accountId == accountId) return side2;
    return null;
  }

  TournamentMatchSide? opponentForAccount(int? accountId) {
    if (accountId == null) return null;
    if (side1.accountId == accountId) return side2;
    if (side2.accountId == accountId) return side1;
    return null;
  }

  factory TournamentMatch.fromJson(
    Map<String, dynamic> json, {
    int penaltyBaseMs = 50,
  }) {
    final s1 = json['side1'] is Map
        ? TournamentMatchSide.fromJson(
            Map<String, dynamic>.from(json['side1'] as Map),
            penaltyBaseMs: penaltyBaseMs,
          )
        : const TournamentMatchSide(displayName: 'TBD', status: 'pending');
    final s2 = json['side2'] is Map
        ? TournamentMatchSide.fromJson(
            Map<String, dynamic>.from(json['side2'] as Map),
            penaltyBaseMs: penaltyBaseMs,
          )
        : const TournamentMatchSide(displayName: 'BYE', status: 'bye');

    return TournamentMatch(
      matchId: _parseInt(json['match_id'], 0),
      tournamentId: _parseInt(json['tournament_id'], 0),
      roundId: _parseInt(json['round_id'], 0),
      roundNumber: _parseInt(json['round_number'], 1),
      matchNumber: _parseInt(json['match_number'], 1),
      status: (json['status']?.toString() ?? 'active').trim(),
      winnerEntryId: json['winner_entry_id'] == null
          ? null
          : _parseInt(json['winner_entry_id'], 0),
      winReason: json['win_reason']?.toString(),
      entry1PassWins: json['entry1_pass_wins'] == null
          ? null
          : _parseInt(json['entry1_pass_wins'], 0),
      entry2PassWins: json['entry2_pass_wins'] == null
          ? null
          : _parseInt(json['entry2_pass_wins'], 0),
      passTies: json['pass_ties'] == null
          ? null
          : _parseInt(json['pass_ties'], 0),
      resolvedAt: json['resolved_at']?.toString(),
      scoresRevealed: _parseBool(json['scores_revealed'], false),
      side1: s1,
      side2: s2,
    );
  }
}

class TournamentRound {
  const TournamentRound({
    required this.roundId,
    required this.roundNumber,
    required this.roundName,
    this.startsAt,
    this.endsAt,
    required this.status,
    this.scoredAt,
    this.matches = const <TournamentMatch>[],
  });

  final int roundId;
  final int roundNumber;
  final String roundName;
  final String? startsAt;
  final String? endsAt;
  final String status; // 'scheduled' | 'active' | 'completed'
  final String? scoredAt;
  final List<TournamentMatch> matches;

  bool get isActive => status == 'active';
  bool get isCompleted => status == 'completed';
  DateTime? get endsAtUtc => parseTournamentUtc(endsAt);

  factory TournamentRound.fromJson(
    Map<String, dynamic> json, {
    int penaltyBaseMs = 50,
  }) {
    final rawMatches = json['matches'];
    final matches = <TournamentMatch>[];
    if (rawMatches is List) {
      for (final item in rawMatches) {
        if (item is Map) {
          matches.add(
            TournamentMatch.fromJson(
              Map<String, dynamic>.from(item),
              penaltyBaseMs: penaltyBaseMs,
            ),
          );
        }
      }
    }
    return TournamentRound(
      roundId: _parseInt(json['round_id'], 0),
      roundNumber: _parseInt(json['round_number'], 1),
      roundName: (json['round_name']?.toString() ?? 'Round 1').trim(),
      startsAt: json['starts_at']?.toString(),
      endsAt: json['ends_at']?.toString(),
      status: (json['status']?.toString() ?? 'active').trim(),
      scoredAt: json['scored_at']?.toString(),
      matches: List.unmodifiable(matches),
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
    this.seedNumber,
    this.qualifyingSessionId,
    this.qualifyingAttemptsUsed = 0,
    this.dialInMs = 0,
    this.passesCompleted = 0,
    this.greenCount = 0,
    this.redLightCount = 0,
    this.isForfeited = false,
    this.forfeitPassNumber,
    this.totalScoredMs = 0,
    this.avgScoredMs,
    this.bestGreenMs,
    this.spreadMs,
    this.status = 'registered',
    this.eliminatedInRound,
    this.finalPlacement,
    this.passes = const <TournamentPassRecord>[],
  });

  final int? rank;
  final int entryId;
  final int tournamentId;
  final int accountId;
  final int? memberId;
  final String displayName;
  final int? seedNumber;
  final int? qualifyingSessionId;
  final int qualifyingAttemptsUsed;
  final int dialInMs;
  final int passesCompleted;
  final int greenCount;
  final int redLightCount;
  final bool isForfeited;
  final int? forfeitPassNumber;
  final int totalScoredMs;
  final double? avgScoredMs;
  final int? bestGreenMs;
  final int? spreadMs;
  final String status;
  final int? eliminatedInRound;
  final int? finalPlacement;
  final List<TournamentPassRecord> passes;

  String get formattedDialIn => PracticeRunResult.formatDragSeconds(dialInMs);
  String get formattedTotalScored =>
      PracticeRunResult.formatDragSeconds(totalScoredMs);
  String get formattedAvgScored => avgScoredMs == null
      ? '--'
      : PracticeRunResult.formatDragSeconds(avgScoredMs!.round());
  String get formattedBestGreen => bestGreenMs == null
      ? '--'
      : PracticeRunResult.formatDragSeconds(bestGreenMs!);
  String get formattedSpread => spreadMs == null
      ? '--'
      : PracticeRunResult.formatDragSeconds(spreadMs!);

  /// Evaluates a live or completed round in Flutter using red light penalty scoring
  /// and the auto-forfeit rule (stops immediately upon exceeding maxRedLights).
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
    int? bestGreen;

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
        if (bestGreen == null || run.reactionTimeMs < bestGreen) {
          bestGreen = run.reactionTimeMs;
        }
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

      if (forfeited) {
        break;
      }
    }

    final completed = records.length;
    final double? avg = completed == 0 ? null : totalScored / completed;
    final entryStatus = forfeited
        ? 'forfeited'
        : (completed >= passCount
            ? 'completed'
            : (completed > 0 ? 'in_progress' : 'registered'));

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
      bestGreenMs: bestGreen,
      status: entryStatus,
      passes: List.unmodifiable(records),
    );
  }

  static int _standingGroup(TournamentEntry e) {
    final s = e.status.toLowerCase();
    if (s == 'completed' && !e.isForfeited) return 0;
    if (s == 'forfeited' || e.isForfeited) return 1;
    if (s == 'in_progress') return 2;
    return 3; // registered / dns
  }

  /// Standings comparator matching backend:
  /// 0. Completed (non-forfeited): lower avgScoredMs, lower totalScoredMs, lower bestGreenMs.
  /// 1. Forfeited: higher forfeitPassNumber (lasted longer), lower totalScoredMs, lower avgScoredMs.
  /// 2. In progress: more passesCompleted.
  /// 3. Registered / DNS: bottom of standings.
  static int compareStandings(TournamentEntry a, TournamentEntry b) {
    final ga = _standingGroup(a);
    final gb = _standingGroup(b);
    if (ga != gb) return ga.compareTo(gb);

    if (ga == 0) {
      final aAvg = a.avgScoredMs ?? double.infinity;
      final bAvg = b.avgScoredMs ?? double.infinity;
      if (aAvg != bAvg) return aAvg.compareTo(bAvg);
      if (a.totalScoredMs != b.totalScoredMs) {
        return a.totalScoredMs.compareTo(b.totalScoredMs);
      }
      final aBest = a.bestGreenMs ?? 1 << 30;
      final bBest = b.bestGreenMs ?? 1 << 30;
      if (aBest != bBest) return aBest.compareTo(bBest);
      return a.entryId.compareTo(b.entryId);
    }

    if (ga == 1) {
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

    if (ga == 2) {
      if (a.passesCompleted != b.passesCompleted) {
        return b.passesCompleted.compareTo(a.passesCompleted);
      }
      return a.entryId.compareTo(b.entryId);
    }

    return a.entryId.compareTo(b.entryId);
  }

  factory TournamentEntry.fromJson(
    Map<String, dynamic> json, {
    int penaltyBaseMs = 50,
  }) {
    final parsedPasses = _parsePassList(
      json['passes'],
      penaltyBaseMs: penaltyBaseMs,
    );

    return TournamentEntry(
      rank: json['rank'] == null ? null : _parseInt(json['rank'], 0),
      entryId: _parseInt(json['entry_id'], 0),
      tournamentId: _parseInt(json['tournament_id'], 0),
      accountId: _parseInt(json['account_id'], 0),
      memberId:
          json['member_id'] == null ? null : _parseInt(json['member_id'], 0),
      displayName: (json['display_name']?.toString() ?? 'NDRL Racer').trim(),
      seedNumber: json['seed_number'] == null
          ? null
          : _parseInt(json['seed_number'], 0),
      qualifyingSessionId: json['qualifying_session_id'] == null
          ? null
          : _parseInt(json['qualifying_session_id'], 0),
      qualifyingAttemptsUsed: _parseInt(json['qualifying_attempts_used'], 0),
      dialInMs: _parseInt(json['dial_in_ms'], 0),
      passesCompleted: _parseInt(json['passes_completed'], 0),
      greenCount: _parseInt(json['green_count'], 0),
      redLightCount: _parseInt(json['red_light_count'], 0),
      isForfeited: _parseBool(json['is_forfeited'], false),
      forfeitPassNumber: json['forfeit_pass_number'] == null
          ? null
          : _parseInt(json['forfeit_pass_number'], 0),
      totalScoredMs: _parseInt(json['total_scored_ms'], 0),
      avgScoredMs: _parseDouble(json['avg_scored_ms']),
      bestGreenMs: json['best_green_ms'] == null
          ? null
          : _parseInt(json['best_green_ms'], 0),
      spreadMs: json['spread_ms'] == null
          ? null
          : _parseInt(json['spread_ms'], 0),
      status: json['status']?.toString() ?? 'registered',
      eliminatedInRound: json['eliminated_in_round'] == null
          ? null
          : _parseInt(json['eliminated_in_round'], 0),
      finalPlacement: json['final_placement'] == null
          ? null
          : _parseInt(json['final_placement'], 0),
      passes: List.unmodifiable(parsedPasses),
    );
  }
}

class TournamentDetailData {
  const TournamentDetailData({
    required this.tournament,
    required this.standings,
    this.rounds = const <TournamentRound>[],
    this.myEntry,
    this.myActiveMatch,
    this.myActiveSession,
    this.myQualifyingSessions = const <TournamentSession>[],
    this.serverUtc,
  });

  final PracticeTreeTournament tournament;
  final List<TournamentEntry> standings;
  final List<TournamentRound> rounds;
  final TournamentEntry? myEntry;
  final TournamentMatch? myActiveMatch;
  final TournamentSession? myActiveSession;
  final List<TournamentSession> myQualifyingSessions;
  final DateTime? serverUtc;
}

class TournamentSessionStartResponse {
  const TournamentSessionStartResponse({
    required this.resumed,
    required this.tournament,
    required this.session,
    this.deadlineAt,
    this.roundName,
    this.serverUtc,
  });

  final bool resumed;
  final PracticeTreeTournament tournament;
  final TournamentSession session;
  final String? deadlineAt;
  final String? roundName;
  final DateTime? serverUtc;
}

class TournamentPassSubmitResponse {
  const TournamentPassSubmitResponse({
    required this.idempotentReplay,
    required this.sessionFinished,
    required this.triggeredForfeit,
    required this.session,
    this.match,
  });

  final bool idempotentReplay;
  final bool sessionFinished;
  final bool triggeredForfeit;
  final TournamentSession session;
  final TournamentMatch? match;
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
    final scored = _parseDouble(json['scored_avg_ms']) ?? 0.0;
    final rawAvg = _parseDouble(json['raw_avg_ms']);

    return LeaderboardEntry(
      rank: _parseInt(json['rank'], 1),
      accountId: _parseInt(json['account_id'], 0),
      memberId:
          json['member_id'] == null ? null : _parseInt(json['member_id'], 0),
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

/// Parses UTC datetime strings returned by MariaDB (`YYYY-MM-DD HH:MM:SS` or ISO-8601).
DateTime? parseTournamentUtc(String? raw) {
  if (raw == null || raw.trim().isEmpty) return null;
  final cleaned = raw.trim();
  final normalized = cleaned.contains('T')
      ? cleaned
      : '${cleaned.replaceFirst(' ', 'T')}Z';
  final parsed = DateTime.tryParse(
    normalized.endsWith('Z') || normalized.contains('+')
        ? normalized
        : '${normalized}Z',
  );
  return parsed?.toUtc();
}

String formatCountdownDuration(Duration remaining) {
  if (remaining.isNegative || remaining.inSeconds <= 0) {
    return 'Closing now';
  }
  final days = remaining.inDays;
  final hours = remaining.inHours % 24;
  final minutes = remaining.inMinutes % 60;
  if (days > 0) {
    return '${days}d ${hours}h left';
  }
  if (hours > 0) {
    return '${hours}h ${minutes}m left';
  }
  final secs = remaining.inSeconds % 60;
  return '${minutes}m ${secs}s left';
}

List<TournamentPassRecord> _parsePassList(
  Object? raw, {
  int penaltyBaseMs = 50,
}) {
  final out = <TournamentPassRecord>[];
  if (raw is List) {
    for (var i = 0; i < raw.length; i++) {
      final item = raw[i];
      if (item is Map<String, dynamic>) {
        out.add(
          TournamentPassRecord.fromJson(
            item,
            penaltyBaseMs: penaltyBaseMs,
            fallbackPassNumber: i + 1,
          ),
        );
      } else if (item is Map) {
        out.add(
          TournamentPassRecord.fromJson(
            Map<String, dynamic>.from(item),
            penaltyBaseMs: penaltyBaseMs,
            fallbackPassNumber: i + 1,
          ),
        );
      }
    }
  }
  return out;
}

int _parseInt(Object? raw, int fallback) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  if (raw == null) return fallback;
  return int.tryParse(raw.toString().trim()) ?? fallback;
}

double? _parseDouble(Object? raw) {
  if (raw is num) return raw.toDouble();
  if (raw == null) return null;
  return double.tryParse(raw.toString().trim());
}

bool _parseBool(Object? raw, bool fallback) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  if (raw is String) {
    final s = raw.trim().toLowerCase();
    if (s == '1' || s == 'true' || s == 'yes') return true;
    if (s == '0' || s == 'false' || s == 'no') return false;
  }
  return fallback;
}
