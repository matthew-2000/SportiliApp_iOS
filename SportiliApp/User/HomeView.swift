//
//  HomeView.swift
//  SportiliApp
//
//  Created by Matteo Ercolino on 31/05/24.
//

import SwiftUI
import FirebaseAuth

struct HomeView: View {
    @State private var linkedDay: Giorno?
    @State private var linkUnavailable = false
    @State private var nomeUtente: String?
    @StateObject private var schedaViewModel: SchedaViewModel
    @State private var isRequesting = false
    @State private var requestWasSent = false
    @State private var requestErrorMessage: String?
    @State private var showOutsideWindowConfirmation = false
    @State private var showReportProblem = false
    @State private var reportWasSent = false
    @State private var reportIsQueued = false
    @State private var lastOpenedDayID: String?

    private let previewUserName: String?

    init(
        schedaViewModel: SchedaViewModel = SchedaViewModel(),
        previewUserName: String? = nil
    ) {
        _schedaViewModel = StateObject(wrappedValue: schedaViewModel)
        self.previewUserName = previewUserName
    }

    var body: some View {
        Group {
            if let scheda = schedaViewModel.scheda {
                homeList(for: scheda)
            } else if schedaViewModel.isLoading || !schedaViewModel.hasLoadedOnce {
                HomeLoadingState()
            } else if schedaViewModel.errorMessage != nil {
                HomeErrorState(onRetry: schedaViewModel.fetchScheda)
            } else {
                HomeEmptyState(onRetry: schedaViewModel.fetchScheda)
            }
        }
        .background(SportiliPalette.background)
        .navigationTitle("Scheda")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button { showReportProblem = true } label: {
                        Label("Segnala un problema", systemImage: "exclamationmark.bubble")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .accessibilityLabel("Altre azioni")
                }
            }
        }
        .sheet(isPresented: $showReportProblem) {
            ReportProblemSheet(
                userCode: UserDefaults.standard.string(forKey: "code"),
                userName: nomeUtente,
                onSent: { queued in reportIsQueued = queued; reportWasSent = true }
            )
        }
        .alert(reportIsQueued ? "Segnalazione in attesa" : "Segnalazione inviata", isPresented: $reportWasSent) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(reportIsQueued
                 ? "Sei offline: la segnalazione verrà inviata appena torni online."
                 : "Il trainer riceverà la tua segnalazione.")
        }
        .onAppear {
            updateUserName()
            // Coming back from a day re-runs this, so the "next" day follows the one just opened.
            lastOpenedDayID = WorkoutSurface.current?.dayID
        }
        .onReceive(SurfaceRoute.shared.$url) { url in openSurfaceURL(url) }
        .onChange(of: schedaViewModel.isLoading) { _ in openSurfaceURL(SurfaceRoute.shared.url) }
        .navigationDestination(isPresented: Binding(get: { linkedDay != nil }, set: { if !$0 { linkedDay = nil } })) {
            if let day = linkedDay { DayView(day: day, plan: schedaViewModel.scheda?.dataInizio) }
        }
        .alert("Giorno non disponibile", isPresented: $linkUnavailable) { Button("Torna alla scheda") {} } message: { Text("Scegli un giorno dalla scheda aggiornata.") }
        .alert("Richiesta fuori orario", isPresented: $showOutsideWindowConfirmation) {
            Button("Annulla", role: .cancel) { }
            Button("Invia comunque", action: sendSchedaUpdateRequest)
        } message: {
            Text(SchedaChangeRequestSchedule.outsideWindowMessage)
        }
    }

    private func openSurfaceURL(_ url: URL?) {
        guard let url, url.scheme == "sportiliapp" else { return }
        guard url.host == "day" else { return }
        guard schedaViewModel.hasLoadedOnce, !schedaViewModel.isLoading else { return }
        SurfaceRoute.shared.url = nil
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let id = items.first { $0.name == "id" }?.value
        let session = items.first { $0.name == "session" }?.value
        if session == WorkoutSurface.current?.session, let day = schedaViewModel.scheda?.giorni.first(where: { $0.id == id }) { linkedDay = day }
        else { linkUnavailable = true }
    }

    private func homeList(for scheda: Scheda) -> some View {
        List {
            VStack(alignment: .leading, spacing: 2) {
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide).locale(Locale(identifier: "it_IT"))).capitalized)
                    .font(SportiliTypography.label)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                Text(nomeUtente.map { "Ciao, \($0)" } ?? "La tua scheda")
                    .font(SportiliTypography.headline)
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(.isHeader)
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            if schedaViewModel.isLoading {
                ProgressView("Aggiornamento scheda…")
                    .font(SportiliTypography.bodySmall)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } else if schedaViewModel.errorMessage != nil {
                HomeRefreshErrorBanner(onRetry: schedaViewModel.fetchScheda)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }

            SchedaProgressCard(
                status: status(for: scheda),
                scheda: scheda,
                nextDay: nextDay(in: scheda),
                isRequesting: isRequesting,
                requestErrorMessage: requestErrorMessage,
                onRequest: requestSchedaUpdate,
                onOpenDay: { linkedDay = $0 }
            )
            .listRowInsets(EdgeInsets(
                top: SportiliSpacing.compact,
                leading: SportiliSpacing.standard,
                bottom: SportiliSpacing.compact,
                trailing: SportiliSpacing.standard
            ))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            Section {
                if scheda.giorni.isEmpty {
                    Label("Nessun allenamento inserito", systemImage: "figure.strengthtraining.traditional")
                        .font(SportiliTypography.body)
                        .foregroundStyle(SportiliPalette.onSurfaceMuted)
                        .padding(.vertical, SportiliSpacing.standard)
                } else {
                    ForEach(Array(scheda.giorni.enumerated()), id: \.element.id) { index, giorno in
                        NavigationLink(destination: DayView(day: giorno, plan: scheda.dataInizio)) {
                            DayRow(day: giorno, position: index + 1, isLastOpened: giorno.id == lastOpenedDayID)
                        }
                        .accessibilityHint("Apre l'allenamento \(giorno.name)")
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    }
                }
            } header: {
                HStack(alignment: .firstTextBaseline) {
                    Text("I tuoi giorni")
                        .font(SportiliTypography.title)
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(scheda.giorni.count == 1 ? "1 giorno" : "\(scheda.giorni.count) giorni")
                        .font(SportiliTypography.metadata)
                        .foregroundStyle(SportiliPalette.onSurfaceMuted)
                }
                .textCase(nil)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(SportiliPalette.background)
        .refreshable {
            schedaViewModel.fetchScheda()
        }
        .onAppear { updateWidgetWeek(scheda) }
        .onChange(of: scheda.dataInizio) { _ in updateWidgetWeek(scheda) }
    }

    private func updateWidgetWeek(_ scheda: Scheda) {
        let week = WorkoutProgress(start: scheda.dataInizio, weeks: scheda.durata)
            .map { "Sett. \($0.currentWeek) di \($0.totalWeeks)" }
        WorkoutSurface.setWeek(scheda.isScaduta ? nil : week)
    }

    /// The day after the last one opened, in card order; the first day when nothing matches.
    private func nextDay(in scheda: Scheda) -> Giorno? {
        guard let id = nextDayID(scheda.giorni.map(\.id), lastOpened: lastOpenedDayID) else { return nil }
        return scheda.giorni.first { $0.id == id }
    }

    private func status(for scheda: Scheda) -> SchedaDisplayStatus {
        if scheda.cambioRichiesto || requestWasSent {
            return .requested
        }
        if scheda.isScaduta {
            return .expired
        }
        return scheda.isInScadenza ? .expiring : .active
    }

    private func updateUserName() {
        if let previewUserName {
            nomeUtente = previewUserName
        } else {
            nomeUtente = Auth.auth().currentUser?.displayName
        }
    }

    private func requestSchedaUpdate() {
        guard !isRequesting else { return }
        guard let scheda = schedaViewModel.scheda,
              scheda.isScaduta, !scheda.cambioRichiesto, !requestWasSent else { return }
        if SchedaChangeRequestSchedule.isWithinWindow() {
            sendSchedaUpdateRequest()
        } else {
            showOutsideWindowConfirmation = true
        }
    }

    private func sendSchedaUpdateRequest() {
        guard !isRequesting else { return }
        // Recheck after confirmation: the card may have refreshed in the meantime.
        guard let scheda = schedaViewModel.scheda,
              scheda.isScaduta, !scheda.cambioRichiesto, !requestWasSent else { return }
        guard let code = UserDefaults.standard.string(forKey: "code") else {
            requestErrorMessage = "Non riusciamo a inviare la richiesta. Effettua di nuovo l'accesso."
            return
        }

        isRequesting = true
        requestErrorMessage = nil
        SchedaManager().richiediCambioScheda(code: code) { success in
            DispatchQueue.main.async {
                isRequesting = false
                if success {
                    requestWasSent = true
                    schedaViewModel.fetchScheda()
                } else {
                    requestErrorMessage = "Richiesta non inviata. Controlla la connessione e riprova."
                }
            }
        }
    }
}

