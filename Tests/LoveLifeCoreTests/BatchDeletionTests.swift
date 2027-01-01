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

    @Test func deleteSafetyBackupDefaultsAndRetentionKeepLatest20OnlyMatchingPrefix() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)
        _ = try await service.add(title: "备份样本任务")
        let fileManager = FileManager.default

        let defaultInfo = try await service.makeDeleteSafetyBackup()
        let expectedDefaultDir = directory
            .appendingPathComponent("Backups", isDirectory: true)
            .appendingPathComponent("AutoDelete", isDirectory: true)
            .path
        #expect(defaultInfo.path.hasPrefix(expectedDefaultDir + "/"))
        #expect(defaultInfo.fileName.hasPrefix("LoveLife-AutoDelete-"))
        #expect(defaultInfo.fileName.hasSuffix(".sqlite"))
        #expect(try posixMode(expectedDefaultDir) == 0o700)
        #expect(try posixMode(defaultInfo.path) == 0o600)

        await #expect(throws: PlannerError.invalidDirectory) {
            try await service.makeDeleteSafetyBackup(toDirectory: "relative/auto", keepLast: 20)
        }
        await #expect(throws: PlannerError.invalidDirectory) {
            try await service.makeDeleteSafetyBackup(toDirectory: "/tmp/bad\0dir", keepLast: 20)
        }

        let customDir = directory.appendingPathComponent("custom-auto", isDirectory: true).path
        var originalURLs: [URL] = []
        for _ in 0..<23 {
            let info = try await service.makeDeleteSafetyBackup(toDirectory: customDir, keepLast: 100)
            originalURLs.append(URL(fileURLWithPath: info.path))
        }
        #expect(Set(originalURLs.map(\.path)).count == 23)
        for (index, url) in originalURLs.enumerated() {
            try fileManager.setAttributes(
                [.modificationDate: Date(timeIntervalSince1970: 1_700_000_000 + Double(index))],
                ofItemAtPath: url.path
            )
        }

        let decoyOldURL = URL(fileURLWithPath: customDir).appendingPathComponent("LoveLife-AutoDelete-20000101-000000.sqlite")
        try Data("decoy".utf8).write(to: decoyOldURL)
        try fileManager.setAttributes(
            [.modificationDate: Date(timeIntervalSince1970: 1_600_000_000)], ofItemAtPath: decoyOldURL.path
        )
        let manualBackupURL = URL(fileURLWithPath: customDir).appendingPathComponent("LoveLife-20200101-000000.sqlite")
        try Data("manual".utf8).write(to: manualBackupURL)
        let textURL = URL(fileURLWithPath: customDir).appendingPathComponent("notes.txt")
        try Data("notes".utf8).write(to: textURL)

        let fakeDirURL = URL(fileURLWithPath: customDir)
            .appendingPathComponent("LoveLife-AutoDelete-19990101-000000.sqlite", isDirectory: true)
        try fileManager.createDirectory(at: fakeDirURL, withIntermediateDirectories: false)
        try Data("inside".utf8).write(to: fakeDirURL.appendingPathComponent("keep.txt"))

        let sentinelURL = directory.appendingPathComponent("sentinel-outside.sqlite")
        try Data("sentinel-payload".utf8).write(to: sentinelURL)
        let symlinkURL = URL(fileURLWithPath: customDir)
            .appendingPathComponent("LoveLife-AutoDelete-19990102-000000.sqlite")
        try fileManager.createSymbolicLink(atPath: symlinkURL.path, withDestinationPath: sentinelURL.path)

        #expect(try matchingAutoBackupNames(in: customDir).count == 24)

        let triggerInfo = try await service.makeDeleteSafetyBackup(toDirectory: customDir, keepLast: 20)
        let remaining = try matchingAutoBackupNames(in: customDir)
        #expect(remaining.count == 20)
        let expectedKept = Set(
            [triggerInfo.fileName] + originalURLs[4...22].map { $0.lastPathComponent }
        )
        #expect(Set(remaining) == expectedKept)
        for old in originalURLs[0...3] { #expect(!fileManager.fileExists(atPath: old.path)) }
        #expect(!fileManager.fileExists(atPath: decoyOldURL.path))

        #expect(fileManager.fileExists(atPath: manualBackupURL.path))
        #expect(fileManager.fileExists(atPath: textURL.path))
        #expect(fileManager.fileExists(atPath: fakeDirURL.appendingPathComponent("keep.txt").path))
        #expect(try fileManager.destinationOfSymbolicLink(atPath: symlinkURL.path) == sentinelURL.path)
        #expect(String(decoding: try Data(contentsOf: sentinelURL), as: UTF8.self) == "sentinel-payload")

        // keepLast 传 0 时也至少保留刚生成的 1 份，且只保留最新 1 份：
        let keepOneInfo = try await service.makeDeleteSafetyBackup(toDirectory: customDir, keepLast: 0)
        let finalNames = try matchingAutoBackupNames(in: customDir)
        #expect(finalNames == [keepOneInfo.fileName])
        #expect(fileManager.fileExists(atPath: manualBackupURL.path))
        #expect(try fileManager.destinationOfSymbolicLink(atPath: symlinkURL.path) == sentinelURL.path)
    }

    @Test func deleteSafetyBackupIsValidForRestoreAndRecoversDeletedTasksAndHasNoNonEmptyWAL() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)
        let fileManager = FileManager.default

        let g = try await service.add(title: "自动备份目标G")
        let act = try await service.add(
            title: "自动备份关联行动", start: "2027-05-10", weekGoalID: g.id
        )
        let plain = try await service.add(title: "普通保留项", notes: "备注原样")
        let reviewBefore = try await service.setReview(type: .week, key: "2027-05-10", text: "备份前复盘")
        _ = try await service.setNumber(type: .week, key: "2027-05-10", field: "步数", value: 42)
        let numbersBefore = try await service.periodNumbers(type: .week, key: "2027-05-10")

        let gBefore = try await service.task(id: g.id)
        let actBefore = try await service.task(id: act.id)
        let plainBefore = try await service.task(id: plain.id)
        let statusBefore = try await service.status()

        let info = try await service.makeDeleteSafetyBackup()
        #expect(info.fileName.hasPrefix("LoveLife-AutoDelete-"))
        #expect(info.schemaVersion == 2)
        #expect(info.taskCount == statusBefore.taskCount)
        #expect(try posixMode(info.path) == 0o600)
        let autoDir = URL(fileURLWithPath: info.path).deletingLastPathComponent().path
        #expect(try posixMode(autoDir) == 0o700)
        #expect(!fileManager.fileExists(atPath: info.path + "-wal"))
        #expect(!fileManager.fileExists(atPath: info.path + "-shm"))

        _ = try await service.deleteTasks(ids: [g.id, plain.id])
        _ = try await service.setReview(type: .week, key: "2027-05-10", text: "备份后改动复盘")
        _ = try await service.setNumber(type: .week, key: "2027-05-10", field: "步数", value: 99)
        #expect(try await service.status().taskCount == statusBefore.taskCount - 2)
        await #expect(throws: PlannerError.notFound) { try await service.task(id: g.id) }

        let restored = try await service.restoreBackup(fromFile: info.path)
        #expect(restored.status.schemaVersion == 2)
        #expect(restored.status.taskCount == statusBefore.taskCount)
        #expect(restored.restoredFromFileName == info.fileName)
        #expect(try await service.task(id: g.id) == gBefore)
        #expect(try await service.task(id: plain.id) == plainBefore)
        #expect(try await service.task(id: act.id) == actBefore)
        #expect(try await service.periodRecord(type: .week, key: "2027-05-10") == reviewBefore)
        #expect(try await service.periodNumbers(type: .week, key: "2027-05-10") == numbersBefore)
        #expect(try foreignKeyViolationCount(directory: directory) == 0)
        #expect(try integrityCheckResult(directory: directory) == "ok")
    }

    @Test func batchDeleteFailureRollsBackUnlinkEventsRevisionsAndTasks() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let g = try await service.add(title: "回滚目标G")
        let p = try await service.add(title: "回滚父P")
        let x = try await service.add(title: "双关联X", weekGoalID: g.id, parentTaskID: p.id)
        let y = try await service.add(title: "仅目标Y", weekGoalID: g.id)
        let keep = try await service.add(title: "无关K")

        let tracked = [g.id, p.id, x.id, y.id, keep.id]
        var snapshots: [Int64: TaskRecord] = [:]
        var historyCounts: [Int64: Int] = [:]
        for id in tracked {
            snapshots[id] = try await service.task(id: id)
            historyCounts[id] = try await service.history(taskID: id).count
        }
        let countBefore = try await service.status().taskCount
        let eventsBefore = try eventCount(directory: directory)

        clock.advance(by: 300)
        let triggers = [
            (name: "fail_del_p", sql: "CREATE TRIGGER fail_del_p BEFORE DELETE ON tasks WHEN OLD.id = \(p.id) BEGIN SELECT RAISE(ABORT, 'injected delete failure'); END;"),
            (name: "fail_goal_unlink", sql: "CREATE TRIGGER fail_goal_unlink BEFORE UPDATE OF week_goal_id ON tasks WHEN NEW.week_goal_id IS NULL BEGIN SELECT RAISE(ABORT, 'injected goal unlink failure'); END;"),
            (name: "fail_parent_unlink", sql: "CREATE TRIGGER fail_parent_unlink BEFORE UPDATE OF parent_task_id ON tasks WHEN NEW.parent_task_id IS NULL BEGIN SELECT RAISE(ABORT, 'injected parent unlink failure'); END;"),
        ]
        for trigger in triggers {
            do {
                let raw = try openRawStore(directory: directory)
                try raw.execute(trigger.sql)
            }
            await #expect(throws: PlannerError.storageUnavailable) {
                try await service.deleteTasks(ids: [g.id, p.id])
            }
            for id in tracked {
                #expect(try await service.task(id: id) == snapshots[id])
                #expect(try await service.history(taskID: id).count == historyCounts[id])
            }
            #expect(try await service.status().taskCount == countBefore)
            #expect(try eventCount(directory: directory) == eventsBefore)
            #expect(try foreignKeyViolationCount(directory: directory) == 0)
            do {
                let raw = try openRawStore(directory: directory)
                try raw.execute("DROP TRIGGER \(trigger.name)")
            }
        }

        _ = try await service.deleteTasks(ids: [g.id, p.id])
        #expect(try await service.status().taskCount == countBefore - 2)
        #expect(try await service.task(id: x.id).weekGoalID == nil)
        #expect(try await service.task(id: x.id).parentTaskID == nil)
    }

    @Test func batchDeleteLargeBatchPerformanceAndSQLiteIntegrity() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        var targetIDs: [Int64] = []
        var survivorIDs: [Int64] = []
        let baseSeconds = Int64(clock.value.timeIntervalSince1970)
        do {
            let raw = try openRawStore(directory: directory)
            for i in 0..<300 {
                targetIDs.append(try raw.insert(title: "压测目标 \(i)", at: baseSeconds).id)
            }
            for i in 0..<200 {
                let action = try raw.insert(title: "压测关联行动 \(i)", at: baseSeconds).id
                survivorIDs.append(action)
                try raw.execute("UPDATE tasks SET week_goal_id = \(targetIDs[i]) WHERE id = \(action)")
                if i < 100 {
                    try raw.execute("UPDATE tasks SET parent_task_id = \(targetIDs[i]) WHERE id = \(action)")
                }
            }
        }

        let t0 = Date()
        let deleted = try await service.deleteTasks(ids: targetIDs)
        let elapsed = Date().timeIntervalSince(t0)
        print("LL23_PERF batch300_ms=\(Int(elapsed * 1000))")
        #expect(deleted.count == 300 && deleted.map { $0.id } == targetIDs)
        #expect(elapsed < 3.0, "300 条批量删除耗时 \(elapsed) 秒超过上限")
        #expect(try await service.status().taskCount == 200)
        #expect(Set(try await service.list().map { $0.id }) == Set(survivorIDs))
        #expect(try await service.task(id: survivorIDs[0]).revision > 1)
        #expect(try await service.task(id: survivorIDs[0]).weekGoalID == nil)
        #expect(try await service.task(id: survivorIDs[0]).parentTaskID == nil)
        #expect(try await service.task(id: survivorIDs[150]).weekGoalID == nil)
        #expect(try foreignKeyViolationCount(directory: directory) == 0)
        #expect(try integrityCheckResult(directory: directory) == "ok")

        // 超过单块 500 参数上限的 600 条跨分块正确性核对：
        var ids600: [Int64] = []
        do {
            let raw = try openRawStore(directory: directory)
            for i in 0..<600 {
                ids600.append(try raw.insert(title: "跨块目标 \(i)", at: baseSeconds + 10).id)
            }
        }
        #expect(try await service.status().taskCount == 800)
        let eventsBeforeSecondBatch = try eventCount(directory: directory)
        let reversedIDs = Array(ids600.reversed())
        let deletedSecond = try await service.deleteTasks(ids: reversedIDs)
        #expect(deletedSecond.count == 600)
        #expect(deletedSecond.map { $0.id } == reversedIDs)
        #expect(try await service.status().taskCount == 200)
        // 新增的 600 个任务自带 600 条 created 事件，删除后事件总数应回到第二批之前的值。
        #expect(try eventCount(directory: directory) == eventsBeforeSecondBatch - 600)
        #expect(try foreignKeyViolationCount(directory: directory) == 0)
        #expect(try integrityCheckResult(directory: directory) == "ok")
    }

    @Test func batchDeleteDetachesSurvivingGoalAndParentLinksWithOrderedEventsAndRevision() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let g1 = try await service.add(title: "目标一")
        let g2 = try await service.add(title: "目标二")
        let xBoth = try await service.add(
            title: "双关联存活行动", start: "2027-03-03",
            weekGoalID: g1.id, parentTaskID: g2.id
        )
        let aGoal = try await service.add(title: "仅目标关联", weekGoalID: g1.id)
        let sSub = try await service.add(title: "仅父子关联", parentTaskID: g2.id)
        let u = try await service.add(title: "无关对照任务")

        let ids = [xBoth.id, aGoal.id, sSub.id, u.id]
        var before: [Int64: TaskRecord] = [:]
        for id in ids { before[id] = try await service.task(id: id) }

        clock.advance(by: 60)
        let deleted = try await service.deleteTasks(ids: [g2.id, g1.id])
        #expect(deleted.map { $0.id } == [g2.id, g1.id])
        #expect(try await service.status().taskCount == 4)

        let nowX = try await service.task(id: xBoth.id)
        let expectedX = try #require(before[xBoth.id])
        #expect(nowX.weekGoalID == nil && nowX.parentTaskID == nil)
        #expect(nowX.revision == expectedX.revision + 2)
        #expect(nowX.status == expectedX.status && nowX.position == expectedX.position)
        #expect(nowX.scheduledStart == expectedX.scheduledStart)
        let tailX = Array(try await service.history(taskID: xBoth.id).suffix(2))
        #expect(tailX.map { $0.kind } == ["goal_changed", "parent_changed"])
        #expect(tailX[0].oldValue == String(g1.id) && tailX[0].newValue == nil)
        #expect(tailX[1].oldValue == String(g2.id) && tailX[1].newValue == nil)
        #expect(tailX.allSatisfy {
            Int64($0.occurredAt.timeIntervalSince1970) == Int64(clock.value.timeIntervalSince1970)
        })

        let nowGoalOnly = try await service.task(id: aGoal.id)
        #expect(nowGoalOnly.weekGoalID == nil && nowGoalOnly.parentTaskID == nil)
        #expect(nowGoalOnly.revision == before[aGoal.id]!.revision + 1)
        #expect(try await service.history(taskID: aGoal.id).last?.kind == "goal_changed")
        #expect(try await service.history(taskID: aGoal.id).last?.oldValue == String(g1.id))

        let nowSubOnly = try await service.task(id: sSub.id)
        #expect(nowSubOnly.parentTaskID == nil)
        #expect(nowSubOnly.revision == before[sSub.id]!.revision + 1)
        #expect(try await service.history(taskID: sSub.id).last?.kind == "parent_changed")
        #expect(try await service.history(taskID: sSub.id).last?.oldValue == String(g2.id))

        #expect(try await service.task(id: u.id) == before[u.id])

        let aSingle = try await service.add(title: "单删对照行动", weekGoalID: u.id)
        let aSingleBefore = try await service.task(id: aSingle.id)
        _ = try await service.deleteTask(id: u.id)
        let aSingleAfter = try await service.task(id: aSingle.id)
        #expect(aSingleAfter.weekGoalID == nil && aSingleAfter.revision == aSingleBefore.revision + 1)
        #expect(try await service.history(taskID: aSingle.id).last?.kind == "goal_changed")
        #expect(try await service.history(taskID: aSingle.id).last?.oldValue == String(u.id))
    }

    @Test func batchDeleteWithinBatchParentAndGoalLinksDoesNotLeaveDanglingOrTouchDeletedRows() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let g1 = try await service.add(title: "待删目标G1")
        let p1 = try await service.add(title: "待删父P1")
        let pChild = try await service.add(title: "批内子任务PChild", weekGoalID: g1.id, parentTaskID: p1.id)

        let extSub = try await service.add(title: "外部子任务", parentTaskID: p1.id)
        let extAct = try await service.add(title: "外部行动", weekGoalID: g1.id)
        let extBoth = try await service.add(title: "外部双关联", weekGoalID: g1.id, parentTaskID: p1.id)

        let keepGoal = try await service.add(title: "保留目标K")
        let keepSub = try await service.add(title: "保留目标关联K", weekGoalID: keepGoal.id)

        let beforeExtSub = try await service.task(id: extSub.id)
        let beforeExtAct = try await service.task(id: extAct.id)
        let beforeExtBoth = try await service.task(id: extBoth.id)
        let beforeKeepSub = try await service.task(id: keepSub.id)
        let hSubBefore = try await service.history(taskID: extSub.id).count
        let hActBefore = try await service.history(taskID: extAct.id).count
        let hBothBefore = try await service.history(taskID: extBoth.id).count
        let hKeepBefore = try await service.history(taskID: keepSub.id).count

        clock.advance(by: 120)
        let nowSeconds = Int64(clock.value.timeIntervalSince1970)
        let deletedIDs = [g1.id, p1.id, pChild.id]
        let deleted = try await service.deleteTasks(ids: deletedIDs)
        #expect(deleted.map { $0.id } == deletedIDs)
        #expect(try await service.status().taskCount == 5)
        for id in deletedIDs {
            await #expect(throws: PlannerError.notFound) { try await service.task(id: id) }
        }

        let nowExtBoth = try await service.task(id: extBoth.id)
        #expect(nowExtBoth.weekGoalID == nil && nowExtBoth.parentTaskID == nil)
        #expect(nowExtBoth.revision == beforeExtBoth.revision + 2)
        #expect(beforeExtSub.parentTaskID == p1.id && beforeExtAct.weekGoalID == g1.id)

        #expect(try await service.task(id: extSub.id).parentTaskID == nil)
        #expect(try await service.task(id: extSub.id).revision == beforeExtSub.revision + 1)
        #expect(try await service.task(id: extAct.id).weekGoalID == nil)
        #expect(try await service.task(id: extAct.id).revision == beforeExtAct.revision + 1)
        #expect(try await service.task(id: keepSub.id) == beforeKeepSub)

        #expect(try await service.history(taskID: extSub.id).count == hSubBefore + 1)
        #expect(try await service.history(taskID: extAct.id).count == hActBefore + 1)
        #expect(try await service.history(taskID: extBoth.id).count == hBothBefore + 2)
        #expect(try await service.history(taskID: keepSub.id).count == hKeepBefore)
        let tail = Array(try await service.history(taskID: extBoth.id).suffix(2))
        #expect(tail.map { $0.kind } == ["goal_changed", "parent_changed"])
        #expect(tail[0].oldValue == String(g1.id) && tail[1].oldValue == String(p1.id))

        // 本事务存活关联行净新增事件精确为 2 条 goal_changed + 2 条 parent_changed，且被删行事件全部清除。
        do {
            let raw = try openRawStore(directory: directory)
            #expect(try raw.integer(
                "SELECT count(*) FROM task_events WHERE occurred_at = \(nowSeconds) AND kind = 'goal_changed'"
            ) == 2)
            #expect(try raw.integer(
                "SELECT count(*) FROM task_events WHERE occurred_at = \(nowSeconds) AND kind = 'parent_changed'"
            ) == 2)
        }
        #expect(try foreignKeyViolationCount(directory: directory) == 0)
    }

    @Test func batchDeleteKeepsCollectionsPeriodRecordsNumbersPositionsAndSchemaVersion() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = BatchClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let folder = try await service.createCollection(kind: .folder, name: "目录F")
        let listL = try await service.createCollection(kind: .list, name: "清单L", parentID: folder.id)
        let l1 = try await service.add(
            title: "清单内待删1", listID: listL.id,
            start: "2027-04-05", weekKey: "2027-04-05", monthKey: "2027-04"
        )
        let l2 = try await service.add(
            title: "清单内保留2", listID: listL.id,
            start: "2027-04-06", weekKey: "2027-04-06", monthKey: "2027-04"
        )
        let l3 = try await service.add(title: "清单内待删3", listID: listL.id)
        let act = try await service.add(
            title: "关联存活行动", listID: listL.id, start: "2027-04-05", weekGoalID: l1.id
        )

        let reviewBefore = try await service.setReview(type: .week, key: "2027-04-05", text: "保留的周复盘")
        let monthReviewBefore = try await service.setReview(type: .month, key: "2027-04", text: "保留的月复盘")
        _ = try await service.setNumber(type: .week, key: "2027-04-05", field: "阅读时长", value: 3.5)
        _ = try await service.setNumber(type: .week, key: "2027-04-05", field: "零值", value: 0)
        let numbersBefore = try await service.periodNumbers(type: .week, key: "2027-04-05")
        let numbersMonthBefore = try await service.periodNumbers(type: .month, key: "2027-04")
        let l2Before = try await service.task(id: l2.id)
        let actBefore = try await service.task(id: act.id)
        let collectionsBefore = try await service.listCollections(includeArchived: true)
        let statusBefore = try await service.status()

        let deleted = try await service.deleteTasks(ids: [l3.id, l1.id])
        #expect(deleted.map { $0.id } == [l3.id, l1.id])

        #expect(try await service.listCollections(includeArchived: true) == collectionsBefore)
        #expect(try await service.task(id: l2.id) == l2Before)
        let nowAct = try await service.task(id: act.id)
        #expect(nowAct.weekGoalID == nil && nowAct.revision == actBefore.revision + 1)
        #expect(nowAct.listID == listL.id && nowAct.position == actBefore.position && nowAct.status == actBefore.status)
        #expect(Set(try await service.listTasks(listID: listL.id).map { $0.id }) == [l2.id, act.id])
        #expect(Set(try await service.dayPlan(date: "2027-04-05").items.map { $0.id }) == [act.id])
        #expect(try await service.periodRecord(type: .week, key: "2027-04-05") == reviewBefore)
        #expect(try await service.periodRecord(type: .month, key: "2027-04") == monthReviewBefore)
        #expect(try await service.periodNumbers(type: .week, key: "2027-04-05") == numbersBefore)
        #expect(try await service.periodNumbers(type: .month, key: "2027-04") == numbersMonthBefore)
        #expect(try await service.status().schemaVersion == 2)
        #expect(try await service.status().taskCount == statusBefore.taskCount - 2)

        do {
            let raw = try openRawStore(directory: directory)
            #expect(try raw.integer("PRAGMA user_version") == 2)
            #expect(try raw.integer(
                "SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name IN ('tasks','task_events','collections','period_records','period_numbers')"
            ) == 5)
        }

        let fresh = try await service.add(title: "新建不复用旧ID")
        #expect(fresh.id > max(l1.id, l3.id))
    }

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
