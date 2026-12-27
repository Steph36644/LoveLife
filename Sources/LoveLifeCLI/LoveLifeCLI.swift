import Foundation
import LoveLifeCore

private let version = "0.0.1"
private let usage = """
用法  lovelife [--json] <命令>
  help, --help, -h    显示帮助
  version, --version  显示版本
  status              查看本地库版本和任务数
  add "任务标题"      写入一条任务，标题以 - 开头时用 add -- "标题"
  list                按写入顺序从新到旧列出任务

--json 可放在命令前后。成功写入 stdout，失败写入 stderr。
退出码  0 成功，1 输出错误，2 输入错误，3 本地存储错误，4 数据库不兼容。
LOVELIFE_DATA_DIR 可指定独立数据目录（绝对路径）。
"""

private struct Options {
    var json = false
    var arguments: [String] = []
    var invalid = false

    init(_ raw: [String]) {
        var literal = false
        for token in raw {
            if literal {
                arguments.append(token)
            } else if token == "--json" {
                json = true
            } else if token == "--" {
                if arguments != ["add"] { invalid = true }
                literal = true
            } else {
                if !arguments.isEmpty && token.hasPrefix("-") { invalid = true }
                arguments.append(token)
            }
        }
    }

    func usageError() -> Never {
        fail("usage", "命令或参数错误，请运行 lovelife --help。", exitCode: 2)
    }

    func write<T: Encodable>(_ value: T, text: @autoclosure () -> String) throws {
        if json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
            encoder.dateEncodingStrategy = .iso8601
            let data = try encoder.encode(value)
            print(String(decoding: data, as: UTF8.self))
        } else {
            print(text())
        }
    }

    func fail(_ code: String, _ message: String, exitCode: Int32) -> Never {
        var output = Data(message.utf8)
        if json, let encoded = try? JSONEncoder().encode(["error": code, "message": message]) {
            output = encoded
        }
        output.append(0x0A)
        FileHandle.standardError.write(output)
        exit(exitCode)
    }
}

@main
struct LoveLifeCLI {
    static func main() async {
        let options = Options(Array(CommandLine.arguments.dropFirst()))
        let service = PlannerService()
        guard !options.invalid else { options.usageError() }
        do {
            switch options.arguments {
            case [], ["help"], ["--help"], ["-h"]:
                try options.write(["help": usage], text: usage)
            case ["version"], ["--version"]:
                try options.write(["version": version], text: "lovelife \(version)")
            case ["status"]:
                let status = try await service.status()
                try options.write(status, text: "本机数据库 v\(status.schemaVersion) · \(status.taskCount) 条任务")
            case ["list"]:
                let tasks = try await service.list()
                try options.write(tasks, text: tasks.map { "\($0.id)\t\($0.title)" }.joined(separator: "\n"))
            case let values where values.count == 2 && values[0] == "add":
                let task = try await service.add(title: values[1])
                try options.write(task, text: "已添加 #\(task.id)  \(task.title)")
            default:
                options.usageError()
            }
        } catch let error as PlannerError {
            switch error {
            case .invalidTitle:
                options.fail("invalid_title", error.localizedDescription, exitCode: 2)
            case .invalidDirectory:
                options.fail("invalid_directory", error.localizedDescription, exitCode: 2)
            case .storageUnavailable:
                options.fail("storage_unavailable", error.localizedDescription, exitCode: 3)
            case .incompatibleDatabase:
                options.fail("incompatible_database", error.localizedDescription, exitCode: 4)
            }
        } catch {
            options.fail("output_error", "无法生成命令输出。", exitCode: 1)
        }
    }
}
