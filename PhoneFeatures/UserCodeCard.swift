//
//  UserCodeCard.swift
//  SportiliApp
//
//  Shows the access code used to log in, hidden until the user taps "Mostra" (as on Android).
//

import SwiftUI

struct UserCodeCard: View {
    let code: String?
    @State private var isVisible = false

    static func displayed(code: String?, visible: Bool) -> String {
        guard let code, !code.isEmpty else { return "Codice non disponibile" }
        return visible ? code : "••••••"
    }

    private var hasCode: Bool { !(code ?? "").isEmpty }

    var body: some View {
        HStack(alignment: .center, spacing: SportiliSpacing.standard) {
            VStack(alignment: .leading, spacing: SportiliSpacing.compact) {
                Text("Il tuo codice")
                    .font(SportiliTypography.bodySmall)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                Text(Self.displayed(code: code, visible: isVisible))
                    .font(SportiliTypography.label)
                    .foregroundStyle(SportiliPalette.onSurface)
                    .textSelection(.enabled)
                    .accessibilityLabel(isVisible || !hasCode ? Self.displayed(code: code, visible: true) : "Codice nascosto")
            }
            Spacer(minLength: SportiliSpacing.compact)
            Button(isVisible ? "Nascondi" : "Mostra") { isVisible.toggle() }
                .disabled(!hasCode)
                .accessibilityHint(isVisible ? "Nasconde il codice di accesso" : "Mostra il codice di accesso")
        }
        .padding(SportiliSpacing.standard)
        .background(SportiliPalette.surface)
        .clipShape(RoundedRectangle(cornerRadius: SportiliShape.control, style: .continuous))
    }
}