private enum SchedaDisplayStatus: Equatable {
    case active
    case expiring
    case expired
    case requested

    var title: String {
        switch self {
        case .active: "Scheda attiva"
        case .expiring: "Scheda in scadenza"
        case .expired: "Scheda terminata"
        case .requested: "Richiesta inviata"
        }
    }

    var message: String {
        switch self {
        case .active: "Scegli un allenamento qui sotto."
        case .expiring: "La scheda terminerà a breve."
        case .expired: "Chiedi al trainer una nuova scheda."
        case .requested: SchedaChangeRequestSchedule.sentMessage
        }
    }

    var pill: String {
        switch self {
        case .active: "Attiva"
        case .expiring: "In scadenza"
        case .expired: "Terminata"
        case .requested: "Richiesta inviata"
        }
    }

    var icon: String {
        switch self {
        case .active: "checkmark.circle.fill"
        case .expiring: "clock.badge.exclamationmark.fill"
        case .expired: "calendar.badge.exclamationmark"
        case .requested: "paperplane.circle.fill"
        }
    }

    var container: Color {
        switch self {
        case .active: SportiliPalette.successContainer
        case .expiring: SportiliPalette.warningContainer
        case .expired: SportiliPalette.criticalContainer
        case .requested: SportiliPalette.infoContainer
        }
    }

