
// Appended to the temporary copy of SportiliWidgets.swift by run_exercise_previews.py:
// builds the private widget views inside the phone preview app.
enum WidgetGallery {
    static func home(_ family: WidgetFamily, _ workout: WorkoutSurface?, _ progress: WorkoutSurfaceProgress? = nil) -> AnyView {
        AnyView(PhoneWorkoutWidgetView(family: family, workout: workout, progress: progress))
    }
    static func rest(deadline: Date, ended: Bool, exercise: String?) -> AnyView {
        AnyView(RestLockScreenView(deadline: deadline, ended: ended, exerciseName: exercise))
    }
}
