import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/practice_tree/live_h2h_api_service.dart';
import '../features/practice_tree/live_h2h_models.dart';
import '../features/practice_tree/tree_models.dart';
import '../services/auth_service.dart';
import '../widgets/sponsor_ad_widget.dart';
import 'live_h2h_match_screen.dart';

class LiveH2hLobbyScreen extends StatefulWidget {
  const LiveH2hLobbyScreen({
    super.key,
    required this.authService,
    this.initialMode = TreeMode.sportsman,
  });

  final AuthService authService;
  final TreeMode initialMode;

  @override
  State<LiveH2hLobbyScreen> createState() => _LiveH2hLobbyScreenState();
}

class _LiveH2hLobbyScreenState extends State<LiveH2hLobbyScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);
  static const Color _red = Color(0xFFB91C1C);
  static const Color _green = Color(0xFF16A34A);
  static const Color _amber = Color(0xFFF59E0B);

  late final LiveH2hApiService _api = LiveH2hApiService(
    authService: widget.authService,
  );
  late final TabController _tabController = TabController(
    length: 3,
    vsync: this,
  );

  Timer? _heartbeatTimer;
  bool _heartbeatInFlight = false;
  bool _inMatchScreen = false;
  bool _appForeground = true;
  bool _busyAction = false;

  late TreeMode _preferredMode = widget.initialMode;
  int _seriesBestOf = 1; // 1 = Single Pass, 3 = Best of 3, 5 = Best of 5
  String _recordsFilter = 'all'; // 'all' | 'sportsman' | 'pro'
  String _rankingsFilter = 'all';

  LiveLobbySnapshot? _lobby;
  LiveMyRecordsSnapshot? _records;
  bool _loadingLobby = true;
  bool _loadingRecords = true;
  String? _lobbyError;
  String? _recordsError;
  int? _lastNotifiedChallengeRoomId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _tabController.addListener(_onTabChanged);
    unawaited(_heartbeat());
    unawaited(_loadRecords());
    _startPolling();
  }

  void _onTabChanged() {
    if (!mounted) return;
    if (_tabController.index == 1 || _tabController.index == 2) {
      unawaited(_loadRecords());
    }
    setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (_appForeground == fg) return;
    _appForeground = fg;
    if (fg && !_inMatchScreen) {
      unawaited(_heartbeat());
      _startPolling();
    } else if (!fg) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
    }
  }

  void _startPolling() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_appForeground && !_inMatchScreen) {
        unawaited(_heartbeat());
      }
    });
  }

  Future<void> _heartbeat() async {
    if (_heartbeatInFlight || _inMatchScreen || !mounted) return;
    _heartbeatInFlight = true;
    try {
      final snap = await _api.lobbyHeartbeat(preferredMode: _preferredMode);
      if (!mounted) return;

      final incRoomId = snap.incomingChallenge?.roomId;
      if (incRoomId != null && incRoomId != _lastNotifiedChallengeRoomId) {
        _lastNotifiedChallengeRoomId = incRoomId;
        unawaited(HapticFeedback.mediumImpact());
      } else if (incRoomId == null) {
        _lastNotifiedChallengeRoomId = null;
      }

      setState(() {
        _lobby = snap;
        _loadingLobby = false;
        _lobbyError = null;
      });

      if (snap.activeRoomId != null && !_inMatchScreen) {
        unawaited(_enterMatchRoom(snap.activeRoomId!));
      }
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingLobby = false;
        _lobbyError = e.message;
      });
    } finally {
      _heartbeatInFlight = false;
    }
  }

  Future<void> _loadRecords() async {
    try {
      final rec = await _api.fetchMyRecords(mode: _rankingsFilter);
      if (!mounted) return;
      setState(() {
        _records = rec;
        _loadingRecords = false;
        _recordsError = null;
      });
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingRecords = false;
        _recordsError = e.message;
      });
    }
  }

  Future<void> _enterMatchRoom(
    int roomId, {
    LiveRoomSnapshot? initialRoom,
  }) async {
    if (_inMatchScreen || !mounted) return;
    _inMatchScreen = true;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;

    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => LiveH2hMatchScreen(
          authService: widget.authService,
          roomId: roomId,
          initialRoom: initialRoom,
        ),
      ),
    );

    _inMatchScreen = false;
    if (!mounted) return;
    unawaited(_heartbeat());
    unawaited(_loadRecords());
    _startPolling();
  }

  Future<void> _challengeRacer(LiveLobbyRacer target) async {
    if (_busyAction) return;
    setState(() => _busyAction = true);
    try {
      await _api.challengeSend(
        targetAccountId: target.accountId,
        treeMode: _preferredMode,
        seriesBestOf: _seriesBestOf,
      );
      if (!mounted) return;
      unawaited(_heartbeat());
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _respondChallenge(int roomId, bool accept) async {
    if (_busyAction) return;
    setState(() => _busyAction = true);
    try {
      final room = await _api.challengeRespond(roomId: roomId, accept: accept);
      if (!mounted) return;
      if (accept && room != null) {
        await _enterMatchRoom(room.roomId, initialRoom: room);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Challenge declined. Back in the Waiting Room.'),
          ),
        );
        unawaited(_heartbeat());
      }
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
      unawaited(_heartbeat());
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  Future<void> _cancelOutgoingChallenge(int roomId) async {
    if (_busyAction) return;
    setState(() => _busyAction = true);
    try {
      await _api.challengeCancel(roomId: roomId);
      if (!mounted) return;
      unawaited(_heartbeat());
    } on LiveH2hApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message)),
      );
    } finally {
      if (mounted) setState(() => _busyAction = false);
    }
  }

  @override
  void dispose() {
    _heartbeatTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _tabController
      ..removeListener(_onTabChanged)
      ..dispose();
    unawaited(_api.lobbyLeave().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lobby = _lobby;
    final hasActiveChallenge =
        lobby?.incomingChallenge != null || lobby?.outgoingChallenge != null;
    final adActiveBase = !_inMatchScreen && !hasActiveChallenge;

    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: const Text(
          'LIVE STAGING LANES',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              unawaited(_heartbeat());
              unawaited(_loadRecords());
            },
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: _gold,
          labelColor: _gold,
          unselectedLabelColor: Colors.white60,
          labelStyle: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 12,
            letterSpacing: 0.6,
          ),
          tabs: [
            Tab(
              text: lobby == null
                  ? 'WAITING ROOM'
                  : 'WAITING (${lobby.waitingRacers.length})',
            ),
            const Tab(text: 'MY RECORDS'),
            const Tab(text: 'RANKINGS'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildWaitingRoomTab(
            lobby,
            adActive: adActiveBase && _tabController.index == 0,
          ),
          _buildMyRecordsTab(
            adActive: adActiveBase && _tabController.index == 1,
          ),
          _buildRankingsTab(),
        ],
      ),
    );
  }

  Widget _buildWaitingRoomTab(
    LiveLobbySnapshot? lobby, {
    required bool adActive,
  }) {
    final meStats = lobby?.myOverallStats;
    final incoming = lobby?.incomingChallenge;
    final outgoing = lobby?.outgoingChallenge;
    final hasActiveChallenge = incoming != null || outgoing != null;
    final racers = lobby?.waitingRacers ?? const <LiveLobbyRacer>[];

    return RefreshIndicator(
      color: _gold,
      onRefresh: _heartbeat,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          // My Live Status & Mode Selector Card
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: _green,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        lobby?.myDisplayName ?? 'Connecting to Staging Lanes...',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    if (meStats != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _bg,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: _gold.withValues(alpha: 0.5)),
                        ),
                        child: Text(
                          '${meStats.recordLabel}  ·  ${meStats.streakLabel}',
                          style: const TextStyle(
                            color: _gold,
                            fontWeight: FontWeight.w800,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'YOUR TREE MODE FOR CHALLENGES',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                SegmentedButton<TreeMode>(
                  segments: const [
                    ButtonSegment<TreeMode>(
                      value: TreeMode.sportsman,
                      label: Text('SPORTSMAN (.500)'),
                    ),
                    ButtonSegment<TreeMode>(
                      value: TreeMode.pro,
                      label: Text('PRO (.400)'),
                    ),
                  ],
                  selected: <TreeMode>{_preferredMode},
                  onSelectionChanged: (sel) {
                    if (sel.isEmpty) return;
                    setState(() => _preferredMode = sel.first);
                    unawaited(_heartbeat());
                  },
                ),
                const SizedBox(height: 10),
                const Text(
                  'MATCH SERIES FORMAT',
                  style: TextStyle(
                    color: Colors.white54,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
                const SizedBox(height: 6),
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment<int>(value: 1, label: Text('1 PASS')),
                    ButtonSegment<int>(value: 3, label: Text('BEST OF 3')),
                    ButtonSegment<int>(value: 5, label: Text('BEST OF 5')),
                  ],
                  selected: <int>{_seriesBestOf},
                  onSelectionChanged: (sel) {
                    if (sel.isEmpty) return;
                    setState(() => _seriesBestOf = sel.first);
                  },
                ),
                const SizedBox(height: 8),
                const Text(
                  'Wait here to be challenged, or tap CHALLENGE on any racer below. Both phones drop the tree locally once staged — 15s shot clock to stage!',
                  style: TextStyle(color: Colors.white60, fontSize: 12, height: 1.3),
                ),
              ],
            ),
          ),

          if (_lobbyError != null) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _red.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _red.withValues(alpha: 0.6)),
              ),
              child: Text(
                _lobbyError!,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          ],

          // INCOMING CHALLENGE BANNER
          if (incoming != null) ...[
            const SizedBox(height: 14),
            _buildIncomingChallengeCard(incoming),
          ],

          // OUTGOING CHALLENGE BANNER
          if (outgoing != null) ...[
            const SizedBox(height: 14),
            _buildOutgoingChallengeCard(outgoing),
          ],

          const SizedBox(height: 16),
          Row(
            children: [
              const Text(
                'RACERS IN STAGING LANES',
                style: TextStyle(
                  color: _gold,
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.0,
                ),
              ),
              const Spacer(),
              Text(
                '${racers.length} online',
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (_loadingLobby)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator(color: _gold)),
            )
          else if (racers.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white12),
              ),
              child: const Column(
                children: [
                  Icon(Icons.hourglass_top_rounded, color: _gold, size: 38),
                  SizedBox(height: 10),
                  Text(
                    'Waiting for Another Racer...',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: 6),
                  Text(
                    'Stay on this screen — you appear live to other NDRL members who open Staging Lanes. When someone challenges you, a Confirm / Deny prompt pops right here.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white60,
                      fontSize: 12.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            )
          else
            for (final r in racers) _buildWaitingRacerCard(r, hasActiveChallenge),

          const SizedBox(height: 18),
          NdrlSponsorAdWidget(
            placement: 'practice_tree',
            isActive: adActive,
            heading: 'STAGING LANES PARTNER',
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildIncomingChallengeCard(LiveChallengeSummary challenge) {
    final h2h = challenge.h2hRecord;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _gold, width: 2),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(Icons.flash_on, color: _gold, size: 22),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'INCOMING LIVE CHALLENGE!',
                  style: TextStyle(
                    color: _gold,
                    fontWeight: FontWeight.w900,
                    fontSize: 13,
                    letterSpacing: 0.9,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _amber.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '${challenge.secondsRemaining}s',
                  style: const TextStyle(
                    color: _amber,
                    fontWeight: FontWeight.w900,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            challenge.otherDisplayName,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 20,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${challenge.treeMode.label}  ·  ${challenge.seriesLabel}  ·  H2H: ${h2h.totalRounds > 0 ? h2h.recordLabel : 'First Matchup'}',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _busyAction
                      ? null
                      : () => _respondChallenge(challenge.roomId, true),
                  icon: const Icon(Icons.check_circle_outline),
                  label: const Text(
                    'CONFIRM RACE',
                    style: TextStyle(fontWeight: FontWeight.w900),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _green,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _busyAction
                      ? null
                      : () => _respondChallenge(challenge.roomId, false),
                  icon: const Icon(Icons.close),
                  label: const Text(
                    'DENY',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOutgoingChallengeCard(LiveChallengeSummary challenge) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: _amber, width: 1.5),
      ),
      child: Row(
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: _amber),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Waiting for ${challenge.otherDisplayName}...',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${challenge.treeMode.label}  ·  ${challenge.seriesLabel}  ·  ${challenge.secondsRemaining}s remaining',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _busyAction
                ? null
                : () => _cancelOutgoingChallenge(challenge.roomId),
            child: const Text(
              'CANCEL',
              style: TextStyle(
                color: Colors.redAccent,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWaitingRacerCard(LiveLobbyRacer racer, bool disableChallenge) {
    final canChallenge = racer.isWaiting && !disableChallenge && !_busyAction;
    final h2h = racer.h2hRecord;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        racer.displayName,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: _bg,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Colors.white12),
                      ),
                      child: Text(
                        racer.preferredMode == TreeMode.pro ? 'PRO' : 'SPT',
                        style: const TextStyle(
                          color: _gold,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  'Overall: ${racer.overallLabel}'
                  '${h2h.totalRounds > 0 ? '  ·  H2H vs You: ${h2h.recordLabel}' : '  ·  No H2H yet'}',
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
                if (!racer.isWaiting) ...[
                  const SizedBox(height: 3),
                  Text(
                    racer.status == 'in_match'
                        ? 'Currently racing in a match'
                        : 'Pending another challenge',
                    style: const TextStyle(color: _amber, fontSize: 11.5),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: canChallenge ? () => _challengeRacer(racer) : null,
            style: ElevatedButton.styleFrom(
              backgroundColor: _gold,
              foregroundColor: Colors.black,
              disabledBackgroundColor: Colors.white12,
              disabledForegroundColor: Colors.white38,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            child: Text(
              racer.isWaiting ? 'RACE' : 'BUSY',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMyRecordsTab({required bool adActive}) {
    if (_loadingRecords) {
      return const Center(child: CircularProgressIndicator(color: _gold));
    }
    if (_recordsError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(_recordsError!, style: const TextStyle(color: Colors.orangeAccent)),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _loadRecords,
                icon: const Icon(Icons.refresh),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final rec = _records;
    if (rec == null) return const SizedBox.shrink();

    final stats = switch (_recordsFilter) {
      'sportsman' => rec.overallSportsman,
      'pro' => rec.overallPro,
      _ => rec.overallAll,
    };

    return RefreshIndicator(
      color: _gold,
      onRefresh: _loadRecords,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment<String>(value: 'all', label: Text('ALL')),
              ButtonSegment<String>(value: 'sportsman', label: Text('SPORTSMAN')),
              ButtonSegment<String>(value: 'pro', label: Text('PRO')),
            ],
            selected: <String>{_recordsFilter},
            onSelectionChanged: (sel) {
              if (sel.isNotEmpty) setState(() => _recordsFilter = sel.first);
            },
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white12),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    _statBox('W - L - T', stats.recordLabel, _gold),
                    const SizedBox(width: 10),
                    _statBox(
                      'WIN %',
                      '${stats.winPct.toStringAsFixed(1)}%',
                      _green,
                    ),
                    const SizedBox(width: 10),
                    _statBox('STREAK', stats.streakLabel, Colors.white),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    _statBox(
                      'BEST GREEN',
                      stats.bestGreenMs == null
                          ? '--'
                          : PracticeRunResult.formatDragSeconds(
                              stats.bestGreenMs!,
                            ),
                      _green,
                    ),
                    const SizedBox(width: 10),
                    _statBox(
                      'AVG GREEN',
                      stats.avgGreenMs == null
                          ? '--'
                          : PracticeRunResult.formatDragSeconds(
                              stats.avgGreenMs!.round(),
                            ),
                      Colors.white,
                    ),
                    const SizedBox(width: 10),
                    _statBox(
                      'BEST STREAK',
                      stats.bestWinStreak > 0 ? 'W${stats.bestWinStreak}' : '--',
                      _gold,
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 18),
          const Text(
            'HEAD-TO-HEAD RIVALRIES',
            style: TextStyle(
              color: _gold,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          if (rec.rivalries.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'No Head-to-Head matchups recorded yet. Challenge a racer in Staging Lanes!',
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
            )
          else
            for (final riv in rec.rivalries)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            riv.opponentDisplayName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            '${riv.totalRounds} total ${riv.totalRounds == 1 ? 'pass' : 'passes'}',
                            style: const TextStyle(
                              color: Colors.white54,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      riv.recordLabel,
                      style: TextStyle(
                        color: riv.myWins > riv.opponentWins
                            ? _green
                            : (riv.myWins < riv.opponentWins ? _red : _gold),
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
              ),

          const SizedBox(height: 18),
          const Text(
            'RECENT LIVE PASSES',
            style: TextStyle(
              color: _gold,
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 8),
          if (rec.recentRounds.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Completed grudge passes will appear here.',
                style: TextStyle(color: Colors.white60, fontSize: 13),
              ),
            )
          else
            for (final rd in rec.recentRounds) _buildRecentRoundRow(rd),

          const SizedBox(height: 16),
          NdrlSponsorAdWidget(
            placement: 'practice_tree',
            isActive: adActive,
            heading: 'PRACTICE TREE PARTNER',
          ),
        ],
      ),
    );
  }

  Widget _buildRecentRoundRow(LiveRecentRound rd) {
    final badgeColor = switch (rd.outcome) {
      'win' => _green,
      'loss' => _red,
      _ => _amber,
    };
    final myRt = rd.myRtMs == null
        ? (rd.winReason == 'stage_timeout' ? 'STAGED' : '--')
        : PracticeRunResult.formatDragSeconds(rd.myRtMs!);
    final oppRt = rd.opponentRtMs == null
        ? (rd.winReason == 'stage_timeout' ? 'FOUL 15s' : '--')
        : PracticeRunResult.formatDragSeconds(rd.opponentRtMs!);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(vertical: 4),
            decoration: BoxDecoration(
              color: badgeColor.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              rd.outcome.toUpperCase(),
              style: TextStyle(
                color: badgeColor,
                fontWeight: FontWeight.w900,
                fontSize: 11,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'vs ${rd.opponentDisplayName}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
                Text(
                  '${rd.treeMode == TreeMode.pro ? 'Pro' : 'Sportsman'}  ·  You $myRt vs $oppRt',
                  style: const TextStyle(color: Colors.white60, fontSize: 11.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRankingsTab() {
    if (_loadingRecords) {
      return const Center(child: CircularProgressIndicator(color: _gold));
    }
    final list = _records?.rankings ?? const <LiveOverallStats>[];
    return RefreshIndicator(
      color: _gold,
      onRefresh: _loadRecords,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment<String>(value: 'all', label: Text('ALL')),
              ButtonSegment<String>(value: 'sportsman', label: Text('SPORTSMAN')),
              ButtonSegment<String>(value: 'pro', label: Text('PRO')),
            ],
            selected: <String>{_rankingsFilter},
            onSelectionChanged: (sel) {
              if (sel.isEmpty) return;
              setState(() => _rankingsFilter = sel.first);
              unawaited(_loadRecords());
            },
          ),
          const SizedBox(height: 12),
          if (list.isEmpty)
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: _surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'No Live Head-to-Head rankings yet for this mode.',
                style: TextStyle(color: Colors.white60),
              ),
            )
          else
            for (final item in list)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: (item.rank ?? 99) == 1
                        ? _gold.withValues(alpha: 0.7)
                        : Colors.white12,
                  ),
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 34,
                      child: Text(
                        '#${item.rank ?? '-'}',
                        style: TextStyle(
                          color: (item.rank ?? 99) <= 3 ? _gold : Colors.white60,
                          fontWeight: FontWeight.w900,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.displayName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          Text(
                            'Win ${item.winPct.toStringAsFixed(0)}%  ·  Best Green: ${item.bestGreenMs == null ? '--' : PracticeRunResult.formatDragSeconds(item.bestGreenMs!)}  ·  Streak: ${item.streakLabel}',
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      item.recordLabel,
                      style: const TextStyle(
                        color: _gold,
                        fontWeight: FontWeight.w900,
                        fontSize: 15,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  Widget _statBox(String label, String value, Color valueColor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: _bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white10),
        ),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(
                color: Colors.white54,
                fontSize: 10,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.6,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              value,
              style: TextStyle(
                color: valueColor,
                fontSize: 16,
                fontWeight: FontWeight.w900,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
