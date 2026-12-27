import Foundation
import SQLite3

/// One short-lived connection per service operation. SQL never crosses this boundary.
final class SQLiteStore {
    private let db: OpaquePointer

    init(url: URL, migrations: [String] = SQLiteStore.migrations) throws {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw PlannerError.storageUnavailable
        }

        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw PlannerError.storageUnavailable
        }
        db = handle
        sqlite3_busy_timeout(db, 3_000)
        try execute("PRAGMA foreign_keys = ON")
        try migrate(using: migrations)
    }

    deinit { sqlite3_close(db) }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw PlannerError.storageUnavailable
        }
    }

    private func withStatement<T>(
        _ sql: String, _ body: (OpaquePointer) throws -> T
    ) throws -> T {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else { throw PlannerError.storageUnavailable }
        defer { sqlite3_finalize(statement) }
        return try body(statement)
    }

    private func integer(_ sql: String) throws -> Int {
        try withStatement(sql) { statement in
            guard sqlite3_step(statement) == SQLITE_ROW else { throw PlannerError.storageUnavailable }
            return Int(sqlite3_column_int64(statement, 0))
        }
    }

    // "LVLF" distinguishes this store from other SQLite files in an overridden directory.
    private static let applicationID = 0x4C564C46
    static let migrations = [
        """
        CREATE TABLE tasks (
            id INTEGER PRIMARY KEY AUTOINCREMENT,
            title TEXT NOT NULL CHECK(length(title) > 0),
            created_at INTEGER NOT NULL
        ) STRICT;
        """,
    ]

    private func migrate(using migrations: [String]) throws {
        let latest = migrations.count
        if try integer("PRAGMA user_version") == latest {
            guard try integer("PRAGMA application_id") == Self.applicationID else {
                throw PlannerError.incompatibleDatabase
            }
            return
        }
        try execute("BEGIN IMMEDIATE")
        do {
            // Another process may have initialized the store while we waited for the lock.
            let version = try integer("PRAGMA user_version")
            let appID = try integer("PRAGMA application_id")
            guard (0...latest).contains(version) else { throw PlannerError.incompatibleDatabase }
            if version == 0 {
                guard appID == 0, try integer("SELECT count(*) FROM sqlite_schema") == 0 else {
                    throw PlannerError.incompatibleDatabase
                }
                try execute("PRAGMA application_id = \(Self.applicationID)")
            } else if appID != Self.applicationID {
                throw PlannerError.incompatibleDatabase
            }
            for index in version..<latest {
                try execute(migrations[index])
                try execute("PRAGMA user_version = \(index + 1)")
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func status() throws -> StoreStatus {
        try StoreStatus(
            schemaVersion: integer("PRAGMA user_version"),
            taskCount: integer("SELECT count(*) FROM tasks")
        )
    }

    func insert(title: String) throws -> TaskRecord {
        let seconds = Int64(Date().timeIntervalSince1970)
        return try withStatement("INSERT INTO tasks(title, created_at) VALUES (?, ?)") { statement in
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            guard sqlite3_bind_text(statement, 1, title, -1, transient) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 2, seconds) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
            return TaskRecord(
                id: sqlite3_last_insert_rowid(db), title: title,
                createdAt: Date(timeIntervalSince1970: Double(seconds))
            )
        }
    }

    func list() throws -> [TaskRecord] {
        try withStatement("SELECT id, title, created_at FROM tasks ORDER BY id DESC") { statement in
            var tasks: [TaskRecord] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    guard let text = sqlite3_column_text(statement, 1) else {
                        throw PlannerError.storageUnavailable
                    }
                    tasks.append(TaskRecord(
                        id: sqlite3_column_int64(statement, 0),
                        title: String(cString: text),
                        createdAt: Date(timeIntervalSince1970: Double(sqlite3_column_int64(statement, 2)))
                    ))
                case SQLITE_DONE:
                    return tasks
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }
}
