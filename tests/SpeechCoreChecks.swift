import Foundation

@main
struct SpeechCoreChecks {
    static func main() throws {
        // Exact encoding matters: Float32 bytes are not a valid PCM16 payload.
        let encoded = ScribeWire.pcm16([0, 1, -1, 0.5, -.infinity, .nan, 2])
        precondition(Array(encoded) == [0, 0, 255, 127, 0, 128, 0, 64, 0, 0, 0, 0, 255, 127])
        let silence = ScribeWire.pcm16([Float](repeating: 0, count: 1_600))
        precondition(silence.count == ScribeWire.chunkBytes)
        let wire = try ScribeWire.audioMessage(silence)
        let object = try JSONSerialization.jsonObject(with: Data(wire.utf8)) as! [String: Any]
        precondition(object["message_type"] as? String == "input_audio_chunk")
        precondition(object["sample_rate"] as? Int == 16_000)
        precondition(object["commit"] as? Bool == false)
        precondition(Data(base64Encoded: object["audio_base_64"] as! String) == silence)
        precondition(ScribeWire.url.scheme == "wss" && ScribeWire.url.host == "openrouter.ai")
        precondition(!ScribeWire.url.absoluteString.contains("Bearer"))

        let key = try LocalSpeechConfiguration.key(in: "# fictional only\nOPENROUTER_API_KEY='fictional-key'\n")
        precondition(key == "fictional-key")
        for invalid in ["", "OPENROUTER_API_KEY=", "OPENROUTER_API_KEY=bad value", "OPENROUTER_API_KEY=a\nOPENROUTER_API_KEY=b"] {
            do {
                _ = try LocalSpeechConfiguration.key(in: invalid)
                preconditionFailure("Invalid configuration accepted")
            } catch {
                precondition(!(error.localizedDescription.contains("bad value")))
            }
        }

        var text = TranscriptText()
        try text.apply(type: "partial_transcript", text: "我们需要")
        try text.apply(type: "partial_transcript", text: "我们不需要")
        try text.apply(type: "partial_transcript", text: "我们不需要")
        precondition(text.partial == "我们不需要" && text.partialUpdates == 2)
        precondition(text.committed.isEmpty && text.committedSegments == 0)
        try text.apply(type: "committed_transcript", text: "我们不需要。")
        precondition(text.partial.isEmpty && text.committed == "我们不需要。")
        try text.apply(type: "partial_transcript", text: "但是")
        // An unfinished update remains separate; merely stopping is not a commit.
        precondition(text.committedSegments == 1 && text.partial == "但是")
        let event = try ScribeWire.event(Data(#"{"message_type":"partial_transcript","text":"你好"}"#.utf8))
        precondition(event.type == "partial_transcript" && event.text == "你好")
        do {
            _ = try ScribeWire.event(Data(#"{"wrong":"shape"}"#.utf8))
            preconditionFailure("Invalid protocol accepted")
        } catch { }
        print("Speech core checks passed: PCM16 encoding, chunk payload, local config, partial revisions and protocol validation. No audio capture or network.")
    }
}
