import 'package:flutter/material.dart';

import '../features/practice_tree/practice_tree_api_service.dart';
import '../features/practice_tree/tournament_models.dart';
import '../features/practice_tree/tree_models.dart';
import '../services/auth_service.dart';
import '../widgets/sponsor_ad_widget.dart';
import 'practice_tree_how_to_screen.dart';

class PracticeTreeLeaderboardScreen extends StatefulWidget {
  const PracticeTreeLeaderboardScreen({
    super.key,
    this.authService,
    this.initialMode = TreeMode.sportsman,
    this.currentUserLastTenSummary,
    this.canSubmitCurrentLastTen = false,
    this.currentDialInMs = PracticeTreeConfig.defaultDialInMs,
    this.currentModeRuns = const <PracticeRunResult>[],
  });

  final AuthService? authService;
  final TreeMode initialMode;
  final TreeStatsSummary? currentUserLastTenSummary;
  final bool canSubmitCurrentLastTen;
  final int currentDialInMs;
  final List<PracticeRunResult> currentModeRuns;

  @override
  State<PracticeTreeLeaderboardScreen> createState() =>
      _PracticeTreeLeaderboardScreenState();
}

class _PracticeTreeLeaderboardScreenState
    extends State<PracticeTreeLeaderboardScreen> {
  static const Color _bg = Color(0xFF111111);
  static const Color _surface = Color(0xFF242428);
  static const Color _gold = Color(0xFFD1AC67);
  static const Color _green = Color(0xFF16A34A);

  late final PracticeTreeApiService _api = PracticeTreeApiService(
    authService: widget.authService,
  );

  late TreeMode _selectedMode = widget.initialMode;
  List<LeaderboardEntry> _entries = const <LeaderboardEntry>[];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLeaderboard();
  }

  @override
  void dispose() {
    _api.dispose();
    super.dispose();
  }

  Future<void> _loadLeaderboard() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final rows = await _api.fetchLeaderboard(mode: _selectedMode);
      if (!mounted) return;
      setState(() {
        _entries = rows;
      });
    } on PracticeTreeApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
      });
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bg,
      appBar: AppBar(
        backgroundColor: _bg,
        foregroundColor: Colors.white,
        title: const Text(
          'PRACTICE LEADERBOARD',
          style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.1),
        ),
        actions: [
          IconButton(
            tooltip: 'How to Use & Scoring Guide',
            icon: const Icon(Icons.help_outline, color: _gold),
            onPressed: _openHowTo,
          ),
          IconButton(
            tooltip: 'Refresh leaderboard',
            icon: const Icon(Icons.refresh),
            onPressed: _loading ? null : _loadLeaderboard,
          ),
        ],
      ),
      body: RefreshIndicator(
        color: _gold,
        backgroundColor: _surface,
        onRefresh: _loadLeaderboard,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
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
              selected: <TreeMode>{_selectedMode},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty && selection.first != _selectedMode) {
                  setState(() => _selectedMode = selection.first);
                  _loadLeaderboard();
                }
              },
            ),
            const SizedBox(height: 12),
            _rulesBanner(),
            const SizedBox(height: 14),
            const NdrlSponsorAdWidget(
              placement: 'practice_tree',
              heading: 'FEATURED NDRL PARTNER',
            ),
            const SizedBox(height: 14),
            if (_error != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B1111),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFB91C1C)),
                ),
                child: Text(
                  _error!,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
            ],
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: CircularProgressIndicator(color: _gold),
                ),
              )
            else if (_entries.isEmpty)
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: _surface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.white12),
                ),
                child: const Text(
                  'No 10-pass averages posted for this tree mode yet.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 14),
                ),
              )
            else
              ..._entries.map(_buildEntryCard),
          ],
        ),
      ),
    );
  }

  void _openHowTo() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const PracticeTreeHowToScreen(
          backLabel: 'BACK TO LEADERBOARD',
        ),
      ),
    );
  }

  Widget _rulesBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            '10-PASS STANDINGS',
            style: TextStyle(
              color: _gold,
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Ranked by lowest 10-pass average. Red Light Penalty adds +.050s + how early you left. Complete 10 passes on the Practice Tree screen to submit your score.',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _openHowTo,
            icon: const Icon(Icons.help_outline, size: 17),
            label: const Text(
              'HOW TO USE & SCORING GUIDE',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: _gold,
              side: BorderSide(color: _gold.withValues(alpha: 0.55)),
              padding: const EdgeInsets.symmetric(vertical: 8),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEntryCard(LeaderboardEntry entry) {
    final isTopThree = entry.rank <= 3;
    return Card(
      color: _surface,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isTopThree ? _gold.withValues(alpha: 0.55) : Colors.white12,
        ),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: isTopThree ? _gold : _bg,
          foregroundColor: isTopThree ? Colors.black : Colors.white,
          child: Text(
            '#${entry.rank}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 12),
          ),
        ),
        title: Text(
          entry.displayName,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
          ),
        ),
        subtitle: Text(
          '${entry.greenCount}/${entry.sampleSize} green · ${entry.redLightCount} red · Delay ${entry.formattedDialIn}',
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
        trailing: Text(
          entry.formattedScoredAvg,
          style: TextStyle(
            color: isTopThree ? _gold : _green,
            fontSize: 20,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
    );
  }
}
