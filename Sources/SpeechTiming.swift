import Foundation

// Timestamped when a complete PCM chunk is ready on the capture queue, before
// hopping to the UI actor. This is not the acoustic timestamp of its words.
struct CapturedAudioChunk: Sendable {
    let data: Data
    let readyAt: TimeInterval
}

// Only numeric in-memory diagnostics. No audio, transcripts or credentials.
struct SpeechTiming: Equatable, Sendable {
    private(set) var peakHandoffSeconds = 0.0
    private(set) var latestReadyToSendSeconds: Double?
    private(set) var peakReadyToSendSeconds = 0.0
    private(set) var latestSendCallSeconds: Double?
    private(set) var peakSendCallSeconds = 0.0
    private(set) var outstandingAudioSeconds = 0.0
    private(set) var peakOutstandingAudioSeconds = 0.0
    private(set) var sendsStarted = 0
    private(set) var partialUpdates = 0
    private(set) var firstPartialAfterSendSeconds: Double?
    private(set) var lastPartialAt: TimeInterval?
    private(set) var largestPartialGapSeconds: Double?
    private var partialGapTotal = 0.0
    private var firstSendAt: TimeInterval?
    private var stoppedAt: TimeInterval?

    var averagePartialGapSeconds: Double? {
        partialUpdates > 1 ? partialGapTotal / Double(partialUpdates - 1) : nil
    }

    mutating func enqueued(readyAt: TimeInterval, at now: TimeInterval) {
        peakHandoffSeconds = max(peakHandoffSeconds, max(0, now - readyAt))
    }

    mutating func sendStarted(readyAt: TimeInterval, at now: TimeInterval) {
        sendsStarted += 1
        if firstSendAt == nil { firstSendAt = now }
        let elapsed = max(0, now - readyAt)
        latestReadyToSendSeconds = elapsed
        peakReadyToSendSeconds = max(peakReadyToSendSeconds, elapsed)
    }

    mutating func sendFinished(startedAt: TimeInterval, at now: TimeInterval) {
        let elapsed = max(0, now - startedAt)
        latestSendCallSeconds = elapsed
        peakSendCallSeconds = max(peakSendCallSeconds, elapsed)
    }

    mutating func queued(bytes: Int) {
        // PCM16 mono: two bytes per sample; includes an active send if any.
        outstandingAudioSeconds = Double(max(0, bytes)) / Double(ScribeWire.sampleRate * 2)
        peakOutstandingAudioSeconds = max(peakOutstandingAudioSeconds, outstandingAudioSeconds)
    }

    // Caller supplies only changed, nonempty partial_transcript events.
    mutating func partialChanged(at now: TimeInterval) {
        if let lastPartialAt {
            let gap = max(0, now - lastPartialAt)
            partialGapTotal += gap
            largestPartialGapSeconds = max(largestPartialGapSeconds ?? 0, gap)
        }
        if partialUpdates == 0, let firstSendAt {
            firstPartialAfterSendSeconds = max(0, now - firstSendAt)
        }
        partialUpdates += 1
        lastPartialAt = now
    }

    mutating func stopped(at now: TimeInterval) {
        queued(bytes: 0)
        if stoppedAt == nil { stoppedAt = now }
    }

    func partialAge(at now: TimeInterval) -> Double? {
        lastPartialAt.map { max(0, (stoppedAt ?? now) - $0) }
    }

    static func milliseconds(_ seconds: Double?) -> String {
        seconds.map { String(format: "%.0f ms", $0 * 1000) } ?? "not measured"
    }

    static func seconds(_ seconds: Double?) -> String {
        seconds.map { String(format: "%.2f s", $0) } ?? "not measured"
    }

    func summary(at now: TimeInterval) -> String {
        """
        Audio sends started: \(sendsStarted)
        Peak capture-queue to UI handoff: \(Self.milliseconds(peakHandoffSeconds))
        Chunk ready to socket-send start: latest \(Self.milliseconds(latestReadyToSendSeconds)); peak \(Self.milliseconds(latestReadyToSendSeconds == nil ? nil : peakReadyToSendSeconds))
        Local socket-send call: latest \(Self.milliseconds(latestSendCallSeconds)); peak \(Self.milliseconds(latestSendCallSeconds == nil ? nil : peakSendCallSeconds))
        Peak queued audio (including active send): \(Self.milliseconds(peakOutstandingAudioSeconds))
        Changed transcript partial updates: \(partialUpdates)
        First partial after first send start: \(Self.seconds(firstPartialAfterSendSeconds))
        Time since last changed partial (at stop/copy): \(Self.seconds(partialAge(at: now)))
        Partial-update gaps: average \(Self.seconds(averagePartialGapSeconds)); largest \(Self.seconds(largestPartialGapSeconds))
        These are local timings and event cadence, not word-to-caption latency. First partial and gaps include silence. Socket-send completion does not establish server receipt. Capture/OS buffering before chunk-ready is not measured.
        """
    }
}
