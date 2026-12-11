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
    private static let fallbackDuration = 60

    private struct ParseResult {
        let seconds: Int
        let usedFallback: Bool
    }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var preferredGaugeSize: CGFloat = 220
    @State private var timeRemaining: Int
    @State private var totalTime: Int
    @State private var showsFallbackWarning: Bool
    @ObservedObject private var rest = PhoneRestTimer.shared
    @State private var timerIsActive = false
    @State private var timerPaused = false
    @State private var timer: Timer?

    init(riposo: String, exerciseName: String? = nil) {
        _exerciseName = State(initialValue: exerciseName)
        let parsed = TimerSheet.parseRiposoResult(riposo)
        _timeRemaining = State(initialValue: parsed.seconds)
        _totalTime = State(initialValue: parsed.seconds)
        _showsFallbackWarning = State(initialValue: parsed.usedFallback)
    }

    var body: some View {
        NavigationStack {
            GeometryReader { geometry in
                ScrollView {
                    VStack(spacing: SportiliSpacing.section) {
                        Text("Tempo di recupero")
                            .font(SportiliTypography.headline)
                            .multilineTextAlignment(.center)

                        if let name = exerciseName {
                            Text(name)
                                .font(SportiliTypography.body)
                                .foregroundStyle(SportiliPalette.onSurfaceMuted)
                                .multilineTextAlignment(.center)
                        }

                        if showsFallbackWarning {
                            Label("Recupero non riconosciuto: il timer partirà da 1 minuto.", systemImage: "info.circle")
                                .font(SportiliTypography.bodySmall)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }

                        ZStack {
                            Circle().stroke(SportiliPalette.surfaceMuted, lineWidth: 12)
                            Circle()
                                .trim(from: 0, to: CGFloat(timeRemaining) / CGFloat(max(totalTime, 1)))
                                .stroke(SportiliPalette.primary, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .accessibilityHidden(true)

                            Text(formatTime(timeRemaining))
                                .font(SportiliTypography.headline)
                                .monospacedDigit()
                                .minimumScaleFactor(0.65)
                        }
                        .frame(
                            width: min(preferredGaugeSize, geometry.size.width - 64),
                            height: min(preferredGaugeSize, geometry.size.width - 64)
                        )
                        .accessibilityLabel("Tempo di recupero rimanente")
                        .accessibilityValue(formatTime(timeRemaining))
                        .padding(.vertical, SportiliSpacing.standard)

                        Text(rest.message).font(.caption)
                        Text("Il recupero continua fuori dall’app.").font(.caption)
                        Text(timerStatus)
                            .font(SportiliTypography.body)
                            .foregroundStyle(.secondary)

                        if dynamicTypeSize.isAccessibilitySize {
                            VStack(spacing: SportiliSpacing.small) { timerButtons }
                        } else {
                            ViewThatFits(in: .horizontal) {
                                HStack(spacing: SportiliSpacing.standard) { timerButtons }
                                VStack(spacing: SportiliSpacing.small) { timerButtons }
                            }
                        }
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

    @ViewBuilder
    private var timerButtons: some View {
        if timerIsActive {
            timerButton(title: "Pausa", systemImage: "pause.circle.fill", prominent: true, action: pauseTimer)
            timerButton(title: "Reimposta", systemImage: "gobackward", prominent: false, action: resetTimer)
        } else {
            timerButton(
                title: timerPaused ? "Riprendi" : "Avvia",
                systemImage: "play.circle.fill",
                prominent: true,
                action: startTimer
            )
            timerButton(title: "Reimposta", systemImage: "gobackward", prominent: false, action: resetTimer)
                .disabled(timeRemaining == totalTime)
        }
    }

    private var timerStatus: String {
        if timerIsActive { return "Timer in corso" }
        if timerPaused { return "Timer in pausa" }
        if timeRemaining == totalTime { return "Tocca Avvia per iniziare il recupero" }
        return "Recupero terminato"
    }

    @ViewBuilder
    private func timerButton(
        title: String,
        systemImage: String,
        prominent: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let button = Button(action: action) {
            Label(title, systemImage: systemImage)
                .font(SportiliTypography.label)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 112, minHeight: 44)
        }
        if prominent {
            button.buttonStyle(.borderedProminent).tint(SportiliPalette.primary)
        } else {
            button.buttonStyle(.bordered).tint(SportiliPalette.primary)
        }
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
