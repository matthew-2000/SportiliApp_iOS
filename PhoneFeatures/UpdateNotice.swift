//
//  UpdateNotice.swift
//  SportiliApp
//
//  Optional "update recommended" notice. It never blocks the app.
//  The trainer sets `appConfig/ios/latestBuild` (a number, the CFBundleVersion of the new
//  release) and optionally `appConfig/ios/storeURL` from the Firebase console.
//  Older app versions do not read this node.
//

import FirebaseCore
import FirebaseDatabase
import SwiftUI

enum UpdateNotice {
    static let configPath = "appConfig/ios"
    static let dismissedKey = "updateNotice.dismissedBuild"

    struct Recommendation: Equatable {
        let latestBuild: Int
        let storeURL: URL?
    }

    /// Show only when a newer build exists and the user has not already postponed that build.
    static func shouldRecommend(installed: Int?, latest: Int?, dismissed: Int) -> Bool {
        guard let installed, let latest else { return false }
        return latest > installed && latest > dismissed
    }

    static func parseBuild(_ value: Any?) -> Int? {
        let parsed: Int?
        switch value {
        case let number as NSNumber: parsed = number.intValue
        case let text as String: parsed = Int(text.trimmingCharacters(in: .whitespaces))
        default: parsed = nil
        }
        guard let parsed, parsed > 0 else { return nil }
        return parsed
    }

    static func parse(_ value: Any?) -> Recommendation? {
        guard let dict = value as? [String: Any], let build = parseBuild(dict["latestBuild"]) else { return nil }
        let url = (dict["storeURL"] as? String).flatMap(URL.init(string:)).flatMap { $0.scheme == "https" || $0.scheme == "itms-apps" ? $0 : nil }
        return Recommendation(latestBuild: build, storeURL: url)
    }

    static var installedBuild: Int? {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String).flatMap { Int($0) }
    }
}

/// Reads the recommendation once and shows a non-blocking, dismissible banner when useful.
struct UpdateNoticeModifier: ViewModifier {
    typealias Fetch = (@escaping (Any?) -> Void) -> Void

    var fetch: Fetch = UpdateNoticeModifier.firebaseFetch
    var installed: Int? = UpdateNotice.installedBuild
    var defaults: UserDefaults = .standard

    @State private var recommendation: UpdateNotice.Recommendation?
    @State private var didCheck = false
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content
            .onAppear(perform: check)
            .overlay(alignment: .bottom) {
                if let recommendation {
                    UpdateBanner(
                        canOpenStore: recommendation.storeURL != nil,
                        onUpdate: {
                            let url = recommendation.storeURL
                            postpone()
                            if let url { openURL(url) }
                        },
                        onLater: { postpone() }
                    )
                    // Above the tab bar and the rest-timer bar.
                    .padding(.horizontal, SportiliSpacing.standard)
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.25), value: recommendation?.latestBuild)
    }

    private func check() {
        guard !didCheck else { return }
        didCheck = true
        fetch { value in
            DispatchQueue.main.async {
                guard let found = UpdateNotice.parse(value),
                      UpdateNotice.shouldRecommend(installed: installed, latest: found.latestBuild,
                                                   dismissed: defaults.integer(forKey: UpdateNotice.dismissedKey))
                else { return }
                recommendation = found
            }
        }
    }

    private func postpone() {
        if let build = recommendation?.latestBuild { defaults.set(build, forKey: UpdateNotice.dismissedKey) }
        recommendation = nil
    }

    static func firebaseFetch(_ completion: @escaping (Any?) -> Void) {
        // QA hosts and previews never configure Firebase: stay silent there.
        guard FirebaseApp.app() != nil else { completion(nil); return }
        Database.database().reference(withPath: UpdateNotice.configPath)
            .observeSingleEvent(of: .value, with: { completion($0.value) }, withCancel: { _ in completion(nil) })
    }
}

extension View {
    func updateNotice() -> some View { modifier(UpdateNoticeModifier()) }
}

/// Info-coloured card that never blocks the app: "Aggiorna" or close ("Più tardi").
private struct UpdateBanner: View {
    let canOpenStore: Bool
    let onUpdate: () -> Void
    let onLater: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: SportiliSpacing.small) {
            Image(systemName: "arrow.down.app.fill")
                .font(.title2)
                .foregroundStyle(SportiliPalette.onInfoContainer)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Aggiornamento disponibile")
                    .font(SportiliTypography.label)
                Text(canOpenStore ? "Puoi aggiornare ora o più tardi." : "Trovi la nuova versione sull'App Store.")
                    .font(SportiliTypography.bodySmall)
            }
            .foregroundStyle(SportiliPalette.onInfoContainer)
            Spacer(minLength: 0)
            if canOpenStore {
                Button("Aggiorna", action: onUpdate)
                    .font(SportiliTypography.label)
                    .buttonStyle(.borderedProminent)
                    .tint(SportiliPalette.onInfoContainer)
            }
            Button(action: onLater) {
                Image(systemName: "xmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(SportiliPalette.onInfoContainer)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel("Più tardi")
        }
        .padding(.leading, SportiliSpacing.standard)
        .padding(.vertical, 6)
        .background(SportiliPalette.infoContainer, in: RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
        .accessibilityElement(children: .contain)
    }
}
