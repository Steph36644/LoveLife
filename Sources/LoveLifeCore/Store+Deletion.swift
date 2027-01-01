import Foundation
import SQLite3

extension SQLiteStore {
    internal func deleteTaskEvents(taskID: Int64) throws {
        try withStatement("DELETE FROM task_events WHERE task_id = ?") { statement in
            guard sqlite3_bind_int64(statement, 1, taskID) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func deleteTaskRow(id: Int64) throws {
        try withStatement("DELETE FROM tasks WHERE id = ?") { statement in
            guard sqlite3_bind_int64(statement, 1, id) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE,
                  sqlite3_changes(db) == 1 else {
                throw PlannerError.storageUnavailable
            }
        }
    }
}
