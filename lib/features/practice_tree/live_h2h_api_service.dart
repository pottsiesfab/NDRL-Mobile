import '../../config/app_config.dart';
import '../../services/auth_service.dart';
import 'live_h2h_models.dart';
import 'tree_models.dart';

class LiveH2hApiException implements Exception {
  const LiveH2hApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

class LiveH2hApiService {
  LiveH2hApiService({required this.authService});

  final AuthService authService;

  static const String _endpointPath = '/mobile/api/practice_tree_live_api.php';

  Uri _uri(String action, [Map<String, String>? extra]) {
    return AppConfig.apiUri(
      _endpointPath,
      queryParameters: <String, String>{'action': action, ...?extra},
    );
  }

  static String _modeParam(TreeMode mode) =>
      mode == TreeMode.pro ? 'pro' : 'sportsman';

  Future<Map<String, dynamic>> _authGet(
    String action, [
    Map<String, String>? extra,
  ]) async {
    try {
      final decoded = await authService.authorizedGet(_uri(action, extra));
      if (decoded['success'] != true) {
        throw LiveH2hApiException(
          decoded['error']?.toString() ?? 'Request failed',
        );
      }
      return decoded;
    } on AuthException catch (e) {
      throw LiveH2hApiException(e.message);
    } on LiveH2hApiException {
      rethrow;
    } catch (_) {
      throw LiveH2hApiException(
        'Unable to reach NDRL ${AppConfig.environment.toUpperCase()} server',
      );
    }
  }

  Future<Map<String, dynamic>> _authPost(
    String action,
    Map<String, dynamic> body,
  ) async {
    try {
      final decoded = await authService.authorizedPost(_uri(action), body);
      if (decoded['success'] != true) {
        throw LiveH2hApiException(
          decoded['error']?.toString() ?? 'Request failed',
        );
      }
      return decoded;
    } on AuthException catch (e) {
      throw LiveH2hApiException(e.message);
    } on LiveH2hApiException {
      rethrow;
    } catch (_) {
      throw LiveH2hApiException(
        'Unable to reach NDRL ${AppConfig.environment.toUpperCase()} server',
      );
    }
  }

  Future<LiveLobbySnapshot> lobbyHeartbeat({
    required TreeMode preferredMode,
  }) async {
    final res = await _authPost('lobby_heartbeat', <String, dynamic>{
      'preferred_mode': _modeParam(preferredMode),
    });
    return LiveLobbySnapshot.fromJson(res);
  }

  Future<void> lobbyLeave() async {
    await _authPost('lobby_leave', const <String, dynamic>{});
  }

  Future<LiveChallengeSummary> challengeSend({
    required int targetAccountId,
    required TreeMode treeMode,
    int seriesBestOf = 1,
  }) async {
    final res = await _authPost('challenge_send', <String, dynamic>{
      'target_account_id': targetAccountId,
      'tree_mode': _modeParam(treeMode),
      'series_best_of': seriesBestOf,
    });
    final raw = res['challenge'];
    if (raw is! Map<String, dynamic>) {
      throw const LiveH2hApiException('Invalid challenge response');
    }
    return LiveChallengeSummary.fromJson(raw, isIncoming: false);
  }

  Future<LiveRoomSnapshot?> challengeRespond({
    required int roomId,
    required bool accept,
  }) async {
    final res = await _authPost('challenge_respond', <String, dynamic>{
      'room_id': roomId,
      'accept': accept,
    });
    if (!accept) return null;
    final raw = res['room'];
    if (raw is! Map<String, dynamic>) {
      throw const LiveH2hApiException('Invalid room response');
    }
    return LiveRoomSnapshot.fromJson(raw);
  }

  Future<void> challengeCancel({required int roomId}) async {
    await _authPost('challenge_cancel', <String, dynamic>{'room_id': roomId});
  }

  Future<LiveRoomSnapshot> fetchRoomState({required int roomId}) async {
    final res = await _authGet('room_state', <String, String>{
      'room_id': '$roomId',
    });
    final raw = res['room'];
    if (raw is! Map<String, dynamic>) {
      throw const LiveH2hApiException('Invalid room state response');
    }
    return LiveRoomSnapshot.fromJson(raw);
  }

  Future<LiveRoomSnapshot> setStaged({
    required int roomId,
    required int roundId,
    required bool staged,
  }) async {
    final res = await _authPost('stage_set', <String, dynamic>{
      'room_id': roomId,
      'round_id': roundId,
      'staged': staged,
    });
    final raw = res['room'];
    if (raw is! Map<String, dynamic>) {
      throw const LiveH2hApiException('Invalid stage response');
    }
    return LiveRoomSnapshot.fromJson(raw);
  }

  Future<LiveRoomSnapshot> submitRoundResult({
    required int roomId,
    required int roundId,
    required int reactionTimeMs,
    required int rawTriggerRtMs,
    required int dialInMs,
    required bool isRedLight,
  }) async {
    final res = await _authPost('submit_round_result', <String, dynamic>{
      'room_id': roomId,
      'round_id': roundId,
      'reaction_time_ms': reactionTimeMs,
      'raw_trigger_rt_ms': rawTriggerRtMs,
      'dial_in_ms': dialInMs,
      'is_red_light': isRedLight,
    });
    final raw = res['room'];
    if (raw is! Map<String, dynamic>) {
      throw const LiveH2hApiException('Invalid result response');
    }
    return LiveRoomSnapshot.fromJson(raw);
  }

  Future<LiveRoomSnapshot> rematchRequest({required int roomId}) async {
    final res = await _authPost('rematch_request', <String, dynamic>{
      'room_id': roomId,
    });
    final raw = res['room'];
    if (raw is! Map<String, dynamic>) {
      throw const LiveH2hApiException('Invalid rematch response');
    }
    return LiveRoomSnapshot.fromJson(raw);
  }

  Future<LiveRoomSnapshot> rematchRespond({
    required int roomId,
    required bool accept,
  }) async {
    final res = await _authPost('rematch_respond', <String, dynamic>{
      'room_id': roomId,
      'accept': accept,
    });
    final raw = res['room'];
    if (raw is! Map<String, dynamic>) {
      throw const LiveH2hApiException('Invalid rematch response');
    }
    return LiveRoomSnapshot.fromJson(raw);
  }

  Future<void> roomLeave({required int roomId}) async {
    await _authPost('room_leave', <String, dynamic>{'room_id': roomId});
  }

  Future<LiveMyRecordsSnapshot> fetchMyRecords({String mode = 'all'}) async {
    final res = await _authGet('my_records', <String, String>{'mode': mode});
    return LiveMyRecordsSnapshot.fromJson(res);
  }
}
