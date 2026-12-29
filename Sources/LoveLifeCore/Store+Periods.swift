import Foundation
import SQLite3

private let periodTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

extension SQLiteStore {
    internal func fetchReviewRow(type: PeriodType, key: String) throws -> String? {
        try withStatement("""
            SELECT review_text FROM period_records
            WHERE period_type = ? AND period_key = ?
            """) { statement in
            guard bindPeriodText(type.rawValue, to: statement, at: 1),
                  bindPeriodText(key, to: statement, at: 2) else {
                throw PlannerError.storageUnavailable
            }
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                guard let text = sqlite3_column_text(statement, 0) else {
                    throw PlannerError.storageUnavailable
                }
                return String(cString: text)
            case SQLITE_DONE:
                return nil
            default:
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func upsertReview(type: PeriodType, key: String, text: String, at seconds: Int64) throws {
        try withStatement("""
            INSERT INTO period_records(period_type, period_key, review_text, updated_at)
            VALUES (?, ?, ?, ?)
            ON CONFLICT(period_type, period_key) DO UPDATE SET
                review_text = excluded.review_text,
                updated_at = excluded.updated_at
            """) { statement in
            guard bindPeriodText(type.rawValue, to: statement, at: 1),
                  bindPeriodText(key, to: statement, at: 2),
                  bindPeriodText(text, to: statement, at: 3),
                  sqlite3_bind_int64(statement, 4, seconds) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func updateReviewToEmpty(type: PeriodType, key: String, at seconds: Int64) throws {
        try withStatement("""
            UPDATE period_records SET review_text = '', updated_at = ?
            WHERE period_type = ? AND period_key = ?
            """) { statement in
            guard sqlite3_bind_int64(statement, 1, seconds) == SQLITE_OK,
                  bindPeriodText(type.rawValue, to: statement, at: 2),
                  bindPeriodText(key, to: statement, at: 3),
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func fetchNumberRows(type: PeriodType, key: String) throws -> [String: Double] {
        try withStatement("""
            SELECT field_name, value FROM period_numbers
            WHERE period_type = ? AND period_key = ?
            """) { statement in
            guard bindPeriodText(type.rawValue, to: statement, at: 1),
                  bindPeriodText(key, to: statement, at: 2) else {
                throw PlannerError.storageUnavailable
            }
            var values: [String: Double] = [:]
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    guard let field = sqlite3_column_text(statement, 0) else {
                        throw PlannerError.storageUnavailable
                    }
                    values[String(cString: field)] = sqlite3_column_double(statement, 1)
                case SQLITE_DONE:
                    return values
                default:
                    throw PlannerError.storageUnavailable
                }
            }
        }
    }

    internal func upsertNumber(
        type: PeriodType, key: String, field: String, value: Double, at seconds: Int64
    ) throws {
        try withStatement("""
            INSERT INTO period_numbers(period_type, period_key, field_name, value, updated_at)
            VALUES (?, ?, ?, ?, ?)
            ON CONFLICT(period_type, period_key, field_name) DO UPDATE SET
                value = excluded.value,
                updated_at = excluded.updated_at
            """) { statement in
            guard bindPeriodText(type.rawValue, to: statement, at: 1),
                  bindPeriodText(key, to: statement, at: 2),
                  bindPeriodText(field, to: statement, at: 3),
                  sqlite3_bind_double(statement, 4, value) == SQLITE_OK,
                  sqlite3_bind_int64(statement, 5, seconds) == SQLITE_OK,
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func deleteNumber(type: PeriodType, key: String, field: String) throws {
        try withStatement("""
            DELETE FROM period_numbers
            WHERE period_type = ? AND period_key = ? AND field_name = ?
            """) { statement in
            guard bindPeriodText(type.rawValue, to: statement, at: 1),
                  bindPeriodText(key, to: statement, at: 2),
                  bindPeriodText(field, to: statement, at: 3),
                  sqlite3_step(statement) == SQLITE_DONE else {
                throw PlannerError.storageUnavailable
            }
        }
    }

    internal func countPeriodNumbers() throws -> Int {
        try integer("SELECT count(*) FROM period_numbers")
    }
}

private func bindPeriodText(_ value: String, to statement: OpaquePointer, at index: Int32) -> Bool {
    sqlite3_bind_text(statement, index, value, -1, periodTransient) == SQLITE_OK
}
