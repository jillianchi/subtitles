import AppKit
import SwiftUI

@MainActor
struct CompanionView: View {
    @StateObject private var capture = AudioCapture()
    @StateObject private var captions = FloatingCaptions()
    @State private var page = 0

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Image(systemName: "waveform.bubble.fill")
                    .font(.system(size: 26)).foregroundStyle(CompanionStyle.accent)
                    .frame(width: 48, height: 48)
                    .background(CompanionStyle.accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 14))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Conversation Companion").font(.system(size: 20, weight: .semibold))
                    Text("Mandarin → English · Stay in the conversation")
                        .font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Button { captions.show() } label: {
                    Label("Floating captions", systemImage: "pip")
                }.controlSize(.large)
                    .help("Open captions above other windows. Closing captions does not stop AI.")
            }.padding(24)
            HStack {
                Picker("Workspace", selection: $page) {
                    Text("Conversation").tag(0)
                    Text("Try a preview").tag(1)
                }.pickerStyle(.segmented).frame(width: 280)
                Spacer()
                Text("HISTORY IN MEMORY · NOT SAVED")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            }.padding(.horizontal, 24).padding(.bottom, 18)
            Divider()
            if page == 0 {
                AudioCaptureView(capture: capture)
                    .disabled(captions.isPreview)
                if captions.isPreview {
                    HStack {
                        Label("Preview is still running. End it to start live audio.", systemImage: "play.circle")
                        Spacer()
                        Button("End preview") { endPreview() }
                    }.font(.callout).padding(16)
                }
            } else {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("A little room to try things.").font(.title2.weight(.semibold))
                            Text("Explore captions with a fictional conversation. No audio capture or API calls.")
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(captions.isPreview ? "Replay preview" : "Play preview") { captions.startPreview() }
                            .buttonStyle(.borderedProminent)
                            .disabled(capture.isBusy || capture.isCapturing || captions.aiActive)
                        if captions.isPreview { Button("End preview") { endPreview() } }
                    }
                    if captions.aiActive || capture.isCapturing {
                        HStack {
                            Label("A session or local capture is still running.", systemImage: "waveform")
                            Spacer()
                            Button("Back to conversation") { page = 0 }
                        }.font(.callout).padding(12)
                            .background(CompanionStyle.surface, in: RoundedRectangle(cornerRadius: 10))
                    }
                    Label("Drag the floating window beside a video. Hold freezes the display; Resume shows the newest caption.", systemImage: "pip")
                        .font(.callout).foregroundStyle(.secondary)
                    ScrollView {
                        ConversationHistoryRows(entries: captions.previewEntries, translationActive: false).padding(16)
                    }.background(CompanionStyle.surface, in: RoundedRectangle(cornerRadius: 16))
                    Text("Authored preview · A caption changes from “need” to “do not need” to demonstrate revisions.")
                        .font(.caption).foregroundStyle(.secondary)
                }.padding(24).frame(maxHeight: .infinity)
            }
        }
        .frame(minWidth: 760, minHeight: 660)
        .background(CompanionStyle.canvas)
        .tint(CompanionStyle.accent)
        .background(MainWindowRegistration(captions: captions))
        .onAppear { captions.stopAI = { [weak capture] in capture?.disconnectAI() } }
        .onReceive(capture.rolling.$latestCaption) { captions.receive($0) }
        .onReceive(capture.transcription.$sessionEndsAt) { captions.sessionEndsAt = $0 }
        .onReceive(capture.transcription.$status) { captions.speechStatus = $0 }
        .onReceive(capture.rolling.$status) { captions.englishStatus = $0 }
        .onReceive(capture.rolling.$isEnabled) { captions.englishEnabled = $0 }
        .onReceive(capture.translation.$status) { captions.translationStatus = $0 }
        .onReceive(capture.transcription.$isConnected) { captions.aiActive = $0 || capture.transcription.isConnecting || capture.translation.isRequesting }
        .onReceive(capture.transcription.$isConnecting) { captions.aiActive = $0 || capture.transcription.isConnected || capture.translation.isRequesting }
        .onReceive(capture.translation.$isRequesting) { captions.aiActive = $0 || capture.transcription.isConnected || capture.transcription.isConnecting }
    }
    private func endPreview() {
        captions.endPreview()
        captions.receive(capture.rolling.latestCaption)
    }
}

@main
struct TranslationDemoApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycle.self) private var lifecycle
    var body: some Scene {
        Window("Conversation Companion — History", id: "main") { CompanionView() }
            .defaultSize(width: 940, height: 780)
            .windowResizability(.contentMinSize)
    }
}

@MainActor
final class AppLifecycle: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
