import Foundation
import Combine

// A personal native client can keep its local key out of the UI and source.
// A distributed product needs a separate credential/authentication design.
final class NoRedirectSessionDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

@MainActor
final class RealtimeTranscription: ObservableObject {
    var onSessionStarted: (@MainActor () -> Void)?
    var onTranscriptChanged: (@MainActor (TranscriptText) -> Void)?
    var onSessionStopped: (@MainActor () -> Void)?
    @Published private(set) var isConnected = false
    @Published private(set) var isConnecting = false
    @Published private(set) var sessionStartedAt: Date?
    @Published private(set) var transcript = TranscriptText()
    @Published private(set) var chunksSent = 0
    @Published private(set) var status = "Ready to transcribe."
    @Published var speakerLabels = false
    @Published var sourceLanguage = SpeechSourceLanguage.automatic
    @Published private(set) var requestedSourceLanguage: SpeechSourceLanguage?
    @Published private(set) var firstTextAfterAudioSeconds: Double?
    @Published private(set) var lastTextReceivedAt: Date?
    @Published private(set) var timing = SpeechTiming()
    @Published private(set) var measuredModel: String?
    private var inFlightBytes = 0
    private var firstAudioSentAt: Double?
    private var startedAt = 0.0
    private var socket: URLSessionWebSocketTask?
    private var urlSession: URLSession?
    private var receiver: Task<Void, Never>?
    private var sender: Task<Void, Never>?
    private var deadline: Task<Void, Never>?
    private var pending: [CapturedAudioChunk] = []
    private var generation = UUID()

