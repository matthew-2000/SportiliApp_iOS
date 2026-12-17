//
//  DayView.swift
//  SportiliApp
//
//  Created by Matteo Ercolino on 02/06/24.
//

import SwiftUI

struct DayView: View {
    @State var day: Giorno
    var imageLoaderFactory: () -> ImageLoader = { ImageLoader() }
    var autoLoadImages: Bool = true
    @ObservedObject private var workouts = CurrentWorkoutStore.shared
    @State private var confirming = false
    @State private var opened: OpenedExercise?
    private let scope: String
    @StateObject private var progressModel: ExerciseDetailViewModel

    init(
        day: Giorno,
        plan: Date? = nil,
        detailViewModel: ExerciseDetailViewModel? = nil,
        imageLoaderFactory: @escaping () -> ImageLoader = { ImageLoader() },
        autoLoadImages: Bool = true
    ) {
        _day = State(initialValue: day)
        self.imageLoaderFactory = imageLoaderFactory
        self.autoLoadImages = autoLoadImages
        let code = UserDefaults.standard.string(forKey: "code") ?? ""
        scope = "\(code)/\(plan?.timeIntervalSince1970 ?? 0)/\(day.id)"
        _progressModel = StateObject(wrappedValue: detailViewModel ?? ExerciseDetailViewModel(userCode: code))
    }

