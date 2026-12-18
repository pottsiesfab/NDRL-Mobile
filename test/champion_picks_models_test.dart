import 'package:flutter_test/flutter_test.dart';
import 'package:ndrl/models/champion_picks_models.dart';

void main() {
  group('Champion Picks Models', () {
    test('parses ChampionContestOptions with registered and write-in picks', () {
      final json = <String, dynamic>{
        'signed_in': true,
        'contest': {
          'contest_id': 7,
          'target_year': 2027,
          'name': '2027 Class Champion Picks',
          'description': 'Pick every class champion',
          'status': 'open',
          'effective_status': 'open',
          'is_before_open': false,
          'is_past_cutoff': false,
          'is_locked': false,
          'is_scored': false,
          'can_submit': true,
          'can_view_others': false,
          'cutoff_at_iso': '2027-04-01T23:59:59-04:00',
          'timezone': 'America/Kentucky/Louisville',
          'class_count': 2,
          'entry_count': 14,
          'results_count': 0,
          'has_submitted': true,
          'my_entry_id': 42,
        },
        'classes': [
          {
            'portal_class_id': 1,
            'class_code': 'PS',
            'class_name': 'Pro Super Stock',
            'display_order': 10,
          },
          {
            'portal_class_id': 2,
            'class_code': 'PG',
            'class_name': 'Pro Gas',
            'display_order': 20,
          },
        ],
        'drivers_by_class': {
          '1': [
            {
              'portal_member_id': 101,
              'portal_class_id': 1,
              'display_name': 'Alice Racer',
              'car_numbers': '1965',
              'last_year_in_class': 2026,
              'seasons_in_class': 4,
            },
          ],
          '2': [],
        },
        'results': [],
        'my_entry': {
          'entry_id': 42,
          'contest_id': 7,
          'member_account_id': 9,
          'display_name': 'Cory',
          'is_me': true,
          'submitted_at_iso': '2026-12-18T15:00:00-05:00',
          'updated_at_iso': '2026-12-18T15:05:00-05:00',
          'source': 'mobile',
          'correct_count': 0,
          'total_classes': 2,
          'rank_in_contest': null,
          'picks': [
            {
              'pick_id': 1,
              'portal_class_id': 1,
              'class_code': 'PS',
              'class_name': 'Pro Super Stock',
              'pick_type': 'registered',
              'portal_member_id': 101,
              'driver_name': 'Alice Racer',
              'write_in_text': null,
              'is_correct': null,
            },
            {
              'pick_id': 2,
              'portal_class_id': 2,
              'class_code': 'PG',
              'class_name': 'Pro Gas',
              'pick_type': 'write_in',
              'portal_member_id': null,
              'driver_name': 'Rookie Bob',
              'write_in_text': 'Rookie Bob',
              'is_correct': null,
            },
          ],
        },
      };

      final opts = ChampionContestOptions.fromJson(json);
      expect(opts.signedIn, isTrue);
      expect(opts.contest.contestId, 7);
      expect(opts.contest.canSubmit, isTrue);
      expect(opts.contest.canViewOthers, isFalse);
      expect(opts.classes.length, 2);
      expect(opts.driversByClass[1]?.first.displayName, 'Alice Racer');
      expect(opts.myEntry?.picks.length, 2);
      expect(opts.myEntry?.picks[1].isWriteIn, isTrue);
      expect(opts.myEntry?.picks[1].writeInText, 'Rookie Bob');
    });

    test('ChampionPickDraft validates and serializes registered & write-in', () {
      const reg = ChampionPickDraft(
        portalClassId: 1,
        pickType: 'registered',
        portalMemberId: 101,
        driverName: 'Alice Racer',
      );
      expect(reg.isValid, isTrue);
      expect(reg.toJson(), {
        'portal_class_id': 1,
        'pick_type': 'registered',
        'portal_member_id': 101,
      });

      const shortWi = ChampionPickDraft(
        portalClassId: 2,
        pickType: 'write_in',
        writeInText: 'A',
      );
      expect(shortWi.isValid, isFalse);

      const validWi = ChampionPickDraft(
        portalClassId: 2,
        pickType: 'write_in',
        writeInText: '  Rookie Bob  ',
      );
      expect(validWi.isValid, isTrue);
      expect(validWi.toJson(), {
        'portal_class_id': 2,
        'pick_type': 'write_in',
        'write_in_text': 'Rookie Bob',
      });
    });

    test('parses revealed ChampionLeaderboardData', () {
      final lb = ChampionLeaderboardData.fromJson({
        'contest': {
          'contest_id': 7,
          'target_year': 2027,
          'name': '2027 Class Champion Picks',
          'status': 'scored',
          'effective_status': 'scored',
          'is_locked': true,
          'is_scored': true,
          'can_submit': false,
          'can_view_others': true,
          'class_count': 2,
          'entry_count': 2,
          'results_count': 2,
        },
        'revealed': true,
        'total_entries': 2,
        'results': [
          {
            'portal_class_id': 1,
            'portal_member_id': 101,
            'champion_name': 'Alice Racer',
            'source': 'standings_sync',
          },
        ],
        'entries': [
          {
            'entry_id': 42,
            'member_account_id': 9,
            'display_name': 'Cory',
            'is_me': true,
            'correct_count': 2,
            'total_classes': 2,
            'rank_in_contest': 1,
          },
        ],
        'popularity': [
          {
            'portal_class_id': 1,
            'class_name': 'Pro Super Stock',
            'top_picks': [
              {
                'driver_name': 'Alice Racer',
                'pick_type': 'registered',
                'pick_count': 2,
              },
            ],
          },
        ],
      });

      expect(lb.revealed, isTrue);
      expect(lb.entries.single.rankInContest, 1);
      expect(lb.entries.single.isMe, isTrue);
      expect(lb.popularity.single.topPicks.single.pickCount, 2);
    });
  });
}
