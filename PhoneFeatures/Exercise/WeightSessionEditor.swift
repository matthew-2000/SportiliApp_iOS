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

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text(context.name).font(SportiliTypography.headline)
                    Text("Inserisci il peso usato in ogni serie. Correggi le ripetizioni se sono diverse da quelle previste.")
                        .font(SportiliTypography.bodySmall)
                    if context.session == nil {
                        if let previous = lastCompatible {
                            Button("Usa ultimi pesi") {
                                for index in rows.indices { rows[index].weight = String(previous.sets[index].weight) }
                                error = nil
                            }
                            Text("Ultimi pesi con queste ripetizioni: \(EsercizioView.summaryDateFormatter.string(from: previous.date))")
                                .font(SportiliTypography.bodySmall)
                        } else {
                            Text("Nessun peso da riutilizzare con queste ripetizioni. Inserisci i kg di ogni serie.")
                                .font(SportiliTypography.bodySmall)
                        }
                    }
                }.disabled(isSaving)

                ForEach($rows) { $row in
                    let index = rows.firstIndex { $0.id == row.id } ?? 0
                    Section("Serie \(index + 1)") {
                        HStack {
                            VStack(alignment: .leading) {
                                Text("Ripetizioni").font(SportiliTypography.bodySmall)
                                TextField("Ripetizioni", text: $row.reps).keyboardType(.numberPad)
                                    .accessibilityLabel("Ripetizioni serie \(index + 1)")
                            }
                            VStack(alignment: .leading) {
                                Text("Peso (kg)").font(SportiliTypography.bodySmall)
                                TextField("Peso (kg)", text: $row.weight).keyboardType(.decimalPad)
                                    .accessibilityLabel("Peso in kg serie \(index + 1)")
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
            .navigationTitle(context.session == nil ? "Registra pesi per serie" : "Modifica pesi")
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
