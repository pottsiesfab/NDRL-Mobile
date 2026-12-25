import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/app_config.dart';
import 'practice_tree_api_service.dart';
import 'tournament_models.dart';
import 'tree_engine.dart';
import 'tree_models.dart';

class PendingTournamentPass {
  const PendingTournamentPass({
    required this.sessionId,
    required this.passNumber,
    required this.clientPassUuid,
    required this.reactionTimeMs,
    required this.rawTriggerRtMs,
    required this.dialInMs,
  });

  final int sessionId;
  final int passNumber;
  final String clientPassUuid;
  final int reactionTimeMs;
  final int rawTriggerRtMs;
  final int dialInMs;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'session_id': sessionId,
        'pass_number': passNumber,
        'client_pass_uuid': clientPassUuid,
        'reaction_time_ms': reactionTimeMs,
        'raw_trigger_rt_ms': rawTriggerRtMs,
        'dial_in_ms': dialInMs,
      };

  factory PendingTournamentPass.fromJson(Map<String, dynamic> json) {
    return PendingTournamentPass(
      sessionId: (json['session_id'] as num?)?.toInt() ?? 0,
      passNumber: (json['pass_number'] as num?)?.toInt() ?? 1,
      clientPassUuid: json['client_pass_uuid']?.toString() ?? '',
      reactionTimeMs: (json['reaction_time_ms'] as num?)?.toInt() ?? 0,
      rawTriggerRtMs: (json['raw_trigger_rt_ms'] as num?)?.toInt() ?? 0,
      dialInMs: (json['dial_in_ms'] as num?)?.toInt() ?? 0,
    );
  }
}

class TournamentSessionController extends ChangeNotifier {
  TournamentSessionController({
    required this._api,
    required this._tournament,
    required this.contextType,
    this.matchId,
    TournamentMatch? initialMatch,
    Random? random,
  })  : _match = initialMatch,
        _random = random ?? Random.secure();

  final PracticeTreeApiService _api;
  final String contextType; // 'qualifying' | 'match'
  final int? matchId;
  final Random _random;

  PracticeTreeTournament _tournament;
  TournamentSession? _session;
  TournamentMatch? _match;
  PendingTournamentPass? _pendingPass;

  bool _isInitializing = false;
  bool _isSyncingPass = false;
  bool _wasResumed = false;
  bool _triggeredForfeit = false;
  String? _roundName;
  DateTime? _deadlineUtc;
  String? _error;
  bool _disposed = false;

  static String _pendingCacheKey(int sessionId) =>
      'ndrl_${AppConfig.environment}_pt_pending_pass_$sessionId';

  // --- Public Getters ---

  PracticeTreeTournament get tournament => _tournament;
  TournamentSession? get session => _session;
  TournamentMatch? get match => _match;
  PendingTournamentPass? get pendingPass => _pendingPass;

  bool get isInitializing => _isInitializing;
  bool get isSyncingPass => _isSyncingPass;
  bool get wasResumed => _wasResumed;
  bool get triggeredForfeit => _triggeredForfeit;
  bool get hasPendingPass => _pendingPass != null;
  String? get roundName => _roundName;
  DateTime? get deadlineUtc => _deadlineUtc;
  String? get error => _error;

  bool get isReady => _session != null && !_isInitializing;
  bool get isFinished => _session?.isFinished ?? false;
  bool get isForfeited => _session?.isForfeitedStatus ?? false;

  int get passCount => _tournament.passCount;
  int get maxRedLights => _tournament.maxRedLights;
  int get passesCompleted => _session?.passesCompleted ?? 0;
  int get nextPassNumber => passesCompleted + 1;
  int get redLightCount => _session?.redLightCount ?? 0;
  int get greenCount => _session?.greenCount ?? 0;

  /// True when one more red light will immediately auto-forfeit the session.
  bool get isOnFinalRedLightWarning =>
      !isFinished && redLightCount >= maxRedLights;

  bool get canLaunchNextPass =>
      isReady && !isFinished && !_isSyncingPass && _pendingPass == null;

  List<TournamentPassRecord> get passes =>
      _session?.passes ?? const <TournamentPassRecord>[];

  /// Starts or resumes the official session on the server, automatically
  /// carrying over the user's saved Practice Tree dial-in for [tournament.mode].
  Future<int?> initialize({int? initialDialInMs}) async {
    _isInitializing = true;
    _error = null;
    _safeNotify();

    try {
      final startingDial = (initialDialInMs ??
              await PracticeTreeEngine.loadSavedDialInMs(
                _tournament.mode,
                maxDialInMs: _tournament.maxDialInMs,
              ))
          .clamp(-_tournament.maxDialInMs, _tournament.maxDialInMs);

      final response = await _api.startTournamentSession(
        tournamentId: _tournament.tournamentId,
        contextType: contextType,
        matchId: matchId,
        dialInMs: startingDial,
      );

      _tournament = response.tournament;
      _session = response.session;
      _wasResumed = response.resumed;
      _roundName = response.roundName;
      _deadlineUtc = parseTournamentUtc(response.deadlineAt) ??
          _tournament.currentDeadlineUtc;

      // Restore any unsent pass from an interrupted previous network call.
      await _restoreAndRetryPendingPass();

      final effectiveDial =
          (response.resumed ? response.session.lastDialInMs : startingDial)
              .clamp(-_tournament.maxDialInMs, _tournament.maxDialInMs);
      return effectiveDial;
    } on PracticeTreeApiException catch (e) {
      _error = e.message;
      return null;
    } finally {
      _isInitializing = false;
      _safeNotify();
    }
  }

