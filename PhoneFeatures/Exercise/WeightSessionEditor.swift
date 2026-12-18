//
//  WeightSessionEditor.swift
//  SportiliApp
//
//  Editor and history row for multi-set weight sessions.
//

import SwiftUI
import UIKit
import SwiftToast
import Charts

struct WeightSessionEditorContext: Identifiable {
    let id = UUID()
    let createdAt = (Date().timeIntervalSince1970 * 1000).rounded(.down)
    let key: String
    let name: String
    let reps: [Int]
    var session: WorkoutWeightSession? = nil
}

struct WeightSetDraft: Identifiable, Equatable {
    let id = UUID()
    var reps: String
    var weight: String
    static func == (left: Self, right: Self) -> Bool { left.reps == right.reps && left.weight == right.weight }
    var value: WorkoutWeightSet? {
        guard let reps = Int(reps), let weight = parsedWeightInput(weight) else { return nil }
        let set = WorkoutWeightSet(reps: reps, weight: weight)
        return set.isValid ? set : nil
    }
}

enum WeightStep {
    static let kg = 2.5
}

struct WeightSessionEditor: View {
    let context: WeightSessionEditorContext
    @ObservedObject var model: ExerciseDetailViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var rows: [WeightSetDraft]
    @State private var savingSets = false
    @StateObject private var single: WeightActions
    private var isSaving: Bool { savingSets || single.isWeightSaving }
    @State private var error: String?
    @State private var confirmsDiscard = false
    private let initialRows: [WeightSetDraft]
    private let sessionID: String
    private let timestamp: Double

    @FocusState private var focused: String?
    @State private var mode: WeightMode
    private let lastWeight: Double?

    init(context: WeightSessionEditorContext, model: ExerciseDetailViewModel,
         lastWeight: Double? = nil, actions: ExerciseDetailActions, singleKey: String) {
        _single = StateObject(wrappedValue: WeightActions(actions, key: singleKey))
        self.lastWeight = lastWeight
        _mode = State(initialValue: WeightMode(editingSets: context.session != nil))
        self.context = context
        self.model = model
        let drafts = context.session?.sets.map { WeightSetDraft(reps: String($0.reps), weight: String($0.weight)) }
            ?? (context.reps.isEmpty ? [WeightSetDraft(reps: "", weight: "")] : context.reps.map { WeightSetDraft(reps: String($0), weight: "") })
        initialRows = drafts
        _rows = State(initialValue: drafts)
        sessionID = context.session?.id ?? context.id.uuidString
        timestamp = context.session?.timestamp ?? context.createdAt
    }

    private var lastCompatible: WorkoutWeightSession? {
        let reps = rows.compactMap { Int($0.reps) }
        guard reps.count == rows.count else { return nil }
        return model.weightSessions[context.key]?.last { $0.matches(reps: reps) && $0.id != sessionID }
    }

    /// The set at the same position in the last saved session, shown as "Ultima volta".
    private func lastSet(at index: Int) -> WorkoutWeightSet? {
        guard let sessions = model.weightSessions[context.key] else { return nil }
        let previous = lastCompatible ?? sessions.last { $0.id != sessionID }
        guard let previous, previous.sets.indices.contains(index) else { return nil }
        return previous.sets[index]
    }

