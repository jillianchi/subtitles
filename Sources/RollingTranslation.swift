import Foundation
import Combine

@MainActor
final class RollingTranslation: ObservableObject {
    @Published private(set) var isEnabled = true
    @Published private(set) var isSourceActive = false
    @Published private(set) var attempts = 0
    @Published private(set) var reportedCost = 0.0
    @Published private(set) var unreportedAttempts = 0
    @Published private(set) var history = ConversationHistory()
    @Published private(set) var latestCaption: ConversationEntry?
    @Published private(set) var status = "Automatic English is enabled for the next speech test; no requests until you start it."
    private let translator: TextTranslation
    private var policy = RollingTranslationPolicy()
    private var timer: Task<Void, Never>?
    private var ownsRequest = false
    private var generation = UUID()

    init(translator: TextTranslation) { self.translator = translator }

    func beginSession() {
        endSession()
        policy = RollingTranslationPolicy()
        attempts = 0
        reportedCost = 0
        unreportedAttempts = 0
        history = ConversationHistory()
        latestCaption = nil
        isSourceActive = true
        status = isEnabled ? "Waiting for Mandarin words; English will update automatically." : "Automatic English is off. Manual translation remains available."
        startTimer()
    }

    func update(_ transcript: TranscriptText) {
        guard isSourceActive else { return }
        history.update(transcript)
        if let latest = history.entries.last, latest.english != nil {
            latestCaption = latest
        }
        policy.update(snapshot: history.nextBatch)
        pump()
    }

    func setEnabled(_ enabled: Bool) {
        guard enabled != isEnabled else { return }
        if enabled && isSourceActive && attempts >= RollingTranslationPolicy.limit {
            status = "The \(RollingTranslationPolicy.limit)-attempt limit has been reached. Start a new speech test to reset it."
            return
        }
        isEnabled = enabled
        if enabled {
            policy.allowExplicitRetry()
            status = isSourceActive ? "Automatic English enabled." : "Automatic English enabled for the next speech test."
            startTimer()
            pump()
        } else {
            haltAutomaticWork()
            status = "Automatic English off. Speech transcription can continue; manual translation remains available."
        }
    }

    func endSession() {
        guard isSourceActive else { return }
        isSourceActive = false
        haltAutomaticWork()
        status = "Speech connection ended; automatic English stopped. The last translation remains visible."
    }

    private func haltAutomaticWork() {
        generation = UUID()
        timer?.cancel()
        timer = nil
        if ownsRequest {
            ownsRequest = false
            unreportedAttempts += 1
            translator.cancel()
        }
    }

    private func startTimer() {
        guard isEnabled, isSourceActive, timer == nil else { return }
        let token = generation
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
                guard let self, self.generation == token else { return }
                self.pump()
            }
        }
    }

    private func pump() {
        guard isEnabled, isSourceActive else { return }
        guard let source = policy.next(at: ProcessInfo.processInfo.systemUptime, requestInFlight: translator.isRequesting) else {
            if attempts >= RollingTranslationPolicy.limit && !translator.isRequesting {
                timer?.cancel()
                timer = nil
                status = "\(RollingTranslationPolicy.limit)-attempt limit reached; automatic English stopped for this speech test."
            }
            return
        }
        attempts = policy.attempts
        ownsRequest = true
        let requestedTurn = history.entries.first(where: { $0.id == source.turnID })?.turn
        let requestedTurns = Dictionary(uniqueKeysWithValues: history.entries.map { ($0.id, $0.turn) })
        let wasNewestRow = source.turnID == history.entries.last?.id
        let token = generation
        status = "Translating the newest speech together with up to two older untranslated pieces."
        translator.translate(source, retainingPrevious: true) { [weak self] succeeded, response in
            guard let self, self.generation == token else { return }
            self.ownsRequest = false
            if let cost = response?.usage?.cost, cost.isFinite, cost >= 0 {
                self.reportedCost += cost
            } else {
                self.unreportedAttempts += 1
            }
            if succeeded {
                if let items = source.items {
                    for item in items {
                        if let english = self.translator.translations[item.id] {
                            self.history.accept(english, for: item.snapshot, requestedTurn: requestedTurns[item.id])
                        }
                    }
                }
                // Keep a completed caption visible even if its live row changed
                // while the request ran. Backfill must not replace it with older speech.
                if wasNewestRow, let requestedTurn {
                    let exact = self.history.entries.last(where: { $0.turn.source == source.source })
                    self.latestCaption = exact ?? ConversationEntry(turn: requestedTurn,
                        english: self.translator.english, translatedTurn: requestedTurn)
                }
                self.policy.update(snapshot: self.history.nextBatch)
                self.status = "Live and older pieces share each request. Provisional English appears before a provider commit."
            } else {
                // Do not repeatedly spend against an auth, rate-limit or model failure.
                self.isEnabled = false
                self.haltAutomaticWork()
                self.status = "Automatic English stopped after a failed request. See the translation status below; no automatic retry."
            }
        }
    }
}
