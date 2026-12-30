import Foundation
import CoreGraphics

@main
struct SpeechCoreChecks {
    @MainActor static func main() throws {
        // Synthetic monotonic clocks separate UI handoff/queue from the local
        // send await. They deliberately cannot measure acoustic/model latency.
        var speechTiming = SpeechTiming()
        precondition(speechTiming.firstPartialAfterSendSeconds == nil)
        precondition(speechTiming.averagePartialGapSeconds == nil)
        precondition(speechTiming.summary(at: 0).contains("not measured"))
        speechTiming.enqueued(readyAt: 10, at: 10.05)
        speechTiming.queued(bytes: ScribeWire.chunkBytes * 3)
        speechTiming.sendStarted(readyAt: 10, at: 10.2)
        speechTiming.sendFinished(startedAt: 10.2, at: 10.22)
        speechTiming.partialChanged(at: 11.2)
        precondition(abs(speechTiming.peakHandoffSeconds - 0.05) < 0.000001)
        precondition(abs(speechTiming.peakReadyToSendSeconds - 0.2) < 0.000001)
        precondition(abs(speechTiming.peakSendCallSeconds - 0.02) < 0.000001)
        precondition(abs(speechTiming.peakOutstandingAudioSeconds - 0.3) < 0.000001)
        precondition(abs(speechTiming.firstPartialAfterSendSeconds! - 1) < 0.000001)
        precondition(speechTiming.averagePartialGapSeconds == nil) // One event is not a cadence.
        speechTiming.partialChanged(at: 11.7)
        speechTiming.partialChanged(at: 13.2)
        speechTiming.sendStarted(readyAt: 14, at: 14.01)
        speechTiming.sendFinished(startedAt: 14.01, at: 14.02)
        precondition(speechTiming.partialUpdates == 3 && speechTiming.sendsStarted == 2)
        precondition(abs(speechTiming.averagePartialGapSeconds! - 1) < 0.000001)
        precondition(abs(speechTiming.largestPartialGapSeconds! - 1.5) < 0.000001)
        precondition(abs(speechTiming.peakReadyToSendSeconds - 0.2) < 0.000001)
        speechTiming.stopped(at: 15) // Stop freezes event freshness and retains peaks.
        speechTiming.stopped(at: 50) // A second Stop must not extend the measured session.
        precondition(abs(speechTiming.partialAge(at: 100)! - 1.8) < 0.000001)
        precondition(speechTiming.outstandingAudioSeconds == 0)
        precondition(abs(speechTiming.peakOutstandingAudioSeconds - 0.3) < 0.000001)
        precondition(SpeechTiming().sendsStarted == 0 && SpeechTiming().lastPartialAt == nil)
        precondition(SpeechTiming.milliseconds(0.125) == "125 ms")
        print("Speech timing checks passed: local stage separation, gap arithmetic, missing values and retained peaks. Synthetic clocks only.")

        // Newly returned English, including a negation correction, is visible
        // synchronously: no timer, sleep or second event is needed to flush it.
        var subtitles = SubtitlePresentation()
        subtitles.offer(.init(id: "one", text: "We need deployment."))
        precondition(subtitles.current?.text == "We need deployment.")
        subtitles.offer(.init(id: "one", text: "We do not need deployment."))
        precondition(subtitles.current?.text == "We do not need deployment." && subtitles.isRevision)
        precondition(subtitles.previous.isEmpty)
        subtitles.offer(.init(id: "two", text: "Start in Singapore."))
        precondition(subtitles.current?.id == "two" && subtitles.previous == "We do not need deployment.")
        precondition(!subtitles.isRevision)
        let stillCaption = subtitles
        subtitles.offer(.init(id: "two", text: "Start in Singapore."))
        precondition(subtitles == stillCaption)
        subtitles.setHeld(true)
        subtitles.offer(.init(id: "three", text: "Expand later."))
        subtitles.offer(.init(id: "four", text: "Check data residency."))
        precondition(subtitles.current?.id == "two")
        subtitles.setHeld(false)
        precondition(subtitles.current?.id == "four" && subtitles.previous == "Start in Singapore.")
        precondition(subtitles.skippedUpdates == 1)
        subtitles.offer(.init(id: "four", text: "Different draft."))
        precondition(subtitles.current?.text == "Different draft.")
        subtitles.offer(.init(id: "four", text: "Check data residency."))
        precondition(subtitles.current?.text == "Check data residency.")

        var correctedContext = SubtitlePresentation()
        correctedContext.offer(.init(id: "a", text: "We need deployment."))
        correctedContext.setHeld(true)
        correctedContext.offer(.init(id: "a", text: "We do not need deployment."))
        correctedContext.offer(.init(id: "b", text: "Start smaller."))
        correctedContext.setHeld(false)
        precondition(correctedContext.previous == "We do not need deployment.")
        precondition(correctedContext.current?.text == "Start smaller.")
        // Cancelling a held revision cannot replay it on resume.
        correctedContext.setHeld(true)
        correctedContext.offer(.init(id: "b", text: "Different draft."))
        correctedContext.offer(.init(id: "b", text: "Start smaller."))
        correctedContext.setHeld(false)
        precondition(correctedContext.current?.text == "Start smaller.")
        print("Subtitle checks passed: immediate arrival/correction, previous context, duplicate stability and held latest-wins resume. No live UI timing measured.")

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

        // Mock storage only: no real Keychain access, filesystem or credentials.
        final class MemoryCredentials: CredentialStorage {
            var value: Data?
            var writes = 0
            var reject = false
            func read() throws -> Data? {
                if reject { throw CredentialStorageError.unavailable }
                return value
            }
            func write(_ data: Data) throws {
                if reject { throw CredentialStorageError.unavailable }
                writes += 1
                value = data
            }
        }
        let memory = MemoryCredentials()
        do {
            _ = try AppCredentials.load(using: memory)
            preconditionFailure("Missing key accepted")
        } catch { precondition(error is SpeechSetupError) }
        try AppCredentials.save("fictional-key", using: memory)
        let loadedKey = try AppCredentials.load(using: memory)
        precondition(loadedKey == "fictional-key")
        for bad in ["", "bad value", "key\nOPENROUTER_API_KEY=other", "密钥", String(repeating: "x", count: 4097)] {
            do {
                try AppCredentials.save(bad, using: memory)
                preconditionFailure("Invalid key was stored")
            } catch { precondition(error is SpeechSetupError) }
        }
        precondition(memory.writes == 1)
        memory.reject = true
        do {
            _ = try AppCredentials.load(using: memory)
            preconditionFailure("Storage denial ignored")
        } catch { precondition(error is CredentialStorageError) }
        do {
            try AppCredentials.save("fictional-replacement", using: memory)
            preconditionFailure("Storage write denial ignored")
        } catch { precondition(error is CredentialStorageError) }
        precondition(memory.writes == 1)
        memory.reject = false
        memory.value = Data([0xff])
        do {
            _ = try AppCredentials.load(using: memory)
            preconditionFailure("Invalid stored bytes accepted")
        } catch { precondition(error is SpeechSetupError) }
        for screen in [CGRect(x: 0, y: 50, width: 1440, height: 820),
                       CGRect(x: -1920, y: 0, width: 1920, height: 1080),
                       CGRect(x: 0, y: 0, width: 500, height: 300)] {
            let frame = SubtitleBarLayout.initialFrame(in: screen)
            precondition(screen.contains(frame))
            precondition(abs(frame.midX - screen.midX) < 0.01)
            precondition(frame.minY < screen.midY)
            precondition(abs(frame.width - (screen.width - 32)) < 0.01)
            precondition(frame.height <= 96)
        }
        let shortSize = CGSize(width: 840, height: 76)
        let regularSize = CGSize(width: 840, height: 96)
        let tallSize = CGSize(width: 840, height: 180)
        precondition(SubtitleBarLayout.fontSize(in: shortSize) < SubtitleBarLayout.fontSize(in: regularSize))
        precondition(SubtitleBarLayout.fontSize(in: regularSize) < SubtitleBarLayout.fontSize(in: tallSize))
        precondition(SubtitleBarLayout.fontSize(in: CGSize(width: 320, height: 180)) < SubtitleBarLayout.fontSize(in: tallSize))
        precondition(SubtitleBarLayout.fontSize(in: regularSize) == 16)
        precondition(SubtitleBarLayout.previousFontSize(in: regularSize) == 12)
        precondition(SubtitleBarLayout.currentLineCount(in: shortSize) == 1)
        precondition(SubtitleBarLayout.currentLineCount(in: regularSize) == 2)
        for size in [shortSize, regularSize, tallSize, CGSize(width: 5000, height: 300)] {
            precondition((13...18).contains(SubtitleBarLayout.fontSize(in: size)))
            precondition(SubtitleBarLayout.previousFontSize(in: size) < SubtitleBarLayout.fontSize(in: size))
        }
        print("Credential and subtitle-placement checks passed: mocked storage, rejected invalid keys, missing/denied access, and bottom placement across screen sizes. No real Keychain access.")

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
        precondition(source["text"] as? String == snapshot.source)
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
        for index in 1...9 {
            try speech.apply(type: "partial_transcript", text: "我们不需要\(index)")
            rollingPolicy.update(speech)
            precondition(rollingPolicy.next(at: Double(index) / 10, requestInFlight: false) == nil)
        }
        precondition(rollingPolicy.next(at: 0.999, requestInFlight: false) == nil)
        precondition(rollingPolicy.next(at: 1, requestInFlight: true) == nil)
        precondition(rollingPolicy.next(at: 1, requestInFlight: false)?.source == "我们不需要9")
        precondition(rollingPolicy.next(at: 2, requestInFlight: false) == nil) // unchanged input
        // Silence doesn't disable scheduling or require a new session. A changed
        // source after a long idle gap must be eligible at the same 1s policy.
        var idlePolicy = RollingTranslationPolicy()
        let beforeSilence = TranslationSnapshot(source: "你好", isProvisional: true, turnID: "idle")
        idlePolicy.update(snapshot: beforeSilence)
        precondition(idlePolicy.next(at: 0, requestInFlight: false) == beforeSilence)
        precondition(idlePolicy.next(at: 10, requestInFlight: false) == nil)
        let afterSilence = TranslationSnapshot(source: "继续讨论", isProvisional: true, turnID: "resumed")
        idlePolicy.update(snapshot: afterSilence)
        precondition(idlePolicy.next(at: 11, requestInFlight: false) == afterSilence)
        precondition(idlePolicy.attempts == 2)

        // Continue past the previous 60-request/60-second cutoffs while still
        // enforcing changed-input suppression, single-flight and 1s pacing.
        for index in 2..<3602 {
            let next = TranslationSnapshot(source: "Speech \(index)", isProvisional: true, turnID: "continuous")
            rollingPolicy.update(snapshot: next)
            precondition(rollingPolicy.next(at: Double(index), requestInFlight: true) == nil)
            precondition(rollingPolicy.next(at: Double(index) - 0.001, requestInFlight: false) == nil)
            precondition(rollingPolicy.next(at: Double(index), requestInFlight: false) == next)
            precondition(rollingPolicy.next(at: Double(index) + 1, requestInFlight: false) == nil)
        }
        precondition(rollingPolicy.attempts == 3602)
        var continuousTranscript = TranscriptText()
        var recentHistory = ConversationHistory()
        for index in 0..<400 {
            try continuousTranscript.apply(ScribeEvent(message_type: "committed_transcript", text: "Long session \(index)."), receivedAt: Double(index * 10))
        }
        recentHistory.update(continuousTranscript)
        precondition(continuousTranscript.committedSegments == 400 && continuousTranscript.segments.count <= 128)
        precondition(recentHistory.entries.count <= 256)
        precondition(recentHistory.entries.last?.turn.source == "Long session 399.")
        for sample in ["Bonjour, nous ne validons pas le contrat.", "この契約はまだ承認していません。", "We have not approved it."] {
            let multilingual = TranslationSnapshot(source: sample, isProvisional: false, turnID: "language-check")
            let body = try JSONSerialization.jsonObject(with: TranslationWire.body(for: multilingual)) as! [String: Any]
            let messages = body["messages"] as! [[String: String]]
            let payload = try JSONSerialization.jsonObject(with: Data(messages[1]["content"]!.utf8)) as! [String: Any]
            precondition(payload["text"] as? String == sample && payload["mandarin"] == nil)
            precondition(!messages[0]["content"]!.contains("Mandarin"))
        }

        // Simulate a local key failure without reading .env or creating a request.
        let failingTranslator = TextTranslation(keyLoader: { throw SpeechSetupError.invalidKey })
        let automatic = RollingTranslation(translator: failingTranslator)
        automatic.update(speech)
        precondition(automatic.attempts == 0) // launch/idle does not send anything
        automatic.beginSession()
        automatic.update(speech)
        precondition(automatic.attempts == 1 && !automatic.isEnabled && automatic.hasFailed)
        automatic.update(speech)
        precondition(automatic.attempts == 1) // no failure retry loop
        automatic.endSession()
        automatic.setEnabled(true)
        precondition(!automatic.hasFailed)
        automatic.update(speech)
        precondition(automatic.attempts == 1 && !automatic.isSourceActive)
        try checkSpeakerHistory()
        try checkLanguageControls()
        checkCaptionLayout()
        try checkBatchFlow()
        print("Speech/translation checks passed, including latest-text scheduling during continuous updates, no overlap/repeated input, hour-long synthetic scheduling, bounded history, and failure/disconnect gating. No .env, audio capture or network used.")
    }

