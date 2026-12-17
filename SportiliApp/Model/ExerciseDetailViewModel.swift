import Foundation
import FirebaseDatabase

enum ExerciseDataError: Error, LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let msg): return msg
        }
    }
}

struct UserExerciseData {
    var noteUtente: String?
    var weightLogs: [String: WeightLog]

    init(noteUtente: String? = nil, weightLogs: [String: WeightLog] = [:]) {
        self.noteUtente = noteUtente
        self.weightLogs = weightLogs
    }

    var hasContent: Bool {
        let hasNote = !(noteUtente?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
        return hasNote || !weightLogs.isEmpty
    }

    var sortedWeightLogs: [WeightLog] {
        weightLogs.values.sorted { $0.timestamp < $1.timestamp }
    }
}

final class ExerciseDetailViewModel: ObservableObject {
    @Published private(set) var exerciseData: [String: UserExerciseData]
    @Published private(set) var weightSessions: [String: [WorkoutWeightSession]] = [:]
    @Published private(set) var weightSessionsError: String?
    @Published private(set) var exerciseDataError: String?
    // Companion snapshots wait for initial history hydration instead of replacing cached weights with empties.
    private(set) var hasLoadedExerciseData = false
    private(set) var hasLoadedWeightSessions = false

    let userCode: String

    private let autoObserve: Bool
    private var reference: DatabaseReference?
    private var handle: DatabaseHandle?
    private var sessionsReference: DatabaseReference?
    private var sessionsHandle: DatabaseHandle?
    private var sessionsGeneration = 0

    init(
        userCode: String,
        autoObserve: Bool = true,
        initialData: [String: UserExerciseData] = [:],
        initialSessions: [String: [WorkoutWeightSession]] = [:]
    ) {
        self.userCode = userCode
        self.autoObserve = autoObserve
        self.exerciseData = initialData
        self.weightSessions = initialSessions

        if autoObserve, !userCode.isEmpty {
            startObservingExerciseData()
            observeWeightSessions()
        }
    }

    deinit {
        stopObservingExerciseData()
        if let sessionsHandle { sessionsReference?.removeObserver(withHandle: sessionsHandle) }
    }

    func exerciseKey(from name: String) -> String {
        let canonical = Self.makeExerciseKey(from: name)
        if exerciseData[canonical] != nil { return canonical }
        let legacy = Self.makeLegacyExerciseKey(from: name)
        return exerciseData[legacy] != nil ? legacy : canonical
    }

    static func makeExerciseKey(from name: String) -> String {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased(with: Locale(identifier: "en_US_POSIX"))
            .precomposedStringWithCanonicalMapping
        let folded = normalized.folding(options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX"))
        let sanitized = folded.replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        if !sanitized.isEmpty {
            return sanitized
        }
        return "exercise_u_\(fnv1a64(normalized))"
    }

    private static func makeLegacyExerciseKey(from name: String) -> String {
        let normalized = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let sanitized = normalized.replacingOccurrences(of: "[^a-z0-9]+", with: "_", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "_"))
        if !sanitized.isEmpty { return sanitized }
        return "exercise_\(name.trimmingCharacters(in: .whitespacesAndNewlines).hashValue)"
    }

    private static func fnv1a64(_ value: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in value.utf8 {
            hash = (hash ^ UInt64(byte)) &* 0x100000001b3
        }
        return String(format: "%016llx", hash)
    }

    /// False until both Firebase listeners answered once; fixtures are loaded from the start.
    var isLoaded: Bool { !autoObserve || userCode.isEmpty || (hasLoadedExerciseData && hasLoadedWeightSessions) }

    func data(for key: String) -> UserExerciseData? {
        exerciseData[key]
    }

    func retryWeightSessions() {
        guard autoObserve, !userCode.isEmpty else { return }
        observeWeightSessions()
    }

    private func observeWeightSessions() {
        hasLoadedWeightSessions = false
        sessionsGeneration += 1
        let generation = sessionsGeneration
        if let sessionsHandle { sessionsReference?.removeObserver(withHandle: sessionsHandle) }
        let ref = Database.database().reference().child("users").child(userCode).child("weightSessions")
        sessionsReference = ref
        weightSessionsError = nil
        sessionsHandle = ref.observe(.value, with: { [weak self] snapshot in
            var result: [String: [WorkoutWeightSession]] = [:]
            for case let exercise as DataSnapshot in snapshot.children {
                let sessions = exercise.children.compactMap { child -> WorkoutWeightSession? in
                    guard let child = child as? DataSnapshot else { return nil }
                    return WorkoutWeightSession.parse(id: child.key, value: child.value)
                }.sorted { $0.timestamp == $1.timestamp ? $0.id < $1.id : $0.timestamp < $1.timestamp }
                if !sessions.isEmpty { result[exercise.key] = sessions }
            }
            DispatchQueue.main.async {
                guard let self, self.sessionsGeneration == generation else { return }
                self.hasLoadedWeightSessions = true
                self.weightSessions = result
                self.weightSessionsError = nil
            }
        }, withCancel: { [weak self] _ in
            DispatchQueue.main.async {
                guard let self, self.sessionsGeneration == generation else { return }
                self.hasLoadedWeightSessions = true
                self.weightSessionsError = "Impossibile aggiornare gli allenamenti con serie. Riprova."
            }
        })
    }

