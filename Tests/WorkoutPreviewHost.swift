// Compiled only in the temporary simulator app, without the Firebase app delegate.
@main
struct WorkoutPreviewHost: App {
    let scenario: String

    init() {
        scenario = ProcessInfo.processInfo.arguments.first { $0.hasPrefix("--scenario=") }
            .map { String($0.dropFirst("--scenario=".count)) } ?? "01-day"
        UserDefaults.standard.set("preview", forKey: "code")
        UserDefaults.standard.removeObject(forKey: "activeWorkout.v1")
        UserDefaults.standard.removeObject(forKey: ExerciseNameCache.key)
        ExerciseNameCache.remember(["Panca piana", "Spinte con manubri", "Croci ai cavi", "Lat machine"])
    }

    var body: some Scene {
        WindowGroup {
            WorkoutPreviewRoot(scenario: scenario)
                .sportiliTheme()
                .preferredColorScheme(scenario.hasSuffix("-dark") ? .dark : .light)
        }
    }
}

private struct WorkoutPreviewRoot: View {
    let scenario: String
    @StateObject private var model = ExerciseDetailViewModel(userCode: "preview", autoObserve: false)
    @State private var editor: WeightSessionEditorContext?
    private let day = Giorno(id: "a", name: "Giorno A", gruppiMuscolari: [
        GruppoMuscolare(id: "g", nome: "Petto", esercizi: [
            Esercizio(id: "e1", name: "Panca piana", serie: "8/8/8/8", riposo: "1:30"),
            Esercizio(id: "e2", name: "Spinte con manubri", serie: "12/10/8", riposo: "1:00"),
            Esercizio(id: "e3", name: "Croci ai cavi", serie: "3x12", riposo: "1:00")
        ])
    ])

    var body: some View {
        if scenario.hasPrefix("1") {
            ProgressPreviewTabs(empty: scenario.contains("empty"), all: scenario.contains("all"))
        } else if scenario.hasPrefix("2") {
            WidgetGalleryPreview(bottom: scenario.contains("lock"))
        } else {
            workoutScreens
        }
    }

    private var workoutScreens: some View {
        NavigationStack {
            if scenario == "06-activity-content" {
                VStack(spacing: 16) {
                    TrainingLockContent(name: day.name, state: .init(completed: 1, total: 3, sets: 5))
                        .background(TrainingSurfaceStyle.hero.opacity(0.9), in: RoundedRectangle(cornerRadius: 22))
                    TrainingLockContent(name: day.name, state: .init(completed: 3, total: 3, sets: 7))
                        .background(TrainingSurfaceStyle.hero.opacity(0.9), in: RoundedRectangle(cornerRadius: 22))
                }
                .padding()
                .frame(maxHeight: .infinity, alignment: .top)
                .background(Color.gray.opacity(0.35))
                    .navigationTitle("Live Activity")
            } else {
                DayView(day: day, detailViewModel: model, imageLoaderFactory: {
                    let loader = ImageLoader()
                    loader.error = NSError(domain: "preview", code: 1)
                    return loader
                }, autoLoadImages: false)
            }
        }
        .onAppear {
            let exercises = day.gruppiMuscolari[0].esercizi
            if ["02-progress", "07-finished", "08-progress-dark", "09-other-day"].contains(scenario) {
                let checks = exercises.map { ActiveWorkout.checks("g/" + $0.id, $0.serie) }
                var workout = ActiveWorkout(scope: scenario == "09-other-day" ? "preview/0.0/b" : "preview/0.0/a",
                                            name: scenario == "09-other-day" ? "Giorno B" : day.name, exercises: checks)
                workout.toggle(checks[0])
                workout.toggle([checks[1][0]])
                if scenario == "07-finished" { checks.dropFirst().forEach { workout.checked.formUnion($0) } }
                CurrentWorkoutStore.shared.save(workout)
            } else if ["03-single", "04-sets", "05-pyramid"].contains(scenario) {
                let exercise = exercises[scenario == "05-pyramid" ? 1 : 0]
                editor = WeightSessionEditorContext(key: "preview", name: exercise.name,
                                                    reps: workoutRepetitions(from: exercise.serie))
            }
        }
        .sheet(item: $editor) { context in
            WeightSessionEditor(context: context, model: model, lastWeight: 45,
                                actions: ExerciseDetailActions(model: model), singleKey: "preview")
        }
    }
}

