import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config/app_config.dart';
import '../models/champion_picks_models.dart';
import 'auth_service.dart';

class NdrlChampionPicksService {
  NdrlChampionPicksService({http.Client? client})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  static const String endpoint =
      '${AppConfig.baseUrl}/fantasy/api/mobile_champion_picks_api.php';

  final http.Client _client;
  final bool _ownsClient;

  void dispose() {
    if (_ownsClient) {
      _client.close();
    }
  }

  Uri _uri(Map<String, String> params) =>
      Uri.parse(endpoint).replace(queryParameters: params);

  Future<Map<String, dynamic>> _publicGet(Uri uri) async {
    final response = await _client
        .get(uri, headers: const {'Accept': 'application/json'})
        .timeout(const Duration(seconds: 25));
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const AuthException('Unexpected response from Champion Picks API.');
    }
    if (response.statusCode < 200 ||
        response.statusCode >= 300 ||
        decoded['success'] != true) {
      throw AuthException(
        '${decoded['error'] ?? 'Request failed (${response.statusCode})'}',
      );
    }
    return decoded;
  }

  Future<Map<String, dynamic>> _get(
    Map<String, String> params, {
    AuthService? authService,
  }) {
    final uri = _uri(params);
    if (authService != null && authService.signedIn) {
      return authService.authorizedGet(uri);
    }
    return _publicGet(uri);
  }

  Future<List<ChampionContest>> contests({AuthService? authService}) async {
    final data = await _get({'action': 'contests.list'}, authService: authService);
    final raw = data['contests'];
    if (raw is! List) return const <ChampionContest>[];
    return raw
        .whereType<Map>()
        .map((c) => ChampionContest.fromJson(Map<String, dynamic>.from(c)))
        .toList();
  }

  Future<ChampionContestOptions> contestOptions({
    required int contestId,
    AuthService? authService,
  }) async {
    final data = await _get(
      {'action': 'contest.options', 'contest_id': '$contestId'},
      authService: authService,
    );
    return ChampionContestOptions.fromJson(data);
  }

  Future<ChampionEntry> saveEntry({
    required AuthService authService,
    required int contestId,
    required List<ChampionPickDraft> picks,
  }) async {
    final data = await authService.authorizedPost(
      _uri({'action': 'entry.save'}),
      {
        'contest_id': contestId,
        'picks': picks.map((p) => p.toJson()).toList(),
      },
    );
    final rawEntry = data['entry'];
    if (rawEntry is! Map) {
      throw const AuthException('Saved entry missing from server response.');
    }
    return ChampionEntry.fromJson(Map<String, dynamic>.from(rawEntry));
  }

  Future<ChampionLeaderboardData> leaderboard({
    required int contestId,
    AuthService? authService,
    String query = '',
    int limit = 100,
    int offset = 0,
  }) async {
    final data = await _get(
      {
        'action': 'leaderboard',
        'contest_id': '$contestId',
        'q': query,
        'limit': '$limit',
        'offset': '$offset',
      },
      authService: authService,
    );
    return ChampionLeaderboardData.fromJson(data);
  }

  Future<ChampionEntry> entryView({
    required int contestId,
    required int entryId,
    AuthService? authService,
  }) async {
    final data = await _get(
      {
        'action': 'entry.view',
        'contest_id': '$contestId',
        'entry_id': '$entryId',
      },
      authService: authService,
    );
    final rawEntry = data['entry'];
    if (rawEntry is! Map) {
      throw const AuthException('Entry details unavailable.');
    }
    return ChampionEntry.fromJson(Map<String, dynamic>.from(rawEntry));
  }
}