  /// Called immediately when the racer releases the transbrake in competition mode.
  Future<bool> recordRun(PracticeRunResult run) async {
    final currentSession = _session;
    if (currentSession == null || currentSession.isFinished) {
      return false;
    }
    if (_isSyncingPass || _pendingPass != null) {
      return false;
    }

    final pending = PendingTournamentPass(
      sessionId: currentSession.sessionId,
      passNumber: currentSession.passesCompleted + 1,
      clientPassUuid: generateUuidV4(),
      reactionTimeMs: run.reactionTimeMs,
      rawTriggerRtMs: run.rawTriggerRtMs,
      dialInMs: run.dialInMs,
    );

    _pendingPass = pending;
    _error = null;
    await _savePendingPass(pending);
    _safeNotify();

    return _flushPendingPass();
  }

  /// Retries sending the locally cached pass with the exact same UUID so
  /// network drops never lose a pass or allow re-throwing it.
  Future<bool> retryPendingPass() async {
    if (_pendingPass == null || _isSyncingPass) return false;
    return _flushPendingPass();
  }

  Future<bool> _flushPendingPass() async {
    final pending = _pendingPass;
    if (pending == null) return true;

    _isSyncingPass = true;
    _error = null;
    _safeNotify();

    try {
      final res = await _api.recordTournamentPass(
        sessionId: pending.sessionId,
        passNumber: pending.passNumber,
        clientPassUuid: pending.clientPassUuid,
        reactionTimeMs: pending.reactionTimeMs,
        rawTriggerRtMs: pending.rawTriggerRtMs,
        dialInMs: pending.dialInMs,
        penaltyBaseMs: _tournament.penaltyBaseMs,
      );

      _session = res.session;
      if (res.match != null) {
        _match = res.match;
      }
      if (res.triggeredForfeit) {
        _triggeredForfeit = true;
      }
      _pendingPass = null;
      await _clearPendingPass(pending.sessionId);
      return true;
    } on PracticeTreeApiException catch (e) {
      _error = e.message;
      // If server reports session already finished or sequence mismatch,
      // keep pending pass only for transient errors; for 409 conflict, clear
      // if statusCode == 409 so user isn't permanently stuck.
      if (e.statusCode == 409) {
        _pendingPass = null;
        await _clearPendingPass(pending.sessionId);
      }
      return false;
    } finally {
      _isSyncingPass = false;
      _safeNotify();
    }
  }

  Future<void> _restoreAndRetryPendingPass() async {
    final currentSession = _session;
    if (currentSession == null || currentSession.isFinished) return;

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_pendingCacheKey(currentSession.sessionId));
      if (raw == null || raw.isEmpty) return;

      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;

      final cached = PendingTournamentPass.fromJson(decoded);
      if (cached.sessionId != currentSession.sessionId ||
          cached.clientPassUuid.isEmpty) {
        await _clearPendingPass(currentSession.sessionId);
        return;
      }

      // Check if this UUID was already persisted on the server.
      final alreadyRecorded = currentSession.passes.any(
        (p) => p.clientPassUuid == cached.clientPassUuid,
      );
      if (alreadyRecorded ||
          cached.passNumber <= currentSession.passesCompleted) {
        await _clearPendingPass(currentSession.sessionId);
        return;
      }

      _pendingPass = cached;
      await _flushPendingPass();
    } on Exception {
      // Ignore storage read failures.
    }
  }

  Future<void> _savePendingPass(PendingTournamentPass pass) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _pendingCacheKey(pass.sessionId),
        jsonEncode(pass.toJson()),
      );
    } on Exception {
      // Ignore storage write failures.
    }
  }

  Future<void> _clearPendingPass(int sessionId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingCacheKey(sessionId));
    } on Exception {
      // Ignore storage delete failures.
    }
  }

  String generateUuidV4() {
    final bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    String hex(int b) => b.toRadixString(16).padLeft(2, '0');
    return '${hex(bytes[0])}${hex(bytes[1])}${hex(bytes[2])}${hex(bytes[3])}-'
        '${hex(bytes[4])}${hex(bytes[5])}-'
        '${hex(bytes[6])}${hex(bytes[7])}-'
        '${hex(bytes[8])}${hex(bytes[9])}-'
        '${hex(bytes[10])}${hex(bytes[11])}${hex(bytes[12])}${hex(bytes[13])}${hex(bytes[14])}${hex(bytes[15])}';
  }

  void _safeNotify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
