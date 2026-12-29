import Foundation
import SQLite3

/// One short-lived connection per service operation. SQL never crosses this boundary.
final class SQLiteStore {
    internal let db: OpaquePointer
    internal private(set) var inTransaction = false

    init(url: URL, migrations: [String] = SQLiteStore.migrations) throws {
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw PlannerError.storageUnavailable
        }

        try Self.preflight(url: url, migrations: migrations)

        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw PlannerError.storageUnavailable
        }
        db = handle
        sqlite3_busy_timeout(db, 3_000)
        try execute("PRAGMA foreign_keys = ON")

        try enableWAL()
        try migrate(using: migrations)
        do {
            try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        } catch {
            throw PlannerError.storageUnavailable
        }
    }

    deinit { sqlite3_close(db) }

    internal func execute(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw PlannerError.storageUnavailable
        }
    }

    internal func withStatement<T>(
        _ sql: String, _ body: (OpaquePointer) throws -> T
    ) throws -> T {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else { throw PlannerError.storageUnavailable }
        defer { sqlite3_finalize(statement) }
        return try body(statement)
    }

    internal func integer(_ sql: String) throws -> Int {
        try withStatement(sql) { statement in
            guard sqlite3_step(statement) == SQLITE_ROW else { throw PlannerError.storageUnavailable }
            return Int(sqlite3_column_int64(statement, 0))
        }
    }

    // "LVLF" distinguishes this store from other SQLite files in an overridden directory.
    private static let applicationID = 0x4C564C46

    private static func preflight(url: URL, migrations: [String]) throws {
        let fileManager = FileManager.default
        guard fileManager.fileExists(atPath: url.path) else { return }
        let scratch = fileManager.temporaryDirectory
            .appendingPathComponent("LL-preflight-\(UUID().uuidString)", isDirectory: true)
        do {
            try fileManager.createDirectory(
                at: scratch, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700]
            )
        } catch {
            throw PlannerError.storageUnavailable
        }
        defer { try? fileManager.removeItem(at: scratch) }

        let copyURL = scratch.appendingPathComponent(url.lastPathComponent)
        do {
            try fileManager.copyItem(at: url, to: copyURL)
            let walURL = URL(fileURLWithPath: url.path + "-wal")
            if fileManager.fileExists(atPath: walURL.path) {
                try fileManager.copyItem(
                    at: walURL, to: URL(fileURLWithPath: copyURL.path + "-wal")
                )
            }
        } catch {
            throw PlannerError.storageUnavailable
        }

        var handle: OpaquePointer?
        guard sqlite3_open(copyURL.path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw PlannerError.storageUnavailable
        }
        defer { sqlite3_close(handle) }
        sqlite3_busy_timeout(handle, 3_000)
        guard sqlite3_exec(handle, "BEGIN DEFERRED", nil, nil, nil) == SQLITE_OK else {
            throw PlannerError.storageUnavailable
        }
        do {
            let version = try preflightInteger("PRAGMA user_version", on: handle)
            let appID = try preflightInteger("PRAGMA application_id", on: handle)
            let schemaCount = try preflightInteger("SELECT count(*) FROM sqlite_schema", on: handle)
            let isEmpty = version == 0 && appID == 0 && schemaCount == 0
            let isCompatible = appID == applicationID && version >= 1 && version <= migrations.count
            guard isEmpty || isCompatible else {
                throw PlannerError.incompatibleDatabase
            }
            guard sqlite3_exec(handle, "COMMIT", nil, nil, nil) == SQLITE_OK else {
                throw PlannerError.storageUnavailable
            }
        } catch {
            sqlite3_exec(handle, "ROLLBACK", nil, nil, nil)
            throw error
        }
    }

    private static func preflightInteger(_ sql: String, on db: OpaquePointer) throws -> Int {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK,
              let statement else { throw PlannerError.storageUnavailable }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else {
            throw PlannerError.storageUnavailable
        }
        return Int(sqlite3_column_int64(statement, 0))
    }

    private func enableWAL() throws {
        let deadline = Date().addingTimeInterval(3)
        while true {
            do {
                try withStatement("PRAGMA journal_mode = WAL") { statement in
                    guard sqlite3_step(statement) == SQLITE_ROW,
                          let mode = sqlite3_column_text(statement, 0),
                          String(cString: mode).lowercased() == "wal" else {
                        throw PlannerError.storageUnavailable
                    }
                }
                return
            } catch {
                let code = sqlite3_errcode(db)
                guard code == SQLITE_BUSY || code == SQLITE_LOCKED, Date() < deadline else {
                    throw PlannerError.storageUnavailable
                }
                sqlite3_sleep(10)
            }
        }
    }

    internal func migrate(using migrations: [String]) throws {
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

    internal func withTransaction<T>(_ body: () throws -> T) throws -> T {
        precondition(!inTransaction, "nested SQLite transaction is not allowed")
        try execute("BEGIN IMMEDIATE")
        inTransaction = true
        defer { inTransaction = false }
        do {
            let value = try body()
            try execute("COMMIT")
            return value
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    internal func withSavepoint<T>(name: String, _ body: () throws -> T) throws -> T {
        precondition(inTransaction, "savepoint requires an outer transaction")
        precondition(name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }, "unsafe savepoint name")
        try execute("SAVEPOINT \(name)")
        do {
            let value = try body()
            try execute("RELEASE SAVEPOINT \(name)")
            return value
        } catch {
            try? execute("ROLLBACK TO SAVEPOINT \(name)")
            try? execute("RELEASE SAVEPOINT \(name)")
            throw error
        }
    }

    func status() throws -> StoreStatus {
        try StoreStatus(
            schemaVersion: integer("PRAGMA user_version"),
            taskCount: integer("SELECT count(*) FROM tasks")
        )
    }
}
