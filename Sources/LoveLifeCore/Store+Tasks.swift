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

internal struct TaskInsertValues {
    internal let title: String
    internal let notes: String
    internal let createdAt: Int64
    internal let scheduledStart: String?
    internal let scheduledEnd: String?
    internal let weekKey: String?
    internal let monthKey: String?
    internal let listID: Int64?
    internal let weekGoalID: Int64?
    internal let parentTaskID: Int64?
    internal let position: Int

    internal init(
        title: String,
        notes: String,
        createdAt: Int64,
        scheduledStart: String?,
        scheduledEnd: String?,
        weekKey: String?,
        monthKey: String?,
        listID: Int64?,
        weekGoalID: Int64?,
        parentTaskID: Int64?,
        position: Int
    ) {
        self.title = title
        self.notes = notes
        self.createdAt = createdAt
        self.scheduledStart = scheduledStart
        self.scheduledEnd = scheduledEnd
        self.weekKey = weekKey
        self.monthKey = monthKey
        self.listID = listID
        self.weekGoalID = weekGoalID
        self.parentTaskID = parentTaskID
        self.position = position
    }
}

extension SQLiteStore {
    internal func insertFullTaskRow(values: TaskInsertValues) throws -> Int64 {
        try withStatement("""
            INSERT INTO tasks(
                title, notes, created_at, scheduled_start, scheduled_end,
                week_key, month_key, list_id, week_goal_id, parent_task_id, position
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            """) { statement in
            guard bindText(values.title, to: statement, at: 1),
                  bindText(values.notes, to: statement, at: 2),
                  sqlite3_bind_int64(statement, 3, values.createdAt) == SQLITE_OK,
                  bindText(values.scheduledStart, to: statement, at: 4),
                  bindText(values.scheduledEnd, to: statement, at: 5),
                  bindText(values.weekKey, to: statement, at: 6),
                  bindText(values.monthKey, to: statement, at: 7),
                  bindInteger(values.listID, to: statement, at: 8),
                  bindInteger(values.weekGoalID, to: statement, at: 9),
                  bindInteger(values.parentTaskID, to: statement, at: 10),
                  sqlite3_bind_int64(statement, 11, Int64(values.position)) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
            return sqlite3_last_insert_rowid(db)
        }
    }

