import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../config/app_config.dart';
import '../../services/auth_service.dart';
import 'practice_tree_api_service.dart';
import 'tournament_models.dart';
import 'tree_models.dart';

class PracticeTreeEngine extends ChangeNotifier {
  PracticeTreeEngine({
    AuthService? authService,
    PracticeTreeApiService? apiService,
    TreeMode initialMode = TreeMode.sportsman,
    StageOrderPreference initialStageOrder = StageOrderPreference.stageFirst,
    TreeHandedness initialHandedness = TreeHandedness.rightHanded,
    this._config = const PracticeTreeConfig(),
    int initialDialInMs = PracticeTreeConfig.defaultDialInMs,
    int? overrideInitialDialInMs,
    bool randomizeDropDelay = true,
    bool competitionMode = false,
    bool lockMode = false,
    bool forceRandomizeDropDelay = false,
    this._allowDialInAdjust = true,
    this.onRunCompleted,
    http.Client? httpClient,
    Random? random,
  })  : _authService = authService ?? apiService?.authService,
        _mode = initialMode,
        _stageOrder = initialStageOrder,
        _handedness = initialHandedness,
        _sportsmanDialInMs = (overrideInitialDialInMs ?? initialDialInMs)
            .clamp(0, _config.maxDialInMs),
        _proDialInMs = (overrideInitialDialInMs ?? initialDialInMs)
            .clamp(0, _config.maxDialInMs),
        _preserveExplicitDialIn = overrideInitialDialInMs != null,
        _randomizeDropDelay = forceRandomizeDropDelay || randomizeDropDelay,
        _competitionMode = competitionMode,
        _lockMode = lockMode || competitionMode,
        _forceRandomizeDropDelay = forceRandomizeDropDelay,
        _random = random ?? Random(),
        _api = apiService ??
            PracticeTreeApiService(
              authService: authService,
              httpClient: httpClient,
            ),
        _ownsApi = apiService == null {
    _authService?.addListener(_onAuthChanged);
    unawaited(restorePersistedSettings());
    if (!_competitionMode) {
      unawaited(syncConfigFromServer());
      unawaited(refreshLeaderboard());
    }
  }

  static const int fingerAdjustGraceMs = 250;

  static String get _envPrefix => 'ndrl_${AppConfig.environment}_practice_tree_';
  static String get _sportsmanDialKey => '${_envPrefix}sportsman_dial_ms';
  static String get _proDialKey => '${_envPrefix}pro_dial_ms';
  static String get positiveDelayMigratedKey =>
      '${_envPrefix}positive_delay_v1_migrated';
  static String get _stageOrderKey => '${_envPrefix}stage_order';
  static String get _handednessKey => '${_envPrefix}handedness';
  static String get _configCacheKey => '${_envPrefix}config_json';

  /// One-time migration shifting legacy signed (±.250) saved delays by +.300
  /// so existing racers keep the exact same tree feel on the positive-only scale.
  static Future<void> _migrateLegacyDialInsIfNeeded(
    SharedPreferences prefs, {
    int maxDialInMs = PracticeTreeConfig.defaultMaxDialInMs,
  }) async {
    if (prefs.getBool(positiveDelayMigratedKey) == true) return;

    final savedS = prefs.getInt(_sportsmanDialKey);
    if (savedS != null) {
      final shifted =
          (savedS + PracticeTreeConfig.legacyDelayShiftMs).clamp(0, maxDialInMs);
      await prefs.setInt(_sportsmanDialKey, shifted);
    }

    final savedP = prefs.getInt(_proDialKey);
    if (savedP != null) {
      final shifted =
          (savedP + PracticeTreeConfig.legacyDelayShiftMs).clamp(0, maxDialInMs);
      await prefs.setInt(_proDialKey, shifted);
    }

    // Clear stale pre-migration cached config (160/250) so updated defaults apply immediately.
    final cachedConfigRaw = prefs.getString(_configCacheKey);
    if (cachedConfigRaw != null && cachedConfigRaw.isNotEmpty) {
      try {
        final decoded = jsonDecode(cachedConfigRaw);
        if (decoded is Map<String, dynamic>) {
          final parsed = PracticeTreeConfig.fromJson(decoded);
          if (parsed.humanBaselineMs <= 160 && parsed.maxDialInMs <= 250) {
            await prefs.remove(_configCacheKey);
          }
        }
      } on Exception {
        // Ignore malformed cache.
      }
    }

    await prefs.setBool(positiveDelayMigratedKey, true);
  }

