import SwiftUI

// Watch uses the same warm palette as iPhone (dark hero surfaces, orange accent), with native type and scalable controls.
enum WatchStyle {
    static let accent = Color(red: 1, green: 0.54, blue: 0)
    static let success = Color(red: 0.42, green: 0.84, blue: 0.50)
    static let surface = Color(red: 0.11, green: 0.09, blue: 0.08)
    static let raised = Color(red: 0.18, green: 0.15, blue: 0.12)
    static let warmSurface = Color(red: 0.30, green: 0.18, blue: 0.08)
    static let track = Color.white.opacity(0.12)
    static var card: LinearGradient {
        LinearGradient(colors: [raised, surface], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static var accentCard: LinearGradient {
        LinearGradient(colors: [warmSurface, Color(red: 0.16, green: 0.11, blue: 0.07)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
}

struct WatchSectionTitle: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.caption2.weight(.bold)).tracking(0.6).foregroundStyle(WatchStyle.accent)
    }
}

extension View {
    func watchCard(accented: Bool = false) -> some View {
        listRowBackground(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(accented ? WatchStyle.accentCard : WatchStyle.card))
    }
}

// Ring shared by day badges, exercise progress and the rest timer.
struct WatchRing: View {
    let fraction: Double
    var lineWidth: CGFloat = 4
    var color: Color = WatchStyle.accent
    var body: some View {
        ZStack {
            Circle().stroke(WatchStyle.track, lineWidth: lineWidth)
            Circle().trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
    }
}

struct WatchNumberBadge: View {
    let number: Int
    var fraction: Double = 0
    var body: some View {
        ZStack {
            WatchRing(fraction: fraction, lineWidth: 3, color: fraction >= 1 ? WatchStyle.success : WatchStyle.accent)
            if fraction >= 1 {
                Image(systemName: "checkmark").font(.system(.body, design: .rounded, weight: .bold)).foregroundStyle(WatchStyle.success)
            } else {
                Text(number, format: .number.precision(.integerLength(2)))
                    .font(.system(.body, design: .rounded, weight: .bold))
                    .foregroundStyle(WatchStyle.accent)
            }
        }
        .frame(width: 38, height: 38)
        .accessibilityHidden(true)
    }
}

// Primary call to action: filled orange capsule with dark text, like the iPhone buttons.
struct WatchPrimaryButtonStyle: ButtonStyle {
    var color: Color = WatchStyle.accent
    var text: Color = .black
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(text)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(color.opacity(configuration.isPressed ? 0.75 : 1), in: Capsule())
    }
}

extension View {
    // A row that is a full-bleed primary button, without the List card behind it.
    func watchPrimaryRow() -> some View {
        listRowBackground(Color.clear).listRowInsets(EdgeInsets())
    }
}

// Keep user-facing sync wording separate from stored receipts and transport errors.
enum WatchRecordingText {
    static func title(for status: WatchReceiptStatus?) -> String {
        switch status {
        case nil: "In attesa di invio"
        case .delivered: "Ricevuti da iPhone"
        case .saved: "Pesi salvati"
        case .retry: "Invio da riprovare"
        case .rejected: "Invio bloccato"
        case .conflict: "Controlla su iPhone"
        }
    }
    static func message(for item: WatchQueueItem, activeBinding: String?) -> String {
        if item.needsSync && item.recording.binding != activeBinding {
            return "L’accesso su iPhone è cambiato. Questi pesi restano sul Watch."
        }
        switch item.receipt?.status {
        case nil: return "Solo sul Watch. L’invio riparte quando l’iPhone è disponibile."
        case .delivered: return "Ricevuto dall’iPhone. Salvataggio non ancora confermato."
        case .saved: return "Salvataggio confermato."
        case .retry: return "Salvataggio non riuscito. Controlla internet su iPhone e tocca Riprova invio."
        case .rejected: return "Invio bloccato: l’accesso su iPhone è cambiato. I pesi restano qui."
        case .conflict: return "Questa registrazione è diversa su iPhone. Controlla lo storico dei pesi."
        }
    }
}
