//
//  ContentView.swift
//  SportiliApp
//
//  Created by Matteo Ercolino on 31/05/24.
//

import SwiftUI

struct ContentView: View {
    
    @State private var selected = 0
    @State private var showRest = false
    @ObservedObject private var rest = PhoneRestTimer.shared
    /// Shared with the Avvisi tab, so the badge and the list use one listener.
    @StateObject private var alerts = AlertsViewModel()
    @State private var seenAlertIDs = AlertsSeenStore.seenIDs()
    private let previewWorkout: Scheda?

    init(previewWorkout: Scheda? = nil) { self.previewWorkout = previewWorkout }

    private var unreadAlerts: Int {
        AlertsSeenStore.unreadCount(alerts.alerts.map(\.id), seen: seenAlertIDs)
    }

    var body: some View {
        TabView(selection: $selected) {
            NavigationStack {
                if let previewWorkout {
                    HomeView(schedaViewModel: SchedaViewModel(autoFetchOnInit: false, scheda: previewWorkout),
                        previewUserName: "Anteprima")
                } else {
                    HomeView()
                }
            }
                .safeAreaInset(edge: .bottom, spacing: 0) { recoveryBar }
                .tag(0)
                .tabItem {
                    Image(systemName: "dumbbell.fill")
                    Text("Scheda")
                        .montserrat(size: 12)
                }

            NavigationStack {
                AlertsView(viewModel: alerts)
            }
                .safeAreaInset(edge: .bottom, spacing: 0) { recoveryBar }
                .tag(1)
                .tabItem {
                    Image(systemName: "bell.fill")
                    Text("Avvisi")
                        .montserrat(size: 12)
                }
                .badge(unreadAlerts)

            NavigationStack {
                SettingsView()
            }
                .safeAreaInset(edge: .bottom, spacing: 0) { recoveryBar }
                .tag(2)
                .tabItem {
                    Image(systemName: "gearshape.fill")
                    Text("Impostazioni")
                        .montserrat(size: 12)
                }
        }
        .sheet(isPresented: $showRest) { TimerSheet(riposo: "") }
        .onChange(of: selected) { _ in markAlertsSeenIfShown() }
        .onReceive(alerts.$alerts) { _ in
            // Published before the change lands; read it on the next turn.
            DispatchQueue.main.async { markAlertsSeenIfShown() }
        }
        .modifier(OptionalUpdateNotice(enabled: previewWorkout == nil))
        .onReceive(SurfaceRoute.shared.$url) { url in
            guard let url, url.scheme == "sportiliapp" else { return }
            if url.host == "rest" {
                rest.reconcile()
                if !rest.isTimerPresented { showRest = true }
                Task { @MainActor in
                    if SurfaceRoute.shared.url == url { SurfaceRoute.shared.url = nil }
                }
            } else if url.host == "day" {
                selected = 0
            }
        }
    }

    private func markAlertsSeenIfShown() {
        guard selected == 1, !alerts.isLoading, alerts.errorMessage == nil else { return }
        seenAlertIDs = AlertsSeenStore.markSeen(alerts.alerts.map(\.id))
    }

    private var recoveryBar: some View {
        RestTimerBar { if !rest.isTimerPresented { showRest = true } }
    }
}

/// Previews and QA hosts pass a workout and never touch Firebase.
private struct OptionalUpdateNotice: ViewModifier {
    let enabled: Bool
    func body(content: Content) -> some View {
        if enabled { content.updateNotice() } else { content }
    }
}

#Preview {
    ContentView()
}
