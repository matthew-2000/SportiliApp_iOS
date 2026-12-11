import XCTest
@testable import SportiliApp

final class WorkoutProgressTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
        return calendar
    }

    private func date(_ value: String) -> Date { ISO8601DateFormatter().date(from: value)! }

    func testWeekCountsFromStartAndStaysWithinTheCard() {
        let start = date("2026-11-02T08:00:00+01:00")
        func week(_ now: String) -> Int? {
            WorkoutProgress(start: start, weeks: 6, now: date(now), calendar: calendar)?.currentWeek
        }
        XCTAssertEqual(week("2026-11-02T09:00:00+01:00"), 1)
        XCTAssertEqual(week("2026-11-24T09:00:00+01:00"), 4)
        XCTAssertEqual(week("2027-02-01T09:00:00+01:00"), 6)
        XCTAssertEqual(week("2026-10-01T09:00:00+02:00"), 1)
        XCTAssertEqual(WorkoutProgress(start: start, weeks: 6, now: date("2027-02-01T09:00:00+01:00"), calendar: calendar)?.fraction, 1)
    }

    func testNoProgressWithoutWeeks() {
        XCTAssertNil(WorkoutProgress(start: Date(), weeks: 0))
    }

    func testNextDayFollowsLastOpenedAndWraps() {
        let ids = ["a", "b", "c"]
        XCTAssertEqual(nextDayID(ids, lastOpened: nil), "a")
        XCTAssertEqual(nextDayID(ids, lastOpened: "a"), "b")
        XCTAssertEqual(nextDayID(ids, lastOpened: "c"), "a")
        XCTAssertEqual(nextDayID(ids, lastOpened: "removed"), "a")
        XCTAssertNil(nextDayID([], lastOpened: "a"))
    }

    func testUnreadAlertsAreTheOnesNotYetSeen() {
        let defaults = UserDefaults(suiteName: "WorkoutProgressTests")!
        defaults.removePersistentDomain(forName: "WorkoutProgressTests")
        XCTAssertEqual(AlertsSeenStore.unreadCount(["a", "b", ""], seen: AlertsSeenStore.seenIDs(defaults)), 2)
        let seen = AlertsSeenStore.markSeen(["a"], defaults: defaults)
        XCTAssertEqual(AlertsSeenStore.seenIDs(defaults), ["a"])
        XCTAssertEqual(AlertsSeenStore.unreadCount(["a", "b"], seen: seen), 1)
    }
}
