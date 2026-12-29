import Foundation

extension PlannerService {
    public func createCollection(
        kind: CollectionKind, name: String, parentID: Int64? = nil
    ) throws -> CollectionRecord {
        let name = try validatedCollectionName(name)
        return try withStoreTransaction { store, _, now in
            if let parentID {
                let parent = try store.requireCollection(id: parentID)
                guard parent.kind == .folder else { throw PlannerError.invalidRelation }
            }
            let position = try store.maxSiblingPosition(parentID: parentID) + 1
            return try store.insertCollection(
                kind: kind, name: name, parentID: parentID, position: position, at: now
            )
        }
    }

    public func renameCollection(id: Int64, name: String) throws -> CollectionRecord {
        let name = try validatedCollectionName(name)
        return try withStoreTransaction { store, _, _ in
            let current = try store.requireCollection(id: id)
            guard current.name != name else { return current }
            return try store.updateCollectionName(id: id, name: name)
        }
    }

    public func moveCollection(id: Int64, newParentID: Int64?) throws -> CollectionRecord {
        try withStoreTransaction { store, _, _ in
            let current = try store.requireCollection(id: id)
            let collections = try store.fetchCollections(includeArchived: true)
            let byID = Dictionary(uniqueKeysWithValues: collections.map { ($0.id, $0) })

            if newParentID == id { throw PlannerError.collectionCycle }
            if let newParentID {
                guard let parent = byID[newParentID] else { throw PlannerError.notFound }
                guard parent.kind == .folder else { throw PlannerError.invalidRelation }
            }
            guard current.parentID != newParentID else { return current }

            var visited: Set<Int64> = []
            var ancestorID = newParentID
            while let currentID = ancestorID {
                if currentID == id { throw PlannerError.collectionCycle }
                guard visited.insert(currentID).inserted else { throw PlannerError.collectionCycle }
                ancestorID = byID[currentID]?.parentID
            }

            let position = try store.maxSiblingPosition(parentID: newParentID) + 1
            return try store.updateCollectionParent(id: id, newParentID: newParentID, position: position)
        }
    }

    public func setCollectionArchived(id: Int64, archived: Bool) throws -> CollectionRecord {
        try withStoreTransaction { store, _, _ in
            let current = try store.requireCollection(id: id)
            guard current.archived != archived else { return current }
            return try store.setCollectionArchivedFlag(id: id, archived: archived)
        }
    }

    public func listCollections(includeArchived: Bool = false) throws -> [CollectionRecord] {
        try openStore().fetchCollections(includeArchived: includeArchived)
    }

    public func inboxTasks() throws -> [TaskRecord] {
        try openStore().fetchInboxTasks()
    }

    public func listTasks(listID: Int64) throws -> [TaskRecord] {
        let store = try openStore()
        let list = try store.requireCollection(id: listID)
        guard list.kind == .list else { throw PlannerError.invalidList }
        return try store.fetchTasksWhereListID(listID: listID)
    }

    public func setTaskList(taskID: Int64, listID: Int64?) throws -> TaskRecord {
        try withStoreTransaction { store, calendar, now in
            try setTaskListIn(
                store: store, calendar: calendar, now: now, taskID: taskID, listID: listID
            )
        }
    }

    internal func setTaskListIn(
        store: SQLiteStore, calendar: CivilCalendar, now: Int64, taskID: Int64, listID: Int64?
    ) throws -> TaskRecord {
        let current = try store.requireTask(id: taskID)
        if let listID {
            let list = try store.requireCollection(id: listID)
            guard list.kind == .list, !list.archived else { throw PlannerError.invalidList }
        }
        guard current.listID != listID else { return current }
        try store.updateTaskListIDInStore(taskID: taskID, listID: listID, at: now)
        try store.insertEvent(
            taskID: taskID, occurredAt: now, kind: "list_changed",
            oldValue: current.listID.map { String($0) }, newValue: listID.map { String($0) }
        )
        return try store.requireTask(id: taskID)
    }

    private func validatedCollectionName(_ raw: String) throws -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 100,
              trimmed.rangeOfCharacter(from: .newlines) == nil,
              !trimmed.contains("\0") else {
            throw PlannerError.invalidName
        }
        return trimmed
    }
}
