import Foundation
import Testing
@testable import LoveLifeCore

final class PeriodTests {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("LoveLife periods \(UUID().uuidString)", isDirectory: true)

    private var environment: [String: String] { ["LOVELIFE_DATA_DIR": directory.path] }

    private var service: PlannerService {
        PlannerService(
            environment: environment,
            timeZone: TimeZone(identifier: "Asia/Shanghai")!,
            now: { Date(timeIntervalSince1970: 1_800_000_000) }
        )
    }

    deinit { try? FileManager.default.removeItem(at: directory) }

    @Test func reviewIndependenceClearAndBlankTolerance() async throws {
        let service = service
        #expect(try await service.periodRecord(type: .day, key: "2027-01-31").reviewText == "")

        let day = try await service.setReview(type: .day, key: "2027-01-31", text: "日复盘")
        let week = try await service.setReview(type: .week, key: "2027-01-31", text: "周复盘")
        let month = try await service.setReview(type: .month, key: "2027-01", text: "月复盘")
        #expect(day.reviewText == "日复盘")
        #expect(week.periodKey == "2027-01-25")
        #expect(week.reviewText == "周复盘")
        #expect(month.reviewText == "月复盘")

        let cleared = try await service.setReview(type: .week, key: "2027-01-28", text: "")
        #expect(cleared.periodKey == "2027-01-25")
        #expect(cleared.reviewText == "")
        #expect(try await service.periodRecord(type: .week, key: "2027-01-31").reviewText == "")
        #expect(try await service.periodRecord(type: .day, key: "2027-01-31").reviewText == "日复盘")
        #expect(try await service.periodRecord(type: .month, key: "2027-01").reviewText == "月复盘")

        await #expect(throws: PlannerError.invalidNotes) {
            try await service.setReview(type: .day, key: "2027-01-31", text: "无效\0文本")
        }
        await #expect(throws: PlannerError.invalidNotes) {
            try await service.setReview(
                type: .day, key: "2027-01-31", text: String(repeating: "字", count: 50_001)
            )
        }
        await #expect(throws: PlannerError.invalidPeriod) {
            try await service.setReview(type: .month, key: "2027-13", text: "无效\0文本")
        }
        #expect(try await service.periodRecord(type: .day, key: "2027-01-31").reviewText == "日复盘")

        let store = try SQLiteStore(url: StoreLocation.databaseURL(environment: environment))
        let rowCount = try store.integer("SELECT count(*) FROM period_records")
        let blank = try await service.setReview(type: .day, key: "2027-02-01", text: "")
        #expect(blank == PeriodRecord(periodType: .day, periodKey: "2027-02-01", reviewText: ""))
        #expect(try store.integer("SELECT count(*) FROM period_records") == rowCount)
        #expect(try await service.periodRecord(type: .day, key: "2027-02-01").reviewText == "")
    }

    @Test func financialNumbersZeroDecimalMissingRoundTrip() async throws {
        let service = service
        let firstZero = try await service.setNumber(
            type: .week, key: "2027-01-25", field: "资金", value: 0
        )
        #expect(firstZero.values["资金"] == 0)
        #expect(firstZero.values.keys.contains("资金"))

        let secondWeek = try await service.periodNumbers(type: .week, key: "2027-02-01")
        #expect(secondWeek.values["资金"] == nil)
        #expect(secondWeek.values.isEmpty)
        #expect(try await service.setNumber(
            type: .month, key: "2027-01", field: "资金", value: 2.5
        ).values["资金"] == 2.5)

        #expect(try await service.setNumber(
            type: .week, key: "2027-01-31", field: "资金", value: 2.5
        ).values["资金"] == 2.5)
        let monthZero = try await service.setNumber(
            type: .month, key: "2027-01", field: "资金", value: 0
        )
        #expect(monthZero.values["资金"] == 0)
        #expect(monthZero.values.keys.contains("资金"))
        #expect(try await service.periodNumbers(
            type: .week, key: "2027-01-25"
        ).values["资金"] == 2.5)
        #expect(try await service.periodNumbers(
            type: .week, key: "2027-02-01"
        ).values.isEmpty)

        let cleared = try await service.clearNumber(type: .month, key: "2027-01", field: "资金")
        #expect(cleared.values["资金"] == nil)
        #expect(cleared.values.isEmpty)
        #expect(try await service.clearNumber(
            type: .month, key: "2027-01", field: "资金"
        ).values.isEmpty)
        #expect(try await service.periodNumbers(
            type: .week, key: "2027-01-25"
        ).values["资金"] == 2.5)
        #expect(try await service.periodNumbers(
            type: .week, key: "2027-02-01"
        ).values.isEmpty)

        #expect(try await service.setNumber(
            type: .week, key: "2027-02-01", field: "负债", value: -100
        ).values["负债"] == -100)
        #expect(try await service.periodNumbers(
            type: .week, key: "2027-02-01"
        ).values["负债"] == -100)

        let store = try SQLiteStore(url: StoreLocation.databaseURL(environment: environment))
        let before = try store.integer("SELECT count(*) FROM period_numbers")
        await #expect(throws: PlannerError.invalidPeriod) {
            try await service.periodNumbers(type: .day, key: "2027-01-31")
        }
        await #expect(throws: PlannerError.invalidPeriod) {
            try await service.setNumber(type: .day, key: "2027-01-31", field: "资金", value: 1)
        }
        await #expect(throws: PlannerError.invalidPeriod) {
            try await service.clearNumber(type: .day, key: "2027-01-31", field: "资金")
        }
        let after = try store.integer("SELECT count(*) FROM period_numbers")
        #expect(after == before)
    }

    @Test func numberFieldAndValueValidation() async throws {
        let service = service
        _ = try await service.status()
        let store = try SQLiteStore(url: StoreLocation.databaseURL(environment: environment))
        let before = try store.integer("SELECT count(*) FROM period_numbers")
        let invalidFields = [
            "   ", "含\n换行", "含\0空字符", String(repeating: "字", count: 65),
        ]
        for field in invalidFields {
            await #expect(throws: PlannerError.invalidField) {
                try await service.setNumber(type: .week, key: "2027-01-25", field: field, value: 1)
            }
        }
        await #expect(throws: PlannerError.invalidNumber) {
            try await service.setNumber(type: .week, key: "2027-01-25", field: "资金", value: .nan)
        }
        await #expect(throws: PlannerError.invalidNumber) {
            try await service.setNumber(type: .week, key: "2027-01-25", field: "资金", value: .infinity)
        }
        await #expect(throws: PlannerError.invalidPeriod) {
            try await service.setNumber(type: .month, key: "2027-13", field: "", value: .nan)
        }
        await #expect(throws: PlannerError.invalidPeriod) {
            try await service.periodRecord(type: .day, key: "2027-02-30")
        }
        #expect(try store.integer("SELECT count(*) FROM period_numbers") == before)

        let trimmed = try await service.setNumber(
            type: .week, key: "2027-01-25", field: "  资金  ", value: 3
        )
        #expect(trimmed.values == ["资金": 3])
        #expect(try await service.setNumber(
            type: .week, key: "2027-01-25", field: "资金", value: 4
        ).values == ["资金": 4])
        #expect(try store.integer("SELECT count(*) FROM period_numbers") == before + 1)
    }
}
