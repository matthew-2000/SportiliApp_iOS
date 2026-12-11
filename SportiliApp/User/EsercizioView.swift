//
//  EsercizioView.swift
//  SportiliApp
//
//  Created by Matteo Ercolino on 02/06/24.
//

import SwiftUI
import UIKit
import SwiftToast
import Charts

// MARK: - Models (UI)

struct UniformLog: Identifiable {
    let id: Int
    let index: Int
    let date: Date
    let weight: Double
}

enum WeightDialogMode: Equatable {
    case hidden
    case create
    case edit(WeightLog)
}

private struct WeightDeletionContext: Identifiable {
    let id = UUID()
    let record: WeightLog
    let exerciseKey: String
}

private struct ErrorAlert: Identifiable {
    let id = UUID()
    let message: String
}

// Feature-local callbacks; production delegates to the existing model.
struct ExerciseDetailActions {
    var addWeight: (String, Double, @escaping (Result<WeightLog, ExerciseDataError>) -> Void) -> Void
    var updateWeight: (String, String, Double, @escaping (Result<WeightLog, ExerciseDataError>) -> Void) -> Void
    var updateNote: (String, String?, @escaping (Result<Void, ExerciseDataError>) -> Void) -> Void
}

extension ExerciseDetailActions {
    init(model: ExerciseDetailViewModel) {
        addWeight = { model.addWeightEntry(for: $0, weight: $1, completion: $2) }
        updateWeight = { model.updateWeightEntry(for: $0, entryId: $1, weight: $2, completion: $3) }
        updateNote = { model.updateUserNote(for: $0, note: $1, completion: $2) }
    }
}

// Decimal input accepts either separator, never non-finite or scientific notation.
func parsedWeightInput(_ input: String) -> Double? {
    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard value.range(of: "^[0-9]+([.,][0-9]+)?$", options: .regularExpression) != nil,
          let weight = Double(value.replacingOccurrences(of: ",", with: ".")),
          weight.isFinite, weight > 0 else { return nil }
    return weight
}

// MARK: - Main View

struct EsercizioView: View {

    var giornoId: String
    var gruppoId: String
    var esercizioId: String
    var esercizio: Esercizio

    @State private var selectedPartIndex = 0

    // Peso
    @State private var weightDialogMode: WeightDialogMode = .hidden
    @State private var weightInput: String = ""
    @State private var dialogExerciseKey: String
    @State private var isWeightSaving = false
    @State private var weightError: String?
    @State private var sessionEditor: WeightSessionEditorContext?

    // Note
    @State private var noteInput: String
    @State private var lastSyncedNote: String
    @State private var lastSyncedNoteKey: String
    @State private var showNotesSheet = false
    @State private var isNotesSaving = false
    @State private var noteError: String?

    // UI
    @State private var showTimerSheet = false
    @State private var showFullScreenImage = false
    @State private var isToastPresented = false
    @State private var toastMessage = ""
    @State private var toastColor: Color = .green
    @State private var errorAlert: ErrorAlert?
    @State private var deletionContext: WeightDeletionContext?

    @StateObject private var imageLoader: ImageLoader
    @StateObject private var viewModel: ExerciseDetailViewModel
    private let autoLoadImage: Bool
    private let actions: ExerciseDetailActions

    init(
        giornoId: String,
        gruppoId: String,
        esercizioId: String,
        esercizio: Esercizio,
        userCode: String? = nil,
        viewModel: ExerciseDetailViewModel? = nil,
        imageLoader: ImageLoader = ImageLoader(),
        autoLoadImage: Bool = true,
        actions: ExerciseDetailActions? = nil
    ) {
        self.giornoId = giornoId
        self.gruppoId = gruppoId
        self.esercizioId = esercizioId
        self.esercizio = esercizio
        self.autoLoadImage = autoLoadImage

        let resolvedCode = userCode ?? UserDefaults.standard.string(forKey: "code") ?? ""
        let resolvedViewModel = viewModel ?? ExerciseDetailViewModel(userCode: resolvedCode)
        self.actions = actions ?? ExerciseDetailActions(model: resolvedViewModel)
        _viewModel = StateObject(wrappedValue: resolvedViewModel)
        _imageLoader = StateObject(wrappedValue: imageLoader)

        let initialPartName = EsercizioView.primaryExerciseName(from: esercizio.name)
        let initialKey = resolvedViewModel.exerciseKey(from: initialPartName)
        _dialogExerciseKey = State(initialValue: initialKey)

        let initialNote = resolvedViewModel.data(for: initialKey)?.noteUtente ?? ""
        _noteInput = State(initialValue: initialNote)
        _lastSyncedNote = State(initialValue: initialNote)
        _lastSyncedNoteKey = State(initialValue: initialKey)
    }

