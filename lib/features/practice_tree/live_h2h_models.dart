import 'tree_models.dart';

int _asInt(Object? raw, [int fallback = 0]) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  return int.tryParse(raw?.toString() ?? '') ?? fallback;
}

int? _asNullableInt(Object? raw) {
  if (raw == null) return null;
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  return int.tryParse(raw.toString());
}

double? _asNullableDouble(Object? raw) {
  if (raw == null) return null;
  if (raw is double) return raw;
  if (raw is num) return raw.toDouble();
  return double.tryParse(raw.toString());
}

bool _asBool(Object? raw, [bool fallback = false]) {
  if (raw is bool) return raw;
  if (raw is num) return raw != 0;
  final s = raw?.toString().toLowerCase().trim();
  if (s == 'true' || s == '1' || s == 'yes') return true;
  if (s == 'false' || s == '0' || s == 'no') return false;
  return fallback;
}

TreeMode parseLiveTreeMode(Object? raw) {
  final s = raw?.toString().toLowerCase().trim() ?? '';
  return s == 'pro' ? TreeMode.pro : TreeMode.sportsman;
}

class LiveOverallStats {
  const LiveOverallStats({
    required this.accountId,
    required this.treeMode,
    required this.displayName,
    this.rank,
    this.wins = 0,
    this.losses = 0,
    this.ties = 0,
    this.totalMatches = 0,
    this.winPct = 0.0,
    this.stageTimeoutWins = 0,
    this.stageTimeoutLosses = 0,
    this.redLights = 0,
    this.greenPasses = 0,
    this.avgGreenMs,
    this.bestGreenMs,
    this.currentStreak = 0,
    this.bestWinStreak = 0,
    this.lastMatchAt,
  });

  final int accountId;
  final String treeMode;
  final String displayName;
  final int? rank;
  final int wins;
  final int losses;
  final int ties;
  final int totalMatches;
  final double winPct;
  final int stageTimeoutWins;
  final int stageTimeoutLosses;
  final int redLights;
  final int greenPasses;
  final double? avgGreenMs;
  final int? bestGreenMs;
  final int currentStreak;
  final int bestWinStreak;
  final String? lastMatchAt;

  String get recordLabel =>
      ties > 0 ? '$wins-$losses-$ties' : '$wins-$losses';

  String get streakLabel {
    if (currentStreak > 0) return 'W$currentStreak';
    if (currentStreak < 0) return 'L${currentStreak.abs()}';
    return '—';
  }

  factory LiveOverallStats.fromJson(Map<String, dynamic> json) {
    return LiveOverallStats(
      accountId: _asInt(json['account_id']),
      treeMode: json['tree_mode']?.toString() ?? 'all',
      displayName: json['display_name']?.toString() ?? '',
      rank: _asNullableInt(json['rank']),
      wins: _asInt(json['wins']),
      losses: _asInt(json['losses']),
      ties: _asInt(json['ties']),
      totalMatches: _asInt(json['total_matches']),
      winPct: _asNullableDouble(json['win_pct']) ?? 0.0,
      stageTimeoutWins: _asInt(json['stage_timeout_wins']),
      stageTimeoutLosses: _asInt(json['stage_timeout_losses']),
      redLights: _asInt(json['red_lights']),
      greenPasses: _asInt(json['green_passes']),
      avgGreenMs: _asNullableDouble(json['avg_green_ms']),
      bestGreenMs: _asNullableInt(json['best_green_ms']),
      currentStreak: _asInt(json['current_streak']),
      bestWinStreak: _asInt(json['best_win_streak']),
      lastMatchAt: json['last_match_at']?.toString(),
    );
  }
}

class LiveH2hRecord {
  const LiveH2hRecord({
    required this.opponentAccountId,
    required this.opponentDisplayName,
    this.myWins = 0,
    this.opponentWins = 0,
    this.ties = 0,
    this.totalRounds = 0,
    this.lastWinnerAccountId,
    this.lastMatchAt,
  });

