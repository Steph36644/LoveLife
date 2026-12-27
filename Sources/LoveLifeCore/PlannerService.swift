import Foundation

public struct TaskRecord: Identifiable, Encodable, Equatable, Sendable {
    public let id: Int64
    public let title: String
    public let createdAt: Date
}

public struct StoreStatus: Encodable, Equatable, Sendable {
    public let schemaVersion: Int
    public let taskCount: Int
}

public enum PlannerError: Error, LocalizedError {
    case invalidTitle
    case invalidDirectory
    case incompatibleDatabase
    case storageUnavailable

    public var errorDescription: String? {
        switch self {
        case .invalidTitle: "请输入非空的单行任务标题。"
        case .invalidDirectory: "LOVELIFE_DATA_DIR 必须是绝对目录路径。"
        case .incompatibleDatabase: "无法识别此数据库或版本过新，请检查数据目录和应用版本。"
        case .storageUnavailable: "无法访问本机数据库，请检查权限、可用空间或稍后重试。"
        }
    }
}

enum StoreLocation {
    static func databaseURL(environment: [String: String]) throws -> URL {
        let directory: URL
        if let path = environment["LOVELIFE_DATA_DIR"] {
            guard path.hasPrefix("/"), !path.contains("\0") else {
                throw PlannerError.invalidDirectory
            }
            directory = URL(fileURLWithPath: path, isDirectory: true)
        } else {
            guard let support = FileManager.default.urls(
                for: .applicationSupportDirectory, in: .userDomainMask
            ).first else { throw PlannerError.storageUnavailable }
            directory = support.appendingPathComponent("LoveLife", isDirectory: true)
        }
        return directory.appendingPathComponent("LoveLife.sqlite")
    }
}

public actor PlannerService {
    private let databaseURL: Result<URL, Error>

    public init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        databaseURL = Result { try StoreLocation.databaseURL(environment: environment) }
    }

    private func openStore() throws -> SQLiteStore {
        try SQLiteStore(url: databaseURL.get())
    }

    public func status() throws -> StoreStatus {
        try openStore().status()
    }

    public func list() throws -> [TaskRecord] {
        try openStore().list()
    }

    public func add(title: String) throws -> TaskRecord {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.rangeOfCharacter(from: .newlines) == nil,
              !trimmed.contains("\0") else {
            throw PlannerError.invalidTitle
        }
        return try openStore().insert(title: trimmed)
    }
}
