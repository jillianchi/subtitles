import SwiftUI

@MainActor
struct TranslationTestView: View {
    @ObservedObject var translation: TextTranslation
    let transcript: TranscriptText

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text("ENGLISH TRANSLATION · MANUAL SNAPSHOT")
                .font(.caption.weight(.semibold))
            Text("Each click sends up to 800 recent Mandarin characters to OpenRouter and its text-model provider. Text-token charges apply. You can disconnect transcription first to stop its time-based billing.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Translate current text") {
                    translation.translate(TranslationSnapshot(transcript: transcript))
                }
                .buttonStyle(.borderedProminent)
                .disabled(translation.isRequesting || TranslationSnapshot(transcript: transcript).source.isEmpty)
                Button("Cancel translation") { translation.cancel() }
                    .disabled(!translation.isRequesting)
                if translation.isRequesting { ProgressView().controlSize(.small) }
            }
            Text(translation.status).font(.caption).textSelection(.enabled)
            ScrollView {
                Text(translation.english.isEmpty ? "English for the chosen snapshot will appear here." : translation.english)
                    .font(.title3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
            }
            .frame(height: 130)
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
            Text("This English matches the snapshot shown above, not subsequent speech. It does not update automatically and may contain recognition or translation errors.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}
