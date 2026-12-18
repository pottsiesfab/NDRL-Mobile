import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';

import '../services/auth_service.dart';
import '../services/device_service.dart';
import '../services/official_access_service.dart';
import '../services/season_context_service.dart';
import '../widgets/practice_tree_sponsor_splash.dart';
import '../widgets/push_permission_banner.dart';
import '../widgets/sponsor_ad_widget.dart';
import 'about_ndrl_screen.dart';
import 'account_screen.dart';
import 'alerts_screen.dart';
import 'bounty_board_screen.dart';
import 'diagnostics_screen.dart';
import 'events_screen.dart';
import 'fantasy/fantasy_hub_screen.dart';
import 'members_screen.dart';
import 'my_tech_cards_screen.dart';
import 'news_screen.dart';
import 'notification_settings_screen.dart';
import 'officials_dashboard_screen.dart';
import 'pit_tools/pit_tools_hub_screen.dart';
import 'rules_screen.dart';
import 'season_points_screen.dart';
import 'sponsors_screen.dart';
import 'staging_screen.dart';
import 'practice_tree_screen.dart';
import 'practice_tree_tournaments_screen.dart';
import 'tournament_detail_screen.dart';

const ndrlBackground = Color(0xFF111111);
const ndrlSurface = Color(0xFF242428);
const ndrlRed = Color(0xFFB91C1C);
const ndrlGold = Color(0xFFD1AC67);

class NdrlAppShell extends StatefulWidget {
  const NdrlAppShell({
    super.key,
    required this.authService,
    required this.deviceService,
  });

  final AuthService authService;
  final DeviceService deviceService;

  @override
  State<NdrlAppShell> createState() => _NdrlAppShellState();
}

class _NdrlAppShellState extends State<NdrlAppShell> {
  int _selectedIndex = 0;
  static const int _alertsIndex = 3;
  static const int _stagingIndex = 5;

  late final OfficialAccessService _officials;
  final _seasonContext = SeasonContextService();
  Timer? _contextTimer;
  bool _contextRequestInProgress = false;
  bool _appInForeground = true;
  int? _liveStagingEventId;

  StreamSubscription<RemoteMessage>? _openedAppSub;
  StreamSubscription<RemoteMessage>? _foregroundMsgSub;
  String? _lastHandledMessageId;

