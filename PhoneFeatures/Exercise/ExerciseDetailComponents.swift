//
//  ExerciseDetailComponents.swift
//  SportiliApp
//
//  Hero, rows, cards, sheets and chart used by EsercizioView.
//

import SwiftUI
import UIKit
import SwiftToast
import Charts

// MARK: - Hero

enum ExerciseHeroState {
    case loading
    case failed
    case loaded(UIImage)
}

struct ExerciseHeroHeader: View {
    let state: ExerciseHeroState
    let exerciseName: String
    let onTap: () -> Void

    var body: some View {
        Group {
            switch state {
            case .loaded(let image):
                Button(action: onTap) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 210)
                        .clipped()
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Apri immagine di \(exerciseName) a schermo intero")
            case .loading:
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(SportiliPalette.surfaceMuted)
                    .overlay(ProgressView().accessibilityLabel("Caricamento immagine"))
                    .frame(height: 210)
            case .failed:
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(SportiliPalette.surfaceMuted)
                    .overlay(
                        VStack(spacing: SportiliSpacing.compact) {
                            Image(systemName: "photo")
                                .font(.title2)
                            Text("Immagine non disponibile")
                                .font(SportiliTypography.bodySmall)
                        }
                        .foregroundStyle(SportiliPalette.onSurfaceMuted)
                    )
                    .frame(height: 160)
                    .accessibilityElement(children: .combine)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 8)
    }
}

// MARK: - Rows & Components (iOS 16 safe)

struct ExerciseVariationPicker: View {
    let parts: [String]
    @Binding var selectedIndex: Int

