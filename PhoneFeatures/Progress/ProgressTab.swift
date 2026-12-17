//
//  ProgressTab.swift
//  SportiliApp
//
//  "Progressi" tab: month summary, new records, every exercise with weights, workout history.
//

import SwiftUI
import Charts

/// Local workout history, published so the tab updates when a workout ends.
@MainActor
final class WorkoutHistoryModel: ObservableObject {
    static let shared = WorkoutHistoryModel()
    @Published private(set) var entries: [WorkoutHistoryEntry]
    private let store = WorkoutHistoryStore()

    private init() { entries = store.all() }

    func append(_ entry: WorkoutHistoryEntry) { entries = store.append(entry) }

    /// Previews and QA hosts only.
    func replaceAll(_ newEntries: [WorkoutHistoryEntry]) {
        store.clear()
        newEntries.forEach { store.append($0) }
        entries = store.all()
    }

    func entries(for owner: String) -> [WorkoutHistoryEntry] { entries.filter { $0.owner == owner } }
}

struct ProgressTab: View {
    @StateObject private var model: ExerciseDetailViewModel
    @ObservedObject private var history = WorkoutHistoryModel.shared
    private let owner: String
    private let now: () -> Date
    private let calendar = ProgressCalendar.standard
    private let names: [String: String]

    init(model: ExerciseDetailViewModel? = nil, now: @escaping () -> Date = { Date() }) {
        let code = UserDefaults.standard.string(forKey: "code") ?? ""
        owner = model?.userCode ?? code
        self.now = now
        names = ExerciseNameCache.names()
        _model = StateObject(wrappedValue: model ?? ExerciseDetailViewModel(userCode: code))
    }