    var body: some View {
        let exercises = day.gruppiMuscolari.flatMap { group in
            group.esercizi.map { ActiveWorkout.checks("\(group.id)/\($0.id)", $0.serie) }
        }
        let active = workouts.value?.scope == scope ? workouts.value : nil
        let doneCount = exercises.filter { active?.complete($0) == true }.count

        ScrollViewReader { proxy in
            List {
                DayProgressHeader(
                    summary: daySummary,
                    groups: day.gruppiMuscolari.map { ($0.id, $0.nome) },
                    onJump: { id in withAnimation { proxy.scrollTo(id, anchor: .top) } }
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 16))

                if active == nil {
                    WorkoutStartCard(
                        exercises: exercises.count,
                        otherWorkout: workouts.value?.name,
                        onStart: {
                            if workouts.value != nil { confirming = true }
                            else { withAnimation { start(exercises) } }
                        }
                    )
                    .disabled(exercises.isEmpty || scope.hasPrefix("/"))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
                }

                ForEach(day.gruppiMuscolari, id: \.id) { gruppo in
                    Section(header: GruppoRow(gruppo: gruppo).id(gruppo.id)) {
                        ForEach(gruppo.esercizi, id: \.id) { esercizio in
                            let key = "\(gruppo.id)/\(esercizio.id)"
                            let checks = ActiveWorkout.checks(key, esercizio.serie)
                            let done = active?.complete(checks) == true
                            // A button, not a NavigationLink: the List chevron would sit outside the card
                            // and break the alignment with the set tracker below it.
                            Button { opened = OpenedExercise(groupID: gruppo.id, exercise: esercizio) } label: {
                                HStack(spacing: SportiliSpacing.compact) {
                                    EsercizioRow(esercizio: esercizio, imageLoaderFactory: imageLoaderFactory, autoLoadImages: autoLoadImages)
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(SportiliPalette.onSurfaceMuted.opacity(0.6))
                                        .accessibilityHidden(true)
                                }
                                .padding(10)
                                .background(SportiliPalette.surface)
                                .clipShape(CardPart(edges: active == nil ? .whole : .top))
                                .overlay(CardPart(edges: active == nil ? .whole : .top, closed: false)
                                    .stroke(done ? SportiliPalette.onSuccessContainer.opacity(0.5) : SportiliPalette.surfaceMuted,
                                            lineWidth: done ? 1.5 : 1))
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Apre il dettaglio dell’esercizio")
                            .accessibilityIdentifier("exercise-\(day.id)-\(gruppo.id)-\(esercizio.id)")
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: active == nil ? 5 : 0, trailing: 16))
                            if let active {
                                WorkoutChecks(workout: active, name: esercizio.name, checks: checks,
                                              reps: workoutRepetitions(from: esercizio.serie), hasSets: checks != [key],
                                              done: done) { keys in
                                    withAnimation(.easeOut(duration: 0.15)) {
                                        workouts.toggle(keys, session: active.id, exercises: exercises)
                                    }
                                }
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 5, trailing: 16))
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(SportiliPalette.background)
        }
        .background(SportiliPalette.background)
        .navigationDestination(isPresented: Binding(get: { opened != nil }, set: { if !$0 { opened = nil } })) {
            if let opened {
                EsercizioView(
                    giornoId: day.id,
                    gruppoId: opened.groupID,
                    esercizioId: opened.exercise.id,
                    esercizio: opened.exercise,
                    viewModel: progressModel,
                    imageLoader: imageLoaderFactory(),
                    autoLoadImage: autoLoadImages
                )
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let active {
                ActiveWorkoutBar(done: doneCount, total: exercises.count, sets: active.completedSets) {
                    confirming = true
                }
            }
        }
        .confirmationDialog(active == nil ? "Sostituire l’allenamento in corso?" : "Terminare l’allenamento?",
                            isPresented: $confirming, titleVisibility: .visible) {
            Button(active == nil ? "Inizia questo allenamento" : "Termina allenamento", role: .destructive) {
                withAnimation {
                    workouts.finish(next: active == nil ? ActiveWorkout(scope: scope, name: day.name, exercises: exercises) : nil)
                }
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text(active == nil
                 ? "L’allenamento in corso (\(workouts.value?.name ?? "")) verrà chiuso. I pesi salvati restano nello storico."
                 : active?.checked.isEmpty == true
                    ? "Non hai spuntato nessuna serie: l’allenamento non verrà salvato."
                    : "Lo ritrovi nello storico della tab Progressi. I pesi salvati restano dove sono.")
        }
        .onAppear {
            WorkoutSurface.save(id: day.id, name: day.name, count: day.gruppiMuscolari.reduce(0) { $0 + $1.esercizi.count },
                               groups: day.gruppiMuscolari.map(\.nome).joined(separator: ", "))
        }
        .navigationTitle(Text("\(day.name)"))
        .navigationBarTitleDisplayMode(.large)
    }

    private func start(_ exercises: [[String]]) {
        workouts.save(ActiveWorkout(scope: scope, name: day.name, exercises: exercises))
    }

    private var daySummary: String {
        let groups = day.gruppiMuscolari.count
        let exercises = day.gruppiMuscolari.reduce(0) { $0 + $1.esercizi.count }
        return "\(groups == 1 ? "1 gruppo" : "\(groups) gruppi") · \(exercises == 1 ? "1 esercizio" : "\(exercises) esercizi")"
    }
}

/// True when any part of the exercise has a weight session or a single weight dated today.
func isExerciseLoggedToday(
    names: [String],
    sessions: (String) -> [WorkoutWeightSession],
    singles: (String) -> [WeightLog],
    now: Date = Date(),
    calendar: Calendar = .current
) -> Bool {
    names.contains { name in
        sessions(name).contains { calendar.isDate($0.date, inSameDayAs: now) }
            || singles(name).contains { calendar.isDate($0.date, inSameDayAs: now) }
    }
}

// MARK: - Allenamento in corso

private struct OpenedExercise {
    let groupID: String
    let exercise: Esercizio
}

/// One card drawn as two list rows: the exercise on top, the set tracker below.
struct CardPart: Shape {
    enum Edges { case whole, top, bottom }
    var edges: Edges
    /// false leaves the shared edge open, so the outline of the two halves reads as one card.
    var closed = true
    var radius: CGFloat = SportiliShape.container

    func path(in rect: CGRect) -> Path {
        let top = edges != .bottom ? radius : 0
        let bottom = edges != .top ? radius : 0
        var path = Path()
        switch (edges, closed) {
        case (.top, false):
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + top))
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + top, y: rect.minY), radius: top)
            path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + top), radius: top)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        case (.bottom, false):
            path.move(to: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY - bottom))
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX + bottom, y: rect.maxY), radius: bottom)
            path.addLine(to: CGPoint(x: rect.maxX - bottom, y: rect.maxY))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX, y: rect.maxY - bottom), radius: bottom)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        default:
            path.move(to: CGPoint(x: rect.minX + top, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.minY), tangent2End: CGPoint(x: rect.maxX, y: rect.minY + top), radius: top)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - bottom))
            path.addArc(tangent1End: CGPoint(x: rect.maxX, y: rect.maxY), tangent2End: CGPoint(x: rect.maxX - bottom, y: rect.maxY), radius: bottom)
            path.addLine(to: CGPoint(x: rect.minX + bottom, y: rect.maxY))
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.maxY), tangent2End: CGPoint(x: rect.minX, y: rect.maxY - bottom), radius: bottom)
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + top))
            path.addArc(tangent1End: CGPoint(x: rect.minX, y: rect.minY), tangent2End: CGPoint(x: rect.minX + top, y: rect.minY), radius: top)
            path.closeSubpath()
        }
        return path
    }
}