  @override
  void initState() {
    super.initState();
    _officials = OfficialAccessService(widget.authService);
    WidgetsBinding.instance.addObserver(_officialsLifecycle);
    _refreshContext();
    _contextTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (_appInForeground) _refreshContext();
    });
    _setupPushRouting();
    unawaited(PracticeTreeSplashCoordinator.prefetch());
  }

  void _setupPushRouting() {
    if (Firebase.apps.isEmpty) return;

    // 1. App was in background and user tapped the OS notification banner.
    _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen((message) {
      unawaited(_routeFromNotification(message));
    });

    // 2. App was terminated and cold-launched via notification tap.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(() async {
        final initial = await FirebaseMessaging.instance.getInitialMessage();
        if (initial != null && mounted) {
          await _routeFromNotification(initial);
        }
      }());
    });

    // 3. App is open in foreground: show an actionable in-app banner.
    _foregroundMsgSub = FirebaseMessaging.onMessage.listen((message) {
      if (!mounted) return;
      final title = message.notification?.title ?? 'New NDRL Alert';
      final body = message.notification?.body ?? '';
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            backgroundColor: ndrlSurface,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 5),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: ndrlGold,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                if (body.isNotEmpty)
                  Text(
                    body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white),
                  ),
              ],
            ),
            action: SnackBarAction(
              label: 'VIEW',
              textColor: ndrlGold,
              onPressed: () => unawaited(_routeFromNotification(message)),
            ),
          ),
        );
    });
  }

  Future<void> _routeFromNotification(RemoteMessage message) async {
    if (!mounted) return;

    // Deduplicate in case both initialMessage and stream fire for the same tap.
    final dedupeKey =
        message.messageId ?? message.data['message_id']?.toString();
    if (dedupeKey != null && dedupeKey == _lastHandledMessageId) return;
    _lastHandledMessageId = dedupeKey;

    // Close any pushed sub-screens (e.g., Settings, Diagnostics, Rules) first.
    Navigator.of(context).popUntil((route) => route.isFirst);

    final data = message.data;
    final kind = data['kind']?.toString().toLowerCase() ?? '';
    final msgType = data['ndrl_message_type']?.toString().toLowerCase() ?? '';

    if (kind == 'news' || msgType == 'news') {
      _openFeature('NDRL News');
      return;
    }

    if (kind == 'practice_tree_tournament' || msgType == 'tournament') {
      final tid = int.tryParse(data['tournament_id']?.toString() ?? '');
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => (tid != null && tid > 0)
              ? TournamentDetailScreen(
                  tournamentId: tid,
                  authService: widget.authService,
                )
              : PracticeTreeTournamentsScreen(authService: widget.authService),
        ),
      );
      return;
    }

    if (msgType == 'staging') {
      // Ensure live staging context is loaded (important on cold launch).
      if (_liveStagingEventId == null) {
        await _refreshContext();
      }
      if (!mounted) return;
      if (_liveStagingEventId != null) {
        setState(() => _selectedIndex = _stagingIndex);
        return;
      }
    }

    // Default for general race control alerts, weather/schedule updates, or fallback.
    setState(() => _selectedIndex = _alertsIndex);
  }

  late final WidgetsBindingObserver _officialsLifecycle = _OfficialLifecycle(
    onResume: () {
      if (mounted) {
        _appInForeground = true;
        _officials.refresh();
        _refreshContext();
        unawaited(widget.deviceService.refreshPermissionStatus());
      }
    },
    onBackground: () => _appInForeground = false,
  );

  @override
  void dispose() {
    _openedAppSub?.cancel();
    _foregroundMsgSub?.cancel();
    _contextTimer?.cancel();
    WidgetsBinding.instance.removeObserver(_officialsLifecycle);
    _officials.dispose();
    _seasonContext.dispose();
    super.dispose();
  }

  Future<void> _refreshContext() async {
    if (_contextRequestInProgress) return;
    _contextRequestInProgress = true;
    int? activeEventId;
    try {
      final context = await _seasonContext.load();
      final data = context.payload;
      final staging = data['staging'];
      if (staging is Map<String, dynamic> && staging['active'] == true) {
        final id = staging['event_id'];
        if (id is int && id > 0) activeEventId = id;
      }
    } catch (_) {
      // Fail closed: never advertise an unconfirmed live race.
    } finally {
      _contextRequestInProgress = false;
      if (mounted && _liveStagingEventId != activeEventId) {
        setState(() => _liveStagingEventId = activeEventId);
      }
    }
  }

  void _openOfficials() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NdrlOfficialsDashboardScreen(officials: _officials),
      ),
    );
  }

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.home_outlined),
      selectedIcon: Icon(Icons.home),
      label: 'Home',
    ),
    NavigationDestination(
      icon: Icon(Icons.garage_outlined),
      selectedIcon: Icon(Icons.garage),
      label: 'My Garage',
    ),
    NavigationDestination(
      icon: Icon(Icons.event_outlined),
      selectedIcon: Icon(Icons.event),
      label: 'Events',
    ),
    NavigationDestination(
      icon: Icon(Icons.notifications_outlined),
      selectedIcon: Icon(Icons.notifications),
      label: 'Alerts',
    ),
    NavigationDestination(icon: Icon(Icons.menu), label: 'More'),
  ];

  void _openStaging() {
    if (_liveStagingEventId == null) return;
    setState(() => _selectedIndex = _stagingIndex);
  }

  void _closeStaging() {
    setState(() => _selectedIndex = 0);
  }

  void _openFeature(String title) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => title == 'Practice Tree'
            ? PracticeTreeScreen(authService: widget.authService)
            : title == 'Pit Tools & Logbook'
            ? NdrlPitToolsHubScreen(authService: widget.authService)
            : title == 'My Tech Cards'
            ? NdrlMyTechCardsScreen(authService: widget.authService)
            : title == 'Bounty Board'
            ? NdrlBountyBoardScreen(authService: widget.authService)
            : title == 'Contact Us'
            ? const NdrlAboutScreen(contactsOnly: true)
            : title == 'NDRL Rules'
            ? const NdrlRulesScreen()
            : title == 'NDRL News'
            ? const NdrlNewsScreen()
            : title == 'About NDRL'
            ? const NdrlAboutScreen()
            : title == 'Fantasy Racing'
            ? NdrlFantasyHubScreen(authService: widget.authService)
            : title == 'NDRL Members' || title == 'Driver Profiles'
            ? const NdrlMembersScreen()
            : title == 'Our Sponsors'
            ? const NdrlSponsorsScreen()
            : title == 'Season Points'
            ? const NdrlSeasonPointsScreen()
            : NdrlFeatureScreen(title: title),
      ),
    );
  }

  void _openDiagnostics() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NdrlDiagnosticsScreen(authService: widget.authService),
      ),
    );
  }

  void _openAccount() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NdrlAccountScreen(authService: widget.authService),
      ),
    );
  }

  void _openNotificationSettings() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: ndrlBackground,
          appBar: AppBar(
            backgroundColor: ndrlBackground,
            title: const Text('Notification Settings'),
          ),
          body: NdrlNotificationSettingsScreen(
            deviceService: widget.deviceService,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _HomeScreen(
        deviceService: widget.deviceService,
        onOpenFeature: _openFeature,
        onOpenStaging: _openStaging,
        showLiveStaging: _liveStagingEventId != null,
        isActive: _selectedIndex == 0,
      ),
      NdrlAccountScreen(authService: widget.authService),
      const NdrlEventsScreen(),
      NdrlAlertsScreen(
        deviceService: widget.deviceService,
        authService: widget.authService,
        isActive: _selectedIndex == _alertsIndex,
      ),
      ListenableBuilder(
        listenable: _officials,
        builder: (context, _) => _MoreScreen(
          officials: _officials,
          onOpenOfficials: _openOfficials,
          onOpenFeature: _openFeature,
          onOpenNotificationSettings: _openNotificationSettings,
          onOpenAccount: _openAccount,
          onOpenDiagnostics: _openDiagnostics,
        ),
      ),
      if (_liveStagingEventId != null)
        NdrlStagingScreen(
          key: ValueKey<int>(_liveStagingEventId!),
          eventId: _liveStagingEventId!,
          isActive: _selectedIndex == _stagingIndex,
        )
      else
        const SizedBox.shrink(),
    ];

    return Scaffold(
      backgroundColor: ndrlBackground,
      appBar: AppBar(
        backgroundColor: ndrlBackground,
        foregroundColor: Colors.white,
        leading: _selectedIndex == _stagingIndex
            ? IconButton(
                tooltip: 'Back to Home',
                icon: const Icon(Icons.arrow_back, color: ndrlGold),
                onPressed: _closeStaging,
              )
            : null,
        title: Text(
          _selectedIndex == _stagingIndex ? 'LIVE STAGING' : 'NDRL MOBILE',
          style: const TextStyle(
            fontWeight: FontWeight.w900,
            letterSpacing: 1.5,
            decoration: TextDecoration.none,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Sponsors',
            icon: const Icon(Icons.handshake_outlined),
            onPressed: () => _openFeature('Our Sponsors'),
          ),
        ],
      ),
      body: IndexedStack(index: _selectedIndex, children: pages),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex == _stagingIndex ? 0 : _selectedIndex,
        onDestinationSelected: (index) {
          setState(() => _selectedIndex = index);
        },
        backgroundColor: ndrlSurface,
        indicatorColor: ndrlRed,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        destinations: _destinations,
      ),
    );
  }
}