    func saveWeightSession(for key: String, session: WorkoutWeightSession,
                           completion: @escaping (Result<Void, ExerciseDataError>) -> Void) {
        guard !userCode.isEmpty, Self.isValidFirebaseKey(key), Self.isValidFirebaseKey(session.id), session.isValid else {
            completion(.failure(.message("Controlla ripetizioni e pesi di tutte le serie.")))
            return
        }
        let ref = Database.database().reference().child("users").child(userCode)
            .child("weightSessions").child(key).child(session.id)
        ref.setValue(session.firebaseValue) { [weak self] error, _ in
            DispatchQueue.main.async {
                if let error { completion(.failure(.message(error.localizedDescription))); return }
                var sessions = self?.weightSessions[key] ?? []
                sessions.removeAll { $0.id == session.id }
                sessions.append(session)
                self?.weightSessions[key] = sessions.sorted { $0.timestamp == $1.timestamp ? $0.id < $1.id : $0.timestamp < $1.timestamp }
                completion(.success(()))
            }
        }
    }

    func deleteWeightSession(for key: String, id: String,
                             completion: @escaping (Result<Void, ExerciseDataError>) -> Void) {
        guard !userCode.isEmpty, Self.isValidFirebaseKey(key), Self.isValidFirebaseKey(id) else {
            completion(.failure(.message("Impossibile identificare l'allenamento."))); return
        }
        Database.database().reference().child("users").child(userCode).child("weightSessions")
            .child(key).child(id).removeValue { [weak self] error, _ in
                DispatchQueue.main.async {
                    if let error { completion(.failure(.message(error.localizedDescription))); return }
                    self?.weightSessions[key]?.removeAll { $0.id == id }
                    completion(.success(()))
                }
            }
    }

    private static func isValidFirebaseKey(_ key: String) -> Bool {
        !key.isEmpty && key.rangeOfCharacter(from: CharacterSet(charactersIn: ".#$[]/").union(.controlCharacters)) == nil
    }

    func addWeightEntry(for key: String, weight: Double, completion: @escaping (Result<WeightLog, ExerciseDataError>) -> Void) {
        guard let exerciseRef = reference(for: key) else {
            DispatchQueue.main.async { completion(.failure(.message("Codice utente non valido"))) }
            return
        }

        guard weight > 0 else {
            DispatchQueue.main.async { completion(.failure(.message("Il peso deve essere maggiore di zero"))) }
            return
        }

        let timestamp = Date().timeIntervalSince1970 * 1000
        let payload: [String: Any] = [
            "weight": weight,
            "timestamp": timestamp
        ]

        let weightLogRef = exerciseRef.child("weightLogs").childByAutoId()
        weightLogRef.setValue(payload) { [weak self] error, _ in
            if let error = error {
                DispatchQueue.main.async { completion(.failure(.message(error.localizedDescription))) }
                return
            }

            let log = WeightLog(id: weightLogRef.key ?? UUID().uuidString, timestamp: timestamp, weight: weight)
            self?.modifyLocalData(for: key) { current in
                var updated = current
                updated.weightLogs[log.id] = log
                return updated
            }

            DispatchQueue.main.async { completion(.success(log)) }
        }
    }

    func updateWeightEntry(for key: String, entryId: String, weight: Double, completion: @escaping (Result<WeightLog, ExerciseDataError>) -> Void) {
        guard let exerciseRef = reference(for: key) else {
            DispatchQueue.main.async { completion(.failure(.message("Codice utente non valido"))) }
            return
        }

        guard weight > 0 else {
            DispatchQueue.main.async { completion(.failure(.message("Il peso deve essere maggiore di zero"))) }
            return
        }

        let timestamp = Date().timeIntervalSince1970 * 1000
        let payload: [String: Any] = [
            "weight": weight,
            "timestamp": timestamp
        ]

        exerciseRef.child("weightLogs").child(entryId).setValue(payload) { [weak self] error, _ in
            if let error = error {
                DispatchQueue.main.async { completion(.failure(.message(error.localizedDescription))) }
                return
            }

            let log = WeightLog(id: entryId, timestamp: timestamp, weight: weight)
            self?.modifyLocalData(for: key) { current in
                var updated = current
                updated.weightLogs[entryId] = log
                return updated
            }

            DispatchQueue.main.async { completion(.success(log)) }
        }
    }