    var body: some View {
        VStack(alignment: .leading, spacing: SportiliSpacing.small) {
            ForEach(parts.indices, id: \.self) { index in
                Button { selectedIndex = index } label: {
                    HStack(alignment: .top, spacing: SportiliSpacing.small) {
                        Image(systemName: selectedIndex == index ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Parte \(index + 1) di \(parts.count)" + (selectedIndex == index ? " · Attiva" : ""))
                                .font(SportiliTypography.labelSmall)
                            Text(parts[index])
                                .font(SportiliTypography.title)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(SportiliSpacing.small)
                    .foregroundStyle(selectedIndex == index ? SportiliPalette.primary : .primary)
                    .background(selectedIndex == index ? SportiliPalette.surfaceMuted : Color.clear)
                    .clipShape(RoundedRectangle(cornerRadius: SportiliShape.control))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selectedIndex == index ? .isSelected : [])
            }
        }
    }
}

/// Sets and rest as large tiles, then a filled button for the rest timer.
struct PrescriptionCard: View {
    let serie: String
    let riposo: String?
    var onStartTimer: (() -> Void)? = nil
    var best: Double? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var rest: String? {
        guard let riposo, !riposo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return riposo
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Prescription on its own line: values like "3 × 40 secondi" need the full width.
            tile(label: "Serie e ripetizioni", value: serie,
                 background: SportiliPalette.warningContainer, foreground: SportiliPalette.onWarningContainer)
            if rest != nil || best != nil {
                if dynamicTypeSize.isAccessibilitySize {
                    VStack(spacing: 10) { secondaryTiles }
                } else {
                    HStack(alignment: .top, spacing: 10) { secondaryTiles }
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if let onStartTimer {
                Button(action: onStartTimer) {
                    HStack(spacing: SportiliSpacing.compact) {
                        Image(systemName: "timer")
                            .accessibilityHidden(true)
                        Text("Apri timer di recupero")
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .buttonStyle(SportiliPrimaryButtonStyle())
            }
        }
        .padding(.vertical, SportiliSpacing.extraSmall)
    }

    @ViewBuilder
    private var secondaryTiles: some View {
        if let rest {
            tile(label: "Recupero", value: rest,
                 background: SportiliPalette.surfaceMuted, foreground: SportiliPalette.onSurface)
        }
        if let best {
            tile(label: "Record", value: "\(formatKg(best)) kg",
                 background: SportiliPalette.surfaceMuted, foreground: SportiliPalette.onSurface)
        }
    }

    private func tile(label: String, value: String, background: Color, foreground: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(SportiliTypography.labelSmall)
            Text(value)
                .font(SportiliTypography.titleLarge)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 14)
        .padding(.vertical, SportiliSpacing.small)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(background, in: RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Latest weight in large type, with the change from the previous entry.
struct LatestWeightSummary: View {
    let label: String
    let weight: String
    let change: String?
    let isIncrease: Bool
    let date: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(SportiliTypography.labelSmall)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
            Text("\(weight) kg")
                .font(SportiliTypography.headline)
            if let change {
                Text(change)
                    .font(SportiliTypography.labelSmall)
                    .foregroundStyle(isIncrease ? SportiliPalette.onSuccessContainer : SportiliPalette.onSurfaceMuted)
            }
            Text(date)
                .font(SportiliTypography.metadata)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct CoachNotesCard: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Note del trainer", systemImage: "person.text.rectangle")
                .font(SportiliTypography.label)
            Text(text)
                .font(SportiliTypography.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, SportiliSpacing.compact)
    }
}

struct EmptyStateRow: View {
    let title: String
    let message: String
    let systemImage: String

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: systemImage)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(title)
                .montserrat(size: 17)
                .fontWeight(.semibold)
            Text(message)
                .montserrat(size: 15)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }
}

struct WeightProgressCard: View {
    let data: [UniformLog]
    let dateFormatter: DateFormatter

    private static let valueFormatter: NumberFormatter = {
        let formatter = NumberFormatter()
        formatter.maximumFractionDigits = 2
        formatter.minimumFractionDigits = 0
        return formatter
    }()

    private var samples: [UniformLog] { Array(data.sorted { $0.date < $1.date }.suffix(10)) }

    private var summary: WeightProgressSummary? {
        guard let first = samples.first, let last = samples.last else { return nil }
        return WeightProgressSummary(
            latest: last.weight,
            delta: last.weight - first.weight,
            minimum: samples.map(\.weight).min() ?? last.weight,
            maximum: samples.map(\.weight).max() ?? last.weight
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: SportiliSpacing.small) {
            Label(samples.count == 1 ? "1 registrazione" : "\(samples.count) registrazioni", systemImage: "chart.line.uptrend.xyaxis")
                .font(SportiliTypography.label)

            if let summary {
                VStack(alignment: .leading, spacing: SportiliSpacing.compact) {
                    Text("Ultimo peso: \(format(summary.latest)) kg")
                        .font(SportiliTypography.title)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Differenza tra prima e ultima registrazione: \(signed(summary.delta)) kg · Minimo \(format(summary.minimum)) kg · Massimo \(format(summary.maximum)) kg")
                        .font(SportiliTypography.bodySmall)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }

            WeightChartView(data: samples.enumerated().map { UniformLog(id: $0.offset, index: $0.offset + 1, date: $0.element.date, weight: $0.element.weight) }, dateFormatter: dateFormatter)
                .frame(height: 220)
                .accessibilityHidden(true)
            Text("Ogni punto è una registrazione. Le distanze tra i punti non rappresentano i giorni trascorsi.")
                .font(SportiliTypography.bodySmall)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
            DisclosureGroup("Pesi e date") {
                ForEach(Array(samples.enumerated()), id: \.offset) { index, log in
                    WeightLogRow(date: dateFormatter.string(from: log.date),
                                 weight: "Registrazione \(index + 1): \(format(log.weight)) kg")
                }
            }
            .font(SportiliTypography.bodySmall)
        }
        .padding(.vertical, 6)
    }

    private func format(_ value: Double) -> String {
        Self.valueFormatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    private func signed(_ value: Double) -> String {
        let formatted = format(abs(value))
        if value > 0 { return "+\(formatted)" }
        if value < 0 { return "−\(formatted)" }
        return formatted
    }
}

struct WeightProgressSummary {
    let latest: Double
    let delta: Double
    let minimum: Double
    let maximum: Double
}

struct WeightLogRow: View {
    let date: String
    let weight: String

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(weight)
                    .font(SportiliTypography.title)
                    .fixedSize(horizontal: false, vertical: true)
                Text(date)
                    .font(SportiliTypography.bodySmall)
                    .fixedSize(horizontal: false, vertical: true)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

struct PersonalNotesCard: View {
    let text: String
    let isDirty: Bool
    let onTap: () -> Void
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: SportiliSpacing.small) {
            Text(text.isEmpty ? "Nessuna nota salvata" : text)
                .font(SportiliTypography.body)
                .foregroundStyle(text.isEmpty ? SportiliPalette.onSurfaceMuted : SportiliPalette.onSurface)
                .lineLimit(expanded ? nil : 4)
                .fixedSize(horizontal: false, vertical: true)
            if !text.isEmpty {
                Button(expanded ? "Riduci nota" : "Mostra tutta la nota") { expanded.toggle() }
                    .font(SportiliTypography.bodySmall)
            }
            if isDirty {
                Label("Modifiche non salvate", systemImage: "pencil")
                    .font(SportiliTypography.bodySmall)
            }
            Button(action: onTap) {
                Label(text.isEmpty ? "Aggiungi nota personale" : "Modifica nota personale", systemImage: "square.and.pencil")
                    .font(SportiliTypography.label)
            }
        }
        .buttonStyle(.borderless)
        .onChange(of: text) { _ in expanded = false }
    }
}

// MARK: - Notes Sheet (Pro)

struct NotesEditorSheet: View {
    let title: String
    @Binding var text: String
    let savedText: String
    let canManage: Bool
    let isSaving: Bool
    let isDirty: Bool
    var errorMessage: String? = nil
    let onSave: () -> Void
    let onRevert: () -> Void
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var confirmsDiscard = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $text)
                            .frame(minHeight: 220)
                            .font(SportiliTypography.body)
                            .disabled(!canManage || isSaving)
                            .accessibilityLabel("Nota personale")

                        if text.isEmpty {
                            Text("Aggiungi una nota per questo esercizio…")
                                .foregroundStyle(.secondary)
                                .montserrat(size: 15)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 8)
                        }
                    }
                }

                if isSaving { Section { ProgressView("Salvataggio nota…") } }
                if let errorMessage { Section { Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(SportiliTypography.bodySmall).foregroundStyle(SportiliPalette.onCriticalContainer) } }
                if !savedText.isEmpty {
                    Section {
                        Button(role: .destructive) {
                            onDelete()
                        } label: {
                            Label("Elimina nota", systemImage: "trash")
                                .montserrat(size: 17)
                        }
                        .disabled(!canManage || isSaving)
                    }
                }
            }
            .navigationTitle(Text(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Chiudi") {
                        if isDirty { confirmsDiscard = true }
                        else { dismiss() }
                    }
                    .montserrat(size: 17)
                    .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button("Salva") {
                            onSave()
                        }
                        .montserrat(size: 17)
                        .disabled(!isDirty || !canManage)
                    }
                }
            }
        }
        .interactiveDismissDisabled(isSaving || isDirty)
        .alert("Scartare le modifiche alla nota?", isPresented: $confirmsDiscard) {
            Button("Scarta modifiche", role: .destructive) { onRevert(); dismiss() }
            Button("Continua a modificare", role: .cancel) {}
        }
    }
}