    static func checkLanguageControls() throws {
        for speakers in [false, true] {
            let automatic = URLComponents(url: ScribeWire.url(speakerLabels: speakers), resolvingAgainstBaseURL: false)!.queryItems!
            precondition(!automatic.contains(where: { $0.name == "language_code" }))
            for language in SpeechSourceLanguage.allCases where language != .automatic {
                let url = ScribeWire.url(speakerLabels: speakers, sourceLanguage: language)
                let query = URLComponents(url: url, resolvingAgainstBaseURL: false)!.queryItems!
                precondition(query.filter { $0.name == "language_code" }.count == 1)
                precondition(query.contains(URLQueryItem(name: "language_code", value: language.rawValue)))
                precondition(query.contains(URLQueryItem(name: "diarize", value: "true")) == speakers)
                precondition(url.host == "openrouter.ai" && url.scheme == "wss")
            }
        }
        let dutch = "Als je mijn vorige video's bekijkt en nu kijkt, dan zul je merken dat ik de laatste tijd veel veranderd ben. En mijn gezicht is ook ronder geworden."
        let english = "If you compare my earlier videos with this one, you will notice that I have changed quite a lot recently. My face is rounder too."
        try TranslationLanguageCheck.validate(english)
        try TranslationLanguageCheck.validate("AI in Chinese is 人工智能. 人工 means manual.")
        try TranslationLanguageCheck.validate("The speaker uses 人工智能 to mean artificial intelligence, and explains that 人工 has a different meaning in another phrase.")
        try TranslationLanguageCheck.validate("OpenRouter, Scribe, Nemotron") // Short names: no forced classification.
        try TranslationLanguageCheck.validate("Ja.") // Short wrong-language fragments remain a known limitation.
        func response(_ content: String) throws -> TranslationResponse {
            try TranslationWire.response(JSONSerialization.data(withJSONObject: [
                "choices": [["message": ["content": content], "finish_reason": "stop"]],
                "usage": ["cost": 0.00001]
            ]))
        }
        let manual = TranslationSnapshot(source: dutch, isProvisional: false, turnID: "manual")
        let badManual = try response(dutch)
        do {
            _ = try badManual.completedTranslations(for: manual)
            preconditionFailure("Long Dutch output accepted as English")
        } catch TranslationFailure.nonEnglish(let language) { precondition(language == "nl") }
        precondition(badManual.usage?.cost == 0.00001) // Retain reported cost even when rejected.
        let batch = TranslationSnapshot(items: [
            TranslationItem(id: "one", source: dutch, isProvisional: false),
            TranslationItem(id: "two", source: "今天", isProvisional: true)
        ])
        let mixed = String(decoding: try JSONSerialization.data(withJSONObject: ["translations": ["one": dutch, "two": "Today"]]), as: UTF8.self)
        do {
            _ = try response(mixed).completedTranslations(for: batch)
            preconditionFailure("Valid IDs allowed a non-English translation")
        } catch TranslationFailure.nonEnglish { }
        let good = String(decoding: try JSONSerialization.data(withJSONObject: ["translations": ["one": english, "two": "Today"]]), as: UTF8.self)
        let accepted = try response(good).completedTranslations(for: batch)
        precondition(accepted.count == 2)
        print("Language controls passed: explicit/automatic speech query, Dutch response rejection before acceptance, valid English/source terms and retained cost. Offline fixtures only; recognition accuracy not measured.")
    }

