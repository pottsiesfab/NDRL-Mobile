// Typed immutable models for NDRL Fantasy Class Champion Picks.

int _asInt(dynamic v, [int fallback = 0]) =>
    v is num ? v.toInt() : int.tryParse('$v') ?? fallback;

int? _asNullableInt(dynamic v) {
  if (v == null || '$v'.trim().isEmpty) return null;
  return v is num ? v.toInt() : int.tryParse('$v');
}

bool _asBool(dynamic v) => v == true || v == 1 || '$v' == '1';

bool? _asNullableBool(dynamic v) {
  if (v == null) return null;
  return _asBool(v);
}

String _asString(dynamic v, [String fallback = '']) =>
    v == null ? fallback : '$v';

String? _asNullableString(dynamic v) {
  if (v == null) return null;
  final s = '$v'.trim();
  return s.isEmpty ? null : s;
}

class ChampionContest {
  const ChampionContest({
    required this.contestId,
    required this.targetYear,
    required this.name,
    required this.description,
    required this.status,
    required this.effectiveStatus,
    required this.isBeforeOpen,
    required this.isPastCutoff,
    required this.isLocked,
    required this.isScored,
    required this.canSubmit,
    required this.canViewOthers,
    required this.openAtIso,
    required this.cutoffAtIso,
    required this.timezone,
    required this.classCount,
    required this.entryCount,
    required this.resultsCount,
    required this.hasSubmitted,
    required this.myEntryId,
    required this.myCorrectCount,
    required this.myRank,
  });

  final int contestId;
  final int targetYear;
  final String name;
  final String description;
  final String status;
  final String effectiveStatus;
  final bool isBeforeOpen;
  final bool isPastCutoff;
  final bool isLocked;
  final bool isScored;
  final bool canSubmit;
  final bool canViewOthers;
  final String? openAtIso;
  final String? cutoffAtIso;
  final String timezone;
  final int classCount;
  final int entryCount;
  final int resultsCount;
  final bool hasSubmitted;
  final int? myEntryId;
  final int? myCorrectCount;
  final int? myRank;

  factory ChampionContest.fromJson(Map<String, dynamic> json) =>
      ChampionContest(
        contestId: _asInt(json['contest_id']),
        targetYear: _asInt(json['target_year']),
        name: _asString(json['name'], 'Class Champion Picks'),
        description: _asString(json['description']),
        status: _asString(json['status'], 'open'),
        effectiveStatus: _asString(
          json['effective_status'],
          _asString(json['status'], 'open'),
        ),
        isBeforeOpen: _asBool(json['is_before_open']),
        isPastCutoff: _asBool(json['is_past_cutoff']),
        isLocked: _asBool(json['is_locked']),
        isScored: _asBool(json['is_scored']),
        canSubmit: _asBool(json['can_submit']),
        canViewOthers: _asBool(json['can_view_others']),
        openAtIso: _asNullableString(json['open_at_iso']),
        cutoffAtIso: _asNullableString(json['cutoff_at_iso']),
        timezone: _asString(json['timezone'], 'America/Kentucky/Louisville'),
        classCount: _asInt(json['class_count']),
        entryCount: _asInt(json['entry_count']),
        resultsCount: _asInt(json['results_count']),
        hasSubmitted: _asBool(json['has_submitted']),
        myEntryId: _asNullableInt(json['my_entry_id']),
        myCorrectCount: _asNullableInt(json['my_correct_count']),
        myRank: _asNullableInt(json['my_rank']),
      );
}

class ChampionContestClass {
  const ChampionContestClass({
    required this.portalClassId,
    required this.classCode,
    required this.className,
    required this.displayOrder,
  });

  final int portalClassId;
  final String classCode;
  final String className;
  final int displayOrder;

  factory ChampionContestClass.fromJson(Map<String, dynamic> json) =>
      ChampionContestClass(
        portalClassId: _asInt(json['portal_class_id']),
        classCode: _asString(json['class_code']),
        className: _asString(json['class_name'], 'Class'),
        displayOrder: _asInt(json['display_order']),
      );
}

