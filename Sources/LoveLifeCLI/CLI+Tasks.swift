import Foundation
import LoveLifeCore

private struct ReorderOutput: Encodable {
    let ok: Bool
    let count: Int
}

internal enum TaskCommands {
    private static let valueFlags: Set<String> = [
        "notes", "title", "date", "from", "to", "list", "week", "month",
        "goal", "parent", "as-of", "fields",
    ]
    private static let booleanFlags: Set<String> = ["clear-notes", "clear"]
    private static let commands: Set<String> = [
        "status", "add", "list", "task", "day", "week", "month", "range", "overdue",
        "complete", "reopen", "cancel", "delete", "update", "reschedule", "set-goal", "clear-goal",
        "set-parent", "clear-parent", "subtasks", "actions", "history", "reorder",
        "set-week", "clear-week", "set-month", "clear-month",
    ]

    internal static func run(_ raw: [String], service: PlannerService) async throws -> Bool {
        let options = CLIOptions.parse(raw, valueFlags: valueFlags, booleanFlags: booleanFlags)
        guard let command = options.arguments.first, commands.contains(command) else {
            return false
        }
        guard !options.invalid else { options.usageError() }

        switch command {
        case "status":
            guard options.positionalArgs.isEmpty else { options.usageError() }
            allow(options, values: [])
            let status = try await service.status()
            try options.write(status, text: "本机数据库 v\(status.schemaVersion) · \(status.taskCount) 条任务")
        case "list":
            guard options.positionalArgs.isEmpty else { options.usageError() }
            allow(options, values: [])
            let tasks = try await service.list()
            try options.write(tasks, text: taskListText(tasks))
        case "add":
            guard options.positionalArgs.count == 1 else { options.usageError() }
            allow(options, values: ["notes", "date", "from", "to", "list", "week", "month", "goal", "parent"])
            let schedule = scheduleValues(options, requireOne: false, allowClear: false)
            let task = try await service.add(
                title: options.positionalArgs[0],
                notes: options.value("notes") ?? "",
                listID: optionalID("list", options),
                start: schedule.start,
                end: schedule.end,
                weekKey: options.value("week"),
                monthKey: options.value("month"),
                weekGoalID: optionalID("goal", options),
                parentTaskID: optionalID("parent", options)
            )
            try options.write(task, text: "已添加 #\(task.id)  \(task.title)")
        case "task":
            let id = singleID(options)
            let task = try await service.task(id: id)
            try options.write(task, text: taskText(task))
        case "day":
            guard options.positionalArgs.count == 1 else { options.usageError() }
            allow(options, values: ["as-of", "fields"])
            let fields = fieldTokens(options)
            let plan = try await service.dayPlan(
                date: options.positionalArgs[0], asOf: options.value("as-of")
            )
            if let fields {
                try options.write(DayProjection(
                    date: plan.date,
                    items: plan.items.map { ProjectedTask(task: $0, fields: fields) },
                    movedAway: plan.movedAway
                ), text: dayText(plan))
            } else {
                try options.write(plan, text: dayText(plan))
            }
        case "week":
            guard options.positionalArgs.count == 1 else { options.usageError() }
            allow(options, values: ["as-of", "fields"])
            let fields = fieldTokens(options)
            let plan = try await service.weekPlan(
                containing: options.positionalArgs[0], asOf: options.value("as-of")
            )
            if let fields {
                try options.write(PeriodProjection(
                    periodType: plan.periodType,
                    periodKey: plan.periodKey,
                    items: plan.items.map { ProjectedTask(task: $0, fields: fields) }
                ), text: periodText(plan))
            } else {
                try options.write(plan, text: periodText(plan))
            }
        case "month":
            guard options.positionalArgs.count == 1 else { options.usageError() }
            allow(options, values: ["as-of", "fields"])
            let fields = fieldTokens(options)
            let plan = try await service.monthPlan(
                month: options.positionalArgs[0], asOf: options.value("as-of")
            )
            if let fields {
                try options.write(PeriodProjection(
                    periodType: plan.periodType,
                    periodKey: plan.periodKey,
                    items: plan.items.map { ProjectedTask(task: $0, fields: fields) }
                ), text: periodText(plan))
            } else {
                try options.write(plan, text: periodText(plan))
            }
        case "range":
            guard options.positionalArgs.count == 2 else { options.usageError() }
            allow(options, values: ["as-of", "fields"])
            let fields = fieldTokens(options)
            let tasks = try await service.queryRange(
                from: options.positionalArgs[0],
                to: options.positionalArgs[1],
                asOf: options.value("as-of")
            )
            if let fields {
                try options.write(
                    tasks.map { ProjectedTask(task: $0, fields: fields) },
                    text: plannedListText(tasks)
                )
            } else {
                try options.write(tasks, text: plannedListText(tasks))
            }
        case "overdue":
            guard options.positionalArgs.isEmpty else { options.usageError() }
            allow(options, values: ["as-of", "fields"])
            let fields = fieldTokens(options)
            let tasks = try await service.overdueTasks(asOf: options.value("as-of"))
            if let fields {
                try options.write(
                    tasks.map { ProjectedTask(task: $0, fields: fields) },
                    text: plannedListText(tasks)
                )
            } else {
                try options.write(tasks, text: plannedListText(tasks))
            }
        case "complete", "reopen", "cancel":
            let id = singleID(options)
            let task: TaskRecord
            switch command {
            case "complete": task = try await service.complete(id: id)
            case "reopen": task = try await service.reopen(id: id)
            default: task = try await service.cancel(id: id)
            }
            try options.write(task, text: taskText(task))
        case "delete":
            guard !options.positionalArgs.isEmpty else { options.usageError() }
            allow(options, values: [])
            let ids = options.positionalArgs.map { parseID($0, options) }
            if ids.count == 1 {
                let task = try await service.deleteTask(id: ids[0])
                try options.write(task, text: "已删除 #\(task.id) \(task.title)")
            } else {
                let tasks = try await service.deleteTasks(ids: ids)
                try options.write(tasks, text: tasks.map { "已删除 #\($0.id) \($0.title)" }.joined(separator: "\n"))
            }
        case "update":
            guard options.positionalArgs.count == 1 else { options.usageError() }
            allow(options, values: ["title", "notes"], bools: ["clear-notes"])
            let id = parseID(options.positionalArgs[0], options)
            let title = options.value("title")
            let notes = options.value("notes")
            let clearNotes = options.hasBool("clear-notes")
            guard title != nil || notes != nil || clearNotes,
                  !(notes != nil && clearNotes) else {
                options.usageError()
            }
            let task = try await service.updateTask(
                id: id, title: title, notes: clearNotes ? "" : notes
            )
            try options.write(task, text: taskText(task))
        case "reschedule":
            guard options.positionalArgs.count == 1 else { options.usageError() }
            allow(options, values: ["date", "from", "to"], bools: ["clear"])
            let id = parseID(options.positionalArgs[0], options)
            let schedule = scheduleValues(options, requireOne: true, allowClear: true)
            let task = try await service.reschedule(
                id: id, start: schedule.start, end: schedule.end
            )
            try options.write(task, text: taskText(task))
        case "set-goal", "set-parent":
            guard options.positionalArgs.count == 2 else { options.usageError() }
            allow(options, values: [])
            let taskID = parseID(options.positionalArgs[0], options)
            let relatedID = parseID(options.positionalArgs[1], options)
            let task = command == "set-goal"
                ? try await service.setWeekGoal(taskID: taskID, goalID: relatedID)
                : try await service.setParent(taskID: taskID, parentID: relatedID)
            try options.write(task, text: taskText(task))
        case "clear-goal", "clear-parent", "clear-week", "clear-month":
            let id = singleID(options)
            let task: TaskRecord
            switch command {
            case "clear-goal": task = try await service.setWeekGoal(taskID: id, goalID: nil)
            case "clear-parent": task = try await service.setParent(taskID: id, parentID: nil)
            case "clear-week": task = try await service.setWeekList(taskID: id, weekKey: nil)
            default: task = try await service.setMonthList(taskID: id, monthKey: nil)
            }
            try options.write(task, text: taskText(task))
        case "set-week", "set-month":
            guard options.positionalArgs.count == 2 else { options.usageError() }
            allow(options, values: [])
            let id = parseID(options.positionalArgs[0], options)
            let key = options.positionalArgs[1]
            let task = command == "set-week"
                ? try await service.setWeekList(taskID: id, weekKey: key)
                : try await service.setMonthList(taskID: id, monthKey: key)
            try options.write(task, text: taskText(task))
        case "subtasks", "actions":
            let id = singleID(options)
            let tasks = command == "subtasks"
                ? try await service.subtasks(parentID: id)
                : try await service.linkedActions(goalID: id)
            try options.write(tasks, text: taskListText(tasks))
        case "history":
            let id = singleID(options)
            let events = try await service.history(taskID: id)
            try options.write(
                events,
                text: events.map { "\($0.id)\t\($0.kind)" }.joined(separator: "\n")
            )
        case "reorder":
            guard options.positionalArgs.count == 2 else { options.usageError() }
            allow(options, values: [])
            let scope = parseScope(options.positionalArgs[0], options)
            let ids = parseOrderedIDs(options.positionalArgs[1], options)
            try await service.reorder(scope: scope, orderedIDs: ids)
            try options.write(
                ReorderOutput(ok: true, count: ids.count),
                text: "已重排 \(ids.count) 项任务"
            )
        default:
            options.usageError()
        }
        return true
    }

