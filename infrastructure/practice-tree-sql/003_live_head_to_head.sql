-- NDRL Practice Tree Live Head-to-Head ("Staging Lanes") Migration
-- Target database: ndrl_fantasy (MariaDB 10.3+)
-- Safe to re-run (uses CREATE TABLE IF NOT EXISTS only; no alterations to existing tables).

-- ---------------------------------------------------------------------------
-- 1. Live Waiting Room ("Staging Lanes") presence table
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_live_lobby (
    account_id INT UNSIGNED NOT NULL,
    member_id INT UNSIGNED NULL,
    display_name VARCHAR(120) NOT NULL,
    preferred_mode VARCHAR(16) NOT NULL DEFAULT 'sportsman',
    status VARCHAR(24) NOT NULL DEFAULT 'waiting',
    active_room_id BIGINT UNSIGNED NULL,
    last_heartbeat_at DATETIME NOT NULL,
    joined_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (account_id),
    KEY idx_ptll_heartbeat (status, last_heartbeat_at),
    KEY idx_ptll_room (active_room_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------------
-- 2. Live Head-to-Head Rooms (challenge -> active rounds -> rematch/close)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_live_rooms (
    room_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    tree_mode VARCHAR(16) NOT NULL DEFAULT 'sportsman',
    racer1_account_id INT UNSIGNED NOT NULL,
    racer1_member_id INT UNSIGNED NULL,
    racer1_display_name VARCHAR(120) NOT NULL,
    racer2_account_id INT UNSIGNED NOT NULL,
    racer2_member_id INT UNSIGNED NULL,
    racer2_display_name VARCHAR(120) NOT NULL,
    status VARCHAR(24) NOT NULL DEFAULT 'pending_accept',
    current_round_number INT UNSIGNED NOT NULL DEFAULT 0,
    current_round_id BIGINT UNSIGNED NULL,
    rematch_requested_by_account_id INT UNSIGNED NULL,
    rematch_requested_at DATETIME NULL,
    racer1_last_seen_at DATETIME NOT NULL,
    racer2_last_seen_at DATETIME NOT NULL,
    closed_by_account_id INT UNSIGNED NULL,
    close_reason VARCHAR(32) NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (room_id),
    KEY idx_ptlr_r1 (racer1_account_id, status),
    KEY idx_ptlr_r2 (racer2_account_id, status),
    KEY idx_ptlr_status (status, updated_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------------
-- 3. Individual Live Head-to-Head Rounds (staging, 15s shot clock, RTs, winner)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_live_rounds (
    round_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    room_id BIGINT UNSIGNED NOT NULL,
    round_number INT UNSIGNED NOT NULL,
    tree_mode VARCHAR(16) NOT NULL,
    status VARCHAR(24) NOT NULL DEFAULT 'staging',
    racer1_staged TINYINT(1) NOT NULL DEFAULT 0,
    racer2_staged TINYINT(1) NOT NULL DEFAULT 0,
    first_staged_account_id INT UNSIGNED NULL,
    stage_deadline_at DATETIME NULL,
    drop_delay_ms SMALLINT UNSIGNED NULL,
    tree_activated_at DATETIME NULL,
    racer1_rt_ms INT NULL,
    racer1_raw_rt_ms INT NULL,
    racer1_dial_in_ms INT NULL,
    racer1_is_red TINYINT(1) NULL,
    racer1_submitted_at DATETIME NULL,
    racer2_rt_ms INT NULL,
    racer2_raw_rt_ms INT NULL,
    racer2_dial_in_ms INT NULL,
    racer2_is_red TINYINT(1) NULL,
    racer2_submitted_at DATETIME NULL,
    winner_account_id INT UNSIGNED NULL,
    win_reason VARCHAR(32) NULL,
    stats_applied TINYINT(1) NOT NULL DEFAULT 0,
    resolved_at DATETIME NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (round_id),
    UNIQUE KEY uq_ptlrd_room_num (room_id, round_number),
    KEY idx_ptlrd_status (status, stage_deadline_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------------
-- 4. Overall Live Head-to-Head Stats per Racer ('all', 'sportsman', 'pro')
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_live_stats (
    account_id INT UNSIGNED NOT NULL,
    tree_mode VARCHAR(16) NOT NULL,
    member_id INT UNSIGNED NULL,
    display_name VARCHAR(120) NOT NULL,
    wins INT UNSIGNED NOT NULL DEFAULT 0,
    losses INT UNSIGNED NOT NULL DEFAULT 0,
    ties INT UNSIGNED NOT NULL DEFAULT 0,
    stage_timeout_wins INT UNSIGNED NOT NULL DEFAULT 0,
    stage_timeout_losses INT UNSIGNED NOT NULL DEFAULT 0,
    red_lights INT UNSIGNED NOT NULL DEFAULT 0,
    green_passes INT UNSIGNED NOT NULL DEFAULT 0,
    sum_green_ms BIGINT UNSIGNED NOT NULL DEFAULT 0,
    best_green_ms INT UNSIGNED NULL,
    current_streak INT NOT NULL DEFAULT 0,
    best_win_streak INT UNSIGNED NOT NULL DEFAULT 0,
    last_match_at DATETIME NULL,
    PRIMARY KEY (account_id, tree_mode),
    KEY idx_ptls_rank (tree_mode, wins, losses)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- ---------------------------------------------------------------------------
-- 5. Pairwise Head-to-Head Rivalry Records (canonical: account_a_id < account_b_id)
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_live_h2h (
    account_a_id INT UNSIGNED NOT NULL,
    account_b_id INT UNSIGNED NOT NULL,
    account_a_name VARCHAR(120) NOT NULL,
    account_b_name VARCHAR(120) NOT NULL,
    account_a_wins INT UNSIGNED NOT NULL DEFAULT 0,
    account_b_wins INT UNSIGNED NOT NULL DEFAULT 0,
    ties INT UNSIGNED NOT NULL DEFAULT 0,
    total_rounds INT UNSIGNED NOT NULL DEFAULT 0,
    last_winner_account_id INT UNSIGNED NULL,
    last_match_at DATETIME NULL,
    PRIMARY KEY (account_a_id, account_b_id),
    KEY idx_ptlh_a (account_a_id, last_match_at),
    KEY idx_ptlh_b (account_b_id, last_match_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
