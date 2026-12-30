import AppKit
import SwiftUI

@MainActor
struct SpeechTimingView: View {
    @ObservedObject var transcription: RealtimeTranscription
    @ObservedObject var translation: TextTranslation
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(transcription.measuredModel ?? "No speech session measured yet").bold()
                Spacer()
                Button(copied ? "Copied" : "Copy timing summary") {
                    let summary = """
                    Subtitles \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown")
                    Speech model requested: \(transcription.measuredModel ?? "none")
                    Speech language requested: \(transcription.requestedSourceLanguage?.title ?? "none")
                    \(transcription.timing.summary(at: ProcessInfo.processInfo.systemUptime))
                    Last finished English request (including failures): \(SpeechTiming.seconds(translation.lastFinishedElapsedSeconds))
                    Translation pacing: >=\(String(format: "%.0f", RollingTranslationPolicy.interval)) s between starts; no session attempt cap; up to 3 pieces per request; nonstreaming response.
                    """
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(summary, forType: .string)
                    copied = true
                }.disabled(transcription.measuredModel == nil)
            }
            Text("Play the public clip first, then start transcription. After 20–30 seconds, Stop and copy this summary. It contains timings only, with no transcript or key.")
                .foregroundStyle(.secondary)
            Text("Audio sends started: \(transcription.timing.sendsStarted) · ready → send start: latest \(SpeechTiming.milliseconds(transcription.timing.latestReadyToSendSeconds)) · peak \(SpeechTiming.milliseconds(transcription.timing.latestReadyToSendSeconds == nil ? nil : transcription.timing.peakReadyToSendSeconds))")
            Text("Socket-send call: peak \(SpeechTiming.milliseconds(transcription.timing.latestSendCallSeconds == nil ? nil : transcription.timing.peakSendCallSeconds)) · queued audio peak: \(SpeechTiming.milliseconds(transcription.timing.peakOutstandingAudioSeconds))")
            Text("Changed transcript partials: \(transcription.timing.partialUpdates) · first after send: \(SpeechTiming.seconds(transcription.timing.firstPartialAfterSendSeconds))")
            Text("Partial-update gaps: average \(SpeechTiming.seconds(transcription.timing.averagePartialGapSeconds)) · largest \(SpeechTiming.seconds(transcription.timing.largestPartialGapSeconds))")
            Text("Time since last partial (freezes at Stop): \(SpeechTiming.seconds(transcription.timing.partialAge(at: ProcessInfo.processInfo.systemUptime)))")
            Text("Last finished English request: \(SpeechTiming.seconds(translation.lastFinishedElapsedSeconds))\(translation.isRequesting ? " · another request running" : "")")
            Text("Latest transcript · may change").bold()
            Text(String((transcription.transcript.partial.isEmpty
                ? transcription.transcript.segments.last?.text ?? "Waiting for speech…"
                : transcription.transcript.partial).suffix(200)))
                .lineLimit(3).textSelection(.enabled)
            Text("Ready-to-send starts after a 100 ms audio chunk is collected. Send completion is local, not proof of server receipt. Partial gaps include silence and aren't word-to-caption latency. These numbers cannot separate network, router and speech-model delay.")
                .foregroundStyle(.secondary)
        }.font(.caption).monospacedDigit().textSelection(.enabled)
            .padding(10).background(Color.gray.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .onChange(of: transcription.measuredModel) { _, _ in copied = false }
            .onChange(of: transcription.isConnecting) { _, connecting in if connecting { copied = false } }
    }
}
