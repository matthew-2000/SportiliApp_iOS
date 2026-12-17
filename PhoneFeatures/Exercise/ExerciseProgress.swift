//
//  ExerciseProgress.swift
//  SportiliApp
//
//  Progress derived on the phone from weightSessions and weightLogs: no new data.
//

import SwiftUI
import Charts

// MARK: - Pure data

enum ProgressMetric: String, CaseIterable, Identifiable {
    case max = "Massimo", volume = "Volume", single = "Singoli"
    var id: String { rawValue }
    var caption: String {
        switch self {
        case .max: return "Peso più alto usato in ogni allenamento"
        case .volume: return "Ripetizioni × kg di tutte le serie, per allenamento"
        case .single: return "Pesi registrati senza le serie"
        }
    }
}

enum ProgressRange: String, CaseIterable, Identifiable {
    case month = "1 mese", quarter = "3 mesi", all = "Tutto"
    var id: String { rawValue }
    var days: Double? {
        switch self { case .month: return 31; case .quarter: return 92; case .all: return nil }
    }
    func filter(_ points: [ProgressPoint], now: Date = Date()) -> [ProgressPoint] {
        guard let days else { return points }
        let from = now.addingTimeInterval(-days * 86_400)
        return points.filter { $0.date >= from }
    }
}

struct ProgressPoint: Identifiable, Equatable {
    let date: Date
    let value: Double
    var id: Date { date }
}

func progressPoints(sessions: [WorkoutWeightSession], singles: [WeightLog], metric: ProgressMetric) -> [ProgressPoint] {
    var points: [ProgressPoint] = []
    switch metric {
    case .max:
        points += sessions.compactMap { s in s.sets.map(\.weight).max().map { ProgressPoint(date: s.date, value: $0) } }
        points += singles.map { ProgressPoint(date: $0.date, value: $0.weight) }
    case .volume:
        points += sessions.map { s in ProgressPoint(date: s.date, value: s.sets.reduce(0) { $0 + Double($1.reps) * $1.weight }) }
    case .single:
        points += singles.map { ProgressPoint(date: $0.date, value: $0.weight) }
    }
    return points.filter { $0.value.isFinite }.sorted { $0.date < $1.date }
}

func availableMetrics(sessions: [WorkoutWeightSession], singles: [WeightLog]) -> [ProgressMetric] {
    ProgressMetric.allCases.filter { !progressPoints(sessions: sessions, singles: singles, metric: $0).isEmpty }
}

struct ProgressStats: Equatable {
    let record: Double
    let change: Double?
    let count: Int
}

func progressStats(_ points: [ProgressPoint]) -> ProgressStats? {
    guard let first = points.first, let last = points.last else { return nil }
    return ProgressStats(record: points.map(\.value).max() ?? last.value,
                         change: points.count > 1 ? last.value - first.value : nil,
                         count: points.count)
}

struct LastTimeRow: Identifiable, Equatable {
    let index: Int
    let reps: Int
    let weight: Double
    let delta: Double?
    var id: Int { index }
}

/// Latest session set by set, compared with the previous session that had the same number of sets.
func lastTimeRows(_ sessions: [WorkoutWeightSession]) -> (session: WorkoutWeightSession, rows: [LastTimeRow])? {
    let sorted = sessions.sorted { $0.timestamp < $1.timestamp }
    guard let latest = sorted.last else { return nil }
    let previous = sorted.dropLast().last { $0.sets.count == latest.sets.count }
    let rows = latest.sets.enumerated().map { index, set in
        LastTimeRow(index: index + 1, reps: set.reps, weight: set.weight,
                    delta: previous.map { set.weight - $0.sets[index].weight })
    }
    return (latest, rows)
}

func formatKg(_ value: Double) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "it_IT")
    formatter.maximumFractionDigits = 1
    formatter.minimumFractionDigits = 0
    return formatter.string(from: NSNumber(value: value)) ?? String(value)
}