// MARK: - Weight Entry Sheet

struct WeightEntrySheet: View {
    let mode: WeightDialogMode
    @Binding var weightInput: String
    let isSaving: Bool
    var errorMessage: String? = nil
    let onConfirm: () -> Void
    let onCancel: () -> Void
    var lastWeight: Double? = nil

    @FocusState private var isWeightFieldFocused: Bool

    private var record: WeightLog? {
        if case let .edit(log) = mode { return log }
        return nil
    }

    private var title: String {
        switch mode {
        case .create: return "Registra peso"
        case .edit: return "Modifica peso"
        case .hidden: return "Peso"
        }
    }

    private var hasValidWeight: Bool {
        parsedWeightInput(weightInput) != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: Text("Peso (kg)").font(SportiliTypography.label), footer: Text("Inserisci i kg, ad esempio 47,5.").font(SportiliTypography.bodySmall)) {
                    if record == nil, let lastWeight {
                        Button("Usa l'ultimo peso (\(lastWeight.formatted()) kg)") {
                            weightInput = String(lastWeight)
                        }.disabled(isSaving)
                    }
                    TextField("Peso (kg)", text: $weightInput)
                        .keyboardType(.decimalPad)
                        .font(SportiliTypography.body)
                        .focused($isWeightFieldFocused)
                        .submitLabel(.done)
                        .onSubmit { if !isSaving { onConfirm() } }
                        .disabled(isSaving)
                        .accessibilityHint("Inserisci il peso in chilogrammi")
                }