  /// Reads the saved positive Practice Tree delay for [mode]
  /// so tournament and H2H sessions automatically pull over the user's practice settings.
  static Future<int> loadSavedDialInMs(
    TreeMode mode, {
    int maxDialInMs = PracticeTreeConfig.defaultMaxDialInMs,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _migrateLegacyDialInsIfNeeded(prefs, maxDialInMs: maxDialInMs);
      final key =
          mode == TreeMode.sportsman ? _sportsmanDialKey : _proDialKey;
      final saved = prefs.getInt(key);
      if (saved != null) {
        return saved.clamp(0, maxDialInMs);
      }
    } on Exception {
      // Fallback to default positive delay if storage is unavailable.
    }
    return PracticeTreeConfig.defaultDialInMs.clamp(0, maxDialInMs);
  }

  final AuthService? _authService;
  final PracticeTreeApiService _api;
  final bool _ownsApi;
  final Random _random;
  final bool _competitionMode;
  final bool _lockMode;
  final bool _forceRandomizeDropDelay;
  final bool _allowDialInAdjust;
  final bool _preserveExplicitDialIn;
  final void Function(PracticeRunResult run)? onRunCompleted;
  final Stopwatch _stopwatch = Stopwatch();
  final List<Timer> _scheduledTimers = <Timer>[];
  final List<PracticeRunResult> _runs = <PracticeRunResult>[];
  final Map<TreeMode, TreeStatsSummary> _submittedLastTenByMode =
      <TreeMode, TreeStatsSummary>{};

  TreeMode _mode;
  StageOrderPreference _stageOrder;
  TreeHandedness _handedness;
  PracticeTreeConfig _config;
  TreePhase _phase = TreePhase.idle;
  TreeBulbState _bulbs = const TreeBulbState();

  int _sportsmanDialInMs;
  int _proDialInMs;
  bool _randomizeDropDelay;
  bool _configSyncedFromServer = false;
  bool _isLoadingLeaderboard = false;
  bool _isSubmittingLeaderboard = false;
  bool _isSubmittingTournament = false;
  String? _lastApiError;

  List<LeaderboardEntry> _remoteLeaderboard = const <LeaderboardEntry>[];
  List<PracticeTreeTournament> _tournaments = const <PracticeTreeTournament>[];
  PracticeTreeTournament? _activeTournament;
  List<TournamentEntry> _activeTournamentStandings = const <TournamentEntry>[];
  TournamentEntry? _lastSubmittedTournamentEntry;

  int _firstAmberAtMs = 0;
  int _stimulusAtMs = 0;
  int _runCounter = 0;

  PracticeRunResult? _lastResult;

  void _onAuthChanged() {
    notifyListeners();
  }

  // --- Public Getters ---

  bool get hasSignedInMember => _authService?.signedIn ?? false;
  bool get hasBackendApi => hasSignedInMember;
  TreeMode get mode => _mode;
  StageOrderPreference get stageOrder => _stageOrder;
  TreeHandedness get handedness => _handedness;
  PracticeTreeConfig get config => _config;
  TreePhase get phase => _phase;
  TreeBulbState get bulbs => _bulbs;
  PracticeRunResult? get lastResult => _lastResult;
  bool get randomizeDropDelay => _randomizeDropDelay;
  bool get competitionMode => _competitionMode;
  bool get isModeLocked => _lockMode;
  bool get isRandomizeDropDelayLocked => _forceRandomizeDropDelay;
  bool get allowDialInAdjust => _allowDialInAdjust;
  bool get configSyncedFromServer => _configSyncedFromServer;
  bool get isLoadingLeaderboard => _isLoadingLeaderboard;
  bool get isSubmittingLeaderboard => _isSubmittingLeaderboard;
  bool get isSubmittingTournament => _isSubmittingTournament;
  String? get lastApiError => _lastApiError;