/// Progressi tab with weights and history relative to today, inside a copy of the app's tab bar.
private struct ProgressPreviewTabs: View {
    let empty: Bool
    let all: Bool
    @StateObject private var model: ExerciseDetailViewModel

    init(empty: Bool, all: Bool) {
        self.empty = empty
        self.all = all
        let day = 86_400.0
        let now = Date()
        func ms(_ daysAgo: Double) -> Double { ((now.timeIntervalSince1970 - daysAgo * day) * 1000).rounded(.down) }
        func session(_ id: String, _ daysAgo: Double, _ weights: [Double], reps: Int = 8) -> WorkoutWeightSession {
            WorkoutWeightSession(id: id, timestamp: ms(daysAgo), sets: weights.map { WorkoutWeightSet(reps: reps, weight: $0) })
        }
        let sessions: [String: [WorkoutWeightSession]] = empty ? [:] : [
            "panca_piana": [session("p1", 52, [40, 40, 42.5, 42.5]), session("p2", 38, [42.5, 42.5, 45, 45]),
                            session("p3", 24, [45, 45, 45, 47.5]), session("p4", 17, [45, 47.5, 47.5, 47.5]),
                            session("p5", 10, [47.5, 47.5, 50, 50]), session("p6", 3, [50, 50, 52.5, 52.5])],
            "croci_ai_cavi": [session("c1", 20, [12.5, 12.5, 12.5], reps: 12), session("c2", 6, [12.5, 15, 15], reps: 12)]
        ]
        func logs(_ values: [(Double, Double)]) -> UserExerciseData {
            UserExerciseData(weightLogs: Dictionary(uniqueKeysWithValues: values.enumerated().map { index, value in
                ("l\(index)", WeightLog(id: "l\(index)", timestamp: ms(value.0), weight: value.1))
            }))
        }
        let singles: [String: UserExerciseData] = empty ? [:] : [
            "spinte_con_manubri": logs([(45, 18), (31, 20), (17, 20), (1, 22)]),
            "lat_machine": logs([(40, 50), (12, 47.5)])
        ]
        _model = StateObject(wrappedValue: ExerciseDetailViewModel(userCode: "preview", autoObserve: false,
                                                                   initialData: singles, initialSessions: sessions))
        func entry(_ daysAgo: Double, _ name: String, _ done: Int, _ total: Int, _ sets: Int, minutes: Double) -> WorkoutHistoryEntry {
            let end = now.addingTimeInterval(-daysAgo * day)
            return WorkoutHistoryEntry(id: UUID(), owner: "preview", dayName: name, startedAt: end.addingTimeInterval(-minutes * 60),
                                       endedAt: end, exercisesDone: done, exercisesTotal: total, setsDone: sets)
        }
        let history = empty ? [] : [
            entry(1, "Giorno B · Schiena", 5, 5, 17, minutes: 58), entry(3, "Giorno A · Petto", 3, 3, 10, minutes: 47),
            entry(6, "Giorno B · Schiena", 4, 5, 13, minutes: 52), entry(8, "Giorno A · Petto", 3, 3, 10, minutes: 44),
            entry(13, "Giorno B · Schiena", 5, 5, 17, minutes: 61), entry(15, "Giorno A · Petto", 2, 3, 7, minutes: 35),
            entry(22, "Giorno A · Petto", 3, 3, 10, minutes: 49)
        ]
        WorkoutHistoryModel.shared.replaceAll(history)
    }

