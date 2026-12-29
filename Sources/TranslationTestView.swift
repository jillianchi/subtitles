import SwiftUI

@MainActor
struct TranslationTestView: View {
    @ObservedObject var translation: TextTranslation
    @ObservedObject var rolling: RollingTranslation
    let transcript: TranscriptText
    @State private var followLatest = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text("ENGLISH TRANSLATION")
                .font(.caption.weight(.semibold))
            Toggle("Automatic English during speech", isOn: Binding(get: { rolling.isEnabled }, set: { rolling.setEnabled($0) }))
                .toggleStyle(.checkbox)
            Text("Changed Mandarin text is sent to OpenRouter and its text-model provider, at most once every two seconds, with one request in flight and up to 30 attempts per speech test. Text-token charges apply in addition to speech billing.")
                .font(.caption).foregroundStyle(.secondary)
            Text(rolling.status).font(.caption)
            HStack {
                Text("Automatic attempts: \(rolling.attempts)/30")
                Text(String(format: "Reported text cost: $%.8f", rolling.reportedCost))
                if translation.isRequesting { ProgressView().controlSize(.small) }
            }
            .font(.caption).monospacedDigit()
            if rolling.unreportedAttempts > 0 {
                Text("\(rolling.unreportedAttempts) attempts have no reported cost. The sum above excludes these, manual requests and speech charges; check Activity.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(translation.status).font(.caption).textSelection(.enabled)
            if let caption = rolling.latestCaption, let english = caption.english {
                VStack(alignment: .leading, spacing: 6) {
                    Text("LATEST ENGLISH · \((caption.translatedTurn ?? caption.turn).timeLabel) · \((caption.translatedTurn ?? caption.turn).speakerLabel)")
                        .font(.caption.bold())
                    CaptionSectionsView(english: english, latestOnly: true)
                    if CaptionLayout.sections(english).count > 2 {
                        Text("Latest two text sections · expand below to read the rest")
                            .font(.caption).foregroundStyle(.secondary)
                        DisclosureGroup("Full translation for this caption") {
                            CaptionSectionsView(english: english)
                        }.font(.callout)
                    }
                    Text("Most recent live caption received; it can lag behind speech. It stays visible while the next update is processed.")
                        .font(.caption).foregroundStyle(.secondary)
                    DisclosureGroup("Caption's Mandarin source") {
                        Text(caption.translatedTurn?.source ?? caption.turn.source).textSelection(.enabled)
                    }.font(.callout)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }
            Text("Conversation history · newest speech is translated first; older rows may wait")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Follow latest · turn off to read earlier speech", isOn: $followLatest)
                .toggleStyle(.checkbox).font(.caption)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if rolling.history.entries.isEmpty {
                            Text("Conversation history will appear here as speech arrives.").foregroundStyle(.secondary)
                        }
                        ForEach(rolling.history.entries) { entry in
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text((entry.translatedTurn ?? entry.turn).timeLabel).monospacedDigit()
                                    Text((entry.translatedTurn ?? entry.turn).speakerLabel).bold()
                                    Text(entry.turn.isProvisional ? "LIVE · MAY CHANGE" : "COMMITTED")
                                        .foregroundStyle(.secondary)
                                }.font(.caption)
                                if let english = entry.english {
                                    CaptionSectionsView(english: english)
                                } else {
                                    Text(rolling.isSourceActive && rolling.isEnabled &&
                                     (rolling.attempts < RollingTranslationPolicy.limit || translation.isRequesting)
                                     ? "Waiting for English · newer speech has priority" : "English unavailable · automatic translation off, stopped or at limit")
                                        .font(.title3).foregroundStyle(.secondary)
                                }
                                if entry.turn.awaitingSpeakers {
                                    Text("Speaker labels pending or unavailable").font(.caption2).foregroundStyle(.secondary)
                                }
                                if let translated = entry.translatedTurn, translated.source != entry.turn.source {
                                    Text("English reflects earlier live wording; the next update is pending.")
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                                DisclosureGroup("Mandarin source") {
                                    Text(entry.translatedTurn?.source ?? entry.turn.source).textSelection(.enabled)
                                }.font(.callout)
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(entry.turn.isProvisional ? Color.orange.opacity(0.08) : Color.gray.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 8))
                        }
                        Color.clear.frame(height: 1).id("history-bottom")
                    }
                }
                .frame(height: 290)
                .onChange(of: rolling.history.entries.map { "\($0.id)|\($0.turn.source)|\($0.turn.speaker ?? "unknown")|\($0.english ?? "")" }) { _, _ in
                    if followLatest { proxy.scrollTo("history-bottom", anchor: .bottom) }
                }
                .onChange(of: followLatest) { _, enabled in
                    if enabled { proxy.scrollTo("history-bottom", anchor: .bottom) }
                }
            }
            Text("Sentence breaks are for reading, not speaker changes. Unknown means speaker information was not supplied. Speaker detection must be enabled to test voice labels; they are estimates, not Zoom names. ~ timestamps mark approximate receipt time. A new speech test clears history.")
                .font(.caption).foregroundStyle(.secondary)
            if let snapshot = translation.snapshot {
                DisclosureGroup("Most recent translation request and source") {
                    Text(snapshot.isProvisional ? "Provisional source · may change" : "Committed source · accuracy unverified")
                        .font(.caption).foregroundStyle(.secondary)
                    Text(snapshot.source).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if snapshot.turnID == nil && !translation.english.isEmpty {
                        Text(translation.english).textSelection(.enabled)
                    }
                    if snapshot.wasClipped {
                        Text("Only the latest 800 characters were included; earlier context was omitted.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .font(.callout)
            }
            HStack {
                if let elapsed = translation.elapsedSeconds {
                    Text(String(format: "Request time: %.2fs", elapsed))
                }
                if let cost = translation.response?.usage?.cost {
                    Text(String(format: "Reported cost: $%.8f", cost))
                } else if translation.response != nil {
                    Text("Cost not reported · check Activity")
                }
            }
            .font(.caption).monospacedDigit()
            DisclosureGroup("Translation request details") {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Requested model: \(TranslationWire.model)")
                    Text("Reported model: \(translation.response?.model ?? "not reported")")
                    Text("Provider: \(translation.response?.provider ?? "not reported") · automatic routing")
                    Text("Finish reason: \(translation.response?.choices.first?.finish_reason ?? "not reported")")
                    if let usage = translation.response?.usage {
                        Text("Input tokens: \(usage.prompt_tokens.map(String.init) ?? "not reported") · Output tokens: \(usage.completion_tokens.map(String.init) ?? "not reported")")
                        Text("Reasoning tokens: \(usage.completion_tokens_details?.reasoning_tokens.map(String.init) ?? "not reported") · requested disabled")
                    }
                    if let id = translation.response?.id { Text("Request ID: \(id)").textSelection(.enabled) }
                }
                .font(.caption).foregroundStyle(.secondary)
            }
            DisclosureGroup("Manual snapshot controls") {
                HStack {
                    Button("Translate current text") { translation.translate(TranslationSnapshot(transcript: transcript)) }
                        .disabled(translation.isRequesting || (rolling.isEnabled && rolling.isSourceActive) || TranslationSnapshot(transcript: transcript).source.isEmpty)
                    Button("Cancel translation") {
                        if rolling.isEnabled && rolling.isSourceActive { rolling.setEnabled(false) }
                        translation.cancel()
                    }
                    .disabled(!translation.isRequesting)
                }
                Text("Turn automatic mode off to make a single manual request. Each click sends up to 800 characters and may incur token charges.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text("English matches the source snapshot shown above and can lag behind new speech. Provisional words may be revised; recognition and translation can both make mistakes.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

private struct CaptionSectionsView: View {
    let english: String
    var latestOnly = false

    var body: some View {
        let sections = latestOnly ? CaptionLayout.latestSections(english) : CaptionLayout.sections(english)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                if index > 0 { Divider() }
                Text(section).font(.title3).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
