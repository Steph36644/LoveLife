import Foundation
import LoveLifeCore

internal enum CollectionCommands {
    private static let valueFlags: Set<String> = ["kind", "name", "parent"]
    private static let booleanFlags: Set<String> = ["all", "root"]
    private static let commands: Set<String> = [
        "collections", "collection-add", "collection-rename", "collection-move",
        "collection-archive", "collection-unarchive", "inbox", "set-list", "set-inbox",
        "list-tasks",
    ]

    internal static func run(_ raw: [String], service: PlannerService) async throws -> Bool {
        let options = CLIOptions.parse(raw, valueFlags: valueFlags, booleanFlags: booleanFlags)
        guard let command = options.arguments.first, commands.contains(command) else {
            return false
        }
        guard !options.invalid else { options.usageError() }

        switch command {
        case "collections":
            guard options.positionalArgs.isEmpty, options.values.isEmpty,
                  options.bools.isSubset(of: ["all"]) else { options.usageError() }
            let collections = try await service.listCollections(
                includeArchived: options.hasBool("all")
            )
            let text = collections.isEmpty ? "暂无目录或清单" : collections.map {
                "#\($0.id)\t\($0.kind.rawValue)\t\($0.name)"
            }.joined(separator: "\n")
            try options.write(collections, text: text)

        case "collection-add":
            guard options.positionalArgs.isEmpty, options.bools.isEmpty,
                  Set(options.values.keys).isSubset(of: ["kind", "name", "parent"]),
                  let kindValue = options.value("kind"),
                  let kind = CollectionKind(rawValue: kindValue),
                  let name = options.value("name") else { options.usageError() }
            let parentID = try optionalID(options.value("parent"), options: options)
            let collection = try await service.createCollection(
                kind: kind, name: name, parentID: parentID
            )
            try options.write(
                collection,
                text: "已创建\(kind == .folder ? "目录" : "清单") #\(collection.id) \(collection.name)"
            )

        case "collection-rename":
            guard options.positionalArgs.count == 1, options.bools.isEmpty,
                  Set(options.values.keys) == ["name"], let name = options.value("name") else {
                options.usageError()
            }
            let id = try id(options.positionalArgs[0], options: options)
            let collection = try await service.renameCollection(id: id, name: name)
            try options.write(collection, text: "已重命名 #\(collection.id) \(collection.name)")

        case "collection-move":
            let hasParent = options.value("parent") != nil
            let hasRoot = options.hasBool("root")
            guard options.positionalArgs.count == 1,
                  Set(options.values.keys).isSubset(of: ["parent"]),
                  options.bools.isSubset(of: ["root"]), hasParent != hasRoot else {
                options.usageError()
            }
            let id = try id(options.positionalArgs[0], options: options)
            let parentID = try optionalID(options.value("parent"), options: options)
            let collection = try await service.moveCollection(id: id, newParentID: parentID)
            try options.write(collection, text: "已移动 #\(collection.id) \(collection.name)")

        case "collection-archive", "collection-unarchive":
            guard options.positionalArgs.count == 1,
                  options.values.isEmpty, options.bools.isEmpty else { options.usageError() }
            let id = try id(options.positionalArgs[0], options: options)
            let archived = command == "collection-archive"
            let collection = try await service.setCollectionArchived(id: id, archived: archived)
            try options.write(
                collection,
                text: "\(archived ? "已归档" : "已恢复") #\(collection.id) \(collection.name)"
            )

        case "inbox":
            guard options.positionalArgs.isEmpty,
                  options.values.isEmpty, options.bools.isEmpty else { options.usageError() }
            let tasks = try await service.inboxTasks()
            try options.write(tasks, text: taskListText(tasks, empty: "收集箱为空"))

        case "set-list":
            guard options.positionalArgs.count == 2,
                  options.values.isEmpty, options.bools.isEmpty else { options.usageError() }
            let taskID = try id(options.positionalArgs[0], options: options)
            let listID = try id(options.positionalArgs[1], options: options)
            let task = try await service.setTaskList(taskID: taskID, listID: listID)
            try options.write(task, text: "已归类任务 #\(task.id) 到清单 #\(listID)")

        case "set-inbox":
            guard options.positionalArgs.count == 1,
                  options.values.isEmpty, options.bools.isEmpty else { options.usageError() }
            let taskID = try id(options.positionalArgs[0], options: options)
            let task = try await service.setTaskList(taskID: taskID, listID: nil)
            try options.write(task, text: "已将任务 #\(task.id) 移回收集箱")

        case "list-tasks":
            guard options.positionalArgs.count == 1,
                  options.values.isEmpty, options.bools.isEmpty else { options.usageError() }
            let listID = try id(options.positionalArgs[0], options: options)
            let tasks = try await service.listTasks(listID: listID)
            try options.write(tasks, text: taskListText(tasks, empty: "清单为空"))

        default:
            return false
        }
        return true
    }

    private static func id(_ raw: String, options: CLIOptions) throws -> Int64 {
        guard let value = Int64(raw) else { options.usageError() }
        return value
    }

    private static func optionalID(_ raw: String?, options: CLIOptions) throws -> Int64? {
        guard let raw else { return nil }
        return try id(raw, options: options)
    }

    private static func taskListText(_ tasks: [TaskRecord], empty: String) -> String {
        tasks.isEmpty ? empty : tasks.map { "\($0.id)\t\($0.title)" }.joined(separator: "\n")
    }
}
