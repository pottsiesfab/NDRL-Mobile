-- NDRL Practice Tree Tournament Ladder & Pass-by-Pass Persistence Migration
-- Target database: ndrl_fantasy (MariaDB 10.3+)
-- Safe to re-run (uses ADD COLUMN IF NOT EXISTS and CREATE TABLE IF NOT EXISTS).

-- ---------------------------------------------------------------------------
-- 1. Global tournament defaults in practice_tree_config
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_config
    ADD COLUMN IF NOT EXISTS tournament_round_duration_hours SMALLINT UNSIGNED NOT NULL DEFAULT 24 AFTER tournament_max_red_lights,
    ADD COLUMN IF NOT EXISTS tournament_qualifying_attempts TINYINT UNSIGNED NOT NULL DEFAULT 1 AFTER tournament_round_duration_hours,
    ADD COLUMN IF NOT EXISTS tournament_allow_dial_in_adjust TINYINT(1) NOT NULL DEFAULT 1 AFTER tournament_qualifying_attempts,
    ADD COLUMN IF NOT EXISTS tournament_force_random_drop_delay TINYINT(1) NOT NULL DEFAULT 1 AFTER tournament_allow_dial_in_adjust,
    ADD COLUMN IF NOT EXISTS tournament_blind_matchups TINYINT(1) NOT NULL DEFAULT 1 AFTER tournament_force_random_drop_delay,
    ADD COLUMN IF NOT EXISTS tournament_bye_run_required TINYINT(1) NOT NULL DEFAULT 0 AFTER tournament_blind_matchups,
    ADD COLUMN IF NOT EXISTS tournament_double_dns_rule ENUM('higher_seed','double_elim_bye') NOT NULL DEFAULT 'higher_seed' AFTER tournament_bye_run_required;

-- ---------------------------------------------------------------------------
-- 2. Database-driven tournament rules & ladder state on practice_tree_tournaments
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_tournaments
    ADD COLUMN IF NOT EXISTS qualifying_starts_at DATETIME NULL AFTER registration_opens_at,
    ADD COLUMN IF NOT EXISTS qualifying_ends_at DATETIME NULL AFTER qualifying_starts_at,
    ADD COLUMN IF NOT EXISTS qualifying_attempts_allowed TINYINT UNSIGNED NOT NULL DEFAULT 1 AFTER qualifying_ends_at,
    ADD COLUMN IF NOT EXISTS round_duration_hours SMALLINT UNSIGNED NOT NULL DEFAULT 24 AFTER qualifying_attempts_allowed,
    ADD COLUMN IF NOT EXISTS round_cutoff_time_utc TIME NULL AFTER round_duration_hours,
    ADD COLUMN IF NOT EXISTS allow_dial_in_adjust TINYINT(1) NOT NULL DEFAULT 1 AFTER round_cutoff_time_utc,
    ADD COLUMN IF NOT EXISTS force_random_drop_delay TINYINT(1) NOT NULL DEFAULT 1 AFTER allow_dial_in_adjust,
    ADD COLUMN IF NOT EXISTS blind_matchups TINYINT(1) NOT NULL DEFAULT 1 AFTER force_random_drop_delay,
    ADD COLUMN IF NOT EXISTS bye_run_required TINYINT(1) NOT NULL DEFAULT 0 AFTER blind_matchups,
    ADD COLUMN IF NOT EXISTS double_dns_rule ENUM('higher_seed','double_elim_bye') NOT NULL DEFAULT 'higher_seed' AFTER bye_run_required,
    ADD COLUMN IF NOT EXISTS advance_early_when_round_complete TINYINT(1) NOT NULL DEFAULT 0 AFTER double_dns_rule,
    ADD COLUMN IF NOT EXISTS bracket_size SMALLINT UNSIGNED NULL AFTER advance_early_when_round_complete,
    ADD COLUMN IF NOT EXISTS total_rounds TINYINT UNSIGNED NOT NULL DEFAULT 0 AFTER bracket_size,
    ADD COLUMN IF NOT EXISTS current_round TINYINT UNSIGNED NOT NULL DEFAULT 0 AFTER total_rounds,
    ADD COLUMN IF NOT EXISTS champion_entry_id INT UNSIGNED NULL AFTER current_round,
    ADD COLUMN IF NOT EXISTS ladder_generated_at DATETIME NULL AFTER champion_entry_id,
    ADD COLUMN IF NOT EXISTS completed_at DATETIME NULL AFTER ladder_generated_at;

-- Backfill qualifying timestamps for any existing rows that only had registration_opens_at/starts_at/ends_at
UPDATE practice_tree_tournaments
   SET qualifying_starts_at = COALESCE(qualifying_starts_at, registration_opens_at, starts_at),
       qualifying_ends_at = COALESCE(qualifying_ends_at, ends_at)
 WHERE qualifying_starts_at IS NULL OR qualifying_ends_at IS NULL;

-- ---------------------------------------------------------------------------
-- 3. Ladder seeding & placement tracking on practice_tree_tournament_entries
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_tournament_entries
    ADD COLUMN IF NOT EXISTS seed_number SMALLINT UNSIGNED NULL AFTER display_name,
    ADD COLUMN IF NOT EXISTS qualifying_session_id BIGINT UNSIGNED NULL AFTER seed_number,
    ADD COLUMN IF NOT EXISTS best_green_ms INT NULL AFTER avg_scored_ms,
    ADD COLUMN IF NOT EXISTS eliminated_in_round TINYINT UNSIGNED NULL AFTER status,
    ADD COLUMN IF NOT EXISTS final_placement SMALLINT UNSIGNED NULL AFTER eliminated_in_round;

