//
//  WorkoutIssueReport.swift
//  SportiliApp
//
//  "Segnala un problema": same node and fields as the Android app
//  (`workoutIssueReports/{id}`), read by the trainer in the Android admin.
//

import FirebaseDatabase
import SwiftUI

struct WorkoutIssueReport: Equatable {
    var id: String
    let userCode: String
    let userName: String
    let message: String
    let createdAt: Int64
    var resolved = false

    /// Field names match Android's `WorkoutIssueReport`; `resolutionNote` is left to the admin.
    var firebaseValue: [String: Any] {
        ["id": id, "userCode": userCode, "userName": userName, "message": message,
         "createdAt": createdAt, "resolved": resolved]
    }

    enum ValidationError: Error, Equatable { case emptyMessage, missingCode }

    static func make(message: String, userCode: String?, userName: String?,
                     now: Date = Date()) -> Result<WorkoutIssueReport, ValidationError> {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .failure(.emptyMessage) }
        guard let code = userCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty
        else { return .failure(.missingCode) }
        return .success(WorkoutIssueReport(id: "", userCode: code, userName: userName ?? "", message: trimmed,
                                           createdAt: Int64(now.timeIntervalSince1970 * 1000)))
    }
}

/// Sends a report; injectable so previews and tests never touch Firebase.
struct WorkoutIssueReportSender {
    var send: (WorkoutIssueReport, @escaping (Bool) -> Void) -> Void

    static let firebase = WorkoutIssueReportSender { report, completion in
        let ref = Database.database().reference(withPath: "workoutIssueReports").childByAutoId()
        var stored = report
        stored.id = ref.key ?? UUID().uuidString
        ref.setValue(stored.firebaseValue) { error, _ in completion(error == nil) }
    }
}

enum ReportOutcome: Equatable {
    case sent
    /// No server confirmation in time (typically offline): Firebase keeps the write queued
    /// and delivers it on reconnection, so it must not be submitted again.
    case queued
    case failed
}

extension WorkoutIssueReportSender {
    /// Resolves exactly once: the first of the server confirmation and the timeout wins.
    func submit(_ report: WorkoutIssueReport,
                timeout: TimeInterval = 5,
                schedule: (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
                },
                completion: @escaping (ReportOutcome) -> Void) {
        var finished = false
        let finish: (ReportOutcome) -> Void = { outcome in
            DispatchQueue.main.async {
                guard !finished else { return }
                finished = true
                completion(outcome)
            }
        }
        send(report) { ok in finish(ok ? .sent : .failed) }
        schedule(timeout) { finish(.queued) }
    }
}

struct ReportProblemSheet: View {
    let userCode: String?
    let userName: String?
    var sender: WorkoutIssueReportSender = .firebase
    /// `true` when the report is queued and will be delivered once the device is online again.
    var onSent: (_ queued: Bool) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @State private var message = ""
    @State private var isSending = false
    @State private var errorMessage: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Messaggio", text: $message, axis: .vertical)
                        .lineLimit(4...10)
                        .focused($isFocused)
                        .accessibilityHint("Descrivi cosa non funziona nella tua scheda")
                } header: {
                    Text("Descrivi cosa non funziona nella tua scheda. Il trainer riceverà la segnalazione.")
                        .font(SportiliTypography.bodySmall)
                        .textCase(nil)
                } footer: {
                    if let errorMessage {
                        Text(errorMessage)
                            .font(SportiliTypography.bodySmall)
                            .foregroundStyle(SportiliPalette.onCriticalContainer)
                    }
                }
            }
            .navigationTitle("Segnala un problema")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annulla") { dismiss() }.disabled(isSending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending { ProgressView() } else { Button("Invia", action: submit) }
                }
            }
            .interactiveDismissDisabled(isSending)
            .onAppear { isFocused = true }
        }
    }

    private func submit() {
        guard !isSending else { return }
        switch WorkoutIssueReport.make(message: message, userCode: userCode, userName: userName) {
        case .failure(.emptyMessage):
            errorMessage = "Inserisci una descrizione del problema."
        case .failure(.missingCode):
            errorMessage = "Codice utente non disponibile. Effettua di nuovo l'accesso."
        case .success(let report):
            isSending = true
            errorMessage = nil
            sender.submit(report) { outcome in
                isSending = false
                switch outcome {
                case .sent: onSent(false); dismiss()
                case .queued: onSent(true); dismiss()
                case .failed: errorMessage = "Invio non riuscito. Controlla la connessione e riprova."
                }
            }
        }
    }
}
