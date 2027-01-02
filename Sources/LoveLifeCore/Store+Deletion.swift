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

    internal func fetchTaskRows(ids: [Int64]) throws -> [TaskRecord] {
        guard !ids.isEmpty else { return [] }
        var result: [TaskRecord] = []
        for chunk in llBatchChunks(ids) {
            let sql = "SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE id IN (\(llBatchPlaceholders(chunk.count))) ORDER BY id ASC"
            result.append(contentsOf: try selectBatchTasks(sql: sql, chunk: chunk))
        }
        return result
    }

    internal func deleteTaskEvents(taskIDs: [Int64]) throws {
        guard !taskIDs.isEmpty else { return }
        for chunk in llBatchChunks(taskIDs) {
            let sql = "DELETE FROM task_events WHERE task_id IN (\(llBatchPlaceholders(chunk.count)))"
            _ = try executeBatchWrite(sql: sql, chunk: chunk)
        }
    }

    internal func deleteTaskRows(ids: [Int64]) throws {
        guard !ids.isEmpty else { return }
        for chunk in llBatchChunks(ids) {
            let placeholders = llBatchPlaceholders(chunk.count)
            _ = try executeBatchWrite(
                sql: "UPDATE tasks SET week_goal_id = NULL WHERE id IN (\(placeholders))",
                chunk: chunk
            )
            _ = try executeBatchWrite(
                sql: "UPDATE tasks SET parent_task_id = NULL WHERE id IN (\(placeholders))",
                chunk: chunk
            )
        }
        var totalChanges = 0
        for chunk in llBatchChunks(ids) {
            let sql = "DELETE FROM tasks WHERE id IN (\(llBatchPlaceholders(chunk.count)))"
            totalChanges += try executeBatchWrite(sql: sql, chunk: chunk)
        }
        guard totalChanges == ids.count else { throw PlannerError.storageUnavailable }
    }

    internal func fetchTasksWithWeekGoalIDs(_ goalIDs: [Int64]) throws -> [TaskRecord] {
        guard !goalIDs.isEmpty else { return [] }
        var result: [TaskRecord] = []
        for chunk in llBatchChunks(goalIDs) {
            let sql = "SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE week_goal_id IN (\(llBatchPlaceholders(chunk.count))) ORDER BY id ASC"
            result.append(contentsOf: try selectBatchTasks(sql: sql, chunk: chunk))
        }
        return result
    }

    internal func fetchTasksWithParentIDs(_ parentIDs: [Int64]) throws -> [TaskRecord] {
        guard !parentIDs.isEmpty else { return [] }
        var result: [TaskRecord] = []
        for chunk in llBatchChunks(parentIDs) {
            let sql = "SELECT \(SQLiteStore.taskSelectColumns) FROM tasks WHERE parent_task_id IN (\(llBatchPlaceholders(chunk.count))) ORDER BY id ASC"
            result.append(contentsOf: try selectBatchTasks(sql: sql, chunk: chunk))
        }
        return result
    }

    internal func clearWeekGoalLinks(taskIDs: [Int64]) throws {
        guard !taskIDs.isEmpty else { return }
        for chunk in llBatchChunks(taskIDs) {
            let sql = "UPDATE tasks SET week_goal_id = NULL, revision = revision + 1 WHERE id IN (\(llBatchPlaceholders(chunk.count)))"
            _ = try executeBatchWrite(sql: sql, chunk: chunk)
        }
    }

    internal func clearParentLinks(taskIDs: [Int64]) throws {
        guard !taskIDs.isEmpty else { return }
        for chunk in llBatchChunks(taskIDs) {
            let sql = "UPDATE tasks SET parent_task_id = NULL, revision = revision + 1 WHERE id IN (\(llBatchPlaceholders(chunk.count)))"
            _ = try executeBatchWrite(sql: sql, chunk: chunk)
        }
    }
}

private func llBatchChunks(_ ids: [Int64]) -> [[Int64]] {
    var chunks: [[Int64]] = []
    var start = 0
    while start < ids.count {
        let end = min(start + 500, ids.count)
        chunks.append(Array(ids[start..<end]))
        start = end
    }
    return chunks
}

private func llBatchPlaceholders(_ count: Int) -> String {
    Array(repeating: "?", count: count).joined(separator: ",")
}

private extension SQLiteStore {
    func selectBatchTasks(sql: String, chunk: [Int64]) throws -> [TaskRecord] {
        try withStatement(sql) { statement in
            for (index, id) in chunk.enumerated() {
                guard sqlite3_bind_int64(statement, Int32(index + 1), id) == SQLITE_OK else {
                    throw PlannerError.storageUnavailable
                }
            }
            var rows: [TaskRecord] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    rows.append(try self.makeTask(from: statement))
                case SQLITE_DONE:
                    return rows
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }

    func executeBatchWrite(sql: String, chunk: [Int64]) throws -> Int {
        try withStatement(sql) { statement in
            for (index, id) in chunk.enumerated() {
                guard sqlite3_bind_int64(statement, Int32(index + 1), id) == SQLITE_OK else {
                    throw PlannerError.storageUnavailable
                }
            }
            guard sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
            return Int(sqlite3_changes(db))
        }
    }
}
