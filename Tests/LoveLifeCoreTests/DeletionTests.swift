import Foundation
import Testing
@testable import LoveLifeCore

private final class ClockBox: @unchecked Sendable {
    var value: Date

    init(_ value: Date) {
        self.value = value
    }

    func advance(by seconds: TimeInterval) {
        value = value.addingTimeInterval(seconds)
    }
}

final class DeletionTests {
    @Test func deleteRemovesTaskFromAllQueriesAndPersistsAcrossInstances() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let task = try await service.add(
            title: "清理普通项", notes: "临时备注",
            start: "2027-01-15", end: "2027-01-15",
            weekKey: "2027-01-15", monthKey: "2027-01"
        )
        #expect(try await service.status().taskCount == 1)

        let deleted = try await service.deleteTask(id: task.id)
        #expect(deleted == task)
        await #expect(throws: PlannerError.notFound) {
            try await service.task(id: task.id)
        }
        #expect(try await service.list().isEmpty)
        #expect(try await service.inboxTasks().isEmpty)
        #expect(try await service.dayPlan(date: "2027-01-15").items.isEmpty)
        #expect(try await service.overdueTasks(asOf: "2027-02-01").isEmpty)
        #expect(try await service.queryRange(from: "2027-01-15", to: "2027-01-15").isEmpty)
        let statusAfter = try await service.status()
        #expect(statusAfter.taskCount == 0)
        #expect(statusAfter.schemaVersion == 2)

        let reopened = makeService(directory: directory, clock: clock)
        await #expect(throws: PlannerError.notFound) {
            try await reopened.task(id: task.id)
        }
        #expect(try await reopened.list().isEmpty)
        #expect(try await reopened.status().taskCount == 0)

        let next = try await service.add(title: "新建替代任务")
        #expect(next.id > task.id)
        #expect(try await service.deleteTask(id: next.id) == next)
        #expect(try await service.status().taskCount == 0)

        let backupDir = directory.appendingPathComponent("backup-smoke", isDirectory: true)
        try FileManager.default.createDirectory(at: backupDir, withIntermediateDirectories: true)
        let backup = try await service.makeBackup(toDirectory: backupDir.path)
        #expect(backup.schemaVersion == 2)
        #expect(backup.taskCount == 0)
    }

    @Test func deleteRemovesHistoryAndEventsAndClearsMoveTraces() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let task = try await service.add(title: "多次改期任务", start: "2027-01-20")
        clock.advance(by: 60)
        _ = try await service.reschedule(id: task.id, start: "2027-01-25")
        clock.advance(by: 60)
        _ = try await service.reschedule(id: task.id, start: "2027-01-28")
        clock.advance(by: 60)
        _ = try await service.complete(id: task.id)
        clock.advance(by: 60)
        _ = try await service.reopen(id: task.id)
        clock.advance(by: 60)
        _ = try await service.cancel(id: task.id)

        #expect(try await service.history(taskID: task.id).count >= 6)
        #expect(try await service.dayPlan(date: "2027-01-20").movedAway.contains { $0.taskID == task.id })

        _ = try await service.deleteTask(id: task.id)

        await #expect(throws: PlannerError.notFound) {
            try await service.history(taskID: task.id)
        }
        #expect(try await service.dayPlan(date: "2027-01-20").movedAway.allSatisfy { $0.taskID != task.id })
        #expect(try await service.list().isEmpty)

        do {
            let raw = try openRawStore(directory: directory)
            #expect(try raw.integer("SELECT count(*) FROM task_events WHERE task_id = \(task.id)") == 0)
            #expect(try raw.integer("SELECT count(*) FROM tasks WHERE id = \(task.id)") == 0)
            #expect(try raw.integer("SELECT count(*) FROM pragma_foreign_key_check") == 0)
        }
    }

    @Test func deleteTaskKeepsCollectionAndOtherListTasks() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let folder = try await service.createCollection(kind: .folder, name: "测试夹")
        let l1 = try await service.createCollection(kind: .list, name: "清单一", parentID: folder.id)
        let l2 = try await service.createCollection(kind: .list, name: "清单二")
        let t1 = try await service.add(title: "清单内待删", listID: l1.id)
        let t2 = try await service.add(title: "清单内保留", listID: l1.id)
        let t3 = try await service.add(title: "另一清单保留", listID: l2.id)

        let beforeCollections = try await service.listCollections(includeArchived: true)
        _ = try await service.deleteTask(id: t1.id)

        #expect(try await service.listCollections(includeArchived: true) == beforeCollections)
        #expect(try await service.listTasks(listID: l1.id).map(\.id) == [t2.id])
        #expect(try await service.listTasks(listID: l2.id).map(\.id) == [t3.id])
        await #expect(throws: PlannerError.notFound) {
            try await service.task(id: t1.id)
        }
    }

    @Test func deleteTaskDoesNotChangePeriodRecordsOrPeriodNumbers() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        _ = try await service.setReview(type: .day, key: "2027-02-01", text: "日复盘虚构")
        _ = try await service.setReview(type: .week, key: "2027-02-01", text: "周复盘虚构")
        _ = try await service.setReview(type: .month, key: "2027-02", text: "月复盘虚构")
        _ = try await service.setNumber(type: .week, key: "2027-02-01", field: "资金", value: -2.5)
        _ = try await service.setNumber(type: .week, key: "2027-02-01", field: "次数", value: 0)
        _ = try await service.setNumber(type: .month, key: "2027-02", field: "收入", value: 1200)
        _ = try await service.setNumber(type: .month, key: "2027-02", field: "结余", value: 0)

        let dayReviewBefore = try await service.periodRecord(type: .day, key: "2027-02-01")
        let weekReviewBefore = try await service.periodRecord(type: .week, key: "2027-02-01")
        let monthReviewBefore = try await service.periodRecord(type: .month, key: "2027-02")
        let weekNumbersBefore = try await service.periodNumbers(type: .week, key: "2027-02-01")
        let monthNumbersBefore = try await service.periodNumbers(type: .month, key: "2027-02")

        let task = try await service.add(
            title: "同周期排期任务", start: "2027-02-01", weekKey: "2027-02-01", monthKey: "2027-02"
        )
        _ = try await service.deleteTask(id: task.id)

        #expect(try await service.periodRecord(type: .day, key: "2027-02-01") == dayReviewBefore)
        #expect(try await service.periodRecord(type: .week, key: "2027-02-01") == weekReviewBefore)
        #expect(try await service.periodRecord(type: .month, key: "2027-02") == monthReviewBefore)
        #expect(try await service.periodNumbers(type: .week, key: "2027-02-01") == weekNumbersBefore)
        #expect(try await service.periodNumbers(type: .month, key: "2027-02") == monthNumbersBefore)

        do {
            let raw = try openRawStore(directory: directory)
            #expect(try raw.integer("SELECT count(*) FROM period_records") == 3)
            #expect(try raw.integer("SELECT count(*) FROM period_numbers") == 4)
            #expect(try raw.integer("SELECT count(*) FROM pragma_foreign_key_check") == 0)
        }
    }

    @Test func deleteMissingOrRepeatedIDThrowsNotFoundWithoutSideEffects() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        await #expect(throws: PlannerError.notFound) {
            try await service.deleteTask(id: 999_999)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.deleteTask(id: 0)
        }
        #expect(try await service.status().taskCount == 0)

        let task = try await service.add(title: "只删一次")
        _ = try await service.deleteTask(id: task.id)
        await #expect(throws: PlannerError.notFound) {
            try await service.deleteTask(id: task.id)
        }
        #expect(try await service.status().taskCount == 0)

        do {
            let raw = try openRawStore(directory: directory)
            #expect(try raw.integer("SELECT count(*) FROM task_events") == 0)
            #expect(try raw.integer("SELECT count(*) FROM pragma_foreign_key_check") == 0)
        }
    }

    @Test func deleteGoalDetachesLinkedActionsWithRevisionAndEvent() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let goal = try await service.add(title: "周目标G")
        let a1 = try await service.add(title: "关联行动A1", start: "2027-02-01", weekGoalID: goal.id)
        let a2 = try await service.add(title: "关联行动A2", start: "2027-02-02", weekGoalID: goal.id)
        let b = try await service.add(title: "无目标对照B", start: "2027-02-03")
        let a1Before = try await service.task(id: a1.id)
        let a2Before = try await service.task(id: a2.id)
        let bBefore = try await service.task(id: b.id)

        clock.advance(by: 120)
        let deleted = try await service.deleteTask(id: goal.id)
        #expect(deleted == goal)

        let nowA1 = try await service.task(id: a1.id)
        let nowA2 = try await service.task(id: a2.id)
        #expect(nowA1.weekGoalID == nil)
        #expect(nowA2.weekGoalID == nil)
        #expect(nowA1.status == a1Before.status)
        #expect(nowA2.status == a2Before.status)
        #expect(nowA1.title == a1Before.title && nowA1.scheduledStart == a1Before.scheduledStart)
        #expect(nowA1.revision == a1Before.revision + 1)
        #expect(nowA2.revision == a2Before.revision + 1)

        let h1 = try await service.history(taskID: a1.id)
        let h2 = try await service.history(taskID: a2.id)
        let last1 = try #require(h1.last)
        let last2 = try #require(h2.last)
        #expect(last1.kind == "goal_changed" && last2.kind == "goal_changed")
        #expect(last1.oldValue == String(goal.id) && last1.newValue == nil)
        #expect(last2.oldValue == String(goal.id) && last2.newValue == nil)
        #expect(last1.occurredAt == clock.value && last2.occurredAt == clock.value)

        #expect(try await service.task(id: b.id) == bBefore)
        let reopened = makeService(directory: directory, clock: clock)
        #expect(try await reopened.task(id: a1.id).weekGoalID == nil)
        await #expect(throws: PlannerError.notFound) {
            try await service.linkedActions(goalID: goal.id)
        }
    }

    @Test func deleteFailureRollsBackUnlinkAndKeepsTaskAndEvents() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let goal = try await service.add(title: "待失败回滚目标")
        let action = try await service.add(title: "回滚保护行动", weekGoalID: goal.id)
        let gBefore = try await service.task(id: goal.id)
        let aBefore = try await service.task(id: action.id)
        let gEventsBefore = try await service.history(taskID: goal.id).count
        let aEventsBefore = try await service.history(taskID: action.id).count

        do {
            let raw = try openRawStore(directory: directory)
            try raw.execute("CREATE TRIGGER fail_delete_g BEFORE DELETE ON tasks WHEN OLD.id = \(goal.id) BEGIN SELECT RAISE(ABORT, 'injected delete failure'); END;")
        }

        await #expect(throws: PlannerError.storageUnavailable) {
            try await service.deleteTask(id: goal.id)
        }

        #expect(try await service.task(id: goal.id) == gBefore)
        #expect(try await service.task(id: action.id) == aBefore)
        #expect(try await service.history(taskID: goal.id).count == gEventsBefore)
        #expect(try await service.history(taskID: action.id).count == aEventsBefore)

        do {
            let raw = try openRawStore(directory: directory)
            try raw.execute("DROP TRIGGER fail_delete_g")
            #expect(try raw.integer("SELECT count(*) FROM pragma_foreign_key_check") == 0)
        }

        _ = try await service.deleteTask(id: goal.id)
        await #expect(throws: PlannerError.notFound) {
            try await service.task(id: goal.id)
        }
        #expect(try await service.task(id: action.id).weekGoalID == nil)
    }

    @Test func deleteParentDetachesSubtasksWithoutDeletingThemAndDeletingChildKeepsParent() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let p = try await service.add(title: "父任务P")
        let c1 = try await service.add(title: "子任务C1", parentTaskID: p.id)
        let c2 = try await service.add(title: "子任务C2", parentTaskID: p.id)
        let c1Before = try await service.task(id: c1.id)
        let c2Before = try await service.task(id: c2.id)

        _ = try await service.deleteTask(id: p.id)

        await #expect(throws: PlannerError.notFound) {
            try await service.task(id: p.id)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.subtasks(parentID: p.id)
        }
        let nowC1 = try await service.task(id: c1.id)
        let nowC2 = try await service.task(id: c2.id)
        #expect(nowC1.parentTaskID == nil && nowC2.parentTaskID == nil)
        #expect(nowC1.status == c1Before.status && nowC2.status == c2Before.status)
        #expect(nowC1.revision == c1Before.revision + 1)
        #expect(nowC2.revision == c2Before.revision + 1)
        let hc1 = try #require(try await service.history(taskID: c1.id).last)
        let hc2 = try #require(try await service.history(taskID: c2.id).last)
        #expect(hc1.kind == "parent_changed" && hc1.oldValue == String(p.id) && hc1.newValue == nil)
        #expect(hc2.kind == "parent_changed" && hc2.oldValue == String(p.id) && hc2.newValue == nil)

        let p2 = try await service.add(title: "父任务P2")
        let c3 = try await service.add(title: "子任务C3", parentTaskID: p2.id)
        let p2Before = try await service.task(id: p2.id)
        let deletedC3 = try await service.deleteTask(id: c3.id)
        #expect(deletedC3.parentTaskID == p2.id)
        await #expect(throws: PlannerError.notFound) {
            try await service.task(id: c3.id)
        }
        #expect(try await service.task(id: p2.id) == p2Before)
        #expect(try await service.subtasks(parentID: p2.id).isEmpty)
    }

    @Test func deleteTargetClearsBothGoalAndParentOnSameAction() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        let g = try await service.add(title: "目标与父双重身份G")
        let x = try await service.add(title: "双重关联子任务X", weekGoalID: g.id, parentTaskID: g.id)
        let xBefore = try await service.task(id: x.id)

        _ = try await service.deleteTask(id: g.id)

        let nowX = try await service.task(id: x.id)
        #expect(nowX.weekGoalID == nil)
        #expect(nowX.parentTaskID == nil)
        #expect(nowX.revision == xBefore.revision + 2)
        let events = try await service.history(taskID: x.id)
        let tail = Array(events.suffix(2))
        #expect(tail.map(\.kind) == ["goal_changed", "parent_changed"])
        #expect(tail.allSatisfy { $0.oldValue == String(g.id) && $0.newValue == nil })
    }

    @Test func testCleanupScenarioRestoresInitialTaskCount() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = ClockBox(Date(timeIntervalSince1970: 1_800_000_000))
        let service = makeService(directory: directory, clock: clock)

        _ = try await service.add(title: "日常保留甲")
        _ = try await service.add(title: "日常保留乙")
        let initial = try await service.status()
        let baselineList = Set(try await service.list().map(\.id))

        let goal1 = try await service.add(title: "LL验收测试-01")
        let goal2 = try await service.add(title: "LL验收测试-02")
        var createdIDs: [Int64] = [goal1.id, goal2.id]
        for index in 3...14 {
            clock.advance(by: 30)
            let goalID = index % 2 == 1 ? goal1.id : goal2.id
            let action = try await service.add(
                title: String(format: "LL验收测试-%02d", index),
                start: "2027-02-03",
                weekGoalID: goalID
            )
            createdIDs.append(action.id)
            if index % 3 == 0 {
                clock.advance(by: 30)
                _ = try await service.reschedule(id: action.id, start: "2027-02-04")
            }
            if index % 4 == 0 {
                clock.advance(by: 30)
                _ = try await service.complete(id: action.id)
            }
        }
        for index in 15...20 {
            clock.advance(by: 30)
            let child = try await service.add(
                title: String(format: "LL验收测试-%02d", index),
                parentTaskID: goal1.id
            )
            createdIDs.append(child.id)
        }

        #expect(createdIDs.count == 20)
        #expect(Set(createdIDs).count == 20)
        #expect(try await service.status().taskCount == initial.taskCount + 20)

        let restIDs = createdIDs.filter { $0 != goal1.id && $0 != goal2.id }
        let orderedIDs = [goal1.id, goal2.id] + restIDs
        for id in orderedIDs {
            _ = try await service.deleteTask(id: id)
        }

        let finalStatus = try await service.status()
        #expect(finalStatus.taskCount == initial.taskCount)
        #expect(finalStatus.schemaVersion == 2 && initial.schemaVersion == 2)
        let finalList = try await service.list()
        #expect(Set(finalList.map(\.id)) == baselineList)
        #expect(finalList.allSatisfy { !$0.title.hasPrefix("LL验收测试-") })

        let idCSV = orderedIDs.map(String.init).joined(separator: ",")
        do {
            let raw = try openRawStore(directory: directory)
            #expect(try raw.integer("SELECT count(*) FROM task_events WHERE task_id IN (\(idCSV))") == 0)
            #expect(try raw.integer("SELECT count(*) FROM pragma_foreign_key_check") == 0)
        }
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("LoveLife deletion \(UUID().uuidString)", isDirectory: true)
    }

    private func makeService(directory: URL, clock: ClockBox) -> PlannerService {
        makeService(directory: directory, now: { clock.value })
    }

    private func makeService(
        directory: URL,
        now: @escaping @Sendable () -> Date
    ) -> PlannerService {
        PlannerService(
            environment: ["LOVELIFE_DATA_DIR": directory.path],
            timeZone: TimeZone(identifier: "Asia/Shanghai")!,
            now: now
        )
    }

    private func openRawStore(directory: URL) throws -> SQLiteStore {
        try SQLiteStore(url: StoreLocation.databaseURL(environment: ["LOVELIFE_DATA_DIR": directory.path]))
    }
}
