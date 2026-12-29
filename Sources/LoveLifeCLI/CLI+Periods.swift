import Foundation
import LoveLifeCore

internal enum PeriodCommands {
    private static let commands: Set<String> = [
        "review", "review-set", "review-clear", "numbers", "number-set", "number-clear",
    ]

    internal static func run(_ raw: [String], service: PlannerService) async throws -> Bool {
        let initial = CLIOptions.parse(raw, valueFlags: [], booleanFlags: [])
        guard let command = initial.arguments.first, commands.contains(command) else {
            return false
        }
        let options = CLIOptions.parse(
            raw,
            valueFlags: [],
            booleanFlags: [],
            allowNegativeNumberPositionals: command == "number-set"
        )
        guard !options.invalid else { options.usageError() }
        let arguments = options.positionalArgs

        switch command {
        case "review", "review-set", "review-clear":
            let expectedCount = command == "review-set" ? 3 : 2
            guard arguments.count == expectedCount else { options.usageError() }
            let type = try periodType(arguments[0])
            let record: PeriodRecord
            switch command {
            case "review":
                record = try await service.periodRecord(type: type, key: arguments[1])
            case "review-set":
                record = try await service.setReview(
                    type: type, key: arguments[1], text: arguments[2]
                )
            default:
                record = try await service.setReview(type: type, key: arguments[1], text: "")
            }
            let text = record.reviewText.isEmpty ? "\(record.periodKey) 复盘为空" : record.reviewText
            try options.write(record, text: text)
        case "numbers":
            guard arguments.count == 2 else { options.usageError() }
            let type = try periodType(arguments[0])
            let numbers = try await service.periodNumbers(type: type, key: arguments[1])
            try options.write(numbers, text: numberText(numbers))
        case "number-set":
            guard arguments.count == 4 else { options.usageError() }
            let type = try periodType(arguments[0])
            guard type != .day else { throw PlannerError.invalidPeriod }
            guard let value = Double(arguments[3]), value.isFinite else {
                throw PlannerError.invalidNumber
            }
            let numbers = try await service.setNumber(
                type: type, key: arguments[1], field: arguments[2], value: value
            )
            try options.write(numbers, text: numberText(numbers))
        case "number-clear":
            guard arguments.count == 3 else { options.usageError() }
            let type = try periodType(arguments[0])
            let numbers = try await service.clearNumber(
                type: type, key: arguments[1], field: arguments[2]
            )
            try options.write(numbers, text: numberText(numbers))
        default:
            return false
        }
        return true
    }

    private static func periodType(_ raw: String) throws -> PeriodType {
        guard let type = PeriodType(rawValue: raw) else { throw PlannerError.invalidPeriod }
        return type
    }

    private static func numberText(_ numbers: PeriodNumbers) -> String {
        let values = numbers.values
            .sorted { $0.key < $1.key }
            .map { "\($0.key)：\($0.value)" }
            .joined(separator: "，")
        return values.isEmpty ? "\(numbers.periodKey) 暂无数字字段" : "\(numbers.periodKey) \(values)"
    }
}