    var body: some View {
        TabView(selection: .constant(1)) {
            Color.clear.tag(0).tabItem { Label("Scheda", systemImage: "dumbbell.fill") }
            NavigationStack {
                if all {
                    WorkoutHistoryScreen(entries: WorkoutHistoryModel.shared.entries, calendar: ProgressCalendar.standard)
                } else {
                    ProgressTab(model: model)
                }
            }
            .tag(1).tabItem { Label("Progressi", systemImage: "chart.line.uptrend.xyaxis") }
            Color.clear.tag(2).tabItem { Label("Avvisi", systemImage: "bell.fill") }
            Color.clear.tag(3).tabItem { Label("Impostazioni", systemImage: "gearshape.fill") }
        }
    }
}

/// Home and Lock Screen widgets plus the Lock Screen Live Activities, at iPhone sizes.
private struct WidgetGalleryPreview: View {
    private let workout = WorkoutSurface(dayID: "a", name: "Giorno A · Petto", count: 6, session: "s",
                                         groups: "Petto, Tricipiti", week: "Sett. 3 di 8")
    private let progress = WorkoutSurfaceProgress(dayName: "Giorno A · Petto", done: 2, total: 6, sets: 8)
    private let finished = WorkoutSurfaceProgress(dayName: "Giorno A · Petto", done: 6, total: 6, sets: 22)
    var bottom = false

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                caption("Home · giorno scelto e senza scheda")
                HStack(spacing: 16) {
                    home(.systemSmall, workout, width: 170)
                    home(.systemSmall, nil, width: 170)
                }
                home(.systemMedium, workout, width: 356)
                caption("Home · allenamento in corso")
                HStack(spacing: 16) {
                    home(.systemSmall, workout, progress, width: 170)
                    home(.systemSmall, workout, finished, width: 170)
                }
                home(.systemMedium, workout, progress, width: 356)
                caption("Schermata bloccata · scelto e in corso")
                HStack(spacing: 12) {
                    accessory(.accessoryRectangular, width: 172)
                    accessory(.accessoryCircular, width: 76)
                    accessory(.accessoryCircular, width: 76, progress: progress)
                }
                HStack(spacing: 12) {
                    accessory(.accessoryRectangular, width: 172, progress: progress)
                    accessory(.accessoryInline, width: 170, height: 26, progress: progress)
                }
                caption("Live Activity")
                WidgetGallery.rest(deadline: Date().addingTimeInterval(75), ended: false, exercise: "Panca piana")
                    .background(TrainingSurfaceStyle.hero.opacity(0.9), in: RoundedRectangle(cornerRadius: 22))
                TrainingLockContent(name: "Giorno A · Petto", state: .init(completed: 2, total: 6, sets: 8))
                    .background(TrainingSurfaceStyle.hero.opacity(0.9), in: RoundedRectangle(cornerRadius: 22))
                Color.clear.frame(height: 1).id("gallery-bottom")
            }
            .padding(16)
        }
        .onAppear { if bottom { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo("gallery-bottom", anchor: .bottom) } } }
        }
        .background(LinearGradient(colors: [Color(red: 0.42, green: 0.36, blue: 0.52), Color(red: 0.17, green: 0.2, blue: 0.33)],
                                   startPoint: .top, endPoint: .bottom).ignoresSafeArea())
    }

    private func caption(_ text: String) -> some View {
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
    }

    private func home(_ family: WidgetFamily, _ workout: WorkoutSurface?, _ progress: WorkoutSurfaceProgress? = nil,
                      width: CGFloat) -> some View {
        WidgetGallery.home(family, workout, progress)
            .padding(16)
            .frame(width: width, height: 170)
            .background(SportiliPalette.background, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func accessory(_ family: WidgetFamily, width: CGFloat, height: CGFloat = 76,
                           progress: WorkoutSurfaceProgress? = nil) -> some View {
        WidgetGallery.home(family, workout, progress)
            .foregroundStyle(.white)
            .tint(.white)
            .frame(width: width, height: height)
            .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: family == .accessoryCircular ? 38 : 12))
    }
}