    var body: some View {
        let today = now()
        let trends = exerciseTrends(sessions: model.weightSessions,
                                    singles: model.exerciseData.mapValues(\.sortedWeightLogs).filter { !$0.value.isEmpty },
                                    names: names)
        let workouts = history.entries(for: owner)
        let days = trainingDays(weightDates: trends.flatMap { $0.points.map(\.date) }, history: workouts, calendar: calendar)
        let summary = progressSummary(days: days, history: workouts, now: today, calendar: calendar)
        let records = recentRecords(trends, now: today)

        Group {
            if !model.isLoaded {
                ProgressView("Caricamento progressi")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if trends.isEmpty && workouts.isEmpty {
                ProgressEmptyState(error: model.weightSessionsError ?? model.exerciseDataError)
            } else {
                List {
                    MonthSummaryCard(month: monthTitle(today), summary: summary)
                        .cardRow(top: 4, bottom: 12)

                    if let error = model.weightSessionsError ?? model.exerciseDataError {
                        Label(error, systemImage: "exclamationmark.circle.fill")
                            .font(SportiliTypography.bodySmall)
                            .foregroundStyle(SportiliPalette.onCriticalContainer)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(SportiliPalette.criticalContainer,
                                        in: RoundedRectangle(cornerRadius: SportiliShape.control, style: .continuous))
                            .cardRow()
                    }

                    if !records.isEmpty {
                        Section {
                            ForEach(records) { trend in
                                link(trend) { RecordRow(trend: trend, now: today, calendar: calendar) }
                            }
                        } header: { sectionHeader("Nuovi record", detail: "ultimi 30 giorni") }
                    }

                    if !trends.isEmpty {
                        Section {
                            ForEach(trends) { trend in
                                link(trend) { ExerciseTrendRow(trend: trend, now: today, calendar: calendar) }
                            }
                        } header: {
                            sectionHeader("Esercizi", detail: trends.count == 1 ? "1 con pesi" : "\(trends.count) con pesi")
                        }
                    }

                    Section {
                        if workouts.isEmpty {
                            Text("Avvia un allenamento da una giornata della scheda e spunta le serie: quando lo termini lo trovi qui.")
                                .font(SportiliTypography.bodySmall)
                                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                                .fixedSize(horizontal: false, vertical: true)
                                .cardRow()
                        } else {
                            ForEach(workouts.prefix(5)) { entry in
                                WorkoutHistoryRow(entry: entry, calendar: calendar).cardRow()
                            }
                            if workouts.count > 5 {
                                NavigationLink {
                                    WorkoutHistoryScreen(entries: workouts, calendar: calendar)
                                } label: {
                                    Text("Vedi tutti gli allenamenti (\(workouts.count))")
                                        .font(SportiliTypography.label)
                                        .foregroundStyle(SportiliPalette.primary)
                                }
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                            }
                        }
                    } header: {
                        sectionHeader("Storico allenamenti", detail: "su questo iPhone")
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(SportiliPalette.background)
        .navigationTitle("Progressi")
        .navigationBarTitleDisplayMode(.large)
    }

    /// The row draws its own chevron inside the card; the hidden link keeps the List tap and push.
    private func link<Row: View>(_ trend: ExerciseTrend, @ViewBuilder label: () -> Row) -> some View {
        ZStack {
            NavigationLink {
                ExerciseProgressScreen(exerciseName: trend.name, sessionKey: trend.key, exerciseKey: trend.key,
                                       model: model, actions: ExerciseDetailActions(model: model))
            } label: {
                EmptyView()
            }
            .opacity(0)
            label()
        }
        .accessibilityAddTraits(.isButton)
        .cardRow()
    }

    private func sectionHeader(_ title: String, detail: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(SportiliTypography.title).foregroundStyle(.primary)
            Spacer(minLength: 8)
            Text(detail).font(SportiliTypography.metadata).foregroundStyle(SportiliPalette.onSurfaceMuted)
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func monthTitle(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "it_IT")
        formatter.setLocalizedDateFormatFromTemplate("MMMM")
        let month = formatter.string(from: date)
        return month.prefix(1).uppercased() + month.dropFirst()
    }
}

// MARK: - Rows

private extension View {
    func cardRow(top: CGFloat = 5, bottom: CGFloat = 5) -> some View {
        listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: top, leading: 16, bottom: bottom, trailing: 16))
    }

    func card() -> some View {
        padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(SportiliPalette.surface, in: RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous)
                .stroke(SportiliPalette.surfaceMuted, lineWidth: 1))
    }
}

/// Dark card like the Home one: what happened this month.
private struct MonthSummaryCard: View {
    let month: String
    let summary: ProgressSummary
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(month)
                .font(SportiliTypography.titleLarge)
                .foregroundStyle(SportiliPalette.onHeroSurface)
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
            layout {
                stat(summary.trainingDaysThisMonth, summary.trainingDaysThisMonth == 1 ? "giorno di allenamento" : "giorni di allenamento")
                stat(summary.weekStreak, summary.weekStreak == 1 ? "settimana di fila" : "settimane di fila", accent: summary.weekStreak > 1)
                stat(summary.workoutsThisMonth, summary.workoutsThisMonth == 1 ? "allenamento concluso" : "allenamenti conclusi")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SportiliPalette.heroSurface, in: RoundedRectangle(cornerRadius: SportiliShape.sheet, style: .continuous))
    }

    private func stat(_ value: Int, _ label: String, accent: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(SportiliTypography.headline.monospacedDigit())
                .foregroundStyle(accent ? SportiliPalette.brandAccent : SportiliPalette.onHeroSurface)
            Text(label)
                .font(SportiliTypography.metadata)
                .foregroundStyle(SportiliPalette.onHeroMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct RecordRow: View {
    let trend: ExerciseTrend
    let now: Date
    let calendar: Calendar

    var body: some View {
        HStack(spacing: SportiliSpacing.small) {
            Image(systemName: "trophy.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(SportiliPalette.onWarningContainer)
                .frame(width: 44, height: 44)
                .background(SportiliPalette.warningContainer, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(trend.name).font(SportiliTypography.label).lineLimit(2)
                if let record = trend.newRecord {
                    Text("\(formatKg(record.point.value)) kg · \(relativeDayLabel(record.point.date, now: now, calendar: calendar))")
                        .font(SportiliTypography.metadata)
                        .foregroundStyle(SportiliPalette.onSurfaceMuted)
                }
            }
            Spacer(minLength: 8)
            if let record = trend.newRecord {
                DeltaChip(delta: record.point.value - record.previousBest)
            }
            Chevron()
        }
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Nuovo record: \(trend.name)")
    }
}

private struct ExerciseTrendRow: View {
    let trend: ExerciseTrend
    let now: Date
    let calendar: Calendar

    var body: some View {
        HStack(spacing: SportiliSpacing.small) {
            VStack(alignment: .leading, spacing: 4) {
                Text(trend.name)
                    .font(SportiliTypography.title)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Ultimo \(formatKg(trend.last.value)) kg · \(relativeDayLabel(trend.last.date, now: now, calendar: calendar))")
                    .font(SportiliTypography.metadata)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                if let change = trend.change {
                    DeltaChip(delta: change, suffix: " dall’inizio")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if trend.points.count > 1 {
                Sparkline(points: trend.points)
                    .frame(width: 84, height: 40)
                    .accessibilityHidden(true)
            }
            Chevron()
        }
        .card()
        .accessibilityElement(children: .combine)
    }
}

private struct WorkoutHistoryRow: View {
    let entry: WorkoutHistoryEntry
    let calendar: Calendar

    var body: some View {
        HStack(spacing: SportiliSpacing.small) {
            VStack(spacing: 0) {
                Text(entry.endedAt.formatted(.dateTime.day().locale(Locale(identifier: "it_IT"))))
                    .font(SportiliTypography.titleLarge.monospacedDigit())
                Text(entry.endedAt.formatted(.dateTime.month(.abbreviated).locale(Locale(identifier: "it_IT"))).uppercased())
                    .font(SportiliTypography.labelSmall)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
            }
            .frame(width: 52, height: 52)
            .background(SportiliPalette.surfaceMuted, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.dayName).font(SportiliTypography.label).lineLimit(2)
                Text(details)
                    .font(SportiliTypography.metadata)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(systemName: entry.isComplete ? "checkmark.circle.fill" : "circle.lefthalf.filled")
                .font(.system(size: 20))
                .foregroundStyle(entry.isComplete ? SportiliPalette.onSuccessContainer : SportiliPalette.brandAccent)
                .accessibilityLabel(entry.isComplete ? "Completato" : "Completato in parte")
        }
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(entry.dayName), \(entry.endedAt.formatted(date: .long, time: .omitted)), \(details)")
    }

    private var details: String {
        var parts = ["\(entry.exercisesDone) di \(entry.exercisesTotal) esercizi"]
        if entry.setsDone > 0 { parts.append(entry.setsDone == 1 ? "1 serie" : "\(entry.setsDone) serie") }
        if let duration = entry.duration { parts.append(durationLabel(duration)) }
        return parts.joined(separator: " · ")
    }
}

struct WorkoutHistoryScreen: View {
    let entries: [WorkoutHistoryEntry]
    let calendar: Calendar

    var body: some View {
        let months = Dictionary(grouping: entries) { calendar.dateInterval(of: .month, for: $0.endedAt)?.start ?? $0.endedAt }
        List {
            ForEach(months.keys.sorted(by: >), id: \.self) { month in
                Section {
                    ForEach(months[month] ?? []) { entry in
                        WorkoutHistoryRow(entry: entry, calendar: calendar).cardRow()
                    }
                } header: {
                    Text(month.formatted(.dateTime.month(.wide).year().locale(Locale(identifier: "it_IT"))).capitalized)
                        .font(SportiliTypography.title)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(SportiliPalette.background)
        .navigationTitle("Allenamenti")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct DeltaChip: View {
    let delta: Double
    var suffix = ""

    var body: some View {
        let positive = delta >= 0.05
        Text("\(signedKg(delta).replacingOccurrences(of: "=", with: "±0")) kg\(suffix)")
            .font(SportiliTypography.labelSmall.monospacedDigit())
            .foregroundStyle(positive ? SportiliPalette.onSuccessContainer : SportiliPalette.onSurfaceMuted)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(positive ? SportiliPalette.successContainer : SportiliPalette.surfaceMuted,
                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .fixedSize()
    }
}

private struct Sparkline: View {
    let points: [TrendPoint]

    var body: some View {
        let values = points.map(\.value)
        let low = values.min() ?? 0, high = values.max() ?? 1
        let pad = max((high - low) * 0.15, 0.5)
        Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                AreaMark(x: .value("n", index), yStart: .value("min", low - pad), yEnd: .value("kg", point.value))
                    .foregroundStyle(SportiliPalette.brandAccent.opacity(0.15))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("n", index), y: .value("kg", point.value))
                    .foregroundStyle(SportiliPalette.brandAccent)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
            }
            if let last = points.indices.last {
                PointMark(x: .value("n", last), y: .value("kg", points[last].value))
                    .foregroundStyle(SportiliPalette.brandAccent)
                    .symbolSize(30)
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .chartLegend(.hidden)
        .chartYScale(domain: (low - pad)...(high + pad))
        .chartXScale(domain: 0...max(1, points.count - 1))
    }
}

private struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(SportiliPalette.onSurfaceMuted.opacity(0.6))
            .accessibilityHidden(true)
    }
}

private struct ProgressEmptyState: View {
    let error: String?

    var body: some View {
        VStack(spacing: SportiliSpacing.standard) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(SportiliPalette.onBrandAccent)
                .frame(width: 84, height: 84)
                .background(SportiliPalette.brandAccent, in: Circle())
                .accessibilityHidden(true)
            Text("Ancora nessun progresso")
                .font(SportiliTypography.titleLarge)
            Text("Registra i pesi dagli esercizi della scheda, oppure avvia un allenamento e spunta le serie: qui vedrai record, andamento e storico.")
                .font(SportiliTypography.body)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let error {
                Label(error, systemImage: "exclamationmark.circle.fill")
                    .font(SportiliTypography.bodySmall)
                    .foregroundStyle(SportiliPalette.onCriticalContainer)
            }
        }
        .padding(.horizontal, SportiliSpacing.large)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
