import Foundation

private let v1SQL = """
CREATE TABLE tasks (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    title TEXT NOT NULL CHECK(length(title) > 0),
    created_at INTEGER NOT NULL
) STRICT;
"""

private let collectionsDDL = """
CREATE TABLE collections (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    kind TEXT NOT NULL CHECK(kind IN ('folder', 'list')),
    parent_id INTEGER REFERENCES collections(id) ON DELETE RESTRICT,
    name TEXT NOT NULL CHECK(length(name) > 0 AND instr(name, char(0)) = 0),
    archived INTEGER NOT NULL DEFAULT 0 CHECK(archived IN (0, 1)),
    position INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
) STRICT;
CREATE INDEX idx_collections_parent ON collections(parent_id, archived, position, id);
"""

private let tasksV2AlterDDL = """
ALTER TABLE tasks ADD COLUMN notes TEXT NOT NULL DEFAULT '';
ALTER TABLE tasks ADD COLUMN status TEXT NOT NULL DEFAULT 'open' CHECK(status IN ('open', 'completed', 'cancelled'));
ALTER TABLE tasks ADD COLUMN completed_at INTEGER;
ALTER TABLE tasks ADD COLUMN cancelled_at INTEGER;
ALTER TABLE tasks ADD COLUMN scheduled_start TEXT;
ALTER TABLE tasks ADD COLUMN scheduled_end TEXT;
ALTER TABLE tasks ADD COLUMN week_key TEXT;
ALTER TABLE tasks ADD COLUMN month_key TEXT;
ALTER TABLE tasks ADD COLUMN list_id INTEGER REFERENCES collections(id) ON DELETE RESTRICT;
ALTER TABLE tasks ADD COLUMN week_goal_id INTEGER REFERENCES tasks(id) ON DELETE RESTRICT;
ALTER TABLE tasks ADD COLUMN parent_task_id INTEGER REFERENCES tasks(id) ON DELETE RESTRICT;
ALTER TABLE tasks ADD COLUMN position INTEGER NOT NULL DEFAULT 0;
ALTER TABLE tasks ADD COLUMN revision INTEGER NOT NULL DEFAULT 1;
CREATE INDEX idx_tasks_schedule ON tasks(scheduled_start, scheduled_end, status);
CREATE INDEX idx_tasks_week ON tasks(week_key, position, id);
CREATE INDEX idx_tasks_month ON tasks(month_key, position, id);
CREATE INDEX idx_tasks_list ON tasks(list_id, position, id);
CREATE INDEX idx_tasks_goal ON tasks(week_goal_id);
CREATE INDEX idx_tasks_parent ON tasks(parent_task_id);
"""

private let scheduleTriggersDDL = """
CREATE TRIGGER tasks_schedule_insert BEFORE INSERT ON tasks BEGIN
    SELECT CASE WHEN (NEW.scheduled_start IS NULL) != (NEW.scheduled_end IS NULL)
                   OR (NEW.scheduled_start IS NOT NULL AND NEW.scheduled_end < NEW.scheduled_start)
                THEN RAISE(ABORT, 'invalid schedule') END;
END;
CREATE TRIGGER tasks_schedule_update BEFORE UPDATE OF scheduled_start, scheduled_end ON tasks BEGIN
    SELECT CASE WHEN (NEW.scheduled_start IS NULL) != (NEW.scheduled_end IS NULL)
                   OR (NEW.scheduled_start IS NOT NULL AND NEW.scheduled_end < NEW.scheduled_start)
                THEN RAISE(ABORT, 'invalid schedule') END;
END;
"""

private let periodsDDL = """
CREATE TABLE period_records (
    period_type TEXT NOT NULL CHECK(period_type IN ('day', 'week', 'month')),
    period_key TEXT NOT NULL,
    review_text TEXT NOT NULL DEFAULT '',
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (period_type, period_key)
) STRICT, WITHOUT ROWID;
CREATE TABLE period_numbers (
    period_type TEXT NOT NULL CHECK(period_type IN ('week', 'month')),
    period_key TEXT NOT NULL,
    field_name TEXT NOT NULL CHECK(length(field_name) > 0),
    value REAL NOT NULL,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (period_type, period_key, field_name)
) STRICT, WITHOUT ROWID;
"""

private let historyDDL = """
CREATE TABLE task_events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    task_id INTEGER NOT NULL REFERENCES tasks(id) ON DELETE RESTRICT,
    occurred_at INTEGER NOT NULL,
    kind TEXT NOT NULL CHECK(kind IN (
        'created', 'rescheduled', 'status_changed', 'details_updated',
        'list_changed', 'goal_changed', 'parent_changed'
    )),
    old_start TEXT, old_end TEXT, new_start TEXT, new_end TEXT,
    old_value TEXT, new_value TEXT
) STRICT;
CREATE INDEX idx_task_events_task ON task_events(task_id, id);
CREATE INDEX idx_task_events_kind ON task_events(kind, old_start, old_end);
"""

private let v2SQL = collectionsDDL + tasksV2AlterDDL + scheduleTriggersDDL + periodsDDL + historyDDL

extension SQLiteStore {
    internal static let v1Migrations: [String] = [v1SQL]
    internal static let migrations: [String] = [v1SQL, v2SQL]
}
