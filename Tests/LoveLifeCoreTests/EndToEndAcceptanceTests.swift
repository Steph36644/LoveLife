import Foundation
import Testing
@testable import LoveLifeCore

struct EndToEndAcceptanceTests {
    @Test func sundayNightScenarioEndToEnd() async throws {
        let directory = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = ["LOVELIFE_DATA_DIR": directory.path]
        let timeZone = try #require(TimeZone(identifier: "Asia/Shanghai"))
        let fixedNow = try #require(ISO8601DateFormatter().date(from: "2027-01-31T12:00:00Z"))
        let service1 = PlannerService(environment: environment, timeZone: timeZone, now: { fixedNow })

        let thisWeek = try await service1.add(title: "选定观星地点", weekKey: "2027-01-31")
        let goal = try await service1.add(title: "做一张观星卡", weekKey: "2027-02-01")
        let action = try await service1.add(
            title: "画出星座轮廓", start: "2027-02-01", weekGoalID: goal.id
        )
        let list = try await service1.createCollection(kind: .list, name: "手作")
        _ = try await service1.setTaskList(taskID: action.id, listID: list.id)
        let alternate = try await service1.add(title: "观星卡备选", weekKey: "2027-02-01")
        _ = try await service1.reschedule(id: alternate.id, start: "2027-02-01")

        #expect(thisWeek.weekKey == "2027-01-25")
        #expect(try await service1.weekPlan(containing: "2027-01-31").items.map(\.id) == [thisWeek.id])
        #expect(try await service1.dayPlan(date: "2027-01-31").items.isEmpty)

        let service2 = PlannerService(environment: environment, timeZone: timeZone, now: { fixedNow })
        for service in [service1, service2] {
            let tomorrow = try await service.dayPlan(date: "2027-02-01")
            #expect(tomorrow.items.map(\.id) == [action.id, alternate.id])
            #expect(tomorrow.items.first { $0.id == action.id }?.weekGoalID == goal.id)
            #expect(tomorrow.items.filter { $0.id == alternate.id }.count == 1)
            let week = try await service.weekPlan(containing: "2027-02-03")
            #expect(week.items.map(\.id) == [goal.id, alternate.id])
            #expect(week.items.filter { $0.id == alternate.id }.count == 1)
            #expect(try await service.linkedActions(goalID: goal.id).map(\.id) == [action.id])
            #expect(try await service.listTasks(listID: list.id).map(\.id) == [action.id])
        }
        let persistedIDs = try await service2.list().map(\.id)
        #expect(persistedIDs.count == 4)
        #expect(Set(persistedIDs).count == persistedIDs.count)
    }

    @Test func rescheduleCompletionAndPeriodIsolationEndToEnd() async throws {
        let directory = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let environment = ["LOVELIFE_DATA_DIR": directory.path]
        let timeZone = try #require(TimeZone(identifier: "Asia/Shanghai"))
        let initialNow = try #require(ISO8601DateFormatter().date(from: "2027-01-31T12:00:00Z"))
        let completionNow = try #require(ISO8601DateFormatter().date(from: "2027-02-02T08:00:00Z"))
        let service1 = PlannerService(environment: environment, timeZone: timeZone, now: { initialNow })

        let rescheduled = try await service1.add(
            title: "范围改期", start: "2027-01-30", end: "2027-02-01"
        )
        _ = try await service1.reschedule(id: rescheduled.id, start: "2027-02-05")
        let old = try await service1.add(title: "原日补完成", start: "2027-01-31")
        let cancelled = try await service1.add(title: "原日取消", start: "2027-01-31")
        _ = try await service1.cancel(id: cancelled.id)

        let completingService = PlannerService(environment: environment, timeZone: timeZone, now: { completionNow })
        _ = try await completingService.complete(id: old.id)
        _ = try await completingService.setReview(type: .day, key: "2027-01-31", text: "日复盘")
        _ = try await completingService.setReview(type: .week, key: "2027-01-25", text: "周复盘")
        _ = try await completingService.setReview(type: .week, key: "2027-01-25", text: "")
        _ = try await completingService.setReview(type: .month, key: "2027-01", text: "月复盘")
        let weekNumbers = try await completingService.setNumber(
            type: .week, key: "2027-01-25", field: "资金", value: 0
        )
        let monthNumbers = try await completingService.setNumber(
            type: .month, key: "2027-01", field: "资产", value: 2.5
        )

        let service2 = PlannerService(environment: environment, timeZone: timeZone, now: { completionNow })
        let originalDay = try await service2.dayPlan(date: "2027-01-31", asOf: "2027-02-02")
        #expect(originalDay.items.contains { $0.id == old.id && $0.status == .completed })
        #expect(originalDay.items.contains { $0.id == cancelled.id && $0.status == .cancelled })
        #expect(originalDay.items.contains { $0.id == rescheduled.id } == false)
        #expect(originalDay.movedAway.filter { $0.taskID == rescheduled.id }.count == 1)
        #expect(try await service2.task(id: old.id).completedAt == completionNow)
        #expect(try await service2.periodRecord(type: .day, key: "2027-01-31").reviewText == "日复盘")
        #expect(try await service2.periodRecord(type: .week, key: "2027-01-25").reviewText.isEmpty)
        #expect(try await service2.periodRecord(type: .month, key: "2027-01").reviewText == "月复盘")
        let persistedWeekNumbers = try await service2.periodNumbers(type: .week, key: "2027-01-25")
        #expect(persistedWeekNumbers == weekNumbers)
        #expect(persistedWeekNumbers.values.count == 1 && persistedWeekNumbers.values["资金"] == 0)
        #expect(try await service2.periodNumbers(type: .week, key: "2027-02-01").values.isEmpty)
        #expect(try await service2.periodNumbers(type: .month, key: "2027-01") == monthNumbers)
        #expect(monthNumbers.values["资产"] == 2.5)
    }

