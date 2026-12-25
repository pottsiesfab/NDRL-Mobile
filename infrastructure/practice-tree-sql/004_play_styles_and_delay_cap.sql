-- NDRL Practice Tree Play Styles, Match-Play Best-of-N, Live H2H Series & Max Dial-In Cap
-- Target database: ndrl_fantasy (MariaDB 10.3+)
-- Safe to re-run (uses ADD COLUMN IF NOT EXISTS only; 100% backwards-compatible).

-- ---------------------------------------------------------------------------
-- 1. Global defaults on practice_tree_config
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_config
    ADD COLUMN IF NOT EXISTS max_dial_in_ms SMALLINT UNSIGNED NOT NULL DEFAULT 250 AFTER human_baseline_ms,
    ADD COLUMN IF NOT EXISTS tournament_scoring_style VARCHAR(24) NOT NULL DEFAULT 'avg' AFTER tournament_double_dns_rule;

-- ---------------------------------------------------------------------------
-- 2. Per-tournament play style & dial-in cap on practice_tree_tournaments
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_tournaments
    ADD COLUMN IF NOT EXISTS max_dial_in_ms SMALLINT UNSIGNED NOT NULL DEFAULT 250 AFTER human_baseline_ms,
    ADD COLUMN IF NOT EXISTS scoring_style VARCHAR(24) NOT NULL DEFAULT 'avg' AFTER pass_count;

-- ---------------------------------------------------------------------------
-- 3. Consistency spread metric on tournament sessions & entries
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_tournament_sessions
    ADD COLUMN IF NOT EXISTS spread_ms INT NULL AFTER best_green_ms;

ALTER TABLE practice_tree_tournament_entries
    ADD COLUMN IF NOT EXISTS spread_ms INT NULL AFTER best_green_ms;

-- ---------------------------------------------------------------------------
-- 4. Pass-by-Pass Match Play tally on tournament matches
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_tournament_matches
    ADD COLUMN IF NOT EXISTS entry1_pass_wins TINYINT UNSIGNED NULL AFTER entry2_session_id,
    ADD COLUMN IF NOT EXISTS entry2_pass_wins TINYINT UNSIGNED NULL AFTER entry1_pass_wins,
    ADD COLUMN IF NOT EXISTS pass_ties TINYINT UNSIGNED NULL AFTER entry2_pass_wins;

-- Widen win_reason to VARCHAR(32) to support 'match_play' cleanly alongside existing reasons
ALTER TABLE practice_tree_tournament_matches
    MODIFY COLUMN win_reason VARCHAR(32) NULL;

-- ---------------------------------------------------------------------------
-- 5. Live Head-to-Head Best-of-N Series support on practice_tree_live_rooms
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_live_rooms
    ADD COLUMN IF NOT EXISTS series_best_of TINYINT UNSIGNED NOT NULL DEFAULT 1 AFTER tree_mode,
    ADD COLUMN IF NOT EXISTS series_wins_needed TINYINT UNSIGNED NOT NULL DEFAULT 1 AFTER series_best_of,
    ADD COLUMN IF NOT EXISTS series_r1_wins TINYINT UNSIGNED NOT NULL DEFAULT 0 AFTER series_wins_needed,
    ADD COLUMN IF NOT EXISTS series_r2_wins TINYINT UNSIGNED NOT NULL DEFAULT 0 AFTER series_r1_wins,
    ADD COLUMN IF NOT EXISTS series_winner_account_id INT UNSIGNED NULL AFTER series_r2_wins;
