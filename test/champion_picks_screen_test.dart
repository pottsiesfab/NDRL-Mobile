import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ndrl/models/champion_picks_models.dart';
import 'package:ndrl/screens/fantasy/fantasy_champion_picks_screen.dart';
import 'package:ndrl/services/auth_service.dart';
import 'package:ndrl/services/champion_picks_service.dart';
import 'package:ndrl/services/device_service.dart';

class _FakeAuthService extends AuthService {
  _FakeAuthService({required this.fakeSignedIn})
    : super(deviceService: DeviceService());

  final bool fakeSignedIn;

  @override
  bool get signedIn => fakeSignedIn;

  @override
  bool get loading => false;
}

class _FakeChampionPicksService extends NdrlChampionPicksService {
  _FakeChampionPicksService({
    required this.contestList,
    required this.optionsData,
    required this.leaderboardData,
    this.entryDetail,
  });

  final List<ChampionContest> contestList;
  final ChampionContestOptions optionsData;
  final ChampionLeaderboardData leaderboardData;
  final ChampionEntry? entryDetail;

  List<ChampionPickDraft>? lastSavedPicks;

  @override
  Future<List<ChampionContest>> contests({AuthService? authService}) async =>
      contestList;

  @override
  Future<ChampionContestOptions> contestOptions({
    required int contestId,
    AuthService? authService,
  }) async => optionsData;

  @override
  Future<ChampionEntry> saveEntry({
    required AuthService authService,
    required int contestId,
    required List<ChampionPickDraft> picks,
  }) async {
    lastSavedPicks = picks;
    return ChampionEntry(
      entryId: 99,
      contestId: contestId,
      memberAccountId: 7,
      displayName: 'Test User',
      isMe: true,
      submittedAtIso: '2026-12-18T15:00:00-05:00',
      updatedAtIso: '2026-12-18T15:00:00-05:00',
      source: 'mobile',
      correctCount: 0,
      totalClasses: picks.length,
      rankInContest: null,
      picks: [
        for (int i = 0; i < picks.length; i++)
          ChampionPick(
            pickId: i + 1,
            portalClassId: picks[i].portalClassId,
            classCode: '',
            className: 'Class ${picks[i].portalClassId}',
            pickType: picks[i].pickType,
            portalMemberId: picks[i].portalMemberId,
            driverName: picks[i].displayLabel,
            writeInText: picks[i].isWriteIn ? picks[i].writeInText.trim() : null,
            resolvedMemberId: null,
            isCorrect: null,
          ),
      ],
    );
  }

  @override
  Future<ChampionLeaderboardData> leaderboard({
    required int contestId,
    AuthService? authService,
    String query = '',
    int limit = 100,
    int offset = 0,
  }) async => leaderboardData;

  @override
  Future<ChampionEntry> entryView({
    required int contestId,
    required int entryId,
    AuthService? authService,
  }) async => entryDetail!;
}

ChampionContest _openContest({bool locked = false}) => ChampionContest(
  contestId: 1,
  targetYear: 2027,
  name: '2027 Class Champion Picks',
  description: 'Pick next year champions',
  status: locked ? 'locked' : 'open',
  effectiveStatus: locked ? 'locked' : 'open',
  isBeforeOpen: false,
  isPastCutoff: locked,
  isLocked: locked,
  isScored: false,
  canSubmit: !locked,
  canViewOthers: locked,
  openAtIso: null,
  cutoffAtIso: '2027-04-01T23:59:59-04:00',
  timezone: 'America/Kentucky/Louisville',
  classCount: 2,
  entryCount: 3,
  resultsCount: 0,
  hasSubmitted: false,
  myEntryId: null,
  myCorrectCount: null,
  myRank: null,
);

