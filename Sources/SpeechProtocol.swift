import Foundation

enum SpeechSetupError: LocalizedError {
    case configuration, invalidKey, protocolError, service(String)

    var errorDescription: String? {
        switch self {
        case .configuration: "Add your OpenRouter API key using the gear menu → API key."
        case .invalidKey: "Enter a valid OpenRouter API key in Settings. Do not share the key."
        case .protocolError: "Unexpected realtime response. The alpha API may have changed."
        case .service(let message): message
        }
    }
}

enum LocalSpeechConfiguration {
    static func key(in text: String) throws -> String {
        let values = text.components(separatedBy: .newlines).compactMap { line -> String? in
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces) == "OPENROUTER_API_KEY" else { return nil }
            var value = parts[1].trimmingCharacters(in: .whitespaces)
            if value.count >= 2, let first = value.first, first == value.last, first == "\"" || first == "'" {
                value = String(value.dropFirst().dropLast())
            }
            return value
        }
        guard values.count == 1, let key = values.first,
              !key.isEmpty, key.utf8.allSatisfy({ $0 > 32 && $0 < 127 }) else {
            throw SpeechSetupError.invalidKey
        }
        return key
    }

    static func loadKey() throws -> String {
        if let environment = ProcessInfo.processInfo.environment["OPENROUTER_API_KEY"], !environment.isEmpty {
            return try key(in: "OPENROUTER_API_KEY=\(environment)")
        }
        // Native builds use Keychain, never a file in a protected project folder.
        // CLI comparison/catalog tools keep their independent .env configuration.
        return try AppCredentials.load()
    }
}

enum SpeechSourceLanguage: String, CaseIterable, Sendable {
    case automatic = "auto", chinese = "zh", english = "en", japanese = "ja", korean = "ko"
    case spanish = "es", french = "fr", german = "de", dutch = "nl", portuguese = "pt"

    var title: String {
        switch self {
        case .automatic: "Auto"
        case .chinese: "Chinese"
        case .english: "English"
        case .japanese: "Japanese"
        case .korean: "Korean"
        case .spanish: "Spanish"
        case .french: "French"
        case .german: "German"
        case .dutch: "Dutch"
        case .portuguese: "Portuguese"
        }
    }
}

enum ScribeWire {
    static let model = "elevenlabs/scribe-v3-live"
    static let baselineModel = "elevenlabs/scribe-v2-realtime"
    static let sampleRate = 16_000
    static let chunkBytes = 3_200 // 100ms of mono 16-bit PCM.

    static var url: URL { url(speakerLabels: true) }

    static func url(speakerLabels: Bool, sourceLanguage: SpeechSourceLanguage = .automatic) -> URL {
        var components = URLComponents(string: "wss://openrouter.ai/api/alpha/realtime")!
        components.queryItems = [
            URLQueryItem(name: "model", value: speakerLabels ? model : baselineModel),
            URLQueryItem(name: "audio_format", value: "pcm_16000"),
            URLQueryItem(name: "commit_strategy", value: "vad"),
        ]
        if sourceLanguage != .automatic {
            components.queryItems?.append(URLQueryItem(name: "language_code", value: sourceLanguage.rawValue))
        }
        if speakerLabels { components.queryItems?.append(URLQueryItem(name: "diarize", value: "true")) }
        return components.url!
    }

    static func pcm16(_ samples: [Float]) -> Data {
        var result = Data(capacity: samples.count * 2)
        for sample in samples {
            let value = sample.isFinite ? max(-1, min(1, sample)) : 0
            let integer = Int16(max(-32768, min(32767, (Double(value) * 32768).rounded())))
            let bits = UInt16(bitPattern: integer)
            result.append(UInt8(truncatingIfNeeded: bits))
            result.append(UInt8(truncatingIfNeeded: bits >> 8))
        }
        return result
    }

    static func audioMessage(_ data: Data) throws -> String {
        let message: [String: Any] = [
            "message_type": "input_audio_chunk",
            "audio_base_64": data.base64EncodedString(),
            "sample_rate": sampleRate,
            "commit": false,
        ]
        return String(decoding: try JSONSerialization.data(withJSONObject: message), as: UTF8.self)
    }

    static func event(_ data: Data) throws -> ScribeEvent {
        guard data.count <= 1_048_576,
              let event = try? JSONDecoder().decode(ScribeEvent.self, from: data),
              event.type.count <= 100, (event.text?.count ?? 0) <= 20_000,
              (event.words?.count ?? 0) <= 20_000,
              event.words?.allSatisfy({ $0.text.count <= 20_000 && ($0.speaker_id?.count ?? 0) <= 80 }) ?? true,
              event.segment_index.map({ $0 >= 0 }) ?? true else { throw SpeechSetupError.protocolError }
        return event
    }

