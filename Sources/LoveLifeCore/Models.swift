import Foundation

public enum TaskStatus: String, Codable, Sendable, Equatable, CaseIterable {
    case open, completed, cancelled
}

public enum CollectionKind: String, Codable, Sendable, Equatable {
    case folder, list
}

public enum PeriodType: String, Codable, Sendable, Equatable {
    case day, week, month
}

public enum TaskScope: Sendable, Equatable {
    case inbox, day(String), week(String), month(String), list(Int64)
}

public struct TaskRecord: Identifiable, Codable, Equatable, Sendable {
    public let id: Int64
    public let title: String
    public let createdAt: Date
    public let notes: String
    public let status: TaskStatus
    public let completedAt: Date?
    public let cancelledAt: Date?
    public let scheduledStart: String?
    public let scheduledEnd: String?
    public let weekKey: String?
    public let monthKey: String?
    public let listID: Int64?
    public let weekGoalID: Int64?
    public let parentTaskID: Int64?
    public let position: Int
    public let revision: Int

    public init(
        id: Int64, title: String, createdAt: Date,
        notes: String = "", status: TaskStatus = .open,
        completedAt: Date? = nil, cancelledAt: Date? = nil,
        scheduledStart: String? = nil, scheduledEnd: String? = nil,
        weekKey: String? = nil, monthKey: String? = nil, listID: Int64? = nil,
        weekGoalID: Int64? = nil, parentTaskID: Int64? = nil,
        position: Int = 0, revision: Int = 1
    ) {
        self.id = id
        self.title = title
        self.createdAt = createdAt
        self.notes = notes
        self.status = status
        self.completedAt = completedAt
        self.cancelledAt = cancelledAt
        self.scheduledStart = scheduledStart
        self.scheduledEnd = scheduledEnd
        self.weekKey = weekKey
        self.monthKey = monthKey
        self.listID = listID
        self.weekGoalID = weekGoalID
        self.parentTaskID = parentTaskID
        self.position = position
        self.revision = revision
    }
}

public struct PlannedTask: Identifiable, Codable, Equatable, Sendable {
    public let id: Int64
    public let title: String
    public let status: TaskStatus
    public let createdAt: Date
    public let completedAt: Date?
    public let cancelledAt: Date?
    public let scheduledStart: String?
    public let scheduledEnd: String?
    public let weekKey: String?
    public let monthKey: String?
    public let listID: Int64?
    public let weekGoalID: Int64?
    public let parentTaskID: Int64?
    public let position: Int
    public let revision: Int
    public let isOverdue: Bool

    public init(
        id: Int64, title: String, status: TaskStatus, createdAt: Date,
        completedAt: Date?, cancelledAt: Date?, scheduledStart: String?,
        scheduledEnd: String?, weekKey: String?, monthKey: String?,
        listID: Int64?, weekGoalID: Int64?, parentTaskID: Int64?,
        position: Int, revision: Int, isOverdue: Bool
    ) {
        self.id = id
        self.title = title
        self.status = status
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.cancelledAt = cancelledAt
        self.scheduledStart = scheduledStart
        self.scheduledEnd = scheduledEnd
        self.weekKey = weekKey
        self.monthKey = monthKey
        self.listID = listID
        self.weekGoalID = weekGoalID
        self.parentTaskID = parentTaskID
        self.position = position
        self.revision = revision
        self.isOverdue = isOverdue
    }
}

public struct MoveTrace: Identifiable, Codable, Equatable, Sendable {
    public let id: Int64
    public let taskID: Int64
    public let title: String
    public let oldStart: String?
    public let oldEnd: String?
    public let newStart: String?
    public let newEnd: String?
    public let currentScheduledStart: String?
    public let currentScheduledEnd: String?
    public let changedAt: Date
    public let currentStatus: TaskStatus

    public init(
        id: Int64, taskID: Int64, title: String, oldStart: String?, oldEnd: String?,
        newStart: String?, newEnd: String?, currentScheduledStart: String?,
        currentScheduledEnd: String?, changedAt: Date, currentStatus: TaskStatus
    ) {
        self.id = id
        self.taskID = taskID
        self.title = title
        self.oldStart = oldStart
        self.oldEnd = oldEnd
        self.newStart = newStart
        self.newEnd = newEnd
        self.currentScheduledStart = currentScheduledStart
        self.currentScheduledEnd = currentScheduledEnd
        self.changedAt = changedAt
        self.currentStatus = currentStatus
    }
}

public struct DayPlan: Codable, Equatable, Sendable {
    public let date: String
    public let items: [PlannedTask]
    public let movedAway: [MoveTrace]