    @Test func protectedStoreLifecycleEndToEnd() async throws {
        let root = Self.temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }
        let dataDirectory = root.appendingPathComponent("data", isDirectory: true)
        let backupDirectory = root.appendingPathComponent("backups", isDirectory: true)
        let environment = ["LOVELIFE_DATA_DIR": dataDirectory.path]
        let timeZone = try #require(TimeZone(identifier: "Asia/Shanghai"))
        let fixedNow = try #require(ISO8601DateFormatter().date(from: "2027-01-31T12:00:00Z"))
        let service1 = PlannerService(environment: environment, timeZone: timeZone, now: { fixedNow })

        let folder = try await service1.createCollection(kind: .folder, name: "虚构目录")
        let list = try await service1.createCollection(kind: .list, name: "虚构清单", parentID: folder.id)
        let goal = try await service1.add(title: "备份目标", weekKey: "2027-02-01")
        let action = try await service1.add(
            title: "备份行动", notes: "虚构备注", listID: list.id,
            start: "2027-02-01", weekGoalID: goal.id
        )
        let child = try await service1.add(title: "备份子任务", parentTaskID: goal.id)
        _ = try await service1.complete(id: action.id)
        let dayReview = try await service1.setReview(type: .day, key: "2027-02-01", text: "备份日复盘")
        let weekReview = try await service1.setReview(type: .week, key: "2027-02-01", text: "备份周复盘")
        let numbers = try await service1.setNumber(type: .month, key: "2027-02", field: "资产", value: 2.5)
        let snapshotTasks = try await service1.list()
        let snapshotCollections = try await service1.listCollections(includeArchived: true)
        var snapshotHistories: [Int64: [TaskEvent]] = [:]
        for task in snapshotTasks {
            snapshotHistories[task.id] = try await service1.history(taskID: task.id)
        }

        let info = try await service1.makeBackup(toDirectory: backupDirectory.path)
        _ = try await service1.updateTask(id: action.id, title: "备份后的标题")
        _ = try await service1.reschedule(id: action.id, start: "2027-02-05")
        _ = try await service1.setReview(type: .day, key: "2027-02-01", text: "")
        _ = try await service1.clearNumber(type: .month, key: "2027-02", field: "资产")
        _ = try await service1.add(title: "备份后新增甲")
        _ = try await service1.add(title: "备份后新增乙")
        var selectedTaskID: Int64? = action.id
        var reviewDraft = "内存中未保存的脏草稿"
        var reviewDraftPeriod: PeriodType? = .day
        var reviewDraftPeriodKey: String? = "2027-02-01"
        _ = try await service1.restoreBackup(fromFile: info.path)

        selectedTaskID = nil
        reviewDraft = ""
        reviewDraftPeriod = nil
        reviewDraftPeriodKey = nil
        let service2 = PlannerService(environment: environment, timeZone: timeZone, now: { fixedNow })
        #expect(selectedTaskID == nil)
        #expect(reviewDraft.isEmpty && reviewDraftPeriod == nil && reviewDraftPeriodKey == nil)
        #expect(try await service2.status().schemaVersion == 2)
        let restoredTasks = try await service2.list()
        #expect(restoredTasks.sorted { $0.id < $1.id } == snapshotTasks.sorted { $0.id < $1.id })
        #expect(try await service2.listCollections(includeArchived: true) == snapshotCollections)
        for task in snapshotTasks {
            #expect(try await service2.history(taskID: task.id) == snapshotHistories[task.id])
        }
        #expect(try await service2.task(id: child.id).parentTaskID == goal.id)
        #expect(try await service2.linkedActions(goalID: goal.id).map(\.id) == [action.id])
        #expect(try await service2.periodRecord(type: .day, key: "2027-02-01") == dayReview)
        #expect(try await service2.periodRecord(type: .week, key: "2027-02-01") == weekReview)
        #expect(try await service2.periodNumbers(type: .month, key: "2027-02") == numbers)
    }

    private static func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent(
            "LoveLife-E2E-\(UUID().uuidString)", isDirectory: true
        )
    }
}
