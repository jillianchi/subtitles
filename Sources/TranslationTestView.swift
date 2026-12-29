import SwiftUI

@MainActor
struct TranslationTestView: View {
    @ObservedObject var translation: TextTranslation
    @ObservedObject var rolling: RollingTranslation
    let transcript: TranscriptText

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
            ScrollView {
                Text(translation.english.isEmpty ? "English will appear as Mandarin speech arrives when automatic mode is enabled." : translation.english)
                    .font(.title3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(height: 130)
            if let snapshot = translation.snapshot,
               snapshot != TranslationSnapshot(transcript: transcript), !translation.english.isEmpty {
                Text(rolling.isSourceActive && rolling.isEnabled
                     ? "Newer Mandarin is available. English reflects an earlier snapshot while the next update is processed."
                     : "English reflects an earlier snapshot of the Mandarin. Automatic updates are stopped; manual controls can translate the latest text.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let snapshot = translation.snapshot {
                Text(snapshot.isProvisional ? "PROVISIONAL SOURCE → PROVISIONAL TRANSLATION" : "PROVIDER-COMMITTED SOURCE · ACCURACY UNVERIFIED")
                    .font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                DisclosureGroup("Mandarin snapshot used for this translation") {
                    Text(snapshot.source).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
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
