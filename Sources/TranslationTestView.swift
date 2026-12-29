import SwiftUI

@MainActor
struct TranslationTestView: View {
    @ObservedObject var translation: TextTranslation
    @ObservedObject var rolling: RollingTranslation
    let transcript: TranscriptText
    @State private var isFollowing = true
    @State private var jumpRequest = 0
    @State private var showCaptionDetails = false
    @State private var inspectedCaption: ConversationEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            liveCaption
            HStack {
                Text("Conversation history").font(.headline)
                Spacer()
                if isFollowing {
                    if rolling.history.pendingCount > 0 {
                        Text("\(rolling.history.pendingCount) awaiting English")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Following conversation").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Reading history · live caption continues").font(.caption).foregroundStyle(.secondary)
                    Button("Jump to live") { jumpToLive() }.buttonStyle(.borderedProminent)
                }
            }.frame(height: 30)
            FollowingHistoryView(entries: rolling.history.entries,
                translationActive: rolling.isSourceActive && rolling.isEnabled && rolling.attempts < RollingTranslationPolicy.limit,
                jumpRequest: jumpRequest, onFollowingChanged: { isFollowing = $0 })
                .frame(minHeight: 120, maxHeight: .infinity)
                .background(Color.gray.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
            DisclosureGroup("Translation diagnostics & manual tools") {
                ScrollView { diagnostics.padding(.vertical, 8) }.frame(height: 160)
            }.font(.caption)
        }
        .onChange(of: rolling.isSourceActive) { _, active in
            if active { jumpToLive() }
        }
    }

    private func jumpToLive() {
        isFollowing = true
        jumpRequest += 1
    }

    private var liveCaption: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("LATEST ENGLISH").font(.caption.bold())
                if let caption = rolling.latestCaption {
                    let turn = caption.translatedTurn ?? caption.turn
                    Text(turn.speakerLabel).font(.callout.bold())
                    Text(turn.timeLabel).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer()
                if translation.isRequesting { ProgressView().controlSize(.mini) }
                Button {
                    inspectedCaption = rolling.latestCaption
                    showCaptionDetails = true
                } label: { Image(systemName: "info.circle") }
                    .buttonStyle(.plain).help("Full caption and Mandarin source")
                    .disabled(rolling.latestCaption == nil)
                    .popover(isPresented: $showCaptionDetails) {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                if let caption = inspectedCaption, let english = caption.english {
                                    Text("Full latest caption").font(.headline)
                                    CaptionSectionsView(english: english)
                                    Divider()
                                    Text("Mandarin source").font(.headline)
                                    Text(caption.translatedTurn?.source ?? caption.turn.source).textSelection(.enabled)
                                }
                            }.padding(16)
                        }.frame(width: 460, height: 360)
                    }
            }
            Text(rolling.latestCaption?.english.map { CaptionLayout.latestSections($0).joined(separator: "\n") }
                 ?? "English will appear here when speech is translated.")
                .font(.system(size: 20)).lineSpacing(3).lineLimit(5).textSelection(.enabled)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Text(rolling.isSourceActive ? "Latest two text sections · may lag or be revised" : "AI stopped · last caption remains visible")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(14).frame(height: 190)
        .background(Color.blue.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
    }

    private var diagnostics: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(rolling.status)
            Text(translation.status).textSelection(.enabled)
            Text("Automatic attempts: \(rolling.attempts)/30 · Reported text cost: \(String(format: "$%.8f", rolling.reportedCost))")
                .monospacedDigit()
            Text("Pieces awaiting current English: \(rolling.history.pendingCount) · Up to 3 pieces per request")
            Text("\(rolling.unreportedAttempts) attempts have no reported cost. Text sum excludes these, speech and manual requests; check Activity.")
            if let elapsed = translation.elapsedSeconds { Text(String(format: "Latest text request: %.2fs", elapsed)) }
            if let snapshot = translation.snapshot {
                DisclosureGroup("Latest request source") {
                    if let items = snapshot.items {
                        ForEach(items, id: \.id) { item in
                            Text("\(item.id) · \(item.isProvisional ? "provisional" : "committed")").bold()
                            Text(item.source).textSelection(.enabled)
                        }
                    } else {
                        Text(snapshot.source).textSelection(.enabled)
                    }
                    if snapshot.turnID == nil { Text(translation.english).textSelection(.enabled) }
                    if snapshot.wasClipped { Text("Only the latest 800 source characters were sent.") }
                }
            }
            DisclosureGroup("Model and usage") {
                Text("Requested: \(TranslationWire.model)")
                Text("Reported: \(translation.response?.model ?? "not reported")")
                Text("Provider: \(translation.response?.provider ?? "not reported") · automatic routing")
                Text("Finish reason: \(translation.response?.choices.first?.finish_reason ?? "not reported")")
                if let usage = translation.response?.usage {
                    Text("Input: \(usage.prompt_tokens.map(String.init) ?? "not reported") · Output: \(usage.completion_tokens.map(String.init) ?? "not reported") · Reasoning: \(usage.completion_tokens_details?.reasoning_tokens.map(String.init) ?? "not reported")")
                    Text(usage.cost.map { String(format: "Request cost: $%.8f", $0) } ?? "Request cost not reported")
                }
                if let id = translation.response?.id { Text("Request ID: \(id)").textSelection(.enabled) }
            }
            HStack {
                Button("Translate current text") { translation.translate(TranslationSnapshot(transcript: transcript)) }
                    .disabled(translation.isRequesting || (rolling.isEnabled && rolling.isSourceActive) || TranslationSnapshot(transcript: transcript).source.isEmpty)
                Button("Cancel translation") {
                    if rolling.isEnabled && rolling.isSourceActive { rolling.setEnabled(false) }
                    translation.cancel()
                }.disabled(!translation.isRequesting)
            }
            Text("Manual translation sends up to 800 characters and may incur token charges. Turn automatic mode off in settings first. Cancel may still be charged.")
            Text("Sentence breaks are not speaker changes. Unknown means voice labels were not supplied. Labels are estimates, not Zoom names. ~ times are approximate receipt times. A new speech test clears history.")
        }
        .font(.caption).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// Snapshots keep reading history still while live model updates continue.