    var foreground: Color {
        switch self {
        case .active: SportiliPalette.onSuccessContainer
        case .expiring: SportiliPalette.onWarningContainer
        case .expired: SportiliPalette.onCriticalContainer
        case .requested: SportiliPalette.onInfoContainer
        }
    }
}

/// Progress, state and the main action of the card in one place.
private struct SchedaProgressCard: View {
    let status: SchedaDisplayStatus
    let scheda: Scheda
    let nextDay: Giorno?
    let isRequesting: Bool
    let requestErrorMessage: String?
    let onRequest: () -> Void
    let onOpenDay: (Giorno) -> Void

    private var progress: WorkoutProgress? { WorkoutProgress(start: scheda.dataInizio, weeks: scheda.durata) }
    private var isRunning: Bool { status == .active || status == .expiring }

    private var title: String {
        if isRunning, let nextDay { return nextDay.name }
        if isRunning, let progress { return "Settimana \(progress.currentWeek) di \(progress.totalWeeks)" }
        switch status {
        case .expired: return "Scheda terminata"
        case .requested: return "Nuova scheda richiesta"
        default: return "Scheda attiva"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: SportiliSpacing.compact) {
                    heading
                    Spacer(minLength: SportiliSpacing.compact)
                    pill
                }
                VStack(alignment: .leading, spacing: SportiliSpacing.compact) {
                    heading
                    pill
                }
            }

            if let progress {
                WeekSegments(progress: progress, finished: !isRunning)
                ViewThatFits(in: .horizontal) {
                    HStack {
                        dateRange(progress)
                        Spacer()
                        remaining
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        dateRange(progress)
                        remaining
                    }
                }
            }

