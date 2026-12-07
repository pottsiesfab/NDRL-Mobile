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

  Future<AuthService> _requireAuth() async {
    final auth = authService;
    if (auth == null) {
      throw const PracticeTreeApiException(
        'Sign in with your NDRL member account to submit to the leaderboard.',
      );
    }
    return auth;
  }

  /// Fetches active Practice Tree & Tournament settings from ndrl_fantasy.
  Future<PracticeTreeConfig> fetchConfig() async {
    final json = await _publicGet('config');
    return PracticeTreeConfig.fromJson(json);
  }

  /// Fetches ranked rolling worst-ball leaderboard entries for Sportsman or Pro.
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
  /// worst-ball leaderboard average in ndrl_fantasy.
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

  /// Lists available/active/completed 10-pass Practice Tree tournaments.
  Future<List<PracticeTreeTournament>> fetchTournaments({
    TreeMode? mode,
  }) async {
    final params = <String, String>{};
    if (mode != null) {
      params['mode'] = _modeParam(mode);
    }
    final json = await _publicGet(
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

  /// Fetches tournament details and ranked standings (including forfeit tie-breakers).
  Future<TournamentDetailData> fetchTournamentDetail({
    required int tournamentId,
  }) async {
    final json = await _publicGet(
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

    final standings = <TournamentEntry>[];
    final rawStandings = json['standings'];
    if (rawStandings is List) {
      for (final item in rawStandings) {
        if (item is Map) {
          standings.add(
            TournamentEntry.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    standings.sort(TournamentEntry.compareStandings);

    return TournamentDetailData(
      tournament: tournament,
      standings: standings,
    );
  }

  /// Registers or updates dial-in for the authenticated member in a tournament.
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

  /// Submits a tournament round (up to 10 passes or early auto-forfeit after
  /// exceeding max red lights) to ndrl_fantasy.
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
