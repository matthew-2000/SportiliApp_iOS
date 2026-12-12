//
//  SettingsView.swift
//  SportiliApp
//
//  Created by Matteo Ercolino on 31/05/24.
//

import FirebaseAuth
import FirebaseCore
import SwiftUI
import UIKit

struct SettingsView: View {
    private struct PresentedError: Identifiable {
        let id = UUID()
        let title: String
        let message: String
    }

    @State private var isLoggedOut = false
    @State private var isLogoutConfirmationPresented = false
    @State private var presentedError: PresentedError?
    @State private var isCodeVisible = false
    @State private var showsCopied = false
    @State private var showReportProblem = false
    @State private var reportWasSent = false
    @State private var reportIsQueued = false
    @Environment(\.openURL) private var openURL
    @Environment(\.sizeCategory) private var sizeCategory

    private let appVersion: String
    private let buildNumber: String
    private let signOut: () throws -> Void
    private let clearSessionDefaults: () -> Void
    private let previewUserName: String?

    init(
        appVersion: String = SettingsView.bundleValue(for: "CFBundleShortVersionString"),
        buildNumber: String = SettingsView.bundleValue(for: "CFBundleVersion"),
        signOut: @escaping () throws -> Void = { try Auth.auth().signOut() },
        clearSessionDefaults: @escaping () -> Void = SettingsView.resetSessionDefaults,
        previewUserName: String? = nil
    ) {
        self.previewUserName = previewUserName
        self.appVersion = appVersion
        self.buildNumber = buildNumber
        self.signOut = signOut
        self.clearSessionDefaults = clearSessionDefaults
    }