    private static func allow(
        _ options: CLIOptions,
        values allowedValues: Set<String>,
        bools allowedBools: Set<String> = []
    ) {
        guard Set(options.values.keys).isSubset(of: allowedValues),
              options.bools.isSubset(of: allowedBools) else {
            options.usageError()
        }
    }

    private static func singleID(_ options: CLIOptions) -> Int64 {
        guard options.positionalArgs.count == 1 else { options.usageError() }
        allow(options, values: [])
        return parseID(options.positionalArgs[0], options)
    }

    private static func parseID(_ raw: String, _ options: CLIOptions) -> Int64 {
        guard let id = Int64(raw) else { options.usageError() }
        return id
    }

    private static func optionalID(_ name: String, _ options: CLIOptions) -> Int64? {
        options.value(name).map { parseID($0, options) }
    }

    private static func fieldTokens(_ options: CLIOptions) -> [String]? {
        guard let raw = options.value("fields") else { return nil }
        guard let fields = parseFieldTokens(raw) else { options.usageError() }
        return fields
    }

    private static func scheduleValues(
        _ options: CLIOptions,
        requireOne: Bool,
        allowClear: Bool
    ) -> (start: String?, end: String?) {
        let date = options.value("date")
        let from = options.value("from")
        let to = options.value("to")
        let clear = options.hasBool("clear")
        guard (from == nil) == (to == nil), allowClear || !clear else {
            options.usageError()
        }
        let modes = (date == nil ? 0 : 1) + (from == nil ? 0 : 1) + (clear ? 1 : 0)
        guard requireOne ? modes == 1 : modes <= 1 else { options.usageError() }
        if clear { return (nil, nil) }
        if let date { return (date, date) }
        return (from, to)
    }

