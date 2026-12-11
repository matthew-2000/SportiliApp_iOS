//
//  TimerSheet.swift
//  SportiliApp
//
//  Recovery timer sheet and rest-time parsing.
//

import SwiftUI
import UIKit
import SwiftToast
import Charts

// MARK: - Timer Sheet

struct TimerSheet: View {
    @State private var exerciseName: String?
    private let riposo: String
    private static let fallbackDuration = 60

    private struct ParseResult {
        let seconds: Int
        let usedFallback: Bool
    }

    @Environment(\.dismiss) private var dismiss
    @ScaledMetric(relativeTo: .largeTitle) private var preferredGaugeSize: CGFloat = 220
    @State private var timeRemaining: Int
    @State private var totalTime: Int
    @State private var showsFallbackWarning: Bool
    @ObservedObject private var rest = PhoneRestTimer.shared
    @State private var timerIsActive = false
    @State private var timerPaused = false
    @State private var timer: Timer?

    init(riposo: String, exerciseName: String? = nil) {
        self.riposo = riposo
        _exerciseName = State(initialValue: exerciseName)
        let parsed = TimerSheet.parseRiposoResult(riposo)
        _timeRemaining = State(initialValue: parsed.seconds)
        _totalTime = State(initialValue: parsed.seconds)
        _showsFallbackWarning = State(initialValue: parsed.usedFallback)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                let ring = min(preferredGaugeSize + 20, geometry.size.width - 64)
                ScrollView {
                    VStack(spacing: SportiliSpacing.standard) {
                        VStack(spacing: 4) {
                            Text("Recupero")
                                .font(SportiliTypography.headline)
                            if let name = exerciseName {
                                Text(name)
                                    .font(SportiliTypography.body)
                                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                                    .multilineTextAlignment(.center)
                            }
                        }

                        ZStack {
                            Circle().stroke(SportiliPalette.surfaceMuted, lineWidth: 14)
                            Circle()
                                .trim(from: 0, to: CGFloat(timeRemaining) / CGFloat(max(totalTime, 1)))
                                .stroke(SportiliPalette.brandAccent, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .animation(.linear(duration: 0.25), value: timeRemaining)
                                .accessibilityHidden(true)
                            VStack(spacing: 2) {
                                Text(formatTime(timeRemaining))
                                    .font(.custom("Montserrat-Bold", size: 52, relativeTo: .largeTitle))
                                    .monospacedDigit()
                                    .minimumScaleFactor(0.5)
                                    .lineLimit(1)
                                Text("di \(formatTime(totalTime))")
                                    .font(SportiliTypography.bodySmall)
                                    .foregroundStyle(SportiliPalette.onSurfaceMuted)
                            }
                            .padding(.horizontal, 24)
                        }
                        .frame(width: ring, height: ring)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Tempo di recupero rimanente")
                        .accessibilityValue(formatTime(timeRemaining))
                        .padding(.vertical, SportiliSpacing.small)

                        HStack(spacing: 20) {
                            adjustButton("−15″", label: "Togli 15 secondi") { adjust(by: -15) }
                            playPauseButton
                            adjustButton("+15″", label: "Aggiungi 15 secondi") { adjust(by: 15) }
                        }

                        Text(timerStatus)
                            .font(SportiliTypography.bodySmall)
                            .foregroundStyle(SportiliPalette.onSurfaceMuted)

                        Button("Reimposta", action: resetTimer)
                            .font(SportiliTypography.label)
                            .tint(SportiliPalette.primary)
                            .disabled(!timerIsActive && timeRemaining == totalTime)

                        VStack(alignment: .leading, spacing: SportiliSpacing.small) {
                            Text("Durata")
                                .font(SportiliTypography.label)
                                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(durationOptions, id: \.self) { seconds in
                                        durationChip(seconds)
                                    }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)

                        VStack(alignment: .leading, spacing: 6) {
                            if showsFallbackWarning {
                                Label("Recupero non riconosciuto: il timer parte da 1 minuto.", systemImage: "info.circle")
                            }
                            Label("Il recupero continua fuori dall’app.", systemImage: "bell")
                            if !rest.message.isEmpty {
                                Text(rest.message)
                            }
                        }
                        .font(SportiliTypography.bodySmall)
                        .foregroundStyle(SportiliPalette.onInfoContainer)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(SportiliSpacing.standard)
                        .background(SportiliPalette.infoContainer,
                                    in: RoundedRectangle(cornerRadius: SportiliShape.container, style: .continuous))
                    }
                    .frame(maxWidth: 520)
                    .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .center)
                    .padding(SportiliSpacing.section)
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Chiudi", action: dismiss.callAsFunction)
                        .font(SportiliTypography.body)
                }
            }
            .onAppear {
                rest.isTimerPresented = true
                rest.refreshAuthorization()
                rest.reconcile()
                if rest.remaining > 0 {
                    exerciseName = rest.exerciseName ?? exerciseName
                    timeRemaining = rest.remaining
                    totalTime = rest.duration
                    showsFallbackWarning = false
                    timerIsActive = true
                    observeDeadline()
                } else if rest.completedAt != nil, exerciseName == nil {
                    exerciseName = rest.exerciseName
                    totalTime = max(rest.duration, 1)
                    timeRemaining = 0
                    showsFallbackWarning = false
                }
            }
            .onChange(of: rest.deadline) { deadline in
                guard deadline != nil, rest.remaining > 0 else { return }
                exerciseName = rest.exerciseName ?? exerciseName
                timeRemaining = rest.remaining
                totalTime = rest.duration
                showsFallbackWarning = false
                timerIsActive = true
                timerPaused = false
                observeDeadline()
            }
            .onDisappear {
                rest.isTimerPresented = false
                timer?.invalidate()
                timer = nil
            }
        }
    }

    private var prescribedDuration: Int { Self.parseRiposoResult(riposo).seconds }

    private var durationOptions: [Int] {
        var options = [60, 90, 120, 180]
        if !showsFallbackWarning, !options.contains(prescribedDuration) { options.append(prescribedDuration) }
        return options.sorted()
    }

    private var playPauseButton: some View {
        Button(action: timerIsActive ? pauseTimer : startTimer) {
            Image(systemName: timerIsActive ? "pause.fill" : "play.fill")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(SportiliPalette.onBrandAccent)
                .frame(width: 76, height: 76)
                .background(SportiliPalette.brandAccent, in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(timerIsActive ? "Pausa" : (timerPaused ? "Riprendi" : "Avvia"))
    }

    private func adjustButton(_ title: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(SportiliTypography.label)
                .frame(width: 64, height: 52)
                .background(SportiliPalette.surfaceMuted, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func durationChip(_ seconds: Int) -> some View {
        let selected = totalTime == seconds
        let isPrescribed = seconds == prescribedDuration && !showsFallbackWarning
        return Button { setDuration(seconds) } label: {
            Text(isPrescribed ? "\(formatTime(seconds)) · scheda" : formatTime(seconds))
                .font(SportiliTypography.label)
                .padding(.horizontal, 14)
                .frame(minHeight: 40)
                .foregroundStyle(selected ? SportiliPalette.onBrandAccent : SportiliPalette.onSurface)
                .background(selected ? SportiliPalette.brandAccent : SportiliPalette.surfaceMuted, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var timerStatus: String {
        if timerIsActive { return "Timer in corso" }
        if timerPaused { return "Timer in pausa" }
        if timeRemaining == totalTime { return "Tocca ▶ per iniziare il recupero" }
        return "Recupero terminato"
    }

    /// ±15″: changes the remaining time and, if running, restarts the shared timer from the new value.
    private func adjust(by delta: Int) {
        let next = min(3600, max(5, timeRemaining + delta))
        totalTime = max(totalTime, next)
        timeRemaining = next
        if timerIsActive {
            rest.start(seconds: next, total: totalTime, exerciseName: exerciseName)
            observeDeadline()
        }
    }

    private func setDuration(_ seconds: Int) {
        let wasActive = timerIsActive
        rest.stop(); timer?.invalidate(); timer = nil
        totalTime = seconds; timeRemaining = seconds
        timerIsActive = false; timerPaused = false
        if wasActive { startTimer() }
    }

    func startTimer() {
        guard !timerIsActive else { return }
        if timeRemaining == 0 { timeRemaining = totalTime }
        rest.start(seconds: timeRemaining, total: totalTime, exerciseName: exerciseName)
        timerIsActive = true; timerPaused = false
        observeDeadline()
    }
    private func observeDeadline() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { _ in
            Task { @MainActor in
            let next = rest.remaining
            if next != timeRemaining { timeRemaining = next; announceTimeIfNeeded() }
            if next == 0 { timer?.invalidate(); timer = nil; timerIsActive = false; rest.reconcile() }
            }
        }
    }
    func pauseTimer() {
        timeRemaining = rest.remaining
        rest.stop(); timer?.invalidate(); timer = nil
        timerIsActive = false; timerPaused = true
    }
    func resetTimer() {
        rest.stop(); timer?.invalidate(); timer = nil
        timeRemaining = totalTime; timerIsActive = false; timerPaused = false
    }

    private func announceTimeIfNeeded() {
        guard timeRemaining == 10 || timeRemaining == 5 else { return }
        UIAccessibility.post(
            notification: .announcement,
            argument: "\(timeRemaining) secondi rimanenti"
        )
    }

    func formatTime(_ time: Int) -> String {
        let minutes = time / 60
        let seconds = time % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    static func parseRiposo(_ riposo: String) -> Int {
        parseRiposoResult(riposo).seconds
    }

    private static func parseRiposoResult(_ riposo: String) -> ParseResult {
        let cleaned = riposo
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()

        if cleaned.isEmpty {
            return ParseResult(seconds: fallbackDuration, usedFallback: true)
        }

        if let quoteSeconds = parseQuoteFormat(cleaned) {
            return ParseResult(seconds: quoteSeconds, usedFallback: false)
        }

        if let colonSeconds = parseColonFormat(cleaned) {
            return ParseResult(seconds: colonSeconds, usedFallback: false)
        }

        if let letterSeconds = parseLetterFormat(cleaned) {
            return ParseResult(seconds: letterSeconds, usedFallback: false)
        }

        if let pureSeconds = Int(cleaned), pureSeconds > 0 {
            return ParseResult(seconds: pureSeconds, usedFallback: false)
        }

        return ParseResult(seconds: fallbackDuration, usedFallback: true)
    }

    private static func parseQuoteFormat(_ value: String) -> Int? {
        let splitByQuote = value.split(separator: "'")
        guard splitByQuote.count == 2 else { return nil }

        let minutes = Int(splitByQuote[0].trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let secondsString = splitByQuote[1]
            .replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let seconds = Int(secondsString) ?? 0
        let total = minutes * 60 + seconds
        return total > 0 ? total : nil
    }

    private static func parseColonFormat(_ value: String) -> Int? {
        let components = value.split(separator: ":")
        guard components.count == 2 else { return nil }
        guard let minutes = Int(components[0]),
              let seconds = Int(components[1]) else { return nil }
        let total = minutes * 60 + seconds
        return total > 0 ? total : nil
    }

    private static func parseLetterFormat(_ value: String) -> Int? {
        // Supporta "2m 30s", "2m", "30s"
        let minutePattern = #"(\d+)\s*m"#
        let secondPattern = #"(\d+)\s*s"#

        let minutes = firstMatchInt(value: value, pattern: minutePattern) ?? 0
        let seconds = firstMatchInt(value: value, pattern: secondPattern) ?? 0
        let total = minutes * 60 + seconds
        return total > 0 ? total : nil
    }

    private static func firstMatchInt(value: String, pattern: String) -> Int? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(location: 0, length: value.utf16.count)
        guard let match = regex.firstMatch(in: value, range: range),
              let matchRange = Range(match.range(at: 1), in: value) else {
            return nil
        }
        return Int(value[matchRange])
    }

}