    public init(date: String, items: [PlannedTask], movedAway: [MoveTrace]) {
        self.date = date
        self.items = items
        self.movedAway = movedAway
    }
}

public struct PeriodPlan: Codable, Equatable, Sendable {
    public let periodType: PeriodType
    public let periodKey: String
    public let items: [PlannedTask]

    public init(periodType: PeriodType, periodKey: String, items: [PlannedTask]) {
        self.periodType = periodType
        self.periodKey = periodKey
        self.items = items
    }
}

public struct PeriodRecord: Codable, Equatable, Sendable {
    public let periodType: PeriodType
    public let periodKey: String
    public let reviewText: String

    public init(periodType: PeriodType, periodKey: String, reviewText: String) {
        self.periodType = periodType
        self.periodKey = periodKey
        self.reviewText = reviewText
    }
}

public struct PeriodNumbers: Codable, Equatable, Sendable {
    public let periodType: PeriodType
    public let periodKey: String
    public let values: [String: Double]

    public init(periodType: PeriodType, periodKey: String, values: [String: Double]) {
        self.periodType = periodType
        self.periodKey = periodKey
        self.values = values
    }
}

public struct CollectionRecord: Identifiable, Codable, Equatable, Sendable {
    public let id: Int64
    public let kind: CollectionKind
    public let parentID: Int64?
    public let name: String
    public let archived: Bool
    public let position: Int
    public let createdAt: Date

    public init(
        id: Int64, kind: CollectionKind, parentID: Int64?, name: String,
        archived: Bool, position: Int, createdAt: Date
    ) {
        self.id = id
        self.kind = kind
        self.parentID = parentID
        self.name = name
        self.archived = archived
        self.position = position
        self.createdAt = createdAt
    }
}

public struct TaskEvent: Identifiable, Codable, Equatable, Sendable {
    public let id: Int64
    public let taskID: Int64
    public let occurredAt: Date
    public let kind: String
    public let oldStart: String?
    public let oldEnd: String?
    public let newStart: String?
    public let newEnd: String?
    public let oldValue: String?
    public let newValue: String?

    public init(
        id: Int64, taskID: Int64, occurredAt: Date, kind: String,
        oldStart: String?, oldEnd: String?, newStart: String?, newEnd: String?,
        oldValue: String?, newValue: String?
    ) {
        self.id = id
        self.taskID = taskID
        self.occurredAt = occurredAt
        self.kind = kind
        self.oldStart = oldStart
        self.oldEnd = oldEnd
        self.newStart = newStart
        self.newEnd = newEnd
        self.oldValue = oldValue
        self.newValue = newValue
    }
}

public struct StoreStatus: Codable, Equatable, Sendable {
    public let schemaVersion: Int
    public let taskCount: Int

    public init(schemaVersion: Int, taskCount: Int) {
        self.schemaVersion = schemaVersion
        self.taskCount = taskCount
    }
}

public struct BackupInfo: Codable, Equatable, Sendable {
    public let fileName: String
    public let path: String
    public let sizeBytes: Int64
    public let schemaVersion: Int
    public let taskCount: Int
    public let createdAt: Date

    public init(
        fileName: String, path: String, sizeBytes: Int64,
        schemaVersion: Int, taskCount: Int, createdAt: Date
    ) {
        self.fileName = fileName
        self.path = path
        self.sizeBytes = sizeBytes
        self.schemaVersion = schemaVersion
        self.taskCount = taskCount
        self.createdAt = createdAt
    }
}

public struct RestoreResult: Codable, Equatable, Sendable {
    public let status: StoreStatus
    public let restoredFromFileName: String

    public init(status: StoreStatus, restoredFromFileName: String) {
        self.status = status
        self.restoredFromFileName = restoredFromFileName
    }
}

public enum BatchMode: String, Codable, Sendable, Equatable {
    case atomic, bestEffort
}

public struct BatchOperation: Codable, Equatable, Sendable {
    public var op: String
    public var taskID: Int64
    public var start: String?
    public var end: String?
    public var goalID: Int64?
    public var listID: Int64?
    public var expectedRevision: Int?

    private enum CodingKeys: String, CodingKey {
        case op, taskID, start, end, goalID, listID, expectedRevision
    }

