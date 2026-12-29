import Foundation

public enum PlannerError: Error, LocalizedError, Equatable {
    case invalidTitle
    case invalidDirectory
    case storageUnavailable
    case incompatibleDatabase
    case invalidDate
    case invalidNotes
    case invalidName
    case invalidField
    case invalidNumber
    case invalidPeriod
    case notFound
    case taskCycle
    case collectionCycle
    case invalidRelation
    case invalidList
    case conflict
    case invalidBackup
    case invalidBatch

    public var errorDescription: String? {
        switch self {
        case .invalidTitle: "请输入非空、无换行且不超过 500 字的任务标题。"
        case .invalidDirectory: "数据目录、备份目录或恢复路径必须是合法的绝对路径。"
        case .storageUnavailable: "无法访问本机数据库，请检查权限、可用空间或稍后重试。"
        case .incompatibleDatabase: "无法识别此数据库或版本过新，请检查数据目录和应用版本。"
        case .invalidDate: "请输入真实有效的日期，格式为 YYYY-MM-DD，并确保开始日期不晚于结束日期。"
        case .invalidNotes: "备注或复盘文本包含无效字符或超过长度上限。"
        case .invalidName: "请输入非空、无换行且不超过 100 字的目录或清单名称。"
        case .invalidField: "请输入非空、无换行且不超过 64 字的数字字段名。"
        case .invalidNumber: "请输入有限的有效数字。"
        case .invalidPeriod: "周期类型或周期键无效，请检查日期或月份格式。"
        case .notFound: "找不到指定的任务、目录或关联对象。"
        case .taskCycle: "任务不能设为自己或形成循环，首版只支持一层子任务。"
        case .collectionCycle: "目录不能移动到自身或其后代。"
        case .invalidRelation: "指定的结构或关联关系无效。"
        case .invalidList: "目标必须是存在且未归档的清单。"
        case .conflict: "清单内容已变化，请刷新后重试。"
        case .invalidBackup: "备份文件无效、损坏或版本不兼容。"
        case .invalidBatch: "批量请求格式无效，请检查操作、必需字段和项目数量。"
        }
    }

    public var cliCode: String {
        switch self {
        case .invalidTitle: "invalid_title"
        case .invalidDirectory: "invalid_directory"
        case .storageUnavailable: "storage_unavailable"
        case .incompatibleDatabase: "incompatible_database"
        case .invalidDate: "invalid_date"
        case .invalidNotes: "invalid_notes"
        case .invalidName: "invalid_name"
        case .invalidField: "invalid_field"
        case .invalidNumber: "invalid_number"
        case .invalidPeriod: "invalid_period"
        case .notFound: "not_found"
        case .taskCycle: "task_cycle"
        case .collectionCycle: "collection_cycle"
        case .invalidRelation: "invalid_relation"
        case .invalidList: "invalid_list"
        case .conflict: "conflict"
        case .invalidBackup: "invalid_backup"
        case .invalidBatch: "invalid_batch"
        }
    }

    public var exitCode: Int32 {
        switch self {
        case .storageUnavailable: 3
        case .incompatibleDatabase, .invalidBackup: 4
        default: 2
        }
    }
}
