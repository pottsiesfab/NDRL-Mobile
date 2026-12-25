import 'package:flutter_test/flutter_test.dart';
import 'package:ndrl/features/practice_tree/practice_tree_api_service.dart';
import 'package:ndrl/features/practice_tree/tournament_models.dart';
import 'package:ndrl/features/practice_tree/tournament_session_controller.dart';
import 'package:ndrl/features/practice_tree/tree_engine.dart';
import 'package:ndrl/features/practice_tree/tree_models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTournamentApi extends PracticeTreeApiService {
  _FakeTournamentApi();

  int? lastStartedDialInMs;
  bool shouldFailNextPass = false;
  int recordCallCount = 0;
  final List<String> recordedUuids = <String>[];
  final List<TournamentPassRecord> serverPasses = <TournamentPassRecord>[];
  PracticeTreeTournament tournament = const PracticeTreeTournament(
    tournamentId: 77,
    title: 'Spring Sportsman Showdown',
    mode: TreeMode.sportsman,
    passCount: 4,
    maxRedLights: 2,
    penaltyBaseMs: 50,
    humanBaselineMs: 460,
    maxDialInMs: 550,
    allowDialInAdjust: true,
    forceRandomDropDelay: true,
    blindMatchups: true,
    status: TournamentStatus.open,
  );

  @override
  Future<TournamentSessionStartResponse> startTournamentSession({
    required int tournamentId,
    required String contextType,
    int? matchId,
    required int dialInMs,
  }) async {
    lastStartedDialInMs = dialInMs;
    return TournamentSessionStartResponse(
      resumed: serverPasses.isNotEmpty,
      tournament: tournament,
      session: _buildSession(startingDialInMs: dialInMs),
      deadlineAt: '2026-12-31 23:59:59',
    );
  }

  @override
  Future<TournamentPassSubmitResponse> recordTournamentPass({
    required int sessionId,
    required int passNumber,
    required String clientPassUuid,
    required int reactionTimeMs,
    required int rawTriggerRtMs,
    required int dialInMs,
    int penaltyBaseMs = 50,
  }) async {
    recordCallCount++;
    if (shouldFailNextPass) {
      shouldFailNextPass = false;
      throw const PracticeTreeApiException('Simulated network drop');
    }

    final replay = recordedUuids.contains(clientPassUuid);
    var triggeredForfeit = false;
    if (!replay) {
      recordedUuids.add(clientPassUuid);
      final isRed = reactionTimeMs < 0;
      final scored =
          isRed ? (tournament.penaltyBaseMs + reactionTimeMs.abs()) : reactionTimeMs;
      final currentReds =
          serverPasses.where((p) => p.isRedLight).length + (isRed ? 1 : 0);
      triggeredForfeit = isRed && currentReds > tournament.maxRedLights;
      serverPasses.add(
        TournamentPassRecord(
          passNumber: passNumber,
          reactionTimeMs: reactionTimeMs,
          scoredRtMs: scored,
          isRedLight: isRed,
          dialInMs: dialInMs,
          rawTriggerRtMs: rawTriggerRtMs,
          triggeredForfeit: triggeredForfeit,
          clientPassUuid: clientPassUuid,
        ),
      );
    }

    final session = _buildSession(startingDialInMs: dialInMs);
    return TournamentPassSubmitResponse(
      idempotentReplay: replay,
      sessionFinished: session.isFinished,
      triggeredForfeit: triggeredForfeit,
      session: session,
    );
  }

  TournamentSession _buildSession({required int startingDialInMs}) {
    final greens = serverPasses.where((p) => !p.isRedLight).length;
    final reds = serverPasses.where((p) => p.isRedLight).length;
    final total =
        serverPasses.fold<int>(0, (sum, p) => sum + p.scoredRtMs);
    final avg =
        serverPasses.isEmpty ? null : total / serverPasses.length;
    final forfeited = reds > tournament.maxRedLights;
    final status = forfeited
        ? 'forfeited'
        : (serverPasses.length >= tournament.passCount
            ? 'completed'
            : 'in_progress');
    return TournamentSession(
      sessionId: 501,
      tournamentId: tournament.tournamentId,
      entryId: 12,
      accountId: 99,
      contextType: 'qualifying',
      startingDialInMs: startingDialInMs,
      lastDialInMs: serverPasses.isEmpty
          ? startingDialInMs
          : (serverPasses.last.dialInMs ?? startingDialInMs),
      passesCompleted: serverPasses.length,
      greenCount: greens,
      redLightCount: reds,
      isForfeited: forfeited,
      forfeitPassNumber: forfeited ? serverPasses.length : null,
      totalScoredMs: total,
      avgScoredMs: avg,
      status: status,
      passes: List.unmodifiable(serverPasses),
    );
  }
}