-- Ensure status column supports dns in addition to registered/in_progress/completed/forfeited
-- (Only runs cleanly if status is VARCHAR or already ENUM containing these values; safe MODIFY to VARCHAR(24))
ALTER TABLE practice_tree_tournament_entries
    MODIFY COLUMN status VARCHAR(24) NOT NULL DEFAULT 'registered';

CREATE INDEX IF NOT EXISTS idx_pt_entries_tournament_seed
    ON practice_tree_tournament_entries (tournament_id, seed_number);

-- ---------------------------------------------------------------------------
-- 4. Elimination Rounds (1 round per day / configurable duration)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_tournament_rounds (
    round_id INT UNSIGNED NOT NULL AUTO_INCREMENT,
    tournament_id INT UNSIGNED NOT NULL,
    round_number TINYINT UNSIGNED NOT NULL,
    round_name VARCHAR(40) NOT NULL,
    starts_at DATETIME NOT NULL,
    ends_at DATETIME NOT NULL,
    status ENUM('scheduled','active','completed') NOT NULL DEFAULT 'scheduled',
    scored_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (round_id),
    UNIQUE KEY uq_pt_round_num (tournament_id, round_number),
    KEY idx_pt_round_status_ends (status, ends_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------------
-- 5. Head-to-Head Ladder Matches
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_tournament_matches (
    match_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    tournament_id INT UNSIGNED NOT NULL,
    round_id INT UNSIGNED NOT NULL,
    round_number TINYINT UNSIGNED NOT NULL,
    match_number SMALLINT UNSIGNED NOT NULL,
    entry1_id INT UNSIGNED NULL,
    entry2_id INT UNSIGNED NULL,
    entry1_session_id BIGINT UNSIGNED NULL,
    entry2_session_id BIGINT UNSIGNED NULL,
    winner_entry_id INT UNSIGNED NULL,
    win_reason ENUM('score','tiebreaker','opponent_forfeit','forfeit_tiebreaker','broke_bye','bye','double_dns_seed','double_dns_bye') NULL,
    status ENUM('pending','active','completed') NOT NULL DEFAULT 'active',
    resolved_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (match_id),
    UNIQUE KEY uq_pt_round_match (round_id, match_number),
    KEY idx_pt_match_tournament_round (tournament_id, round_number),
    KEY idx_pt_match_entries (entry1_id, entry2_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------------
-- 6. Server-Persisted Competition Sessions (Qualifying + Elimination Matches)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_tournament_sessions (
    session_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    tournament_id INT UNSIGNED NOT NULL,
    entry_id INT UNSIGNED NOT NULL,
    account_id INT UNSIGNED NOT NULL,
    context_type ENUM('qualifying','match') NOT NULL,
    match_id BIGINT UNSIGNED NULL,
    attempt_number TINYINT UNSIGNED NOT NULL DEFAULT 1,
    starting_dial_in_ms SMALLINT NOT NULL DEFAULT 0,
    last_dial_in_ms SMALLINT NOT NULL DEFAULT 0,
    passes_completed TINYINT UNSIGNED NOT NULL DEFAULT 0,
    green_count TINYINT UNSIGNED NOT NULL DEFAULT 0,
    red_light_count TINYINT UNSIGNED NOT NULL DEFAULT 0,
    is_forfeited TINYINT(1) NOT NULL DEFAULT 0,
    forfeit_pass_number TINYINT UNSIGNED NULL,
    total_scored_ms INT NOT NULL DEFAULT 0,
    avg_scored_ms DECIMAL(10,3) NULL,
    best_green_ms INT NULL,
    status ENUM('in_progress','completed','forfeited','dns') NOT NULL DEFAULT 'in_progress',
    started_at DATETIME NOT NULL,
    completed_at DATETIME NULL,
    PRIMARY KEY (session_id),
    UNIQUE KEY uq_pt_session_match_entry (match_id, entry_id),
    KEY idx_pt_session_qual (tournament_id, entry_id, context_type, attempt_number),
    KEY idx_pt_session_account (account_id, status)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------------
-- 7. Individual Pass-by-Pass Records (Anti-Cheat + Idempotent Retry)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_tournament_passes (
    pass_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    session_id BIGINT UNSIGNED NOT NULL,
    pass_number TINYINT UNSIGNED NOT NULL,
    client_pass_uuid CHAR(36) NOT NULL,
    reaction_time_ms SMALLINT NOT NULL,
    raw_trigger_rt_ms SMALLINT NULL,
    dial_in_ms SMALLINT NOT NULL DEFAULT 0,
    scored_rt_ms INT NOT NULL,
    is_red_light TINYINT(1) NOT NULL DEFAULT 0,
    triggered_forfeit TINYINT(1) NOT NULL DEFAULT 0,
    recorded_at DATETIME NOT NULL,
    PRIMARY KEY (pass_id),
    UNIQUE KEY uq_pt_session_pass_num (session_id, pass_number),
    UNIQUE KEY uq_pt_session_pass_uuid (session_id, client_pass_uuid),
    CONSTRAINT fk_pt_pass_session
        FOREIGN KEY (session_id) REFERENCES practice_tree_tournament_sessions (session_id)
        ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