    private func stepperRow(
        title: String,
        text: Binding<String>,
        keyboard: UIKeyboardType,
        label: String,
        identifier: String? = nil,
        minus: @escaping () -> Void,
        plus: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Text(title).font(SportiliTypography.bodySmall).foregroundStyle(SportiliPalette.onSurfaceMuted)
            Spacer()
            Button(action: minus) {
                Image(systemName: "minus").frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .accessibilityLabel("Diminuisci \(label.lowercased())")
            TextField(keyboard == .decimalPad ? "0" : "–", text: text)
                .keyboardType(keyboard)
                .focused($focused, equals: label)
                .multilineTextAlignment(.center)
                .font(SportiliTypography.title.monospacedDigit())
                .frame(width: 72)
                .accessibilityLabel(label)
                .accessibilityIdentifier(identifier ?? label)
            Button(action: plus) {
                Image(systemName: "plus").frame(width: 44, height: 44)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(SportiliPalette.brandAccent)
            .accessibilityLabel("Aumenta \(label.lowercased())")
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(context.name).font(SportiliTypography.headline)
                        if !context.reps.isEmpty {
                            Text("Scheda: \(context.reps.count) serie · \(context.reps.map(String.init).joined(separator: "-")) ripetizioni")
                                .font(SportiliTypography.bodySmall)
                                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                        }
                    }
                    .padding(.vertical, 2)
                    if context.session == nil {
                        SportiliSegmented(title: "Modalità",
                                          options: [(WeightMode.single, "Peso singolo"), (WeightMode.sets, "Pesi per serie")],
                                          selection: $mode)
                        .padding(.top, 6)
                        .onChange(of: mode) { _ in focused = nil; error = nil }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 4, trailing: 4))
                .disabled(isSaving)

                if context.session == nil && mode == .single {
                    Section {
                        stepperRow(
                            title: "Peso (kg)",
                            text: $single.weightInput,
                            keyboard: .decimalPad,
                            label: "Peso in kg",
                            identifier: "Peso (kg)",
                            minus: { single.weightInput = steppedWeight(single.weightInput, fallback: lastWeight, delta: -WeightStep.kg) },
                            plus: { single.weightInput = steppedWeight(single.weightInput, fallback: lastWeight, delta: WeightStep.kg) }
                        )
                        .onChange(of: single.weightInput) { _ in single.weightError = nil }
                        if let lastWeight {
                            SportiliChipButton(title: "Usa ultimo peso · \(formatKg(lastWeight)) kg",
                                               systemImage: "arrow.uturn.backward") {
                                single.weightInput = editableKg(lastWeight)
                            }
                        }
                    } footer: {
                        Text("Un solo peso per l’esercizio, come nello storico. Usa − e + per cambiarlo di 2,5 kg.")
                            .font(SportiliTypography.bodySmall)
                    }
                    .listRowBackground(SportiliPalette.surface)
                    .disabled(isSaving)
                } else if context.session == nil, let previous = lastCompatible {
                    Section {
                        SportiliChipButton(title: "Usa gli ultimi pesi", systemImage: "arrow.uturn.backward") {
                            for index in rows.indices { rows[index].weight = editableKg(previous.sets[index].weight) }
                            error = nil
                        }
                    } footer: {
                        Text("Ultima volta con queste ripetizioni: \(EsercizioView.summaryDateFormatter.string(from: previous.date))")
                            .font(SportiliTypography.bodySmall)
                    }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                    .disabled(isSaving)
                }

                if mode == .sets {
                    ForEach($rows) { $row in
                        let index = rows.firstIndex { $0.id == row.id } ?? 0
                        let last = lastSet(at: index)
                        Section {
                            stepperRow(
                                title: "Ripetizioni",
                                text: $row.reps,
                                keyboard: .numberPad,
                                label: "Ripetizioni serie \(index + 1)",
                                minus: { row.reps = steppedReps(row.reps, delta: -1) },
                                plus: { row.reps = steppedReps(row.reps, delta: 1) }
                            )
                            stepperRow(
                                title: "Peso (kg)",
                                text: $row.weight,
                                keyboard: .decimalPad,
                                label: "Peso in kg serie \(index + 1)",
                                minus: { row.weight = steppedWeight(row.weight, fallback: last?.weight, delta: -WeightStep.kg) },
                                plus: { row.weight = steppedWeight(row.weight, fallback: last?.weight, delta: WeightStep.kg) }
                            )
                        } header: {
                            HStack {
                                Text("Serie \(index + 1)")
                                Spacer()
                                if let last {
                                    Text("Ultima volta: \(last.reps) × \(formatKg(last.weight)) kg")
                                        .textCase(nil)
                                }
                                if rows.count > 1 && index >= max(1, context.reps.count) {
                                    Button(role: .destructive) { rows.removeAll { $0.id == row.id } } label: {
                                        Image(systemName: "minus.circle").frame(minWidth: 44, minHeight: 44)
                                    }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel("Rimuovi serie \(index + 1)")
                                }
                            }
                        }
                        .listRowBackground(SportiliPalette.surface)
                        .disabled(isSaving)
                    }
                    if rows.count < 20 {
                        Button("Aggiungi serie") { rows.append(WeightSetDraft(reps: "", weight: "")) }
                            .font(SportiliTypography.label)
                            .listRowBackground(SportiliPalette.surface)
                            .disabled(isSaving)
                    }
                    Text("Compila tutte le serie prima di salvare. Usa − e + per cambiare il peso di 2,5 kg; per i decimali va bene la virgola o il punto.")
                        .font(SportiliTypography.bodySmall)
                        .foregroundStyle(SportiliPalette.onSurfaceMuted)
                        .listRowBackground(Color.clear)
                }
                if isSaving { ProgressView("Salvataggio pesi…") }
            }
            .scrollContentBackground(.hidden)
            .background(SportiliPalette.background)
            .onChange(of: single.weightDialogMode) { newMode in
                if newMode == .hidden { dismiss() }
            }
            .safeAreaInset(edge: .bottom) {
                if let error = mode == .single ? single.weightError : error {
                    Label(error, systemImage: "exclamationmark.circle.fill")
                        .font(SportiliTypography.bodySmall)
                        .foregroundStyle(SportiliPalette.onCriticalContainer)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(SportiliPalette.criticalContainer,
                                    in: RoundedRectangle(cornerRadius: SportiliShape.control, style: .continuous))
                        .padding(.horizontal, SportiliSpacing.standard)
                        .padding(.bottom, 8)
                        .accessibilityLabel("Errore. \(error)")
                }
            }
            .navigationTitle(context.session == nil ? "Registra pesi" : "Modifica pesi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") { focused = nil }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") {
                        if rows != initialRows || !single.weightInput.isEmpty { confirmsDiscard = true } else { dismiss() }
                    }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(mode == .single ? "Salva" : "Salva pesi") {
                        guard !isSaving else { return }
                        focused = nil
                        if mode == .single {
                            single.handleWeightConfirm()
                            return
                        }
                        let sets = rows.compactMap(\.value)
                        guard sets.count == rows.count else {
                            error = "Controlla ogni serie: ripetizioni da 1 a 1000 e peso maggiore di zero."; return
                        }
                        error = nil
                        savingSets = true
                        model.saveWeightSession(for: context.key, session: WorkoutWeightSession(id: sessionID, timestamp: timestamp, sets: sets)) { result in
                            savingSets = false
                            switch result {
                            case .success: dismiss()
                            case .failure(let failure): error = failure.localizedDescription
                            }
                        }
                    }.disabled(isSaving)
                }
            }
            .interactiveDismissDisabled(isSaving || rows != initialRows || !single.weightInput.isEmpty)
            .alert("Scartare i pesi inseriti?", isPresented: $confirmsDiscard) {
                Button("Scarta modifiche", role: .destructive) { dismiss() }
                Button("Continua a modificare", role: .cancel) { }
            }
        }
    }
}

