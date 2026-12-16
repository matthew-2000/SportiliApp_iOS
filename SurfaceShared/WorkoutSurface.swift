import Foundation
import WidgetKit
#if os(iOS)
import ActivityKit
import SwiftUI

@available(iOS 16.2, *)
struct TrainingAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var completed: Int
        var total: Int
        var sets: Int
    }
    var id: UUID
    var name: String
    var url: URL?
}

@available(iOS 16.2, *)
struct TrainingLockContent: View {
    let name: String
    let state: TrainingAttributes.ContentState

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(name, systemImage: "figure.strengthtraining.traditional").font(.headline)
            Text("\(state.completed) di \(state.total) esercizi · \(state.sets) serie completate")
            ProgressView(value: Double(state.completed), total: Double(max(1, state.total)))
        }
        .padding()
    }
}

@available(iOS 16.2, *)
struct RestAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var deadline: Date
        var startedAt: Date? = nil
    }
    var exerciseName: String? = nil
}
#endif

struct WorkoutSurface: Codable {
    var dayID: String
    var name: String
    var count: Int
    var session: String
    /// Optional, for the v2 widget: muscle groups and "Sett. 4 di 6". Older saved values decode without them.
    var groups: String? = nil
    var week: String? = nil
    static let suite = "group.com.matthew.SportiliApp.surfaces"
    static var defaults: UserDefaults { UserDefaults(suiteName: suite)! }
    static var current: WorkoutSurface? {
        guard let data = defaults.data(forKey: "workout") else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }
    var url: URL {
        var parts = URLComponents()
        parts.scheme = "sportiliapp"; parts.host = "day"
        parts.queryItems = [.init(name: "id", value: dayID), .init(name: "session", value: session)]
        return parts.url!
    }
    static func save(id: String, name: String, count: Int, groups: String? = nil, week: String? = nil) {
        let previous = current
        let value = Self(dayID: id, name: name, count: count, session: defaults.string(forKey: "session") ?? UUID().uuidString,
                         groups: groups ?? (previous?.dayID == id ? previous?.groups : nil),
                         week: week ?? previous?.week)
        defaults.set(value.session, forKey: "session")
        defaults.set(try? JSONEncoder().encode(value), forKey: "workout")
        WidgetCenter.shared.reloadAllTimelines()
    }
    /// Week of the card, updated from Home when the workout loads.
    static func setWeek(_ week: String?) {
        guard var value = current, value.week != week else { return }
        value.week = week
        defaults.set(try? JSONEncoder().encode(value), forKey: "workout")
        WidgetCenter.shared.reloadAllTimelines()
    }
    static func clear() {
        defaults.removeObject(forKey: "workout")
        defaults.set(UUID().uuidString, forKey: "session")
        WidgetCenter.shared.reloadAllTimelines()
    }
}