PracticeRunResult _makeRun(int rtMs, {int dialInMs = 285}) {
  return PracticeRunResult(
    id: 'run_${DateTime.now().microsecondsSinceEpoch}',
    mode: TreeMode.sportsman,
    reactionTimeMs: rtMs,
    rawTriggerRtMs: 460 + rtMs - dialInMs,
    humanBaselineMs: 460,
    dialInMs: dialInMs,
    redLightPenaltyMs: 50,
    stageOrder: StageOrderPreference.stageFirst,
    recordedAt: DateTime.now(),
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('TournamentEntry.compareStandings orders completed -> forfeited -> in_progress -> dns/registered', () {
    final entries = <TournamentEntry>[
      const TournamentEntry(
        entryId: 1,
        tournamentId: 10,
        accountId: 1,
        displayName: 'Registered Only',
        status: 'registered',
      ),
      const TournamentEntry(
        entryId: 2,
        tournamentId: 10,
        accountId: 2,
        displayName: 'Forfeit Pass 4',
        passesCompleted: 4,
        redLightCount: 3,
        isForfeited: true,
        forfeitPassNumber: 4,
        totalScoredMs: 240,
        avgScoredMs: 60.0,
        status: 'forfeited',
      ),
      const TournamentEntry(
        entryId: 3,
        tournamentId: 10,
        accountId: 3,
        displayName: 'Forfeit Pass 7',
        passesCompleted: 7,
        redLightCount: 3,
        isForfeited: true,
        forfeitPassNumber: 7,
        totalScoredMs: 310,
        avgScoredMs: 44.2,
        status: 'forfeited',
      ),
      const TournamentEntry(
        entryId: 4,
        tournamentId: 10,
        accountId: 4,
        displayName: 'Clean Winner',
        passesCompleted: 10,
        greenCount: 10,
        totalScoredMs: 120,
        avgScoredMs: 12.0,
        status: 'completed',
      ),
      const TournamentEntry(
        entryId: 5,
        tournamentId: 10,
        accountId: 5,
        displayName: 'In Progress',
        passesCompleted: 5,
        status: 'in_progress',
      ),
    ];

    entries.sort(TournamentEntry.compareStandings);
    expect(entries.map((e) => e.displayName).toList(), <String>[
      'Clean Winner',
      'Forfeit Pass 7',
      'Forfeit Pass 4',
      'In Progress',
      'Registered Only',
    ]);
  });

  test('Practice tree delay, stage order, and handedness persist and carry into competition engine', () async {
    final practice = PracticeTreeEngine(
      competitionMode: true, // avoid live HTTP calls in unit test
      lockMode: false,
      allowDialInAdjust: true,
    );
    expect(practice.dialInMs, 300);
    practice.setDialInMs(282);
    practice.setStageOrder(StageOrderPreference.stageSecond);
    practice.setHandedness(TreeHandedness.leftHanded);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    practice.dispose();

    final savedDial = await PracticeTreeEngine.loadSavedDialInMs(TreeMode.sportsman);
    expect(savedDial, 282);

    final tournamentEngine = PracticeTreeEngine(
      initialMode: TreeMode.sportsman,
      config: const PracticeTreeConfig(
        humanBaselineMs: 475,
        redLightPenaltyMs: 75,
        lastTenWindowSize: 10,
      ),
      competitionMode: true,
      lockMode: true,
      forceRandomizeDropDelay: true,
      allowDialInAdjust: true,
    );
    await tournamentEngine.restorePersistedSettings();

    expect(tournamentEngine.dialInMs, 282);
    expect(tournamentEngine.stageOrder, StageOrderPreference.stageSecond);
    expect(tournamentEngine.handedness, TreeHandedness.leftHanded);
    expect(tournamentEngine.humanBaselineMs, 475);
    expect(tournamentEngine.redLightPenaltyMs, 75);
    expect(tournamentEngine.randomizeDropDelay, isTrue);

    // Locked settings cannot be mutated in competition mode
    tournamentEngine.setMode(TreeMode.pro);
    expect(tournamentEngine.mode, TreeMode.sportsman);
    tournamentEngine.setRandomizeDropDelay(false);
    expect(tournamentEngine.randomizeDropDelay, isTrue);

    // Delay adjustment remains allowed between passes and never allows negative values
    tournamentEngine.setDialInMs(288);
    expect(tournamentEngine.dialInMs, 288);
    tournamentEngine.setDialInMs(-25);
    expect(tournamentEngine.dialInMs, 0);
    tournamentEngine.dispose();
  });

  test('TournamentSessionController persists passes, retries with same UUID on error, and auto-forfeits on 3rd red light', () async {
    // Seed saved practice delay (278ms) to verify automatic carryover
    final practice = PracticeTreeEngine(competitionMode: true, allowDialInAdjust: true);
    practice.setDialInMs(278);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    practice.dispose();

    final fakeApi = _FakeTournamentApi();
    final controller = TournamentSessionController(
      api: fakeApi,
      tournament: fakeApi.tournament,
      contextType: 'qualifying',
    );

    final effectiveDial = await controller.initialize();
    expect(effectiveDial, 278);
    expect(fakeApi.lastStartedDialInMs, 278);
    expect(controller.canLaunchNextPass, isTrue);

    // Pass 1: green (.015)
    expect(await controller.recordRun(_makeRun(15, dialInMs: 278)), isTrue);
    expect(controller.passesCompleted, 1);
    expect(controller.redLightCount, 0);

    // Pass 2: red (-.004) with simulated network drop -> must lock launch until retried with same UUID
    fakeApi.shouldFailNextPass = true;
    expect(await controller.recordRun(_makeRun(-4, dialInMs: 280)), isFalse);
    expect(controller.hasPendingPass, isTrue);
    expect(controller.canLaunchNextPass, isFalse);
    final pendingUuid = controller.pendingPass!.clientPassUuid;

    // Retry succeeds with identical UUID
    expect(await controller.retryPendingPass(), isTrue);
    expect(controller.hasPendingPass, isFalse);
    expect(fakeApi.recordedUuids.last, pendingUuid);
    expect(controller.passesCompleted, 2);
    expect(controller.redLightCount, 1);

    // Pass 3: 2nd red (-.002) -> triggers final red light warning
    expect(await controller.recordRun(_makeRun(-2, dialInMs: 282)), isTrue);
    expect(controller.redLightCount, 2);
    expect(controller.isOnFinalRedLightWarning, isTrue);
    expect(controller.isFinished, isFalse);

    // Pass 4: 3rd red (-.005) -> immediate auto-forfeit
    expect(await controller.recordRun(_makeRun(-5, dialInMs: 282)), isTrue);
    expect(controller.isFinished, isTrue);
    expect(controller.isForfeited, isTrue);
    expect(controller.triggeredForfeit, isTrue);
    expect(controller.canLaunchNextPass, isFalse);

    controller.dispose();
  });

  test('TournamentMatch parses blind-masked opponent side cleanly', () {
    final match = TournamentMatch.fromJson(<String, dynamic>{
      'match_id': 9,
      'tournament_id': 77,
      'round_id': 3,
      'round_number': 1,
      'match_number': 2,
      'status': 'active',
      'scores_revealed': false,
      'side1': <String, dynamic>{
        'entry_id': 12,
        'account_id': 99,
        'display_name': 'Cory',
        'seed_number': 2,
        'status': 'pending',
        'score_hidden': false,
        'session': null,
      },
      'side2': <String, dynamic>{
        'entry_id': 15,
        'account_id': 102,
        'display_name': 'Alex',
        'seed_number': 7,
        'status': 'completed',
        'score_hidden': true,
        'session': null,
      },
    });

    expect(match.scoresRevealed, isFalse);
    expect(match.opponentForAccount(99)?.displayName, 'Alex');
    expect(match.opponentForAccount(99)?.scoreHidden, isTrue);
    expect(match.opponentForAccount(99)?.hasFinished, isTrue);
    expect(match.opponentForAccount(99)?.session, isNull);
  });

  test('TournamentEntry parses qualifying_attempts_used for multi-attempt qualifying', () {
    final entry = TournamentEntry.fromJson(<String, dynamic>{
      'entry_id': 42,
      'tournament_id': 77,
      'account_id': 99,
      'display_name': 'Cory',
      'qualifying_attempts_used': 2,
      'passes_completed': 10,
      'green_count': 9,
      'red_light_count': 1,
      'avg_scored_ms': 18.5,
      'status': 'completed',
    });

    expect(entry.qualifyingAttemptsUsed, 2);
    expect(entry.status, 'completed');
  });

  test('PracticeTreeConfig and PracticeTreeEngine enforce positive-only delay cap (0..max_dial_in_ms)', () async {
    final defaultCfg = PracticeTreeConfig.fromJson(const <String, dynamic>{});
    expect(defaultCfg.humanBaselineMs, 460);
    expect(defaultCfg.maxDialInMs, 550);

    final customCfg = PracticeTreeConfig.fromJson(const <String, dynamic>{
      'human_baseline_ms': 460,
      'max_dial_in_ms': 480,
      'red_light_penalty_ms': 50,
    });
    expect(customCfg.maxDialInMs, 480);

    final engine = PracticeTreeEngine(
      config: customCfg,
      competitionMode: true,
      allowDialInAdjust: true,
    );
    expect(engine.dialInMs, 300);
    engine.setDialInMs(620);
    expect(engine.dialInMs, 480);
    engine.setDialInMs(-350);
    expect(engine.dialInMs, 0);
    engine.dispose();
  });

  test('Legacy signed saved dial-in values auto-migrate once by +300ms and never stay negative', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ndrl_dev_practice_tree_sportsman_dial_ms': -40,
      'ndrl_dev_practice_tree_pro_dial_ms': 25,
    });

    final migratedSportsman =
        await PracticeTreeEngine.loadSavedDialInMs(TreeMode.sportsman);
    final migratedPro =
        await PracticeTreeEngine.loadSavedDialInMs(TreeMode.pro);
    expect(migratedSportsman, 260);
    expect(migratedPro, 325);

    // Subsequent loads must NOT shift a second time
    final secondLoad =
        await PracticeTreeEngine.loadSavedDialInMs(TreeMode.sportsman);
    expect(secondLoad, 260);

    // Extreme legacy negative value clamps cleanly to 0 (never negative)
    SharedPreferences.setMockInitialValues(<String, Object>{
      'ndrl_dev_practice_tree_sportsman_dial_ms': -350,
    });
    final clampedLegacy =
        await PracticeTreeEngine.loadSavedDialInMs(TreeMode.sportsman);
    expect(clampedLegacy, 0);
  });

  test('PracticeTreeTournament, TournamentSession, and TournamentMatch parse play styles and Match Play scores', () {
    final t = PracticeTreeTournament.fromJson(<String, dynamic>{
      'tournament_id': 88,
      'title': 'Fall Match Play Open',
      'mode': 'sportsman',
      'pass_count': 5,
      'scoring_style': 'match_play',
      'max_dial_in_ms': 200,
      'status': 'active',
    });
    expect(t.scoringStyle, TournamentScoringStyle.matchPlay);
    expect(t.scoringStyle.shortLabel, 'MATCH PLAY');
    expect(t.maxDialInMs, 200);

    expect(
      TournamentScoringStyle.fromApi('best_of_n'),
      TournamentScoringStyle.bestOfN,
    );
    expect(
      TournamentScoringStyle.fromApi('consistency'),
      TournamentScoringStyle.consistency,
    );

    final session = TournamentSession.fromJson(<String, dynamic>{
      'session_id': 12,
      'tournament_id': 88,
      'entry_id': 5,
      'account_id': 58,
      'passes_completed': 5,
      'green_count': 5,
      'best_green_ms': 8,
      'spread_ms': 14,
      'avg_scored_ms': 15.2,
      'status': 'completed',
    });
    expect(session.spreadMs, 14);
    expect(session.formattedSpread, '.014');

    final match = TournamentMatch.fromJson(<String, dynamic>{
      'match_id': 21,
      'tournament_id': 88,
      'round_id': 4,
      'round_number': 2,
      'match_number': 1,
      'status': 'completed',
      'winner_entry_id': 5,
      'win_reason': 'match_play',
      'entry1_pass_wins': 3,
      'entry2_pass_wins': 1,
      'pass_ties': 1,
      'scores_revealed': true,
      'side1': <String, dynamic>{
        'entry_id': 5,
        'account_id': 58,
        'display_name': 'Cory',
        'status': 'completed',
      },
      'side2': <String, dynamic>{
        'entry_id': 6,
        'account_id': 237,
        'display_name': 'Matt',
        'status': 'completed',
      },
    });
    expect(match.matchPlayScoreLabel, '3 - 1 (1 T)');
    expect(match.winReasonLabel, 'MATCH PLAY 3 - 1 (1 T)');
  });
}
