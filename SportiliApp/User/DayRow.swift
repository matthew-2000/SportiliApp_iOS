import SwiftUI

struct DayRow: View {
    let day: Giorno
    /// Position in the card (1, 2, 3…); shown as a badge when given.
    var position: Int? = nil
    var isLastOpened: Bool = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if !dynamicTypeSize.isAccessibilitySize {
                badge
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(day.name)
                    .font(SportiliTypography.title)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                if isLastOpened {
                    Text("Ultimo aperto")
                        .font(SportiliTypography.labelSmall)
                        .foregroundStyle(SportiliPalette.onWarningContainer)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(SportiliPalette.warningContainer, in: Capsule())
                }

                Text(details)
                    .font(SportiliTypography.bodySmall)
                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(SportiliPalette.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(SportiliPalette.surfaceMuted, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var badge: some View {
        if let position {
            Text("\(position)")
                .font(SportiliTypography.titleLarge)
                .foregroundStyle(isLastOpened ? SportiliPalette.onBrandAccent : SportiliPalette.primary)
                .frame(width: 44, height: 44)
                .background(isLastOpened ? SportiliPalette.brandAccent : SportiliPalette.surfaceMuted,
                            in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.title3.weight(.semibold))
                .foregroundStyle(SportiliPalette.primary)
                .frame(width: 44, height: 44)
        }
    }

    private var details: String {
        let groups = day.gruppiMuscolari.map(\.nome).joined(separator: ", ")
        let count = day.gruppiMuscolari.reduce(0) { $0 + $1.esercizi.count }
        let exercises = count == 1 ? "1 esercizio" : "\(count) esercizi"
        return groups.isEmpty ? exercises : "\(groups) · \(exercises)"
    }
}

#Preview("Giorno") {
    VStack {
        DayRow(day: PreviewData.giorno, position: 1, isLastOpened: true)
        DayRow(day: PreviewData.giorno, position: 2)
    }
    .padding()
}
