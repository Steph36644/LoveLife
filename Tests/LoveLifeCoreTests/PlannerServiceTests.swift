import Foundation
import SQLite3
import Testing
@testable import LoveLifeCore

final class PlannerServiceTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("LoveLife test \(UUID().uuidString)", isDirectory: true)

    private var environment: [String: String] { ["LOVELIFE_DATA_DIR": directory.path] }

    deinit { try? FileManager.default.removeItem(at: directory) }

    @Test func defaultPathWithoutOpeningIt() throws {
        let support = try #require(FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first)
        let expected = support.appendingPathComponent("LoveLife/LoveLife.sqlite")
        #expect(try StoreLocation.databaseURL(environment: [:]) == expected)
        let isolated = try StoreLocation.databaseURL(environment: environment)
        #expect(isolated == directory.appendingPathComponent("LoveLife.sqlite"))
    }

    @Test func badOverrideNeverFallsBack() {
        for invalid in ["", "relative", "~/temp", "/a\0b"] {
            #expect(throws: PlannerError.invalidDirectory) {
                try StoreLocation.databaseURL(environment: ["LOVELIFE_DATA_DIR": invalid])
            }
        }
    }

    @Test func firstMigrationReopenAndBoundValues() async throws {
        let first = PlannerService(environment: environment)
        let status = try await first.status()
        #expect(status == StoreStatus(schemaVersion: 2, taskCount: 0))
        let title = "纸飞机 🛩️ '); DROP TABLE tasks; --"
        let one = try await first.add(title: "  \(title)  ")
        let two = try await first.add(title: "放风筝")
        #expect(one.title == title)
        let reopened = PlannerService(environment: environment)
        let records = try await reopened.list()
        let updated = try await reopened.status()
        #expect(records == [two, one])
        #expect(updated == StoreStatus(schemaVersion: 2, taskCount: 2))
    }

    @Test func invalidTitleDoesNotCreateDatabase() async {
        let service = PlannerService(environment: environment)
        for title in ["  \n", "a\nb", "a\0b"] {
            await #expect(throws: PlannerError.invalidTitle) {
                try await service.add(title: title)
            }
        }
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    @Test func concurrentFirstOpen() async throws {
        let config = environment
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 1...6 {
                group.addTask {
                    _ = try await PlannerService(environment: config).add(title: "纸花 \(index)")
                }
            }
            try await group.waitForAll()
        }
        let records = try await PlannerService(environment: config).list()
        #expect(records.count == 6)
        #expect(Set(records.map(\.id)).count == 6)
    }

    @Test func incrementalUpgradeRollsBackAsOneTransaction() async throws {
        let original = try await PlannerService(environment: environment).add(title: "纸鸢")
        let url = try StoreLocation.databaseURL(environment: environment)
        // Test-only future migrations exercise rollback without publishing a second schema.
        let upgrade = SQLiteStore.migrations + ["CREATE TABLE test_notes(body TEXT)"]
        let failing = upgrade + ["INSERT INTO missing_table VALUES (1)"]
        #expect(throws: PlannerError.storageUnavailable) {
            try SQLiteStore(url: url, migrations: failing)
        }
        let before = try SQLiteStore(url: url).status()
        #expect(before.schemaVersion == SQLiteStore.migrations.count)
        let upgraded = try SQLiteStore(url: url, migrations: upgrade)
        #expect(try upgraded.status().schemaVersion == upgrade.count)
        #expect(try upgraded.list() == [original])
    }

    @Test func futureVersionRemainsUntouched() async throws {
        _ = try await PlannerService(environment: environment).add(title: "纸灯")
        try await assertRefused(after: "PRAGMA user_version = 9999")
    }

    @Test func unrelatedDatabaseRemainsUntouched() async throws {
        try await assertRefused(after: "CREATE TABLE unrelated(name TEXT)")
    }

    private func assertRefused(after sql: String) async throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = try StoreLocation.databaseURL(environment: environment)
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
        try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        try #require(sqlite3_close(db) == SQLITE_OK)
        let original = try Data(contentsOf: url)
        let service = PlannerService(environment: environment)
        await #expect(throws: PlannerError.incompatibleDatabase) {
            try await service.add(title: "禁止写入")
        }
        #expect(try Data(contentsOf: url) == original)
    }
}