struct WeightSessionHistoryRow: View {
    let session: WorkoutWeightSession
    let previous: WorkoutWeightSession?
    let onEdit: () -> Void
    let onDelete: (@escaping (Result<Void, ExerciseDataError>) -> Void) -> Void
    @State private var expanded = false
    @State private var confirmsDelete = false
    @State private var deleting = false
    @State private var error: String?

    var body: some View {
        DisclosureGroup(isExpanded: $expanded) {
            ForEach(Array(session.sets.enumerated()), id: \.offset) { index, set in
                VStack(alignment: .leading) {
                    Text("Serie \(index + 1): \(set.reps) rip. × \(set.weight.formatted()) kg")
                    if let previous {
                        Text("Precedente: \(previous.sets[index].weight.formatted()) kg · \(EsercizioView.sheetDateFormatter.string(from: previous.date))")
                            .font(SportiliTypography.bodySmall).foregroundStyle(SportiliPalette.onSurfaceMuted)
                    }
                }
            }
            Button("Modifica pesi", action: onEdit).disabled(deleting)
            Button("Elimina pesi", role: .destructive) { confirmsDelete = true }.disabled(deleting)
            if deleting { ProgressView("Eliminazione…") }
            if let error { Text(error).foregroundStyle(SportiliPalette.onCriticalContainer) }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(EsercizioView.summaryDateFormatter.string(from: session.date)).font(SportiliTypography.label)
                Text(session.sets.map { "\($0.reps) × \($0.weight.formatted()) kg" }.joined(separator: " · "))
                    .font(SportiliTypography.bodySmall)
            }
        }
        .confirmationDialog("Eliminare questa registrazione di pesi?", isPresented: $confirmsDelete, titleVisibility: .visible) {
            Button("Elimina pesi", role: .destructive) {
                guard !deleting else { return }
                deleting = true
                error = nil
                onDelete { result in
                    deleting = false
                    if case .failure(let failure) = result { error = failure.localizedDescription }
                }
            }
            Button("Annulla", role: .cancel) { }
        }
    }
}
