import Foundation

private func normalizedTaskTitle(_ title: String) throws -> String {
    let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.count <= 500,
          trimmed.rangeOfCharacter(from: .newlines) == nil,
          !trimmed.contains("\0") else {
        throw PlannerError.invalidTitle
    }
    return trimmed
}

private func normalizedTaskNotes(_ notes: String) throws -> String {
    let normalized = notes.replacingOccurrences(of: "\r\n", with: "\n")
    guard normalized.count <= 20_000, !normalized.contains("\0") else {
        throw PlannerError.invalidNotes
    }
    return normalized
}

private func normalizedSchedule(
    calendar: CivilCalendar,
    start: String?,
    end: String?
) throws -> (start: String?, end: String?) {
    guard let start else {
        guard end == nil else { throw PlannerError.invalidDate }
        return (nil, nil)
    }
    let canonicalStart = try calendar.canonicalDay(start)
    guard let end else { return (canonicalStart, canonicalStart) }
    let canonicalEnd = try calendar.canonicalDay(end)
    guard canonicalStart <= canonicalEnd else { throw PlannerError.invalidDate }
    return (canonicalStart, canonicalEnd)
}

private func normalizedWeekKey(_ weekKey: String?, calendar: CivilCalendar) throws -> String? {
    try weekKey.map { try calendar.mondayKey(forDay: $0) }
}

private func normalizedMonthKey(_ monthKey: String?, calendar: CivilCalendar) throws -> String? {
    try monthKey.map { try calendar.canonicalMonth($0) }
}

extension PlannerService {
    @discardableResult
    public func add(
        title: String,
        notes: String = "",
        listID: Int64? = nil,
        start: String? = nil,
        end: String? = nil,
        weekKey: String? = nil,
        monthKey: String? = nil,
        weekGoalID: Int64? = nil,
        parentTaskID: Int64? = nil
    ) throws -> TaskRecord {
        _ = try normalizedTaskTitle(title)
        _ = try normalizedTaskNotes(notes)
        let calendar = civilCalendar
        _ = try normalizedSchedule(calendar: calendar, start: start, end: end)
        _ = try normalizedWeekKey(weekKey, calendar: calendar)
        _ = try normalizedMonthKey(monthKey, calendar: calendar)
        return try withStoreTransaction { store, calendar, now in
            try addIn(
                store: store, calendar: calendar, now: now,
                title: title, notes: notes, listID: listID,
                start: start, end: end, weekKey: weekKey, monthKey: monthKey,
                weekGoalID: weekGoalID, parentTaskID: parentTaskID
            )
        }
    }

