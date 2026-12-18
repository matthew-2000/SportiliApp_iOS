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

/// Colours of the app's dark hero card, without linking the app palette into the widget extension.
enum TrainingSurfaceStyle {
    static let hero = Color(red: 33 / 255, green: 26 / 255, blue: 21 / 255)
    static let heroMuted = Color(red: 216 / 255, green: 195 / 255, blue: 179 / 255)
    static let brand = Color(red: 1, green: 138 / 255, blue: 0)
    static let onBrand = Color(red: 33 / 255, green: 26 / 255, blue: 21 / 255)
    static let accent = Color(red: 1, green: 184 / 255, blue: 112 / 255)
    static let success = Color(red: 184 / 255, green: 241 / 255, blue: 201 / 255)
}

/// Ring with "completed/total" exercises, shared by the Lock Screen and the Dynamic Island.
@available(iOS 16.2, *)
struct TrainingRing: View {
    let state: TrainingAttributes.ContentState
    var size: CGFloat = 46
    var lineWidth: CGFloat = 5

    private var finished: Bool { state.total > 0 && state.completed >= state.total }

    var body: some View {
        ZStack {
            Circle().stroke(Color.white.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: state.total == 0 ? 0 : CGFloat(state.completed) / CGFloat(state.total))
                .stroke(finished ? TrainingSurfaceStyle.success : TrainingSurfaceStyle.brand,
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            if finished {
                Image(systemName: "checkmark")
                    .font(.system(size: size * 0.34, weight: .bold))
                    .foregroundStyle(TrainingSurfaceStyle.success)
            } else if size >= 30 {
                Text("\(state.completed)/\(state.total)")
                    .font(.system(size: size * 0.28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.6)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

@available(iOS 16.2, *)
struct TrainingLockContent: View {
    let name: String
    let state: TrainingAttributes.ContentState

    private var finished: Bool { state.total > 0 && state.completed >= state.total }

    var body: some View {
        HStack(spacing: 14) {
            TrainingRing(state: state)
            VStack(alignment: .leading, spacing: 3) {
                Text(finished ? "Allenamento completato" : "Allenamento in corso")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(TrainingSurfaceStyle.accent)
                Text(name)
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text("\(state.completed) di \(state.total) esercizi · \(state.sets == 1 ? "1 serie" : "\(state.sets) serie")")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(TrainingSurfaceStyle.heroMuted)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(TrainingSurfaceStyle.onBrand)
                .frame(width: 46, height: 46)
                .background(TrainingSurfaceStyle.brand, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                .accessibilityHidden(true)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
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

/// The workout in progress on iPhone, for the widgets: only names and counts, no user data.
struct WorkoutSurfaceProgress: Codable, Equatable {
    var dayName: String
    var done: Int
    var total: Int
    var sets: Int

    var isFinished: Bool { total > 0 && done >= total }
    var fraction: Double { total > 0 ? min(1, Double(done) / Double(total)) : 0 }

    static var current: WorkoutSurfaceProgress? {
        guard let data = WorkoutSurface.defaults.data(forKey: "activeWorkout") else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    static func save(_ value: WorkoutSurfaceProgress?) {
        guard value != current else { return }
        if let value {
            WorkoutSurface.defaults.set(try? JSONEncoder().encode(value), forKey: "activeWorkout")
        } else {
            WorkoutSurface.defaults.removeObject(forKey: "activeWorkout")
        }
        WidgetCenter.shared.reloadAllTimelines()
    }
}

/// "Giorno A · Petto" → ("Giorno A", "Petto"), so small widgets don't break the name at the dot.
func splitDayName(_ name: String) -> (title: String, detail: String?) {
    let parts = name.components(separatedBy: " · ")
    guard parts.count > 1, let first = parts.first, !first.isEmpty else { return (name, nil) }
    return (first, parts.dropFirst().joined(separator: " · "))
}