/// Editable value: keeps up to two decimals (21,25) so saving unchanged never rounds the stored weight.
func editableKg(_ value: Double) -> String {
    let formatter = NumberFormatter()
    formatter.locale = Locale(identifier: "it_IT")
    formatter.usesGroupingSeparator = false
    formatter.maximumFractionDigits = 2
    formatter.minimumFractionDigits = 0
    return formatter.string(from: NSNumber(value: value)) ?? String(value)
}

func signedKg(_ delta: Double) -> String {
    if abs(delta) < 0.05 { return "=" }
    return (delta > 0 ? "+" : "−") + formatKg(abs(delta))
}

func metricValue(_ metric: ProgressMetric, _ value: Double) -> String {
    metric == .volume ? "\(formatKg(value.rounded())) kg" : "\(formatKg(value)) kg"
}

/// Weight stepper: ±2,5 kg from the typed value, else from the last value.
func steppedWeight(_ current: String, fallback: Double?, delta: Double) -> String {
    let base = parsedWeightInput(current) ?? fallback ?? 0
    let next = max(0, base + delta)
    return next <= 0 ? "" : editableKg(next)
}

func steppedReps(_ current: String, delta: Int) -> String {
    String(min(1000, max(1, (Int(current) ?? 0) + delta)))
}

private let shortDateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "it_IT")
    formatter.dateFormat = "d MMM"
    return formatter
}()

func shortDate(_ date: Date) -> String { shortDateFormatter.string(from: date) }

// MARK: - Views

struct DeltaPill: View {
    let delta: Double?
    var body: some View {
        if let delta {
            let up = delta > 0.05
            Text(signedKg(delta))
                .font(SportiliTypography.labelSmall)
                .padding(.horizontal, 10).padding(.vertical, 3)
                .foregroundStyle(up ? SportiliPalette.onSuccessContainer : SportiliPalette.onSurfaceMuted)
                .background(up ? SportiliPalette.successContainer : SportiliPalette.surfaceMuted, in: Capsule())
                .accessibilityLabel(up ? "più \(formatKg(delta)) chili" : (abs(delta) < 0.05 ? "uguale" : "meno \(formatKg(abs(delta))) chili"))
        }
    }
}

struct LastTimeCard: View {
    let session: WorkoutWeightSession
    let rows: [LastTimeRow]
    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.dateFormat = "EEE d MMM"
        return formatter
    }()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Ultima volta").font(SportiliTypography.title).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(Self.dayFormatter.string(from: session.date))
                    .font(SportiliTypography.metadata).foregroundStyle(SportiliPalette.onSurfaceMuted)
            }
            ForEach(rows) { row in
                Divider()
                HStack {
                    Text("Serie \(row.index)").font(SportiliTypography.bodySmall)
                        .foregroundStyle(SportiliPalette.onSurfaceMuted).frame(width: 64, alignment: .leading)
                    Text("\(row.reps) rip.").font(SportiliTypography.bodySmall)
                    Spacer()
                    Text("\(formatKg(row.weight)) kg").font(SportiliTypography.label)
                    DeltaPill(delta: row.delta).frame(minWidth: 52, alignment: .trailing)
                }
                .frame(minHeight: 32)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 4)
    }
}

/// Swift Charts line on a real time axis.
struct TimeProgressChart: View {
    let points: [ProgressPoint]
    let metric: ProgressMetric
    var compact = false
    @State private var selected: ProgressPoint?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// Domain fitted to the data (not from zero), with some air above and below.
    private var yDomain: ClosedRange<Double> {
        let values = points.map(\.value)
        guard let low = values.min(), let high = values.max() else { return 0...1 }
        let pad = max((high - low) * 0.15, metric == .volume ? 20 : 2.5)
        return max(0, low - pad)...(high + pad)
    }