    internal func addIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        title: String,
        notes: String,
        listID: Int64?,
        start: String?,
        end: String?,
        weekKey: String?,
        monthKey: String?,
        weekGoalID: Int64?,
        parentTaskID: Int64?
    ) throws -> TaskRecord {
        let title = try normalizedTaskTitle(title)
        let notes = try normalizedTaskNotes(notes)
        let schedule = try normalizedSchedule(calendar: calendar, start: start, end: end)
        let weekKey = try normalizedWeekKey(weekKey, calendar: calendar)
        let monthKey = try normalizedMonthKey(monthKey, calendar: calendar)
        if let listID {
            try store.requireActiveList(id: listID)
        }
        if let weekGoalID {
            _ = try store.requireTask(id: weekGoalID)
        }
        if let parentTaskID {
            let parent = try store.requireTask(id: parentTaskID)
            guard parent.parentTaskID == nil else { throw PlannerError.taskCycle }
        }
        let position = try store.integer("SELECT COALESCE(MAX(position), 0) + 1 FROM tasks")
        let id = try store.insertFullTaskRow(values: TaskInsertValues(
            title: title,
            notes: notes,
            createdAt: now,
            scheduledStart: schedule.start,
            scheduledEnd: schedule.end,
            weekKey: weekKey,
            monthKey: monthKey,
            listID: listID,
            weekGoalID: weekGoalID,
            parentTaskID: parentTaskID,
            position: position
        ))
        guard weekGoalID != id else { throw PlannerError.invalidRelation }
        guard parentTaskID != id else { throw PlannerError.taskCycle }
        try store.insertEvent(
            taskID: id, occurredAt: now, kind: "created",
            newStart: schedule.start, newEnd: schedule.end,
            newValue: listID.map(String.init)
        )
        return try store.requireTask(id: id)
    }

    public func task(id: Int64) throws -> TaskRecord {
        try openStore().requireTask(id: id)
    }

    public func updateTask(
        id: Int64,
        title: String? = nil,
        notes: String? = nil
    ) throws -> TaskRecord {
        if let title { _ = try normalizedTaskTitle(title) }
        if let notes { _ = try normalizedTaskNotes(notes) }
        return try withStoreTransaction { store, _, now in
            try updateTaskIn(store: store, now: now, id: id, title: title, notes: notes)
        }
    }

    internal func updateTaskIn(
        store: SQLiteStore,
        now: Int64,
        id: Int64,
        title: String?,
        notes: String?
    ) throws -> TaskRecord {
        let current = try store.requireTask(id: id)
        let newTitle = try title.map(normalizedTaskTitle) ?? current.title
        let newNotes = try notes.map(normalizedTaskNotes) ?? current.notes
        var fields: [String] = []
        if newTitle != current.title { fields.append("title") }
        if newNotes != current.notes { fields.append("notes") }
        guard !fields.isEmpty else { return current }
        try store.updateTaskColumns(id: id, title: newTitle, notes: newNotes, at: now)
        try store.insertEvent(
            taskID: id, occurredAt: now, kind: "details_updated",
            oldValue: fields.joined(separator: ","),
            newValue: fields.contains("title") ? newTitle : nil
        )
        return try store.requireTask(id: id)
    }

    public func complete(id: Int64) throws -> TaskRecord {
        try withStoreTransaction { store, calendar, now in
            try completeIn(store: store, calendar: calendar, now: now, id: id)
        }
    }

    internal func completeIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        id: Int64
    ) throws -> TaskRecord {
        try changeStatusIn(store: store, now: now, id: id, status: .completed)
    }

    public func reopen(id: Int64) throws -> TaskRecord {
        try withStoreTransaction { store, calendar, now in
            try reopenIn(store: store, calendar: calendar, now: now, id: id)
        }
    }

    internal func reopenIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        id: Int64
    ) throws -> TaskRecord {
        try changeStatusIn(store: store, now: now, id: id, status: .open)
    }

    public func cancel(id: Int64) throws -> TaskRecord {
        try withStoreTransaction { store, calendar, now in
            try cancelIn(store: store, calendar: calendar, now: now, id: id)
        }
    }

    internal func cancelIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        id: Int64
    ) throws -> TaskRecord {
        try changeStatusIn(store: store, now: now, id: id, status: .cancelled)
    }

    private func changeStatusIn(
        store: SQLiteStore,
        now: Int64,
        id: Int64,
        status: TaskStatus
    ) throws -> TaskRecord {
        let current = try store.requireTask(id: id)
        guard current.status != status else { return current }
        let completedAt = status == .completed ? now : nil
        let cancelledAt = status == .cancelled ? now : nil
        try store.updateTaskStatus(
            id: id, status: status, completedAt: completedAt, cancelledAt: cancelledAt
        )
        try store.insertEvent(
            taskID: id, occurredAt: now, kind: "status_changed",
            oldValue: current.status.rawValue, newValue: status.rawValue
        )
        return try store.requireTask(id: id)
    }

    public func history(taskID: Int64) throws -> [TaskEvent] {
        let store = try openStore()
        _ = try store.requireTask(id: taskID)
        return try store.fetchEvents(taskID: taskID)
    }
}

private func normalizedTaskScope(_ scope: TaskScope, calendar: CivilCalendar) throws -> TaskScope {
    switch scope {
    case .inbox:
        return .inbox
    case .day(let day):
        return .day(try calendar.canonicalDay(day))
    case .week(let week):
        return .week(try calendar.mondayKey(forDay: week))
    case .month(let month):
        return .month(try calendar.canonicalMonth(month))
    case .list(let listID):
        return .list(listID)
    }
}