    static func checkCaptionLayout() {
        let paragraph = "I am 1.6 meters tall. Where are you from? I am from Shanghai. What are your hobbies? I enjoy singing. Do you sing often?"
        let sections = CaptionLayout.sections(paragraph)
        precondition(sections.count >= 6)
        precondition(sections[0] == "I am 1.6 meters tall.") // decimal isn't a sentence break
        precondition(sections.joined(separator: " ") == paragraph) // full history loses no words
        let latest = CaptionLayout.latestSections(paragraph)
        precondition(latest == ["I enjoy singing.", "Do you sing often?"])
        precondition(!latest.joined().contains("Shanghai")) // live preview doesn't grow forever
        let noPunctuation = String(repeating: "word ", count: 150).trimmingCharacters(in: .whitespaces)
        let bounded = CaptionLayout.sections(noPunctuation)
        precondition(bounded.count > 1 && bounded.allSatisfy { $0.count <= CaptionLayout.maximumCharacters })
        precondition(bounded.joined(separator: " ") == noPunctuation)
        let cjk = String(repeating: "字", count: 500)
        precondition(CaptionLayout.sections(cjk).joined() == cjk)
        precondition(CaptionLayout.sections(cjk).allSatisfy { $0.count <= CaptionLayout.maximumCharacters })
        precondition(CaptionLayout.sections("  \n  ").isEmpty)
        precondition(CaptionLayout.sections("We do not approve.").joined() == "We do not approve.")
        print("Caption display checks passed: paragraph sentence breaks preserve decimals and words, latest preview stays short, and unpunctuated text remains bounded. Layout only; no speaker inference.")
    }