    internal func updateTaskColumns(
        id: Int64,
        title: String,
        notes: String,
        at _: Int64
    ) throws {
        try withStatement("""
            UPDATE tasks
            SET title = ?, notes = ?, revision = revision + 1
            WHERE id = ?
            """) { statement in
            guard bindText(title, to: statement, at: 1),
                  bindText(notes, to: statement, at: 2),
                  sqlite3_bind_int64(statement, 3, id) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func updateTaskStatus(
        id: Int64,
        status: TaskStatus,
        completedAt: Int64?,
        cancelledAt: Int64?
    ) throws {
        try withStatement("""
            UPDATE tasks
            SET status = ?, completed_at = ?, cancelled_at = ?, revision = revision + 1
            WHERE id = ?
            """) { statement in
            guard bindText(status.rawValue, to: statement, at: 1),
                  bindInteger(completedAt, to: statement, at: 2),
                  bindInteger(cancelledAt, to: statement, at: 3),
                  sqlite3_bind_int64(statement, 4, id) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func requireActiveList(id: Int64) throws {
        try withStatement("SELECT kind, archived FROM collections WHERE id = ?") { statement in
            guard sqlite3_bind_int64(statement, 1, id) == SQLITE_OK else {
                throw PlannerError.storageUnavailable
            }
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                guard let kindText = sqlite3_column_text(statement, 0) else {
                    throw PlannerError.storageUnavailable
                }
                guard String(cString: kindText) == CollectionKind.list.rawValue,
                      sqlite3_column_int(statement, 1) == 0 else {
                    throw PlannerError.invalidList
                }
            case SQLITE_DONE:
                throw PlannerError.notFound
            default:
                throw PlannerError.storageUnavailable
            }
        }
    }

    private func bindInteger(_ value: Int64?, to statement: OpaquePointer, at index: Int32) -> Bool {
        guard let value else { return sqlite3_bind_null(statement, index) == SQLITE_OK }
        return sqlite3_bind_int64(statement, index, value) == SQLITE_OK
    }
}

extension SQLiteStore {
    internal func fetchTasksOverlappingDay(_ day: String) throws -> [TaskRecord] {
        try fetchTaskList("""
            SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
            WHERE scheduled_start IS NOT NULL AND scheduled_start <= ? AND scheduled_end >= ?
            ORDER BY position ASC, id ASC
            """) { statement in
            bindText(day, to: statement, at: 1) && bindText(day, to: statement, at: 2)
        }
    }

    internal func fetchTasksInRange(from: String, to: String) throws -> [TaskRecord] {
        try fetchTaskList("""
            SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
            WHERE scheduled_start <= ? AND scheduled_end >= ?
            ORDER BY scheduled_start ASC, position ASC, id ASC
            """) { statement in
            bindText(to, to: statement, at: 1) && bindText(from, to: statement, at: 2)
        }
    }

    internal func fetchOverdueTasks(beforeToday today: String) throws -> [TaskRecord] {
        try fetchTaskList("""
            SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
            WHERE status = 'open' AND scheduled_end IS NOT NULL AND scheduled_end < ?
            ORDER BY scheduled_end ASC, position ASC, id ASC
            """) { statement in
            bindText(today, to: statement, at: 1)
        }
    }

    internal func fetchTasksByWeekKey(_ week: String) throws -> [TaskRecord] {
        try fetchTaskList("""
            SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
            WHERE week_key = ?
            ORDER BY position ASC, id ASC
            """) { statement in
            bindText(week, to: statement, at: 1)
        }
    }

    internal func fetchTasksByMonthKey(_ month: String) throws -> [TaskRecord] {
        try fetchTaskList("""
            SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
            WHERE month_key = ?
            ORDER BY position ASC, id ASC
            """) { statement in
            bindText(month, to: statement, at: 1)
        }
    }

    internal func fetchTasksByScope(_ scope: TaskScope) throws -> [TaskRecord] {
        switch scope {
        case .inbox:
            return try fetchTaskList("""
                SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
                WHERE list_id IS NULL
                ORDER BY position ASC, id ASC
                """) { _ in true }
        case .day(let day):
            return try fetchTasksOverlappingDay(day)
        case .week(let week):
            return try fetchTasksByWeekKey(week)
        case .month(let month):
            return try fetchTasksByMonthKey(month)
        case .list(let listID):
            return try fetchTaskList("""
                SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
                WHERE list_id = ?
                ORDER BY position ASC, id ASC
                """) { statement in
                sqlite3_bind_int64(statement, 1, listID) == SQLITE_OK
            }
        }
    }

    internal func updateSchedule(
        taskID: Int64,
        start: String?,
        end: String?,
        at _: Int64
    ) throws {
        try withStatement("""
            UPDATE tasks
            SET scheduled_start = ?, scheduled_end = ?, revision = revision + 1
            WHERE id = ?
            """) { statement in
            guard bindText(start, to: statement, at: 1),
                  bindText(end, to: statement, at: 2),
                  sqlite3_bind_int64(statement, 3, taskID) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func updatePosition(taskID: Int64, position: Int) throws {
        try withStatement("""
            UPDATE tasks
            SET position = ?, revision = revision + 1
            WHERE id = ? AND position <> ?
            """) { statement in
            guard sqlite3_bind_int64(statement, 1, Int64(position)) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 2, taskID) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 3, Int64(position)) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func updateWeekKey(taskID: Int64, weekKey: String?) throws {
        try updateTaskKey(
            sql: "UPDATE tasks SET week_key = ?, revision = revision + 1 WHERE id = ?",
            taskID: taskID,
            value: weekKey
        )
    }

    internal func updateMonthKey(taskID: Int64, monthKey: String?) throws {
        try updateTaskKey(
            sql: "UPDATE tasks SET month_key = ?, revision = revision + 1 WHERE id = ?",
            taskID: taskID,
            value: monthKey
        )
    }

    private func updateTaskKey(sql: String, taskID: Int64, value: String?) throws {
        try withStatement(sql) { statement in
            guard bindText(value, to: statement, at: 1),
                  sqlite3_bind_int64(statement, 2, taskID) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    private func fetchTaskList(
        _ sql: String,
        bind: (OpaquePointer) -> Bool
    ) throws -> [TaskRecord] {
        try withStatement(sql) { statement in
            guard bind(statement) else { throw PlannerError.storageUnavailable }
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
}

extension SQLiteStore {
    internal func updateWeekGoal(taskID: Int64, goalID: Int64?) throws {
        try withStatement("""
            UPDATE tasks SET week_goal_id = ?, revision = revision + 1 WHERE id = ?
            """) { statement in
            guard bindInteger(goalID, to: statement, at: 1),
                  sqlite3_bind_int64(statement, 2, taskID) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func updateParent(taskID: Int64, parentID: Int64?) throws {
        try withStatement("""
            UPDATE tasks SET parent_task_id = ?, revision = revision + 1 WHERE id = ?
            """) { statement in
            guard bindInteger(parentID, to: statement, at: 1),
                  sqlite3_bind_int64(statement, 2, taskID) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func hasChildTasks(taskID: Int64) throws -> Bool {
        try withStatement("SELECT EXISTS(SELECT 1 FROM tasks WHERE parent_task_id = ?)") { statement in
            guard sqlite3_bind_int64(statement, 1, taskID) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_ROW else {
                throw PlannerError.storageUnavailable
            }
            return sqlite3_column_int(statement, 0) != 0
        }
    }

    internal func fetchLinkedActions(goalID: Int64) throws -> [TaskRecord] {
        try fetchTaskList("""
            SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
            WHERE week_goal_id = ?
            ORDER BY scheduled_start IS NULL ASC, scheduled_start ASC, position ASC, id ASC
            """) { statement in
            sqlite3_bind_int64(statement, 1, goalID) == SQLITE_OK
        }
    }

    internal func fetchSubtasks(parentID: Int64) throws -> [TaskRecord] {
        try fetchTaskList("""
            SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
            WHERE parent_task_id = ?
            ORDER BY position ASC, id ASC
            """) { statement in
            sqlite3_bind_int64(statement, 1, parentID) == SQLITE_OK
        }
    }
}
