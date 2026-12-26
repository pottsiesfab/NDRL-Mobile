import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../services/auth_service.dart';
import 'tournament_models.dart';
import 'tree_models.dart';

class PracticeTreeApiException implements Exception {
  const PracticeTreeApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class PracticeTreeApiService {
  PracticeTreeApiService({
    this.authService,
    http.Client? httpClient,
  })  : _http = httpClient ?? http.Client(),
        _ownsClient = httpClient == null;

  final AuthService? authService;
  final http.Client _http;
  final bool _ownsClient;

  static const String _endpointPath = '/mobile/api/practice_tree_api.php';

  Uri _uri(String action, [Map<String, String>? extraParams]) {
    return AppConfig.apiUri(
      _endpointPath,
      queryParameters: <String, String>{
        'action': action,
        ...?extraParams,
      },
    );
  }

  static String _modeParam(TreeMode mode) =>
      mode == TreeMode.pro ? 'pro' : 'sportsman';

  Future<Map<String, dynamic>> _publicGet(
    String action, {
    Map<String, String>? queryParameters,
  }) async {
    try {
      final response = await _http
          .get(
            _uri(action, queryParameters),
            headers: const <String, String>{'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 20));

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw PracticeTreeApiException(
          'Unexpected server response',
          statusCode: response.statusCode,
        );
      }
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded['success'] != true) {
        throw PracticeTreeApiException(
          decoded['error']?.toString() ??
              'Request failed (HTTP ${response.statusCode})',
          statusCode: response.statusCode,
        );
      }
      return decoded;
    } on PracticeTreeApiException {
      rethrow;
    } on TimeoutException {
      throw const PracticeTreeApiException('Connection timed out');
    } on FormatException {
      throw const PracticeTreeApiException('Invalid server response');
    } catch (_) {
      throw PracticeTreeApiException(
        'Unable to reach NDRL ${AppConfig.environment.toUpperCase()} server',
      );
    }
  }

  /// Sends Bearer token if the member is signed in (for personalized status &
  /// blind-matchup unmasking), gracefully falling back to public GET for guests.
  Future<Map<String, dynamic>> _optionalAuthGet(
    String action, {
    Map<String, String>? queryParameters,
  }) async {
    final auth = authService;
    if (auth != null && auth.signedIn) {
      try {
        return await auth.authorizedGet(_uri(action, queryParameters));
      } on AuthException {
        // Fallback to public GET if session token is temporarily unavailable.
      }
    }
    return _publicGet(action, queryParameters: queryParameters);
  }

  Future<AuthService> _requireAuth() async {
    final auth = authService;
    if (auth == null || !auth.signedIn) {
      throw const PracticeTreeApiException(
        'Sign in with your NDRL member account to continue.',
      );
    }
    return auth;
  }

  /// Fetches active Practice Tree & Tournament settings from ndrl_fantasy.
  Future<PracticeTreeConfig> fetchConfig() async {
    final json = await _publicGet('config');
    return PracticeTreeConfig.fromJson(json);
  }

  /// Fetches ranked rolling 10-pass leaderboard entries for Sportsman or Pro.
  Future<List<LeaderboardEntry>> fetchLeaderboard({
    required TreeMode mode,
    int limit = 50,
  }) async {
    final safeLimit = limit.clamp(1, 100);
    final json = await _publicGet(
      'leaderboard',
      queryParameters: <String, String>{
        'mode': _modeParam(mode),
        'limit': '$safeLimit',
      },
    );
    final rawEntries = json['entries'];
    if (rawEntries is! List) {
      throw const PracticeTreeApiException('Invalid leaderboard response');
    }
    return rawEntries
        .whereType<Map>()
        .map((row) => LeaderboardEntry.fromJson(Map<String, dynamic>.from(row)))
        .toList(growable: false);
  }

  /// Submits the authenticated member's rolling passes to compute/store
  /// their 10-pass leaderboard average (with red light penalties) in ndrl_fantasy.
  Future<LeaderboardEntry> submitLeaderboardAverage({
    required TreeMode mode,
    required List<PracticeRunResult> runs,
    required int dialInMs,
  }) async {
    final auth = await _requireAuth();
    if (runs.isEmpty) {
      throw const PracticeTreeApiException(
        'Complete all 10 passes before submitting to the leaderboard',
      );
    }

    final passPayloads = <Map<String, dynamic>>[];
    for (var i = 0; i < runs.length; i++) {
      final r = runs[i];
      passPayloads.add(<String, dynamic>{
        'pass_number': i + 1,
        'reaction_time_ms': r.reactionTimeMs,
        'raw_trigger_rt_ms': r.rawTriggerRtMs,
        'dial_in_ms': r.dialInMs,
      });
    }

    try {
      final response = await auth.authorizedPost(
        _uri('submit_leaderboard'),
        <String, dynamic>{
          'mode': _modeParam(mode),
          'dial_in_ms': dialInMs,
          'passes': passPayloads,
        },
      );
      final rawEntry = response['entry'];
      if (rawEntry is! Map) {
        throw const PracticeTreeApiException(
          'Server did not return updated leaderboard entry',
        );
      }
      return LeaderboardEntry.fromJson(Map<String, dynamic>.from(rawEntry));
    } on AuthException catch (e) {
      throw PracticeTreeApiException(e.message);
    }
  }

  /// Lists available/active/completed Practice Tree tournaments.
  Future<List<PracticeTreeTournament>> fetchTournaments({
    TreeMode? mode,
  }) async {
    final params = <String, String>{};
    if (mode != null) {
      params['mode'] = _modeParam(mode);
    }
    final json = await _optionalAuthGet(
      'tournaments',
      queryParameters: params.isEmpty ? null : params,
    );
    final rawList = json['tournaments'];
    if (rawList is! List) {
      throw const PracticeTreeApiException('Invalid tournaments response');
    }
    return rawList
        .whereType<Map>()
        .map(
          (row) =>
              PracticeTreeTournament.fromJson(Map<String, dynamic>.from(row)),
        )
        .toList(growable: false);
  }

  /// Fetches tournament details, qualifying standings (with passes),
  /// elimination rounds/ladder (with blind-matchup masking), and personal state.
  Future<TournamentDetailData> fetchTournamentDetail({
    required int tournamentId,
  }) async {
    final json = await _optionalAuthGet(
      'tournament_detail',
      queryParameters: <String, String>{'tournament_id': '$tournamentId'},
    );
    final rawTournament = json['tournament'];
    if (rawTournament is! Map) {
      throw const PracticeTreeApiException('Missing tournament details');
    }
    final tournament = PracticeTreeTournament.fromJson(
      Map<String, dynamic>.from(rawTournament),
    );
    final penalty = tournament.penaltyBaseMs;

    final standings = <TournamentEntry>[];
    final rawStandings = json['qualifying_standings'] ?? json['standings'];
    if (rawStandings is List) {
      for (final item in rawStandings) {
        if (item is Map) {
          standings.add(
            TournamentEntry.fromJson(
              Map<String, dynamic>.from(item),
              penaltyBaseMs: penalty,
            ),
          );
        }
      }
    }
    standings.sort(TournamentEntry.compareStandings);

    final rounds = <TournamentRound>[];
    final rawRounds = json['rounds'];
    if (rawRounds is List) {
      for (final item in rawRounds) {
        if (item is Map) {
          rounds.add(
            TournamentRound.fromJson(
              Map<String, dynamic>.from(item),
              penaltyBaseMs: penalty,
            ),
          );
        }
      }
    }

    final rawMyEntry = json['my_entry'];
    final myEntry = rawMyEntry is Map
        ? TournamentEntry.fromJson(
            Map<String, dynamic>.from(rawMyEntry),
            penaltyBaseMs: penalty,
          )
        : null;

    final rawMyMatch = json['my_active_match'];
    final myActiveMatch = rawMyMatch is Map
        ? TournamentMatch.fromJson(
            Map<String, dynamic>.from(rawMyMatch),
            penaltyBaseMs: penalty,
          )
        : null;

    final rawMySession = json['my_active_session'];
    final myActiveSession = rawMySession is Map
        ? TournamentSession.fromJson(
            Map<String, dynamic>.from(rawMySession),
            penaltyBaseMs: penalty,
          )
        : null;

    final myQualifyingSessions = <TournamentSession>[];
    final rawQualSessions = json['my_qualifying_sessions'];
    if (rawQualSessions is List) {
      for (final item in rawQualSessions) {
        if (item is Map) {
          myQualifyingSessions.add(
            TournamentSession.fromJson(
              Map<String, dynamic>.from(item),
              penaltyBaseMs: penalty,
            ),
          );
        }
      }
    }

    return TournamentDetailData(
      tournament: tournament,
      standings: List.unmodifiable(standings),
      rounds: List.unmodifiable(rounds),
      myEntry: myEntry,
      myActiveMatch: myActiveMatch,
      myActiveSession: myActiveSession,
      myQualifyingSessions: List.unmodifiable(myQualifyingSessions),
      serverUtc: parseTournamentUtc(json['server_utc']?.toString()),
    );
  }

  /// Registers or updates dial-in for the authenticated member before qualifying starts.
  Future<int> registerForTournament({
    required int tournamentId,
    required int dialInMs,
  }) async {
    final auth = await _requireAuth();
    try {
      final response = await auth.authorizedPost(
        _uri('register_tournament'),
        <String, dynamic>{
          'tournament_id': tournamentId,
          'dial_in_ms': dialInMs,
        },
      );
      final rawId = response['entry_id'];
      if (rawId is num && rawId.toInt() > 0) {
        return rawId.toInt();
      }
      final parsed = int.tryParse(rawId?.toString() ?? '') ?? 0;
      if (parsed <= 0) {
        throw const PracticeTreeApiException(
          'Server did not return a tournament entry ID',
        );
      }
      return parsed;
    } on AuthException catch (e) {
      throw PracticeTreeApiException(e.message);
    }
  }

  /// Starts or resumes a server-tracked qualifying or elimination match session.
  Future<TournamentSessionStartResponse> startTournamentSession({
    required int tournamentId,
    required String contextType, // 'qualifying' | 'match'
    int? matchId,
    required int dialInMs,
  }) async {
    final auth = await _requireAuth();
    try {
      final response = await auth.authorizedPost(
        _uri('start_tournament_session'),
        <String, dynamic>{
          'tournament_id': tournamentId,
          'context_type': contextType,
          'match_id': ?matchId,
          'dial_in_ms': dialInMs,
        },
      );
      final rawTournament = response['tournament'];
      final rawSession = response['session'];
      if (rawTournament is! Map || rawSession is! Map) {
        throw const PracticeTreeApiException(
          'Server did not return tournament session details',
        );
      }
      final tournament = PracticeTreeTournament.fromJson(
        Map<String, dynamic>.from(rawTournament),
      );
      final session = TournamentSession.fromJson(
        Map<String, dynamic>.from(rawSession),
        penaltyBaseMs: tournament.penaltyBaseMs,
      );
      return TournamentSessionStartResponse(
        resumed: response['resumed'] == true,
        tournament: tournament,
        session: session,
        deadlineAt: response['deadline_at']?.toString(),
        roundName: response['round_name']?.toString(),
        serverUtc: parseTournamentUtc(response['server_utc']?.toString()),
      );
    } on AuthException catch (e) {
      throw PracticeTreeApiException(e.message);
    }
  }

  /// Persists a single tournament pass immediately on the server with UUID idempotency.
  Future<TournamentPassSubmitResponse> recordTournamentPass({
    required int sessionId,
    required int passNumber,
    required String clientPassUuid,
    required int reactionTimeMs,
    required int rawTriggerRtMs,
    required int dialInMs,
    int penaltyBaseMs = 50,
  }) async {
    final auth = await _requireAuth();
    try {
      final response = await auth.authorizedPost(
        _uri('record_tournament_pass'),
        <String, dynamic>{
          'session_id': sessionId,
          'pass_number': passNumber,
          'client_pass_uuid': clientPassUuid,
          'reaction_time_ms': reactionTimeMs,
          'raw_trigger_rt_ms': rawTriggerRtMs,
          'dial_in_ms': dialInMs,
        },
      );
      final rawSession = response['session'];
      if (rawSession is! Map) {
        throw const PracticeTreeApiException(
          'Server did not return updated session state',
        );
      }
      final session = TournamentSession.fromJson(
        Map<String, dynamic>.from(rawSession),
        penaltyBaseMs: penaltyBaseMs,
      );
      final rawMatch = response['match'];
      final match = rawMatch is Map
          ? TournamentMatch.fromJson(
              Map<String, dynamic>.from(rawMatch),
              penaltyBaseMs: penaltyBaseMs,
            )
          : null;

      return TournamentPassSubmitResponse(
        idempotentReplay: response['idempotent_replay'] == true,
        sessionFinished: response['session_finished'] == true || session.isFinished,
        triggeredForfeit: response['triggered_forfeit'] == true,
        session: session,
        match: match,
      );
    } on AuthException catch (e) {
      throw PracticeTreeApiException(e.message);
    }
  }

  /// Legacy batch submission endpoint (kept for backwards compatibility).
  Future<TournamentEntry> submitTournamentRound({
    required int tournamentId,
    required List<TournamentPassRecord> passes,
    required int dialInMs,
  }) async {
    final auth = await _requireAuth();
    if (passes.isEmpty) {
      throw const PracticeTreeApiException(
        'No tournament passes recorded to submit',
      );
    }

    try {
      final response = await auth.authorizedPost(
        _uri('submit_tournament_round'),
        <String, dynamic>{
          'tournament_id': tournamentId,
          'dial_in_ms': dialInMs,
          'passes': passes.map((p) => p.toSubmissionJson()).toList(),
        },
      );
      final rawEntry = response['entry'];
      if (rawEntry is! Map) {
        throw const PracticeTreeApiException(
          'Server did not return updated tournament entry',
        );
      }
      return TournamentEntry.fromJson(Map<String, dynamic>.from(rawEntry));
    } on AuthException catch (e) {
      throw PracticeTreeApiException(e.message);
    }
  }

  void dispose() {
    if (_ownsClient) {
      _http.close();
    }
  }
}