    static func checkBatchFlow() throws {
        func response(_ content: String, finish: String = "stop") throws -> TranslationResponse {
            try TranslationWire.response(JSONSerialization.data(withJSONObject: [
                "choices": [["message": ["content": content], "finish_reason": finish]],
                "usage": ["cost": 0.00003]
            ]))
        }
        var transcript = TranscriptText()
        for index in 0..<12 { try transcript.apply(type: "committed_transcript", text: "之前内容\(index)") }
        var history = ConversationHistory()
        // Continued new speech on every request, no pause/commit required. Each
        // request must include live speech and make progress on older history.
        for index in 0..<6 {
            try transcript.apply(type: "partial_transcript", text: "最新内容\(index)")
            history.update(transcript)
            let batch = history.nextBatch!
            let items = batch.items!
            precondition(items.count == 3 && items[0].source == "最新内容\(index)")
            precondition(items[1].source == "之前内容\(index * 2)")
            precondition(items[2].source == "之前内容\(index * 2 + 1)")
            precondition(items[0].isProvisional && items.dropFirst().allSatisfy { !$0.isProvisional })
            let request = try JSONSerialization.jsonObject(with: TranslationWire.body(for: batch)) as! [String: Any]
            let format = request["response_format"] as! [String: Any]
            precondition(format["type"] as? String == "json_schema")
            let schema = format["json_schema"] as! [String: Any]
            precondition(schema["strict"] as? Bool == true)
            precondition((request["reasoning"] as? [String: Bool])?["enabled"] == false)
            precondition(request["max_tokens"] as? Int == 1000 && request["stream"] as? Bool == false)
            let messages = request["messages"] as! [[String: String]]
            let payload = try JSONSerialization.jsonObject(with: Data(messages[1]["content"]!.utf8)) as! [String: Any]
            let segments = payload["segments"] as! [[String: String]]
            precondition(segments.map { $0["id"]! } == items.map(\.id))
            precondition(segments.map { $0["text"]! } == items.map(\.source))
            let answers = Dictionary(uniqueKeysWithValues: items.map { ($0.id, "English for \($0.source)") })
            let content = String(decoding: try JSONSerialization.data(withJSONObject: ["translations": answers]), as: UTF8.self)
            let decoded = try response(content)
            let english = try decoded.completedTranslations(for: batch)
            precondition(english.count == 3 && decoded.usage?.cost == 0.00003) // cost once per batch
            for item in items { history.accept(english[item.id]!, for: item.snapshot) }
            precondition(history.entries.last?.english == "English for 最新内容\(index)")
            precondition(history.entries.last?.turn.isProvisional == true)
        }
        precondition(history.entries.filter { !$0.turn.isProvisional }.allSatisfy { $0.english != nil })
        precondition(history.pendingCount == 0) // old history caught up during continuous speech

        try transcript.apply(type: "partial_transcript", text: "新问题")
        history.update(transcript)
        let single = history.nextBatch!
        let id = single.items![0].id
        let malformed: [[String: Any]] = [
            ["translations": [:]],
            ["translations": [id: "Valid", "invented-speaker": "Wrong"]],
            ["translations": [id: "  "]],
            ["translations": [id: 123]],
            ["translations": [id: "Valid"], "extra": "Wrong"]
        ]
        for value in malformed {
            let text = String(decoding: try JSONSerialization.data(withJSONObject: value), as: UTF8.self)
            do {
                _ = try response(text).completedTranslations(for: single)
                preconditionFailure("Invalid batch mapping accepted")
            } catch { }
        }
        do {
            _ = try response("{}", finish: "length").completedTranslations(for: single)
            preconditionFailure("Unfinished batch accepted")
        } catch { }

        var long = TranscriptText()
        try long.apply(type: "partial_transcript", text: String(repeating: "字", count: 1700))
        var longHistory = ConversationHistory()
        longHistory.update(long)
        precondition(longHistory.entries.map(\.turn.source).joined().count == 1700)
        let bounded = longHistory.nextBatch!
        precondition(bounded.items!.reduce(0, { $0 + $1.source.count }) <= 800)
        // Repeated identical pieces consume one translation entry, not a slot each.
        precondition(Set(bounded.items!.map(\.source)).count == bounded.items!.count)
        print("Batch flow checks passed: live and 12 older rows translated without a commit/pause, exact ID validation, bounded source budget and duplicate-source reuse. Synthetic model responses only.")
    }

