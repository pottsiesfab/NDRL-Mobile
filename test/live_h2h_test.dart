import 'package:flutter_test/flutter_test.dart';
import 'package:ndrl/features/practice_tree/live_h2h_models.dart';
import 'package:ndrl/features/practice_tree/tree_models.dart';

void main() {
  test('LiveLobbySnapshot parses waiting racers, H2H, and incoming challenge', () {
    final snap = LiveLobbySnapshot.fromJson(<String, dynamic>{
      'me': <String, dynamic>{
        'account_id': 58,
        'display_name': 'Cory Potts',
        'overall_stats': <String, dynamic>{
          'account_id': 58,
          'tree_mode': 'all',
          'display_name': 'Cory Potts',
          'wins': 10,
          'losses': 4,
          'ties': 1,
          'total_matches': 15,
          'win_pct': 71.4,
          'current_streak': 3,
          'best_win_streak': 5,
          'best_green_ms': 4,
        },
      },
      'waiting_racers': <Map<String, dynamic>>[
        <String, dynamic>{
          'account_id': 237,
          'display_name': 'Matt Stupakewicz',
          'preferred_mode': 'pro',
          'status': 'waiting',
          'wins': 8,
          'losses': 6,
          'ties': 0,
          'current_streak': -1,
          'h2h_record': <String, dynamic>{
            'opponent_account_id': 237,
            'opponent_display_name': 'Matt Stupakewicz',
            'my_wins': 3,
            'opponent_wins': 2,
            'ties': 0,
            'total_rounds': 5,
          },
        },
      ],
      'incoming_challenge': <String, dynamic>{
        'room_id': 42,
        'tree_mode': 'sportsman',
        'challenger_account_id': 237,
        'challenger_display_name': 'Matt Stupakewicz',
        'seconds_remaining': 22,
        'h2h_record': <String, dynamic>{
          'opponent_account_id': 237,
          'opponent_display_name': 'Matt Stupakewicz',
          'my_wins': 3,
          'opponent_wins': 2,
          'ties': 0,
          'total_rounds': 5,
        },
      },
      'active_room_id': null,
    });

    expect(snap.myAccountId, 58);
    expect(snap.myOverallStats.recordLabel, '10-4-1');
    expect(snap.myOverallStats.streakLabel, 'W3');
    expect(snap.waitingRacers.length, 1);
    expect(snap.waitingRacers.first.preferredMode, TreeMode.pro);
    expect(snap.waitingRacers.first.h2hRecord.recordLabel, '3-2');
    expect(snap.incomingChallenge?.roomId, 42);
    expect(snap.incomingChallenge?.secondsRemaining, 22);
    expect(snap.incomingChallenge?.treeMode, TreeMode.sportsman);
  });

  test('LiveRoomSnapshot parses staging shot clock, tree_active, and rematch state', () {
    final room = LiveRoomSnapshot.fromJson(<String, dynamic>{
      'room_id': 77,
      'tree_mode': 'sportsman',
      'status': 'active',
      'closed_by_me': false,
      'my_account_id': 58,
      'my_display_name': 'Cory Potts',
      'opponent_account_id': 301,
      'opponent_display_name': 'Shane Lile',
      'current_round_number': 2,
      'rematch_state': 'requested_by_opponent',
      'session_score': <String, dynamic>{
        'my_wins': 1,
        'opponent_wins': 1,
        'ties': 0,
      },
      'h2h_record': <String, dynamic>{
        'opponent_account_id': 301,
        'opponent_display_name': 'Shane Lile',
        'my_wins': 5,
        'opponent_wins': 4,
        'ties': 0,
        'total_rounds': 9,
      },
      'round': <String, dynamic>{
        'round_id': 102,
        'round_number': 2,
        'tree_mode': 'sportsman',
        'status': 'completed',
        'my_staged': true,
        'opponent_staged': false,
        'first_staged_by_me': true,
        'stage_seconds_remaining': 0,
        'stage_shot_clock_seconds': 15,
        'my_submitted': false,
        'opponent_submitted': false,
        'winner_account_id': 58,
        'win_reason': 'stage_timeout',
        'my_outcome': 'win',
      },
    });

    expect(room.roomId, 77);
    expect(room.sessionScore.label, '1 - 1');
    expect(room.h2hRecord.recordLabel, '5-4');
    expect(room.rematchState, 'requested_by_opponent');
    expect(room.round?.winReason, 'stage_timeout');
    expect(room.round?.myOutcome, 'win');
    expect(room.seriesBestOf, 1);
    expect(room.maxDialInMs, 250);
  });

  test('LiveRoomSnapshot parses Best-of-N series state and max_dial_in_ms', () {
    final room = LiveRoomSnapshot.fromJson(<String, dynamic>{
      'room_id': 91,
      'tree_mode': 'sportsman',
      'series_best_of': 5,
      'series_wins_needed': 3,
      'series_my_wins': 3,
      'series_opponent_wins': 1,
      'series_winner_account_id': 58,
      'series_complete': true,
      'max_dial_in_ms': 220,
      'status': 'active',
      'closed_by_me': false,
      'my_account_id': 58,
      'my_display_name': 'Cory Potts',
      'opponent_account_id': 237,
      'opponent_display_name': 'Matt Stupakewicz',
      'current_round_number': 4,
      'rematch_state': 'none',
    });

    expect(room.isSeriesMode, isTrue);
    expect(room.seriesBestOf, 5);
    expect(room.seriesWinsNeeded, 3);
    expect(room.seriesScoreLabel, '3 - 1');
    expect(room.seriesComplete, isTrue);
    expect(room.iWonSeries, isTrue);
    expect(room.maxDialInMs, 220);
  });
}
