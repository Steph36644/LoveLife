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
}
