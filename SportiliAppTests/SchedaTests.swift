import XCTest
@testable import SportiliApp

/// Ported from Tests/SchedaExpiryTests.swift (script runner) to XCTest.
final class SchedaTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        return calendar
    }

    private func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }

    func testLastSixDaysAreStillValid() {
        let end = date("2026-09-29T12:00:00+02:00")
        let scheda = Scheda(dataInizio: date("2026-09-01T12:00:00+02:00"), durata: 4, giorni: [])
        for daysLeft in 1...6 {
            let now = calendar.date(byAdding: .day, value: -daysLeft, to: end)!
            XCTAssertFalse(scheda.isScaduta(at: now, calendar: calendar), "\(daysLeft) days left")
        }
    }

    func testExactExpirationBoundary() {
        let scheda = Scheda(dataInizio: date("2026-09-01T12:00:00+02:00"), durata: 4, giorni: [])
        let end = date("2026-09-29T12:00:00+02:00")
        XCTAssertFalse(scheda.isScaduta(at: end.addingTimeInterval(-1), calendar: calendar))
        XCTAssertTrue(scheda.isScaduta(at: end, calendar: calendar))
        XCTAssertTrue(scheda.isScaduta(at: end.addingTimeInterval(1), calendar: calendar))
    }

    func testCalendarWeeksAcrossDaylightSavingChanges() {
        for (start, end) in [
            ("2026-03-22T12:00:00+01:00", "2026-03-29T12:00:00+02:00"),
            ("2026-10-18T12:00:00+02:00", "2026-10-25T12:00:00+01:00")
        ] {
            let scheda = Scheda(dataInizio: date(start), durata: 1, giorni: [])
            XCTAssertFalse(scheda.isScaduta(at: date(end).addingTimeInterval(-1), calendar: calendar))
            XCTAssertTrue(scheda.isScaduta(at: date(end), calendar: calendar))
        }
    }

    func testZeroDurationAndPastWorkout() {
        let start = date("2026-09-01T12:00:00+02:00")
        XCTAssertTrue(Scheda(dataInizio: start, durata: 0, giorni: []).isScaduta(at: start, calendar: calendar))
        XCTAssertTrue(Scheda(dataInizio: start, durata: 1, giorni: []).isScaduta(
            at: date("2026-09-22T12:00:00+02:00"), calendar: calendar))
    }

    func testRemainingLabels() {
        let scheda = Scheda(dataInizio: date("2026-09-01T12:00:00+02:00"), durata: 4, giorni: [])
        for (now, label) in [
            ("2026-09-22T12:00:00+02:00", "1 settimana rimanente"),
            ("2026-09-23T12:00:00+02:00", "6 giorni rimanenti"),
            ("2026-09-28T12:00:00+02:00", "1 giorno rimanente"),
            ("2026-09-29T11:59:59+02:00", "Meno di un giorno rimanente"),
            ("2026-09-29T12:00:00+02:00", "Scheda scaduta")
        ] { XCTAssertEqual(scheda.tempoRimanente(at: date(now), calendar: calendar), label, now) }
    }

    func testCurrentPropertyDoesNotUseRoundedWeeks() {
        let start = Calendar.current.date(byAdding: .day, value: -5, to: Date())!
        let scheda = Scheda(dataInizio: start, durata: 1, giorni: [])
        XCTAssertEqual(scheda.getDurataScheda(), 0)
        XCTAssertFalse(scheda.isScaduta)
    }

    func testChangeRequestWindow() {
        for (instant, expected) in [
            ("2026-11-13T18:59:59Z", false), ("2026-11-13T19:00:00Z", true),
            ("2026-11-13T23:00:00Z", true), ("2026-11-14T08:59:59Z", true),
            ("2026-11-14T09:00:00Z", false), ("2026-11-15T08:00:00Z", false),
            ("2026-11-16T08:00:00Z", false), ("2026-07-10T17:59:59Z", false),
            ("2026-07-10T18:00:00Z", true), ("2026-07-11T07:59:59Z", true),
            ("2026-07-11T08:00:00Z", false)
        ] {
            XCTAssertEqual(SchedaChangeRequestSchedule.isWithinWindow(at: date(instant)), expected, instant)
        }
    }

    func testChangeRequestWindowIgnoresDeviceTimeZone() {
        let original = NSTimeZone.default
        defer { NSTimeZone.default = original }
        for zone in ["America/Los_Angeles", "Asia/Tokyo", "UTC"] {
            NSTimeZone.default = TimeZone(identifier: zone)!
            testChangeRequestWindow()
        }
    }
}