struct ConversationHistoryRows: View {
    let entries: [ConversationEntry]
    let translationActive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if entries.isEmpty {
                Text("Speech and provisional English appear here as they arrive. LIVE entries can change before a provider commit.")
                    .foregroundStyle(.secondary).padding(12)
            }
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text((entry.translatedTurn ?? entry.turn).speakerLabel).bold()
                        Text((entry.translatedTurn ?? entry.turn).timeLabel).monospacedDigit().foregroundStyle(.secondary)
                        Text(entry.turn.isProvisional ? "LIVE · MAY CHANGE" : "COMMITTED")
                            .foregroundStyle(.secondary)
                    }.font(.caption)
                    if let english = entry.english {
                        CaptionSectionsView(english: english)
                    } else {
                        Text(translationActive ? "Waiting for English · included in a coming batch" : "English unavailable · automatic translation off, stopped or at limit")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    if let translated = entry.translatedTurn, translated.source != entry.turn.source {
                        Text("English reflects earlier live wording; an update is pending.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    DisclosureGroup("Mandarin source") {
                        Text(entry.translatedTurn?.source ?? entry.turn.source).textSelection(.enabled)
                    }.font(.caption).foregroundStyle(.secondary)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.gray.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
            }
        }.frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct CaptionSectionsView: View {
    let english: String

    var body: some View {
        let sections = CaptionLayout.sections(english)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(sections.enumerated()), id: \.offset) { index, section in
                if index > 0 { Divider() }
                Text(section).font(.title3).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
