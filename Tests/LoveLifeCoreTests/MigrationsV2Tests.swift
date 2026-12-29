import Foundation
import SQLite3
import Testing
@testable import LoveLifeCore

struct MigrationsV2Tests {
    @Test func taskRecordDefaultInitMatchesLegacySignature() throws {
        let task = TaskRecord(id: 1, title: "纸船", createdAt: Date(timeIntervalSince1970: 100))
        #expect(task.notes == "")
        #expect(task.status == .open)
        #expect(task.revision == 1)
        #expect(task.scheduledStart == nil)
        #expect(computeIsOverdue(status: .open, scheduledEnd: "2027-01-31", today: "2027-02-01"))
        #expect(!computeIsOverdue(status: .open, scheduledEnd: "2027-02-01", today: "2027-02-01"))
    }

    @Test func v1UpgradePreservesIdentityWithoutInventingSchedule() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LL-v1-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let env = ["LOVELIFE_DATA_DIR": dir.path]
        try {
            let legacy = try SQLiteStore(
                url: StoreLocation.databaseURL(environment: env),
                migrations: SQLiteStore.v1Migrations
            )
            try legacy.execute("INSERT INTO tasks(title, created_at) VALUES ('旧任务甲', 1700000000)")
            try legacy.execute("INSERT INTO tasks(title, created_at) VALUES ('旧任务乙', 1700000100)")
        }()
        let service = PlannerService(
            environment: env,
            timeZone: TimeZone(identifier: "Asia/Shanghai")!,
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
        #expect(try await service.status() == StoreStatus(schemaVersion: 2, taskCount: 2))
        let all = try await service.list()
        #expect(all.map(\.id) == [2, 1])
        #expect(all.allSatisfy {
            $0.scheduledStart == nil && $0.scheduledEnd == nil && $0.weekKey == nil
                && $0.status == .open && $0.revision == 1
        })
        let first = try #require(all.first { $0.id == 1 })
        #expect(first.title == "旧任务甲")
        #expect(first.createdAt == Date(timeIntervalSince1970: 1_700_000_000))
    }

    @Test func scheduleTriggersRejectMismatchedOrReversedRanges() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LL-triggers-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let env = ["LOVELIFE_DATA_DIR": dir.path]
        _ = try await PlannerService(environment: env).status()
        let store = try SQLiteStore(url: StoreLocation.databaseURL(environment: env))
        #expect(throws: PlannerError.storageUnavailable) {
            try store.withTransaction {
                try store.execute("INSERT INTO tasks(title, created_at, scheduled_start, scheduled_end) VALUES ('缺结束', 1, '2027-01-30', NULL)")
            }
        }
        #expect(throws: PlannerError.storageUnavailable) {
            try store.withTransaction {
                try store.execute("INSERT INTO tasks(title, created_at, scheduled_start, scheduled_end) VALUES ('倒序', 1, '2027-02-01', '2027-01-30')")
            }
        }
        #expect(try store.integer("PRAGMA user_version") == 2)
        #expect(try store.status().taskCount == 0)
    }

    @Test func transactionRollsBackAndPreservesOriginalError() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LL-transaction-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let env = ["LOVELIFE_DATA_DIR": dir.path]
        let store = try SQLiteStore(url: StoreLocation.databaseURL(environment: env))
        #expect(throws: PlannerError.conflict) {
            try store.withTransaction {
                try store.execute("INSERT INTO tasks(title, created_at) VALUES ('整体回滚', 1)")
                throw PlannerError.conflict
            }
        }
        #expect(try store.list().isEmpty)
        try store.withTransaction {
            try store.execute("INSERT INTO tasks(title, created_at) VALUES ('前一项', 1)")
            try store.withSavepoint(name: "sp_0") {
                try store.execute("INSERT INTO tasks(title, created_at) VALUES ('保存项', 2)")
            }
            do {
                try store.withSavepoint(name: "sp_1") {
                    try store.execute("INSERT INTO tasks(title, created_at) VALUES ('回滚项', 3)")
                    throw PlannerError.conflict
                }
                #expect(Bool(false), "savepoint should rethrow the original error")
            } catch let error as PlannerError {
                #expect(error == .conflict)
            }
        }
        #expect(try Set(store.list().map(\.title)) == Set(["前一项", "保存项"]))
    }

    @Test func validDeleteAndUncheckpointedWALStoresOpen() async throws {
        let deleteDir = FileManager.default.temporaryDirectory.appendingPathComponent("LL-v1-delete-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: deleteDir) }
        try FileManager.default.createDirectory(at: deleteDir, withIntermediateDirectories: true)
        let deleteURL = deleteDir.appendingPathComponent("LoveLife.sqlite")
        var deleteDB: OpaquePointer?
        try #require(sqlite3_open(deleteURL.path, &deleteDB) == SQLITE_OK)
        let deleteStatements = [
            "PRAGMA journal_mode = DELETE",
            "CREATE TABLE tasks(id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL CHECK(length(title) > 0), created_at INTEGER NOT NULL) STRICT",
            "PRAGMA application_id = \(0x4C564C46)",
            "PRAGMA user_version = 1",
            "INSERT INTO tasks(title, created_at) VALUES ('DELETE 旧任务', 1)",
        ]
        for sql in deleteStatements {
            try #require(sqlite3_exec(deleteDB, sql, nil, nil, nil) == SQLITE_OK)
        }
        try #require(sqlite3_close(deleteDB) == SQLITE_OK)
        let deleteService = PlannerService(environment: ["LOVELIFE_DATA_DIR": deleteDir.path])
        #expect(try await deleteService.status() == StoreStatus(schemaVersion: 2, taskCount: 1))

        let v1Dir = FileManager.default.temporaryDirectory.appendingPathComponent("LL-v1-wal-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: v1Dir) }
        let v1URL = v1Dir.appendingPathComponent("LoveLife.sqlite")
        let legacy = try SQLiteStore(url: v1URL, migrations: SQLiteStore.v1Migrations)
        try legacy.execute("INSERT INTO tasks(title, created_at) VALUES ('WAL 旧任务', 2)")
        #expect(FileManager.default.fileExists(atPath: v1URL.path + "-wal"))
        let v1Service = PlannerService(environment: ["LOVELIFE_DATA_DIR": v1Dir.path])
        #expect(try await v1Service.status() == StoreStatus(schemaVersion: 2, taskCount: 1))
        #expect(try legacy.status().schemaVersion == 2)

        let v2Dir = FileManager.default.temporaryDirectory.appendingPathComponent("LL-v2-wal-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: v2Dir) }
        let v2URL = v2Dir.appendingPathComponent("LoveLife.sqlite")
        let current = try SQLiteStore(url: v2URL)
        _ = try current.insert(title: "WAL 新任务", at: 3)
        #expect(FileManager.default.fileExists(atPath: v2URL.path + "-wal"))
        let v2Service = PlannerService(environment: ["LOVELIFE_DATA_DIR": v2Dir.path])
        #expect(try await v2Service.status() == StoreStatus(schemaVersion: 2, taskCount: 1))
        #expect(try current.status().taskCount == 1)
    }

    @Test func rejectedDatabaseHasNoByteOrWALChange() async throws {
        let fixtures = [
            ["PRAGMA journal_mode = DELETE", "PRAGMA application_id = \(0x4C564C46)", "PRAGMA user_version = 9999"],
            ["PRAGMA journal_mode = DELETE", "CREATE TABLE unrelated(name TEXT)"],
            ["PRAGMA journal_mode = WAL", "PRAGMA application_id = \(0x4C564C46)", "PRAGMA user_version = 9999"],
            ["PRAGMA journal_mode = WAL", "CREATE TABLE unrelated(name TEXT)"],
            ["PRAGMA journal_mode = WAL", "PRAGMA application_id = \(0x4C564C46)", "CREATE TABLE unrelated(name TEXT)"],
        ]
        for statements in fixtures {
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LL-rejected-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: dir) }
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("LoveLife.sqlite")
            var db: OpaquePointer?
            try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
            for sql in statements {
                try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
            }
            try #require(sqlite3_exec(db, "PRAGMA wal_checkpoint(TRUNCATE)", nil, nil, nil) == SQLITE_OK)
            try #require(sqlite3_close(db) == SQLITE_OK)
            try? FileManager.default.removeItem(atPath: url.path + "-wal")
            try? FileManager.default.removeItem(atPath: url.path + "-shm")
            let before = try Data(contentsOf: url)
            let beforeFiles = try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted()
            #expect(beforeFiles == ["LoveLife.sqlite"])
            let service = PlannerService(environment: ["LOVELIFE_DATA_DIR": dir.path])
            await #expect(throws: PlannerError.incompatibleDatabase) {
                try await service.status()
            }
            #expect(try Data(contentsOf: url) == before)
            #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() == beforeFiles)
        }
    }
}
