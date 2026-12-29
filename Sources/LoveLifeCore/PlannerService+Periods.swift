import Foundation

extension PlannerService {
    public func periodRecord(type: PeriodType, key: String) throws -> PeriodRecord {
        let periodKey = try civilCalendar.periodKey(type: type, key: key)
        let reviewText = try openStore().fetchReviewRow(type: type, key: periodKey) ?? ""
        return PeriodRecord(periodType: type, periodKey: periodKey, reviewText: reviewText)
    }

    public func setReview(type: PeriodType, key: String, text: String) throws -> PeriodRecord {
        let periodKey = try civilCalendar.periodKey(type: type, key: key)
        guard !text.contains("\0"), text.count <= 50_000 else {
            throw PlannerError.invalidNotes
        }
        return try withStoreTransaction { store, _, seconds in
            if text.isEmpty {
                if try store.fetchReviewRow(type: type, key: periodKey) != nil {
                    try store.updateReviewToEmpty(type: type, key: periodKey, at: seconds)
                }
            } else {
                try store.upsertReview(type: type, key: periodKey, text: text, at: seconds)
            }
            let reviewText = try store.fetchReviewRow(type: type, key: periodKey) ?? ""
            return PeriodRecord(periodType: type, periodKey: periodKey, reviewText: reviewText)
        }
    }

    public func periodNumbers(type: PeriodType, key: String) throws -> PeriodNumbers {
        let periodKey = try validatedNumberPeriodKey(type: type, key: key)
        let values = try openStore().fetchNumberRows(type: type, key: periodKey)
        return PeriodNumbers(periodType: type, periodKey: periodKey, values: values)
    }

    public func setNumber(
        type: PeriodType, key: String, field: String, value: Double
    ) throws -> PeriodNumbers {
        let periodKey = try validatedNumberPeriodKey(type: type, key: key)
        let field = try normalizedNumberField(field)
        guard value.isFinite else { throw PlannerError.invalidNumber }
        return try withStoreTransaction { store, _, seconds in
            try store.upsertNumber(
                type: type, key: periodKey, field: field, value: value, at: seconds
            )
            let values = try store.fetchNumberRows(type: type, key: periodKey)
            return PeriodNumbers(periodType: type, periodKey: periodKey, values: values)
        }
    }

    public func clearNumber(type: PeriodType, key: String, field: String) throws -> PeriodNumbers {
        let periodKey = try validatedNumberPeriodKey(type: type, key: key)
        let field = try normalizedNumberField(field)
        return try withStoreTransaction { store, _, _ in
            try store.deleteNumber(type: type, key: periodKey, field: field)
            let values = try store.fetchNumberRows(type: type, key: periodKey)
            return PeriodNumbers(periodType: type, periodKey: periodKey, values: values)
        }
    }

    private func validatedNumberPeriodKey(type: PeriodType, key: String) throws -> String {
        let periodKey = try civilCalendar.periodKey(type: type, key: key)
        guard type != .day else { throw PlannerError.invalidPeriod }
        return periodKey
    }

    private func normalizedNumberField(_ field: String) throws -> String {
        let field = field.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...64).contains(field.count),
              field.rangeOfCharacter(from: .newlines) == nil,
              !field.contains("\0") else {
            throw PlannerError.invalidField
        }
        return field
    }
}
