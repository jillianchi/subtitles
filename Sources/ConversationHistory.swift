import Foundation

struct ConversationTurn: Identifiable, Sendable, Equatable {
    let id: String
    let source: String
    let speaker: String?
    let seconds: Double
    let hasAudioTime: Bool
    let isProvisional: Bool
    let awaitingSpeakers: Bool

    var speakerLabel: String {
        guard let speaker else { return "Unknown speaker" }
        if speaker.hasPrefix("speaker_"), let number = Int(speaker.dropFirst(8)), (0..<1000).contains(number) {
            return "Speaker \(number + 1)"
        }
        return "Speaker · \(speaker)"
    }

    var timeLabel: String {
        let value = Int(max(0, min(seconds.isFinite ? seconds : 0, 86_400)))
        return (hasAudioTime ? "" : "~") + String(format: "%02d:%02d", value / 60, value % 60)
    }

    var snapshot: TranslationSnapshot {
        TranslationSnapshot(source: source, isProvisional: isProvisional, turnID: id)
    }
}

struct ConversationEntry: Identifiable, Sendable, Equatable {
    var turn: ConversationTurn
    var english: String?
    var translatedTurn: ConversationTurn?
    var id: String { turn.id }
}

// The audio service owns attribution. The translation model receives only the
// exact text of a single row; it cannot invent speakers or real-world names.
struct ConversationHistory {
    static let sourceChunkLimit = 220
    private(set) var entries: [ConversationEntry] = []
    private var translations: [String: String] = [:]
    private var translationOrder: [String] = []

    mutating func update(_ transcript: TranscriptText) {
        let old = Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
        var turns = transcript.segments.flatMap { segment in
            Self.turns(id: segment.id, text: segment.text, words: segment.words,
                       receivedAt: segment.receivedAt, provisional: false,
                       awaitingSpeakers: !segment.isDiarized, transcript: transcript)
        }
        turns += Self.turns(id: "live:\(transcript.committedSegments)", text: transcript.partial, words: transcript.partialWords,
                           receivedAt: transcript.partialReceivedAt, provisional: true,
                           awaitingSpeakers: false, transcript: transcript)
        entries = turns.suffix(256).map { turn in
            // Exact source reuse survives live -> committed IDs and speaker
            // boundary changes. Never reuse a paraphrase or a text prefix.
            if let english = translations[turn.source] {
                return ConversationEntry(turn: turn, english: english, translatedTurn: turn)
            }
            // Speaker-only changes keep English; changed text invalidates it.
            let previous = old[turn.id]
            if let previous, let translated = previous.translatedTurn,
               translated.source == turn.source || (translated.isProvisional && turn.isProvisional) {
                return ConversationEntry(turn: turn, english: previous.english,
                    translatedTurn: translated.source == turn.source ? turn : translated)
            }
            return ConversationEntry(turn: turn)
        }
    }

    var nextSnapshot: TranslationSnapshot? {
        // Live captions must not queue behind old history. The newest pending
        // row wins; older rows fill only while newer speech needs no request.
        entries.last(where: { $0.english == nil || $0.translatedTurn?.source != $0.turn.source })?.turn.snapshot
    }

    var nextBatch: TranslationSnapshot? {
        let pending = entries.filter { $0.english == nil || $0.translatedTurn?.source != $0.turn.source }
        guard let latest = pending.last else { return nil }
        // One request reserves space for the latest speech and two oldest
        // untranslated rows. Continuous drafts can't starve history indefinitely.
        var selected = [latest]
        for entry in pending where !selected.contains(where: { $0.turn.source == entry.turn.source }) {
            selected.append(entry)
            if selected.count == 3 { break }
        }
        return TranslationSnapshot(items: selected.map {
            TranslationItem(id: $0.id, source: $0.turn.source, isProvisional: $0.turn.isProvisional)
        })
    }

    var pendingCount: Int {
        entries.filter { $0.english == nil || $0.translatedTurn?.source != $0.turn.source }.count
    }

    mutating func accept(_ english: String, for snapshot: TranslationSnapshot, requestedTurn: ConversationTurn? = nil) {
        if translations[snapshot.source] == nil { translationOrder.append(snapshot.source) }
        translations[snapshot.source] = english
        while translationOrder.count > 64 { translations.removeValue(forKey: translationOrder.removeFirst()) }
        // A result can arrive after its live row became committed. Only an
        // exact source match may transfer the English to a different row ID.
        for position in entries.indices where entries[position].turn.source == snapshot.source {
            entries[position].english = english
            entries[position].translatedTurn = entries[position].turn
        }
        guard let position = entries.firstIndex(where: { $0.id == snapshot.turnID }) else { return }
        let current = entries[position].turn
        guard current.source == snapshot.source || (current.isProvisional && requestedTurn?.isProvisional == true) else { return }
        entries[position].english = english
        entries[position].translatedTurn = current.source == snapshot.source ? current : requestedTurn
    }

    private static func turns(id: String, text: String, words: [ScribeWord]?, receivedAt: Double,
                              provisional: Bool, awaitingSpeakers: Bool, transcript: TranscriptText) -> [ConversationTurn] {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        var groups: [(offset: Int, text: String, speaker: String?, start: Double?)] = []
        // If word metadata doesn't cover the exact text, preserve all text with
        // Unknown attribution rather than attaching a guessed speaker.
        if let words, !words.isEmpty, words.map(\.text).joined() == text {
            for (offset, word) in words.enumerated() {
                let speaker = transcript.resolvedSpeaker(word.speaker_id)
                let time = word.start.flatMap { $0.isFinite && $0 >= 0 ? $0 : nil }
                let spacing = word.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if !groups.isEmpty && (spacing || groups[groups.count - 1].speaker == speaker) {
                    groups[groups.count - 1].text += word.text
                    if groups[groups.count - 1].start == nil { groups[groups.count - 1].start = time }
                } else {
                    groups.append((offset, word.text, speaker, time))
                }
            }
        } else {
            groups = [(0, text, nil, nil)]
        }
        return groups.flatMap { group -> [ConversationTurn] in
            // Short source pieces let one bounded request cover live speech
            // plus older history, rather than retranslating a growing paragraph.
            var remaining = group.text[...]
            var chunk = 0
            var result: [ConversationTurn] = []
            while !remaining.isEmpty {
                var length = min(Self.sourceChunkLimit, remaining.count)
                if remaining.count > Self.sourceChunkLimit {
                    let prefix = remaining.prefix(Self.sourceChunkLimit)
                    if let end = prefix.lastIndex(where: { "。！？!?\n".contains($0) }),
                       prefix.distance(from: prefix.startIndex, to: end) >= Self.sourceChunkLimit / 2 {
                        length = prefix.distance(from: prefix.startIndex, to: end) + 1
                    }
                }
                let piece = String(remaining.prefix(length))
                remaining = remaining.dropFirst(piece.count)
                if !piece.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    result.append(ConversationTurn(id: "\(id):\(group.offset):\(chunk)", source: piece,
                        speaker: group.speaker, seconds: group.start ?? receivedAt,
                        hasAudioTime: group.start != nil, isProvisional: provisional,
                        awaitingSpeakers: awaitingSpeakers))
                }
                chunk += 1
            }
            return result
        }
    }
}