  final int opponentAccountId;
  final String opponentDisplayName;
  final int myWins;
  final int opponentWins;
  final int ties;
  final int totalRounds;
  final int? lastWinnerAccountId;
  final String? lastMatchAt;

  String get recordLabel =>
      ties > 0 ? '$myWins-$opponentWins-$ties' : '$myWins-$opponentWins';

  factory LiveH2hRecord.fromJson(Map<String, dynamic> json) {
    return LiveH2hRecord(
      opponentAccountId: _asInt(json['opponent_account_id']),
      opponentDisplayName: json['opponent_display_name']?.toString() ?? 'Racer',
      myWins: _asInt(json['my_wins']),
      opponentWins: _asInt(json['opponent_wins']),
      ties: _asInt(json['ties']),
      totalRounds: _asInt(json['total_rounds']),
      lastWinnerAccountId: _asNullableInt(json['last_winner_account_id']),
      lastMatchAt: json['last_match_at']?.toString(),
    );
  }
}

class LiveLobbyRacer {
  const LiveLobbyRacer({
    required this.accountId,
    required this.displayName,
    required this.preferredMode,
    required this.status,
    required this.wins,
    required this.losses,
    required this.ties,
    required this.currentStreak,
    this.bestGreenMs,
    required this.h2hRecord,
  });

  final int accountId;
  final String displayName;
  final TreeMode preferredMode;
  final String status; // 'waiting' | 'challenged' | 'in_match'
  final int wins;
  final int losses;
  final int ties;
  final int currentStreak;
  final int? bestGreenMs;
  final LiveH2hRecord h2hRecord;

  bool get isWaiting => status == 'waiting';

  String get overallLabel =>
      ties > 0 ? '$wins-$losses-$ties' : '$wins-$losses';

  factory LiveLobbyRacer.fromJson(Map<String, dynamic> json) {
    final h2hRaw = json['h2h_record'];
    return LiveLobbyRacer(
      accountId: _asInt(json['account_id']),
      displayName: json['display_name']?.toString() ?? 'Racer',
      preferredMode: parseLiveTreeMode(json['preferred_mode']),
      status: json['status']?.toString() ?? 'waiting',
      wins: _asInt(json['wins']),
      losses: _asInt(json['losses']),
      ties: _asInt(json['ties']),
      currentStreak: _asInt(json['current_streak']),
      bestGreenMs: _asNullableInt(json['best_green_ms']),
      h2hRecord: h2hRaw is Map<String, dynamic>
          ? LiveH2hRecord.fromJson(h2hRaw)
          : LiveH2hRecord(
              opponentAccountId: _asInt(json['account_id']),
              opponentDisplayName: json['display_name']?.toString() ?? 'Racer',
            ),
    );
  }
}

class LiveChallengeSummary {
  const LiveChallengeSummary({
    required this.roomId,
    required this.treeMode,
    this.seriesBestOf = 1,
    required this.otherAccountId,
    required this.otherDisplayName,
    required this.secondsRemaining,
    required this.h2hRecord,
  });

  final int roomId;
  final TreeMode treeMode;
  final int seriesBestOf;
  final int otherAccountId;
  final String otherDisplayName;
  final int secondsRemaining;
  final LiveH2hRecord h2hRecord;

  String get seriesLabel => seriesBestOf > 1 ? 'Best of $seriesBestOf' : 'Single Pass';

  factory LiveChallengeSummary.fromJson(
    Map<String, dynamic> json, {
    required bool isIncoming,
  }) {
    final otherId = _asInt(
      isIncoming ? json['challenger_account_id'] : json['opponent_account_id'],
    );
    final otherName = (isIncoming
            ? json['challenger_display_name']
            : json['opponent_display_name'])
        ?.toString() ??
        'Racer';
    final h2hRaw = json['h2h_record'];
    return LiveChallengeSummary(
      roomId: _asInt(json['room_id']),
      treeMode: parseLiveTreeMode(json['tree_mode']),
      seriesBestOf: _asInt(json['series_best_of'], 1),
      otherAccountId: otherId,
      otherDisplayName: otherName,
      secondsRemaining: _asInt(json['seconds_remaining']),
      h2hRecord: h2hRaw is Map<String, dynamic>
          ? LiveH2hRecord.fromJson(h2hRaw)
          : LiveH2hRecord(
              opponentAccountId: otherId,
              opponentDisplayName: otherName,
            ),
    );
  }
}

