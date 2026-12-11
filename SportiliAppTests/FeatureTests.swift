import XCTest
@testable import SportiliApp

final class UpdateNoticeTests: XCTestCase {
    func testRecommendation() {
        XCTAssertTrue(UpdateNotice.shouldRecommend(installed: 17, latest: 18, dismissed: 0))
        XCTAssertFalse(UpdateNotice.shouldRecommend(installed: 18, latest: 18, dismissed: 0))
        XCTAssertFalse(UpdateNotice.shouldRecommend(installed: 19, latest: 18, dismissed: 0))
        XCTAssertFalse(UpdateNotice.shouldRecommend(installed: 17, latest: nil, dismissed: 0))
        XCTAssertFalse(UpdateNotice.shouldRecommend(installed: nil, latest: 18, dismissed: 0))
        XCTAssertFalse(UpdateNotice.shouldRecommend(installed: 17, latest: 18, dismissed: 18))
        XCTAssertTrue(UpdateNotice.shouldRecommend(installed: 17, latest: 19, dismissed: 18))
    }

    func testParsing() {
        XCTAssertEqual(UpdateNotice.parse(["latestBuild": 18])?.latestBuild, 18)
        XCTAssertEqual(UpdateNotice.parse(["latestBuild": " 18 "])?.latestBuild, 18)
        XCTAssertNil(UpdateNotice.parse(["latestBuild": 0]))
        XCTAssertNil(UpdateNotice.parse(["storeURL": "https://apps.apple.com"]))
        XCTAssertNil(UpdateNotice.parse(nil))
        XCTAssertEqual(UpdateNotice.parse(["latestBuild": 18, "storeURL": "https://apps.apple.com/app/id1"])?.storeURL?.host,
                       "apps.apple.com")
        XCTAssertNil(UpdateNotice.parse(["latestBuild": 18, "storeURL": "javascript:alert(1)"])?.storeURL)
    }
}

final class WorkoutIssueReportTests: XCTestCase {
    func testValidation() {
        XCTAssertEqual(WorkoutIssueReport.make(message: "  ", userCode: "abc", userName: nil).failure, .emptyMessage)
        XCTAssertEqual(WorkoutIssueReport.make(message: "x", userCode: nil, userName: nil).failure, .missingCode)
        XCTAssertEqual(WorkoutIssueReport.make(message: "x", userCode: " ", userName: nil).failure, .missingCode)
    }

    /// The Android admin reads these exact field names.
    func testFirebaseFieldsMatchAndroid() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let report = try WorkoutIssueReport.make(message: " Manca un giorno ", userCode: "abc", userName: "Test", now: now).get()
        let value = report.firebaseValue
        XCTAssertEqual(Set(value.keys), ["id", "userCode", "userName", "message", "createdAt", "resolved"])
        XCTAssertEqual(value["message"] as? String, "Manca un giorno")
        XCTAssertEqual(value["userCode"] as? String, "abc")
        XCTAssertEqual(value["createdAt"] as? Int64, 1_800_000_000_000)
        XCTAssertEqual(value["resolved"] as? Bool, false)
    }

    func testUserCodeDisplay() {
        XCTAssertEqual(UserCodeCard.displayed(code: "AB12", visible: false), "••••••")
        XCTAssertEqual(UserCodeCard.displayed(code: "AB12", visible: true), "AB12")
        XCTAssertEqual(UserCodeCard.displayed(code: nil, visible: true), "Codice non disponibile")
    }
}

final class ReportSubmissionTests: XCTestCase {
    private let report = try! WorkoutIssueReport.make(message: "x", userCode: "abc", userName: nil).get()

    private func run(serverAnswers answer: Bool?, timeoutFiresFirst: Bool) -> [ReportOutcome] {
        var pendingSend: ((Bool) -> Void)?
        var pendingTimeout: (() -> Void)?
        var outcomes: [ReportOutcome] = []
        let done = expectation(description: "resolved")
        done.assertForOverFulfill = false
        WorkoutIssueReportSender { _, completion in pendingSend = completion }
            .submit(report, schedule: { _, work in pendingTimeout = work }) { outcomes.append($0); done.fulfill() }
        if timeoutFiresFirst { pendingTimeout?() }
        if let answer { pendingSend?(answer) }
        if !timeoutFiresFirst { pendingTimeout?() }
        wait(for: [done], timeout: 1)
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
        return outcomes
    }

    func testServerConfirmationWins() { XCTAssertEqual(run(serverAnswers: true, timeoutFiresFirst: false), [.sent]) }
    func testServerErrorIsReported() { XCTAssertEqual(run(serverAnswers: false, timeoutFiresFirst: false), [.failed]) }
    func testOfflineWriteIsQueuedOnce() { XCTAssertEqual(run(serverAnswers: nil, timeoutFiresFirst: true), [.queued]) }
    func testLateConfirmationIsIgnored() { XCTAssertEqual(run(serverAnswers: true, timeoutFiresFirst: true), [.queued]) }
}

private extension Result {
    var failure: Failure? { if case .failure(let error) = self { return error } else { return nil } }
}