    static func checkSpeakerHistory() throws {
        func event(_ json: String) throws -> ScribeEvent { try ScribeWire.event(Data(json.utf8)) }
        let options = URLComponents(url: ScribeWire.url, resolvingAgainstBaseURL: false)!.queryItems!
        precondition(options.contains(URLQueryItem(name: "model", value: "elevenlabs/scribe-v3-live")))
        precondition(options.contains(URLQueryItem(name: "diarize", value: "true")))
        precondition(!ScribeWire.url(speakerLabels: false).absoluteString.contains("diarize"))
        for labels in [false, true] {
            let query = URLComponents(url: ScribeWire.url(speakerLabels: labels), resolvingAgainstBaseURL: false)!.queryItems!
            precondition(!query.contains(where: { $0.name == "language_code" }))
        }

        var transcript = TranscriptText()
        try transcript.apply(event(#"{"message_type":"committed_transcript","segment_index":0,"text":"你好。可以。"}"#), receivedAt: 2)
        try transcript.apply(event(#"{"message_type":"partial_transcript","text":"下一句"}"#), receivedAt: 3)
        var history = ConversationHistory()
        history.update(transcript)
        precondition(history.entries.count == 2 && history.entries[0].turn.speaker == nil)
        precondition(history.entries[0].turn.timeLabel == "~00:02")
        // Delayed labels enrich the commit, without clearing the next speaker's partial.
        let labelled = try event(#"{"message_type":"diarized_transcript","segment_index":0,"text":"你好。可以。","words":[{"text":"你好。","start":0.5,"speaker_id":"speaker_0"},{"text":"可以。","start":1.5,"speaker_id":"speaker_1"}]}"#)
        try transcript.apply(labelled, receivedAt: 4)
        try transcript.apply(labelled, receivedAt: 4.1) // duplicate delivery
        history.update(transcript)
        precondition(transcript.committedSegments == 1 && transcript.partial == "下一句")
        precondition(history.entries.count == 3)
        precondition(history.entries[0].turn.speakerLabel == "Speaker 1")
        precondition(history.entries[1].turn.speakerLabel == "Speaker 2")
        precondition(history.entries[0].turn.timeLabel == "00:00")
        precondition(history.nextSnapshot?.source == "下一句") // live before history
        history.accept("Next sentence", for: history.nextSnapshot!)
        precondition(history.nextSnapshot?.source == "可以。") // newest committed before older
        let first = history.entries[0].turn.snapshot
        history.accept("Hello.", for: first)
        precondition(history.entries[0].english == "Hello.")
        precondition(history.nextSnapshot?.source == "可以。")
        // A correction to speaker metadata must not discard a valid translation.
        try transcript.apply(event(#"{"message_type":"speakers_merged","from_speaker_id":"speaker_0","to_speaker_id":"speaker_2"}"#), receivedAt: 5)
        history.update(transcript)
        precondition(history.entries[0].turn.speakerLabel == "Speaker 3" && history.entries[0].english == "Hello.")
        try transcript.apply(event(#"{"message_type":"speakers_merged","from_speaker_id":"speaker_2","to_speaker_id":"speaker_3"}"#), receivedAt: 5)
        history.update(transcript)
        precondition(history.entries[0].turn.speakerLabel == "Speaker 4")
        // Changed source invalidates the old English, and a late result cannot attach.
        try transcript.apply(event(#"{"message_type":"diarized_transcript","segment_index":0,"text":"再见。可以。","words":[{"text":"再见。","speaker_id":"speaker_3"},{"text":"可以。","speaker_id":"speaker_1"}]}"#), receivedAt: 6)
        history.update(transcript)
        history.accept("Hello.", for: first)
        precondition(history.entries[0].english == nil)
        // A word list that doesn't cover the text cannot safely attribute it.
        try transcript.apply(event(#"{"message_type":"diarized_transcript","segment_index":0,"text":"完整内容","words":[{"text":"不完整","speaker_id":"speaker_0"}]}"#), receivedAt: 7)
        history.update(transcript)
        precondition(history.entries[0].turn.source == "完整内容" && history.entries[0].turn.speaker == nil)

        var live = TranscriptText()
        try live.apply(type: "partial_transcript", text: "我们")
        var liveHistory = ConversationHistory()
        liveHistory.update(live)
        let draft = liveHistory.entries[0].turn
        try live.apply(type: "partial_transcript", text: "我们不需要")
        liveHistory.update(live)
        liveHistory.accept("We", for: draft.snapshot, requestedTurn: draft)
        precondition(liveHistory.entries[0].english == "We")
        precondition(liveHistory.entries[0].translatedTurn?.source == "我们")
        precondition(liveHistory.nextSnapshot?.source == "我们不需要")
        try live.apply(type: "committed_transcript", text: "我们不需要。")
        try live.apply(type: "partial_transcript", text: "另一个人")
        liveHistory.update(live)
        liveHistory.accept("We", for: draft.snapshot, requestedTurn: draft)
        precondition(liveHistory.entries.allSatisfy { $0.english == nil }) // no cross-turn result

        // Some commit envelopes omit the segment index: exact text plus commit
        // order links the later labelled event to the existing row.
        var unindexed = TranscriptText()
        try unindexed.apply(type: "committed_transcript", text: "你好。可以。")
        try unindexed.apply(labelled, receivedAt: 1)
        precondition(unindexed.segments.count == 1 && unindexed.committedSegments == 1)
        var long = TranscriptText()
        try long.apply(type: "committed_transcript", text: String(repeating: "字", count: 1700))
        var longHistory = ConversationHistory()
        longHistory.update(long)
        precondition(longHistory.entries.count == 8)
        precondition(longHistory.entries.map(\.turn.source).joined().count == 1700)
        precondition(longHistory.entries.allSatisfy { $0.turn.snapshot.source.count <= ConversationHistory.sourceChunkLimit && !$0.turn.snapshot.wasClipped })
        // Provider commits aren't speaker changes: adjacent segments may have
        // the same voice. Labels are session-local, and unknown remains unknown.
        var unknown = TranscriptText()
        try unknown.apply(event(#"{"message_type":"partial_transcript","text":"不知道","words":[{"text":"不知道","speaker_id":null}]}"#), receivedAt: 0)
        var unknownHistory = ConversationHistory()
        unknownHistory.update(unknown)
        precondition(unknownHistory.entries[0].turn.speakerLabel == "Unknown speaker")
        for index in 0..<140 {
            try unknown.apply(ScribeEvent(message_type: "committed_transcript", text: "片段\(index)", segment_index: index), receivedAt: Double(index))
        }
        unknownHistory.update(unknown)
        precondition(unknown.segments.count == 128 && unknownHistory.entries.count == 128)
        precondition(Set(unknownHistory.entries.map(\.id)).count == 128)
        precondition(ConversationHistory().entries.isEmpty) // new test clears history
        try checkLivePriority()
        print("Speaker history checks passed: split turns, delayed/duplicate events, speaker merges, source/result alignment, live revisions, unknown labels and bounded requests. Synthetic fixtures only.")
    }

    static func checkLivePriority() throws {
        // More history than could be translated in ten seconds must not hold
        // the newest caption behind an oldest-first request queue.
        var text = TranscriptText()
        for index in 0..<12 {
            try text.apply(type: "committed_transcript", text: "旧内容\(index)")
        }
        var history = ConversationHistory()
        var policy = RollingTranslationPolicy()
        for second in stride(from: 0, through: 12, by: 2) {
            try text.apply(type: "partial_transcript", text: "最新内容\(second)")
            history.update(text)
            policy.update(snapshot: history.nextSnapshot)
            let selected = policy.next(at: Double(second), requestInFlight: false)!
            precondition(selected.source == "最新内容\(second)")
            let turn = history.entries.last!.turn
            history.accept("Latest \(second)", for: selected, requestedTurn: turn)
        }
        // When newer speech needs no request, old rows can still fill in.
        precondition(history.nextSnapshot?.source == "旧内容11")

        var transition = TranscriptText()
        try transition.apply(type: "partial_transcript", text: "我们不需要。")
        var transitionHistory = ConversationHistory()
        transitionHistory.update(transition)
        let requested = transitionHistory.entries.last!.turn
        try transition.apply(type: "committed_transcript", text: "我们不需要。")
        transitionHistory.update(transition)
        precondition(transitionHistory.entries[0].id != requested.id)
        // A late result survives the ID transition if and only if its source matches.
        transitionHistory.accept("We do not need it.", for: requested.snapshot, requestedTurn: requested)
        precondition(transitionHistory.entries[0].english == "We do not need it.")
        precondition(transitionHistory.nextSnapshot == nil)
        try transition.apply(ScribeEvent(message_type: "diarized_transcript", text: "我们不需要。", segment_index: 0,
            words: [ScribeWord(text: "我们不需要。", start: 0, speaker_id: "speaker_1")]), receivedAt: 1)
        transitionHistory.update(transition)
        precondition(transitionHistory.entries[0].english == "We do not need it.")
        precondition(transitionHistory.entries[0].turn.speakerLabel == "Speaker 2")
        precondition(transitionHistory.nextSnapshot == nil)

        // A result completed before commit is reusable too. Changed wording,
        // including a changed negation, must never inherit that translation.
        var early = TranscriptText()
        try early.apply(type: "partial_transcript", text: "我们需要。")
        var earlyHistory = ConversationHistory()
        earlyHistory.update(early)
        earlyHistory.accept("We need it.", for: earlyHistory.nextSnapshot!)
        try early.apply(type: "committed_transcript", text: "我们需要。")
        earlyHistory.update(early)
        precondition(earlyHistory.entries[0].english == "We need it.")
        try early.apply(type: "committed_transcript", text: "我们不需要。")
        earlyHistory.update(early)
        precondition(earlyHistory.entries[1].english == nil)
        precondition(earlyHistory.nextSnapshot?.source == "我们不需要。")
        print("Live-priority regression checks passed: newest speech wins over a 12-row backlog, exact-source results survive commits, and changed negations are not reused.")
    }
}
