import AppKit
import SwiftUI

@MainActor
struct CompanionView: View {
    @StateObject private var capture = AudioCapture()
    @StateObject private var captions = FloatingCaptions()

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Button("Open floating captions") { captions.show() }
                Spacer()
                Text("Closing captions hides them; Stop AI ends model requests.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 16).padding(.top, 12)
            TabView {
                AudioCaptureView(capture: capture)
                    .disabled(captions.isPreview)
                    .tabItem { Label("Live history & settings", systemImage: "waveform") }
                VStack(alignment: .leading, spacing: 12) {
                    Text("Try the floating subtitle layout").font(.title2.bold())
                    Text("Fictional Mandarin/English arrives every four seconds. The second caption corrects ‘need’ to ‘do not need’. No capture, credentials or model calls.")
                    HStack {
                        Button("Play local preview") { captions.startPreview() }
                            .disabled(capture.isBusy || capture.isCapturing || capture.transcription.isConnected || capture.transcription.isConnecting || capture.translation.isRequesting)
                        Button("End preview") {
                            captions.endPreview()
                            captions.receive(capture.rolling.latestCaption)
                        }.disabled(!captions.isPreview)
                    }
                    Text("Drag the floating window beside your video. Hold captions, then resume: it jumps to the newest result rather than replaying a backlog. Full text and source stay in history.")
                        .font(.callout).foregroundStyle(.secondary)
                    ScrollView {
                        ConversationHistoryRows(entries: captions.previewEntries, translationActive: false)
                    }
                }.padding(20)
                    .tabItem { Label("Local layout preview", systemImage: "text.bubble") }
            }
        }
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
}

@main
struct TranslationDemoApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycle.self) private var lifecycle
    var body: some Scene {
        Window("Conversation Companion — History", id: "main") { CompanionView() }
            .defaultSize(width: 800, height: 740)
            .windowResizability(.contentMinSize)
    }
}

@MainActor
final class AppLifecycle: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
