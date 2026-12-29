import Foundation
import Testing
@testable import LoveLifeCore

struct DatesTests {
    @Test func canonicalDatesAndWeekBoundaries() throws {
        let cal = CivilCalendar(timeZone: try #require(TimeZone(identifier: "Asia/Shanghai")))
        #expect(try cal.mondayKey(forDay: "2027-01-31") == "2027-01-25")
        #expect(try cal.mondayKey(forDay: "2027-02-01") == "2027-02-01")
        #expect(try cal.addingDays("2027-01-31", 1) == "2027-02-01")
        #expect(throws: PlannerError.invalidDate) { try cal.canonicalDay("2027-02-30") }
        #expect(throws: PlannerError.invalidDate) { try cal.canonicalDay("2027-2-1") }
        #expect(throws: PlannerError.invalidPeriod) { try cal.canonicalMonth("2027-13") }
        #expect(try cal.periodKey(type: .week, key: "2027-02-03") == "2027-02-01")
        #expect(throws: PlannerError.invalidPeriod) { try cal.periodKey(type: .day, key: "2027-02-30") }
    }

    @Test func civilCalendarAcrossDSTAndMidnight() throws {
        let la = CivilCalendar(timeZone: try #require(TimeZone(identifier: "America/Los_Angeles")))
        #expect(try la.mondayKey(forDay: "2027-03-15") == "2027-03-15")
        #expect(try la.addingDays("2027-03-14", 1) == "2027-03-15")
        let utc = try #require(ISO8601DateFormatter().date(from: "2027-02-01T01:30:00Z"))
        #expect(la.today(now: utc) == "2027-01-31")
        let sh = CivilCalendar(timeZone: try #require(TimeZone(identifier: "Asia/Shanghai")))
        #expect(sh.today(now: utc) == "2027-02-01")
    }

    @Test func batchDecodingDistinguishesMissingKeyFromNull() throws {
        let missingStart = #"{"op":"reschedule","taskID":12}"#
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(BatchOperation.self, from: Data(missingStart.utf8))
        }
        let nullStart = #"{"op":"reschedule","taskID":12,"start":null}"#
        let op = try JSONDecoder().decode(BatchOperation.self, from: Data(nullStart.utf8))
        #expect(op.start == nil)
        let req = try JSONDecoder().decode(BatchRequest.self, from: Data(#"{"operations":[]}"#.utf8))
        #expect(req.mode == .atomic && req.dryRun == false)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(BatchRequest.self, from: Data(#"{"operations":[],"mode":null}"#.utf8))
        }
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(BatchRequest.self, from: Data(#"{"operations":[],"dryRun":null}"#.utf8))
        }
        #expect(PlannerError.invalidBackup.cliCode == "invalid_backup" && PlannerError.invalidBackup.exitCode == 4)
        #expect(PlannerError.conflict.exitCode == 2 && PlannerError.storageUnavailable.exitCode == 3)
    }
}