    var body: some View {
        Form {
            Section {
                ProfileCard(name: userName(), code: userCode, isCodeVisible: $isCodeVisible, onCopy: copyCode)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
            }

            Section {
                rowButton(title: "Via Valle, 22 · Monteforte Irpino", subtitle: "Apri in Mappe", icon: "mappin.and.ellipse",
                          url: "https://maps.apple.com/?q=Palestra%20Sportilia&address=Via%20Valle%2022,%2083024%20Monteforte%20Irpino%20AV",
                          name: "Mappe")
                rowButton(title: "338 7731977", subtitle: "Chiama la palestra", icon: "phone.fill",
                          url: "tel:3387731977", name: "Telefono")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        socialChip("Instagram", icon: "camera.fill", url: "https://www.instagram.com/sportiliacentrofitness")
                        socialChip("Facebook", icon: "person.2.fill", url: "https://www.facebook.com/centrofitness.sportilia")
                        socialChip("TikTok", icon: "music.note", url: "https://www.tiktok.com/@palestrasportilia")
                        socialChip("Sito web", icon: "globe", url: "https://www.palestrasportilia.it")
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                sectionHeader("Palestra Sportilia")
            }

            Section {
                Button { showReportProblem = true } label: {
                    SettingsActionLabel(title: "Segnala un problema", icon: "exclamationmark.bubble")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(SportiliPalette.onSurface)
            } header: {
                sectionHeader("Scheda")
            }

            Section {
                versionRow("Versione", value: appVersion)
                versionRow("Build", value: buildNumber)
                Button(role: .destructive) {
                    isLogoutConfirmationPresented = true
                } label: {
                    SettingsActionLabel(title: "Esci", icon: "rectangle.portrait.and.arrow.right")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                        .foregroundStyle(SportiliPalette.onCriticalContainer)
                }
                .accessibilityIdentifier("settings-logout")
                .accessibilityHint("Richiede conferma prima di terminare la sessione")
            } header: {
                sectionHeader("App")
            }

            Section {
                Text("Made with ❤️ by Matteo Ercolino")
                    .font(SportiliTypography.bodySmall)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .listRowBackground(Color.clear)
            }
        }
        .font(SportiliTypography.body)
        .scrollContentBackground(.hidden)
        .background(SportiliPalette.background)
        .navigationTitle("Impostazioni")
        .navigationBarTitleDisplayMode(.large)
        .confirmationDialog(
            "Vuoi uscire da SportiliApp?",
            isPresented: $isLogoutConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Esci", role: .destructive, action: performLogout)
                .accessibilityIdentifier("confirm-logout")
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Per accedere di nuovo dovrai inserire il tuo codice.")
        }
        .alert(item: $presentedError) { error in
            Alert(
                title: Text(error.title),
                message: Text(error.message),
                dismissButton: .default(Text("OK"))
            )
        }
        .fullScreenCover(isPresented: $isLoggedOut) {
            LoginView()
        }
        .sheet(isPresented: $showReportProblem) {
            ReportProblemSheet(
                userCode: userCode,
                userName: userName(),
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
        .overlay(alignment: .bottom) {
            if showsCopied {
                Text("Codice copiato")
                    .font(SportiliTypography.label)
                    .foregroundStyle(SportiliPalette.onHeroSurface)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(SportiliPalette.heroSurface, in: Capsule())
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var userCode: String? { UserDefaults.standard.string(forKey: "code") }

    private func userName() -> String? {
        if let previewUserName { return previewUserName }
        // Preview and QA hosts run without Firebase: Auth.auth() would trap there.
        guard FirebaseApp.app() != nil else { return nil }
        return Auth.auth().currentUser?.displayName
    }

    private func copyCode() {
        guard let userCode, !userCode.isEmpty else { return }
        UIPasteboard.general.string = userCode
        UIAccessibility.post(notification: .announcement, argument: "Codice copiato")
        withAnimation { showsCopied = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { withAnimation { showsCopied = false } }
    }

    private func socialChip(_ title: String, icon: String, url: String) -> some View {
        Link(destination: URL(string: url)!) {
            Label(title, systemImage: icon)
                .font(SportiliTypography.labelSmall)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(SportiliPalette.surfaceMuted, in: Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(SportiliPalette.onSurface)
        .environment(\.openURL, OpenURLAction { destination in
            openURL(destination) { accepted in
                guard !accepted else { return }
                DispatchQueue.main.async { showLinkError(for: title) }
            }
            return .handled
        })
        .accessibilityHint("Apre \(title) fuori dall’app")
    }

    private func rowButton(title: String, subtitle: String, icon: String, url: String, name: String) -> some View {
        Link(destination: URL(string: url)!) {
            HStack(spacing: SportiliSpacing.small) {
                Image(systemName: icon)
                    .foregroundStyle(SportiliPalette.primary)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(SportiliTypography.label).foregroundStyle(SportiliPalette.onSurface)
                    Text(subtitle).font(SportiliTypography.bodySmall).foregroundStyle(SportiliPalette.onSurfaceMuted)
                }
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(SportiliTypography.metadata)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .environment(\.openURL, OpenURLAction { destination in
            openURL(destination) { accepted in
                guard !accepted else { return }
                DispatchQueue.main.async { showLinkError(for: name) }
            }
            return .handled
        })
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(SportiliTypography.label)
            .foregroundStyle(SportiliPalette.onSurfaceMuted)
            .textCase(nil)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func versionRow(_ title: String, value: String) -> some View {
        if sizeCategory.isAccessibilityCategory {
            VStack(alignment: .leading, spacing: SportiliSpacing.compact) {
                Text(title)
                Text(value).foregroundStyle(SportiliPalette.onSurfaceMuted)
            }
            .accessibilityElement(children: .combine)
        } else {
            LabeledContent {
                Text(value).foregroundStyle(SportiliPalette.onSurfaceMuted)
            } label: {
                Text(title).foregroundStyle(SportiliPalette.onSurface)
            }
        }
    }

    private func showLinkError(for name: String) {
        presentedError = PresentedError(
            title: "Link non disponibile",
            message: "Non è stato possibile aprire \(name). Riprova più tardi."
        )
    }

    private func performLogout() {
        do {
            try signOut()
            WorkoutSurface.clear()
            PhoneRestTimer.shared.stop()
            clearSessionDefaults()
            isLoggedOut = true
        } catch {
            presentedError = PresentedError(
                title: "Impossibile uscire",
                message: "La sessione non è stata chiusa. Riprova."
            )
        }
    }

    private static func bundleValue(for key: String) -> String {
        Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "—"
    }

    private static func resetSessionDefaults() {
        let defaults = UserDefaults.standard
        ["code", "isAdmin"].forEach(defaults.removeObject(forKey:))
    }
}

/// Dark profile card: initials, name and the access code with Mostra/Copia.
private struct ProfileCard: View {
    let name: String?
    let code: String?
    @Binding var isCodeVisible: Bool
    let onCopy: () -> Void

    private var initials: String {
        let parts = (name ?? "").split(separator: " ").prefix(2)
        let letters = parts.compactMap(\.first).map { String($0).uppercased() }.joined()
        return letters.isEmpty ? "S" : letters
    }

    private var hasCode: Bool { !(code ?? "").isEmpty }
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: SportiliSpacing.standard) {
            HStack(spacing: SportiliSpacing.standard) {
                Text(initials)
                    .font(SportiliTypography.titleLarge)
                    .foregroundStyle(SportiliPalette.onBrandAccent)
                    .frame(width: 52, height: 52)
                    .background(SportiliPalette.brandAccent, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name ?? "Il tuo profilo")
                        .font(SportiliTypography.titleLarge)
                        .foregroundStyle(SportiliPalette.onHeroSurface)
                    Text("Palestra Sportilia")
                        .font(SportiliTypography.bodySmall)
                        .foregroundStyle(SportiliPalette.onHeroMuted)
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Il tuo codice")
                    .font(SportiliTypography.labelSmall)
                    .foregroundStyle(SportiliPalette.onHeroMuted)
                Text(UserCodeCard.displayed(code: code, visible: isCodeVisible))
                    .font(.custom("Montserrat-Bold", size: 20, relativeTo: .title3))
                    .tracking(hasCode ? 2 : 0)
                    .foregroundStyle(SportiliPalette.onHeroSurface)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(isCodeVisible || !hasCode ? UserCodeCard.displayed(code: code, visible: true) : "Codice nascosto")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if hasCode {
                // Buttons on their own line: next to the code they squeezed it letter by letter.
                let buttons = dynamicTypeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: SportiliSpacing.small))
                    : AnyLayout(HStackLayout(spacing: SportiliSpacing.small))
                buttons {
                    Button { isCodeVisible.toggle() } label: {
                        Text(isCodeVisible ? "Nascondi" : "Mostra")
                            .fixedSize(horizontal: true, vertical: false)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .frame(minHeight: 44)
                            .foregroundStyle(SportiliPalette.onHeroSurface)
                            .background(SportiliPalette.onHeroSurface.opacity(0.22), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    Button(action: onCopy) {
                        HStack(spacing: 8) {
                            Image(systemName: "doc.on.doc").accessibilityHidden(true)
                            Text("Copia")
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .frame(minHeight: 44)
                        .foregroundStyle(SportiliPalette.onBrandAccent)
                        .background(SportiliPalette.brandAccent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                .font(SportiliTypography.label)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SportiliPalette.heroSurface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .environment(\.colorScheme, .dark)
    }
}

// At accessibility sizes, give the text the full row width below its symbols.
private struct SettingsActionLabel: View {
    let title: String
    let icon: String
    var isExternal = false
    @Environment(\.sizeCategory) private var sizeCategory

    var body: some View {
        if sizeCategory.isAccessibilityCategory {
            VStack(alignment: .leading, spacing: SportiliSpacing.small) {
                HStack {
                    Image(systemName: icon).accessibilityHidden(true)
                    Spacer()
                    externalIndicator
                }
                Text(title).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            HStack(alignment: .firstTextBaseline, spacing: SportiliSpacing.small) {
                Label(title, systemImage: icon)
                Spacer(minLength: SportiliSpacing.compact)
                externalIndicator
            }
        }
    }

    @ViewBuilder
    private var externalIndicator: some View {
        if isExternal {
            Image(systemName: "arrow.up.right")
                .font(SportiliTypography.metadata)
                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                .accessibilityHidden(true)
        }
    }
}

#Preview("Settings - Light") {
    NavigationStack {
        SettingsView(appVersion: "1.5.3", buildNumber: "15")
    }
}

#Preview("Settings - Dark") {
    NavigationStack {
        SettingsView(appVersion: "1.5.3", buildNumber: "15")
    }
    .preferredColorScheme(.dark)
}

#Preview("Settings - Accessibility text") {
    NavigationStack {
        SettingsView(appVersion: "1.5.3", buildNumber: "15")
    }
    .environment(\.sizeCategory, .accessibilityExtraExtraLarge)
}
