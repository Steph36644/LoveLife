import Foundation
import SQLite3

extension SQLiteStore {
    internal func fetchEvents(taskID: Int64) throws -> [TaskEvent] {
        try withStatement("""
            SELECT id, task_id, occurred_at, kind, old_start, old_end,
                   new_start, new_end, old_value, new_value
            FROM task_events
            WHERE task_id = ?
            ORDER BY id ASC
            """) { statement in
            guard sqlite3_bind_int64(statement, 1, taskID) == SQLITE_OK else {
                throw PlannerError.storageUnavailable
            }
            var events: [TaskEvent] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    guard let kindText = sqlite3_column_text(statement, 3) else {
                        throw PlannerError.storageUnavailable
                    }
                    events.append(TaskEvent(
                        id: sqlite3_column_int64(statement, 0),
                        taskID: sqlite3_column_int64(statement, 1),
                        occurredAt: Date(timeIntervalSince1970: Double(sqlite3_column_int64(statement, 2))),
                        kind: String(cString: kindText),
                        oldStart: historyString(statement, 4),
                        oldEnd: historyString(statement, 5),
                        newStart: historyString(statement, 6),
                        newEnd: historyString(statement, 7),
                        oldValue: historyString(statement, 8),
                        newValue: historyString(statement, 9)
                    ))
                case SQLITE_DONE:
                    return events
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }
}

private func historyString(_ statement: OpaquePointer, _ index: Int32) -> String? {
    guard sqlite3_column_type(statement, index) != SQLITE_NULL,
          let text = sqlite3_column_text(statement, index) else { return nil }
    return String(cString: text)
}

extension SQLiteStore {
    internal func fetchMoveTraces(for day: String) throws -> [MoveTrace] {
        try withStatement("""
            SELECT e.id, e.task_id, t.title, e.old_start, e.old_end, e.new_start, e.new_end,
                   t.scheduled_start, t.scheduled_end, e.occurred_at, t.status
            FROM task_events e JOIN tasks t ON t.id = e.task_id
            WHERE e.id IN (
                SELECT MAX(e2.id) FROM task_events e2
                WHERE e2.kind = 'rescheduled' AND e2.old_start IS NOT NULL
                      AND e2.old_start <= ? AND e2.old_end >= ?
                GROUP BY e2.task_id
            )
            AND (t.scheduled_start IS NULL OR t.scheduled_end < ? OR t.scheduled_start > ?)
            ORDER BY e.id ASC
            """) { statement in
            for index in 1...4 {
                guard sqlite3_bind_text(statement, Int32(index), day, -1, historyTransient) == SQLITE_OK else {
                    throw PlannerError.storageUnavailable
                }
            }
            var traces: [MoveTrace] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    guard let titleText = sqlite3_column_text(statement, 2),
                          let statusText = sqlite3_column_text(statement, 10),
                          let status = TaskStatus(rawValue: String(cString: statusText)) else {
                        throw PlannerError.storageUnavailable
                    }
                    traces.append(MoveTrace(
                        id: sqlite3_column_int64(statement, 0),
                        taskID: sqlite3_column_int64(statement, 1),
                        title: String(cString: titleText),
                        oldStart: historyString(statement, 3),
                        oldEnd: historyString(statement, 4),
                        newStart: historyString(statement, 5),
                        newEnd: historyString(statement, 6),
                        currentScheduledStart: historyString(statement, 7),
                        currentScheduledEnd: historyString(statement, 8),
                        changedAt: Date(timeIntervalSince1970: Double(sqlite3_column_int64(statement, 9))),
                        currentStatus: status
                    ))
                case SQLITE_DONE:
                    return traces
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }
}

private let historyTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
