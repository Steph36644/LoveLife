import Foundation
import LoveLifeCore

private let version = "0.1.0"
private let usage = """
用法  lovelife [--json] <命令> [参数]
  help, --help, -h                    显示本帮助
  version, --version                  显示版本
  status                              查看本地库版本和任务数
  add <标题> [--notes 文本] [--date D | --from F --to T]
      [--list ID] [--week 周内日] [--month YYYY-MM] [--goal ID] [--parent ID]
  list                                按 ID 从新到旧列出完整任务
  task <id>                           查看完整任务详情
  day <YYYY-MM-DD> [--as-of D] [--fields 字段...]
  week <周内任意日> [--as-of D] [--fields 字段...]
  month <YYYY-MM> [--as-of D] [--fields 字段...]
  range <from> <to> [--as-of D] [--fields 字段...]
  overdue [--as-of D] [--fields 字段...]
  complete <id> / reopen <id> / cancel <id>
  delete <id> [<id>...]               永久删除一个或多个任务（不可恢复；单 ID 返回删除前快照对象，多 ID 返回快照数组；Agent 删除前先 list/task 核对并确认）
  update <id> [--title T] [--notes N | --clear-notes]
  reschedule <id> [--date D | --from F --to T | --clear]
  set-goal <taskID> <goalID> / clear-goal <taskID>
  set-parent <taskID> <parentID> / clear-parent <taskID>
  subtasks <parentID> / actions <goalID> / history <taskID>
  reorder <scope> <orderedIDsCSV>
      scope 为 inbox、day:D、week:D、month:YYYY-MM 或 list:ID；空顺序传 ""
  set-week <taskID> <周内日> / clear-week <taskID>
  set-month <taskID> <YYYY-MM> / clear-month <taskID>
  inbox / set-list <taskID> <listID> / set-inbox <taskID>
  list-tasks <listID>
  collections [--all]
  collection-add --kind <folder|list> --name <名称> [--parent ID]
  collection-rename <id> --name <名称>
  collection-move <id> [--parent ID | --root]
  collection-archive <id> / collection-unarchive <id>
  review <day|week|month> <key>
  review-set <day|week|month> <key> <文本>
  review-clear <day|week|month> <key>
  numbers <week|month> <key>
  number-set <week|month> <key> <字段名> <数值>
  number-clear <week|month> <key> <字段名>
  batch (--file <请求JSON路径> | --stdin)
  backup --to <目标目录绝对路径>
  restore --from <备份文件绝对路径>

日期使用本地民用日 YYYY-MM-DD；周键自动归一化为周一，月份使用 YYYY-MM。
--json 可重复放在命令前后、字面分隔符 -- 之前；-- 之后全部为字面位置参数。
以 - 开头的标题用 add -- "标题"；以 - 开头的 flag 值可用 --flag=value 传入。
--fields 仅用于 day/week/month/range/overdue，逗号分隔且不可为空、重复或含未知字段。
字段白名单：id,title,status,isOverdue,scheduledStart,scheduledEnd,weekKey,monthKey,listID,weekGoalID,parentTaskID,createdAt,completedAt,cancelledAt,position,revision。
普通模型省略 nil 可选键；显式 --fields 投影保留所请字段，nil 输出 null。
LOVELIFE_DATA_DIR 可指定独立数据目录，必须是绝对路径；帮助和版本不打开数据库。
成功写入 stdout，失败写入 stderr；--json 错误为一行 error/message 对象。
退出码：0 成功或 batch 请求已处理；1 output_error；2 输入、引用、状态或冲突错误；
3 storage_unavailable；4 incompatible_database 或 invalid_backup。
batch 即使部分项目失败也可退出 0，必须检查 committed 和 results[].status。
最小外发：向云端模型提供数据前先说明范围并取得同意，优先用 range/overdue/day
配合 --fields；不要默认外发 task/list/inbox 的备注或 review/numbers 的内容。
示例：
  lovelife --json add "折纸船" --date 2027-02-01
  lovelife range 2027-02-01 2027-02-07 --fields id,title,scheduledStart
  lovelife number-set week 2027-02-01 资金 -2.5
"""

@main
struct LoveLifeCLI {
    static func main() async {
        let raw = Array(CommandLine.arguments.dropFirst())
        let beforeDash = raw.prefix(while: { $0 != "--" })
        let json = beforeDash.contains("--json")
        let tokens = beforeDash.filter { $0 != "--json" }
        do {
            if tokens.isEmpty || tokens.first == "help" || tokens == ["--help"] || tokens == ["-h"] {
                try CLIOptions.writeStatic(json: json, value: ["help": usage], text: usage)
                return
            }
            if tokens == ["version"] || tokens == ["--version"] {
                try CLIOptions.writeStatic(json: json, value: ["version": version], text: "lovelife \(version)")
                return
            }
            let service = PlannerService()
            if try await TaskCommands.run(raw, service: service) { return }
            if try await CollectionCommands.run(raw, service: service) { return }
            if try await PeriodCommands.run(raw, service: service) { return }
            if try await MaintenanceCommands.run(raw, service: service) { return }
            CLIOptions.writeError(json: json, code: "usage", message: "命令或参数错误，请运行 lovelife --help。", exitCode: 2)
        } catch let e as PlannerError {
            CLIOptions.writeError(json: json, code: e.cliCode, message: e.localizedDescription, exitCode: e.exitCode)
        } catch {
            CLIOptions.writeError(json: json, code: "output_error", message: "无法生成命令输出。", exitCode: 1)
        }
    }
}
