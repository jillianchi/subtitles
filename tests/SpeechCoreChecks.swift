import Foundation

@main
struct SpeechCoreChecks {
    @MainActor static func main() throws {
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
        let snapshot = TranslationSnapshot(transcript: text)
        try text.apply(type: "partial_transcript", text: "但是我们希望")
        precondition(snapshot.source == "我们不需要。\n但是" && snapshot.isProvisional)
        precondition(snapshot.source != TranslationSnapshot(transcript: text).source)
        var longTranscript = TranscriptText()
        try longTranscript.apply(type: "committed_transcript", text: String(repeating: "字", count: 900))
        let clipped = TranslationSnapshot(transcript: longTranscript)
        precondition(clipped.source.count == 800 && clipped.wasClipped && !clipped.isProvisional)
        let request = try JSONSerialization.jsonObject(with: TranslationWire.body(for: snapshot)) as! [String: Any]
        precondition(request["stream"] as? Bool == false)
        precondition((request["reasoning"] as? [String: Bool])?["enabled"] == false)
        precondition((request["provider"] as? [String: Bool])?["require_parameters"] == true)
        let messages = request["messages"] as! [[String: String]]
        let source = try JSONSerialization.jsonObject(with: Data(messages[1]["content"]!.utf8)) as! [String: Any]
        precondition(source["mandarin"] as? String == snapshot.source)
        precondition(source["source_status"] as? String == "provisional")
        let success = try TranslationWire.response(Data(#"{"id":"fixture-only","model":"example/model","provider":"example","choices":[{"message":{"content":"We do not need it."},"finish_reason":"stop"}],"usage":{"cost":0.00001,"prompt_tokens":50,"completion_tokens":10,"completion_tokens_details":{"reasoning_tokens":0}}}"#.utf8))
        let english = try success.completedEnglish()
        precondition(english == "We do not need it." && success.usage?.cost == 0.00001)
        let truncated = try TranslationWire.response(Data(#"{"choices":[{"message":{"content":"We"},"finish_reason":"length"}],"usage":{"cost":0.00002}}"#.utf8))
        precondition(truncated.usage?.cost == 0.00002)
        do {
            _ = try truncated.completedEnglish()
            preconditionFailure("Truncated translation accepted as complete")
        } catch { }
        let empty = try TranslationWire.response(Data(#"{"choices":[{"message":{"content":null},"finish_reason":"stop"}]}"#.utf8))
        do {
            _ = try empty.completedEnglish()
            preconditionFailure("Empty translation accepted")
        } catch { }
        var rollingPolicy = RollingTranslationPolicy()
        var speech = TranscriptText()
        precondition(rollingPolicy.next(at: 0, requestInFlight: false) == nil)
        try speech.apply(type: "partial_transcript", text: "我们需要")
        rollingPolicy.update(speech)
        precondition(rollingPolicy.next(at: 0, requestInFlight: false)?.source == "我们需要")
        for index in 1...19 {
            try speech.apply(type: "partial_transcript", text: "我们不需要\(index)")
            rollingPolicy.update(speech)
            precondition(rollingPolicy.next(at: Double(index) / 10, requestInFlight: false) == nil)
        }
        precondition(rollingPolicy.next(at: 2, requestInFlight: true) == nil)
        precondition(rollingPolicy.next(at: 2, requestInFlight: false)?.source == "我们不需要19")
        precondition(rollingPolicy.next(at: 4, requestInFlight: false) == nil) // unchanged input
        // Repeated explicit retries cannot bypass the per-test attempt cap.
        for index in 2..<RollingTranslationPolicy.limit {
            rollingPolicy.allowExplicitRetry()
            precondition(rollingPolicy.next(at: Double(index) * 2, requestInFlight: false) != nil)
        }
        rollingPolicy.allowExplicitRetry()
        precondition(rollingPolicy.next(at: 200, requestInFlight: false) == nil)
        precondition(rollingPolicy.attempts == RollingTranslationPolicy.limit)

        // Simulate a local key failure without reading .env or creating a request.
        let failingTranslator = TextTranslation(keyLoader: { throw SpeechSetupError.invalidKey })
        let automatic = RollingTranslation(translator: failingTranslator)
        automatic.update(speech)
        precondition(automatic.attempts == 0) // launch/idle does not send anything
        automatic.beginSession()
        automatic.update(speech)
        precondition(automatic.attempts == 1 && !automatic.isEnabled)
        automatic.update(speech)
        precondition(automatic.attempts == 1) // no failure retry loop
        automatic.endSession()
        automatic.setEnabled(true)
        automatic.update(speech)
        precondition(automatic.attempts == 1 && !automatic.isSourceActive)
        print("Speech/translation checks passed, including latest-text scheduling during continuous updates, no overlap/repeated input, attempt limits, and failure/disconnect gating. No .env, audio capture or network used.")
    }
}
