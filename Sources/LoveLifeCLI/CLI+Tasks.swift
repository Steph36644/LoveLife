import Foundation
import LoveLifeCore

internal enum TaskCommands {
    private static let valueFlags: Set<String> = [
        "notes", "title", "date", "from", "to", "list", "week", "month",
        "goal", "parent", "as-of", "fields",
    ]
    private static let booleanFlags: Set<String> = ["clear-notes", "clear"]
    private static let commands: Set<String> = [
        "status", "add", "list", "task", "day", "week", "month", "range", "overdue",
        "complete", "reopen", "cancel", "update", "reschedule", "set-goal", "clear-goal",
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
            guard options.positionalArgs.isEmpty, options.values.isEmpty, options.bools.isEmpty else {
                options.usageError()
            }
            let status = try await service.status()
            try options.write(status, text: "本机数据库 v\(status.schemaVersion) · \(status.taskCount) 条任务")
        case "list":
            guard options.positionalArgs.isEmpty, options.values.isEmpty, options.bools.isEmpty else {
                options.usageError()
            }
            let tasks = try await service.list()
            try options.write(tasks, text: tasks.map { "\($0.id)\t\($0.title)" }.joined(separator: "\n"))
        case "add":
            guard options.positionalArgs.count == 1, options.values.isEmpty, options.bools.isEmpty else {
                options.usageError()
            }
            let task = try await service.add(title: options.positionalArgs[0])
            try options.write(task, text: "已添加 #\(task.id)  \(task.title)")
        default:
            options.usageError()
        }
        return true
    }
}
