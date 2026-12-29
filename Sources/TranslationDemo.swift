import AppKit
import SwiftUI

// The separate text simulation replays authored text, unrelated to real audio.
struct CaptionFrame: Sendable {
    let mandarin: String
    let english: String
    let isSettled: Bool

    static let samples: [CaptionFrame] = [
        .init(
            mandarin: "我们目前不需要多区域部署，",
            english: "We don’t need multi-region deployment right now…",
            isSettled: false
        ),
        .init(
            mandarin: "我们目前不需要多区域部署，但是希望保留",
            english: "We don’t need multi-region deployment right now, but we want to keep…",
            isSettled: false
        ),
        .init(
            mandarin: "我们目前不需要多区域部署，但是希望保留未来扩展的可能性。",
            english: "We don’t need multi-region deployment right now, but we want to keep the option to expand later.",
            isSettled: true
        ),
    ]
}

@MainActor
final class CaptionPlayback: ObservableObject {
    @Published var frame: CaptionFrame?
    @Published var isPlaying = false
    private var task: Task<Void, Never>?

    func start() {
        stop()
        frame = nil
        isPlaying = true
        task = Task { [weak self] in
            for sample in CaptionFrame.samples {
                do {
                    // Artificial pacing to demonstrate incremental UI updates.
                    try await Task.sleep(for: .milliseconds(1200))
                } catch {
                    return
                }
                guard !Task.isCancelled, let self else { return }
                self.frame = sample
            }
            self?.isPlaying = false
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        isPlaying = false
    }

    func reset() {
        stop()
        frame = nil
    }
}

@MainActor
struct ContentView: View {
    @StateObject private var playback = CaptionPlayback()
    @State private var keepOnTop = false

    private let accent = Color(red: 0.16, green: 0.40, blue: 0.36)

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Label("CONVERSATION COMPANION", systemImage: "captions.bubble")
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(accent)
                Spacer()
                Text("TEXT SIMULATION")
                    .font(.system(size: 10, weight: .bold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(accent.opacity(0.10), in: Capsule())
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("Follow the conversation.")
                    .font(.system(size: 29, weight: .semibold, design: .rounded))
                Text("Mandarin → English · fictional technical discussion")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    Text("ENGLISH")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(captionStatus)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(playback.frame?.isSettled == true ? accent : .secondary)
                }
                Text(playback.frame?.english ?? "Start the sample to see a translation build as more words arrive.")
                    .font(.system(size: 23, weight: .medium))
                    .lineSpacing(5)
                    .frame(maxWidth: .infinity, minHeight: 105, alignment: .topLeading)
                    .textSelection(.enabled)
                    .accessibilityLabel("English caption")
                Divider()
                Text("MANDARIN SOURCE")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(playback.frame?.mandarin ?? "等待示例开始…")
                    .font(.system(size: 18))
                    .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)
                    .textSelection(.enabled)
            }
            .padding(22)
            .background(.background, in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(accent.opacity(0.15)))

            HStack(spacing: 12) {
                Button {
                    if playback.isPlaying { playback.stop() } else { playback.start() }
                } label: {
                    Label(playback.isPlaying ? "Stop sample" : "Play sample", systemImage: playback.isPlaying ? "stop.fill" : "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(accent)
                Button("Reset") { playback.reset() }
                    .buttonStyle(.bordered)
                Spacer()
                Toggle("Keep on top", isOn: $keepOnTop)
                    .toggleStyle(.checkbox)
                    .onChange(of: keepOnTop) { _, value in
                        for window in NSApplication.shared.windows where window.isVisible {
                            window.level = value ? .floating : .normal
                        }
                    }
            }

            Text("These captions are authored text on an artificial timer, unrelated to the real audio or AI in the other tab. Local capture continues until stopped or quit. AI transcription also ends after its 60-second test.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(28)
        .frame(minWidth: 640, idealWidth: 700, maxWidth: .infinity, minHeight: 560)
        .background(Color(nsColor: .windowBackgroundColor))
        .onDisappear { playback.stop() }
    }

    private var captionStatus: String {
        if playback.frame?.isSettled == true { return "Settled sample" }
        if playback.isPlaying { return "Provisional · more words arriving" }
        if playback.frame != nil { return "Stopped · incomplete sample" }
        return "Ready"
    }
}

@main
struct TranslationDemoApp: App {
    @NSApplicationDelegateAdaptor(AppLifecycle.self) private var lifecycle

    var body: some Scene {
        WindowGroup("Conversation Companion — Speech Test") {
            TabView {
                AudioCaptureView()
                    .tabItem { Label("Real audio test", systemImage: "waveform") }
                ContentView()
                    .tabItem { Label("Text simulation", systemImage: "text.bubble") }
            }
        }
        .defaultSize(width: 800, height: 860)
        .windowResizability(.contentMinSize)
    }
}

// Closing the last window exits the process, including any pending capture start.
@MainActor
final class AppLifecycle: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}
