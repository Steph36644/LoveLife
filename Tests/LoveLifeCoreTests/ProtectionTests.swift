import Foundation
import SQLite3
import Testing
@testable import LoveLifeCore

final class ProtectionTests {
    @Test func batchMissingRequiredKeyNeverClearsSchedule() async throws {
        let directory = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = Self.makeService(directory: directory)
        let task = try await service.add(title: "保留原排期", start: "2027-01-31")
        let beforeRevision = task.revision

        let invalidRequests = [
            #"{"operations":[{"op":"reschedule","taskID":\#(task.id)}]}"#,
            #"{"operations":[{"op":"setGoal","taskID":\#(task.id)}]}"#,
            #"{"operations":[{"op":"setList","taskID":\#(task.id)}]}"#,
            #"{"operations":[{"op":"bogus","taskID":\#(task.id)}]}"#,
        ]
        for json in invalidRequests {
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(BatchRequest.self, from: Data(json.utf8))
            }
        }

        await #expect(throws: PlannerError.invalidBatch) {
            try await service.applyBatch(BatchRequest(operations: []))
        }
        let repeated = BatchOperation(op: "complete", taskID: task.id)
        await #expect(throws: PlannerError.invalidBatch) {
            try await service.applyBatch(BatchRequest(operations: Array(repeating: repeated, count: 501)))
        }
        await #expect(throws: PlannerError.invalidBatch) {
            try await service.applyBatch(BatchRequest(operations: [
                BatchOperation(op: "bogus", taskID: task.id),
            ]))
        }

        let after = try await service.task(id: task.id)
        #expect(after.scheduledStart == "2027-01-31")
        #expect(after.revision == beforeRevision)
    }

    @Test func batchAtomicRollsBackAllOnFailureAndDryRunWritesNothing() async throws {
        let directory = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = Self.makeService(directory: directory)
        let a = try await service.add(title: "原子任务甲", start: "2027-01-31")
        let untouched = try await service.add(title: "未选任务", start: "2027-01-31")
        let beforeUntouched = try await service.task(id: untouched.id)
        let beforeHistory = try await service.history(taskID: a.id)
        let operations = [
            BatchOperation(op: "reschedule", taskID: a.id, start: "2027-02-03"),
            BatchOperation(op: "reschedule", taskID: 999_999, start: "2027-02-03"),
        ]

        let result = try await service.applyBatch(BatchRequest(operations: operations))
        #expect(result.committed == false)
        #expect(result.dryRun == false)
        #expect(result.results.map(\.status) == ["notExecuted", "failed"])
        #expect(result.results[1].code == "not_found")
        #expect(result.results.contains { $0.status == "applied" } == false)
        let rolledBack = try await service.task(id: a.id)
        #expect(rolledBack.scheduledStart == "2027-01-31")
        #expect(rolledBack.revision == a.revision)
        #expect(try await service.history(taskID: a.id) == beforeHistory)

        let dryRun = try await service.applyBatch(BatchRequest(dryRun: true, operations: operations))
        #expect(dryRun.committed == false)
        #expect(dryRun.dryRun == true)
        #expect(dryRun.results.map(\.status) == ["planned", "failed"])
        #expect(dryRun.results[0].revision == nil)
        #expect(try await service.task(id: a.id) == rolledBack)
        #expect(try await service.history(taskID: a.id) == beforeHistory)

        let conflict = try await service.applyBatch(BatchRequest(operations: [
            BatchOperation(
                op: "reschedule", taskID: a.id, start: "2027-02-03", expectedRevision: 999
            ),
            BatchOperation(op: "reschedule", taskID: untouched.id, start: "2027-02-05"),
        ]))
        #expect(conflict.committed == false)
        #expect(conflict.results.map(\.status) == ["failed", "notExecuted"])
        #expect(conflict.results[0].code == "conflict")
        #expect(conflict.results[0].message?.contains("期望版本 999") == true)
        #expect(conflict.results[0].message?.contains("当前版本 \(a.revision)") == true)
        #expect(conflict.results[0].revision == a.revision)
        #expect(try await service.task(id: a.id) == rolledBack)
        #expect(try await service.task(id: untouched.id) == beforeUntouched)
    }

    @Test func batchBestEffortOnlyTouchesSelectedAndReportsEachItem() async throws {
        let directory = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = Self.makeService(directory: directory)
        let a = try await service.add(title: "选定任务", start: "2027-01-31")
        let b = try await service.add(title: "未选任务乙", start: "2027-01-31")
        let c = try await service.add(title: "未选任务丙", start: "2027-01-31")
        let beforeB = try await service.task(id: b.id)
        let beforeC = try await service.task(id: c.id)

        let result = try await service.applyBatch(BatchRequest(mode: .bestEffort, operations: [
            BatchOperation(op: "reschedule", taskID: a.id, start: "2027-02-03"),
            BatchOperation(op: "reschedule", taskID: 999_999, start: "2027-02-03"),
        ]))
        #expect(result.committed == false)
        #expect(result.results.count == 2)
        #expect(result.results[0].status == "applied")
        #expect(result.results[0].revision == a.revision + 1)
        #expect(result.results[1].status == "failed")
        #expect(result.results[1].code == "not_found")
        #expect(try await service.task(id: a.id).scheduledStart == "2027-02-03")
        #expect(try await service.task(id: b.id) == beforeB)
        #expect(try await service.task(id: c.id) == beforeC)
    }

    @Test func batchRepeatedTaskIDRevisionProgression() async throws {
        let directory = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = Self.makeService(directory: directory)
        let task = try await service.add(title: "连续操作甲")
        let r = task.revision
        let operations = [
            BatchOperation(op: "complete", taskID: task.id, expectedRevision: r),
            BatchOperation(
                op: "reschedule", taskID: task.id, start: "2027-02-02", expectedRevision: r + 1
            ),
        ]

        let applied = try await service.applyBatch(BatchRequest(mode: .bestEffort, operations: operations))
        #expect(applied.results.map(\.status) == ["applied", "applied"])
        let final = try await service.task(id: task.id)
        #expect(final.status == .completed)
        #expect(final.scheduledStart == "2027-02-02")
        #expect(final.revision == r + 2)

        let dryTask = try await service.add(title: "连续操作乙")
        let beforeDry = try await service.task(id: dryTask.id)
        let dryOperations = [
            BatchOperation(op: "complete", taskID: dryTask.id, expectedRevision: r),
            BatchOperation(
                op: "reschedule", taskID: dryTask.id, start: "2027-02-02", expectedRevision: r + 1
            ),
        ]
        let dryRun = try await service.applyBatch(BatchRequest(
            mode: .bestEffort, dryRun: true, operations: dryOperations
        ))
        #expect(dryRun.results.map(\.status) == ["planned", "planned"])
        #expect(try await service.task(id: dryTask.id) == beforeDry)

        let stale = try await service.applyBatch(BatchRequest(mode: .bestEffort, dryRun: true, operations: [
            BatchOperation(op: "complete", taskID: dryTask.id, expectedRevision: r),
            BatchOperation(
                op: "reschedule", taskID: dryTask.id, start: "2027-02-02", expectedRevision: r
            ),
        ]))
        #expect(stale.results.map(\.status) == ["planned", "failed"])
        #expect(stale.results[1].code == "conflict")
        #expect(try await service.task(id: dryTask.id) == beforeDry)
    }

    @Test func backupAndRestoreRoundTripPreservesAllDimensions() async throws {
        let root = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let dataDirectory = root.appendingPathComponent("data", isDirectory: true)
        let backupDirectory = root.appendingPathComponent("backups", isDirectory: true)
        let service = Self.makeService(directory: dataDirectory)
        let folder = try await service.createCollection(kind: .folder, name: "根目录")
        let list = try await service.createCollection(
            kind: .list, name: "行动清单", parentID: folder.id
        )
        let goal = try await service.add(title: "周目标", weekKey: "2027-02-01")
        let action = try await service.add(
            title: "日行动", notes: "第一行\n第二行", listID: list.id,
            start: "2027-01-30", end: "2027-02-01", weekGoalID: goal.id
        )
        let child = try await service.add(title: "子任务", parentTaskID: goal.id)
        _ = try await service.reschedule(id: action.id, start: "2027-02-03")
        _ = try await service.complete(id: action.id)
        _ = try await service.setReview(type: .day, key: "2027-01-31", text: "日复盘")
        let reviewWeek = try await service.setReview(
            type: .week, key: "2027-02-01", text: "周复盘"
        )
        let reviewMonth = try await service.setReview(
            type: .month, key: "2027-02", text: "月复盘"
        )
        let numbersWeek = try await service.setNumber(
            type: .week, key: "2027-02-01", field: "资金", value: 0
        )
        let numbersMonth = try await service.setNumber(
            type: .month, key: "2027-02", field: "资产", value: 2.5
        )
        #expect(numbersWeek.values["保留空"] == nil)

        let allBefore = try await service.list()
        var histories: [Int64: [TaskEvent]] = [:]
        for task in allBefore {
            histories[task.id] = try await service.history(taskID: task.id)
        }
        let reviewDay = try await service.periodRecord(type: .day, key: "2027-01-31")
        let collectionsBefore = try await service.listCollections(includeArchived: true)

        let info = try await service.makeBackup(toDirectory: backupDirectory.path)
        #expect(FileManager.default.fileExists(atPath: info.path))
        #expect(info.sizeBytes > 0)
        #expect(info.schemaVersion == 2)
        #expect(info.taskCount == allBefore.count)
        let backupAttributes = try FileManager.default.attributesOfItem(atPath: info.path)
        #expect((backupAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        let directoryAttributes = try FileManager.default.attributesOfItem(atPath: backupDirectory.path)
        #expect((directoryAttributes[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        let backupURL = URL(fileURLWithPath: info.path)
        let beforeBytes = try Data(contentsOf: backupURL)

        _ = try await service.reschedule(id: action.id, start: "2027-02-09")
        _ = try await service.setReview(type: .week, key: "2027-02-01", text: "")
        _ = try await service.clearNumber(type: .month, key: "2027-02", field: "资产")
        _ = try await service.add(title: "备份后的新任务")
        _ = try await service.cancel(id: goal.id)

        let restored = try await service.restoreBackup(fromFile: info.path)
        #expect(restored.status.schemaVersion == 2)
        #expect(restored.status.taskCount == allBefore.count)
        #expect(restored.restoredFromFileName == info.fileName)
        let allAfter = try await service.list()
        #expect(allAfter.sorted { $0.id < $1.id } == allBefore.sorted { $0.id < $1.id })
        for task in allBefore {
            #expect(try await service.history(taskID: task.id) == histories[task.id])
        }
        #expect(try await service.periodRecord(type: .day, key: "2027-01-31") == reviewDay)
        #expect(try await service.periodRecord(type: .week, key: "2027-02-01") == reviewWeek)
        #expect(try await service.periodRecord(type: .month, key: "2027-02") == reviewMonth)
        #expect(try await service.periodNumbers(type: .week, key: "2027-02-01") == numbersWeek)
        #expect(try await service.periodNumbers(type: .month, key: "2027-02") == numbersMonth)
        #expect(try await service.listCollections(includeArchived: true) == collectionsBefore)
        #expect(try Data(contentsOf: backupURL) == beforeBytes)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: dataDirectory.path)
        #expect(remaining.contains { $0.contains("restore-tmp") } == false)
        let restoredChild = try await service.task(id: child.id)
        #expect(restoredChild.parentTaskID == goal.id)
    }

    @Test func v1BackupRestoresToSchemaV2WithoutModifyingBackupFile() async throws {
        let root = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let legacyDirectory = root.appendingPathComponent("legacy", isDirectory: true)
        let legacyURL = legacyDirectory.appendingPathComponent("LoveLife.sqlite")
        try {
            let legacy = try SQLiteStore(url: legacyURL, migrations: SQLiteStore.v1Migrations)
            try legacy.execute("INSERT INTO tasks(title, created_at) VALUES ('旧备份任务', 1699999999)")
        }()
        let v1URL = root.appendingPathComponent("v1Backup.sqlite")
        try FileManager.default.copyItem(at: legacyURL, to: v1URL)
        let v1Bytes = try Data(contentsOf: v1URL)

        let dataDirectory = root.appendingPathComponent("data", isDirectory: true)
        let service = Self.makeService(directory: dataDirectory)
        _ = try await service.add(title: "将被替换的新任务")
        let result = try await service.restoreBackup(fromFile: v1URL.path)
        #expect(result.status.schemaVersion == 2)
        #expect(result.status.taskCount == 1)
        let tasks = try await service.list()
        #expect(tasks.count == 1)
        let restored = try #require(tasks.first)
        #expect(restored.id == 1)
        #expect(restored.title == "旧备份任务")
        #expect(restored.createdAt == Date(timeIntervalSince1970: 1_699_999_999))
        #expect(restored.scheduledStart == nil)
        #expect(try Data(contentsOf: v1URL) == v1Bytes)

        let newBackup = try await service.makeBackup(
            toDirectory: root.appendingPathComponent("new-backups", isDirectory: true).path
        )
        #expect(newBackup.schemaVersion == 2)
        #expect(newBackup.taskCount == 1)
    }

    @Test func corruptAndIncompatibleBackupsRejectedAndLiveDataUntouched() async throws {
        let root = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let dataDirectory = root.appendingPathComponent("data", isDirectory: true)
        let service = Self.makeService(directory: dataDirectory)
        let task = try await service.add(title: "正式库任务")
        let list = try await service.createCollection(kind: .list, name: "正式库清单")
        _ = try await service.setTaskList(taskID: task.id, listID: list.id)
        let beforeList = try await service.list()
        let beforeHistory = try await service.history(taskID: task.id)
        let beforeCollections = try await service.listCollections(includeArchived: true)
        let beforeReview = try await service.setReview(
            type: .week, key: "2027-02-01", text: "正式库复盘"
        )
        let beforeNumbers = try await service.setNumber(
            type: .week, key: "2027-02-01", field: "资金", value: 3.5
        )
        let valid = try await service.makeBackup(
            toDirectory: root.appendingPathComponent("valid", isDirectory: true).path
        )
        let validURL = URL(fileURLWithPath: valid.path)

        let textURL = root.appendingPathComponent("bad-text.sqlite")
        try Data("this is not a sqlite database at all\n".utf8).write(to: textURL)
        let applicationURL = root.appendingPathComponent("bad-application.sqlite")
        try FileManager.default.copyItem(at: validURL, to: applicationURL)
        try Self.executeSQLite(at: applicationURL, statements: ["PRAGMA application_id = 123"])
        let futureURL = root.appendingPathComponent("bad-future.sqlite")
        try FileManager.default.copyItem(at: validURL, to: futureURL)
        try Self.executeSQLite(at: futureURL, statements: ["PRAGMA user_version = 9999"])
        let foreignURL = root.appendingPathComponent("bad-foreign.sqlite")
        try FileManager.default.copyItem(at: validURL, to: foreignURL)
        try Self.executeSQLite(at: foreignURL, statements: [
            "PRAGMA foreign_keys = OFF",
            "INSERT INTO tasks(title, created_at, list_id) VALUES ('坏外键', 1, 999999)",
        ])
        let missingTablesURL = root.appendingPathComponent("bad-v2-missing-tables.sqlite")
        try Self.executeSQLite(at: missingTablesURL, statements: [
            "PRAGMA application_id = \(0x4C564C46)",
            "PRAGMA user_version = 2",
            "CREATE TABLE unrelated(x)",
        ])
        let missingColumnsURL = root.appendingPathComponent("bad-v2-missing-columns.sqlite")
        try Self.executeSQLite(at: missingColumnsURL, statements: [
            "PRAGMA application_id = \(0x4C564C46)",
            "PRAGMA user_version = 2",
            "CREATE TABLE tasks(id INTEGER PRIMARY KEY)",
            "INSERT INTO tasks VALUES (42)",
        ])
        let malformedV1URL = root.appendingPathComponent("bad-v1-schema.sqlite")
        try Self.executeSQLite(at: malformedV1URL, statements: [
            "PRAGMA application_id = \(0x4C564C46)",
            "PRAGMA user_version = 1",
            "CREATE TABLE unrelated(x)",
        ])
        let failedV1MigrationURL = root.appendingPathComponent("bad-v1-migration.sqlite")
        try Self.executeSQLite(at: failedV1MigrationURL, statements: [
            "PRAGMA application_id = \(0x4C564C46)",
            "PRAGMA user_version = 1",
            "CREATE TABLE tasks(id INTEGER PRIMARY KEY, title TEXT NOT NULL, created_at INTEGER NOT NULL, notes TEXT)",
        ])

        for badURL in [
            textURL, applicationURL, futureURL, foreignURL,
            missingTablesURL, missingColumnsURL, malformedV1URL, failedV1MigrationURL,
        ] {
            await #expect(throws: PlannerError.invalidBackup) {
                try await service.restoreBackup(fromFile: badURL.path)
            }
            #expect(try await service.list() == beforeList)
            #expect(try await service.history(taskID: task.id) == beforeHistory)
            #expect(try await service.listCollections(includeArchived: true) == beforeCollections)
            #expect(try await service.periodRecord(type: .week, key: "2027-02-01") == beforeReview)
            #expect(try await service.periodNumbers(type: .week, key: "2027-02-01") == beforeNumbers)
            let remaining = try FileManager.default.contentsOfDirectory(atPath: dataDirectory.path)
            #expect(remaining.contains { $0.contains("restore-tmp") } == false)
        }
        await #expect(throws: PlannerError.invalidBackup) {
            try await service.restoreBackup(fromFile: root.appendingPathComponent("missing.sqlite").path)
        }
        await #expect(throws: PlannerError.invalidDirectory) {
            try await service.restoreBackup(fromFile: "relative.sqlite")
        }
        #expect(try await service.list() == beforeList)
    }

    @Test func restoreRejectsBackupWithNonemptyWALSidecar() async throws {
        let root = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let sourceURL = root.appendingPathComponent("source", isDirectory: true)
            .appendingPathComponent("LoveLife.sqlite")
        let source = try SQLiteStore(url: sourceURL)
        _ = try source.insert(title: "已落盘基线任务", at: 0)
        try source.execute("PRAGMA wal_checkpoint(TRUNCATE)")
        for index in 1...5 {
            _ = try source.insert(title: "伴随 WAL 任务 \(index)", at: Int64(index))
        }
        let sourceWALURL = URL(fileURLWithPath: sourceURL.path + "-wal")
        let walAttributes = try FileManager.default.attributesOfItem(atPath: sourceWALURL.path)
        #expect((walAttributes[.size] as? NSNumber)?.int64Value ?? 0 > 0)

        let backupURL = root.appendingPathComponent("external.sqlite")
        try FileManager.default.copyItem(at: sourceURL, to: backupURL)
        try FileManager.default.copyItem(
            at: sourceWALURL, to: URL(fileURLWithPath: backupURL.path + "-wal")
        )

        let dataDirectory = root.appendingPathComponent("data", isDirectory: true)
        let service = Self.makeService(directory: dataDirectory)
        _ = try await service.add(title: "必须保留的正式任务")
        let before = try await service.list()
        await #expect(throws: PlannerError.invalidBackup) {
            try await service.restoreBackup(fromFile: backupURL.path)
        }
        #expect(try await service.list() == before)
        let remaining = try FileManager.default.contentsOfDirectory(atPath: dataDirectory.path)
        #expect(remaining.contains { $0.contains("restore-tmp") } == false)
    }

    @Test func backupIncludesWALPagesAndRestoreSucceedsWithExternalReader() async throws {
        let root = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let dataDirectory = root.appendingPathComponent("data", isDirectory: true)
        let service = Self.makeService(directory: dataDirectory)
        _ = try await service.add(title: "基线任务")
        let mainURL = dataDirectory.appendingPathComponent("LoveLife.sqlite")

        var reader: OpaquePointer?
        try #require(sqlite3_open_v2(
            mainURL.path, &reader, SQLITE_OPEN_READONLY, nil
        ) == SQLITE_OK)
        defer {
            if reader != nil {
                sqlite3_exec(reader, "ROLLBACK", nil, nil, nil)
                sqlite3_close(reader)
            }
        }
        try #require(sqlite3_exec(reader, "BEGIN", nil, nil, nil) == SQLITE_OK)
        var statement: OpaquePointer?
        try #require(sqlite3_prepare_v2(
            reader, "SELECT count(*) FROM tasks", -1, &statement, nil
        ) == SQLITE_OK)
        try #require(sqlite3_step(statement) == SQLITE_ROW)
        #expect(sqlite3_column_int(statement, 0) == 1)
        sqlite3_finalize(statement)

        for index in 1...5 {
            _ = try await service.add(title: "WAL 新任务 \(index)")
            _ = try await service.setNumber(
                type: .week, key: "2027-02-01", field: "资金", value: 1
            )
        }
        let snapshotList = try await service.list()
        let snapshotNumbers = try await service.periodNumbers(type: .week, key: "2027-02-01")
        #expect(snapshotList.count == 6)
        let walPath = mainURL.path + "-wal"
        #expect(FileManager.default.fileExists(atPath: walPath))
        let walAttributes = try FileManager.default.attributesOfItem(atPath: walPath)
        #expect((walAttributes[.size] as? NSNumber)?.int64Value ?? 0 > 0)

        let info = try await service.makeBackup(
            toDirectory: root.appendingPathComponent("backups", isDirectory: true).path
        )
        #expect(info.taskCount == 6)
        let restored = try await service.restoreBackup(fromFile: info.path)
        #expect(restored.status.taskCount == 6)

        try #require(sqlite3_exec(reader, "COMMIT", nil, nil, nil) == SQLITE_OK)
        try #require(sqlite3_close(reader) == SQLITE_OK)
        reader = nil
        let fresh = Self.makeService(directory: dataDirectory)
        let after = try await fresh.list()
        #expect(after.sorted { $0.id < $1.id } == snapshotList.sorted { $0.id < $1.id })
        #expect(try await fresh.periodNumbers(type: .week, key: "2027-02-01").values == snapshotNumbers.values)
    }

    private static func executeSQLite(at url: URL, statements: [String]) throws {
        var database: OpaquePointer?
        guard sqlite3_open(url.path, &database) == SQLITE_OK else {
            sqlite3_close(database)
            throw PlannerError.storageUnavailable
        }
        defer { sqlite3_close(database) }
        for statement in statements {
            guard sqlite3_exec(database, statement, nil, nil, nil) == SQLITE_OK else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    private static func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("LoveLife-protection-\(UUID().uuidString)", isDirectory: true)
    }

    private static func makeService(directory: URL) -> PlannerService {
        PlannerService(
            environment: ["LOVELIFE_DATA_DIR": directory.path],
            timeZone: TimeZone(identifier: "Asia/Shanghai")!,
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
    }
}