  List<LeaderboardEntry> get remoteLeaderboard =>
      List.unmodifiable(_remoteLeaderboard);
  List<PracticeTreeTournament> get tournaments =>
      List.unmodifiable(_tournaments);
  PracticeTreeTournament? get activeTournament => _activeTournament;
  List<TournamentEntry> get activeTournamentStandings =>
      List.unmodifiable(_activeTournamentStandings);
  TournamentEntry? get lastSubmittedTournamentEntry =>
      _lastSubmittedTournamentEntry;

  int get humanBaselineMs => _config.humanBaselineMs;
  String get formattedHumanBaseline => _config.formattedHumanBaseline;

  int get maxDialInMs => _config.maxDialInMs;
  String get formattedMaxDialIn => _config.formattedMaxDialIn;

  int get redLightPenaltyMs => _config.redLightPenaltyMs;
  String get formattedRedLightPenalty => _config.formattedRedLightPenalty;

  int get dialInMs =>
      _mode == TreeMode.sportsman ? _sportsmanDialInMs : _proDialInMs;

  String get formattedDialIn => PracticeRunResult.formatDragSeconds(dialInMs);

  List<PracticeRunResult> get allRuns => List.unmodifiable(_runs);

  List<PracticeRunResult> get currentModeRuns =>
      _runs.where((r) => r.mode == _mode).toList(growable: false);

  List<PracticeRunResult> get lastTenRuns =>
      currentModeRuns.take(_config.lastTenWindowSize).toList(growable: false);

  TreeStatsSummary get practiceSummary =>
      TreeStatsSummary.fromRuns(currentModeRuns);

  TreeStatsSummary get lastTenSummary =>
      TreeStatsSummary.fromRuns(lastTenRuns);

  TreeStatsSummary? get submittedLeaderboardSummary =>
      _submittedLastTenByMode[_mode];

  bool get canSubmitLastTenAverage =>
      lastTenRuns.length >= _config.lastTenWindowSize;

  /// Evaluates current mode runs for the active tournament (10-pass cap,
  /// red light penalty scoring, and 2-red-light auto-forfeit rule).
  TournamentEntry? evaluateActiveTournamentRound({
    int accountId = 0,
    int? memberId,
    String displayName = 'Current Racer',
  }) {
    final tournament = _activeTournament;
    if (tournament == null) return null;

    final modeRuns = _runs
        .where((r) => r.mode == tournament.mode)
        .toList()
        .reversed
        .take(tournament.passCount)
        .toList(growable: false);

    return TournamentEntry.evaluateRound(
      entryId: _lastSubmittedTournamentEntry?.entryId ?? 0,
      tournamentId: tournament.tournamentId,
      accountId: accountId,
      memberId: memberId,
      displayName: displayName,
      dialInMs: dialInMs,
      runs: modeRuns,
      passCount: tournament.passCount,
      maxRedLights: tournament.maxRedLights,
      penaltyBaseMs: tournament.penaltyBaseMs,
    );
  }

  // --- Persistence & Server Config Sync ---

  Future<void> restorePersistedSettings() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await _migrateLegacyDialInsIfNeeded(
        prefs,
        maxDialInMs: _config.maxDialInMs,
      );
      final savedSportsman = prefs.getInt(_sportsmanDialKey);
      final savedPro = prefs.getInt(_proDialKey);
      final savedStageOrder = prefs.getString(_stageOrderKey);
      final savedHandedness = prefs.getString(_handednessKey);
      final cachedConfigRaw = prefs.getString(_configCacheKey);

      var changed = false;
      if (!_competitionMode &&
          !_configSyncedFromServer &&
          cachedConfigRaw != null &&
          cachedConfigRaw.isNotEmpty) {
        final decoded = jsonDecode(cachedConfigRaw);
        if (decoded is Map<String, dynamic>) {
          _config = PracticeTreeConfig.fromJson(decoded);
          changed = true;
        }
      }
      if (!_preserveExplicitDialIn) {
        final limit = _config.maxDialInMs;
        if (savedSportsman != null) {
          final clamped = savedSportsman.clamp(0, limit);
          if (_sportsmanDialInMs != clamped) {
            _sportsmanDialInMs = clamped;
            changed = true;
          }
        }
        if (savedPro != null) {
          final clamped = savedPro.clamp(0, limit);
          if (_proDialInMs != clamped) {
            _proDialInMs = clamped;
            changed = true;
          }
        }
      }
      if (savedStageOrder != null) {
        final parsedOrder = savedStageOrder == StageOrderPreference.stageSecond.name
            ? StageOrderPreference.stageSecond
            : StageOrderPreference.stageFirst;
        if (_stageOrder != parsedOrder) {
          _stageOrder = parsedOrder;
          changed = true;
        }
      }
      if (savedHandedness != null) {
        final parsedHand = savedHandedness == TreeHandedness.leftHanded.name
            ? TreeHandedness.leftHanded
            : TreeHandedness.rightHanded;
        if (_handedness != parsedHand) {
          _handedness = parsedHand;
          changed = true;
        }
      }

