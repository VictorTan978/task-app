-- TiDB baseline: the schema that db/migration V1..V15 produces on MySQL 8.4, created in one go for TiDB Cloud.
-- Used only when SPRING_FLYWAY_LOCATIONS=classpath:db/migration-tidb (see README.md in this folder).
-- Differences from MySQL (everything else is identical):
--   * V3 is skipped (utf8mb4_0900_as_ci is rejected by TiDB; V4 reverts it anyway).
--   * lists.personal_owner_id: generated column + UNIQUE KEY instead of the expression index on IF(...).
--   * CHECK constraints are kept but TiDB only enforces them when tidb_enable_check_constraint = ON.

CREATE TABLE users (
    id                   BIGINT       NOT NULL AUTO_INCREMENT,
    email                VARCHAR(254) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL,
    password_hash        VARCHAR(60)  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NULL,
    display_name         VARCHAR(50)  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL,
    created_at           DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    sessions_valid_after DATETIME(6)  NULL,
    email_verified_at    DATETIME(6)  NULL,
    role                 VARCHAR(16)  CHARACTER SET ascii COLLATE ascii_bin NOT NULL DEFAULT 'USER',
    disabled_at          DATETIME(6)  NULL,
    time_zone            VARCHAR(64)  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NULL,
    reminder_emails      TINYINT(1)   NOT NULL DEFAULT 1,
    PRIMARY KEY (id),
    UNIQUE KEY uk_users_email (email),
    UNIQUE KEY uk_users_display_name (display_name),
    CONSTRAINT ck_users_role CHECK (role IN ('USER', 'ADMIN', 'SUPER_ADMIN')),
    CONSTRAINT ck_users_time_zone_length CHECK (time_zone IS NULL OR char_length(time_zone) BETWEEN 1 AND 64)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE lists (
    id                BIGINT       NOT NULL AUTO_INCREMENT,
    owner_id          BIGINT       NOT NULL,
    name              VARCHAR(100) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL,
    personal          TINYINT(1)   NOT NULL DEFAULT 0,
    created_at        DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    -- TiDB: replaces the MySQL expression index UNIQUE ((IF(personal, owner_id, NULL))). NULL for non-personal lists,
    -- so several shared lists per owner are fine, but only one personal list per owner. Not mapped by the entity.
    personal_owner_id BIGINT       GENERATED ALWAYS AS (IF(personal, owner_id, NULL)) VIRTUAL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_lists_one_personal_per_owner (personal_owner_id),
    KEY ix_lists_owner_name (owner_id, name, id),
    CONSTRAINT fk_lists_owner FOREIGN KEY (owner_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT ck_lists_name_length CHECK (char_length(name) BETWEEN 1 AND 100)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE tasks (
    id               BIGINT        NOT NULL AUTO_INCREMENT,
    owner_id         BIGINT        NULL,
    list_id          BIGINT        NOT NULL,
    title            VARCHAR(200)  NOT NULL,
    description      VARCHAR(2000) NULL,
    priority         VARCHAR(16)   CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL DEFAULT 'NONE',
    status           VARCHAR(16)   CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL DEFAULT 'TODO',
    done             TINYINT(1)    NOT NULL DEFAULT 0,
    due_date         DATE          NULL,
    due_time         TIME          NULL,
    repeat_frequency VARCHAR(8)    CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NULL,
    repeat_weekdays  TINYINT UNSIGNED NULL,
    repeat_anchor    DATE          NULL,
    created_at       DATETIME(6)   NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    updated_at       DATETIME(6)   NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    deleted_at       DATETIME(6)   NULL,
    deleted_by       BIGINT        NULL,
    position         BIGINT        NULL,
    PRIMARY KEY (id),
    INDEX ix_tasks_owner_done_created (owner_id, done, created_at DESC, id DESC),
    INDEX ix_tasks_owner_status_created (owner_id, status, created_at DESC, id DESC),
    INDEX ix_tasks_list_done_created (list_id, done, created_at DESC, id DESC),
    INDEX ix_tasks_list_status_created (list_id, status, created_at DESC, id DESC),
    INDEX ix_tasks_list_deleted (list_id, deleted_at, id),
    INDEX ix_tasks_deleted (deleted_at, id),
    INDEX ix_tasks_deleted_by (deleted_by),
    INDEX ix_tasks_list_position (list_id, deleted_at, position),
    CONSTRAINT fk_tasks_deleted_by FOREIGN KEY (deleted_by) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT fk_tasks_list FOREIGN KEY (list_id) REFERENCES lists (id) ON DELETE CASCADE,
    CONSTRAINT fk_tasks_owner FOREIGN KEY (owner_id) REFERENCES users (id) ON DELETE SET NULL,
    CONSTRAINT ck_tasks_title_not_empty CHECK (char_length(title) > 0),
    CONSTRAINT ck_tasks_description_not_empty CHECK (description IS NULL OR char_length(description) > 0),
    CONSTRAINT ck_tasks_priority CHECK (priority IN ('NONE', 'LOW', 'MEDIUM', 'HIGH')),
    CONSTRAINT ck_tasks_status CHECK (status IN ('TODO', 'IN_PROGRESS', 'DONE')),
    CONSTRAINT ck_tasks_status_matches_done CHECK ((status = 'DONE') = done),
    CONSTRAINT ck_tasks_due_time_needs_date CHECK (due_time IS NULL OR due_date IS NOT NULL),
    CONSTRAINT ck_tasks_repeat_frequency CHECK (
        repeat_frequency IS NULL OR repeat_frequency IN ('DAILY', 'WEEKLY', 'MONTHLY', 'YEARLY')),
    CONSTRAINT ck_tasks_repeat_shape CHECK (
        (repeat_frequency IS NULL AND repeat_weekdays IS NULL AND repeat_anchor IS NULL)
        OR (repeat_frequency IS NOT NULL AND repeat_anchor IS NOT NULL AND due_date IS NOT NULL
            AND ((repeat_frequency = 'WEEKLY' AND repeat_weekdays IS NOT NULL AND repeat_weekdays BETWEEN 1 AND 127)
                 OR (repeat_frequency <> 'WEEKLY' AND repeat_weekdays IS NULL))))
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE tags (
    id       BIGINT      NOT NULL AUTO_INCREMENT,
    owner_id BIGINT      NOT NULL,
    list_id  BIGINT      NOT NULL,
    name     VARCHAR(30) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_tags_list_name (list_id, name),
    KEY ix_tags_owner (owner_id),
    CONSTRAINT fk_tags_list FOREIGN KEY (list_id) REFERENCES lists (id) ON DELETE CASCADE,
    CONSTRAINT fk_tags_owner FOREIGN KEY (owner_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT ck_tags_name_length CHECK (char_length(name) BETWEEN 1 AND 30),
    CONSTRAINT ck_tags_name_spaces CHECK (
        (name COLLATE utf8mb4_0900_bin) NOT LIKE ' %'
        AND (name COLLATE utf8mb4_0900_bin) NOT LIKE '% '
        AND (name COLLATE utf8mb4_0900_bin) NOT LIKE '%  %'),
    CONSTRAINT ck_tags_name_chars CHECK (NOT REGEXP_LIKE(name, '[,[:cntrl:]]', 'c'))
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE task_tags (
    task_id BIGINT NOT NULL,
    tag_id  BIGINT NOT NULL,
    PRIMARY KEY (task_id, tag_id),
    KEY ix_task_tags_tag_task (tag_id, task_id),
    CONSTRAINT fk_task_tags_tag FOREIGN KEY (tag_id) REFERENCES tags (id) ON DELETE CASCADE,
    CONSTRAINT fk_task_tags_task FOREIGN KEY (task_id) REFERENCES tasks (id) ON DELETE CASCADE
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE remember_me_tokens (
    series_hash         BINARY(32)  NOT NULL,
    user_id             BIGINT      NOT NULL,
    token_hash          BINARY(32)  NOT NULL,
    previous_token_hash BINARY(32)  NULL,
    rotated_at          DATETIME(6) NULL,
    expires_at          DATETIME(6) NOT NULL,
    created_at          DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (series_hash),
    KEY ix_remember_me_tokens_user (user_id),
    CONSTRAINT fk_remember_me_tokens_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT ck_remember_me_tokens_rotation CHECK ((previous_token_hash IS NULL) = (rotated_at IS NULL))
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE email_tokens (
    token_hash BINARY(32)  NOT NULL,
    user_id    BIGINT      NOT NULL,
    purpose    VARCHAR(20) NOT NULL,
    expires_at DATETIME(6) NOT NULL,
    used_at    DATETIME(6) NULL,
    created_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (token_hash),
    KEY ix_email_tokens_user (user_id),
    CONSTRAINT fk_email_tokens_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT ck_email_tokens_purpose CHECK (purpose IN ('VERIFY_EMAIL', 'RESET_PASSWORD'))
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE user_connections (
    id               BIGINT       NOT NULL AUTO_INCREMENT,
    user_id          BIGINT       NOT NULL,
    provider         VARCHAR(20)  CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    provider_subject VARCHAR(255) CHARACTER SET ascii COLLATE ascii_bin NOT NULL,
    provider_email   VARCHAR(254) NOT NULL,
    created_at       DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY uk_user_connections_provider_subject (provider, provider_subject),
    UNIQUE KEY uk_user_connections_user_provider (user_id, provider),
    CONSTRAINT fk_user_connections_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT ck_user_connections_provider CHECK (provider IN ('google'))
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE list_members (
    list_id   BIGINT      NOT NULL,
    user_id   BIGINT      NOT NULL,
    joined_at DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (list_id, user_id),
    KEY ix_list_members_user (user_id, list_id),
    CONSTRAINT fk_list_members_list FOREIGN KEY (list_id) REFERENCES lists (id) ON DELETE CASCADE,
    CONSTRAINT fk_list_members_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE list_invitations (
    id         BIGINT       NOT NULL AUTO_INCREMENT,
    list_id    BIGINT       NOT NULL,
    email      VARCHAR(254) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_ai_ci NOT NULL,
    invited_at DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    expires_at DATETIME(6)  NOT NULL,
    PRIMARY KEY (id),
    UNIQUE KEY uk_list_invitations_list_email (list_id, email),
    KEY ix_list_invitations_email_expires (email, expires_at),
    CONSTRAINT fk_list_invitations_list FOREIGN KEY (list_id) REFERENCES lists (id) ON DELETE CASCADE,
    CONSTRAINT ck_list_invitations_email_length CHECK (char_length(email) BETWEEN 3 AND 254),
    CONSTRAINT ck_list_invitations_expiry CHECK (expires_at > invited_at)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE reminders (
    id              BIGINT      NOT NULL AUTO_INCREMENT,
    task_id         BIGINT      NOT NULL,
    user_id         BIGINT      NOT NULL,
    reminder_offset VARCHAR(16) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL,
    fire_at         DATETIME(6) NOT NULL,
    status          VARCHAR(16) CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL DEFAULT 'PENDING',
    attempts        SMALLINT    NOT NULL DEFAULT 0,
    next_attempt_at DATETIME(6) NOT NULL,
    notified_at     DATETIME(6) NULL,
    created_at      DATETIME(6) NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    UNIQUE KEY uk_reminders_task_user (task_id, user_id),
    KEY ix_reminders_claim (status, next_attempt_at),
    KEY ix_reminders_user (user_id, task_id),
    CONSTRAINT fk_reminders_task FOREIGN KEY (task_id) REFERENCES tasks (id) ON DELETE CASCADE,
    CONSTRAINT fk_reminders_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT ck_reminders_offset CHECK (reminder_offset IN ('AT_DUE', 'TEN_MINUTES', 'ONE_HOUR', 'ONE_DAY', 'ON_THE_DAY')),
    CONSTRAINT ck_reminders_status CHECK (status IN ('PENDING', 'SENT', 'SKIPPED', 'FAILED')),
    CONSTRAINT ck_reminders_attempts CHECK (attempts >= 0)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;

CREATE TABLE notifications (
    id         BIGINT       NOT NULL AUTO_INCREMENT,
    user_id    BIGINT       NOT NULL,
    task_id    BIGINT       NULL,
    type       VARCHAR(16)  CHARACTER SET utf8mb4 COLLATE utf8mb4_0900_bin NOT NULL DEFAULT 'REMINDER',
    title      VARCHAR(200) NOT NULL,
    due_date   DATE         NOT NULL,
    due_time   TIME         NULL,
    late       TINYINT(1)   NOT NULL DEFAULT 0,
    read_at    DATETIME(6)  NULL,
    created_at DATETIME(6)  NOT NULL DEFAULT CURRENT_TIMESTAMP(6),
    PRIMARY KEY (id),
    INDEX ix_notifications_user_created (user_id, created_at DESC, id DESC),
    INDEX ix_notifications_user_unread (user_id, read_at),
    INDEX ix_notifications_created (created_at),
    INDEX ix_notifications_task (task_id),
    CONSTRAINT fk_notifications_task FOREIGN KEY (task_id) REFERENCES tasks (id) ON DELETE SET NULL,
    CONSTRAINT fk_notifications_user FOREIGN KEY (user_id) REFERENCES users (id) ON DELETE CASCADE,
    CONSTRAINT ck_notifications_type CHECK (type IN ('REMINDER')),
    CONSTRAINT ck_notifications_title_not_empty CHECK (char_length(title) > 0)
) ENGINE = InnoDB DEFAULT CHARSET = utf8mb4 COLLATE = utf8mb4_0900_ai_ci;
