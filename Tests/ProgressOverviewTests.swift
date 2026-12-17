// Progressi tab rules: summary, streak, trends, records, local history.
do {
    var calendar = ProgressCalendar.standard
    calendar.timeZone = TimeZone(identifier: "Europe/Rome")!
    func day(_ text: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: text)!
    }
    let now = day("2026-12-17 20:00") // Thursday

    // Streak: this week empty, last two weeks trained -> 2; a gap stops it.
    let days = trainingDays(weightDates: [day("2026-12-09 18:00"), day("2026-12-09 19:00"), day("2026-12-01 18:00"),
                                          day("2026-11-17 18:00")], history: [], calendar: calendar)
    precondition(days.count == 3)
    var summary = progressSummary(days: days, history: [], now: now, calendar: calendar)
    precondition(summary.weekStreak == 2 && summary.trainingDaysThisMonth == 2 && summary.workoutsThisMonth == 0)
    let monday = day("2026-12-14 07:00")
    summary = progressSummary(days: days.union([calendar.startOfDay(for: monday)]), history: [], now: now, calendar: calendar)
    precondition(summary.weekStreak == 3 && summary.trainingDaysThisMonth == 3)
    precondition(progressSummary(days: [], history: [], now: now, calendar: calendar).weekStreak == 0)

    // History entry only when something was ticked; owner from the scope.
    let checks = ActiveWorkout.checks("g/e", "8/8")
    var workout = ActiveWorkout(scope: "ABC123/1790000000.0/day", name: "Giorno A", exercises: [checks, ["g/f"]])
    workout.startedAt = day("2026-12-17 18:00")
    precondition(workout.owner == "ABC123")
    precondition(workout.historyEntry(endedAt: now) == nil)
    workout.toggle(checks)
    let entry = workout.historyEntry(endedAt: now)!
    precondition(entry.exercisesDone == 1 && entry.exercisesTotal == 2 && entry.setsDone == 2 && !entry.isComplete)
    precondition(entry.duration == 2 * 3600 && durationLabel(entry.duration!) == "2 h" && durationLabel(47 * 60) == "47 min")
    summary = progressSummary(days: trainingDays(weightDates: [], history: [entry], calendar: calendar),
                              history: [entry], now: now, calendar: calendar)
    precondition(summary.workoutsThisMonth == 1 && summary.trainingDaysThisMonth == 1 && summary.weekStreak == 1)

    // Old saved sessions have no startedAt and still decode.
    let legacy = #"{"scope":"A/0/d","name":"X","exercises":[["a"]],"id":"\#(UUID().uuidString)","checked":["a"]}"#
    let decoded = try! JSONDecoder().decode(ActiveWorkout.self, from: Data(legacy.utf8))
    precondition(decoded.startedAt == nil && decoded.historyEntry(endedAt: now)?.duration == nil)

    // Store: newest first, no duplicates, capped.
    let defaults = UserDefaults(suiteName: "progress-tests-\(UUID().uuidString)")!
    let store = WorkoutHistoryStore(defaults: defaults)
    store.append(entry)
    var older = entry; older.id = UUID(); older.endedAt = day("2026-12-01 10:00")
    store.append(older)
    store.append(entry)
    precondition(store.all().map(\.id) == [entry.id, older.id])
    for index in 0..<(WorkoutHistoryStore.limit + 5) {
        var extra = entry; extra.id = UUID(); extra.endedAt = day("2025-01-01 10:00").addingTimeInterval(Double(index))
        store.append(extra)
    }
    precondition(store.all().count == WorkoutHistoryStore.limit && store.all().first?.id == entry.id)

    // Trends: sessions and singles under one key, names from the plan, records.
    func ms(_ date: Date) -> Double { (date.timeIntervalSince1970 * 1000).rounded(.down) }
    let sessions = ["panca_piana": [
        WorkoutWeightSession(id: "a", timestamp: ms(day("2026-11-01 18:00")), sets: [WorkoutWeightSet(reps: 8, weight: 40), WorkoutWeightSet(reps: 8, weight: 45)]),
        WorkoutWeightSession(id: "b", timestamp: ms(day("2026-12-15 18:00")), sets: [WorkoutWeightSet(reps: 8, weight: 50)])
    ]]
    let singles = ["panca_piana": [WeightLog(id: "s", timestamp: ms(day("2026-11-20 18:00")), weight: 47.5)],
                   "lat_machine": [WeightLog(id: "l1", timestamp: ms(day("2026-10-01 18:00")), weight: 50),
                                   WeightLog(id: "l2", timestamp: ms(day("2026-12-16 18:00")), weight: 45)],
                   "exercise_u_0011": [WeightLog(id: "u", timestamp: 1_700_000_000, weight: 10)]]
    let defaultsNames = UserDefaults(suiteName: "progress-names-\(UUID().uuidString)")!
    ExerciseNameCache.remember(ExerciseNameCache.parts(of: "Panca piana + Croci"), defaults: defaultsNames)
    let names = ExerciseNameCache.names(defaults: defaultsNames)
    precondition(names["panca_piana"] == "Panca piana" && names["croci"] == "Croci")
    let trends = exerciseTrends(sessions: sessions, singles: singles, names: names)
    precondition(trends.map(\.key) == ["lat_machine", "panca_piana", "exercise_u_0011"])
    precondition(trends[0].name == "Lat machine" && trends[1].name == "Panca piana" && trends[2].name == "Esercizio")
    let panca = trends[1]
    precondition(panca.points.map(\.value) == [45, 47.5, 50] && panca.change == 5 && panca.record == 50)
    precondition(panca.newRecord?.previousBest == 47.5 && trends[0].newRecord == nil && trends[2].newRecord == nil)
    precondition(recentRecords(trends, now: now).map(\.key) == ["panca_piana"])
    precondition(recentRecords(trends, now: day("2027-03-01 10:00")).isEmpty)

    precondition(relativeDayLabel(day("2026-12-17 07:00"), now: now, calendar: calendar) == "oggi")
    precondition(relativeDayLabel(day("2026-12-16 23:00"), now: now, calendar: calendar) == "ieri")
    precondition(relativeDayLabel(day("2026-12-14 10:00"), now: now, calendar: calendar) == "3 giorni fa")
    print("PASS: progress summary, streak, local workout history, trends, records and labels")
}