extension PlannerService {
    @discardableResult
    public func reschedule(id: Int64, start: String?, end: String? = nil) throws -> TaskRecord {
        _ = try normalizedSchedule(calendar: civilCalendar, start: start, end: end)
        return try withStoreTransaction { store, calendar, now in
            try rescheduleIn(
                store: store, calendar: calendar, now: now,
                id: id, start: start, end: end
            )
        }
    }

    internal func rescheduleIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        id: Int64,
        start: String?,
        end: String?
    ) throws -> TaskRecord {
        let current = try store.requireTask(id: id)
        let schedule = try normalizedSchedule(calendar: calendar, start: start, end: end)
        guard current.scheduledStart != schedule.start || current.scheduledEnd != schedule.end else {
            return current
        }
        try store.updateSchedule(
            taskID: id, start: schedule.start, end: schedule.end, at: now
        )
        try store.insertEvent(
            taskID: id, occurredAt: now, kind: "rescheduled",
            oldStart: current.scheduledStart, oldEnd: current.scheduledEnd,
            newStart: schedule.start, newEnd: schedule.end
        )
        return try store.requireTask(id: id)
    }

    public func setWeekList(taskID: Int64, weekKey: String?) throws -> TaskRecord {
        let normalized = try normalizedWeekKey(weekKey, calendar: civilCalendar)
        return try withStoreTransaction { store, _, _ in
            let current = try store.requireTask(id: taskID)
            guard current.weekKey != normalized else { return current }
            try store.updateWeekKey(taskID: taskID, weekKey: normalized)
            return try store.requireTask(id: taskID)
        }
    }

    public func setMonthList(taskID: Int64, monthKey: String?) throws -> TaskRecord {
        let normalized = try normalizedMonthKey(monthKey, calendar: civilCalendar)
        return try withStoreTransaction { store, _, _ in
            let current = try store.requireTask(id: taskID)
            guard current.monthKey != normalized else { return current }
            try store.updateMonthKey(taskID: taskID, monthKey: normalized)
            return try store.requireTask(id: taskID)
        }
    }

    public func dayPlan(date: String, asOf: String? = nil) throws -> DayPlan {
        let calendar = civilCalendar
        let day = try calendar.canonicalDay(date)
        let today = try effectiveToday(asOf: asOf, calendar: calendar)
        let store = try openStore()
        try store.execute("BEGIN DEFERRED")
        do {
            let records = try store.fetchTasksOverlappingDay(day)
            let traces = try store.fetchMoveTraces(for: day)
            let plan = DayPlan(
                date: day,
                items: plannedTasks(records, today: today),
                movedAway: traces
            )
            try store.execute("COMMIT")
            return plan
        } catch {
            try? store.execute("ROLLBACK")
            throw error
        }
    }

    public func weekPlan(containing day: String, asOf: String? = nil) throws -> PeriodPlan {
        let calendar = civilCalendar
        let week = try calendar.mondayKey(forDay: day)
        let today = try effectiveToday(asOf: asOf, calendar: calendar)
        let records = try openStore().fetchTasksByWeekKey(week)
        return PeriodPlan(
            periodType: .week,
            periodKey: week,
            items: plannedTasks(records, today: today)
        )
    }

    public func monthPlan(month: String, asOf: String? = nil) throws -> PeriodPlan {
        let calendar = civilCalendar
        let month = try calendar.canonicalMonth(month)
        let today = try effectiveToday(asOf: asOf, calendar: calendar)
        let records = try openStore().fetchTasksByMonthKey(month)
        return PeriodPlan(
            periodType: .month,
            periodKey: month,
            items: plannedTasks(records, today: today)
        )
    }

    public func queryRange(
        from: String,
        to: String,
        asOf: String? = nil
    ) throws -> [PlannedTask] {
        let calendar = civilCalendar
        let from = try calendar.canonicalDay(from)
        let to = try calendar.canonicalDay(to)
        guard from <= to else { throw PlannerError.invalidDate }
        let today = try effectiveToday(asOf: asOf, calendar: calendar)
        let records = try openStore().fetchTasksInRange(from: from, to: to)
        return plannedTasks(records, today: today)
    }

    public func overdueTasks(asOf: String? = nil) throws -> [PlannedTask] {
        let calendar = civilCalendar
        let today = try effectiveToday(asOf: asOf, calendar: calendar)
        let records = try openStore().fetchOverdueTasks(beforeToday: today)
        return plannedTasks(records, today: today)
    }

    public func reorder(scope: TaskScope, orderedIDs: [Int64]) throws {
        let normalizedScope = try normalizedTaskScope(scope, calendar: civilCalendar)
        try withStoreTransaction { store, _, _ in
            let records = try store.fetchTasksByScope(normalizedScope)
            let currentIDs = Set(records.map(\.id))
            guard Set(orderedIDs).count == orderedIDs.count,
                  orderedIDs.count == records.count,
                  Set(orderedIDs) == currentIDs else {
                throw PlannerError.conflict
            }
            var slots = records.map(\.position).sorted()
            if Set(slots).count != slots.count {
                let base = try store.integer("SELECT COALESCE(MAX(position), 0) + 1 FROM tasks")
                slots = Array(base..<(base + slots.count))
            }
            let positions = Dictionary(uniqueKeysWithValues: records.map { ($0.id, $0.position) })
            for (id, position) in zip(orderedIDs, slots) {
                guard positions[id] != position else { continue }
                try store.updatePosition(taskID: id, position: position)
            }
        }
    }

    private func effectiveToday(asOf: String?, calendar: CivilCalendar) throws -> String {
        try asOf.map { try calendar.canonicalDay($0) } ?? calendar.today(now: now())
    }

    private func plannedTasks(_ records: [TaskRecord], today: String) -> [PlannedTask] {
        records.map { record in
            PlannedTask(
                task: record,
                isOverdue: computeIsOverdue(
                    status: record.status,
                    scheduledEnd: record.scheduledEnd ?? record.scheduledStart,
                    today: today
                )
            )
        }
    }
}

