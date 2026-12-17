//
//  ProgressOverview.swift
//  SportiliApp
//
//  Data of the Progressi tab: derived on the phone from weightSessions and weightLogs,
//  plus the workout history, which is stored only on this phone (no Firebase field).
//  Foundation only, so the same rules can be ported to Android and tested without UI.
//

import Foundation

// MARK: - Workout history (local)

/// A finished "allenamento in corso". JSON shape documented in Tests/WorkoutHistory.md.
struct WorkoutHistoryEntry: Codable, Identifiable, Equatable {
    var id: UUID
    /// User code: the phone can be shared by more accounts.
    var owner: String
    var dayName: String
    var startedAt: Date?
    var endedAt: Date
    var exercisesDone: Int
    var exercisesTotal: Int
    var setsDone: Int

    var duration: TimeInterval? {
        guard let startedAt else { return nil }
        let value = endedAt.timeIntervalSince(startedAt)
        return value > 0 ? value : nil
    }
    var isComplete: Bool { exercisesTotal > 0 && exercisesDone >= exercisesTotal }
}

extension ActiveWorkout {
    /// User code, first part of "code/plan/day".
    var owner: String { String(scope.split(separator: "/", omittingEmptySubsequences: false).first ?? "") }

    /// nil when nothing was ticked: a session opened and closed is not a workout.
    func historyEntry(endedAt: Date = Date()) -> WorkoutHistoryEntry? {
        guard !checked.isEmpty, !owner.isEmpty else { return nil }
        return WorkoutHistoryEntry(id: id, owner: owner, dayName: name, startedAt: startedAt, endedAt: endedAt,
                                   exercisesDone: completed, exercisesTotal: exercises.count, setsDone: completedSets)
    }
}

struct WorkoutHistoryStore {
    static let key = "workoutHistory.v1"
    static let limit = 300
    var defaults: UserDefaults = .standard

    /// Newest first.
    func all() -> [WorkoutHistoryEntry] {
        guard let data = defaults.data(forKey: Self.key),
              let entries = try? JSONDecoder().decode([WorkoutHistoryEntry].self, from: data) else { return [] }
        return entries.sorted { $0.endedAt > $1.endedAt }
    }

    @discardableResult
    func append(_ entry: WorkoutHistoryEntry) -> [WorkoutHistoryEntry] {
        var entries = all().filter { $0.id != entry.id }
        entries.append(entry)
        entries = Array(entries.sorted { $0.endedAt > $1.endedAt }.prefix(Self.limit))
        defaults.set(try? JSONEncoder().encode(entries), forKey: Self.key)
        return entries
    }

    func clear() { defaults.removeObject(forKey: Self.key) }
}

// MARK: - Exercise names

/// Firebase keys are derived from names ("panca_piana"): remember the real names seen in the plan.
enum ExerciseNameCache {
    static let key = "exerciseNames.v1"

    static func remember(_ names: [String], defaults: UserDefaults = .standard) {
        var stored = defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        for name in names {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            stored[ExerciseDetailViewModel.makeExerciseKey(from: trimmed)] = trimmed
        }
        defaults.set(stored, forKey: key)
    }

    static func names(defaults: UserDefaults = .standard) -> [String: String] {
        defaults.dictionary(forKey: key) as? [String: String] ?? [:]
    }

    /// Superset parts are stored one by one, like the exercise screen does.
    static func parts(of name: String) -> [String] {
        name.split(separator: "+").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    static func displayName(for key: String, names: [String: String]) -> String {
        if let name = names[key] { return name }
        if key.hasPrefix("exercise_") { return "Esercizio" }
        let words = key.replacingOccurrences(of: "_", with: " ")
        return words.prefix(1).uppercased() + words.dropFirst()
    }
}

// MARK: - Summary of the month

enum ProgressCalendar {
    /// Italian weeks: Monday first.
    static var standard: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "it_IT")
        calendar.firstWeekday = 2
        calendar.minimumDaysInFirstWeek = 4
        calendar.timeZone = .current
        return calendar
    }
}

struct ProgressSummary: Equatable {
    var trainingDaysThisMonth: Int
    var weekStreak: Int
    var workoutsThisMonth: Int
}

/// A day counts when a weight was saved or a workout was finished.
func trainingDays(weightDates: [Date], history: [WorkoutHistoryEntry], calendar: Calendar) -> Set<Date> {
    Set((weightDates + history.map(\.endedAt)).map { calendar.startOfDay(for: $0) })
}