    func connect() async throws {
        stop()
        let key = try LocalSpeechConfiguration.loadKey()
        transcript = TranscriptText()
        chunksSent = 0
        timing = SpeechTiming()
        measuredModel = speakerLabels ? ScribeWire.model : ScribeWire.baselineModel
        firstTextAfterAudioSeconds = nil
        lastTextReceivedAt = nil
        firstAudioSentAt = nil
        isConnecting = true
        status = "Connecting to Scribe through OpenRouter…"
        let token = generation
        requestedSourceLanguage = sourceLanguage
        var request = URLRequest(url: ScribeWire.url(speakerLabels: speakerLabels, sourceLanguage: sourceLanguage))
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        let session = URLSession(configuration: configuration, delegate: NoRedirectSessionDelegate(), delegateQueue: nil)
        let connection = session.webSocketTask(with: request)
        connection.maximumMessageSize = 1_048_576
        urlSession = session
        socket = connection
        // Bound the whole connection attempt; cancel also unblocks receive().
        deadline = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(15)) } catch { return }
            guard let self, self.generation == token, self.isConnecting else { return }
            self.stop(message: "Connection timed out. No automatic retry was made.")
        }
        connection.resume()
        do {
            let first = try await Self.receiveMessage(connection)
            guard generation == token else { throw SpeechSetupError.service(status) }
            guard first.type == "session_started" else {
                throw SpeechSetupError.service(ScribeWire.safeFailure(first.type))
            }
            deadline?.cancel()
            isConnecting = false
            isConnected = true
            startedAt = ProcessInfo.processInfo.systemUptime
            sessionStartedAt = Date()
            onSessionStarted?()
            status = "Connected. Waiting for captured browser audio and speech."
            // The 15-second connection timeout is still enforced above. Once
            // connected, remain active until explicit stop or service failure.
            deadline = nil
            receiver = Task { [weak self] in
                do {
                    while !Task.isCancelled {
                        let event = try await Self.receiveMessage(connection)
                        guard let self, self.generation == token else { return }
                        switch event.type {
                        case "partial_transcript", "committed_transcript", "committed_transcript_with_timestamps", "diarized_transcript", "speakers_merged":
                            if let text = event.text, !text.isEmpty {
                                self.lastTextReceivedAt = Date()
                                if self.firstTextAfterAudioSeconds == nil, let sentAt = self.firstAudioSentAt {
                                    self.firstTextAfterAudioSeconds = ProcessInfo.processInfo.systemUptime - sentAt
                                }
                            }
                            if event.type == "partial_transcript", let text = event.text,
                               !text.isEmpty, text != self.transcript.partial {
                                self.timing.partialChanged(at: ProcessInfo.processInfo.systemUptime)
                            }
                            try self.transcript.apply(event, receivedAt: ProcessInfo.processInfo.systemUptime - self.startedAt)
                            self.onTranscriptChanged?(self.transcript)
                            self.status = "Receiving transcript text. Provisional words can change as speech continues."
                        case "eager_end_of_turn", "turn_resumed":
                            break // Informational signals are not additional transcript commits.
                        default:
                            throw SpeechSetupError.service(ScribeWire.safeFailure(event.type))
                        }
                    }
                } catch {
                    guard let self, self.generation == token else { return }
                    self.stop(message: Self.safeError(error, connection: connection))
                }
            }
        } catch {
            guard generation == token else { throw SpeechSetupError.service(status) }
            let message = Self.safeError(error, connection: connection)
            stop(message: message)
            throw SpeechSetupError.service(message)
        }
    }

    private static func receiveMessage(_ connection: URLSessionWebSocketTask) async throws -> ScribeEvent {
        let message = try await connection.receive()
        let data: Data
        switch message {
        case .string(let text): data = Data(text.utf8)
        case .data(let bytes): data = bytes
        @unknown default: throw SpeechSetupError.protocolError
        }
        return try ScribeWire.event(data)
    }

    func enqueue(_ chunk: CapturedAudioChunk) {
        guard isConnected else { return }
        timing.enqueued(readyAt: chunk.readyAt, at: ProcessInfo.processInfo.systemUptime)
        // Fail visibly rather than accumulating seconds/minutes of stale audio.
        guard pending.count < 10 else {
            stop(message: "Upload fell behind by about one second. Connection closed to avoid growing delay; try again on a stable connection.")
            return
        }
        pending.append(chunk)
        updateQueuedTiming()
        guard sender == nil, let connection = socket else { return }
        let token = generation
        sender = Task { [weak self] in
            guard let self else { return }
            defer { if self.generation == token { self.sender = nil } }
            do {
                while self.generation == token, !Task.isCancelled, !self.pending.isEmpty {
                    let chunk = self.pending.removeFirst()
                    self.inFlightBytes = chunk.data.count
                    // Serialize first so send-call duration measures the await,
                    // while ready-to-send includes handoff, queue and serialization.
                    let message = try ScribeWire.audioMessage(chunk.data)
                    let sendStarted = ProcessInfo.processInfo.systemUptime
                    self.timing.sendStarted(readyAt: chunk.readyAt, at: sendStarted)
                    if self.firstAudioSentAt == nil { self.firstAudioSentAt = sendStarted }
                    try await connection.send(.string(message))
                    guard self.generation == token else { return }
                    self.timing.sendFinished(startedAt: sendStarted, at: ProcessInfo.processInfo.systemUptime)
                    self.inFlightBytes = 0
                    self.updateQueuedTiming()
                    self.chunksSent += 1
                }
            } catch {
                guard self.generation == token else { return }
                self.stop(message: Self.safeError(error, connection: connection))
            }
        }
    }

    private func updateQueuedTiming() {
        timing.queued(bytes: pending.reduce(inFlightBytes) { $0 + $1.data.count })
    }

    func stop(message: String = "Disconnected. Any unfinished text remains provisional.") {
        onSessionStopped?()
        generation = UUID()
        deadline?.cancel()
        receiver?.cancel()
        sender?.cancel()
        deadline = nil
        receiver = nil
        sender = nil
        pending.removeAll()
        inFlightBytes = 0
        timing.stopped(at: ProcessInfo.processInfo.systemUptime) // Retain peaks and event freshness at stop.
        socket?.cancel(with: .normalClosure, reason: nil)
        urlSession?.invalidateAndCancel()
        socket = nil
        urlSession = nil
        isConnected = false
        isConnecting = false
        sessionStartedAt = nil
        status = message
    }

    private static func safeError(_ error: any Error, connection: URLSessionWebSocketTask) -> String {
        if let error = error as? SpeechSetupError { return error.localizedDescription }
        if let response = connection.response as? HTTPURLResponse, response.statusCode != 101 {
            return "Connection failed (HTTP \(response.statusCode)). Check OpenRouter balance, realtime access and account policies. No automatic retry was made."
        }
        return "Realtime connection interrupted. Check OpenRouter Activity and your network. Unfinished text remains provisional; no automatic retry was made."
    }
}
