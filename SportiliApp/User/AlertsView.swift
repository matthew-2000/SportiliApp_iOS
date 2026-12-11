import SwiftUI

struct AlertsView: View {
    @StateObject private var viewModel: AlertsViewModel

    private static let urgencyOrder: [UserAlert.Urgency] = [.alta, .media, .bassa, .nessuna]

    static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.locale = Locale(identifier: "it_IT")
        return formatter
    }()

    static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "d MMM"
        formatter.locale = Locale(identifier: "it_IT")
        return formatter
    }()

    init(viewModel: AlertsViewModel = AlertsViewModel()) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        Group {
            if viewModel.isLoading {
                ProgressView("Caricamento avvisi")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let error = viewModel.errorMessage {
                AlertsErrorState(error: error, onRetry: viewModel.retry)
            } else if viewModel.alerts.isEmpty {
                AlertsEmptyState()
            } else {
                List {
                    let sorted = viewModel.alerts.sorted {
                        (Self.urgencyOrder.firstIndex(of: $0.urgenza) ?? 9) < (Self.urgencyOrder.firstIndex(of: $1.urgenza) ?? 9)
                    }
                    Section {
                        ForEach(sorted) { alert in
                            AlertRow(alert: alert)
                                .listRowInsets(
                                    EdgeInsets(
                                        top: SportiliSpacing.compact,
                                        leading: SportiliSpacing.standard,
                                        bottom: SportiliSpacing.compact,
                                        trailing: SportiliSpacing.standard
                                    )
                                )
                                .listRowSeparator(.hidden)
                                .listRowBackground(Color.clear)
                        }
                    } header: {
                        Text(sorted.count == 1 ? "1 avviso dalla palestra" : "\(sorted.count) avvisi dalla palestra")
                            .font(SportiliTypography.label)
                            .foregroundStyle(SportiliPalette.onSurfaceMuted)
                            .textCase(nil)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(SportiliPalette.background)
            }
        }
        .background(SportiliPalette.background)
        .navigationTitle(Text("Avvisi"))
        .navigationBarTitleDisplayMode(.large)
    }
}

private struct AlertsErrorState: View {
    let error: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: SportiliSpacing.standard) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 48))
                .foregroundStyle(SportiliPalette.onWarningContainer)

            Text("Impossibile caricare gli avvisi")
                .multilineTextAlignment(.center)
                .font(SportiliTypography.titleLarge)
                .foregroundStyle(SportiliPalette.onSurface)

            Text(error)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                .multilineTextAlignment(.center)
                .font(SportiliTypography.body)

            Button(action: onRetry) {
                Text("Riprova")
                    .font(SportiliTypography.title)
                    .frame(minHeight: 44)
                    .padding(.horizontal, SportiliSpacing.section)
            }
            .buttonStyle(.borderedProminent)
            .tint(SportiliPalette.primary)
            .foregroundStyle(SportiliPalette.onPrimary)
        }
        .padding(SportiliSpacing.standard)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct AlertsEmptyState: View {
    var body: some View {
        VStack(spacing: SportiliSpacing.small) {
            Image(systemName: "bell.slash.fill")
                .font(.system(size: 50))
                .foregroundStyle(SportiliPalette.onSurfaceMuted)

            Text("Nessun avviso")
                .font(SportiliTypography.titleLarge)
                .foregroundStyle(SportiliPalette.onSurface)
        }
        .padding(SportiliSpacing.standard)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct AlertRow: View {
    let alert: UserAlert

    var body: some View {
        VStack(alignment: .leading, spacing: SportiliSpacing.small) {
            HStack(alignment: .center) {
                if let pill = alert.urgenza.pillTitle {
                    Label(pill, systemImage: alert.urgenza.iconName)
                        .font(SportiliTypography.labelSmall)
                        .foregroundStyle(alert.urgenza.foregroundColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(alert.urgenza.containerColor, in: Capsule())
                }
                Spacer(minLength: 8)
                if let scadenza = alert.scadenza {
                    Text("Scade il \(AlertsView.shortDateFormatter.string(from: scadenza))")
                        .font(SportiliTypography.metadata)
                        .foregroundStyle(SportiliPalette.onSurfaceMuted)
                }
            }

            Text(alert.titolo)
                .font(SportiliTypography.title)
                .foregroundStyle(SportiliPalette.onSurface)
                .fixedSize(horizontal: false, vertical: true)

            Text(alert.descrizione)
                .foregroundStyle(SportiliPalette.onSurface)
                .font(SportiliTypography.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(SportiliSpacing.standard)
        .background(
            RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous)
                .fill(SportiliPalette.surface)
        )
        .overlay(alignment: .leading) {
            if alert.urgenza == .alta {
                Rectangle()
                    .fill(SportiliPalette.onCriticalContainer)
                    .frame(width: 4)
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous)
                .stroke(SportiliPalette.surfaceMuted, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

private extension UserAlert.Urgency {
    var pillTitle: String? {
        switch self {
        case .alta: return "Importante"
        case .media: return "Da sapere"
        case .bassa: return "Info"
        case .nessuna: return nil
        }
    }

    var containerColor: Color {
        switch self {
        case .nessuna: return SportiliPalette.surfaceMuted
        case .bassa: return SportiliPalette.infoContainer
        case .media: return SportiliPalette.warningContainer
        case .alta: return SportiliPalette.criticalContainer
        }
    }

    var iconName: String {
        switch self {
        case .nessuna: return "bell"
        case .bassa: return "info.circle.fill"
        case .media: return "exclamationmark.circle.fill"
        case .alta: return "exclamationmark.triangle.fill"
        }
    }

    var foregroundColor: Color {
        switch self {
        case .nessuna: return SportiliPalette.onSurfaceMuted
        case .bassa: return SportiliPalette.onInfoContainer
        case .media: return SportiliPalette.onWarningContainer
        case .alta: return SportiliPalette.onCriticalContainer
        }
    }
}

#Preview("Alerts - Loaded") {
    AlertsView(
        viewModel: AlertsViewModel(autoObserve: false, initialAlerts: PreviewData.alerts)
    )
}

#Preview("Alerts - Empty") {
    AlertsView(
        viewModel: AlertsViewModel(autoObserve: false, initialAlerts: [])
    )
}

#Preview("Alerts - Error") {
    AlertsView(
        viewModel: AlertsViewModel(autoObserve: false, initialErrorMessage: "Connessione non disponibile")
    )
}

#Preview("Alerts - Dark") {
    NavigationStack {
        AlertsView(
            viewModel: AlertsViewModel(autoObserve: false, initialAlerts: PreviewData.alerts)
        )
    }
    .preferredColorScheme(.dark)
}

#Preview("Alerts - Accessibility text") {
    NavigationStack {
        AlertsView(
            viewModel: AlertsViewModel(autoObserve: false, initialAlerts: PreviewData.alerts)
        )
    }
    .environment(\.sizeCategory, .accessibilityExtraExtraLarge)
}