class ChampionEligibleDriver {
  const ChampionEligibleDriver({
    required this.portalMemberId,
    required this.portalClassId,
    required this.displayName,
    required this.carNumbers,
    required this.lastYearInClass,
    required this.seasonsInClass,
  });

  final int portalMemberId;
  final int portalClassId;
  final String displayName;
  final String carNumbers;
  final int? lastYearInClass;
  final int seasonsInClass;

  factory ChampionEligibleDriver.fromJson(Map<String, dynamic> json) =>
      ChampionEligibleDriver(
        portalMemberId: _asInt(json['portal_member_id']),
        portalClassId: _asInt(json['portal_class_id']),
        displayName: _asString(json['display_name']),
        carNumbers: _asString(json['car_numbers']),
        lastYearInClass: _asNullableInt(json['last_year_in_class']),
        seasonsInClass: _asInt(json['seasons_in_class']),
      );
}

class ChampionPick {
  const ChampionPick({
    required this.pickId,
    required this.portalClassId,
    required this.classCode,
    required this.className,
    required this.pickType,
    required this.portalMemberId,
    required this.driverName,
    required this.writeInText,
    required this.resolvedMemberId,
    required this.isCorrect,
  });

  final int pickId;
  final int portalClassId;
  final String classCode;
  final String className;
  final String pickType; // 'registered' | 'write_in'
  final int? portalMemberId;
  final String driverName;
  final String? writeInText;
  final int? resolvedMemberId;
  final bool? isCorrect;

  bool get isWriteIn => pickType == 'write_in';

  factory ChampionPick.fromJson(Map<String, dynamic> json) => ChampionPick(
    pickId: _asInt(json['pick_id']),
    portalClassId: _asInt(json['portal_class_id']),
    classCode: _asString(json['class_code']),
    className: _asString(json['class_name'], 'Class'),
    pickType: _asString(json['pick_type'], 'registered'),
    portalMemberId: _asNullableInt(json['portal_member_id']),
    driverName: _asString(json['driver_name']),
    writeInText: _asNullableString(json['write_in_text']),
    resolvedMemberId: _asNullableInt(json['resolved_member_id']),
    isCorrect: _asNullableBool(json['is_correct']),
  );
}

class ChampionPickDraft {
  const ChampionPickDraft({
    required this.portalClassId,
    required this.pickType,
    this.portalMemberId,
    this.driverName = '',
    this.writeInText = '',
  });

  final int portalClassId;
  final String pickType; // 'registered' | 'write_in'
  final int? portalMemberId;
  final String driverName;
  final String writeInText;

  bool get isWriteIn => pickType == 'write_in';

  bool get isValid => isWriteIn
      ? writeInText.trim().length >= 2 && writeInText.trim().length <= 120
      : (portalMemberId ?? 0) > 0;

  String get displayLabel => isWriteIn ? writeInText.trim() : driverName;

  Map<String, dynamic> toJson() => isWriteIn
      ? {
          'portal_class_id': portalClassId,
          'pick_type': 'write_in',
          'write_in_text': writeInText.trim(),
        }
      : {
          'portal_class_id': portalClassId,
          'pick_type': 'registered',
          'portal_member_id': portalMemberId,
        };
}

class ChampionResult {
  const ChampionResult({
    required this.portalClassId,
    required this.portalMemberId,
    required this.championName,
    required this.source,
  });

  final int portalClassId;
  final int? portalMemberId;
  final String championName;
  final String source;

  factory ChampionResult.fromJson(Map<String, dynamic> json) => ChampionResult(
    portalClassId: _asInt(json['portal_class_id']),
    portalMemberId: _asNullableInt(json['portal_member_id']),
    championName: _asString(json['champion_name']),
    source: _asString(json['source'], 'manual'),
  );
}

