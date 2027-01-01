import Foundation
import SQLite3
import Testing
@testable import LoveLifeCore

private final class BatchClockBox: @unchecked Sendable {
    var value: Date

    init(_ value: Date) {
        self.value = value
    }

    func advance(by seconds: TimeInterval) {
        value = value.addingTimeInterval(seconds)
    }
}

final class BatchDeletionTests {
    // MARK: 测试插入点（Cycle 3/4/5 在本行下方追加对应 @Test 函数；不改下方 helpers 与已写测试）

    @Test func batchDeleteRemovesAllTargetsAtomicallyAndPersistsAcrossInstances() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let t1 = try await service.add(title: "普通删除甲", notes: "备注甲")
        let t2 = try await service.add(
            title: "排期删除乙", start: "2027-03-01", end: "2027-03-02",
            weekKey: "2027-03-01", monthKey: "2027-03"
        )
        let t3Base = try await service.add(title: "完成删除丙")
        let t3 = try await service.complete(id: t3Base.id)
        let keep = try await service.add(title: "保留任务一")

        var snapshots: [Int64: TaskRecord] = [:]
        for id in [t1.id, t2.id, t3.id] { snapshots[id] = try await service.task(id: id) }
        #expect(t3.revision == t3Base.revision + 1)

        let inputIDs: [Int64] = [t3.id, t1.id, t2.id]
        let deleted = try await service.deleteTasks(ids: inputIDs)
        #expect(deleted.map { $0.id } == inputIDs)
        for item in deleted { #expect(item == snapshots[item.id]) }
        #expect(try await service.status().taskCount == 1)
        #expect(try await service.list().map { $0.id } == [keep.id])
        #expect(Set(try await service.inboxTasks().map { $0.id }) == [keep.id])
        #expect(try await service.dayPlan(date: "2027-03-01").items.isEmpty)
        for id in inputIDs {
            await #expect(throws: PlannerError.notFound) { try await service.task(id: id) }
        }

        let reopened = makeService(directory: directory, clock: clock)
        #expect(try await reopened.status().taskCount == 1)
        #expect(try await reopened.task(id: keep.id) == keep)
        await #expect(throws: PlannerError.notFound) { try await reopened.task(id: t1.id) }

        let single = try await reopened.add(title: "单条对照")
        let batchOne = try await reopened.add(title: "批量一条对照")
        let singleSnapshot = try await reopened.task(id: single.id)
        let batchSnapshot = try await reopened.task(id: batchOne.id)
        #expect(try await reopened.deleteTask(id: single.id) == singleSnapshot)
        #expect(try await reopened.deleteTasks(ids: [batchOne.id]) == [batchSnapshot])
    }

    @Test func batchDeleteDuplicateIDsAreDeduplicatedPreservingFirstOrderAndEmptyReturnsEmpty() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let a = try await service.add(title: "A")
        let b = try await service.add(title: "B")
        let c = try await service.add(title: "C")
        let d = try await service.add(title: "D")
        let countBefore = try await service.status().taskCount
        let eventsBefore = try eventCount(directory: directory)

        let emptyResult = try await service.deleteTasks(ids: [])
        #expect(emptyResult.isEmpty)
        #expect(try await service.status().taskCount == countBefore)
        #expect(try eventCount(directory: directory) == eventsBefore)

        let result = try await service.deleteTasks(ids: [b.id, a.id, b.id, d.id, a.id])
        #expect(result.map { $0.id } == [b.id, a.id, d.id])
        #expect(result.count == 3)
        #expect(try await service.status().taskCount == countBefore - 3)
        #expect(try await service.task(id: c.id).title == "C")
        for id in [b.id, a.id, d.id] {
            await #expect(throws: PlannerError.notFound) { try await service.task(id: id) }
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.deleteTasks(ids: [b.id])
        }
        #expect(try await service.deleteTasks(ids: [Int64]()).isEmpty)
        #expect(try await service.status().taskCount == 1)
    }

    @Test func batchDeleteMissingAnyIDThrowsNotFoundAndRollsBackEntireBatchWithoutSideEffects() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let a = try await service.add(title: "保留甲")
        let b = try await service.add(title: "保留乙")
        let cBase = try await service.add(title: "保留丙完成")
        _ = try await service.complete(id: cBase.id)
        let gone = try await service.add(title: "预先删除项")
        _ = try await service.deleteTask(id: gone.id)

        let beforeA = try await service.task(id: a.id)
        let beforeB = try await service.task(id: b.id)
        let beforeC = try await service.task(id: cBase.id)
        let countBefore = try await service.status().taskCount
        let eventsBefore = try eventCount(directory: directory)

        let cases: [[Int64]] = [
            [a.id, 999_999_999],
            [999_999_999, b.id],
            [a.id, 0],
            [b.id, gone.id],
            [-1],
        ]
        for ids in cases {
            await #expect(throws: PlannerError.notFound) {
                try await service.deleteTasks(ids: ids)
            }
            #expect(try await service.task(id: a.id) == beforeA)
            #expect(try await service.task(id: b.id) == beforeB)
            #expect(try await service.task(id: cBase.id) == beforeC)
            #expect(try await service.status().taskCount == countBefore)
            #expect(try eventCount(directory: directory) == eventsBefore)
        }
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("LoveLife batch deletion \(UUID().uuidString)", isDirectory: true)
    }

    private func makeService(directory: URL, clock: BatchClockBox) -> PlannerService {
        PlannerService(
            environment: ["LOVELIFE_DATA_DIR": directory.path],
            timeZone: TimeZone(identifier: "Asia/Shanghai")!,
            now: { clock.value }
        )
    }

    private func openRawStore(directory: URL) throws -> SQLiteStore {
        try SQLiteStore(url: StoreLocation.databaseURL(environment: ["LOVELIFE_DATA_DIR": directory.path]))
    }

    private func eventCount(directory: URL) throws -> Int {
        let raw = try openRawStore(directory: directory)
        return try raw.integer("SELECT count(*) FROM task_events")
    }

    private func foreignKeyViolationCount(directory: URL) throws -> Int {
        let raw = try openRawStore(directory: directory)
        return try raw.integer("SELECT count(*) FROM pragma_foreign_key_check")
    }

    private func integrityCheckResult(directory: URL) throws -> String {
        let raw = try openRawStore(directory: directory)
        return try raw.withStatement("PRAGMA integrity_check") { statement in
            guard sqlite3_step(statement) == SQLITE_ROW,
                  let text = sqlite3_column_text(statement, 0) else {
                throw PlannerError.storageUnavailable
            }
            return String(cString: text)
        }
    }

    private func posixMode(_ path: String) throws -> Int? {
        let attributes = try FileManager.default.attributesOfItem(atPath: path)
        return (attributes[.posixPermissions] as? NSNumber)?.intValue
    }

    private func matchingAutoBackupNames(in directoryPath: String) throws -> [String] {
        let url = URL(fileURLWithPath: directoryPath, isDirectory: true)
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey]
        let children = try FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: Array(keys), options: []
        )
        var names: [String] = []
        for child in children {
            let name = child.lastPathComponent
            guard name.hasPrefix("LoveLife-AutoDelete-"), name.hasSuffix(".sqlite") else { continue }
            guard let values = try? child.resourceValues(forKeys: keys),
                  values.isRegularFile == true, values.isSymbolicLink != true else { continue }
            names.append(name)
        }
        return names.sorted()
    }
}
