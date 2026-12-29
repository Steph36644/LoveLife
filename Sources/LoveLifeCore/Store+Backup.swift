import Foundation
import SQLite3

extension SQLiteStore {
    internal static func performOnlineBackup(srcDB: OpaquePointer, dstDB: OpaquePointer) throws {
        guard let backup = sqlite3_backup_init(dstDB, "main", srcDB, "main") else {
            throw PlannerError.storageUnavailable
        }
        let stepResult = sqlite3_backup_step(backup, -1)
        guard stepResult == SQLITE_DONE else {
            let failureCode = sqlite3_extended_errcode(dstDB)
            _ = failureCode
            sqlite3_backup_finish(backup)
            throw PlannerError.storageUnavailable
        }
        guard sqlite3_backup_finish(backup) == SQLITE_OK else {
            throw PlannerError.storageUnavailable
        }
    }

    internal static func openRawDatabase(
        at url: URL, flags: Int32, immutable: Bool = false
    ) throws -> OpaquePointer {
        var handle: OpaquePointer?
        let path = immutable ? url.absoluteString + "?immutable=1" : url.path
        let openFlags = immutable ? flags | SQLITE_OPEN_URI : flags
        guard sqlite3_open_v2(path, &handle, openFlags, nil) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw PlannerError.storageUnavailable
        }
        sqlite3_busy_timeout(handle, 3_000)
        return handle
    }

    internal static func validateBackupFile(
        at url: URL, expectedSchemaRange: ClosedRange<Int>
    ) throws {
        do {
            let handle = try openRawDatabase(
                at: url, flags: SQLITE_OPEN_READONLY, immutable: true
            )
            defer { sqlite3_close(handle) }
            let applicationID = try rawInteger("PRAGMA application_id", on: handle)
            let schemaVersion = try rawInteger("PRAGMA user_version", on: handle)
            guard applicationID == 0x4C564C46,
                  expectedSchemaRange.contains(schemaVersion) else {
                throw PlannerError.storageUnavailable
            }
            try withRawStatement("PRAGMA integrity_check", on: handle) { statement in
                guard sqlite3_step(statement) == SQLITE_ROW,
                      let value = sqlite3_column_text(statement, 0),
                      String(cString: value) == "ok",
                      sqlite3_step(statement) == SQLITE_DONE else {
                    throw PlannerError.storageUnavailable
                }
            }
            try withRawStatement("PRAGMA foreign_key_check", on: handle) { statement in
                guard sqlite3_step(statement) == SQLITE_DONE else {
                    throw PlannerError.storageUnavailable
                }
            }
        } catch {
            throw PlannerError.invalidBackup
        }
    }

    internal static func writeNewBackupFile(from sourceDB: OpaquePointer, toFileURL url: URL) throws {
        let destination = try openRawDatabase(at: url, flags: SQLITE_OPEN_READWRITE)
        defer { sqlite3_close(destination) }
        try performOnlineBackup(srcDB: sourceDB, dstDB: destination)
    }

    internal func backup(to destination: SQLiteStore) throws {
        try Self.performOnlineBackup(srcDB: db, dstDB: destination.db)
    }

    private static func rawInteger(_ sql: String, on handle: OpaquePointer) throws -> Int {
        try withRawStatement(sql, on: handle) { statement in
            guard sqlite3_step(statement) == SQLITE_ROW else {
                throw PlannerError.storageUnavailable
            }
            return Int(sqlite3_column_int64(statement, 0))
        }
    }

    private static func withRawStatement<T>(
        _ sql: String, on handle: OpaquePointer, body: (OpaquePointer) throws -> T
    ) throws -> T {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw PlannerError.storageUnavailable
        }
        defer { sqlite3_finalize(statement) }
        return try body(statement)
    }
}