class ChampionEntry {
  const ChampionEntry({
    required this.entryId,
    required this.contestId,
    required this.memberAccountId,
    required this.displayName,
    required this.isMe,
    required this.submittedAtIso,
    required this.updatedAtIso,
    required this.source,
    required this.correctCount,
    required this.totalClasses,
    required this.rankInContest,
    required this.picks,
  });

  final int entryId;
  final int contestId;
  final int memberAccountId;
  final String displayName;
  final bool isMe;
  final String? submittedAtIso;
  final String? updatedAtIso;
  final String source;
  final int correctCount;
  final int totalClasses;
  final int? rankInContest;
  final List<ChampionPick> picks;

  factory ChampionEntry.fromJson(Map<String, dynamic> json) {
    final rawPicks = json['picks'];
    final picks = rawPicks is List
        ? rawPicks
              .whereType<Map>()
              .map((p) => ChampionPick.fromJson(Map<String, dynamic>.from(p)))
              .toList()
        : <ChampionPick>[];
    return ChampionEntry(
      entryId: _asInt(json['entry_id']),
      contestId: _asInt(json['contest_id']),
      memberAccountId: _asInt(json['member_account_id']),
      displayName: _asString(json['display_name'], 'Member'),
      isMe: _asBool(json['is_me']),
      submittedAtIso: _asNullableString(json['submitted_at_iso']),
      updatedAtIso: _asNullableString(json['updated_at_iso']),
      source: _asString(json['source'], 'web'),
      correctCount: _asInt(json['correct_count']),
      totalClasses: _asInt(json['total_classes']),
      rankInContest: _asNullableInt(json['rank_in_contest']),
      picks: picks,
    );
  }
}

class ChampionContestOptions {
  const ChampionContestOptions({
    required this.signedIn,
    required this.contest,
    required this.classes,
    required this.driversByClass,
    required this.results,
    required this.myEntry,
  });

  final bool signedIn;
  final ChampionContest contest;
  final List<ChampionContestClass> classes;
  final Map<int, List<ChampionEligibleDriver>> driversByClass;
  final List<ChampionResult> results;
  final ChampionEntry? myEntry;

  factory ChampionContestOptions.fromJson(Map<String, dynamic> json) {
    final contestMap = json['contest'] is Map
        ? Map<String, dynamic>.from(json['contest'] as Map)
        : <String, dynamic>{};

    final classes = json['classes'] is List
        ? (json['classes'] as List)
              .whereType<Map>()
              .map(
                (c) =>
                    ChampionContestClass.fromJson(Map<String, dynamic>.from(c)),
              )
              .toList()
        : <ChampionContestClass>[];

    final driversMap = <int, List<ChampionEligibleDriver>>{};
    final rawDrivers = json['drivers_by_class'];
    if (rawDrivers is Map) {
      rawDrivers.forEach((k, v) {
        final cid = int.tryParse('$k');
        if (cid == null || v is! List) return;
        driversMap[cid] = v
            .whereType<Map>()
            .map(
              (d) =>
                  ChampionEligibleDriver.fromJson(Map<String, dynamic>.from(d)),
            )
            .toList();
      });
    }

    final results = json['results'] is List
        ? (json['results'] as List)
              .whereType<Map>()
              .map((r) => ChampionResult.fromJson(Map<String, dynamic>.from(r)))
              .toList()
        : <ChampionResult>[];

    final myEntryRaw = json['my_entry'];
    final myEntry = myEntryRaw is Map
        ? ChampionEntry.fromJson(Map<String, dynamic>.from(myEntryRaw))
        : null;

    return ChampionContestOptions(
      signedIn: _asBool(json['signed_in']),
      contest: ChampionContest.fromJson(contestMap),
      classes: classes,
      driversByClass: driversMap,
      results: results,
      myEntry: myEntry,
    );
  }
}

class ChampionPopularityItem {
  const ChampionPopularityItem({
    required this.driverName,
    required this.pickType,
    required this.pickCount,
  });

  final String driverName;
  final String pickType;
  final int pickCount;