    func deleteWeightEntry(for key: String, entryId: String, completion: @escaping (Result<Void, ExerciseDataError>) -> Void) {
        guard let exerciseRef = reference(for: key) else {
            DispatchQueue.main.async { completion(.failure(.message("Codice utente non valido"))) }
            return
        }

        exerciseRef.child("weightLogs").child(entryId).removeValue { [weak self] error, _ in
            if let error = error {
                DispatchQueue.main.async { completion(.failure(.message(error.localizedDescription))) }
                return
            }

            self?.modifyLocalData(for: key) { current in
                var updated = current
                updated.weightLogs.removeValue(forKey: entryId)
                return updated
            }
            self?.cleanupExerciseNodeIfNeeded(at: exerciseRef)
            
            DispatchQueue.main.async { completion(.success(())) }
        }
    }

    func updateUserNote(for key: String, note: String?, completion: @escaping (Result<Void, ExerciseDataError>) -> Void) {
        guard let exerciseRef = reference(for: key) else {
            DispatchQueue.main.async { completion(.failure(.message("Codice utente non valido"))) }
            return
        }

        let trimmedNote = note?.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalNote = trimmedNote?.isEmpty == false ? trimmedNote : nil

        let operation: (@escaping (Error?) -> Void) -> Void = { callback in
            if let finalNote {
                exerciseRef.child("noteUtente").setValue(finalNote) { error, _ in
                    callback(error)
                }
            } else {
                exerciseRef.child("noteUtente").removeValue { error, _ in
                    callback(error)
                }
            }
        }

        operation { [weak self] error in
            if let error = error {
                DispatchQueue.main.async { completion(.failure(.message(error.localizedDescription))) }
                return
            }

            self?.modifyLocalData(for: key) { current in
                var updated = current
                updated.noteUtente = finalNote
                return updated
            }

            DispatchQueue.main.async { completion(.success(())) }
        }
    }

    private func startObservingExerciseData() {
        guard autoObserve else { return }
        guard handle == nil else { return }
        let ref = Database.database().reference()
            .child("users")
            .child(userCode)
            .child("exerciseData")
        reference = ref

        handle = ref.observe(.value, with: { [weak self] snapshot in
            guard let self else { return }
            var result: [String: UserExerciseData] = [:]
            for case let child as DataSnapshot in snapshot.children {
                guard let value = child.value as? [String: Any] else { continue }
                let note = value["noteUtente"] as? String
                let weightLogsData = value["weightLogs"] as? [String: Any] ?? [:]
                let parsedLogs = WeightLog.parse(from: weightLogsData)
                let logsDictionary = Dictionary(uniqueKeysWithValues: parsedLogs.map { ($0.id, $0) })
                let data = UserExerciseData(noteUtente: note, weightLogs: logsDictionary)
                if data.hasContent {
                    result[child.key] = data
                }
            }
            DispatchQueue.main.async {
                self.hasLoadedExerciseData = true
                self.exerciseDataError = nil
                self.exerciseData = result
            }
        }, withCancel: { [weak self] _ in
            DispatchQueue.main.async {
                self?.hasLoadedExerciseData = true
                self?.exerciseDataError = "Impossibile aggiornare i carichi singoli. Riapri l’app."
            }
        })
    }

    private func stopObservingExerciseData() {
        if let handle, let reference {
            reference.removeObserver(withHandle: handle)
        }
        handle = nil
    }

    private func reference(for key: String) -> DatabaseReference? {
        guard !userCode.isEmpty else { return nil }
        let ref = Database.database().reference()
            .child("users")
            .child(userCode)
            .child("exerciseData")
            .child(key)
        return ref
    }

    private func modifyLocalData(for key: String, transform: @escaping (UserExerciseData) -> UserExerciseData) {
        DispatchQueue.main.async {
            var current = self.exerciseData
            let base = current[key] ?? UserExerciseData()
            let updated = transform(base)
            if updated.hasContent {
                current[key] = updated
            } else {
                current.removeValue(forKey: key)
            }
            self.exerciseData = current
        }
    }
    
    private func cleanupExerciseNodeIfNeeded(at reference: DatabaseReference) {
        reference.observeSingleEvent(of: .value) { snapshot in
            if let value = snapshot.value as? [String: Any] {
                let note = value["noteUtente"] as? String
                let noteHasContent = !(note?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)
                let weightLogs = value["weightLogs"] as? [String: Any] ?? [:]
                if noteHasContent || !weightLogs.isEmpty {
                    return
                }
            }

            reference.removeValue()
        }
    }
}
