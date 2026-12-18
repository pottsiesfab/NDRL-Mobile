import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/champion_picks_models.dart';
import '../../services/auth_service.dart';
import '../../services/champion_picks_service.dart';
import '../../widgets/sponsor_ad_widget.dart';
import '../account_screen.dart';

const _bg = Color(0xFF080A12);
const _panel = Color(0xFF101525);
const _accent = Color(0xFFC52A35);
const _gold = Color(0xFFD1AC67);

const _months = <String>[
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String formatChampionDate(String? iso) {
  if (iso == null || iso.trim().isEmpty) return '';
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return iso;
  final m = _months[dt.month - 1];
  final hour12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final minute = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '$m ${dt.day}, ${dt.year} $hour12:$minute $ampm';
}

class NdrlFantasyChampionPicksScreen extends StatefulWidget {
  const NdrlFantasyChampionPicksScreen({
    super.key,
    required this.authService,
    this.service,
    this.initialContestId,
    this.showSponsorAd = true,
  });

  final AuthService authService;
  final NdrlChampionPicksService? service;
  final int? initialContestId;
  final bool showSponsorAd;

  @override
  State<NdrlFantasyChampionPicksScreen> createState() =>
      _NdrlFantasyChampionPicksScreenState();
}

class _NdrlFantasyChampionPicksScreenState
    extends State<NdrlFantasyChampionPicksScreen> {
  late final NdrlChampionPicksService _service;
  late final bool _ownsService;

  List<ChampionContest> _contests = const [];
  int? _selectedContestId;
  ChampionContestOptions? _options;
  ChampionLeaderboardData? _leaderboard;

  final Map<int, ChampionPickDraft> _draft = {};
  final TextEditingController _lbSearchCtrl = TextEditingController();
  Timer? _lbDebounce;

  int _tabIndex = 0; // 0 = My Picks, 1 = Leaderboard
  bool _loading = true;
  bool _loadingLb = false;
  bool _saving = false;
  bool _dirty = false;
  String? _error;
  String? _message;
  bool _lastSignedIn = false;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.service == null;
    _service = widget.service ?? NdrlChampionPicksService();
    _lastSignedIn = widget.authService.signedIn;
    widget.authService.addListener(_onAuthChanged);
    _loadAll();
  }

  @override
  void dispose() {
    widget.authService.removeListener(_onAuthChanged);
    _lbDebounce?.cancel();
    _lbSearchCtrl.dispose();
    if (_ownsService) {
      _service.dispose();
    }
    super.dispose();
  }

  void _onAuthChanged() {
    final nowSignedIn = widget.authService.signedIn;
    if (nowSignedIn != _lastSignedIn) {
      _lastSignedIn = nowSignedIn;
      if (mounted) {
        _loadAll();
      }
    }
  }

  Future<void> _loadAll() async {
    setState(() {
      _loading = true;
      _error = null;
      _message = null;
    });
    try {
      final contests = await _service.contests(authService: widget.authService);
      if (!mounted) return;
      int? targetId = _selectedContestId ?? widget.initialContestId;
      if (targetId == null || !contests.any((c) => c.contestId == targetId)) {
        targetId = contests.isEmpty ? null : contests.first.contestId;
      }
      setState(() {
        _contests = contests;
        _selectedContestId = targetId;
      });
      if (targetId != null) {
        await _loadContestOptions(targetId);
        if (_tabIndex == 1 && mounted) {
          await _loadLeaderboard(targetId);
        }
      } else {
        setState(() {
          _options = null;
          _leaderboard = null;
          _draft.clear();
          _dirty = false;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadContestOptions(int contestId) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final opts = await _service.contestOptions(
        contestId: contestId,
        authService: widget.authService,
      );
      if (!mounted) return;
      _seedDraft(opts);
      setState(() {
        _options = opts;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _loadLeaderboard(int contestId) async {
    setState(() => _loadingLb = true);
    try {
      final lb = await _service.leaderboard(
        contestId: contestId,
        authService: widget.authService,
        query: _lbSearchCtrl.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _leaderboard = lb;
        _loadingLb = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingLb = false;
        _error = e.toString();
      });
    }
  }

  void _seedDraft(ChampionContestOptions opts) {
    _draft.clear();
    final savedByClass = <int, ChampionPick>{
      for (final p in opts.myEntry?.picks ?? const <ChampionPick>[])
        p.portalClassId: p,
    };
    for (final cl in opts.classes) {
      final saved = savedByClass[cl.portalClassId];
      if (saved != null) {
        _draft[cl.portalClassId] = ChampionPickDraft(
          portalClassId: cl.portalClassId,
          pickType: saved.isWriteIn ? 'write_in' : 'registered',
          portalMemberId: saved.portalMemberId,
          driverName: saved.driverName,
          writeInText: saved.isWriteIn
              ? (saved.writeInText ?? saved.driverName)
              : '',
        );
      }
    }
    _dirty = false;
  }

  int get _totalClasses => _options?.classes.length ?? 0;

  int get _completedClasses {
    final opts = _options;
    if (opts == null) return 0;
    return opts.classes
        .where((c) => _draft[c.portalClassId]?.isValid == true)
        .length;
  }

  bool get _allComplete =>
      _totalClasses > 0 && _completedClasses == _totalClasses;

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final discard = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _panel,
        title: const Text(
          'Discard unsaved picks?',
          style: TextStyle(color: Colors.white),
        ),
        content: const Text(
          'You have unsaved changes to your Champion Picks.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return discard == true;
  }

  Future<void> _openDriverPicker(ChampionContestClass cls) async {
    final opts = _options;
    if (opts == null || !opts.contest.canSubmit) return;
    final drivers =
        opts.driversByClass[cls.portalClassId] ??
        const <ChampionEligibleDriver>[];
    final current = _draft[cls.portalClassId];

    final picked = await showModalBottomSheet<ChampionPickDraft>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _DriverPickerSheet(
        contestClass: cls,
        drivers: drivers,
        currentPick: current,
      ),
    );

    if (picked != null && mounted) {
      setState(() {
        _draft[cls.portalClassId] = picked;
        _dirty = true;
        _message = null;
        _error = null;
      });
    }
  }

  Future<void> _submitPicks() async {
    final opts = _options;
    if (opts == null || !opts.contest.canSubmit || _saving) return;
    if (!widget.authService.signedIn) {
      setState(() => _error = 'Sign in to submit your Champion Picks.');
      return;
    }

    final missing = opts.classes
        .where((c) => _draft[c.portalClassId]?.isValid != true)
        .map((c) => c.className)
        .toList();
    if (missing.isNotEmpty) {
      setState(
        () => _error =
            'Select a champion for every class first. Missing: ${missing.join(', ')}',
      );
      return;
    }

    final isUpdate = opts.myEntry != null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: _panel,
        title: Text(
          isUpdate ? 'Update Champion Picks?' : 'Submit Champion Picks?',
          style: const TextStyle(color: Colors.white),
        ),
        content: Text(
          'Save your ${opts.classes.length} class champion picks for ${opts.contest.name}? You can still edit until the cutoff.',
          style: const TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _accent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isUpdate ? 'Update Picks' : 'Submit Picks'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() {
      _saving = true;
      _error = null;
      _message = null;
    });

    try {
      final picks = opts.classes
          .map((c) => _draft[c.portalClassId]!)
          .toList(growable: false);
      final savedEntry = await _service.saveEntry(
        authService: widget.authService,
        contestId: opts.contest.contestId,
        picks: picks,
      );
      if (!mounted) return;
      final refreshed = ChampionContestOptions(
        signedIn: opts.signedIn,
        contest: opts.contest,
        classes: opts.classes,
        driversByClass: opts.driversByClass,
        results: opts.results,
        myEntry: savedEntry,
      );
      _seedDraft(refreshed);
      setState(() {
        _options = refreshed;
        _saving = false;
        _message = 'Your Champion Picks have been saved!';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = e.toString();
      });
    }
  }

  Future<void> _openEntryDetail(ChampionLeaderboardRow row) async {
    final contestId = _selectedContestId;
    if (contestId == null) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _panel,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _EntryDetailSheet(
        service: _service,
        authService: widget.authService,
        contestId: contestId,
        row: row,
        results: _leaderboard?.results ?? _options?.results ?? const [],
      ),
    );
  }

  Map<int, List<ChampionResult>> _resultsByClass(List<ChampionResult> list) {
    final map = <int, List<ChampionResult>>{};
    for (final r in list) {
      map.putIfAbsent(r.portalClassId, () => <ChampionResult>[]).add(r);
    }
    return map;
  }

  Widget _statusChip(ChampionContest contest) {
    Color bg;
    Color fg;
    String label;
    switch (contest.effectiveStatus) {
      case 'open':
        bg = Colors.green.withValues(alpha: 0.2);
        fg = Colors.greenAccent;
        label = 'OPEN';
        break;
      case 'upcoming':
        bg = Colors.amber.withValues(alpha: 0.2);
        fg = Colors.amberAccent;
        label = 'OPENING SOON';
        break;
      case 'scored':
        bg = _gold.withValues(alpha: 0.22);
        fg = _gold;
        label = 'SCORED';
        break;
      default:
        bg = _accent.withValues(alpha: 0.25);
        fg = Colors.redAccent.shade100;
        label = 'LOCKED';
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: fg.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildHeroHeader() {
    final contest = _options?.contest;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2B0C13), Color(0xFF101525)],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _accent.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'CLASS CHAMPION PICKS',
                  style: TextStyle(
                    color: _gold,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.6,
                  ),
                ),
              ),
              if (contest != null) _statusChip(contest),
            ],
          ),
          const SizedBox(height: 8),
          if (_contests.length > 1) ...[
            DropdownButtonFormField<int>(
              key: ValueKey(_selectedContestId),
              initialValue: _selectedContestId,
              isExpanded: true,
              dropdownColor: _panel,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                filled: true,
                fillColor: _bg,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              items: _contests
                  .map(
                    (c) => DropdownMenuItem<int>(
                      value: c.contestId,
                      child: Text(
                        '${c.targetYear} — ${c.name}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (val) async {
                if (val == null || val == _selectedContestId) return;
                if (!await _confirmDiscard()) return;
                setState(() {
                  _selectedContestId = val;
                  _leaderboard = null;
                });
                await _loadContestOptions(val);
                if (_tabIndex == 1 && mounted) {
                  await _loadLeaderboard(val);
                }
              },
            ),
            const SizedBox(height: 10),
          ] else if (contest != null) ...[
            Text(
              contest.name,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (contest != null && contest.description.isNotEmpty) ...[
            Text(
              contest.description,
              style: const TextStyle(color: Colors.white70, fontSize: 13),
            ),
            const SizedBox(height: 8),
          ],
          if (contest != null && contest.cutoffAtIso != null)
            Row(
              children: [
                const Icon(Icons.schedule, color: _gold, size: 16),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    contest.canSubmit
                        ? 'Cutoff: ${formatChampionDate(contest.cutoffAtIso)}'
                        : 'Locked: ${formatChampionDate(contest.cutoffAtIso)}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildMyPicksTab() {
    final opts = _options;
    if (opts == null) return const SizedBox.shrink();
    final contest = opts.contest;
    final resultsMap = _resultsByClass(opts.results);

    if (!widget.authService.signedIn) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Sign In Required',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Sign in with your NDRL account to pick a champion for all ${opts.classes.length} classes before the cutoff date. No Fantasy Team required.',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: _accent),
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        NdrlAccountScreen(authService: widget.authService),
                  ),
                );
                if (mounted && widget.authService.signedIn) {
                  await _loadAll();
                }
              },
              icon: const Icon(Icons.login),
              label: const Text('Sign in'),
            ),
          ],
        ),
      );
    }

    if (!contest.canSubmit) {
      final entry = opts.myEntry;
      if (entry == null) {
        return Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Text(
            contest.isBeforeOpen
                ? 'Submissions open on ${formatChampionDate(contest.openAtIso)}.'
                : 'Submissions are closed. You did not submit a ballot before the cutoff — switch to Leaderboard to see everyone\'s picks.',
            style: const TextStyle(color: Colors.white70),
          ),
        );
      }

      final pickByClass = <int, ChampionPick>{
        for (final p in entry.picks) p.portalClassId: p,
      };
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: _gold.withValues(alpha: 0.4)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'YOUR LOCKED BALLOT',
                      style: TextStyle(
                        color: _gold,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Score: ${entry.correctCount} / ${entry.totalClasses}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ],
                ),
                if (entry.rankInContest != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _gold.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Rank #${entry.rankInContest}',
                      style: const TextStyle(
                        color: _gold,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          for (final cl in opts.classes)
            _buildLockedPickCard(
              cl,
              pickByClass[cl.portalClassId],
              resultsMap[cl.portalClassId] ?? const [],
            ),
        ],
      );
    }

    // Editable ballot view
    final ratio = _totalClasses > 0 ? _completedClasses / _totalClasses : 0.0;
    final remaining = _totalClasses - _completedClasses;
    final isUpdate = opts.myEntry != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: _panel,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Colors.white12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '$_completedClasses of $_totalClasses classes selected',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (isUpdate)
                    const Text(
                      'Saved',
                      style: TextStyle(
                        color: Colors.greenAccent,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 8,
                  backgroundColor: Colors.white12,
                  color: _allComplete ? Colors.greenAccent : _gold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _allComplete
                    ? 'All classes selected! Tap below to ${isUpdate ? 'update' : 'submit'} your picks.'
                    : 'Every class requires a pick ($remaining remaining).',
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final cl in opts.classes) _buildEditableClassCard(cl),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _accent,
              disabledBackgroundColor: Colors.white12,
              padding: const EdgeInsets.symmetric(vertical: 15),
            ),
            onPressed: (_allComplete && !_saving) ? _submitPicks : null,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_circle_outline),
            label: Text(
              _saving
                  ? 'Saving…'
                  : (isUpdate
                        ? 'Update Champion Picks'
                        : 'Submit Champion Picks'),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEditableClassCard(ChampionContestClass cl) {
    final draft = _draft[cl.portalClassId];
    final valid = draft?.isValid == true;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _openDriverPicker(cl),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: valid ? _gold.withValues(alpha: 0.55) : Colors.white12,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  valid
                      ? Icons.check_circle
                      : Icons.radio_button_unchecked_outlined,
                  color: valid ? Colors.greenAccent : Colors.white38,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        cl.className,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 4),
                      if (valid)
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                draft!.displayLabel,
                                style: const TextStyle(
                                  color: _gold,
                                  fontWeight: FontWeight.w700,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (draft.isWriteIn) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.blueAccent.withValues(
                                    alpha: 0.25,
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'WRITE-IN',
                                  style: TextStyle(
                                    color: Colors.lightBlueAccent,
                                    fontSize: 10,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        )
                      else
                        const Text(
                          'Tap to choose a driver or enter a write-in',
                          style: TextStyle(color: Colors.white54, fontSize: 12),
                        ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.white54),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLockedPickCard(
    ChampionContestClass cl,
    ChampionPick? pick,
    List<ChampionResult> champs,
  ) {
    IconData icon = Icons.hourglass_empty;
    Color iconColor = Colors.white54;
    if (pick?.isCorrect == true) {
      icon = Icons.check_circle;
      iconColor = Colors.greenAccent;
    } else if (pick?.isCorrect == false) {
      icon = Icons.cancel;
      iconColor = Colors.redAccent;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: iconColor),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  cl.className,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Your pick: ${pick?.driverName ?? '—'}${pick?.isWriteIn == true ? ' (Write-In)' : ''}',
                  style: const TextStyle(color: Colors.white70),
                ),
                if (champs.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Champion: ${champs.map((c) => c.championName).join(', ')}',
                    style: const TextStyle(
                      color: _gold,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeaderboardTab() {
    if (_loadingLb) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 32),
        child: Center(child: CircularProgressIndicator(color: _accent)),
      );
    }
    final lb = _leaderboard;
    if (lb == null) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            'Select a contest to view leaderboard.',
            style: TextStyle(color: Colors.white70),
          ),
        ),
      );
    }

    if (!lb.revealed) {
      return Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.lock_clock, color: _gold),
                SizedBox(width: 8),
                Text(
                  'Picks Hidden Until Cutoff',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              'Other participants\' picks and the leaderboard will automatically unlock on ${formatChampionDate(lb.contest.cutoffAtIso)}.',
              style: const TextStyle(color: Colors.white70),
            ),
            const SizedBox(height: 8),
            Text(
              'Ballots submitted so far: ${lb.totalEntries}',
              style: const TextStyle(
                color: _gold,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _lbSearchCtrl,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            filled: true,
            fillColor: _panel,
            prefixIcon: const Icon(Icons.search, color: Colors.white54),
            hintText: 'Search participant or picked driver…',
            hintStyle: const TextStyle(color: Colors.white54),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Colors.white12),
            ),
          ),
          onChanged: (_) {
            _lbDebounce?.cancel();
            _lbDebounce = Timer(const Duration(milliseconds: 280), () {
              final cid = _selectedContestId;
              if (cid != null) _loadLeaderboard(cid);
            });
          },
        ),
        const SizedBox(height: 12),
        Text(
          '${lb.totalEntries} total ballots • Tap a participant to view their picks',
          style: const TextStyle(color: Colors.white60, fontSize: 12),
        ),
        const SizedBox(height: 10),
        if (lb.entries.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
              child: Text(
                'No matching entries found.',
                style: TextStyle(color: Colors.white60),
              ),
            ),
          )
        else
          for (final row in lb.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Material(
                color: row.isMe
                    ? _gold.withValues(alpha: 0.14)
                    : _panel,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _openEntryDetail(row),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: row.isMe
                            ? _gold.withValues(alpha: 0.6)
                            : Colors.white12,
                      ),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 38,
                          child: Text(
                            row.rankInContest != null
                                ? '#${row.rankInContest}'
                                : '—',
                            style: const TextStyle(
                              color: _gold,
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
                                row.isMe
                                    ? '${row.displayName} (You)'
                                    : row.displayName,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                '${row.correctCount} / ${row.totalClasses} correct',
                                style: const TextStyle(
                                  color: Colors.white60,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Icon(
                          Icons.chevron_right,
                          color: Colors.white54,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await _confirmDiscard();
        if (discard && context.mounted) {
          setState(() => _dirty = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          title: const Text(
            'CHAMPION PICKS',
            style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1),
          ),
          backgroundColor: _bg,
          foregroundColor: Colors.white,
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: _loading ? null : _loadAll,
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _loadAll,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _buildHeroHeader(),
              if (widget.showSponsorAd) ...[
                const SizedBox(height: 14),
                const NdrlSponsorAdWidget(
                  placement: 'fantasy_banner',
                  heading: 'FANTASY LEAGUE SPONSORS',
                ),
              ],
              const SizedBox(height: 16),
              if (_error != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.redAccent),
                  ),
                  child: Text(
                    _error!,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              if (_message != null)
                Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.green.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.greenAccent),
                  ),
                  child: Text(
                    _message!,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: CircularProgressIndicator(color: _accent),
                  ),
                )
              else if (_contests.isEmpty)
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: _panel,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Text(
                    'No Class Champion Picks contest is active right now. Check back soon!',
                    style: TextStyle(color: Colors.white70),
                  ),
                )
              else ...[
                SegmentedButton<int>(
                  segments: const [
                    ButtonSegment<int>(
                      value: 0,
                      label: Text('My Picks'),
                      icon: Icon(Icons.how_to_vote_outlined),
                    ),
                    ButtonSegment<int>(
                      value: 1,
                      label: Text('Leaderboard'),
                      icon: Icon(Icons.emoji_events_outlined),
                    ),
                  ],
                  selected: {_tabIndex},
                  onSelectionChanged: (selection) {
                    final next = selection.first;
                    setState(() => _tabIndex = next);
                    final cid = _selectedContestId;
                    if (next == 1 && cid != null && _leaderboard == null) {
                      _loadLeaderboard(cid);
                    }
                  },
                ),
                const SizedBox(height: 16),
                if (_tabIndex == 0)
                  _buildMyPicksTab()
                else
                  _buildLeaderboardTab(),
              ],
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _DriverPickerSheet extends StatefulWidget {
  const _DriverPickerSheet({
    required this.contestClass,
    required this.drivers,
    required this.currentPick,
  });

  final ChampionContestClass contestClass;
  final List<ChampionEligibleDriver> drivers;
  final ChampionPickDraft? currentPick;

  @override
  State<_DriverPickerSheet> createState() => _DriverPickerSheetState();
}

class _DriverPickerSheetState extends State<_DriverPickerSheet> {
  late bool _writeInMode;
  final TextEditingController _searchCtrl = TextEditingController();
  late final TextEditingController _writeInCtrl;
  String? _writeInError;

  @override
  void initState() {
    super.initState();
    _writeInMode = widget.currentPick?.isWriteIn == true;
    _writeInCtrl = TextEditingController(
      text: widget.currentPick?.isWriteIn == true
          ? widget.currentPick!.writeInText
          : '',
    );
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _writeInCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.drivers
        : widget.drivers
              .where(
                (d) =>
                    d.displayName.toLowerCase().contains(q) ||
                    d.carNumbers.toLowerCase().contains(q),
              )
              .toList();

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.contestClass.className,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white70),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SegmentedButton<bool>(
              segments: [
                ButtonSegment<bool>(
                  value: false,
                  label: Text('Registered (${widget.drivers.length})'),
                ),
                const ButtonSegment<bool>(
                  value: true,
                  label: Text('Write-In'),
                ),
              ],
              selected: {_writeInMode},
              onSelectionChanged: (sel) =>
                  setState(() => _writeInMode = sel.first),
            ),
            const SizedBox(height: 12),
            if (!_writeInMode) ...[
              TextField(
                controller: _searchCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: _bg,
                  prefixIcon: const Icon(Icons.search, color: Colors.white54),
                  hintText: 'Search drivers by name or car #…',
                  hintStyle: const TextStyle(color: Colors.white54),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              Expanded(
                child: filtered.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'No matching registered drivers.',
                              style: TextStyle(color: Colors.white60),
                            ),
                            TextButton(
                              onPressed: () =>
                                  setState(() => _writeInMode = true),
                              child: const Text('Enter as Write-In Driver'),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) =>
                            const Divider(height: 1, color: Colors.white10),
                        itemBuilder: (_, idx) {
                          final d = filtered[idx];
                          final selected =
                              widget.currentPick?.isWriteIn == false &&
                              widget.currentPick?.portalMemberId ==
                                  d.portalMemberId;
                          final subtitleParts = <String>[
                            if (d.carNumbers.isNotEmpty) '#${d.carNumbers}',
                            if (d.lastYearInClass != null)
                              'Last raced: ${d.lastYearInClass}',
                          ];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            title: Text(
                              d.displayName,
                              style: TextStyle(
                                color: selected ? _gold : Colors.white,
                                fontWeight: selected
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                            subtitle: subtitleParts.isNotEmpty
                                ? Text(
                                    subtitleParts.join(' • '),
                                    style: const TextStyle(
                                      color: Colors.white54,
                                      fontSize: 12,
                                    ),
                                  )
                                : null,
                            trailing: selected
                                ? const Icon(Icons.check, color: _gold)
                                : null,
                            onTap: () {
                              Navigator.of(context).pop(
                                ChampionPickDraft(
                                  portalClassId:
                                      widget.contestClass.portalClassId,
                                  pickType: 'registered',
                                  portalMemberId: d.portalMemberId,
                                  driverName: d.displayName,
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
            ] else ...[
              const Text(
                'Enter the full name of your write-in driver:',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _writeInCtrl,
                maxLength: 120,
                autofocus: true,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  filled: true,
                  fillColor: _bg,
                  hintText: 'e.g., Jane Doe',
                  hintStyle: const TextStyle(color: Colors.white54),
                  errorText: _writeInError,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (_) {
                  if (_writeInError != null) {
                    setState(() => _writeInError = null);
                  }
                },
              ),
              const SizedBox(height: 8),
              const Text(
                'Write-in drivers are reviewed and linked by NDRL officials when class champions are finalized.',
                style: TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  style: FilledButton.styleFrom(backgroundColor: _accent),
                  onPressed: () {
                    final text = _writeInCtrl.text.trim();
                    if (text.length < 2) {
                      setState(
                        () => _writeInError =
                            'Please enter at least 2 characters.',
                      );
                      return;
                    }
                    Navigator.of(context).pop(
                      ChampionPickDraft(
                        portalClassId: widget.contestClass.portalClassId,
                        pickType: 'write_in',
                        driverName: text,
                        writeInText: text,
                      ),
                    );
                  },
                  child: const Text('Use Write-In Driver'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EntryDetailSheet extends StatefulWidget {
  const _EntryDetailSheet({
    required this.service,
    required this.authService,
    required this.contestId,
    required this.row,
    required this.results,
  });

  final NdrlChampionPicksService service;
  final AuthService authService;
  final int contestId;
  final ChampionLeaderboardRow row;
  final List<ChampionResult> results;

  @override
  State<_EntryDetailSheet> createState() => _EntryDetailSheetState();
}

class _EntryDetailSheetState extends State<_EntryDetailSheet> {
  ChampionEntry? _entry;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final entry = await widget.service.entryView(
        contestId: widget.contestId,
        entryId: widget.row.entryId,
        authService: widget.authService,
      );
      if (!mounted) return;
      setState(() {
        _entry = entry;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final champsByClass = <int, List<ChampionResult>>{};
    for (final r in widget.results) {
      champsByClass.putIfAbsent(r.portalClassId, () => []).add(r);
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        height: MediaQuery.of(context).size.height * 0.72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.row.displayName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      Text(
                        '${widget.row.rankInContest != null ? 'Rank #${widget.row.rankInContest} • ' : ''}${widget.row.correctCount} / ${widget.row.totalClasses} correct',
                        style: const TextStyle(color: _gold, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close, color: Colors.white70),
                ),
              ],
            ),
            const Divider(color: Colors.white12),
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(color: _accent),
                    )
                  : _error != null
                  ? Center(
                      child: Text(
                        _error!,
                        style: const TextStyle(color: Colors.redAccent),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _entry?.picks.length ?? 0,
                      separatorBuilder: (_, _) =>
                          const Divider(height: 1, color: Colors.white10),
                      itemBuilder: (_, i) {
                        final p = _entry!.picks[i];
                        final champs =
                            champsByClass[p.portalClassId] ?? const [];
                        IconData ic = Icons.hourglass_empty;
                        Color icColor = Colors.white54;
                        if (p.isCorrect == true) {
                          ic = Icons.check_circle;
                          icColor = Colors.greenAccent;
                        } else if (p.isCorrect == false) {
                          ic = Icons.cancel;
                          icColor = Colors.redAccent;
                        }
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(ic, color: icColor),
                          title: Text(
                            p.className,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${p.driverName}${p.isWriteIn ? ' (Write-In)' : ''}',
                                style: const TextStyle(color: Colors.white70),
                              ),
                              if (champs.isNotEmpty)
                                Text(
                                  'Champion: ${champs.map((c) => c.championName).join(', ')}',
                                  style: const TextStyle(
                                    color: _gold,
                                    fontSize: 11,
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
