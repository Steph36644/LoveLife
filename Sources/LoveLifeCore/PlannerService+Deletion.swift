import Foundation

extension PlannerService {
    @discardableResult
    public func deleteTask(id: Int64) throws -> TaskRecord {
        try withStoreTransaction { store, calendar, now in
            try deleteTaskIn(store: store, calendar: calendar, now: now, id: id)
        }
    }

    internal func deleteTaskIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        id: Int64
    ) throws -> TaskRecord {
        let snapshot = try store.requireTask(id: id)
        let linkedActions = try store.fetchLinkedActions(goalID: id).sorted { $0.id < $1.id }
        for action in linkedActions {
            try store.updateWeekGoal(taskID: action.id, goalID: nil)
            try store.insertEvent(
                taskID: action.id, occurredAt: now, kind: "goal_changed",
                oldValue: String(id), newValue: nil
            )
        }
        let subtasks = try store.fetchSubtasks(parentID: id).sorted { $0.id < $1.id }
        for subtask in subtasks {
            try store.updateParent(taskID: subtask.id, parentID: nil)
            try store.insertEvent(
                taskID: subtask.id, occurredAt: now, kind: "parent_changed",
                oldValue: String(id), newValue: nil
            )
        }
        try store.deleteTaskEvents(taskID: id)
        try store.deleteTaskRow(id: id)
        return snapshot
    }

    @discardableResult
    public func deleteTasks(ids: [Int64]) throws -> [TaskRecord] {
        try withStoreTransaction { store, calendar, now in
            try deleteTasksIn(store: store, calendar: calendar, now: now, ids: ids)
        }
    }

    internal func deleteTasksIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        ids: [Int64]
    ) throws -> [TaskRecord] {
        var seen = Set<Int64>()
        let uniqueIDs = ids.filter { seen.insert($0).inserted }
        guard !uniqueIDs.isEmpty else { return [] }

        let rows = try store.fetchTaskRows(ids: uniqueIDs)
        let byID = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0) })
        var snapshots: [TaskRecord] = []
        snapshots.reserveCapacity(uniqueIDs.count)
        for id in uniqueIDs {
            guard let row = byID[id] else { throw PlannerError.notFound }
            snapshots.append(row)
        }

        let deletingSet = Set(uniqueIDs)
        let goalActions = try store.fetchTasksWithWeekGoalIDs(uniqueIDs)
            .filter { !deletingSet.contains($0.id) }
            .sorted { $0.id < $1.id }
        if !goalActions.isEmpty {
            try store.clearWeekGoalLinks(taskIDs: goalActions.map(\.id))
            for action in goalActions {
                try store.insertEvent(
                    taskID: action.id, occurredAt: now, kind: "goal_changed",
                    oldValue: action.weekGoalID.map(String.init), newValue: nil
                )
            }
        }

        let subtasks = try store.fetchTasksWithParentIDs(uniqueIDs)
            .filter { !deletingSet.contains($0.id) }
            .sorted { $0.id < $1.id }
        if !subtasks.isEmpty {
            try store.clearParentLinks(taskIDs: subtasks.map(\.id))
            for subtask in subtasks {
                try store.insertEvent(
                    taskID: subtask.id, occurredAt: now, kind: "parent_changed",
                    oldValue: subtask.parentTaskID.map(String.init), newValue: nil
                )
            }
        }

        try store.deleteTaskEvents(taskIDs: uniqueIDs)
        try store.deleteTaskRows(ids: uniqueIDs)
        return snapshots
    }

    @discardableResult
    public func makeDeleteSafetyBackup(
        toDirectory directory: String? = nil,
        keepLast: Int = 20
    ) throws -> BackupInfo {
        let directoryPath: String
        if let directory {
            guard directory.hasPrefix("/"), !directory.contains("\0") else {
                throw PlannerError.invalidDirectory
            }
            directoryPath = directory
        } else {
            let base = try databaseURL.get().deletingLastPathComponent()
            directoryPath = base
                .appendingPathComponent("Backups", isDirectory: true)
                .appendingPathComponent("AutoDelete", isDirectory: true)
                .path
        }

        let fileManager = FileManager.default
        let directoryURL = URL(fileURLWithPath: directoryPath, isDirectory: true)
        var isDirectory: ObjCBool = false
        if fileManager.fileExists(atPath: directoryPath, isDirectory: &isDirectory) {
            guard isDirectory.boolValue else { throw PlannerError.storageUnavailable }
        } else {
            do {
                try fileManager.createDirectory(
                    at: directoryURL, withIntermediateDirectories: true,
                    attributes: [.posixPermissions: 0o700]
                )
            } catch {
                throw PlannerError.storageUnavailable
            }
        }
        do {
            try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directoryPath)
        } catch {
            throw PlannerError.storageUnavailable
        }

        let info = try writeBackup(toDirectory: directoryPath, fileNamePrefix: "LoveLife-AutoDelete")

        let prefix = "LoveLife-AutoDelete-"
        let keepCount = max(1, keepLast)
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey]
        if let urls = try? fileManager.contentsOfDirectory(
            at: directoryURL, includingPropertiesForKeys: Array(keys), options: []
        ) {
            var candidates: [(url: URL, date: Date)] = []
            for url in urls {
                let name = url.lastPathComponent
                guard name.hasPrefix(prefix), name.hasSuffix(".sqlite") else { continue }
                guard let values = try? url.resourceValues(forKeys: keys),
                      values.isRegularFile == true, values.isSymbolicLink != true else { continue }
                candidates.append((url, values.contentModificationDate ?? .distantPast))
            }
            candidates.sort { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date > rhs.date }
                return lhs.url.lastPathComponent > rhs.url.lastPathComponent
            }
            for old in candidates.dropFirst(keepCount) {
                guard old.url.path != info.path else { continue }
                try? fileManager.removeItem(at: old.url)
                try? fileManager.removeItem(atPath: old.url.path + "-wal")
                try? fileManager.removeItem(atPath: old.url.path + "-shm")
            }
        }
        return info
    }
}