    /// First and last date (plus the middle on wide charts): labels never collide or overflow.
    private var xMarks: [Date] {
        guard let first = points.first?.date, let last = points.last?.date else { return [] }
        if first == last { return [first] }
        if compact || dynamicTypeSize.isAccessibilitySize { return [first, last] }
        return [first, Date(timeIntervalSince1970: (first.timeIntervalSince1970 + last.timeIntervalSince1970) / 2), last]
    }

    var body: some View {
        let active = selected ?? (compact ? nil : points.last)
        let domain = yDomain
        let marks = xMarks
        Chart {
            ForEach(points) { point in
                AreaMark(x: .value("Data", point.date), yStart: .value("Base", domain.lowerBound), yEnd: .value("Kg", point.value))
                    .foregroundStyle(SportiliPalette.brandAccent.opacity(0.14))
                    .interpolationMethod(.linear)
                LineMark(x: .value("Data", point.date), y: .value("Kg", point.value))
                    .foregroundStyle(SportiliPalette.primary)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                PointMark(x: .value("Data", point.date), y: .value("Kg", point.value))
                    .foregroundStyle(point == active ? SportiliPalette.brandAccent : SportiliPalette.primary)
                    .symbolSize(point == active ? 110 : 36)
            }
            if let active, !compact {
                RuleMark(x: .value("Selezione", active.date))
                    .foregroundStyle(SportiliPalette.onSurface.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .annotation(position: .top, alignment: .center) {
                        Text("\(shortDate(active.date)) · \(metricValue(metric, active.value))")
                            .font(SportiliTypography.labelSmall)
                            .foregroundStyle(SportiliPalette.surface)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(SportiliPalette.onSurface, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartYScale(domain: domain)
        .chartYAxis(compact ? .hidden : .automatic)
        .chartXAxis {
            AxisMarks(values: marks) { value in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.day().month(.abbreviated),
                               anchor: marks.count == 1 ? .top
                                   : value.index == 0 ? .topLeading
                                   : value.index == value.count - 1 ? .topTrailing : .top)
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0).onChanged { value in
                        let origin = geometry[proxy.plotAreaFrame].origin
                        guard let date: Date = proxy.value(atX: value.location.x - origin.x) else { return }
                        selected = points.min { abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date)) }
                    })
                    .allowsHitTesting(!compact)
            }
        }
        .frame(height: compact ? 110 : 220)
        .padding(.top, compact ? 0 : 28)
        .accessibilityElement()
        .accessibilityLabel(accessibilitySummary)
    }

    private var accessibilitySummary: String {
        guard let stats = progressStats(points), let first = points.first, let last = points.last else { return "Grafico senza dati" }
        return "Grafico \(metric.rawValue.lowercased()): \(points.count) allenamenti dal \(shortDate(first.date)) al \(shortDate(last.date)). Ultimo \(metricValue(metric, last.value)), record \(metricValue(metric, stats.record))."
    }
}

struct ProgressPreviewCard: View {
    let points: [ProgressPoint]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Progressi").font(SportiliTypography.title).accessibilityAddTraits(.isHeader)
                    Text("Peso massimo · \(points.count) \(points.count == 1 ? "allenamento" : "allenamenti")")
                        .font(SportiliTypography.metadata).foregroundStyle(SportiliPalette.onSurfaceMuted)
                }
                Spacer()
                if let change = progressStats(points)?.change, abs(change) >= 0.05 { DeltaPill(delta: change) }
            }
            if points.count > 1 { TimeProgressChart(points: points, metric: .max, compact: true) }
        }
        .padding(.vertical, 4)
    }
}

/// Full progress screen: stats, chart with metric and range, one history list.
struct ExerciseProgressScreen: View {
    let exerciseName: String
    let sessionKey: String
    let exerciseKey: String
    @ObservedObject var model: ExerciseDetailViewModel
    let actions: ExerciseDetailActions

