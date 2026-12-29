import Foundation
import SQLite3

private let collectionTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

extension SQLiteStore {
    internal func insertCollection(
        kind: CollectionKind, name: String, parentID: Int64?, position: Int, at seconds: Int64
    ) throws -> CollectionRecord {
        let id = try withStatement("""
            INSERT INTO collections(kind, parent_id, name, archived, position, created_at)
            VALUES (?, ?, ?, 0, ?, ?)
            """) { statement in
            guard bindCollectionText(kind.rawValue, to: statement, at: 1),
                  bindCollectionID(parentID, to: statement, at: 2),
                  bindCollectionText(name, to: statement, at: 3),
                  sqlite3_bind_int64(statement, 4, Int64(position)) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 5, seconds) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
            return sqlite3_last_insert_rowid(db)
        }
        return try requireCollection(id: id)
    }

    internal func fetchCollectionRow(id: Int64) throws -> CollectionRecord? {
        try withStatement("""
            SELECT id, kind, parent_id, name, archived, position, created_at
            FROM collections WHERE id = ?
            """) { statement in
            guard sqlite3_bind_int64(statement, 1, id) == SQLITE_OK else {
                throw PlannerError.storageUnavailable
            }
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                return try makeCollection(from: statement)
            case SQLITE_DONE:
                return nil
            default:
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func requireCollection(id: Int64) throws -> CollectionRecord {
        guard let collection = try fetchCollectionRow(id: id) else {
            throw PlannerError.notFound
        }
        return collection
    }

    internal func updateCollectionName(id: Int64, name: String) throws -> CollectionRecord {
        try withStatement("UPDATE collections SET name = ? WHERE id = ?") { statement in
            guard bindCollectionText(name, to: statement, at: 1),
                  sqlite3_bind_int64(statement, 2, id) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
        return try requireCollection(id: id)
    }

    internal func updateCollectionParent(
        id: Int64, newParentID: Int64?, position: Int
    ) throws -> CollectionRecord {
        try withStatement("UPDATE collections SET parent_id = ?, position = ? WHERE id = ?") { statement in
            guard bindCollectionID(newParentID, to: statement, at: 1),
                  sqlite3_bind_int64(statement, 2, Int64(position)) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 3, id) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
        return try requireCollection(id: id)
    }

    internal func setCollectionArchivedFlag(id: Int64, archived: Bool) throws -> CollectionRecord {
        try withStatement("UPDATE collections SET archived = ? WHERE id = ?") { statement in
            guard sqlite3_bind_int64(statement, 1, archived ? 1 : 0) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 2, id) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
        return try requireCollection(id: id)
    }

    internal func fetchCollections(includeArchived: Bool) throws -> [CollectionRecord] {
        try withStatement("""
            SELECT id, kind, parent_id, name, archived, position, created_at
            FROM collections
            WHERE (? != 0 OR archived = 0)
            ORDER BY position ASC, id ASC
            """) { statement in
            guard sqlite3_bind_int64(statement, 1, includeArchived ? 1 : 0) == SQLITE_OK else {
                throw PlannerError.storageUnavailable
            }
            var collections: [CollectionRecord] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    collections.append(try makeCollection(from: statement))
                case SQLITE_DONE:
                    return collections
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }

    internal func maxSiblingPosition(parentID: Int64?) throws -> Int {
        try withStatement("""
            SELECT COALESCE(MAX(position), 0) FROM collections WHERE parent_id IS ?
            """) { statement in
            guard bindCollectionID(parentID, to: statement, at: 1),
                  sqlite3_step(statement) == SQLITE_ROW else {
                throw PlannerError.storageUnavailable
            }
            return Int(sqlite3_column_int64(statement, 0))
        }
    }

    internal func fetchTasksWhereListID(listID: Int64) throws -> [TaskRecord] {
        try fetchTasksForListQuery("""
            SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
            WHERE list_id = ? ORDER BY position ASC, id ASC
            """) { statement in
            sqlite3_bind_int64(statement, 1, listID) == SQLITE_OK
        }
    }

    internal func fetchInboxTasks() throws -> [TaskRecord] {
        try fetchTasksForListQuery("""
            SELECT \(SQLiteStore.taskSelectColumns) FROM tasks
            WHERE list_id IS NULL ORDER BY position ASC, id ASC
            """) { _ in true }
    }

    internal func updateTaskListIDInStore(taskID: Int64, listID: Int64?, at _: Int64) throws {
        try withStatement("UPDATE tasks SET list_id = ?, revision = revision + 1 WHERE id = ?") { statement in
            guard bindCollectionID(listID, to: statement, at: 1),
                  sqlite3_bind_int64(statement, 2, taskID) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    private func fetchTasksForListQuery(
        _ sql: String, bind: (OpaquePointer) -> Bool
    ) throws -> [TaskRecord] {
        try withStatement(sql) { statement in
            guard bind(statement) else { throw PlannerError.storageUnavailable }
            var tasks: [TaskRecord] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    tasks.append(try makeTask(from: statement))
                case SQLITE_DONE:
                    return tasks
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }

    internal func makeCollection(from statement: OpaquePointer) throws -> CollectionRecord {
        for index in [0, 1, 3, 4, 5, 6] as [Int32] {
            guard sqlite3_column_type(statement, index) != SQLITE_NULL else {
                throw PlannerError.storageUnavailable
            }
        }
        guard let kindText = sqlite3_column_text(statement, 1),
              let kind = CollectionKind(rawValue: String(cString: kindText)),
              let nameText = sqlite3_column_text(statement, 3) else {
            throw PlannerError.storageUnavailable
        }
        let parentID: Int64? = sqlite3_column_type(statement, 2) == SQLITE_NULL
            ? nil : sqlite3_column_int64(statement, 2)
        return CollectionRecord(
            id: sqlite3_column_int64(statement, 0),
            kind: kind,
            parentID: parentID,
            name: String(cString: nameText),
            archived: sqlite3_column_int64(statement, 4) != 0,
            position: Int(sqlite3_column_int64(statement, 5)),
            createdAt: Date(timeIntervalSince1970: Double(sqlite3_column_int64(statement, 6)))
        )
    }
}

private func bindCollectionText(_ value: String, to statement: OpaquePointer, at index: Int32) -> Bool {
    sqlite3_bind_text(statement, index, value, -1, collectionTransient) == SQLITE_OK
}

private func bindCollectionID(_ value: Int64?, to statement: OpaquePointer, at index: Int32) -> Bool {
    guard let value else { return sqlite3_bind_null(statement, index) == SQLITE_OK }
    return sqlite3_bind_int64(statement, index, value) == SQLITE_OK
}
