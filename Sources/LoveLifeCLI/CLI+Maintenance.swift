import Foundation
import LoveLifeCore

internal enum MaintenanceCommands {
    internal static func run(_ raw: [String], service: PlannerService) async throws -> Bool {
        let options = CLIOptions.parse(
            raw, valueFlags: ["file", "to", "from"], booleanFlags: ["stdin"]
        )
        guard let command = options.arguments.first,
              ["batch", "backup", "restore"].contains(command) else { return false }
        if options.invalid { options.usageError() }

        switch command {
        case "batch":
            let file = options.value("file")
            let useStandardInput = options.hasBool("stdin")
            guard options.positionalArgs.isEmpty,
                  options.value("to") == nil, options.value("from") == nil,
                  (file != nil) != useStandardInput else { options.usageError() }
            let request: BatchRequest
            do {
                let data: Data
                if let file {
                    data = try Data(contentsOf: URL(fileURLWithPath: file))
                } else {
                    data = FileHandle.standardInput.readDataToEndOfFile()
                }
                request = try JSONDecoder().decode(BatchRequest.self, from: data)
            } catch {
                throw PlannerError.invalidBatch
            }
            let result = try await service.applyBatch(request)
            let text = result.results.map { item in
                let code = item.code.map { " \($0)" } ?? ""
                let message = item.message.map { " \($0)" } ?? ""
                return "#\(item.index) task \(item.taskID): \(item.status)\(code)\(message)"
            }.joined(separator: "\n")
            try options.write(result, text: text)
        case "backup":
            guard options.positionalArgs.isEmpty, options.bools.isEmpty,
                  options.values.count == 1,
                  let directory = options.value("to"), !directory.isEmpty else {
                options.usageError()
            }
            let info = try await service.makeBackup(toDirectory: directory)
            try options.write(
                info, text: "备份已保存：\(info.fileName)（任务 \(info.taskCount) 条）"
            )
        case "restore":
            guard options.positionalArgs.isEmpty, options.bools.isEmpty,
                  options.values.count == 1,
                  let file = options.value("from"), !file.isEmpty else {
                options.usageError()
            }
            let result = try await service.restoreBackup(fromFile: file)
            try options.write(
                result,
                text: "已从 \(result.restoredFromFileName) 恢复：v\(result.status.schemaVersion)，\(result.status.taskCount) 条任务"
            )
        default:
            return false
        }
        return true
    }
}
