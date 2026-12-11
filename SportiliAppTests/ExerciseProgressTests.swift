import XCTest
@testable import SportiliApp

/// Progress is derived on the phone from existing data; these mirror Android's ExerciseProgressTest.
final class ExerciseProgressTests: XCTestCase {
    private let day: Double = 86_400_000

    private func session(_ id: String, daysAgo: Double, _ sets: [(Int, Double)], now: Date = Date()) -> WorkoutWeightSession {
        WorkoutWeightSession(
            id: id,
            timestamp: (now.timeIntervalSince1970 * 1000 - daysAgo * day).rounded(.down),
            sets: sets.map { WorkoutWeightSet(reps: $0.0, weight: $0.1) }
        )
    }

    private func single(_ id: String, daysAgo: Double, _ weight: Double, now: Date = Date()) -> WeightLog {
        WeightLog(id: id, timestamp: (now.timeIntervalSince1970 * 1000 - daysAgo * day).rounded(.down), weight: weight)
    }

    func testMaxMergesSessionsAndSinglesInDateOrder() {
        let sessions = [session("b", daysAgo: 2, [(10, 40), (8, 45)]), session("a", daysAgo: 10, [(10, 35)])]
        let singles = [single("s", daysAgo: 5, 42.5)]
        let points = progressPoints(sessions: sessions, singles: singles, metric: .max)
        XCTAssertEqual(points.map(\.value), [35, 42.5, 45])
    }

    func testVolumeIsRepsTimesWeight() {
        let points = progressPoints(sessions: [session("a", daysAgo: 1, [(10, 40), (8, 45)])], singles: [], metric: .volume)
        XCTAssertEqual(points.map(\.value), [760])
    }

    func testAvailableMetricsDependOnData() {
        XCTAssertEqual(availableMetrics(sessions: [], singles: [single("s", daysAgo: 1, 20)]), [.max, .single])
        XCTAssertEqual(availableMetrics(sessions: [session("a", daysAgo: 1, [(10, 20)])], singles: []), [.max, .volume])
        XCTAssertEqual(availableMetrics(sessions: [], singles: []), [])
    }

    func testRangeFiltersByDate() {
        let now = Date()
        let points = [ProgressPoint(date: now.addingTimeInterval(-100 * 86_400), value: 1),
                      ProgressPoint(date: now.addingTimeInterval(-40 * 86_400), value: 2),
                      ProgressPoint(date: now.addingTimeInterval(-3 * 86_400), value: 3)]
        XCTAssertEqual(ProgressRange.month.filter(points, now: now).map(\.value), [3])
        XCTAssertEqual(ProgressRange.quarter.filter(points, now: now).map(\.value), [2, 3])
        XCTAssertEqual(ProgressRange.all.filter(points, now: now).count, 3)
    }

    func testStats() {
        let now = Date()
        let stats = progressStats([ProgressPoint(date: now, value: 40), ProgressPoint(date: now.addingTimeInterval(1), value: 50),
                                   ProgressPoint(date: now.addingTimeInterval(2), value: 45)])
        XCTAssertEqual(stats, ProgressStats(record: 50, change: 5, count: 3))
        XCTAssertNil(progressStats([]))
        XCTAssertNil(progressStats([ProgressPoint(date: now, value: 1)])?.change)
    }

    func testLastTimeComparesWithPreviousSessionWithSameSetCount() {
        let sessions = [session("old", daysAgo: 9, [(10, 40), (10, 40)]),
                        session("other", daysAgo: 5, [(10, 30)]),
                        session("new", daysAgo: 1, [(10, 42.5), (10, 40)])]
        let result = lastTimeRows(sessions)
        XCTAssertEqual(result?.session.id, "new")
        XCTAssertEqual(result?.rows.map(\.delta), [2.5, 0])
        XCTAssertNil(lastTimeRows([session("only", daysAgo: 1, [(8, 20)])])?.rows.first?.delta)
    }

    func testSteppers() {
        XCTAssertEqual(steppedWeight("40", fallback: nil, delta: 2.5), "42,5")
        XCTAssertEqual(steppedWeight("", fallback: 30, delta: 2.5), "32,5")
        XCTAssertEqual(steppedWeight("2,5", fallback: nil, delta: -2.5), "")
        XCTAssertEqual(steppedWeight("21,25", fallback: nil, delta: 2.5), "23,75")
        XCTAssertEqual(editableKg(21.25), "21,25")
        XCTAssertEqual(editableKg(1250), "1250")
        XCTAssertEqual(steppedReps("", delta: 1), "1")
        XCTAssertEqual(steppedReps("1", delta: -1), "1")
        XCTAssertEqual(steppedReps("10", delta: 1), "11")
    }

    func testSignedKg() {
        XCTAssertEqual(signedKg(2.5), "+2,5")
        XCTAssertEqual(signedKg(-5), "−5")
        XCTAssertEqual(signedKg(0.01), "=")
    }

    func testLoggedTodayLooksAtEveryPart() {
        let now = Date()
        let today = session("t", daysAgo: 0, [(10, 20)], now: now)
        let yesterday = single("y", daysAgo: 1, 20, now: now)
        XCTAssertTrue(isExerciseLoggedToday(names: ["A", "B"], sessions: { $0 == "B" ? [today] : [] }, singles: { _ in [] }, now: now))
        XCTAssertFalse(isExerciseLoggedToday(names: ["A"], sessions: { _ in [] }, singles: { _ in [yesterday] }, now: now))
    }
}
