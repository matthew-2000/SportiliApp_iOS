import XCTest
@testable import SportiliApp

final class ExerciseInputTests: XCTestCase {
    /// Same expected keys as Android's ExerciseDataKeyTest: both apps must write the same node.
    func testExerciseKeysMatchAndroid() {
        XCTAssertEqual(ExerciseDetailViewModel.makeExerciseKey(from: " Panca inclinata "), "panca_inclinata")
        XCTAssertEqual(ExerciseDetailViewModel.makeExerciseKey(from: "Élite"), "elite")
        XCTAssertEqual(ExerciseDetailViewModel.makeExerciseKey(from: "🏋️"), "exercise_u_0a932e41848fbb46")
        XCTAssertEqual(ExerciseDetailViewModel.makeExerciseKey(from: "INCLINE"), "incline")
    }

    func testWeightInput() {
        XCTAssertEqual(parsedWeightInput("24"), 24)
        XCTAssertEqual(parsedWeightInput(" 26,5 "), 26.5)
        XCTAssertEqual(parsedWeightInput("26.5"), 26.5)
        for invalid in ["", "0", "-3", "1e3", "abc", "2,", "inf"] {
            XCTAssertNil(parsedWeightInput(invalid), invalid)
        }
    }

    func testRestParsing() {
        XCTAssertEqual(TimerSheet.parseRiposo("1:30"), 90)
        XCTAssertEqual(TimerSheet.parseRiposo("1' 30\""), 90)
        XCTAssertEqual(TimerSheet.parseRiposo("2m 30s"), 150)
        XCTAssertEqual(TimerSheet.parseRiposo("45"), 45)
        XCTAssertEqual(TimerSheet.parseRiposo(""), 60)
        XCTAssertEqual(TimerSheet.parseRiposo("non configurato"), 60)
    }
}
