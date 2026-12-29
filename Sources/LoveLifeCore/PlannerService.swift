import Foundation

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
    internal let databaseURL: Result<URL, Error>
    internal let timeZone: TimeZone
    internal let now: @Sendable () -> Date

    public init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        timeZone: TimeZone = .current,
        now: @Sendable @escaping () -> Date = { Date() }
    ) {
        databaseURL = Result { try StoreLocation.databaseURL(environment: environment) }
        self.timeZone = timeZone
        self.now = now
    }

    internal func openStore() throws -> SQLiteStore {
        try SQLiteStore(url: databaseURL.get())
    }

    public func status() throws -> StoreStatus {
        try openStore().status()
    }

    public func todayString() -> String {
        civilCalendar.today(now: now())
    }

    public func list() throws -> [TaskRecord] {
        try openStore().list()
    }

    public func add(title: String) throws -> TaskRecord {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 500,
              trimmed.rangeOfCharacter(from: .newlines) == nil,
              !trimmed.contains("\0") else {
            throw PlannerError.invalidTitle
        }
        let seconds = Int64(now().timeIntervalSince1970)
        return try openStore().insert(title: trimmed, at: seconds)
    }

    internal var civilCalendar: CivilCalendar {
        CivilCalendar(timeZone: timeZone)
    }

    internal func withStoreTransaction<T>(
        _ body: (SQLiteStore, CivilCalendar, Int64) throws -> T
    ) throws -> T {
        let store = try openStore()
        let calendar = civilCalendar
        let nowSeconds = Int64(now().timeIntervalSince1970)
        return try store.withTransaction { try body(store, calendar, nowSeconds) }
    }
}
