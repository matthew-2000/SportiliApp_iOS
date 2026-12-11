import Foundation

/// Where the user is inside the card's weeks; derived only from the card's own dates.
struct WorkoutProgress: Equatable {
    let currentWeek: Int
    let totalWeeks: Int
    /// 0...1 of the whole card, for the progress bar.
    let fraction: Double
    let start: Date
    let end: Date

    init?(start: Date, weeks: Int, now: Date = Date(), calendar: Calendar = .current) {
        guard weeks > 0,
              let end = calendar.date(byAdding: .weekOfYear, value: weeks, to: start) else { return nil }
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return nil }
        let elapsed = min(max(now.timeIntervalSince(start), 0), total)
        self.currentWeek = min(max(Int(elapsed / (7 * 24 * 60 * 60)) + 1, 1), weeks)
        self.totalWeeks = weeks
        self.fraction = elapsed / total
        self.start = start
        self.end = end
    }
}

/// The day after the last one opened, in card order; the first day when nothing matches.
func nextDayID(_ ids: [String], lastOpened: String?) -> String? {
    guard let first = ids.first else { return nil }
    guard let lastOpened, let index = ids.firstIndex(of: lastOpened) else { return first }
    return ids[(index + 1) % ids.count]
}

/// Active alerts the user has not opened the Avvisi tab for yet; remembered only on this phone.
enum AlertsSeenStore {
    private static let key = "seenAlertIDs"

    static func seenIDs(_ defaults: UserDefaults = .standard) -> Set<String> {
        Set(defaults.stringArray(forKey: key) ?? [])
    }

    /// Keeps only ids still published, so the stored list cannot grow forever.
    @discardableResult
    static func markSeen(_ ids: [String], defaults: UserDefaults = .standard) -> Set<String> {
        let current = Set(ids.filter { !$0.isEmpty })
        defaults.set(Array(current), forKey: key)
        return current
    }

    static func unreadCount(_ ids: [String], seen: Set<String>) -> Int {
        ids.filter { !$0.isEmpty && !seen.contains($0) }.count
    }
}