/// Dark card like the Home "next workout" one: starts the session for this day.
private struct WorkoutStartCard: View {
    let exercises: Int
    /// Name of a session already running on another day, if any.
    let otherWorkout: String?
    let onStart: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Pronto ad allenarti?")
                    .font(SportiliTypography.titleLarge)
                    .foregroundStyle(SportiliPalette.onHeroSurface)
                Text(otherWorkout.map { "Hai già un allenamento in corso: \($0)." }
                     ?? "Avvia l’allenamento e spunta le serie man mano che le completi.")
                    .font(SportiliTypography.bodySmall)
                    .foregroundStyle(SportiliPalette.onHeroMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(action: onStart) {
                HStack(spacing: SportiliSpacing.small) {
                    Image(systemName: "play.fill").accessibilityHidden(true)
                    Text(otherWorkout == nil ? "Inizia allenamento" : "Inizia questo allenamento")
                        .font(SportiliTypography.title)
                }
                .foregroundStyle(SportiliPalette.onBrandAccent)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(SportiliPalette.brandAccent.opacity(isEnabled ? 1 : 0.45), in: Capsule())
            }
            .buttonStyle(.borderless)
            .accessibilityHint("\(exercises) esercizi da completare")
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SportiliPalette.heroSurface, in: RoundedRectangle(cornerRadius: SportiliShape.sheet, style: .continuous))
    }
}

/// Fixed bar while the session runs, like the action bar of the exercise screen.
private struct ActiveWorkoutBar: View {
    let done: Int
    let total: Int
    let sets: Int
    let onEnd: () -> Void

    private var finished: Bool { total > 0 && done == total }