                if isSaving { Section { ProgressView("Salvataggio peso…") } }
                if let errorMessage { Section { Label(errorMessage, systemImage: "exclamationmark.triangle")
                    .font(SportiliTypography.bodySmall).foregroundStyle(SportiliPalette.onCriticalContainer) } }
                else if !weightInput.isEmpty && !hasValidWeight {
                    Text("Inserisci un numero maggiore di zero.")
                        .font(SportiliTypography.bodySmall).foregroundStyle(SportiliPalette.onCriticalContainer)
                }
                Section(header: Text("Dettagli").font(SportiliTypography.label)) {
                    VStack(alignment: .leading, spacing: SportiliSpacing.compact) {
                        Text(record == nil ? "Data" : "Data della registrazione")
                            .font(SportiliTypography.label)
                        Text(EsercizioView.sheetDateFormatter.string(from: record?.date ?? Date()))
                            .font(SportiliTypography.body)
                            .foregroundStyle(SportiliPalette.onSurfaceMuted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .navigationTitle(Text(title))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla", action: onCancel)
                        .montserrat(size: 17)
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                            .accessibilityLabel("Salvataggio peso")
                    } else {
                        Button("Salva", action: onConfirm)
                            .montserrat(size: 17)
                            .disabled(weightInput.isEmpty)
                    }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Fine") {
                        isWeightFieldFocused = false
                    }
                }
            }
        }
        .interactiveDismissDisabled(isSaving)
        .onAppear {
            isWeightFieldFocused = true
        }
    }
}

// MARK: - Chart

struct WeightChartView: View {
    let data: [UniformLog]
    let dateFormatter: DateFormatter

    private var xAxisIndices: [Int] {
        guard !data.isEmpty else { return [] }
        if data.count <= 4 {
            return data.map(\.index)
        }

        let step = max(1, data.count / 3)
        var selected = stride(from: 0, to: data.count, by: step).map { data[$0].index }
        if let last = data.last?.index, selected.last != last {
            selected.append(last)
        }
        return selected
    }

    var body: some View {
        Chart {
            ForEach(data) { item in
                LineMark(
                    x: .value("Campione", item.index),
                    y: .value("Peso", item.weight)
                )
                .interpolationMethod(.linear)
                .foregroundStyle(SportiliPalette.primary)
            }

            ForEach(data) { item in
                PointMark(
                    x: .value("Campione", item.index),
                    y: .value("Peso", item.weight)
                )
                .symbolSize(55)
                .foregroundStyle(.tint)
            }
        }
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: xAxisIndices) { value in
                if let idx = value.as(Int.self),
                   let item = data.first(where: { $0.index == idx }) {
                    AxisValueLabel {
                        Text("\(item.index)")
                            .font(SportiliTypography.bodySmall)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(dateFormatter.string(from: item.date))
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine()
                AxisValueLabel()
            }
        }
    }
}

// MARK: - Full Screen Image

struct FullScreenImageView: View {
    var image: UIImage
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack(alignment: .center) {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button(action: dismiss.callAsFunction) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 30))
                            .foregroundColor(.white)
                            .padding()
                    }
                    .accessibilityLabel("Chiudi immagine")
                }
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(.bottom, 24)
                    .accessibilityLabel("Immagine dell’esercizio")
            }
        }
    }
}