extension PlannerService {
    public func setWeekGoal(taskID: Int64, goalID: Int64?) throws -> TaskRecord {
        return try withStoreTransaction { store, calendar, now in
            try setGoalIn(
                store: store, calendar: calendar, now: now,
                taskID: taskID, goalID: goalID
            )
        }
    }

    internal func setGoalIn(
        store: SQLiteStore,
        calendar: CivilCalendar,
        now: Int64,
        taskID: Int64,
        goalID: Int64?
    ) throws -> TaskRecord {
        let current = try store.requireTask(id: taskID)
        guard goalID != taskID else { throw PlannerError.invalidRelation }
        if let goalID {
            _ = try store.requireTask(id: goalID)
        }
        guard current.weekGoalID != goalID else { return current }
        try store.updateWeekGoal(taskID: taskID, goalID: goalID)
        try store.insertEvent(
            taskID: taskID, occurredAt: now, kind: "goal_changed",
            oldValue: current.weekGoalID.map(String.init), newValue: goalID.map(String.init)
        )
        return try store.requireTask(id: taskID)
    }

    public func setParent(taskID: Int64, parentID: Int64?) throws -> TaskRecord {
        return try withStoreTransaction { store, _, now in
            let current = try store.requireTask(id: taskID)
            guard parentID != taskID else { throw PlannerError.taskCycle }
            if let parentID {
                let parent = try store.requireTask(id: parentID)
                guard parent.parentTaskID == nil else { throw PlannerError.taskCycle }
                guard try !store.hasChildTasks(taskID: taskID) else {
                    throw PlannerError.taskCycle
                }
            }
            guard current.parentTaskID != parentID else { return current }
            try store.updateParent(taskID: taskID, parentID: parentID)
            try store.insertEvent(
                taskID: taskID, occurredAt: now, kind: "parent_changed",
                oldValue: current.parentTaskID.map(String.init), newValue: parentID.map(String.init)
            )
            return try store.requireTask(id: taskID)
        }
    }

    public func linkedActions(goalID: Int64) throws -> [TaskRecord] {
        let store = try openStore()
        _ = try store.requireTask(id: goalID)
        return try store.fetchLinkedActions(goalID: goalID)
    }

    public func subtasks(parentID: Int64) throws -> [TaskRecord] {
        let store = try openStore()
        _ = try store.requireTask(id: parentID)
        return try store.fetchSubtasks(parentID: parentID)
    }
}