class LiveLobbySnapshot {
  const LiveLobbySnapshot({
    required this.myAccountId,
    required this.myDisplayName,
    required this.myOverallStats,
    required this.waitingRacers,
    this.incomingChallenge,
    this.outgoingChallenge,
    this.activeRoomId,
  });

  final int myAccountId;
  final String myDisplayName;
  final LiveOverallStats myOverallStats;
  final List<LiveLobbyRacer> waitingRacers;
  final LiveChallengeSummary? incomingChallenge;
  final LiveChallengeSummary? outgoingChallenge;
  final int? activeRoomId;

  factory LiveLobbySnapshot.fromJson(Map<String, dynamic> json) {
    final me = json['me'] is Map<String, dynamic>
        ? json['me'] as Map<String, dynamic>
        : const <String, dynamic>{};
    final statsRaw = me['overall_stats'];
    final listRaw = json['waiting_racers'];
    final incRaw = json['incoming_challenge'];
    final outRaw = json['outgoing_challenge'];

    return LiveLobbySnapshot(
      myAccountId: _asInt(me['account_id']),
      myDisplayName: me['display_name']?.toString() ?? 'Racer',
      myOverallStats: statsRaw is Map<String, dynamic>
          ? LiveOverallStats.fromJson(statsRaw)
          : LiveOverallStats(
              accountId: _asInt(me['account_id']),
              treeMode: 'all',
              displayName: me['display_name']?.toString() ?? 'Racer',
            ),
      waitingRacers: listRaw is List
          ? listRaw
              .whereType<Map<String, dynamic>>()
              .map(LiveLobbyRacer.fromJson)
              .toList(growable: false)
          : const <LiveLobbyRacer>[],
      incomingChallenge: incRaw is Map<String, dynamic>
          ? LiveChallengeSummary.fromJson(incRaw, isIncoming: true)
          : null,
      outgoingChallenge: outRaw is Map<String, dynamic>
          ? LiveChallengeSummary.fromJson(outRaw, isIncoming: false)
          : null,
      activeRoomId: _asNullableInt(json['active_room_id']),
    );
  }
}

class LiveRoundSideResult {
  const LiveRoundSideResult({
    required this.rtMs,
    required this.rawRtMs,
    required this.dialInMs,
    required this.isRed,
    this.submittedAt,
  });

  final int rtMs;
  final int rawRtMs;
  final int dialInMs;
  final bool isRed;
  final String? submittedAt;

  String get formattedRt => PracticeRunResult.formatDragSeconds(rtMs);

  factory LiveRoundSideResult.fromJson(Map<String, dynamic> json) {
    return LiveRoundSideResult(
      rtMs: _asInt(json['rt_ms']),
      rawRtMs: _asInt(json['raw_rt_ms']),
      dialInMs: _asInt(json['dial_in_ms']),
      isRed: _asBool(json['is_red']),
      submittedAt: json['submitted_at']?.toString(),
    );
  }
}

class LiveRoundState {
  const LiveRoundState({
    required this.roundId,
    required this.roundNumber,
    required this.treeMode,
    required this.status,
    required this.myStaged,
    required this.opponentStaged,
    required this.firstStagedByMe,
    this.stageSecondsRemaining,
    this.stageShotClockSeconds = 15,
    this.dropDelayMs,
    this.treeActivatedAt,
    required this.mySubmitted,
    required this.opponentSubmitted,
    this.myResult,
    this.opponentResult,
    this.winnerAccountId,
    this.winReason,
    this.myOutcome,
    this.resolvedAt,
  });

