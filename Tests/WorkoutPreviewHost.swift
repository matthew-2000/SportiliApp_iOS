// Compiled only in the temporary simulator app, without the Firebase app delegate.
@main
struct WorkoutPreviewHost: App {
    let scenario: String

    init() {
        scenario = ProcessInfo.processInfo.arguments.first { $0.hasPrefix("--scenario=") }
            .map { String($0.dropFirst("--scenario=".count)) } ?? "01-day"
        UserDefaults.standard.set("preview", forKey: "code")
        UserDefaults.standard.removeObject(forKey: "activeWorkout.v1")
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
