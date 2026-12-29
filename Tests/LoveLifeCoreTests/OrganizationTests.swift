import Foundation
import SQLite3
import Testing
@testable import LoveLifeCore

private let organizationTestTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

struct OrganizationTests {
    @Test func collectionTreeCRUDAndCycleProtection() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = makeService(directory: directory)

        let root = try await service.createCollection(kind: .folder, name: "工作与职业")
        let sub = try await service.createCollection(kind: .folder, name: "手作", parentID: root.id)
        let list = try await service.createCollection(kind: .list, name: "手作清单", parentID: sub.id)
        #expect(root.parentID == nil)
        #expect(sub.parentID == root.id)
        #expect(list.parentID == sub.id)
        let positions: [Int] = [root.position, sub.position, list.position]
        #expect(positions == [1, 1, 1])

        await #expect(throws: PlannerError.invalidName) {
            try await service.createCollection(kind: .list, name: "  ")
        }
        await #expect(throws: PlannerError.invalidName) {
            try await service.createCollection(kind: .list, name: "a\nb")
        }
        await #expect(throws: PlannerError.invalidRelation) {
            try await service.createCollection(kind: .list, name: "x", parentID: list.id)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.createCollection(kind: .list, name: "x", parentID: 99_999)
        }

        await #expect(throws: PlannerError.invalidRelation) {
            try await service.moveCollection(id: root.id, newParentID: list.id)
        }
        await #expect(throws: PlannerError.collectionCycle) {
            try await service.moveCollection(id: root.id, newParentID: sub.id)
        }
        await #expect(throws: PlannerError.collectionCycle) {
            try await service.moveCollection(id: root.id, newParentID: root.id)
        }
        let afterRejectedMoves = try await service.listCollections()
        #expect(afterRejectedMoves.first { $0.id == root.id }?.parentID == nil)
        #expect(afterRejectedMoves.first { $0.id == sub.id }?.parentID == root.id)
        #expect(afterRejectedMoves.first { $0.id == list.id }?.parentID == sub.id)

        let renamed = try await service.renameCollection(id: list.id, name: "  纸艺清单  ")
        #expect(renamed.id == list.id)
        #expect(renamed.name == "纸艺清单")
        let moved = try await service.moveCollection(id: sub.id, newParentID: nil)
        #expect(moved.parentID == nil)
        let collections = try await service.listCollections()
        #expect(collections.first { $0.id == list.id }?.parentID == sub.id)
    }

    @Test func collectionArchiveVisibilityAndRestoration() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = makeService(directory: directory)
        let folder = try await service.createCollection(kind: .folder, name: "生活")
        let list = try await service.createCollection(kind: .list, name: "阅读", parentID: folder.id)
        let task = try await service.add(title: "未归类任务")

        let archived = try await service.setCollectionArchived(id: list.id, archived: true)
        #expect(archived.archived)
        #expect(try await service.listCollections().map(\.id) == [folder.id])
        #expect(try await service.listCollections(includeArchived: true).contains(archived))
        #expect(try await service.list() == [task])

        let restored = try await service.setCollectionArchived(id: list.id, archived: false)
        #expect(!restored.archived)
        #expect(try await service.listCollections().map(\.id) == [folder.id, list.id])
    }

    @Test func taskListAssignmentPreservesScheduleAndInboxQuery() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = makeService(directory: directory)
        let t1 = try await service.add(title: "纸船")
        let t2 = try await service.add(title: "纸船")
        let list = try await service.createCollection(kind: .list, name: "手作清单")
        #expect(t1.id != t2.id)
        #expect(try await service.inboxTasks().map(\.id) == [t1.id, t2.id])

        let assigned = try await service.setTaskList(taskID: t1.id, listID: list.id)
        #expect(assigned.listID == list.id)
        #expect(assigned.scheduledStart == nil)
        #expect(assigned.title == t1.title)
        #expect(assigned.revision == t1.revision + 1)
        #expect(try await service.inboxTasks().map(\.id) == [t2.id])
        #expect(try await service.listTasks(listID: list.id) == [assigned])

        let store = try SQLiteStore(url: StoreLocation.databaseURL(environment: [
            "LOVELIFE_DATA_DIR": directory.path,
        ]))
        try scheduleTask(id: t1.id, store: store)
        let scheduled = try #require(await service.list().first { $0.id == t1.id })
        #expect(scheduled.scheduledStart == "2027-01-31")
        #expect(scheduled.scheduledEnd == "2027-01-31")

        let unchanged = try await service.setTaskList(taskID: t1.id, listID: list.id)
        #expect(unchanged == scheduled)
        #expect(try listChangedEventCount(taskID: t1.id, store: store) == 1)

        let inbox = try await service.setTaskList(taskID: t1.id, listID: nil)
        #expect(inbox.listID == nil)
        #expect(inbox.revision == scheduled.revision + 1)
        #expect(inbox.scheduledStart == scheduled.scheduledStart)
        #expect(inbox.scheduledEnd == scheduled.scheduledEnd)
        #expect(try await service.inboxTasks().map(\.id) == [t1.id, t2.id])
        #expect(try listChangedEventCount(taskID: t1.id, store: store) == 2)

        let movedBack = try await service.setTaskList(taskID: t1.id, listID: list.id)
        #expect(movedBack.revision == inbox.revision + 1)
        #expect(movedBack.scheduledStart == "2027-01-31")
        #expect(movedBack.scheduledEnd == "2027-01-31")
        #expect(movedBack.weekKey == t1.weekKey)
        #expect(movedBack.monthKey == t1.monthKey)
        #expect(movedBack.weekGoalID == t1.weekGoalID)
        #expect(movedBack.parentTaskID == t1.parentTaskID)
        #expect(try listChangedEventCount(taskID: t1.id, store: store) == 3)
    }

    @Test func setTaskListValidatesTargetKindAndArchival() async throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = makeService(directory: directory)
        let t1 = try await service.add(title: "已归类")
        let t2 = try await service.add(title: "待归类")
        let folder = try await service.createCollection(kind: .folder, name: "文件夹")
        let list = try await service.createCollection(kind: .list, name: "清单", parentID: folder.id)
        let assigned = try await service.setTaskList(taskID: t1.id, listID: list.id)

        await #expect(throws: PlannerError.notFound) {
            try await service.listTasks(listID: 999_999)
        }
        await #expect(throws: PlannerError.invalidList) {
            try await service.listTasks(listID: folder.id)
        }
        await #expect(throws: PlannerError.invalidList) {
            try await service.setTaskList(taskID: t1.id, listID: folder.id)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.setTaskList(taskID: t1.id, listID: 999_999)
        }
        await #expect(throws: PlannerError.notFound) {
            try await service.setTaskList(taskID: 999_999, listID: list.id)
        }
        #expect(try await service.listTasks(listID: list.id) == [assigned])

        _ = try await service.setCollectionArchived(id: list.id, archived: true)
        #expect(try await service.listCollections().map(\.id) == [folder.id])
        let archived = try #require(await service.listCollections(includeArchived: true).first { $0.id == list.id })
        #expect(archived.archived)
        #expect(try await service.listTasks(listID: list.id) == [assigned])
        await #expect(throws: PlannerError.invalidList) {
            try await service.setTaskList(taskID: t2.id, listID: list.id)
        }
        #expect(try await service.inboxTasks().map(\.id) == [t2.id])
    }

    @Test func invalidCollectionNameDoesNotCreateDatabase() async {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = makeService(directory: directory)
        let invalidNames = ["  ", "a\nb", "a\0b", String(repeating: "名", count: 101)]
        for name in invalidNames {
            await #expect(throws: PlannerError.invalidName) {
                try await service.createCollection(kind: .folder, name: name)
            }
            await #expect(throws: PlannerError.invalidName) {
                try await service.renameCollection(id: 1, name: name)
            }
        }
        #expect(!FileManager.default.fileExists(atPath: directory.path))
    }

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("LL-organization-\(UUID().uuidString)", isDirectory: true)
    }

    private func scheduleTask(id: Int64, store: SQLiteStore) throws {
        try store.withStatement("""
            UPDATE tasks SET scheduled_start = ?, scheduled_end = ? WHERE id = ?
            """) { statement in
            guard sqlite3_bind_text(statement, 1, "2027-01-31", -1, organizationTestTransient) == SQLITE_OK,
                  sqlite3_bind_text(statement, 2, "2027-01-31", -1, organizationTestTransient) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 3, id) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    private func listChangedEventCount(taskID: Int64, store: SQLiteStore) throws -> Int {
        try store.withStatement("""
            SELECT count(*) FROM task_events WHERE task_id = ? AND kind = ?
            """) { statement in
            guard sqlite3_bind_int64(statement, 1, taskID) == SQLITE_OK,
                  sqlite3_bind_text(statement, 2, "list_changed", -1, organizationTestTransient) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_ROW else {
                throw PlannerError.storageUnavailable
            }
            return Int(sqlite3_column_int64(statement, 0))
        }
    }

    private func makeService(directory: URL) -> PlannerService {
        PlannerService(
            environment: ["LOVELIFE_DATA_DIR": directory.path],
            timeZone: TimeZone(identifier: "Asia/Shanghai")!,
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
    }
}
