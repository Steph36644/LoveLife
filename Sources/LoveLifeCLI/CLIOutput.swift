import Foundation
import LoveLifeCore

internal func parseFieldTokens(_ raw: String) -> [String]? {
    let allowed: Set<String> = [
        "id", "title", "status", "isOverdue", "scheduledStart", "scheduledEnd",
        "weekKey", "monthKey", "listID", "weekGoalID", "parentTaskID",
        "createdAt", "completedAt", "cancelledAt", "position", "revision",
    ]
    let fields = raw.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
    guard !fields.isEmpty,
          fields.allSatisfy({ !$0.isEmpty && allowed.contains($0) }),
          Set(fields).count == fields.count else {
        return nil
    }
    return fields
}

internal struct ProjectedTask: Encodable {
    internal let task: PlannedTask
    internal let fields: [String]

    internal init(task: PlannedTask, fields: [String]) {
        self.task = task
        self.fields = fields
    }

    private enum FieldKey: String, CodingKey {
        case id, title, status, isOverdue, scheduledStart, scheduledEnd
        case weekKey, monthKey, listID, weekGoalID, parentTaskID
        case createdAt, completedAt, cancelledAt, position, revision
    }

    internal func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: FieldKey.self)
        for field in fields {
            switch field {
            case "id": try container.encode(task.id, forKey: .id)
            case "title": try container.encode(task.title, forKey: .title)
            case "status": try container.encode(task.status, forKey: .status)
            case "isOverdue": try container.encode(task.isOverdue, forKey: .isOverdue)
            case "scheduledStart": try container.encode(task.scheduledStart, forKey: .scheduledStart)
            case "scheduledEnd": try container.encode(task.scheduledEnd, forKey: .scheduledEnd)
            case "weekKey": try container.encode(task.weekKey, forKey: .weekKey)
            case "monthKey": try container.encode(task.monthKey, forKey: .monthKey)
            case "listID": try container.encode(task.listID, forKey: .listID)
            case "weekGoalID": try container.encode(task.weekGoalID, forKey: .weekGoalID)
            case "parentTaskID": try container.encode(task.parentTaskID, forKey: .parentTaskID)
            case "createdAt": try container.encode(task.createdAt, forKey: .createdAt)
            case "completedAt": try container.encode(task.completedAt, forKey: .completedAt)
            case "cancelledAt": try container.encode(task.cancelledAt, forKey: .cancelledAt)
            case "position": try container.encode(task.position, forKey: .position)
            case "revision": try container.encode(task.revision, forKey: .revision)
            default: continue
            }
        }
    }
}

internal struct DayProjection: Encodable {
    internal let date: String
    internal let items: [ProjectedTask]
    internal let movedAway: [MoveTrace]
}

internal struct PeriodProjection: Encodable {
    internal let periodType: PeriodType
    internal let periodKey: String
    internal let items: [ProjectedTask]
}