    static func safeFailure(_ type: String) -> String {
        switch type {
        case "auth_error": "The service rejected authentication. Check your key locally."
        case "quota_exceeded", "quota_exceeded_error": "The service reported a quota or balance limit. Check OpenRouter Activity."
        case "rate_limited", "rate_limited_error", "throttled_error": "The service rate limited this session. Wait before retrying."
        case "input_error", "invalid_request", "invalid_request_error", "chunk_size_exceeded": "The service rejected the audio or session settings. Check OpenRouter Activity for format/language errors."
        default: "The transcription service reported an error. Check OpenRouter Activity; no automatic retry was made."
        }
    }
}

struct ScribeWord: Decodable, Sendable, Equatable {
    let text: String
    let start: Double?
    let speaker_id: String?
}

struct ScribeEvent: Decodable, Sendable {
    let message_type: String
    var text: String? = nil
    var segment_index: Int? = nil
    var words: [ScribeWord]? = nil
    var from_speaker_id: String? = nil
    var to_speaker_id: String? = nil
    var type: String { message_type }
}

struct SpeechSegment: Sendable {
    let id: String
    var index: Int?
    var text: String
    var words: [ScribeWord]?
    let receivedAt: Double
    var isDiarized: Bool
}

struct TranscriptText: Sendable {
    private(set) var committed = ""
    private(set) var partial = ""
    private(set) var partialUpdates = 0
    private(set) var committedSegments = 0
    private(set) var segments: [SpeechSegment] = []
    private(set) var partialWords: [ScribeWord]?
    private(set) var partialReceivedAt = 0.0
    private(set) var speakerAliases: [String: String] = [:]
    private var nextLocalIndex = 0

    mutating func apply(type: String, text: String?) throws {
        try apply(ScribeEvent(message_type: type, text: text), receivedAt: 0)
    }

    func resolvedSpeaker(_ speaker: String?) -> String? {
        guard var speaker else { return nil }
        var visited = Set<String>()
        while let next = speakerAliases[speaker], visited.insert(speaker).inserted { speaker = next }
        return speaker
    }

    mutating func apply(_ event: ScribeEvent, receivedAt: Double) throws {
        if event.type == "speakers_merged" {
            guard let from = event.from_speaker_id, let to = event.to_speaker_id,
                  from.count <= 80, to.count <= 80 else { throw SpeechSetupError.protocolError }
            let target = resolvedSpeaker(to)!
            if resolvedSpeaker(from) != target { speakerAliases[from] = target }
            return
        }
        guard let text = event.text, text.count <= 20_000 else { throw SpeechSetupError.protocolError }
        if event.type == "partial_transcript" {
            if partial.isEmpty { partialReceivedAt = receivedAt }
            if partial != text { partialUpdates += 1 }
            partial = text // Replace revisions; do not append duplicated interim words.
            partialWords = event.words
        } else if ["committed_transcript", "committed_transcript_with_timestamps", "diarized_transcript"].contains(event.type) {
            if event.type == "diarized_transcript" && event.segment_index == nil { throw SpeechSetupError.protocolError }
            if !text.isEmpty {
                let position = event.segment_index.flatMap { index in segments.firstIndex(where: { $0.index == index }) }
                    ?? (event.type == "diarized_transcript"
                        ? segments.firstIndex(where: { $0.index == nil && !$0.isDiarized && $0.text == text }) : nil)
                if let position {
                    // A delayed diarized event enriches the existing commit, not a new turn.
                    if event.type == "diarized_transcript" || !segments[position].isDiarized {
                        segments[position].text = text
                        segments[position].words = event.words
                        segments[position].isDiarized = event.type == "diarized_transcript"
                        if let index = event.segment_index { segments[position].index = index }
                    }
                } else {
                    let id = event.segment_index.map { "segment:\($0)" } ?? "local:\(nextLocalIndex)"
                    nextLocalIndex += 1
                    segments.append(SpeechSegment(id: id, index: event.segment_index, text: text, words: event.words,
                        receivedAt: receivedAt, isDiarized: event.type == "diarized_transcript"))
                    committedSegments += 1
                }
                while segments.count > 128 || (segments.count > 1 && segments.reduce(0, { $0 + $1.text.count }) > 20_000) {
                    segments.removeFirst()
                }
                committed = segments.map(\.text).joined(separator: "\n")
            }
            // Speaker labels arrive later and must not erase a newer live partial.
            if event.type != "diarized_transcript" { partial = ""; partialWords = nil }
        }
    }
}