    // MARK: - Formatters

    private static let logDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = Locale(identifier: "it_IT")
        return formatter
    }()

    static let summaryDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy HH:mm"
        formatter.locale = Locale(identifier: "it_IT")
        return formatter
    }()

    static let sheetDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "dd MMM yyyy"
        formatter.locale = Locale(identifier: "it_IT")
        return formatter
    }()

    private static let weightFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        return formatter
    }()

    // MARK: - Body

    var body: some View {
        let parts = Self.exerciseParts(from: esercizio.name)
        let currentIndex = min(selectedPartIndex, max(parts.count - 1, 0))
        let currentPartName = Self.partName(at: currentIndex, from: parts, fallback: esercizio.name)
        let currentKey = viewModel.exerciseKey(from: currentPartName)
        let sessionKey = ExerciseDetailViewModel.makeExerciseKey(from: currentPartName)

        let currentData = viewModel.data(for: currentKey)
        let sortedLogs = currentData?.sortedWeightLogs ?? []
        let recentLogs = Array(sortedLogs.suffix(10))
        let sessions = viewModel.weightSessions[sessionKey] ?? []
        let singleHistory: [WorkoutWeightHistoryEntry] = sortedLogs.map { .single($0) }
        let sessionHistory: [WorkoutWeightHistoryEntry] = sessions.map { .session($0) }
        let history: [WorkoutWeightHistoryEntry] = (singleHistory + sessionHistory).sorted { left, right in
            if left.date == right.date { return left.id > right.id }
            return left.date > right.date
        }
        let prescribedReps = Self.exerciseParts(from: esercizio.name).count == 1 ? workoutRepetitions(from: esercizio.serie) : []
        let savedNote = currentData?.noteUtente ?? ""
        let isNoteDirty = noteInput != savedNote
        let canManageData = !viewModel.userCode.isEmpty

        let heroState: ExerciseHeroState
        if let image = imageLoader.image {
            heroState = .loaded(image)
        } else if imageLoader.error != nil {
            heroState = .failed
        } else {
            heroState = .loading
        }

        return List {
            Section {
                if parts.count > 1 {
                    Label("Superset · \(parts.count) parti", systemImage: "link")
                        .font(SportiliTypography.label)
                        .foregroundStyle(SportiliPalette.primary)
                    Text("Seleziona una parte per vedere i suoi pesi e le sue note.")
                        .font(SportiliTypography.bodySmall)
                        .foregroundStyle(SportiliPalette.onSurfaceMuted)
                    ExerciseVariationPicker(parts: parts, selectedIndex: $selectedPartIndex)
                    // The picture follows the selected part.
                    ExerciseHeroHeader(state: heroState, exerciseName: currentPartName,
                        onTap: { showFullScreenImage = true })
                } else {
                    ExerciseHeroHeader(state: heroState, exerciseName: currentPartName,
                        onTap: { showFullScreenImage = true })
                    Text(currentPartName)
                        .font(SportiliTypography.headline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                PrescriptionCard(
                    serie: esercizio.serie,
                    riposo: esercizio.riposo,
                    onStartTimer: { showTimerSheet = true }
                )
            }

            if let notePT = esercizio.notePT,
               !notePT.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Section(header: Text("Indicazioni").font(SportiliTypography.label)) {
                    CoachNotesCard(text: notePT)
                }
            }

            Section(header: Text("Note personali").font(SportiliTypography.label)) {
                PersonalNotesCard(
                    text: savedNote,
                    isDirty: isNoteDirty,
                    onTap: {
                        isNotesSaving = false
                        noteError = nil
                        showNotesSheet = true
                    }
                )
                .id(currentKey)
            }

            Section(header: Text("Pesi registrati").font(SportiliTypography.label)) {
                if let latest = sortedLogs.last {
                    let previous = sortedLogs.dropLast().last
                    LatestWeightSummary(
                        label: sessions.isEmpty ? "Ultimo peso" : "Ultimo peso singolo",
                        weight: formattedWeight(latest.weight),
                        change: previous.map { weightChangeLabel(latest: latest.weight, previous: $0.weight) },
                        isIncrease: latest.weight > (previous?.weight ?? latest.weight),
                        date: Self.summaryDateFormatter.string(from: latest.date)
                    )
                }
                Button {
                    if !prescribedReps.isEmpty {
                        sessionEditor = WeightSessionEditorContext(key: sessionKey, name: currentPartName, reps: prescribedReps)
                    } else {
                        dialogExerciseKey = currentKey
                        weightDialogMode = .create
                        weightInput = ""
                        weightError = nil
                    }
                } label: {
                    Label(prescribedReps.isEmpty ? "Registra peso" : "Registra pesi per serie", systemImage: "plus.circle.fill")
                        .font(SportiliTypography.label)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .disabled(!canManageData)
                Button(prescribedReps.isEmpty ? "Registra pesi per serie" : "Registra un peso singolo") {
                    if prescribedReps.isEmpty {
                        sessionEditor = WeightSessionEditorContext(key: sessionKey, name: currentPartName, reps: [])
                    } else {
                        dialogExerciseKey = currentKey
                        weightDialogMode = .create
                        weightInput = ""
                        weightError = nil
                    }
                }
                .disabled(!canManageData)
                if let error = viewModel.weightSessionsError {
                    Text(error).foregroundStyle(SportiliPalette.onCriticalContainer)
                    Button("Riprova", action: viewModel.retryWeightSessions)
                }
                if history.isEmpty {
                    EmptyStateRow(
                        title: "Nessun peso registrato",
                        message: "Aggiungi il peso usato oggi con i pulsanti qui sopra.",
                        systemImage: "scalemass"
                    )
                    .padding(.vertical, 6)
                } else if !recentLogs.isEmpty {
                    Text("Pesi singoli")
                        .font(SportiliTypography.label)
                    let chartData = recentLogs.enumerated().map { idx, log in
                        UniformLog(id: idx, index: idx, date: log.date, weight: log.weight)
                    }
                    WeightProgressCard(data: chartData, dateFormatter: Self.logDateFormatter)
                }

                if !history.isEmpty {
                    ForEach(history) { entry in
                        switch entry {
                        case .session(let session):
                            WeightSessionHistoryRow(
                                session: session,
                                previous: sessions.last { $0.timestamp < session.timestamp && $0.matches(reps: session.sets.map(\.reps)) },
                                onEdit: {
                                    sessionEditor = WeightSessionEditorContext(key: sessionKey, name: currentPartName, reps: [], session: session)
                                },
                                onDelete: { completion in
                                    viewModel.deleteWeightSession(for: sessionKey, id: session.id) { result in
                                        // RTDB can remove the row optimistically before a denied write rolls back.
                                        if case .failure(let failure) = result { showError(failure.localizedDescription) }
                                        completion(result)
                                    }
                                }
                            )
                            .disabled(!canManageData)
                        case .single(let log):
                        WeightLogRow(
                            date: Self.summaryDateFormatter.string(from: log.date),
                            weight: "\(formattedWeight(log.weight)) kg"
                        )
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                deletionContext = WeightDeletionContext(record: log, exerciseKey: currentKey)
                            } label: {
                                Label("Elimina", systemImage: "trash")
                                    .montserrat(size: 17)
                            }

                            Button {
                                dialogExerciseKey = currentKey
                                weightDialogMode = .edit(log)
                                weightInput = editingString(for: log.weight)
                                weightError = nil
                            } label: {
                                Label("Modifica", systemImage: "pencil")
                                    .montserrat(size: 17)
                            }
                            .tint(.blue)
                        }
                        .disabled(!canManageData)
                        }
                    }
                }
            }

        }
        .listStyle(.insetGrouped)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .fullScreenCover(isPresented: $showFullScreenImage) {
            Group {
                if let image = imageLoader.image {
                    FullScreenImageView(image: image)
                }
            }
        }
        .sheet(isPresented: weightSheetBinding) {
            WeightEntrySheet(
                mode: weightDialogMode,
                weightInput: $weightInput,
                isSaving: isWeightSaving,
                errorMessage: weightError,
                onConfirm: handleWeightConfirm,
                onCancel: dismissWeightSheet,
                lastWeight: sortedLogs.last?.weight
            )
        }
        .sheet(item: $sessionEditor) { context in
            WeightSessionEditor(context: context, model: viewModel)
        }
        .sheet(isPresented: $showTimerSheet) {
            TimerSheet(riposo: esercizio.riposo ?? "", exerciseName: esercizio.name)
        }
        .sheet(isPresented: $showNotesSheet) {
            NotesEditorSheet(
                title: "Note personali",
                text: $noteInput,
                savedText: savedNote,
                canManage: canManageData,
                isSaving: isNotesSaving,
                isDirty: isNoteDirty,
                errorMessage: noteError,
                onSave: {
                    guard !isNotesSaving else { return }
                    noteError = nil
                    isNotesSaving = true
                    saveNote(for: currentKey) { isSuccess in
                        isNotesSaving = false
                        if isSuccess {
                            showNotesSheet = false
                        }
                    }
                },
                onRevert: { noteInput = savedNote; noteError = nil },
                onDelete: {
                    guard !isNotesSaving else { return }
                    noteError = nil
                    isNotesSaving = true
                    removeNote(for: currentKey) { isSuccess in
                        isNotesSaving = false
                        if isSuccess {
                            showNotesSheet = false
                        }
                    }
                }
            )
        }
        .toast(
            isPresented: $isToastPresented,
            message: toastMessage,
            duration: 2.0,
            backgroundColor: toastColor,
            textColor: .white,
            font: .callout,
            position: .bottom,
            animationStyle: .slide
        )
        .confirmationDialog(
            Text("Elimina peso"),
            isPresented: Binding(
                get: { deletionContext != nil },
                set: { if !$0 { deletionContext = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Elimina", role: .destructive) {
                if let ctx = deletionContext {
                    handleDeletion(context: ctx)
                }
                deletionContext = nil
            }
            .montserrat(size: 17)
            Button("Annulla", role: .cancel) {
                deletionContext = nil
            }
            .montserrat(size: 17)
        } message: {
            if let ctx = deletionContext {
                Text("Vuoi eliminare il peso registrato il \(Self.summaryDateFormatter.string(from: ctx.record.date))?")
                    .montserrat(size: 15)
            }
        }
        .alert(item: $errorAlert) { alert in
            Alert(
                title: Text("Errore"),
                message: Text(alert.message),
                dismissButton: .default(Text("OK"))
            )
        }
        .onAppear {
            let initialPartName = Self.primaryExerciseName(from: esercizio.name)
            loadExerciseImage(for: initialPartName)
        }
        .onReceive(viewModel.$exerciseData) { data in
            // @Published emits before the model setter completes. Use the emitted snapshot.
            syncNote(for: currentKey, force: false, remoteNote: data[currentKey]?.noteUtente ?? "")
        }
        .onChange(of: selectedPartIndex) { newIndex in
            let newPartName = Self.partName(at: newIndex, from: parts, fallback: esercizio.name)
            let newKey = viewModel.exerciseKey(from: newPartName)

            dialogExerciseKey = newKey
            syncNote(for: newKey, force: true)

            // reset transiente
            weightDialogMode = .hidden
            weightInput = ""
            isWeightSaving = false
            weightError = nil
            noteError = nil
            deletionContext = nil
            sessionEditor = nil

            loadExerciseImage(for: newPartName)
        }
    }

    // MARK: - Bindings

    private var weightSheetBinding: Binding<Bool> {
        Binding(
            get: { weightDialogMode != .hidden },
            set: { if !$0 { dismissWeightSheet() } }
        )
    }

    // MARK: - Helpers

    private func loadExerciseImage(for partName: String) {
        guard autoLoadImage, !PreviewContext.isPreview else { return }
        let storagePath = "https://firebasestorage.googleapis.com/v0/b/sportiliapp.appspot.com/o/\(partName).png"
        imageLoader.loadImage(from: storagePath)
    }

    private func formattedWeight(_ value: Double) -> String {
        Self.weightFormatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    /// "+2,5 kg dalla volta prima", compared with the previous single weight.
    private func weightChangeLabel(latest: Double, previous: Double) -> String {
        let change = latest - previous
        if abs(change) < 0.05 { return "Come la volta prima" }
        return "\(change > 0 ? "+" : "−")\(formattedWeight(abs(change))) kg dalla volta prima"
    }

    private func editingString(for weight: Double) -> String {
        if weight.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", weight)
        }
        return String(format: "%.2f", weight)
    }

    private func showToast(message: String, color: Color = .green) {
        toastMessage = message
        toastColor = color
        isToastPresented = true
    }

    private func showError(_ message: String) {
        errorAlert = ErrorAlert(message: message)
    }

    private func dismissWeightSheet() {
        guard !isWeightSaving else { return }
        weightDialogMode = .hidden
        weightInput = ""
    }

    // MARK: - Weight actions

    private func handleWeightConfirm() {
        guard !isWeightSaving else { return }
        guard let weightValue = parsedWeightInput(weightInput) else {
            weightError = "Inserisci un numero maggiore di zero."
            return
        }
        weightError = nil

        let key = dialogExerciseKey
        isWeightSaving = true

        switch weightDialogMode {
        case .create:
            actions.addWeight(key, weightValue) { result in
                isWeightSaving = false
                switch result {
                case .success:
                    showToast(message: "Peso salvato")
                    dismissWeightSheet()
                case .failure(let message):
                    weightError = message.errorDescription ?? "Errore sconosciuto"
                }
            }

        case .edit(let record):
            actions.updateWeight(key, record.id, weightValue) { result in
                isWeightSaving = false
                switch result {
                case .success:
                    showToast(message: "Peso aggiornato")
                    dismissWeightSheet()
                case .failure(let message):
                    weightError = message.errorDescription ?? "Errore sconosciuto"
                }
            }

        case .hidden:
            isWeightSaving = false
            break
        }
    }

    private func handleDeletion(context: WeightDeletionContext) {
        viewModel.deleteWeightEntry(for: context.exerciseKey, entryId: context.record.id) { result in
            switch result {
            case .success:
                showToast(message: "Peso eliminato")
                deletionContext = nil
            case .failure(let message):
                deletionContext = nil
                showError(message.errorDescription ?? "Errore sconosciuto")
            }
        }
    }

    // MARK: - Notes actions (exerciseData is authoritative on both platforms)

    private func saveNote(for key: String, completion: @escaping (Bool) -> Void) {
        let trimmed = noteInput.trimmingCharacters(in: .whitespacesAndNewlines)
        persistNote(trimmed.isEmpty ? nil : trimmed, for: key, completion: completion)
    }

    private func removeNote(for key: String, completion: @escaping (Bool) -> Void) {
        persistNote(nil, for: key, completion: completion)
    }

    private func persistNote(_ note: String?, for key: String, completion: @escaping (Bool) -> Void) {
        actions.updateNote(key, note) { result in
            switch result {
            case .success:
                noteInput = note ?? ""
                lastSyncedNote = note ?? ""
                lastSyncedNoteKey = key
                showToast(message: note == nil ? "Nota rimossa" : "Nota salvata",
                          color: note == nil ? .orange : .green)
                completion(true)
            case .failure(let message):
                noteError = message.errorDescription ?? "Errore sconosciuto"
                completion(false)
            }
        }
    }

    private func syncNote(for key: String, force: Bool, remoteNote: String? = nil) {
        let remoteNote = remoteNote ?? viewModel.data(for: key)?.noteUtente ?? ""
        if force {
            noteInput = remoteNote
            lastSyncedNote = remoteNote
            lastSyncedNoteKey = key
        } else {
            guard key == lastSyncedNoteKey else { return }
            if noteInput == lastSyncedNote {
                noteInput = remoteNote
                lastSyncedNote = remoteNote
            }
        }
    }

    // MARK: - Exercise name parts

    private static func exerciseParts(from name: String) -> [String] {
        let components = name
            .split(separator: "+")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if !components.isEmpty { return components }

        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? [] : [trimmed]
    }

    private static func primaryExerciseName(from name: String) -> String {
        exerciseParts(from: name).first ?? name
    }

    private static func partName(at index: Int, from parts: [String], fallback: String) -> String {
        guard index >= 0 && index < parts.count else { return fallback }
        return parts[index]
    }
}
