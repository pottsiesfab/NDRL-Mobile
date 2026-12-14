-- NDRL Practice Tree Tournament Push Notifications Migration
-- Target database: ndrl_fantasy (MariaDB 10.3+)
-- Safe to re-run (uses ADD COLUMN IF NOT EXISTS and CREATE TABLE IF NOT EXISTS).
-- Apply this migration BEFORE restarting ndrl-notifications-worker (queue.php v0.6).

-- ---------------------------------------------------------------------------
-- 1. Tournament notification defaults on practice_tree_config
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_config
    ADD COLUMN IF NOT EXISTS tournament_notifications_enabled TINYINT(1) NOT NULL DEFAULT 1 AFTER tournament_double_dns_rule,
    ADD COLUMN IF NOT EXISTS tournament_reminder_hours_before_cutoff SMALLINT UNSIGNED NOT NULL DEFAULT 4 AFTER tournament_notifications_enabled;

-- ---------------------------------------------------------------------------
-- 2. Per-tournament notification controls on practice_tree_tournaments
-- ---------------------------------------------------------------------------
ALTER TABLE practice_tree_tournaments
    ADD COLUMN IF NOT EXISTS notifications_enabled TINYINT(1) NOT NULL DEFAULT 1 AFTER advance_early_when_round_complete,
    ADD COLUMN IF NOT EXISTS reminder_hours_before_cutoff SMALLINT UNSIGNED NOT NULL DEFAULT 4 AFTER notifications_enabled;

-- ---------------------------------------------------------------------------
-- 3. Extend notify_messages for targeted tournament notifications
-- ---------------------------------------------------------------------------
ALTER TABLE notify_messages
    ADD COLUMN IF NOT EXISTS tournament_id INT UNSIGNED NULL AFTER event_id,
    MODIFY COLUMN message_type VARCHAR(32) NOT NULL,
    MODIFY COLUMN audience VARCHAR(32) NOT NULL,
    MODIFY COLUMN created_by_portal_user_id INT UNSIGNED NULL;

ALTER TABLE notify_messages
    DROP CONSTRAINT IF EXISTS chk_notify_message_audience;

ALTER TABLE notify_messages
    ADD CONSTRAINT chk_notify_message_audience CHECK (
        (`audience` = 'class' AND `class_id` IS NOT NULL AND (`event_id` IS NOT NULL OR `message_type` = 'news'))
        OR (`audience` = 'event' AND `event_id` IS NOT NULL AND `class_id` IS NULL)
        OR (`audience` = 'news' AND `event_id` IS NULL AND `class_id` IS NULL)
        OR (`audience` = 'tournament' AND `tournament_id` IS NOT NULL AND `event_id` IS NULL AND `class_id` IS NULL)
    );

CREATE INDEX IF NOT EXISTS idx_nm_tournament
    ON notify_messages (tournament_id, status);

-- ---------------------------------------------------------------------------
-- 4. Allow 'practice_tree_tournament' subscription preference across tables
-- ---------------------------------------------------------------------------
ALTER TABLE notify_subscriptions
    MODIFY COLUMN subscription_type VARCHAR(40) NOT NULL;

ALTER TABLE notify_account_preferences
    MODIFY COLUMN subscription_type VARCHAR(40) NOT NULL;

ALTER TABLE notify_guest_preferences
    MODIFY COLUMN subscription_type VARCHAR(40) NOT NULL;

-- ---------------------------------------------------------------------------
-- 5. Tournament notification deduplication & Portal audit log
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS practice_tree_tournament_notifications (
    notification_id BIGINT UNSIGNED NOT NULL AUTO_INCREMENT,
    tournament_id INT UNSIGNED NOT NULL,
    notify_kind VARCHAR(40) NOT NULL,
    round_number TINYINT UNSIGNED NULL,
    match_id BIGINT UNSIGNED NULL,
    account_id INT UNSIGNED NULL,
    dedupe_key VARCHAR(120) NOT NULL,
    message_id BIGINT UNSIGNED NULL,
    title VARCHAR(200) NOT NULL,
    body VARCHAR(500) NOT NULL,
    recipient_accounts INT UNSIGNED NOT NULL DEFAULT 0,
    recipient_devices INT UNSIGNED NOT NULL DEFAULT 0,
    push_ready_devices INT UNSIGNED NOT NULL DEFAULT 0,
    created_by_portal_user_id INT UNSIGNED NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (notification_id),
    UNIQUE KEY uq_pt_notif_dedupe (dedupe_key),
    KEY idx_pt_notif_tournament (tournament_id, created_at)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