func progressSummary(days: Set<Date>, history: [WorkoutHistoryEntry], now: Date, calendar: Calendar) -> ProgressSummary {
    let thisMonth = { (date: Date) in calendar.isDate(date, equalTo: now, toGranularity: .month) }
    let weeks = Set(days.compactMap { calendar.dateInterval(of: .weekOfYear, for: $0)?.start })
    var streak = 0
    if var week = calendar.dateInterval(of: .weekOfYear, for: now)?.start {
        // The current week may still be empty: the streak is alive if last week counted.
        if !weeks.contains(week), let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: week) { week = previous }
        while weeks.contains(week) {
            streak += 1
            guard let previous = calendar.date(byAdding: .weekOfYear, value: -1, to: week) else { break }
            week = previous
        }
    }
    return ProgressSummary(trainingDaysThisMonth: days.filter(thisMonth).count, weekStreak: streak,
                           workoutsThisMonth: history.filter { thisMonth($0.endedAt) }.count)
}

// MARK: - Exercises

struct TrendPoint: Equatable {
    let date: Date
    let value: Double
}

struct ExerciseTrend: Identifiable, Equatable {
    let key: String
    let name: String
    /// Heaviest weight of each saved entry (sets or single weight), oldest first.
    let points: [TrendPoint]
    var id: String { key }

    var last: TrendPoint { points[points.count - 1] }
    var record: Double { points.map(\.value).max() ?? last.value }
    var change: Double? { points.count > 1 ? last.value - points[0].value : nil }

    /// The entry that set a new best, above everything before it.
    var newRecord: (point: TrendPoint, previousBest: Double)? {
        guard let index = points.indices.last(where: { points[$0].value == record }), index > 0 else { return nil }
        let previous = points[..<index].map(\.value).max() ?? 0
        return points[index].value > previous ? (points[index], previous) : nil
    }

    static func == (left: Self, right: Self) -> Bool { left.key == right.key && left.points == right.points && left.name == right.name }
}

/// Most recently trained first.
func exerciseTrends(sessions: [String: [WorkoutWeightSession]], singles: [String: [WeightLog]],
                    names: [String: String]) -> [ExerciseTrend] {
    let keys = Set(sessions.keys).union(singles.keys)
    return keys.compactMap { key -> ExerciseTrend? in
        var points = (sessions[key] ?? []).compactMap { session in
            session.sets.map(\.weight).max().map { TrendPoint(date: session.date, value: $0) }
        }
        points += (singles[key] ?? []).map { TrendPoint(date: $0.date, value: $0.weight) }
        points = points.filter { $0.value.isFinite && $0.value > 0 }.sorted { $0.date < $1.date }
        guard !points.isEmpty else { return nil }
        return ExerciseTrend(key: key, name: ExerciseNameCache.displayName(for: key, names: names), points: points)
    }
    .sorted { $0.last.date == $1.last.date ? $0.name < $1.name : $0.last.date > $1.last.date }
}

/// New bests of the last days, newest first.
func recentRecords(_ trends: [ExerciseTrend], now: Date, days: Double = 30, limit: Int = 3) -> [ExerciseTrend] {
    let from = now.addingTimeInterval(-days * 86_400)
    return Array(trends.filter { ($0.newRecord?.point.date).map { $0 >= from } ?? false }
        .sorted { ($0.newRecord?.point.date ?? .distantPast) > ($1.newRecord?.point.date ?? .distantPast) }
        .prefix(limit))
}

// MARK: - Labels

func relativeDayLabel(_ date: Date, now: Date, calendar: Calendar) -> String {
    let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
    switch days {
    case 0: return "oggi"
    case 1: return "ieri"
    case 2...6: return "\(days) giorni fa"
    default:
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.setLocalizedDateFormatFromTemplate(calendar.isDate(date, equalTo: now, toGranularity: .year) ? "d MMM" : "d MMM yyyy")
        return formatter.string(from: date)
    }
}

func durationLabel(_ seconds: TimeInterval) -> String {
    let minutes = Int((seconds / 60).rounded())
    if minutes < 60 { return "\(max(1, minutes)) min" }
    let rest = minutes % 60
    return rest == 0 ? "\(minutes / 60) h" : "\(minutes / 60) h \(rest) min"
}