  factory ChampionPopularityItem.fromJson(Map<String, dynamic> json) =>
      ChampionPopularityItem(
        driverName: _asString(json['driver_name']),
        pickType: _asString(json['pick_type'], 'registered'),
        pickCount: _asInt(json['pick_count']),
      );
}

class ChampionClassPopularity {
  const ChampionClassPopularity({
    required this.portalClassId,
    required this.className,
    required this.topPicks,
  });

  final int portalClassId;
  final String className;
  final List<ChampionPopularityItem> topPicks;

  factory ChampionClassPopularity.fromJson(Map<String, dynamic> json) {
    final raw = json['top_picks'];
    final items = raw is List
        ? raw
              .whereType<Map>()
              .map(
                (i) => ChampionPopularityItem.fromJson(
                  Map<String, dynamic>.from(i),
                ),
              )
              .toList()
        : <ChampionPopularityItem>[];
    return ChampionClassPopularity(
      portalClassId: _asInt(json['portal_class_id']),
      className: _asString(json['class_name'], 'Class'),
      topPicks: items,
    );
  }
}

class ChampionLeaderboardRow {
  const ChampionLeaderboardRow({
    required this.entryId,
    required this.memberAccountId,
    required this.displayName,
    required this.isMe,
    required this.updatedAtIso,
    required this.correctCount,
    required this.totalClasses,
    required this.rankInContest,
  });

  final int entryId;
  final int memberAccountId;
  final String displayName;
  final bool isMe;
  final String? updatedAtIso;
  final int correctCount;
  final int totalClasses;
  final int? rankInContest;

  factory ChampionLeaderboardRow.fromJson(Map<String, dynamic> json) =>
      ChampionLeaderboardRow(
        entryId: _asInt(json['entry_id']),
        memberAccountId: _asInt(json['member_account_id']),
        displayName: _asString(json['display_name'], 'Member'),
        isMe: _asBool(json['is_me']),
        updatedAtIso: _asNullableString(json['updated_at_iso']),
        correctCount: _asInt(json['correct_count']),
        totalClasses: _asInt(json['total_classes']),
        rankInContest: _asNullableInt(json['rank_in_contest']),
      );
}

class ChampionLeaderboardData {
  const ChampionLeaderboardData({
    required this.contest,
    required this.revealed,
    required this.totalEntries,
    required this.results,
    required this.entries,
    required this.popularity,
  });

  final ChampionContest contest;
  final bool revealed;
  final int totalEntries;
  final List<ChampionResult> results;
  final List<ChampionLeaderboardRow> entries;
  final List<ChampionClassPopularity> popularity;

  factory ChampionLeaderboardData.fromJson(Map<String, dynamic> json) {
    final contestMap = json['contest'] is Map
        ? Map<String, dynamic>.from(json['contest'] as Map)
        : <String, dynamic>{};
    final results = json['results'] is List
        ? (json['results'] as List)
              .whereType<Map>()
              .map((r) => ChampionResult.fromJson(Map<String, dynamic>.from(r)))
              .toList()
        : <ChampionResult>[];
    final entries = json['entries'] is List
        ? (json['entries'] as List)
              .whereType<Map>()
              .map(
                (e) => ChampionLeaderboardRow.fromJson(
                  Map<String, dynamic>.from(e),
                ),
              )
              .toList()
        : <ChampionLeaderboardRow>[];
    final pop = json['popularity'] is List
        ? (json['popularity'] as List)
              .whereType<Map>()
              .map(
                (p) => ChampionClassPopularity.fromJson(
                  Map<String, dynamic>.from(p),
                ),
              )
              .toList()
        : <ChampionClassPopularity>[];

    return ChampionLeaderboardData(
      contest: ChampionContest.fromJson(contestMap),
      revealed: _asBool(json['revealed']),
      totalEntries: _asInt(json['total_entries']),
      results: results,
      entries: entries,
      popularity: pop,
    );
  }
}