    private static func parseScope(_ raw: String, _ options: CLIOptions) -> TaskScope {
        if raw == "inbox" { return .inbox }
        guard let separator = raw.firstIndex(of: ":") else { options.usageError() }
        let prefix = String(raw[..<separator])
        let value = String(raw[raw.index(after: separator)...])
        switch prefix {
        case "day": return .day(value)
        case "week": return .week(value)
        case "month": return .month(value)
        case "list": return .list(parseID(value, options))
        default: options.usageError()
        }
    }

    private static func parseOrderedIDs(_ raw: String, _ options: CLIOptions) -> [Int64] {
        guard !raw.isEmpty else { return [] }
        return raw.split(separator: ",", omittingEmptySubsequences: false).map {
            parseID(String($0), options)
        }
    }

    private static func taskText(_ task: TaskRecord) -> String {
        "#\(task.id) \(task.title) [\(task.status.rawValue)]"
    }

    private static func taskListText(_ tasks: [TaskRecord]) -> String {
        tasks.map(taskText).joined(separator: "\n")
    }

    private static func plannedListText(_ tasks: [PlannedTask]) -> String {
        tasks.map { "#\($0.id) \($0.title) [\($0.status.rawValue)]" }.joined(separator: "\n")
    }

    private static func dayText(_ plan: DayPlan) -> String {
        let header = "\(plan.date) · \(plan.items.count) 项任务 · \(plan.movedAway.count) 条改期记录"
        return ([header] + plan.items.map { "#\($0.id) \($0.title)" }).joined(separator: "\n")
    }

    private static func periodText(_ plan: PeriodPlan) -> String {
        let header = "\(plan.periodKey) · \(plan.items.count) 项任务"
        return ([header] + plan.items.map { "#\($0.id) \($0.title)" }).joined(separator: "\n")
    }
}