  final int roundId;
  final int roundNumber;
  final TreeMode treeMode;
  final String status; // 'staging' | 'tree_active' | 'completed' | 'aborted'
  final bool myStaged;
  final bool opponentStaged;
  final bool firstStagedByMe;
  final int? stageSecondsRemaining;
  final int stageShotClockSeconds;
  final int? dropDelayMs;
  final String? treeActivatedAt;
  final bool mySubmitted;
  final bool opponentSubmitted;
  final LiveRoundSideResult? myResult;
  final LiveRoundSideResult? opponentResult;
  final int? winnerAccountId;
  final String? winReason;
  final String? myOutcome; // 'win' | 'loss' | 'tie' | 'no_contest'
  final String? resolvedAt;

  factory LiveRoundState.fromJson(Map<String, dynamic> json) {
    final myRes = json['my_result'];
    final oppRes = json['opponent_result'];
    return LiveRoundState(
      roundId: _asInt(json['round_id']),
      roundNumber: _asInt(json['round_number']),
      treeMode: parseLiveTreeMode(json['tree_mode']),
      status: json['status']?.toString() ?? 'staging',
      myStaged: _asBool(json['my_staged']),
      opponentStaged: _asBool(json['opponent_staged']),
      firstStagedByMe: _asBool(json['first_staged_by_me']),
      stageSecondsRemaining: _asNullableInt(json['stage_seconds_remaining']),
      stageShotClockSeconds: _asInt(json['stage_shot_clock_seconds'], 15),
      dropDelayMs: _asNullableInt(json['drop_delay_ms']),
      treeActivatedAt: json['tree_activated_at']?.toString(),
      mySubmitted: _asBool(json['my_submitted']),
      opponentSubmitted: _asBool(json['opponent_submitted']),
      myResult: myRes is Map<String, dynamic>
          ? LiveRoundSideResult.fromJson(myRes)
          : null,
      opponentResult: oppRes is Map<String, dynamic>
          ? LiveRoundSideResult.fromJson(oppRes)
          : null,
      winnerAccountId: _asNullableInt(json['winner_account_id']),
      winReason: json['win_reason']?.toString(),
      myOutcome: json['my_outcome']?.toString(),
      resolvedAt: json['resolved_at']?.toString(),
    );
  }
}

class LiveSessionScore {
  const LiveSessionScore({
    this.myWins = 0,
    this.opponentWins = 0,
    this.ties = 0,
  });

  final int myWins;
  final int opponentWins;
  final int ties;

  String get label =>
      ties > 0 ? '$myWins - $opponentWins ($ties T)' : '$myWins - $opponentWins';

  factory LiveSessionScore.fromJson(Map<String, dynamic> json) {
    return LiveSessionScore(
      myWins: _asInt(json['my_wins']),
      opponentWins: _asInt(json['opponent_wins']),
      ties: _asInt(json['ties']),
    );
  }
}

class LiveRoomSnapshot {
  const LiveRoomSnapshot({
    required this.roomId,
    required this.treeMode,
    this.seriesBestOf = 1,
    this.seriesWinsNeeded = 1,
    this.seriesMyWins = 0,
    this.seriesOpponentWins = 0,
    this.seriesWinnerAccountId,
    this.seriesComplete = false,
    this.maxDialInMs = PracticeTreeConfig.defaultMaxDialInMs,
    required this.status,
    this.closeReason,
    required this.closedByMe,
    required this.myAccountId,
    required this.myDisplayName,
    required this.opponentAccountId,
    required this.opponentDisplayName,
    required this.currentRoundNumber,
    required this.rematchState,
    this.round,
    required this.sessionScore,
    required this.h2hRecord,
    required this.myOverallStats,
    required this.opponentOverallStats,
  });

