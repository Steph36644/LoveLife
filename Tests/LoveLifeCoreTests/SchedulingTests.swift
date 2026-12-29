import Foundation
import Testing
@testable import LoveLifeCore

private final class ClockBox: @unchecked Sendable {
    var value: Date

    init(_ value: Date) {
        self.value = value
    }
}

final class SchedulingTests {
    @Test func taskDetailAddValidationAndNotesNormalization() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let service = makeService(directory: directory, now: { fixedNow })

        let task = try await service.add(
            title: "  画出星座轮廓  ",
            notes: "第一行\r\n第二行",
            start: "2027-02-01",
            weekKey: "2027-02-03"
        )
        #expect(task.title == "画出星座轮廓")
        #expect(task.notes == "第一行\n第二行")
        #expect(task.scheduledStart == "2027-02-01")
        #expect(task.scheduledEnd == "2027-02-01")
        #expect(task.weekKey == "2027-02-01")
        #expect(task.status == .open)
        #expect(task.position >= 1)
        #expect(try await service.task(id: task.id) == task)
        await #expect(throws: PlannerError.notFound) {
            try await service.task(id: 999_999)
        }
        await #expect(throws: PlannerError.invalidNotes) {
            try await service.add(title: "坏备注", notes: "a\0b")
        }
        await #expect(throws: PlannerError.invalidDate) {
            try await service.add(title: "x", start: "2027-02-03", end: "2027-02-01")
        }
        await #expect(throws: PlannerError.invalidDate) {
            try await service.add(title: "x", start: nil, end: "2027-02-01")
        }
        await #expect(throws: PlannerError.invalidPeriod) {
            try await service.add(title: "x", monthKey: "2027-13")
        }

        let untouched = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: untouched) }
        let invalidService = makeService(directory: untouched, now: { fixedNow })
        await #expect(throws: PlannerError.invalidTitle) {
            try await invalidService.add(title: "a\nb")
        }
        #expect(!FileManager.default.fileExists(atPath: untouched.path))
    }

    @Test func statusTransitionsAreIdempotentAndRecordHistory() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let formatter = ISO8601DateFormatter()
        let clock = ClockBox(try #require(formatter.date(from: "2027-01-31T10:00:00Z")))
        let service = makeService(directory: directory, clock: clock)
        let task = try await service.add(title: "记录星轨", start: "2027-01-31")
        #expect(try await service.history(taskID: task.id).map(\.kind) == ["created"])

        clock.value = try #require(formatter.date(from: "2027-02-02T09:30:00Z"))
        let completed = try await service.complete(id: task.id)
        #expect(completed.status == .completed)
        #expect(completed.completedAt == clock.value)
        #expect(completed.cancelledAt == nil)
        let repeated = try await service.complete(id: task.id)
        #expect(repeated.revision == completed.revision)
        #expect(repeated.completedAt == completed.completedAt)

        clock.value = try #require(formatter.date(from: "2027-02-03T09:30:00Z"))
        let reopened = try await service.reopen(id: task.id)
        #expect(reopened.status == .open)
        #expect(reopened.completedAt == nil)
        #expect(reopened.cancelledAt == nil)
        clock.value = try #require(formatter.date(from: "2027-02-04T09:30:00Z"))
        let cancelled = try await service.cancel(id: task.id)
        #expect(cancelled.status == .cancelled)
        #expect(cancelled.cancelledAt == clock.value)
        #expect(cancelled.completedAt == nil)

        let history = try await service.history(taskID: task.id)
        #expect(history.map(\.kind) == ["created", "status_changed", "status_changed", "status_changed"])
        #expect(history.map(\.id) == history.map(\.id).sorted())
        #expect(Set(history.map(\.id)).count == history.count)
        await #expect(throws: PlannerError.notFound) {
            try await service.history(taskID: 999_999)
        }
    }

    @Test func updateTaskWritesCompactDetailsEvent() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let service = makeService(directory: directory, now: { fixedNow })
        let task = try await service.add(title: "旧标题", notes: "原备注")
        let unchanged = try await service.updateTask(id: task.id)
        #expect(unchanged == task)

        let updated = try await service.updateTask(id: task.id, title: "新标题", notes: "新\n备注")
        #expect(updated.title == "新标题")
        #expect(updated.notes == "新\n备注")
        #expect(updated.revision == task.revision + 1)
        let history = try await service.history(taskID: task.id)
        let event = try #require(history.last)
        #expect(event.kind == "details_updated")
        #expect(event.oldValue == "title,notes")
        #expect(event.newValue == "新标题")
        for item in history {
            let text = [
                item.oldStart, item.oldEnd, item.newStart, item.newEnd,
                item.oldValue, item.newValue,
            ].compactMap { $0 }
            #expect(text.allSatisfy { !$0.contains("新\n备注") })
        }
    }

    @Test func dayRangeVisibilityAndOverdueRulesMatchSpecExamples() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let formatter = ISO8601DateFormatter()
        let clock = ClockBox(try #require(formatter.date(from: "2027-02-01T12:00:00Z")))
        let service = makeService(directory: directory, clock: clock)
        let range = try await service.add(title: "折观星卡", start: "2027-01-30", end: "2027-02-01")

        for day in ["2027-01-30", "2027-01-31", "2027-02-01"] {
            #expect(try await service.dayPlan(date: day, asOf: "2027-02-01").items.map(\.id) == [range.id])
        }
        #expect(try await service.dayPlan(date: "2027-01-29").items.isEmpty)
        #expect(try await service.dayPlan(date: "2027-02-02").items.isEmpty)
        #expect(try await service.queryRange(from: "2027-01-31", to: "2027-02-02", asOf: "2027-02-01").map(\.id) == [range.id])
        #expect(try await service.queryRange(from: "2027-02-02", to: "2027-02-02").isEmpty)
        #expect(try await service.overdueTasks(asOf: "2027-02-01").isEmpty)
        #expect(try await service.overdueTasks(asOf: "2027-02-02").map(\.id) == [range.id])

        clock.value = try #require(formatter.date(from: "2027-02-02T12:00:00Z"))
        _ = try await service.complete(id: range.id)
        #expect(try await service.overdueTasks(asOf: "2027-02-02").isEmpty)
        #expect(try await service.dayPlan(date: "2027-01-30", asOf: "2027-02-02").items.first?.status == .completed)

        let cross = try await service.add(title: "跨日星图", start: "2027-01-31", end: "2027-02-02")
        #expect(try await service.overdueTasks(asOf: "2027-02-01").map(\.id).contains(cross.id) == false)
        let originalDay = try await service.dayPlan(date: "2027-01-31", asOf: "2027-02-01")
        #expect(originalDay.items.first { $0.id == cross.id }?.isOverdue == false)
    }

    @Test func pastSingleDayStaysInOriginalDayWithoutAutoRollover() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let formatter = ISO8601DateFormatter()
        let clock = ClockBox(try #require(formatter.date(from: "2027-02-01T12:00:00Z")))
        let service = makeService(directory: directory, clock: clock)
        let a = try await service.add(title: "昨日 A", start: "2027-01-31")
        let b = try await service.add(title: "昨日 B", start: "2027-01-31")
        try await service.reorder(scope: .day("2027-01-31"), orderedIDs: [b.id, a.id])

        #expect(try await service.dayPlan(date: "2027-01-31", asOf: "2027-02-01").items.map(\.id) == [b.id, a.id])
        #expect(try await service.dayPlan(date: "2027-02-01", asOf: "2027-02-01").items.isEmpty)
        let overdue = try await service.overdueTasks(asOf: "2027-02-01")
        #expect(overdue.map(\.id) == [b.id, a.id])
        #expect(overdue.allSatisfy { $0.isOverdue })

        clock.value = try #require(formatter.date(from: "2027-02-02T12:00:00Z"))
        _ = try await service.complete(id: a.id)
        _ = try await service.cancel(id: b.id)
        let original = try await service.dayPlan(date: "2027-01-31", asOf: "2027-02-02")
        #expect(original.items.map(\.id) == [b.id, a.id])
        #expect(original.items.map(\.status) == [.cancelled, .completed])
        #expect(try await service.overdueTasks(asOf: "2027-02-02").isEmpty)
        #expect(try await service.dayPlan(date: "2027-02-02", asOf: "2027-02-02").items.isEmpty)
    }

    @Test func weekTaskScheduledToDaySharesIdentityAndCrossWeekKeepsGoal() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_801_195_200)
        let service = makeService(directory: directory, now: { fixedNow })
        let oldWeek = try await service.add(title: "选定观星地点", weekKey: "2027-01-25")
        let nextWeek = try await service.add(title: "做一张观星卡", weekKey: "2027-02-01")

        let initialWeek = try await service.weekPlan(containing: "2027-02-03")
        #expect(initialWeek.periodKey == "2027-02-01")
        #expect(initialWeek.items.map(\.id) == [nextWeek.id])
        #expect(!initialWeek.items.map(\.id).contains(oldWeek.id))
        #expect(try await service.overdueTasks(asOf: "2027-03-01").isEmpty)

        let scheduled = try await service.reschedule(id: nextWeek.id, start: "2027-02-01")
        #expect(scheduled.id == nextWeek.id)
        #expect(scheduled.weekKey == "2027-02-01")
        #expect(try await service.weekPlan(containing: "2027-02-03").items.map(\.id) == [nextWeek.id])
        #expect(try await service.dayPlan(date: "2027-02-01").items.map(\.id) == [nextWeek.id])
        _ = try await service.complete(id: nextWeek.id)
        #expect(try await service.weekPlan(containing: "2027-02-03").items.first?.status == .completed)
        #expect(try await service.dayPlan(date: "2027-02-01").items.first?.status == .completed)

        let month = try await service.add(title: "二月目标", monthKey: "2027-02")
        #expect(try await service.monthPlan(month: "2027-02").items.map(\.id) == [month.id])
        let weekAfterMonth = try await service.weekPlan(containing: "2027-02-03")
        #expect(!weekAfterMonth.items.map(\.id).contains(month.id))
        await #expect(throws: PlannerError.invalidPeriod) {
            try await service.monthPlan(month: "2027-13")
        }
    }

    @Test func reorderUsesScopeSlotsAndProtectsOtherScopes() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_801_195_200)
        let service = makeService(directory: directory, now: { fixedNow })
        let w1 = try await service.add(title: "周任务一", weekKey: "2027-02-01")
        let w2 = try await service.add(title: "周任务二", start: "2027-02-01", weekKey: "2027-02-01")
        let x = try await service.add(title: "日任务", start: "2027-02-01", weekKey: "2027-02-01")
        #expect(w1.position < w2.position)
        #expect(w2.position < x.position)
        #expect(try await service.dayPlan(date: "2027-02-01").items.map(\.id) == [w2.id, x.id])

        try await service.reorder(scope: .day("2027-02-01"), orderedIDs: [x.id, w2.id])
        #expect(try await service.dayPlan(date: "2027-02-01").items.map(\.id) == [x.id, w2.id])
        #expect(try await service.task(id: w1.id).position == w1.position)
        #expect(try await service.weekPlan(containing: "2027-02-03").items.map(\.id) == [w1.id, x.id, w2.id])
        await #expect(throws: PlannerError.conflict) {
            try await service.reorder(scope: .day("2027-02-01"), orderedIDs: [x.id])
        }
        await #expect(throws: PlannerError.conflict) {
            try await service.reorder(scope: .day("2027-02-01"), orderedIDs: [x.id, 999_999])
        }
        #expect(try await service.dayPlan(date: "2027-02-01").items.map(\.id) == [x.id, w2.id])
        let before = try await service.dayPlan(date: "2027-02-01").items
        try await service.reorder(scope: .day("2027-02-01"), orderedIDs: [x.id, w2.id])
        let after = try await service.dayPlan(date: "2027-02-01").items
        #expect(after.map(\.revision) == before.map(\.revision))
    }

    @Test func setWeekAndMonthListMembershipOnlyTouchesOwnColumn() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_801_195_200)
        let service = makeService(directory: directory, now: { fixedNow })
        let task = try await service.add(title: "归类任务", start: "2027-02-01")
        let weekly = try await service.setWeekList(taskID: task.id, weekKey: "2027-02-03")
        #expect(weekly.weekKey == "2027-02-01")
        #expect(weekly.position == task.position)
        #expect(weekly.scheduledStart == task.scheduledStart)
        #expect(weekly.scheduledEnd == task.scheduledEnd)
        _ = try await service.setWeekList(taskID: task.id, weekKey: nil)
        #expect(try await service.weekPlan(containing: "2027-02-03").items.isEmpty)
        #expect(try await service.dayPlan(date: "2027-02-01").items.map(\.id) == [task.id])
        await #expect(throws: PlannerError.invalidPeriod) {
            try await service.setMonthList(taskID: task.id, monthKey: "2027-13")
        }
    }

    @Test func goalLinksAndSubtasksHaveIndependentState() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_801_195_200)
        let service = makeService(directory: directory, now: { fixedNow })
        let goal = try await service.add(title: "做一张观星卡", weekKey: "2027-02-01")
        let action = try await service.add(
            title: "画出星座轮廓", start: "2027-02-01", weekGoalID: goal.id
        )
        let moved = try await service.reschedule(id: action.id, start: "2027-02-08")
        #expect(moved.id == action.id)
        #expect(moved.scheduledStart == "2027-02-08")
        #expect(moved.weekGoalID == goal.id)
        #expect(try await service.list().filter { $0.id == action.id }.count == 1)

        _ = try await service.complete(id: action.id)
        _ = try await service.cancel(id: goal.id)
        #expect(try await service.task(id: action.id).status == .completed)
        #expect(try await service.linkedActions(goalID: goal.id).map(\.id) == [action.id])
        _ = try await service.setWeekGoal(taskID: action.id, goalID: nil)
        #expect(try await service.linkedActions(goalID: goal.id).isEmpty)
        await #expect(throws: PlannerError.invalidRelation) {
            try await service.setWeekGoal(taskID: action.id, goalID: action.id)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.setWeekGoal(taskID: action.id, goalID: 999_999)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.setWeekGoal(taskID: 999_999, goalID: 999_999)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.setParent(taskID: 999_999, parentID: 999_999)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.linkedActions(goalID: 999_999)
        }

        let parent = try await service.add(title: "父任务")
        let child = try await service.add(title: "剪星图", parentTaskID: parent.id)
        _ = try await service.cancel(id: parent.id)
        #expect(try await service.task(id: child.id).status == .open)
        #expect(try await service.task(id: child.id).parentTaskID == parent.id)
        let sameParent = try await service.setParent(taskID: child.id, parentID: parent.id)
        #expect(sameParent.revision == child.revision)
        await #expect(throws: PlannerError.taskCycle) {
            try await service.add(title: "孙任务", parentTaskID: child.id)
        }
        await #expect(throws: PlannerError.taskCycle) {
            try await service.setParent(taskID: child.id, parentID: child.id)
        }
        #expect(try await service.subtasks(parentID: parent.id).map(\.id) == [child.id])
        let detached = try await service.setParent(taskID: child.id, parentID: nil)
        #expect(detached.parentTaskID == nil)
        #expect(try await service.subtasks(parentID: parent.id).isEmpty)
    }

    @Test func movedAwayTracksOriginalDateWithoutCountingAsTodo() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let service = makeService(directory: directory, now: { fixedNow })
        let task = try await service.add(title: "移动星图", start: "2027-01-31")
        _ = try await service.reschedule(id: task.id, start: "2027-02-03")
        _ = try await service.reschedule(id: task.id, start: "2027-02-05")

        let original = try await service.dayPlan(date: "2027-01-31", asOf: "2027-02-01")
        #expect(original.items.isEmpty)
        #expect(original.movedAway.count == 1)
        #expect(original.movedAway[0].taskID == task.id)
        #expect(original.movedAway[0].currentScheduledStart == "2027-02-05")
        #expect(original.movedAway[0].currentScheduledEnd == "2027-02-05")
        let intermediate = try await service.dayPlan(date: "2027-02-03", asOf: "2027-02-01")
        #expect(intermediate.items.isEmpty)
        #expect(intermediate.movedAway.count == 1)
        #expect(intermediate.movedAway[0].currentScheduledStart == "2027-02-05")
        let current = try await service.dayPlan(date: "2027-02-05")
        #expect(current.items.map(\.id) == [task.id])
        #expect(current.movedAway.isEmpty)

        _ = try await service.reschedule(id: task.id, start: "2027-01-31")
        let restored = try await service.dayPlan(date: "2027-01-31")
        #expect(restored.items.map(\.id) == [task.id])
        #expect(restored.movedAway.isEmpty)
    }

    @Test func moveTracePicksLatestEventByIDAndShowsCurrentDates() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let service = makeService(directory: directory, now: { fixedNow })
        let task = try await service.add(title: "同秒连续改期", start: "2027-01-31")
        _ = try await service.reschedule(id: task.id, start: "2027-02-03")
        _ = try await service.reschedule(id: task.id, start: "2027-02-05")

        let plan = try await service.dayPlan(date: "2027-01-31", asOf: "2027-02-01")
        #expect(plan.items.isEmpty)
        #expect(plan.movedAway.count == 1)
        let trace = try #require(plan.movedAway.first)
        #expect(trace.oldStart == "2027-01-31")
        #expect(trace.newStart == "2027-02-03")
        #expect(trace.currentScheduledStart == "2027-02-05")
        #expect(trace.currentScheduledEnd == "2027-02-05")

        let repeated = try await service.add(title: "同一旧日多次移出", start: "2027-01-31")
        _ = try await service.reschedule(id: repeated.id, start: "2027-02-03")
        _ = try await service.reschedule(id: repeated.id, start: "2027-01-31")
        _ = try await service.reschedule(id: repeated.id, start: "2027-02-05")
        let events = try await service.history(taskID: repeated.id)
        let expected = try #require(events.last {
            $0.kind == "rescheduled" && $0.oldStart == "2027-01-31"
        })
        let repeatedTrace = try #require(
            try await service.dayPlan(date: "2027-01-31").movedAway.first {
                $0.taskID == repeated.id
            }
        )
        #expect(repeatedTrace.id == expected.id)
        #expect(repeatedTrace.oldStart == "2027-01-31")
        #expect(repeatedTrace.newStart == "2027-02-05")
        #expect(repeatedTrace.currentScheduledStart == "2027-02-05")
    }

    @Test func dayPlanItemsAndMovedAwayShareSnapshotDuringConcurrentReschedules() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let service = makeService(directory: directory, now: { fixedNow })
        let task = try await service.add(title: "并发改期", start: "2027-01-31")
        for index in 0..<80 {
            _ = try await service.add(title: "填充 \(index)", start: "2027-01-31")
        }
        let writerService = makeService(directory: directory, now: { fixedNow })
        let writer = Task {
            for index in 0..<300 {
                _ = try await writerService.reschedule(
                    id: task.id,
                    start: index.isMultiple(of: 2) ? "2027-02-05" : "2027-01-31"
                )
            }
        }
        await Task.yield()
        var inconsistencies = 0
        for _ in 0..<300 {
            let plan = try await service.dayPlan(date: "2027-01-31")
            let inItems = plan.items.contains { $0.id == task.id }
            let inMovedAway = plan.movedAway.contains { $0.taskID == task.id }
            if inItems == inMovedAway { inconsistencies += 1 }
        }
        try await writer.value
        #expect(inconsistencies == 0)
    }

    @Test func dayPlanReadsSnapshotWithoutBlockingOnExternalWriter() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)
        let service = makeService(directory: directory, now: { fixedNow })
        let task = try await service.add(title: "已提交标题", start: "2027-01-31")
        let url = try StoreLocation.databaseURL(environment: ["LOVELIFE_DATA_DIR": directory.path])
        let external = try SQLiteStore(url: url)
        try external.execute("BEGIN IMMEDIATE")
        defer { try? external.execute("ROLLBACK") }
        try external.execute("UPDATE tasks SET title = '外部未提交' WHERE id = \(task.id)")

        let started = Date()
        let plan = try await service.dayPlan(date: "2027-01-31")
        let elapsed = Date().timeIntervalSince(started)
        #expect(elapsed < 1.0)
        #expect(plan.items.map(\.id) == [task.id])
        #expect(plan.items.first?.title == "已提交标题")
        #expect(plan.movedAway.isEmpty)
        try external.execute("COMMIT")
        #expect(try await service.task(id: task.id).title == "外部未提交")
    }

    @Test func reorderSupportsEveryScopeAndRepairsDuplicateSlots() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_801_195_200)
        let service = makeService(directory: directory, now: { fixedNow })
        _ = try await service.status()
        let url = try StoreLocation.databaseURL(environment: ["LOVELIFE_DATA_DIR": directory.path])
        let store = try SQLiteStore(url: url)
        try store.execute("""
            INSERT INTO collections(id, kind, name, archived, position, created_at)
            VALUES (1, 'list', '虚构清单', 0, 1, 0)
            """)
        let a = try await service.add(title: "A", start: "2027-02-01", weekKey: "2027-02-01", monthKey: "2027-02")
        let b = try await service.add(title: "B", start: "2027-02-01", weekKey: "2027-02-01", monthKey: "2027-02")
        let c = try await service.add(title: "C", listID: 1, start: "2027-02-01", weekKey: "2027-02-01", monthKey: "2027-02")
        let d = try await service.add(title: "D", listID: 1, start: "2027-02-01", weekKey: "2027-02-01", monthKey: "2027-02")

        try await service.reorder(scope: .day("2027-02-01"), orderedIDs: [d.id, c.id, b.id, a.id])
        #expect(try await service.dayPlan(date: "2027-02-01").items.map(\.id) == [d.id, c.id, b.id, a.id])
        try await service.reorder(scope: .week("2027-02-03"), orderedIDs: [a.id, b.id, c.id, d.id])
        #expect(try await service.weekPlan(containing: "2027-02-01").items.map(\.id) == [a.id, b.id, c.id, d.id])
        try await service.reorder(scope: .month("2027-02"), orderedIDs: [d.id, c.id, b.id, a.id])
        #expect(try await service.monthPlan(month: "2027-02").items.map(\.id) == [d.id, c.id, b.id, a.id])
        try await service.reorder(scope: .inbox, orderedIDs: [b.id, a.id])
        let inboxB = try await service.task(id: b.id)
        let inboxA = try await service.task(id: a.id)
        #expect(inboxB.position < inboxA.position)
        try await service.reorder(scope: .list(1), orderedIDs: [c.id, d.id])
        let listedC = try await service.task(id: c.id)
        let listedD = try await service.task(id: d.id)
        #expect(listedC.position < listedD.position)

        let duplicateDirectory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: duplicateDirectory) }
        let duplicateService = makeService(directory: duplicateDirectory, now: { fixedNow })
        let first = try await duplicateService.add(title: "旧任务一", start: "2027-02-01")
        let second = try await duplicateService.add(title: "旧任务二", start: "2027-02-01")
        let outside = try await duplicateService.add(title: "范围外", start: "2027-02-02")
        let duplicateURL = try StoreLocation.databaseURL(
            environment: ["LOVELIFE_DATA_DIR": duplicateDirectory.path]
        )
        let duplicateStore = try SQLiteStore(url: duplicateURL)
        try duplicateStore.execute("UPDATE tasks SET position = 0 WHERE id IN (\(first.id), \(second.id))")
        let firstHistory = try await duplicateService.history(taskID: first.id).count
        let secondHistory = try await duplicateService.history(taskID: second.id).count
        try await duplicateService.reorder(
            scope: .day("2027-02-01"), orderedIDs: [second.id, first.id]
        )
        #expect(try await duplicateService.task(id: second.id).position == outside.position + 1)
        #expect(try await duplicateService.task(id: first.id).position == outside.position + 2)
        #expect(try await duplicateService.task(id: second.id).revision == second.revision + 1)
        #expect(try await duplicateService.task(id: first.id).revision == first.revision + 1)
        #expect(try await duplicateService.task(id: outside.id).position == outside.position)
        #expect(try await duplicateService.task(id: outside.id).revision == outside.revision)
        #expect(try await duplicateService.history(taskID: first.id).count == firstHistory)
        #expect(try await duplicateService.history(taskID: second.id).count == secondHistory)
    }

    @Test func addValidatesCollectionAndRelationReferences() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixedNow = Date(timeIntervalSince1970: 1_801_195_200)
        let service = makeService(directory: directory, now: { fixedNow })
        _ = try await service.status()
        let url = try StoreLocation.databaseURL(environment: ["LOVELIFE_DATA_DIR": directory.path])
        let store = try SQLiteStore(url: url)
        try store.execute("""
            INSERT INTO collections(id, kind, name, archived, position, created_at) VALUES
            (1, 'folder', '虚构目录', 0, 1, 0),
            (2, 'list', '归档清单', 1, 2, 0),
            (3, 'list', '有效清单', 0, 3, 0)
            """)
        await #expect(throws: PlannerError.notFound) {
            try await service.add(title: "缺失清单", listID: 999)
        }
        for id: Int64 in [1, 2] {
            await #expect(throws: PlannerError.invalidList) {
                try await service.add(title: "非法清单", listID: id)
            }
        }
        #expect(try await service.add(title: "有效归类", listID: 3).listID == 3)
        await #expect(throws: PlannerError.notFound) {
            try await service.add(title: "缺失目标", weekGoalID: 999)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.add(title: "缺失父任务", parentTaskID: 999)
        }
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("LoveLife scheduling \(UUID().uuidString)", isDirectory: true)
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

    private func makeService(directory: URL, clock: ClockBox) -> PlannerService {
        makeService(directory: directory, now: { clock.value })
    }
}
