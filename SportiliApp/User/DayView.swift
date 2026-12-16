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
                Button(active == nil ? "Avvia allenamento" : "Termina allenamento") {
                    if workouts.value != nil { confirming = true }
                    else { workouts.save(ActiveWorkout(scope: scope, name: day.name, exercises: exercises)) }
                }
                .buttonStyle(SportiliPrimaryButtonStyle())
                .disabled(exercises.isEmpty || scope.hasPrefix("/"))
                .confirmationDialog(active == nil ? "Sostituire l’allenamento in corso?" : "Terminare l’allenamento?",
                                    isPresented: $confirming, titleVisibility: .visible) {
                    Button(active == nil ? "Sostituisci" : "Termina", role: .destructive) {
                        workouts.save(active == nil ? ActiveWorkout(scope: scope, name: day.name, exercises: exercises) : nil)
                    }
                    Button("Annulla", role: .cancel) {}
                } message: {
                    Text("Le spunte verranno azzerate. I pesi salvati restano nello storico.")
                }
                DayProgressHeader(
                    summary: daySummary,
                    done: doneCount,
                    total: exercises.count,
                    groups: day.gruppiMuscolari.map { ($0.id, $0.nome) },
                    onJump: { id in withAnimation { proxy.scrollTo(id, anchor: .top) } }
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 4, trailing: 16))

                ForEach(day.gruppiMuscolari, id: \.id) { gruppo in
                    Section(header: GruppoRow(gruppo: gruppo).id(gruppo.id)) {
                        ForEach(gruppo.esercizi, id: \.id) { esercizio in
                            let key = "\(gruppo.id)/\(esercizio.id)"
                            let checks = ActiveWorkout.checks(key, esercizio.serie)
                            let done = active?.complete(checks) == true
                            NavigationLink(
                                destination: EsercizioView(
                                    giornoId: day.id,
                                    gruppoId: gruppo.id,
                                    esercizioId: esercizio.id,
                                    esercizio: esercizio,
                                    viewModel: progressModel,
                                    imageLoader: imageLoaderFactory(),
                                    autoLoadImage: autoLoadImages
                                )
                            ) {
                                EsercizioRow(esercizio: esercizio, imageLoaderFactory: imageLoaderFactory, autoLoadImages: autoLoadImages)
                                    .padding(10)
                                    .background(SportiliPalette.surface)
                                    .clipShape(RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous)
                                            .stroke(done ? SportiliPalette.onSuccessContainer.opacity(0.5) : SportiliPalette.surfaceMuted,
                                                    lineWidth: done ? 1.5 : 1)
                                    )
                                    .overlay(alignment: .topTrailing) {
                                        if done {
                                            Image(systemName: "checkmark.circle.fill")
                                                .font(.system(size: 20))
                                                .foregroundStyle(SportiliPalette.onSuccessContainer)
                                                .padding(8)
                                                .accessibilityLabel("Esercizio completato")
                                        }
                                    }
                            }
                            .accessibilityIdentifier("exercise-\(day.id)-\(gruppo.id)-\(esercizio.id)")
                            .listRowSeparator(.hidden)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 5, leading: 16, bottom: 5, trailing: 16))
                            if let active {
                                WorkoutChecks(workout: active, name: esercizio.name, checks: checks,
                                              hasSets: checks != [key]) { keys in
                                    workouts.toggle(keys, session: active.id, exercises: exercises)
                                }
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
        .onAppear {
            WorkoutSurface.save(id: day.id, name: day.name, count: day.gruppiMuscolari.reduce(0) { $0 + $1.esercizi.count },
                               groups: day.gruppiMuscolari.map(\.nome).joined(separator: ", "))
        }
        .navigationTitle(Text("\(day.name)"))
        .navigationBarTitleDisplayMode(.large)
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

private struct WorkoutChecks: View {
    let workout: ActiveWorkout
    let name: String
    let checks: [String]
    let hasSets: Bool
    let toggle: ([String]) -> Void

    private func check(_ label: String, _ keys: [String]) -> some View {
        let selected = workout.complete(keys)
        return Button { toggle(keys) } label: {
            Label(label, systemImage: selected ? "checkmark.circle.fill" : "circle")
                .frame(minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("\(name), \(label)")
        .accessibilityValue(selected ? "Completato" : "Da completare")
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 16) {
                check("Esercizio", checks)
                if hasSets {
                    ForEach(checks.indices, id: \.self) { index in
                        check("Serie \(index + 1)", [checks[index]])
                    }
                }
            }
        }
    }
}

private struct DayProgressHeader: View {
    let summary: String
    let done: Int
    let total: Int
    let groups: [(id: String, name: String)]
    let onJump: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(summary)
                .font(SportiliTypography.bodySmall)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
            if total > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(done) di \(total) esercizi completati")
                        .font(SportiliTypography.label)
                    ProgressView(value: Double(done), total: Double(total))
                        .tint(SportiliPalette.brandAccent)
                }
                .accessibilityElement(children: .combine)
            }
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