  final int roomId;
  final TreeMode treeMode;
  final int seriesBestOf;
  final int seriesWinsNeeded;
  final int seriesMyWins;
  final int seriesOpponentWins;
  final int? seriesWinnerAccountId;
  final bool seriesComplete;
  final int maxDialInMs;
  final String status; // 'pending_accept' | 'active' | 'declined' | 'closed'
  final String? closeReason;
  final bool closedByMe;
  final int myAccountId;
  final String myDisplayName;
  final int opponentAccountId;
  final String opponentDisplayName;
  final int currentRoundNumber;
  final String rematchState; // 'none' | 'requested_by_me' | 'requested_by_opponent'
  final LiveRoundState? round;
  final LiveSessionScore sessionScore;
  final LiveH2hRecord h2hRecord;
  final LiveOverallStats myOverallStats;
  final LiveOverallStats opponentOverallStats;

  bool get isClosed => status == 'closed' || status == 'declined';
  bool get isSeriesMode => seriesBestOf > 1;
  bool get iWonSeries =>
      seriesWinnerAccountId != null && seriesWinnerAccountId == myAccountId;
  String get seriesScoreLabel => '$seriesMyWins - $seriesOpponentWins';

  factory LiveRoomSnapshot.fromJson(Map<String, dynamic> json) {
    final rdRaw = json['round'];
    final scRaw = json['session_score'];
    final h2hRaw = json['h2h_record'];
    final myStatsRaw = json['my_overall_stats'];
    final oppStatsRaw = json['opponent_overall_stats'];

    return LiveRoomSnapshot(
      roomId: _asInt(json['room_id']),
      treeMode: parseLiveTreeMode(json['tree_mode']),
      seriesBestOf: _asInt(json['series_best_of'], 1),
      seriesWinsNeeded: _asInt(json['series_wins_needed'], 1),
      seriesMyWins: _asInt(json['series_my_wins']),
      seriesOpponentWins: _asInt(json['series_opponent_wins']),
      seriesWinnerAccountId: _asNullableInt(json['series_winner_account_id']),
      seriesComplete: _asBool(json['series_complete']),
      maxDialInMs: _asInt(
        json['max_dial_in_ms'],
        PracticeTreeConfig.defaultMaxDialInMs,
      ).clamp(0, 1000),
      status: json['status']?.toString() ?? 'active',
      closeReason: json['close_reason']?.toString(),
      closedByMe: _asBool(json['closed_by_me']),
      myAccountId: _asInt(json['my_account_id']),
      myDisplayName: json['my_display_name']?.toString() ?? 'You',
      opponentAccountId: _asInt(json['opponent_account_id']),
      opponentDisplayName: json['opponent_display_name']?.toString() ?? 'Opponent',
      currentRoundNumber: _asInt(json['current_round_number']),
      rematchState: json['rematch_state']?.toString() ?? 'none',
      round: rdRaw is Map<String, dynamic> ? LiveRoundState.fromJson(rdRaw) : null,
      sessionScore: scRaw is Map<String, dynamic>
          ? LiveSessionScore.fromJson(scRaw)
          : const LiveSessionScore(),
      h2hRecord: h2hRaw is Map<String, dynamic>
          ? LiveH2hRecord.fromJson(h2hRaw)
          : LiveH2hRecord(
              opponentAccountId: _asInt(json['opponent_account_id']),
              opponentDisplayName:
                  json['opponent_display_name']?.toString() ?? 'Opponent',
            ),
      myOverallStats: myStatsRaw is Map<String, dynamic>
          ? LiveOverallStats.fromJson(myStatsRaw)
          : LiveOverallStats(
              accountId: _asInt(json['my_account_id']),
              treeMode: 'all',
              displayName: json['my_display_name']?.toString() ?? 'You',
            ),
      opponentOverallStats: oppStatsRaw is Map<String, dynamic>
          ? LiveOverallStats.fromJson(oppStatsRaw)
          : LiveOverallStats(
              accountId: _asInt(json['opponent_account_id']),
              treeMode: 'all',
              displayName:
                  json['opponent_display_name']?.toString() ?? 'Opponent',
            ),
    );
  }
}