void main() {
  testWidgets('signed-out user sees Sign In prompt and cannot submit', (
    tester,
  ) async {
    final contest = _openContest();
    final service = _FakeChampionPicksService(
      contestList: [contest],
      optionsData: ChampionContestOptions(
        signedIn: false,
        contest: contest,
        classes: const [
          ChampionContestClass(
            portalClassId: 1,
            classCode: 'PS',
            className: 'Pro Super Stock',
            displayOrder: 10,
          ),
        ],
        driversByClass: const {1: []},
        results: const [],
        myEntry: null,
      ),
      leaderboardData: ChampionLeaderboardData(
        contest: contest,
        revealed: false,
        totalEntries: 3,
        results: const [],
        entries: const [],
        popularity: const [],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: NdrlFantasyChampionPicksScreen(
          authService: _FakeAuthService(fakeSignedIn: false),
          service: service,
          showSponsorAd: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sign In Required'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(find.text('Submit Champion Picks'), findsNothing);
  });

  testWidgets('requires all classes before submit and supports write-in picks', (
    tester,
  ) async {
    final contest = _openContest();
    final service = _FakeChampionPicksService(
      contestList: [contest],
      optionsData: ChampionContestOptions(
        signedIn: true,
        contest: contest,
        classes: const [
          ChampionContestClass(
            portalClassId: 1,
            classCode: 'PS',
            className: 'Pro Super Stock',
            displayOrder: 10,
          ),
          ChampionContestClass(
            portalClassId: 2,
            classCode: 'PG',
            className: 'Pro Gas',
            displayOrder: 20,
          ),
        ],
        driversByClass: const {
          1: [
            ChampionEligibleDriver(
              portalMemberId: 101,
              portalClassId: 1,
              displayName: 'Alice Racer',
              carNumbers: '65',
              lastYearInClass: 2026,
              seasonsInClass: 3,
            ),
          ],
          2: [],
        },
        results: const [],
        myEntry: null,
      ),
      leaderboardData: ChampionLeaderboardData(
        contest: contest,
        revealed: false,
        totalEntries: 3,
        results: const [],
        entries: const [],
        popularity: const [],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: NdrlFantasyChampionPicksScreen(
          authService: _FakeAuthService(fakeSignedIn: true),
          service: service,
          showSponsorAd: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('0 of 2 classes selected'), findsOneWidget);

    // Submit button must be disabled until all classes are picked
    FilledButton submitBtn = tester.widget(
      find.widgetWithText(FilledButton, 'Submit Champion Picks'),
    );
    expect(submitBtn.onPressed, isNull);

    // Pick registered driver for class 1
    await tester.tap(find.text('Pro Super Stock'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Alice Racer'));
    await tester.pumpAndSettle();

    expect(find.text('1 of 2 classes selected'), findsOneWidget);
    submitBtn = tester.widget(
      find.widgetWithText(FilledButton, 'Submit Champion Picks'),
    );
    expect(submitBtn.onPressed, isNull);

    // Pick write-in driver for class 2
    await tester.tap(find.text('Pro Gas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Write-In'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'New Rookie');
    await tester.tap(find.text('Use Write-In Driver'));
    await tester.pumpAndSettle();

    expect(find.text('2 of 2 classes selected'), findsOneWidget);

    // Now submit should be enabled — scroll down so the button is inside the 800x600 test viewport
    await tester.drag(find.byType(ListView).first, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Submit Champion Picks'));
    await tester.pumpAndSettle();

    // Confirm dialog
    await tester.tap(find.text('Submit Picks'));
    await tester.pumpAndSettle();

    expect(service.lastSavedPicks, isNotNull);
    expect(service.lastSavedPicks!.length, 2);
    expect(service.lastSavedPicks![0].pickType, 'registered');
    expect(service.lastSavedPicks![0].portalMemberId, 101);
    expect(service.lastSavedPicks![1].pickType, 'write_in');
    expect(service.lastSavedPicks![1].writeInText, 'New Rookie');
    expect(find.text('Your Champion Picks have been saved!'), findsOneWidget);
  });

  testWidgets('locked contest reveals leaderboard and participant ballot', (
    tester,
  ) async {
    final contest = _openContest(locked: true);
    final service = _FakeChampionPicksService(
      contestList: [contest],
      optionsData: ChampionContestOptions(
        signedIn: true,
        contest: contest,
        classes: const [
          ChampionContestClass(
            portalClassId: 1,
            classCode: 'PS',
            className: 'Pro Super Stock',
            displayOrder: 10,
          ),
        ],
        driversByClass: const {1: []},
        results: const [
          ChampionResult(
            portalClassId: 1,
            portalMemberId: 101,
            championName: 'Alice Racer',
            source: 'standings_sync',
          ),
        ],
        myEntry: null,
      ),
      leaderboardData: ChampionLeaderboardData(
        contest: contest,
        revealed: true,
        totalEntries: 1,
        results: const [
          ChampionResult(
            portalClassId: 1,
            portalMemberId: 101,
            championName: 'Alice Racer',
            source: 'standings_sync',
          ),
        ],
        entries: const [
          ChampionLeaderboardRow(
            entryId: 55,
            memberAccountId: 12,
            displayName: 'Speedy Sam',
            isMe: false,
            updatedAtIso: '2027-03-20T12:00:00-04:00',
            correctCount: 1,
            totalClasses: 1,
            rankInContest: 1,
          ),
        ],
        popularity: const [],
      ),
      entryDetail: const ChampionEntry(
        entryId: 55,
        contestId: 1,
        memberAccountId: 12,
        displayName: 'Speedy Sam',
        isMe: false,
        submittedAtIso: '2027-03-20T12:00:00-04:00',
        updatedAtIso: '2027-03-20T12:00:00-04:00',
        source: 'web',
        correctCount: 1,
        totalClasses: 1,
        rankInContest: 1,
        picks: [
          ChampionPick(
            pickId: 1,
            portalClassId: 1,
            classCode: 'PS',
            className: 'Pro Super Stock',
            pickType: 'registered',
            portalMemberId: 101,
            driverName: 'Alice Racer',
            writeInText: null,
            resolvedMemberId: null,
            isCorrect: true,
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark(useMaterial3: true),
        home: NdrlFantasyChampionPicksScreen(
          authService: _FakeAuthService(fakeSignedIn: true),
          service: service,
          showSponsorAd: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('LOCKED'), findsOneWidget);
    expect(find.text('Submit Champion Picks'), findsNothing);

    await tester.tap(find.text('Leaderboard'));
    await tester.pumpAndSettle();

    expect(find.text('Speedy Sam'), findsOneWidget);
    await tester.tap(find.text('Speedy Sam'));
    await tester.pumpAndSettle();

    expect(find.text('Alice Racer'), findsOneWidget);
    expect(find.text('Champion: Alice Racer'), findsOneWidget);
  });
}