            if status == .expired || status == .requested {
                Text(status.message)
                    .font(SportiliTypography.bodySmall)
                    .foregroundStyle(SportiliPalette.onHeroSurface)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if isRunning, let nextDay {
                Button { onOpenDay(nextDay) } label: {
                    HStack(spacing: SportiliSpacing.small) {
                        Image(systemName: "play.fill").accessibilityHidden(true)
                        Text("Apri giornata")
                            .font(SportiliTypography.title)
                    }
                    .foregroundStyle(SportiliPalette.onBrandAccent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(SportiliPalette.brandAccent, in: Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Prossimo allenamento: \(nextDay.name)")
                .accessibilityHint("Apri giornata")
                .accessibilityAddTraits(.isButton)
            }

            if status == .expired {
                Button(action: onRequest) {
                    HStack(spacing: SportiliSpacing.compact) {
                        if isRequesting {
                            ProgressView()
                                .tint(SportiliPalette.onPrimary)
                        }
                        Text(isRequesting ? "Invio in corso…" : "Richiedi nuova scheda")
                    }
                }
                .buttonStyle(SportiliPrimaryButtonStyle())
                .disabled(isRequesting)
            }

            if let requestErrorMessage {
                Label(requestErrorMessage, systemImage: "exclamationmark.circle.fill")
                    .font(SportiliTypography.bodySmall)
                    .foregroundStyle(SportiliPalette.onCriticalContainer)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel("Errore. \(requestErrorMessage)")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SportiliPalette.heroSurface)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 6, y: 2)
        .environment(\.colorScheme, .dark)
        .animation(.easeInOut(duration: 0.2), value: isRequesting)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(isRunning && nextDay != nil ? "Prossimo allenamento" : "La tua scheda")
                .font(SportiliTypography.labelSmall)
                .foregroundStyle(SportiliPalette.onHeroMuted)
            Text(title)
                .font(SportiliTypography.headline)
                .foregroundStyle(SportiliPalette.onHeroSurface)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var pill: some View {
        Label(isRunning && progress != nil ? "Sett. \(progress!.currentWeek)/\(progress!.totalWeeks)" : status.pill,
              systemImage: status.icon)
            .font(SportiliTypography.labelSmall)
            .foregroundStyle(status.foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(status.container, in: Capsule())
    }

    private func dateRange(_ progress: WorkoutProgress) -> some View {
        Text("\(progress.start.formatted(.dateTime.day().month(.abbreviated))) – \(progress.end.formatted(.dateTime.day().month(.abbreviated)))")
            .font(SportiliTypography.bodySmall)
            .foregroundStyle(SportiliPalette.onHeroMuted)
    }

    @ViewBuilder
    private var remaining: some View {
        if isRunning {
            Text(scheda.tempoRimanente())
                .font(SportiliTypography.label)
                .foregroundStyle(SportiliPalette.onHeroSurface)
        }
    }
}

private struct WeekSegments: View {
    let progress: WorkoutProgress
    let finished: Bool

    var body: some View {
        let filled = finished ? Double(progress.totalWeeks) : progress.fraction * Double(progress.totalWeeks)
        Group {
            if progress.totalWeeks > 12 {
                ProgressView(value: finished ? 1 : progress.fraction)
                    .tint(SportiliPalette.brandAccent)
            } else {
                HStack(spacing: 4) {
                    ForEach(0..<progress.totalWeeks, id: \.self) { index in
                        let amount = min(max(filled - Double(index), 0), 1)
                        GeometryReader { proxy in
                            ZStack(alignment: .leading) {
                                Capsule().fill(SportiliPalette.surfaceMuted)
                                Capsule().fill(SportiliPalette.brandAccent)
                                    .frame(width: proxy.size.width * amount)
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Settimana \(progress.currentWeek) di \(progress.totalWeeks)")
    }
}

private struct HomeRefreshErrorBanner: View {
    let onRetry: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: SportiliSpacing.compact) {
            if dynamicTypeSize.isAccessibilitySize {
                message
                retry
            } else {
                HStack(alignment: .top, spacing: SportiliSpacing.small) {
                    message
                    retry
                }
            }
        }
        .padding(SportiliSpacing.small)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SportiliPalette.warningContainer)
        .clipShape(RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous))
    }

    private var message: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: SportiliSpacing.compact) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .accessibilityHidden(true)
                    Text("Scheda non aggiornata. Stai vedendo l’ultima versione ricevuta.")
                }
            } else {
                Label("Scheda non aggiornata. Stai vedendo l’ultima versione ricevuta.", systemImage: "exclamationmark.triangle.fill")
            }
        }
        .font(SportiliTypography.bodySmall)
        .foregroundStyle(SportiliPalette.onWarningContainer)
        .fixedSize(horizontal: false, vertical: true)
    }

    private var retry: some View {
        Button("Riprova", action: onRetry)
            .font(SportiliTypography.label)
            .foregroundStyle(SportiliPalette.primary)
            .frame(minHeight: 44)
    }
}

private struct HomeLoadingState: View {
    var body: some View {
        List {
            SchedaProgressCard(
                status: .active,
                scheda: PreviewData.scheda,
                nextDay: nil,
                isRequesting: false,
                requestErrorMessage: nil,
                onRequest: {},
                onOpenDay: { _ in }
            )
            ForEach(0..<3, id: \.self) { _ in
                DayRow(day: PreviewData.giorno)
            }
        }
        .redacted(reason: .placeholder)
        .disabled(true)
        .overlay {
            ProgressView("Caricamento scheda…")
                .font(SportiliTypography.bodySmall)
                .padding(SportiliSpacing.standard)
                .background(.regularMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Caricamento scheda")
    }
}

private struct HomeErrorState: View {
    let onRetry: () -> Void

    var body: some View {
        HomeUnavailableState(
            icon: "wifi.exclamationmark",
            title: "Caricamento non riuscito",
            message: "Controlla la connessione e riprova.",
            actionTitle: "Riprova",
            action: onRetry
        )
    }
}

private struct HomeEmptyState: View {
    let onRetry: () -> Void

    var body: some View {
        HomeUnavailableState(
            icon: "list.bullet.clipboard",
            title: "Nessuna scheda disponibile",
            message: "Non c’è una scheda per il tuo codice. Contatta il trainer per verificarla.",
            actionTitle: "Riprova",
            action: onRetry
        )
    }
}

private struct HomeUnavailableState: View {
    let icon: String
    let title: String
    let message: String
    let actionTitle: String
    let action: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: SportiliSpacing.standard) {
                Image(systemName: icon)
                    .font(.system(size: 42))
                    .foregroundStyle(SportiliPalette.primary)
                    .accessibilityHidden(true)

                Text(title)
                    .font(SportiliTypography.headline)
                    .multilineTextAlignment(.center)

                Text(message)
                    .font(SportiliTypography.body)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                    .multilineTextAlignment(.center)

                Button(actionTitle, action: action)
                    .font(SportiliTypography.label)
                    .buttonStyle(.borderedProminent)
                    .tint(SportiliPalette.primary)
                    .foregroundStyle(SportiliPalette.onPrimary)
                    .controlSize(.large)
            }
            .padding(SportiliSpacing.section)
            .frame(maxWidth: .infinity)
        }
    }
}

private extension Scheda {
    var isInScadenza: Bool {
        guard !isScaduta,
              let endDate = Calendar.current.date(byAdding: .weekOfYear, value: durata, to: dataInizio) else {
            return false
        }
        let days = Calendar.current.dateComponents([.day], from: Date(), to: endDate).day ?? 0
        return days < 7
    }
}

#Preview("Scheda attiva") {
    NavigationStack {
        HomeView(
            schedaViewModel: SchedaViewModel(autoFetchOnInit: false, scheda: PreviewData.activeScheda),
            previewUserName: "Matteo"
        )
    }
}

#Preview("Scheda terminata") {
    NavigationStack {
        HomeView(
            schedaViewModel: SchedaViewModel(autoFetchOnInit: false, scheda: PreviewData.expiredScheda),
            previewUserName: "Matteo"
        )
    }
}

#Preview("Richiesta inviata - dark") {
    NavigationStack {
        HomeView(
            schedaViewModel: SchedaViewModel(autoFetchOnInit: false, scheda: PreviewData.requestedScheda),
            previewUserName: "Matteo"
        )
    }
    .preferredColorScheme(.dark)
}
