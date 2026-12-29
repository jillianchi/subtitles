import SwiftUI

@MainActor
struct TranslationTestView: View {
    @ObservedObject var translation: TextTranslation
    @ObservedObject var rolling: RollingTranslation
    let transcript: TranscriptText
    @State private var isFollowing = true
    @State private var jumpRequest = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Conversation").font(.system(size: 18, weight: .semibold))
                Spacer()
                if isFollowing {
                    if rolling.history.pendingCount > 0 {
                        Text("\(rolling.history.pendingCount) awaiting English")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Following live").font(.caption).foregroundStyle(.secondary)
                } else {
                    Text("Reading history · live caption continues").font(.caption).foregroundStyle(.secondary)
                    Button("Jump to live") { jumpToLive() }.buttonStyle(.borderedProminent)
                }
            }.frame(height: 30)
            FollowingHistoryView(entries: rolling.history.entries,
                translationActive: rolling.isSourceActive && rolling.isEnabled && rolling.attempts < RollingTranslationPolicy.limit,
                jumpRequest: jumpRequest, onFollowingChanged: { isFollowing = $0 })
                .frame(minHeight: 120, maxHeight: .infinity)
                .background(CompanionStyle.surface, in: RoundedRectangle(cornerRadius: 16))

        }
        .onChange(of: rolling.isSourceActive) { _, active in
            if active { jumpToLive() }
        }
    }

    private func jumpToLive() {
        isFollowing = true
        jumpRequest += 1
    }

    var diagnostics: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(rolling.status)
            Text(translation.status).textSelection(.enabled)
            Text("Automatic attempts: \(rolling.attempts)/\(RollingTranslationPolicy.limit) · Reported text cost: \(String(format: "$%.8f", rolling.reportedCost))")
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
            Text("Sentence breaks are not speaker changes. Voice labels appear only when experimental metadata is supplied. Labels are estimates, not Zoom names. ~ times are approximate receipt times. A new speech test clears history.")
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
                VStack(spacing: 14) {
                    Image(systemName: "text.bubble").font(.system(size: 34, weight: .light))
                        .foregroundStyle(CompanionStyle.accent)
                    Text("Make space for the conversation.").font(.title3.weight(.medium))
                    Text("Choose an audio app above, then start a session.\nEnglish appears here as speech arrives.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Text("Use floating captions to follow along beside your video.")
                        .font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity).padding(.vertical, 64)

            }
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        if let speaker = (entry.translatedTurn ?? entry.turn).speaker {
                            Text("Voice \(speaker) · experimental").bold()
                        }
                        Text((entry.translatedTurn ?? entry.turn).timeLabel).monospacedDigit().foregroundStyle(.secondary)
                        Spacer()
                        Text(entry.turn.isProvisional ? "Draft · may change" : "Speech segment")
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
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(CompanionStyle.surface, in: RoundedRectangle(cornerRadius: 12))
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 2).fill(CompanionStyle.accent.opacity(entry.turn.isProvisional ? 0.3 : 0.7))
                        .frame(width: 3).padding(.vertical, 18)
                }
            }
        }.frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

struct CaptionSectionsView: View {
    let english: String

    var body: some View {
        let sections = CaptionLayout.sections(english)
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
                Text(section).font(.system(size: 17)).lineSpacing(5).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}
