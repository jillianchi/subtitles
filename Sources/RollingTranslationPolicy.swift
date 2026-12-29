import Foundation

// One latest snapshot, not a queue of increasingly stale transcript versions.
struct RollingTranslationPolicy {
    static let interval = 2.0
    static let limit = 30
    private(set) var latest: TranslationSnapshot?
    private(set) var attempts = 0
    private var lastStarted: TimeInterval?
    private var lastRequested: TranslationSnapshot?

    mutating func update(_ transcript: TranscriptText) {
        latest = TranslationSnapshot(transcript: transcript)
    }

    mutating func update(snapshot: TranslationSnapshot?) { latest = snapshot }

    mutating func next(at time: TimeInterval, requestInFlight: Bool) -> TranslationSnapshot? {
        guard !requestInFlight, attempts < Self.limit,
              let latest, !latest.source.isEmpty, latest != lastRequested,
              lastStarted.map({ time - $0 >= Self.interval }) ?? true else { return nil }
        attempts += 1
        lastStarted = time
        lastRequested = latest
        return latest
    }

    mutating func allowExplicitRetry() {
        // A deliberate off/on may retry, but cannot reset timing or the budget.
        lastRequested = nil
    }
}