    var body: some View {
        HStack(spacing: SportiliSpacing.small) {
            ZStack {
                Circle().stroke(SportiliPalette.surfaceMuted, lineWidth: 5)
                Circle()
                    .trim(from: 0, to: total == 0 ? 0 : CGFloat(done) / CGFloat(total))
                    .stroke(finished ? SportiliPalette.onSuccessContainer : SportiliPalette.brandAccent,
                            style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                if finished {
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(SportiliPalette.onSuccessContainer)
                } else {
                    Text("\(done)/\(total)")
                        .font(SportiliTypography.labelSmall.monospacedDigit())
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(finished ? "Allenamento completato" : "Allenamento in corso")
                    .font(SportiliTypography.label)
                Text("\(done) di \(total) esercizi · \(sets == 1 ? "1 serie" : "\(sets) serie")")
                    .font(SportiliTypography.metadata)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)

            Button(finished ? "Concludi" : "Termina", action: onEnd)
                .font(SportiliTypography.label)
                .foregroundStyle(finished ? SportiliPalette.onPrimary : SportiliPalette.primary)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(finished ? SportiliPalette.primary : SportiliPalette.surfaceMuted, in: Capsule())
                .buttonStyle(.plain)
                .accessibilityHint("Chiude l’allenamento e azzera le spunte")
        }
        .padding(.horizontal, SportiliSpacing.standard)
        .padding(.vertical, 10)
        .background(.bar)
    }
}

/// Lower half of the exercise card: one round toggle per prescribed set, or one for the whole exercise.
private struct WorkoutChecks: View {
    let workout: ActiveWorkout
    let name: String
    let checks: [String]
    let reps: [Int]
    let hasSets: Bool
    let done: Bool
    let toggle: ([String]) -> Void

    var body: some View {
        HStack(spacing: SportiliSpacing.small) {
            if hasSets {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(checks.indices, id: \.self) { index in
                            setToggle(index)
                        }
                    }
                }
                .frame(height: 44)
                allToggle
            } else {
                Text(done ? "Esercizio completato" : "Segna quando hai finito")
                    .font(SportiliTypography.bodySmall)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                allToggle
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SportiliPalette.surface)
        .overlay(alignment: .top) {
            Rectangle().fill(SportiliPalette.surfaceMuted).frame(height: 1).padding(.horizontal, 10)
        }
        .clipShape(CardPart(edges: .bottom))
        .overlay(CardPart(edges: .bottom, closed: false)
            .stroke(done ? SportiliPalette.onSuccessContainer.opacity(0.5) : SportiliPalette.surfaceMuted,
                    lineWidth: done ? 1.5 : 1))
    }

    private func setToggle(_ index: Int) -> some View {
        let selected = workout.complete([checks[index]])
        return Button { toggle([checks[index]]) } label: {
            ZStack {
                Circle().fill(selected ? SportiliPalette.brandAccent : SportiliPalette.background)
                Circle().strokeBorder(selected ? Color.clear : SportiliPalette.outline.opacity(0.5), lineWidth: 1.5)
                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(SportiliPalette.onBrandAccent)
                } else {
                    Text(reps.indices.contains(index) ? "\(reps[index])" : "\(index + 1)")
                        .font(SportiliTypography.label.monospacedDigit())
                        .foregroundStyle(SportiliPalette.onSurface)
                }
            }
            .frame(width: 44, height: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("\(name), serie \(index + 1)" + (reps.indices.contains(index) ? ", \(reps[index]) ripetizioni" : ""))
        .accessibilityValue(selected ? "Completata" : "Da completare")
    }

    private var allToggle: some View {
        Button { toggle(checks) } label: {
            HStack(spacing: 6) {
                Image(systemName: done ? "checkmark.circle.fill" : "checkmark.circle")
                Text(done ? "Fatto" : (hasSets ? "Tutte" : "Fatto"))
            }
            .font(SportiliTypography.labelSmall)
            .foregroundStyle(done ? SportiliPalette.onSuccessContainer : SportiliPalette.primary)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .background(done ? SportiliPalette.successContainer : SportiliPalette.surfaceMuted, in: Capsule())
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .fixedSize()
        .accessibilityLabel(hasSets ? "\(name), tutte le serie" : name)
        .accessibilityValue(done ? "Completato" : "Da completare")
    }
}

private struct DayProgressHeader: View {
    let summary: String
    let groups: [(id: String, name: String)]
    let onJump: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(summary)
                .font(SportiliTypography.bodySmall)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
            if groups.count > 1 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(groups, id: \.id) { group in
                            Button { onJump(group.id) } label: {
                                Text(group.name)
                                    .font(SportiliTypography.labelSmall)
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 36)
                                    .background(SportiliPalette.surfaceMuted, in: Capsule())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Vai al gruppo")
                        }
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

struct GruppoRow: View {
    var gruppo: GruppoMuscolare
    
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: SportiliSpacing.compact) {
            Text(gruppo.nome)
                .font(SportiliTypography.title)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(gruppo.esercizi.count == 1 ? "1 esercizio" : "\(gruppo.esercizi.count) esercizi")
                .font(SportiliTypography.metadata)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct EsercizioRow: View {

    var esercizio: Esercizio
    var imageLoaderFactory: () -> ImageLoader = { ImageLoader() }
    var autoLoadImages: Bool = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private struct IdentifiableImage: Identifiable {
        let id = UUID()
        let image: UIImage
    }

    @State private var selectedImage: IdentifiableImage?

    private var exerciseParts: [String] {
        exerciseNameParts(from: esercizio.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if exerciseParts.count > 1 {
                Label("Superset · \(exerciseParts.count) parti", systemImage: "link")
                    .font(SportiliTypography.label)
                    .foregroundStyle(SportiliPalette.primary)
                InfoSection(esercizio: esercizio)
                SupersetLinkedRows(names: exerciseParts, imageLoaderFactory: imageLoaderFactory, autoLoadImages: autoLoadImages) { image in
                    selectedImage = IdentifiableImage(image: image)
                }
            } else {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: SportiliSpacing.small) {
                        singleTitle
                        thumbnail
                    }
                } else {
                    HStack(alignment: .center, spacing: SportiliSpacing.small) {
                        thumbnail
                        singleTitle
                    }
                }
            }
        }
        .fullScreenCover(item: $selectedImage) { selected in
            FullScreenImageView(image: selected.image)
        }
    }

    private var singleTitle: some View {
        VStack(alignment: .leading, spacing: SportiliSpacing.compact) {
            Text(esercizio.name)
                .font(SportiliTypography.title)
                .fixedSize(horizontal: false, vertical: true)
            InfoSection(esercizio: esercizio)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var thumbnail: some View {
        ExerciseThumbnailView(name: exerciseParts.first ?? "", size: dynamicTypeSize.isAccessibilitySize ? 72 : 56,
            imageLoader: imageLoaderFactory(), autoLoadImage: autoLoadImages) { image in
            selectedImage = IdentifiableImage(image: image)
        }
    }

}

// MARK: - Componenti private

private struct SupersetLinkedRows: View {
    let names: [String]
    let imageLoaderFactory: () -> ImageLoader
    let autoLoadImages: Bool
    let onImageTap: (UIImage) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            RoundedRectangle(cornerRadius: 2)
                .fill(SportiliPalette.brandAccent)
                .frame(width: 3)
                .padding(.vertical, 12)
                .frame(maxHeight: .infinity)

            VStack(spacing: 0) {
                ForEach(Array(names.enumerated()), id: \.offset) { index, name in
                    SupersetItemRow(name: name, index: index, count: names.count, imageLoaderFactory: imageLoaderFactory, autoLoadImages: autoLoadImages, onImageTap: onImageTap)

                    if index < names.count - 1 {
                        SupersetConnector()
                    }
                }
            }
            .background(SportiliPalette.background)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct SupersetItemRow: View {
    let name: String
    let index: Int
    let count: Int
    let imageLoaderFactory: () -> ImageLoader
    let autoLoadImages: Bool
    let onImageTap: (UIImage) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var displayName: String {
        let fallback = trimmedName.isEmpty ? name : trimmedName
        return fallback.isEmpty ? "-" : fallback
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: SportiliSpacing.small) {
                    partLabel
                    partThumbnail
                }
            } else {
                HStack(alignment: .center, spacing: SportiliSpacing.small) {
                    partThumbnail
                    partLabel
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
    private var partLabel: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Parte \(index + 1) di \(count)")
                .font(SportiliTypography.labelSmall)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
            Text(displayName)
                .font(SportiliTypography.label)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var partThumbnail: some View {
        ExerciseThumbnailView(name: trimmedName, size: 44, imageLoader: imageLoaderFactory(),
            autoLoadImage: autoLoadImages, onImageTap: onImageTap)
    }

}

private struct SupersetConnector: View {
    var body: some View {
        ZStack {
            Rectangle()
                .fill(SportiliPalette.surfaceMuted)
                .frame(height: 1)
                .frame(maxWidth: .infinity)

            Image(systemName: "plus")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(SportiliPalette.primary)
                .padding(.vertical, 4)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity)
    }
}

/// Sets and rest as chips, as on the home and exercise screens.
private struct InfoSection: View {
    let esercizio: Esercizio

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) { chips }
            VStack(alignment: .leading, spacing: 6) { chips }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var chips: some View {
        if !esercizio.serie.isEmpty {
            Text(esercizio.serie)
                .font(SportiliTypography.labelSmall)
                .foregroundStyle(SportiliPalette.onWarningContainer)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(SportiliPalette.warningContainer, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .fixedSize(horizontal: false, vertical: true)
        }
        if let riposo = esercizio.riposo, !riposo.isEmpty {
            Text("Recupero \(riposo)")
                .font(SportiliTypography.labelSmall)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(SportiliPalette.surfaceMuted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

private struct ExerciseThumbnailView: View {
    let name: String
    let size: CGFloat
    let onImageTap: (UIImage) -> Void

    @StateObject private var imageLoader: ImageLoader
    let autoLoadImage: Bool

    init(name: String, size: CGFloat, imageLoader: ImageLoader = ImageLoader(),
         autoLoadImage: Bool = true, onImageTap: @escaping (UIImage) -> Void) {
        self.name = name
        self.size = size
        self.autoLoadImage = autoLoadImage
        self.onImageTap = onImageTap
        _imageLoader = StateObject(wrappedValue: imageLoader)
    }
    @State private var lastRequestedName: String = ""

    var body: some View {
        Group {
            if let image = imageLoader.image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: size, height: size)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onTapGesture {
                        onImageTap(image)
                    }
                    .accessibilityLabel("Apri immagine di \(name) a schermo intero")
                    .accessibilityAddTraits(.isButton)
            } else if imageLoader.error != nil || (autoLoadImage && PreviewContext.isPreview) {
                PlaceholderThumbnail()
                    .frame(width: size, height: size)
            } else {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(SportiliPalette.surfaceMuted)
                    ProgressView()
                        .tint(SportiliPalette.primary)
                }
                .frame(width: size, height: size)
            }
        }
        .onAppear {
            loadImageIfNeeded()
        }
        .onChange(of: name) { _ in
            loadImageIfNeeded()
        }
    }

    private func loadImageIfNeeded() {
        guard autoLoadImage, !PreviewContext.isPreview else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return }

        if trimmedName != lastRequestedName {
            lastRequestedName = trimmedName
            let storagePath = "https://firebasestorage.googleapis.com/v0/b/sportiliapp.appspot.com/o/\(trimmedName).png"
            imageLoader.loadImage(from: storagePath)
        }
    }
}

private struct PlaceholderThumbnail: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(SportiliPalette.surfaceMuted)
            .overlay(
                Image(systemName: "photo")
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
            )
            .accessibilityLabel("Immagine non disponibile")
    }
}

private func exerciseNameParts(from name: String) -> [String] {
    let components = name
        .split(separator: "+")
        .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        .filter { !$0.isEmpty }

    if !components.isEmpty {
        return components
    }

    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    return trimmed.isEmpty ? [] : [trimmed]
}

#Preview("Day View") {
    NavigationStack {
        DayView(day: PreviewData.giorno)
    }
}

#Preview("Gruppo Row") {
    GruppoRow(gruppo: PreviewData.gruppo)
        .padding()
}

#Preview("Esercizio Row") {
    EsercizioRow(esercizio: PreviewData.singleExercise)
        .padding()
}