    public init(
        op: String, taskID: Int64, start: String? = nil, end: String? = nil,
        goalID: Int64? = nil, listID: Int64? = nil, expectedRevision: Int? = nil
    ) {
        self.op = op
        self.taskID = taskID
        self.start = start
        self.end = end
        self.goalID = goalID
        self.listID = listID
        self.expectedRevision = expectedRevision
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        op = try container.decode(String.self, forKey: .op)
        taskID = try container.decode(Int64.self, forKey: .taskID)
        end = try container.decodeIfPresent(String.self, forKey: .end)
        expectedRevision = try container.decodeIfPresent(Int.self, forKey: .expectedRevision)

        switch op {
        case "reschedule":
            guard container.contains(.start) else {
                throw DecodingError.keyNotFound(
                    CodingKeys.start,
                    DecodingError.Context(codingPath: container.codingPath, debugDescription: "Missing start")
                )
            }
            start = try container.decodeIfPresent(String.self, forKey: .start)
            goalID = try container.decodeIfPresent(Int64.self, forKey: .goalID)
            listID = try container.decodeIfPresent(Int64.self, forKey: .listID)
        case "setGoal":
            guard container.contains(.goalID) else {
                throw DecodingError.keyNotFound(
                    CodingKeys.goalID,
                    DecodingError.Context(codingPath: container.codingPath, debugDescription: "Missing goalID")
                )
            }
            start = try container.decodeIfPresent(String.self, forKey: .start)
            goalID = try container.decodeIfPresent(Int64.self, forKey: .goalID)
            listID = try container.decodeIfPresent(Int64.self, forKey: .listID)
        case "setList":
            guard container.contains(.listID) else {
                throw DecodingError.keyNotFound(
                    CodingKeys.listID,
                    DecodingError.Context(codingPath: container.codingPath, debugDescription: "Missing listID")
                )
            }
            start = try container.decodeIfPresent(String.self, forKey: .start)
            goalID = try container.decodeIfPresent(Int64.self, forKey: .goalID)
            listID = try container.decodeIfPresent(Int64.self, forKey: .listID)
        case "complete", "reopen", "cancel":
            start = try container.decodeIfPresent(String.self, forKey: .start)
            goalID = try container.decodeIfPresent(Int64.self, forKey: .goalID)
            listID = try container.decodeIfPresent(Int64.self, forKey: .listID)
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .op, in: container, debugDescription: "Unknown batch operation"
            )
        }
    }
}

public struct BatchRequest: Codable, Equatable, Sendable {
    public var mode: BatchMode
    public var dryRun: Bool
    public var operations: [BatchOperation]

    private enum CodingKeys: String, CodingKey {
        case mode, dryRun, operations
    }

    public init(mode: BatchMode = .atomic, dryRun: Bool = false, operations: [BatchOperation]) {
        self.mode = mode
        self.dryRun = dryRun
        self.operations = operations
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if container.contains(.mode) {
            mode = try container.decode(BatchMode.self, forKey: .mode)
        } else {
            mode = .atomic
        }
        if container.contains(.dryRun) {
            dryRun = try container.decode(Bool.self, forKey: .dryRun)
        } else {
            dryRun = false
        }
        operations = try container.decode([BatchOperation].self, forKey: .operations)
    }
}

public struct BatchItemResult: Codable, Equatable, Sendable {
    public let index: Int
    public let taskID: Int64
    public let status: String
    public let code: String?
    public let message: String?
    public let revision: Int?

    public init(
        index: Int, taskID: Int64, status: String,
        code: String? = nil, message: String? = nil, revision: Int? = nil
    ) {
        self.index = index
        self.taskID = taskID
        self.status = status
        self.code = code
        self.message = message
        self.revision = revision
    }
}

public struct BatchResult: Codable, Equatable, Sendable {
    public let committed: Bool
    public let dryRun: Bool
    public let results: [BatchItemResult]

    public init(committed: Bool, dryRun: Bool, results: [BatchItemResult]) {
        self.committed = committed
        self.dryRun = dryRun
        self.results = results
    }
}

internal func computeIsOverdue(status: TaskStatus, scheduledEnd: String?, today: String) -> Bool {
    status == .open && scheduledEnd != nil && scheduledEnd! < today
}

extension PlannedTask {
    internal init(task: TaskRecord, isOverdue: Bool) {
        self.init(
            id: task.id, title: task.title, status: task.status, createdAt: task.createdAt,
            completedAt: task.completedAt, cancelledAt: task.cancelledAt,
            scheduledStart: task.scheduledStart, scheduledEnd: task.scheduledEnd,
            weekKey: task.weekKey, monthKey: task.monthKey, listID: task.listID,
            weekGoalID: task.weekGoalID, parentTaskID: task.parentTaskID,
            position: task.position, revision: task.revision, isOverdue: isOverdue
        )
    }
}