    @State private var metric: ProgressMetric = .max
    @State private var range: ProgressRange = .all
    @State private var sessionEditor: WeightSessionEditorContext?
    @State private var editingSingle: WeightLog?
    @State private var editInput = ""
    @State private var editError: String?
    @State private var isSaving = false
    @State private var pendingSession: WorkoutWeightSession?
    @State private var pendingSingle: WeightLog?
    @State private var errorMessage: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var sessions: [WorkoutWeightSession] { model.weightSessions[sessionKey] ?? [] }
    private var singles: [WeightLog] { model.data(for: exerciseKey)?.sortedWeightLogs ?? [] }

    var body: some View {
        let metrics = availableMetrics(sessions: sessions, singles: singles)
        let current = metrics.contains(metric) ? metric : (metrics.first ?? .max)
        let all = progressPoints(sessions: sessions, singles: singles, metric: current)
        let points = range.filter(all)
        let history: [WorkoutWeightHistoryEntry] = (singles.map { .single($0) } + sessions.map { .session($0) })
            .sorted { $0.date > $1.date }
        let best = progressPoints(sessions: sessions, singles: singles, metric: .max).map(\.value).max()

        List {
            if let stats = progressStats(all) {
                Section {
                    // Side by side normally; one per line at accessibility sizes so labels stay whole.
                    let tiles = dynamicTypeSize.isAccessibilitySize
                        ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
                    tiles {
                        statTile("Record", metricValue(current, stats.record),
                                 SportiliPalette.warningContainer, SportiliPalette.onWarningContainer)
                        statTile("Dall’inizio", stats.change.map { "\(signedKg($0).replacingOccurrences(of: "=", with: "±0")) kg" } ?? "—",
                                 SportiliPalette.successContainer, SportiliPalette.onSuccessContainer)
                        statTile("Allenamenti", "\(stats.count)", SportiliPalette.surfaceMuted, SportiliPalette.onSurfaceMuted)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
            }
            if !metrics.isEmpty {
            Section {
                if metrics.count > 1 {
                    Picker("Grafico", selection: $metric) {
                        ForEach(metrics) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Text(current.caption).font(SportiliTypography.metadata).foregroundStyle(SportiliPalette.onSurfaceMuted)
                if points.isEmpty {
                    Text("Nessun dato in questo periodo.").font(SportiliTypography.body).padding(.vertical, 24)
                } else {
                    TimeProgressChart(points: points, metric: current).id("\(current.rawValue)-\(range.rawValue)")
                }
                Picker("Periodo", selection: $range) {
                    ForEach(ProgressRange.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
            }
            Section(header: Text("Storico").font(SportiliTypography.label),
                    footer: Text("Scorri a sinistra per modificare o eliminare.").font(SportiliTypography.metadata)) {
                if history.isEmpty { Text("Nessun peso registrato.").font(SportiliTypography.body) }
                ForEach(Array(history.enumerated()), id: \.element.id) { index, entry in
                    let value = entry.maxWeight
                    let older = history.dropFirst(index + 1).first?.maxWeight
                    HistoryRow(date: entry.date, title: "\(formatKg(value)) kg",
                               detail: entry.detail, delta: older.map { value - $0 },
                               isRecord: best == value && history.filter { $0.maxWeight == best }.count == 1)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                switch entry {
                                case .session(let s): pendingSession = s
                                case .single(let l): pendingSingle = l
                                }
                            } label: { Label("Elimina", systemImage: "trash") }
                            Button {
                                switch entry {
                                case .session(let s):
                                    sessionEditor = WeightSessionEditorContext(key: sessionKey, name: exerciseName, reps: [], session: s)
                                case .single(let l):
                                    editInput = editableKg(l.weight); editError = nil; editingSingle = l
                                }
                            } label: { Label("Modifica", systemImage: "pencil") }
                            .tint(SportiliPalette.primary)
                        }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Progressi")
        .navigationBarTitleDisplayMode(.large)
        .sheet(item: $sessionEditor) { WeightSessionEditor(context: $0, model: model, actions: actions, singleKey: exerciseKey) }
        .sheet(item: $editingSingle) { log in
            WeightEntrySheet(mode: .edit(log), weightInput: $editInput, isSaving: isSaving, errorMessage: editError,
                             onConfirm: { saveSingle(log) }, onCancel: { editingSingle = nil }, lastWeight: nil)
        }
        .confirmationDialog("Eliminare questa registrazione di pesi?", isPresented: Binding(
            get: { pendingSession != nil || pendingSingle != nil },
            set: { if !$0 { pendingSession = nil; pendingSingle = nil } }), titleVisibility: .visible) {
            Button("Elimina", role: .destructive) { deletePending() }
            Button("Annulla", role: .cancel) { pendingSession = nil; pendingSingle = nil }
        }
        .alert("Errore", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: { Text(errorMessage ?? "") }
    }

    private func statTile(_ label: String, _ value: String, _ background: Color, _ foreground: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(SportiliTypography.labelSmall).foregroundStyle(foreground)
            Text(value).font(SportiliTypography.title).foregroundStyle(SportiliPalette.onSurface)
                .minimumScaleFactor(0.8).lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(background, in: RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func saveSingle(_ log: WeightLog) {
        guard !isSaving else { return }
        guard let weight = parsedWeightInput(editInput) else { editError = "Inserisci un numero maggiore di zero."; return }
        isSaving = true
        actions.updateWeight(exerciseKey, log.id, weight) { result in
            isSaving = false
            switch result {
            case .success: editingSingle = nil
            case .failure(let failure): editError = failure.errorDescription ?? "Errore sconosciuto"
            }
        }
    }

    private func deletePending() {
        if let session = pendingSession {
            model.deleteWeightSession(for: sessionKey, id: session.id) { result in
                if case .failure(let failure) = result { errorMessage = failure.localizedDescription }
            }
        } else if let log = pendingSingle {
            model.deleteWeightEntry(for: exerciseKey, entryId: log.id) { result in
                if case .failure(let failure) = result { errorMessage = failure.errorDescription ?? "Errore sconosciuto" }
            }
        }
        pendingSession = nil
        pendingSingle = nil
    }
}

private struct HistoryRow: View {
    let date: Date
    let title: String
    let detail: String
    let delta: Double?
    let isRecord: Bool
    private static let day: DateFormatter = { let f = DateFormatter(); f.dateFormat = "d"; return f }()
    private static let month: DateFormatter = {
        let f = DateFormatter(); f.locale = Locale(identifier: "it_IT"); f.dateFormat = "MMM"; return f
    }()

    var body: some View {
        HStack(spacing: 12) {
            VStack(spacing: 0) {
                Text(Self.day.string(from: date)).font(SportiliTypography.title)
                Text(Self.month.string(from: date)).font(SportiliTypography.metadata).foregroundStyle(SportiliPalette.onSurfaceMuted)
            }
            .frame(width: 44)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(SportiliTypography.label)
                    if isRecord {
                        Text("Record").font(SportiliTypography.labelSmall)
                            .padding(.horizontal, 8).padding(.vertical, 2)
                            .foregroundStyle(SportiliPalette.onWarningContainer)
                            .background(SportiliPalette.warningContainer, in: Capsule())
                    }
                }
                Text(detail).font(SportiliTypography.metadata).foregroundStyle(SportiliPalette.onSurfaceMuted)
            }
            Spacer()
            DeltaPill(delta: delta)
        }
        .frame(minHeight: 48)
        .accessibilityElement(children: .combine)
    }
}

extension WorkoutWeightHistoryEntry {
    var maxWeight: Double {
        switch self {
        case .single(let log): return log.weight
        case .session(let session): return session.sets.map(\.weight).max() ?? 0
        }
    }
    var detail: String {
        switch self {
        case .single: return "Peso singolo"
        case .session(let session): return session.sets.map { String($0.reps) }.joined(separator: " · ") + " rip."
        }
    }
}
