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
    @State private var isSaving = false
    @State private var error: String?
    @State private var confirmsDiscard = false
    private let initialRows: [WeightSetDraft]
    private let sessionID: String
    private let timestamp: Double

    init(context: WeightSessionEditorContext, model: ExerciseDetailViewModel) {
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
            TextField(title, text: text)
                .keyboardType(keyboard)
                .multilineTextAlignment(.center)
                .font(SportiliTypography.title.monospacedDigit())
                .frame(width: 72)
                .accessibilityLabel(label)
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
                    Text(context.name).font(SportiliTypography.headline)
                    if context.session == nil {
                        if let previous = lastCompatible {
                            Button {
                                for index in rows.indices { rows[index].weight = editableKg(previous.sets[index].weight) }
                                error = nil
                            } label: {
                                Label("Usa gli ultimi pesi", systemImage: "arrow.uturn.backward")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.bordered)
                            .tint(SportiliPalette.brandAccent)
                            Text("Ultima volta con queste ripetizioni: \(EsercizioView.summaryDateFormatter.string(from: previous.date))")
                                .font(SportiliTypography.bodySmall)
                                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                        } else {
                            Text("Usa − e + per cambiare il peso di 2,5 kg, oppure scrivi il valore.")
                                .font(SportiliTypography.bodySmall)
                                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                        }
                    }
                }.disabled(isSaving)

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
                            if rows.count > 1 {
                                Button(role: .destructive) { rows.removeAll { $0.id == row.id } } label: {
                                    Image(systemName: "minus.circle").frame(minWidth: 44, minHeight: 44)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel("Rimuovi serie \(index + 1)")
                            }
                        }
                    }.disabled(isSaving)
                }
                if rows.count < 20 {
                    Button("Aggiungi serie") { rows.append(WeightSetDraft(reps: "", weight: "")) }.disabled(isSaving)
                }
                Text("Compila tutte le serie prima di salvare. Per i decimali puoi usare la virgola o il punto.")
                    .font(SportiliTypography.bodySmall)
                if let error { Text(error).foregroundStyle(SportiliPalette.onCriticalContainer) }
                if isSaving { ProgressView("Salvataggio pesi…") }
            }
            .navigationTitle(context.session == nil ? "Registra pesi" : "Modifica pesi")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") {
                        if rows != initialRows { confirmsDiscard = true } else { dismiss() }
                    }.disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Salva pesi") {
                        guard !isSaving else { return }
                        let sets = rows.compactMap(\.value)
                        guard sets.count == rows.count else {
                            error = "Controlla ogni serie: ripetizioni da 1 a 1000 e peso maggiore di zero."; return
                        }
                        error = nil
                        isSaving = true
                        model.saveWeightSession(for: context.key, session: WorkoutWeightSession(id: sessionID, timestamp: timestamp, sets: sets)) { result in
                            isSaving = false
                            switch result {
                            case .success: dismiss()
                            case .failure(let failure): error = failure.localizedDescription
                            }
                        }
                    }.disabled(isSaving)
                }
            }
            .interactiveDismissDisabled(isSaving || rows != initialRows)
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
