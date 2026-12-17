// Widget cache boundary for the existing Foundation-only observer harness.
struct WorkoutSurface {
    var dayID: String
    static var current: WorkoutSurface? { nil }
    static func save(id: String, name: String, count: Int, groups: String? = nil) {}
    static func clear() {}
}

final class CurrentWorkoutStore {
    static let shared = CurrentWorkoutStore()
    var value: ActiveWorkout?
    func save(_ workout: ActiveWorkout?) { value = workout }
}
enum ExerciseNameCache {
    static func remember(_ names: [String]) {}
    static func parts(of name: String) -> [String] { [name] }
}
