import Foundation
import SQLite3

private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

extension SQLiteStore {
    internal static let taskSelectColumns = "id, title, created_at, notes, status, completed_at, cancelled_at, scheduled_start, scheduled_end, week_key, month_key, list_id, week_goal_id, parent_task_id, position, revision"

    internal func makeTask(from statement: OpaquePointer) throws -> TaskRecord {
        for index in [0, 1, 2, 3, 4, 14, 15] as [Int32] {
            guard sqlite3_column_type(statement, index) != SQLITE_NULL else {
                throw PlannerError.storageUnavailable
            }
        }
        guard let titleText = sqlite3_column_text(statement, 1),
              let notesText = sqlite3_column_text(statement, 3),
              let statusText = sqlite3_column_text(statement, 4),
              let status = TaskStatus(rawValue: String(cString: statusText)) else {
            throw PlannerError.storageUnavailable
        }
        return TaskRecord(
            id: sqlite3_column_int64(statement, 0),
            title: String(cString: titleText),
            createdAt: Date(timeIntervalSince1970: Double(sqlite3_column_int64(statement, 2))),
            notes: String(cString: notesText),
            status: status,
            completedAt: optionalDate(statement, 5),
            cancelledAt: optionalDate(statement, 6),
            scheduledStart: optionalString(statement, 7),
            scheduledEnd: optionalString(statement, 8),
            weekKey: optionalString(statement, 9),
            monthKey: optionalString(statement, 10),
            listID: optionalInt64(statement, 11),
            weekGoalID: optionalInt64(statement, 12),
            parentTaskID: optionalInt64(statement, 13),
            position: Int(sqlite3_column_int64(statement, 14)),
            revision: Int(sqlite3_column_int64(statement, 15))
        )
    }

    internal func fetchTaskRow(id: Int64) throws -> TaskRecord? {
        try withStatement("SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE id = ?") { statement in
            guard sqlite3_bind_int64(statement, 1, id) == SQLITE_OK else {
                throw PlannerError.storageUnavailable
            }
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                return try self.makeTask(from: statement)
            case SQLITE_DONE:
                return nil
            default:
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func requireTask(id: Int64) throws -> TaskRecord {
        guard let task = try fetchTaskRow(id: id) else {
            throw PlannerError.notFound
        }
        return task
    }

    internal func insertEvent(
        taskID: Int64, occurredAt: Int64, kind: String,
        oldStart: String? = nil, oldEnd: String? = nil,
        newStart: String? = nil, newEnd: String? = nil,
        oldValue: String? = nil, newValue: String? = nil
    ) throws {
        try withStatement("""
            INSERT INTO task_events(
                task_id, occurred_at, kind, old_start, old_end, new_start, new_end, old_value, new_value
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """) { statement in
            guard sqlite3_bind_int64(statement, 1, taskID) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 2, occurredAt) == SQLITE_OK,
                  bindText(kind, to: statement, at: 3),
                  bindText(oldStart, to: statement, at: 4),
                  bindText(oldEnd, to: statement, at: 5),
                  bindText(newStart, to: statement, at: 6),
                  bindText(newEnd, to: statement, at: 7),
                  bindText(oldValue, to: statement, at: 8),
                  bindText(newValue, to: statement, at: 9),
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func insert(title: String, at seconds: Int64) throws -> TaskRecord {
        try withTransaction {
            let id = try withStatement("""
                INSERT INTO tasks(title, created_at, position)
                VALUES (?, ?, (SELECT COALESCE(MAX(position), 0) + 1 FROM tasks))
                """) { statement in
                guard bindText(title, to: statement, at: 1),
                      sqlite3_bind_int64(statement, 2, seconds) == SQLITE_OK,
                      sqlite3_step(statement) == SQLITE_DONE else {
                    throw PlannerError.storageUnavailable
                }
                return sqlite3_last_insert_rowid(db)
            }
            try insertEvent(taskID: id, occurredAt: seconds, kind: "created")
            return try requireTask(id: id)
        }
    }

    internal func list() throws -> [TaskRecord] {
        try withStatement("SELECT \(SQLiteStore.taskSelectColumns) FROM tasks ORDER BY id DESC") { statement in
            var tasks: [TaskRecord] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    tasks.append(try self.makeTask(from: statement))
                case SQLITE_DONE:
                    return tasks
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }

    private func optionalString(_ statement: OpaquePointer, _ index: Int32) -> String? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL,
              let text = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: text)
    }

    private func optionalInt64(_ statement: OpaquePointer, _ index: Int32) -> Int64? {
        guard sqlite3_column_type(statement, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_int64(statement, index)
    }

    private func optionalDate(_ statement: OpaquePointer, _ index: Int32) -> Date? {
        optionalInt64(statement, index).map { Date(timeIntervalSince1970: Double($0)) }
    }

    private func bindText(_ value: String?, to statement: OpaquePointer, at index: Int32) -> Bool {
        guard let value else { return sqlite3_bind_null(statement, index) == SQLITE_OK }
        return sqlite3_bind_text(statement, index, value, -1, transient) == SQLITE_OK
    }
}