      if (changed) {
        notifyListeners();
      }
    } on Exception {
      // Keep in-memory defaults if storage is unavailable.
    }
  }

  Future<void> _persistDialIns() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(positiveDelayMigratedKey, true);
      await prefs.setInt(_sportsmanDialKey, _sportsmanDialInMs);
      await prefs.setInt(_proDialKey, _proDialInMs);
    } on Exception {
      // Ignore storage errors on restricted devices.
    }
  }

  Future<void> _persistComfortPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_stageOrderKey, _stageOrder.name);
      await prefs.setString(_handednessKey, _handedness.name);
    } on Exception {
      // Ignore storage errors on restricted devices.
    }
  }

  Future<void> _cacheConfig(PracticeTreeConfig cfg) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_configCacheKey, jsonEncode(cfg.toJson()));
    } on Exception {
      // Ignore cache write failures.
    }
  }

  /// Pulls human_baseline_ms, red_light_penalty_ms, and last_ten_window_size
  /// from the ndrl_fantasy backend endpoint when available.
  Future<void> syncConfigFromServer({Uri? endpoint}) async {
    if (endpoint == null) {
      try {
        final parsed = await _api.fetchConfig();
        _config = parsed;
        _configSyncedFromServer = true;
        _clampDialInsToConfig();
        await _cacheConfig(parsed);
        notifyListeners();
        return;
      } on PracticeTreeApiException {
        // Fallback to direct URI or cached config.
      }
    }

    final uri = endpoint ??
        AppConfig.apiUri(
          '/mobile/api/practice_tree_api.php',
          queryParameters: const <String, String>{'action': 'config'},
        );

    try {
      final response = await http
          .get(uri, headers: const <String, String>{'Accept': 'application/json'})
          .timeout(const Duration(seconds: 8));
      if (response.statusCode < 200 || response.statusCode >= 300) return;

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) return;
      if (decoded['ok'] == false || decoded['success'] == false) return;

      final parsed = PracticeTreeConfig.fromJson(decoded);
      _config = parsed;
      _configSyncedFromServer = true;
      _clampDialInsToConfig();
      await _cacheConfig(parsed);
      notifyListeners();
    } on Exception {
      // Offline or pre-deployment fallback: local/cached config stays active.
    }
  }

  void applyServerConfig(PracticeTreeConfig newConfig) {
    _config = newConfig;
    _configSyncedFromServer = true;
    _clampDialInsToConfig();
    unawaited(_cacheConfig(newConfig));
    notifyListeners();
  }

  // --- Leaderboard & Tournament API Actions ---

  Future<void> refreshLeaderboard({TreeMode? modeOverride, int limit = 50}) async {
    final targetMode = modeOverride ?? _mode;
    _isLoadingLeaderboard = true;
    _lastApiError = null;
    notifyListeners();

    try {
      _remoteLeaderboard =
          await _api.fetchLeaderboard(mode: targetMode, limit: limit);
    } on PracticeTreeApiException catch (e) {
      _lastApiError = e.message;
    } finally {
      _isLoadingLeaderboard = false;
      notifyListeners();
    }
  }

  Future<LeaderboardEntry?> submitLastTenToServer() async {
    if (!canSubmitLastTenAverage) return null;
    if (!hasSignedInMember) {
      _lastApiError =
          'Sign in with your NDRL member account to submit scores to the Leaderboard.';
      notifyListeners();
      return null;
    }

    _isSubmittingLeaderboard = true;
    _lastApiError = null;
    notifyListeners();

    try {
      final chronological = lastTenRuns.reversed.toList(growable: false);
      final entry = await _api.submitLeaderboardAverage(
        mode: _mode,
        runs: chronological,
        dialInMs: dialInMs,
      );
      _submittedLastTenByMode[_mode] = lastTenSummary;
      _remoteLeaderboard = await _api.fetchLeaderboard(mode: _mode);
      return entry;
    } on PracticeTreeApiException catch (e) {
      _lastApiError = e.message;
      return null;
    } finally {
      _isSubmittingLeaderboard = false;
      notifyListeners();
    }
  }

  Future<void> refreshTournaments({TreeMode? modeFilter}) async {
    try {
      _lastApiError = null;
      _tournaments = await _api.fetchTournaments(mode: modeFilter);
      if (_activeTournament != null) {
        await selectTournament(_activeTournament!.tournamentId);
      } else {
        notifyListeners();
      }
    } on PracticeTreeApiException catch (e) {
      _lastApiError = e.message;
      notifyListeners();
    }
  }

  Future<void> selectTournament(int tournamentId) async {
    try {
      _lastApiError = null;
      final detail = await _api.fetchTournamentDetail(tournamentId: tournamentId);
      _activeTournament = detail.tournament;
      _activeTournamentStandings = detail.standings;
      notifyListeners();
    } on PracticeTreeApiException catch (e) {
      _lastApiError = e.message;
      notifyListeners();
    }
  }

  Future<bool> registerForActiveTournament() async {
    final tournament = _activeTournament;
    if (tournament == null) return false;
    if (!hasSignedInMember) {
      _lastApiError = 'Sign in with your NDRL member account to register.';
      notifyListeners();
      return false;
    }

    _isSubmittingTournament = true;
    _lastApiError = null;
    notifyListeners();

    try {
      await _api.registerForTournament(
        tournamentId: tournament.tournamentId,
        dialInMs: dialInMs,
      );
      await selectTournament(tournament.tournamentId);
      return true;
    } on PracticeTreeApiException catch (e) {
      _lastApiError = e.message;
      return false;
    } finally {
      _isSubmittingTournament = false;
      notifyListeners();
    }
  }

  Future<TournamentEntry?> submitActiveTournamentRound() async {
    final tournament = _activeTournament;
    if (tournament == null) return null;
    if (!hasSignedInMember) {
      _lastApiError = 'Sign in with your NDRL member account to submit rounds.';
      notifyListeners();
      return null;
    }

    final evaluated = evaluateActiveTournamentRound(displayName: 'Current Racer');
    if (evaluated == null || evaluated.passes.isEmpty) {
      _lastApiError = 'Complete passes before submitting your tournament round.';
      notifyListeners();
      return null;
    }

    _isSubmittingTournament = true;
    _lastApiError = null;
    notifyListeners();

    try {
      final saved = await _api.submitTournamentRound(
        tournamentId: tournament.tournamentId,
        passes: evaluated.passes,
        dialInMs: dialInMs,
      );
      _lastSubmittedTournamentEntry = saved;
      await selectTournament(tournament.tournamentId);
      return saved;
    } on PracticeTreeApiException catch (e) {
      _lastApiError = e.message;
      return null;
    } finally {
      _isSubmittingTournament = false;
      notifyListeners();
    }
  }

  // --- Configuration ---

  void setMode(TreeMode newMode) {
    if (_lockMode || _mode == newMode) return;
    resetTree();
    _runs.clear();
    _lastResult = null;
    _mode = newMode;
    notifyListeners();
    if (!_competitionMode) {
      unawaited(refreshLeaderboard(modeOverride: newMode));
    }
  }

  void setStageOrder(StageOrderPreference order) {
    if (_stageOrder == order) return;
    resetTree();
    _stageOrder = order;
    unawaited(_persistComfortPrefs());
    notifyListeners();
  }

  void setHandedness(TreeHandedness value) {
    if (_handedness == value) return;
    _handedness = value;
    unawaited(_persistComfortPrefs());
    notifyListeners();
  }

  void _clampDialInsToConfig() {
    final limit = _config.maxDialInMs;
    final clampedS = _sportsmanDialInMs.clamp(0, limit);
    final clampedP = _proDialInMs.clamp(0, limit);
    if (clampedS != _sportsmanDialInMs || clampedP != _proDialInMs) {
      _sportsmanDialInMs = clampedS;
      _proDialInMs = clampedP;
      unawaited(_persistDialIns());
    }
  }

  void setDialInMs(int ms) {
    if (!_allowDialInAdjust) return;
    final limit = _config.maxDialInMs;
    final clamped = ms.clamp(0, limit);
    if (_mode == TreeMode.sportsman) {
      if (_sportsmanDialInMs == clamped) return;
      _sportsmanDialInMs = clamped;
    } else {
      if (_proDialInMs == clamped) return;
      _proDialInMs = clamped;
    }
    unawaited(_persistDialIns());
    notifyListeners();
  }

  void setRandomizeDropDelay(bool value) {
    if (_forceRandomizeDropDelay) return;
    if (_randomizeDropDelay == value) return;
    _randomizeDropDelay = value;
    notifyListeners();
  }

  // --- Staging, 250ms Finger Grace & Dual-Lane Flow ---

  void pressTransbrake() {
    if (_phase != TreePhase.idle && _phase != TreePhase.finished) {
      return;
    }

    _cancelTimers();
    _stopwatch
      ..reset()
      ..start();

    if (_stageOrder == StageOrderPreference.stageFirst) {
      _phase = TreePhase.waitingOpponent;
      _bulbs = const TreeBulbState(
        playerLane:
            LaneBulbState(preStage: true, stageTop: true, stageDeep: true),
        opponentLane:
            LaneBulbState(preStage: true, stageTop: false, stageDeep: false),
      );
      notifyListeners();

      final opponentStageDelayMs = 650 + _random.nextInt(1201);
      _scheduleAt(opponentStageDelayMs, _onOpponentStagesAfterPlayer);
    } else {
      _bulbs = const TreeBulbState(
        playerLane:
            LaneBulbState(preStage: true, stageTop: true, stageDeep: true),
        opponentLane:
            LaneBulbState(preStage: true, stageTop: true, stageDeep: true),
      );
      _beginFingerGraceWindow();
    }
  }

  void _onOpponentStagesAfterPlayer() {
    if (_phase != TreePhase.waitingOpponent) return;
    _bulbs = _bulbs.copyWith(
      opponentLane: _bulbs.opponentLane.copyWith(
        preStage: true,
        stageTop: true,
        stageDeep: true,
      ),
    );
    _beginFingerGraceWindow();
  }

  void _beginFingerGraceWindow() {
    _phase = TreePhase.adjustingFinger;
    final graceEndMs = _stopwatch.elapsedMilliseconds + fingerAdjustGraceMs;
    notifyListeners();

    _scheduleAt(graceEndMs, () {
      if (_phase != TreePhase.adjustingFinger) return;
      _armAndScheduleTree();
    });
  }

  void _armAndScheduleTree() {
    _phase = TreePhase.armed;
    notifyListeners();

    final nowMs = _stopwatch.elapsedMilliseconds;
    final dropDelayMs =
        _randomizeDropDelay ? (650 + _random.nextInt(701)) : 800;

    _firstAmberAtMs = nowMs + dropDelayMs;
    _stimulusAtMs = _firstAmberAtMs + _mode.stimulusOffsetMs;

    _scheduleAt(_firstAmberAtMs, _activateTreeSequence);
  }

  void _activateTreeSequence() {
    if (_phase != TreePhase.armed) return;
    _phase = TreePhase.running;

    if (_mode == TreeMode.sportsman) {
      _setBothLanes((lane) => lane.copyWith(amber1: true));
      notifyListeners();

      _scheduleAt(_firstAmberAtMs + 500, () {
        if (_phase != TreePhase.running && _phase != TreePhase.delayHolding) {
          return;
        }
        _setBothLanes((lane) => lane.copyWith(amber1: false, amber2: true));
        notifyListeners();
      });

      _scheduleAt(_firstAmberAtMs + 1000, () {
        if (_phase != TreePhase.running && _phase != TreePhase.delayHolding) {
          return;
        }
        _setBothLanes((lane) => lane.copyWith(amber2: false, amber3: true));
        notifyListeners();
      });
    } else {
      _setBothLanes(
        (lane) => lane.copyWith(amber1: true, amber2: true, amber3: true),
      );
      notifyListeners();
    }

    final greenAtMs = _firstAmberAtMs + _mode.totalAmberDurationMs;
    _scheduleAt(greenAtMs, () {
      if (_phase != TreePhase.running && _phase != TreePhase.delayHolding) {
        return;
      }
      _setBothLanes(
        (lane) => lane.copyWith(
          amber1: false,
          amber2: false,
          amber3: false,
          green: true,
        ),
      );
      notifyListeners();
    });
  }

  void releaseTransbrake() {
    if (_phase == TreePhase.waitingOpponent ||
        _phase == TreePhase.adjustingFinger) {
      resetTree();
      return;
    }

    if (_phase != TreePhase.armed && _phase != TreePhase.running) {
      return;
    }

    final releaseAtMs = _stopwatch.elapsedMilliseconds;
    final rawTriggerMs = releaseAtMs - _stimulusAtMs;
    final dialedRtMs = (rawTriggerMs - _config.humanBaselineMs) + dialInMs;
    final isRed = dialedRtMs < 0;

    _completeRun(
      dialedRtMs: dialedRtMs,
      rawTriggerRtMs: rawTriggerMs,
      humanBaselineMs: _config.humanBaselineMs,
      dialInMs: dialInMs,
      redLightPenaltyMs: _config.redLightPenaltyMs,
      isRed: isRed,
    );
  }

  void _completeRun({
    required int dialedRtMs,
    required int rawTriggerRtMs,
    required int humanBaselineMs,
    required int dialInMs,
    required int redLightPenaltyMs,
    required bool isRed,
  }) {
    _cancelTimers();
    _stopwatch.stop();
    _phase = TreePhase.finished;

    _bulbs = TreeBulbState(
      playerLane: LaneBulbState(
        preStage: true,
        stageTop: true,
        stageDeep: true,
        green: !isRed,
        red: isRed,
      ),
      opponentLane: const LaneBulbState(
        preStage: true,
        stageTop: true,
        stageDeep: true,
        green: true,
        red: false,
      ),
    );

    _runCounter += 1;
    final result = PracticeRunResult(
      id: 'run_${DateTime.now().millisecondsSinceEpoch}_$_runCounter',
      mode: _mode,
      reactionTimeMs: dialedRtMs,
      rawTriggerRtMs: rawTriggerRtMs,
      humanBaselineMs: humanBaselineMs,
      dialInMs: dialInMs,
      redLightPenaltyMs: redLightPenaltyMs,
      stageOrder: _stageOrder,
      recordedAt: DateTime.now(),
    );

    _lastResult = result;
    _runs.insert(0, result);
    onRunCompleted?.call(result);
    notifyListeners();
  }

  void _setBothLanes(LaneBulbState Function(LaneBulbState current) transform) {
    _bulbs = TreeBulbState(
      playerLane: transform(_bulbs.playerLane),
      opponentLane: transform(_bulbs.opponentLane),
    );
  }

  void resetTree() {
    _cancelTimers();
    _stopwatch
      ..stop()
      ..reset();
    _phase = TreePhase.idle;
    _bulbs = const TreeBulbState(
      playerLane:
          LaneBulbState(preStage: true, stageTop: false, stageDeep: false),
      opponentLane:
          LaneBulbState(preStage: true, stageTop: false, stageDeep: false),
    );
    notifyListeners();
  }

  // --- Rolling Last-10 Leaderboard Submission ---

  bool submitLastTenAverageToLeaderboard() {
    if (!canSubmitLastTenAverage) return false;
    _submittedLastTenByMode[_mode] = lastTenSummary;
    notifyListeners();
    return true;
  }

  void clearPracticeHistory() {
    _runs.clear();
    _lastResult = null;
    notifyListeners();
  }

  // --- Internal Timer Helpers ---

  void _scheduleAt(int targetElapsedMs, VoidCallback callback) {
    final waitMs = max(0, targetElapsedMs - _stopwatch.elapsedMilliseconds);
    final timer = Timer(Duration(milliseconds: waitMs), callback);
    _scheduledTimers.add(timer);
  }

  void _cancelTimers() {
    for (final timer in _scheduledTimers) {
      timer.cancel();
    }
    _scheduledTimers.clear();
  }

  @override
  void dispose() {
    _authService?.removeListener(_onAuthChanged);
    _cancelTimers();
    _stopwatch.stop();
    if (_ownsApi) {
      _api.dispose();
    }
    super.dispose();
  }
}