class LiveRecentRound {
  const LiveRecentRound({
    required this.roundId,
    required this.roomId,
    required this.roundNumber,
    required this.treeMode,
    required this.opponentAccountId,
    required this.opponentDisplayName,
    this.myRtMs,
    this.myIsRed,
    this.opponentRtMs,
    this.opponentIsRed,
    required this.outcome,
    required this.winReason,
    this.resolvedAt,
  });

  final int roundId;
  final int roomId;
  final int roundNumber;
  final TreeMode treeMode;
  final int opponentAccountId;
  final String opponentDisplayName;
  final int? myRtMs;
  final bool? myIsRed;
  final int? opponentRtMs;
  final bool? opponentIsRed;
  final String outcome; // 'win' | 'loss' | 'tie'
  final String winReason;
  final String? resolvedAt;

  factory LiveRecentRound.fromJson(Map<String, dynamic> json) {
    return LiveRecentRound(
      roundId: _asInt(json['round_id']),
      roomId: _asInt(json['room_id']),
      roundNumber: _asInt(json['round_number']),
      treeMode: parseLiveTreeMode(json['tree_mode']),
      opponentAccountId: _asInt(json['opponent_account_id']),
      opponentDisplayName:
          json['opponent_display_name']?.toString() ?? 'Opponent',
      myRtMs: _asNullableInt(json['my_rt_ms']),
      myIsRed: json['my_is_red'] == null ? null : _asBool(json['my_is_red']),
      opponentRtMs: _asNullableInt(json['opponent_rt_ms']),
      opponentIsRed: json['opponent_is_red'] == null
          ? null
          : _asBool(json['opponent_is_red']),
      outcome: json['outcome']?.toString() ?? 'tie',
      winReason: json['win_reason']?.toString() ?? '',
      resolvedAt: json['resolved_at']?.toString(),
    );
  }
}

class LiveMyRecordsSnapshot {
  const LiveMyRecordsSnapshot({
    required this.overallAll,
    required this.overallSportsman,
    required this.overallPro,
    required this.rivalries,
    required this.recentRounds,
    required this.rankingsMode,
    required this.rankings,
  });

  final LiveOverallStats overallAll;
  final LiveOverallStats overallSportsman;
  final LiveOverallStats overallPro;
  final List<LiveH2hRecord> rivalries;
  final List<LiveRecentRound> recentRounds;
  final String rankingsMode;
  final List<LiveOverallStats> rankings;

  factory LiveMyRecordsSnapshot.fromJson(Map<String, dynamic> json) {
    final overall = json['overall'] is Map<String, dynamic>
        ? json['overall'] as Map<String, dynamic>
        : const <String, dynamic>{};

    LiveOverallStats parseBucket(String key) {
      final raw = overall[key];
      if (raw is Map<String, dynamic>) {
        return LiveOverallStats.fromJson(raw);
      }
      return LiveOverallStats(accountId: 0, treeMode: key, displayName: '');
    }

    final rivRaw = json['rivalries'];
    final recRaw = json['recent_rounds'];
    final rnkRaw = json['rankings'];

    return LiveMyRecordsSnapshot(
      overallAll: parseBucket('all'),
      overallSportsman: parseBucket('sportsman'),
      overallPro: parseBucket('pro'),
      rivalries: rivRaw is List
          ? rivRaw
              .whereType<Map<String, dynamic>>()
              .map(LiveH2hRecord.fromJson)
              .toList(growable: false)
          : const <LiveH2hRecord>[],
      recentRounds: recRaw is List
          ? recRaw
              .whereType<Map<String, dynamic>>()
              .map(LiveRecentRound.fromJson)
              .toList(growable: false)
          : const <LiveRecentRound>[],
      rankingsMode: json['rankings_mode']?.toString() ?? 'all',
      rankings: rnkRaw is List
          ? rnkRaw
              .whereType<Map<String, dynamic>>()
              .map(LiveOverallStats.fromJson)
              .toList(growable: false)
          : const <LiveOverallStats>[],
    );
  }
}