class _HomeScreen extends StatelessWidget {
  const _HomeScreen({
    required this.deviceService,
    required this.onOpenFeature,
    required this.onOpenStaging,
    required this.showLiveStaging,
    required this.isActive,
  });

  final DeviceService deviceService;
  final void Function(String) onOpenFeature;
  final VoidCallback onOpenStaging;
  final bool showLiveStaging;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Center(
          child: Image.asset(
            'assets/images/ndrl_logo.png',
            height: 190,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const Text(
              'NDRL',
              style: TextStyle(fontSize: 42, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 20),
        PushPermissionBanner(deviceService: deviceService, compact: true),
        if (showLiveStaging) ...[
          Card(
            color: ndrlRed,
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onOpenStaging,
              child: const Padding(
                padding: EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'RACE DAY',
                      style: TextStyle(fontWeight: FontWeight.bold),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Live Staging Board',
                      style: TextStyle(
                        fontSize: 25,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text('Current class calls and racing rounds'),
                    Align(
                      alignment: Alignment.centerRight,
                      child: Icon(Icons.arrow_forward, size: 28),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),
        ],
        const Text(
          'EXPLORE NDRL',
          style: TextStyle(
            color: ndrlGold,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.45,
          children: [
            _FeatureTile(
              title: 'Season Points',
              icon: Icons.emoji_events_outlined,
              onTap: () => onOpenFeature('Season Points'),
            ),
            _FeatureTile(
              title: 'Fantasy Racing',
              icon: Icons.sports_score,
              onTap: () => onOpenFeature('Fantasy Racing'),
            ),
            _FeatureTile(
              title: 'NDRL Members',
              icon: Icons.people_outline,
              onTap: () => onOpenFeature('Driver Profiles'),
            ),
            _FeatureTile(
              title: 'Our Sponsors',
              icon: Icons.handshake_outlined,
              onTap: () => onOpenFeature('Our Sponsors'),
            ),
          ],
        ),
        const SizedBox(height: 24),
        NdrlSponsorAdWidget(
          placement: 'home_featured',
          isActive: isActive,
          heading: 'FEATURED NDRL PARTNER',
        ),
        const SizedBox(height: 16),
        NdrlSponsorAdWidget(
          placement: 'home_rotation',
          isActive: isActive,
          heading: 'NDRL SPONSORS',
        ),
      ],
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.title,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: ndrlSurface,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: ndrlGold, size: 32),
              const SizedBox(height: 10),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SponsorPlacement extends StatelessWidget {
  const SponsorPlacement({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'FEATURED NDRL PARTNER',
          style: TextStyle(
            color: ndrlGold,
            fontSize: 12,
            fontWeight: FontWeight.bold,
            letterSpacing: 1.2,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          height: 110,
          width: double.infinity,
          decoration: BoxDecoration(
            color: ndrlSurface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white24),
          ),
          child: const Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.image_outlined, color: Colors.white54),
              SizedBox(height: 8),
              Text(
                'Sponsor placement',
                style: TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class NdrlFeatureScreen extends StatelessWidget {
  const NdrlFeatureScreen({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ndrlBackground,
      appBar: Navigator.of(context).canPop()
          ? AppBar(backgroundColor: ndrlBackground, title: Text(title))
          : null,
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 16),
          const Text(
            'This feature is being prepared for the NDRL Mobile App.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 30),
          const SponsorPlacement(),
        ],
      ),
    );
  }
}

class _OfficialLifecycle extends WidgetsBindingObserver {
  _OfficialLifecycle({required this.onResume, required this.onBackground});
  final VoidCallback onResume;
  final VoidCallback onBackground;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      onResume();
    } else {
      onBackground();
    }
  }
}

class _MoreScreen extends StatelessWidget {
  const _MoreScreen({
    required this.onOpenFeature,
    required this.officials,
    required this.onOpenOfficials,
    required this.onOpenNotificationSettings,
    required this.onOpenAccount,
    required this.onOpenDiagnostics,
  });

  final void Function(String) onOpenFeature;
  final OfficialAccessService officials;
  final VoidCallback onOpenOfficials;
  final VoidCallback onOpenNotificationSettings;
  final VoidCallback onOpenAccount;
  final VoidCallback onOpenDiagnostics;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      children: [
        const _MoreSectionHeading('MY NDRL'),
        if (officials.access.enabled)
          _MoreLinkCard(
            title: 'Officials / Race Control',
            description: 'Race management and official tools',
            icon: Icons.shield_outlined,
            onTap: onOpenOfficials,
          ),
        _MoreLinkCard(
          title: 'Notification Settings',
          description: 'Manage race alerts and subscriptions',
          icon: Icons.settings_outlined,
          onTap: onOpenNotificationSettings,
        ),
        const SizedBox(height: 24),
        const _MoreSectionHeading('RACING & COMMUNITY'),
        _MoreLinkCard(
          title: 'Practice Tree',
          description: 'Practice Sportsman & Pro lights with delay box',
          icon: Icons.traffic,
          onTap: () => onOpenFeature('Practice Tree'),
        ),
        _MoreLinkCard(
          title: 'Pit Tools & Logbook',
          description: 'HP & weather calculators, timeslip logbook and run predictor',
          icon: Icons.calculate_outlined,
          onTap: () => onOpenFeature('Pit Tools & Logbook'),
        ),
        _MoreLinkCard(
          title: 'Season Points',
          description: 'Championship standings and rankings',
          icon: Icons.emoji_events_outlined,
          onTap: () => onOpenFeature('Season Points'),
        ),
        _MoreLinkCard(
          title: 'Fantasy Racing',
          description: 'Build rosters and follow your fantasy team',
          icon: Icons.sports_score,
          onTap: () => onOpenFeature('Fantasy Racing'),
        ),
        _MoreLinkCard(
          title: 'Bounty Board',
          description: 'See who is wanted and who collected',
          icon: Icons.gps_fixed,
          onTap: () => onOpenFeature('Bounty Board'),
        ),
        _MoreLinkCard(
          title: 'NDRL Members',
          description: 'Member directory and driver profiles',
          icon: Icons.people_outline,
          onTap: () => onOpenFeature('NDRL Members'),
        ),
        _MoreLinkCard(
          title: 'Our Sponsors',
          description: 'Support the partners behind NDRL',
          icon: Icons.handshake_outlined,
          onTap: () => onOpenFeature('Our Sponsors'),
        ),
        const SizedBox(height: 24),
        const _MoreSectionHeading('NDRL INFORMATION'),
        _MoreLinkCard(
          title: 'NDRL News',
          description: 'Announcements and league updates',
          icon: Icons.newspaper_outlined,
          onTap: () => onOpenFeature('NDRL News'),
        ),
        _MoreLinkCard(
          title: 'NDRL Rules',
          description: 'Class regulations and competition rules',
          icon: Icons.menu_book_outlined,
          onTap: () => onOpenFeature('NDRL Rules'),
        ),
        _MoreLinkCard(
          title: 'About NDRL',
          description: 'Learn about the league',
          icon: Icons.info_outline,
          onTap: () => onOpenFeature('About NDRL'),
        ),
        _MoreLinkCard(
          title: 'Contact Us',
          description: 'Get in touch with NDRL',
          icon: Icons.contact_phone_outlined,
          onTap: () => onOpenFeature('Contact Us'),
        ),
        const SizedBox(height: 24),
        const _MoreSectionHeading('APP & SUPPORT'),
        _MoreLinkCard(
          title: 'Diagnostics',
          description: 'Device, connectivity and notification status',
          icon: Icons.monitor_heart_outlined,
          onTap: onOpenDiagnostics,
        ),
        const SizedBox(height: 24),
        const NdrlSponsorAdWidget(
          placement: 'home_featured',
          isActive: true,
          heading: 'FEATURED NDRL PARTNER',
        ),
      ],
    );
  }
}

class _MoreSectionHeading extends StatelessWidget {
  const _MoreSectionHeading(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        title,
        style: const TextStyle(
          color: ndrlGold,
          fontSize: 15,
          fontWeight: FontWeight.w800,
          letterSpacing: 1.3,
        ),
      ),
    );
  }
}

class _MoreLinkCard extends StatelessWidget {
  const _MoreLinkCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: const Color(0xFF111626),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(17),
          side: const BorderSide(color: Color(0xFF303647)),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: Row(
              children: [
                Icon(icon, color: ndrlGold, size: 30),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        description,
                        style: const TextStyle(
                          color: Color(0xFF969CAA),
                          fontSize: 14,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.chevron_right,
                  color: Color(0xFF9299A8),
                  size: 28,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
