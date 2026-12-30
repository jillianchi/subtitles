import AppKit
import SwiftUI

@MainActor
struct SubtitlesView: View {
    @StateObject private var capture = AudioCapture()
    @StateObject private var captions = FloatingCaptions()
    @State private var showKey = false
    @AppStorage("Subtitles.Appearance") private var appearance = AppAppearance.system.rawValue

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "captions.bubble").font(.system(size: 14))
                Text("Subtitles").font(.system(size: 13, weight: .semibold))
                Spacer()
                Button { captions.show() } label: {
                    Label("Show subtitles", systemImage: "pip")
                }.controlSize(.small).help("Open the floating bar. Closing it does not stop the session.")
            }.padding(.horizontal, 12).padding(.vertical, 9)
            Divider()
            AudioCaptureView(capture: capture, configureKey: { showKey = true })
        }
        .font(.system(size: 11))
        .frame(minWidth: 620, minHeight: 440)
        .background(CompanionStyle.canvas)
        .tint(CompanionStyle.accent)
        .preferredColorScheme((AppAppearance(rawValue: appearance) ?? .system).colorScheme)
        .background(MainWindowRegistration(captions: captions))
        .sheet(isPresented: $showKey) { APIKeyView() }
        .onAppear {
            let controller = capture
            captions.stopSession = { [weak controller] in controller?.requestStop() }
        }
        .onReceive(capture.$isCapturing) { captions.captureActive = $0 }
        .onReceive(capture.$isBusy) { captions.isBusy = $0 }
        .onReceive(capture.rolling.$latestCaption) { captions.receive($0) }
        .onReceive(capture.transcription.$sessionStartedAt) { captions.sessionStartedAt = $0 }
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
struct SubtitlesApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycle.self) private var lifecycle
    var body: some Scene {
        Window("Subtitles", id: "main") { SubtitlesView() }
            .defaultSize(width: 720, height: 600)
            .windowResizability(.contentMinSize)
            .commands {
                CommandGroup(after: .help) {
                    Button("Diagnostics…") {
                        NotificationCenter.default.post(name: .subtitlesDiagnostics, object: nil)
                    }
                }
            }
    }
}

@MainActor
final class AppLifecycle: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

extension Notification.Name {
    static let subtitlesDiagnostics = Notification.Name("Subtitles.ShowDiagnostics")
}
