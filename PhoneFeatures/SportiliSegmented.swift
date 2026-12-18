//
//  SportiliSegmented.swift
//  SportiliApp
//
//  Segmented choice in the app palette, in place of the grey system control.
//

import SwiftUI

struct SportiliSegmented<Value: Hashable>: View {
    let title: String
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options.indices, id: \.self) { index in
                let option = options[index]
                let selected = option.value == selection
                Button {
                    withAnimation(.easeOut(duration: 0.15)) { selection = option.value }
                } label: {
                    Text(option.label)
                        .font(SportiliTypography.label)
                        .foregroundStyle(selected ? SportiliPalette.onPrimary : SportiliPalette.onSurfaceMuted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .padding(.horizontal, 6)
                        .background {
                            if selected { Capsule().fill(SportiliPalette.primary) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.borderless)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(4)
        .background(SportiliPalette.surfaceMuted, in: Capsule())
        .opacity(isEnabled ? 1 : 0.5)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }
}

/// Compact secondary action ("Usa ultimo peso"), warm chip instead of a full-width button.
struct SportiliChipButton: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(SportiliTypography.labelSmall)
                .foregroundStyle(SportiliPalette.onWarningContainer)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(SportiliPalette.warningContainer, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }
}
