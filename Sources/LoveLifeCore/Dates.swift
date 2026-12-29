import Foundation

internal struct CivilCalendar: Sendable {
    private var calendar: Calendar

    internal init(timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = timeZone
        self.calendar = calendar
    }

    internal func canonicalDay(_ raw: String) throws -> String {
        let parts = try dayParts(raw)
        var components = DateComponents()
        components.year = parts.year
        components.month = parts.month
        components.day = parts.day
        components.hour = 12
        guard let date = calendar.date(from: components) else {
            throw PlannerError.invalidDate
        }
        let actual = calendar.dateComponents([.year, .month, .day], from: date)
        guard actual.year == parts.year, actual.month == parts.month, actual.day == parts.day else {
            throw PlannerError.invalidDate
        }
        return Self.dayString(year: parts.year, month: parts.month, day: parts.day)
    }

    internal func canonicalMonth(_ raw: String) throws -> String {
        let bytes = Array(raw.utf8)
        guard bytes.count == 7,
              bytes[0...3].allSatisfy(Self.isASCIIDigit),
              bytes[4] == 45,
              bytes[5...6].allSatisfy(Self.isASCIIDigit),
              let year = Int(String(bytes: bytes[0...3], encoding: .utf8)!),
              let month = Int(String(bytes: bytes[5...6], encoding: .utf8)!),
              (1...9999).contains(year), (1...12).contains(month) else {
            throw PlannerError.invalidPeriod
        }
        return String(format: "%04d-%02d", year, month)
    }

    internal func mondayKey(forDay raw: String) throws -> String {
        let day = try canonicalDay(raw)
        let date = try noon(for: day)
        let weekday = calendar.component(.weekday, from: date)
        return try addingDays(day, -((weekday + 5) % 7))
    }

    internal func addingDays(_ raw: String, _ delta: Int) throws -> String {
        let day = try canonicalDay(raw)
        let date = try noon(for: day)
        guard let result = calendar.date(byAdding: .day, value: delta, to: date) else {
            throw PlannerError.invalidDate
        }
        let parts = calendar.dateComponents([.year, .month, .day], from: result)
        guard let year = parts.year, let month = parts.month, let day = parts.day else {
            throw PlannerError.invalidDate
        }
        return Self.dayString(year: year, month: month, day: day)
    }

    internal func today(now: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        return Self.dayString(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    internal func periodKey(type: PeriodType, key: String) throws -> String {
        switch type {
        case .day:
            do { return try canonicalDay(key) } catch { throw PlannerError.invalidPeriod }
        case .week:
            do { return try mondayKey(forDay: key) } catch { throw PlannerError.invalidPeriod }
        case .month:
            return try canonicalMonth(key)
        }
    }

    private func dayParts(_ raw: String) throws -> (year: Int, month: Int, day: Int) {
        let bytes = Array(raw.utf8)
        guard bytes.count == 10,
              bytes[0...3].allSatisfy(Self.isASCIIDigit),
              bytes[4] == 45, bytes[7] == 45,
              bytes[5...6].allSatisfy(Self.isASCIIDigit),
              bytes[8...9].allSatisfy(Self.isASCIIDigit),
              let year = Int(String(bytes: bytes[0...3], encoding: .utf8)!),
              let month = Int(String(bytes: bytes[5...6], encoding: .utf8)!),
              let day = Int(String(bytes: bytes[8...9], encoding: .utf8)!),
              (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day) else {
            throw PlannerError.invalidDate
        }
        return (year, month, day)
    }

    private func noon(for day: String) throws -> Date {
        let parts = try dayParts(day)
        var components = DateComponents()
        components.year = parts.year
        components.month = parts.month
        components.day = parts.day
        components.hour = 12
        guard let date = calendar.date(from: components) else {
            throw PlannerError.invalidDate
        }
        return date
    }

    private static func dayString(year: Int, month: Int, day: Int) -> String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    private static func isASCIIDigit(_ byte: UInt8) -> Bool {
        (48...57).contains(byte)
    }
}
