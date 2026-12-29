import AppKit
import SwiftUI

@MainActor
final class FloatingCaptions: ObservableObject {
    @Published private(set) var presentation = SubtitlePresentation()
    @Published var aiActive = false
    @Published var sessionEndsAt: Date?
    @Published var speechStatus = "No speech test running. Start a test from History."
    @Published var englishStatus = "Automatic English has not started."
    @Published var translationStatus = "No English request made."
    @Published var englishEnabled = true
    private var panel: NSPanel?
    private weak var mainWindow: NSWindow?
    private var closeObserver: NSObjectProtocol?
    var stopAI: (() -> Void)?

    func register(_ window: NSWindow) {
        guard mainWindow !== window else { return }
        mainWindow = window
        // Closing captions only hides them. Closing the main app quits all AI.
        closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification,
            object: window, queue: .main) { _ in
                MainActor.assumeIsolated { NSApp.terminate(nil) }
            }
    }

    func show() {
        if panel == nil {
            let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 840, height: 136),
                styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                backing: .buffered, defer: false)
            window.title = "Subtitles"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            for button in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] {
                window.standardWindowButton(button)?.isHidden = true
            }
            window.level = .floating
            window.isFloatingPanel = true
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.isMovableByWindowBackground = true
            window.isOpaque = false
            window.backgroundColor = .clear
            window.hasShadow = true
            window.contentMinSize = NSSize(width: 420, height: 126)
            window.contentMaxSize = NSSize(width: 2000, height: 220)
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.contentView = SubtitleHostingView(rootView: FloatingCaptionView(captions: self))
            let frameName = "Subtitles.Bar.v1"
            let restored = window.setFrameUsingName(frameName)
            if !restored || !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(window.frame) }) {
                let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
                if let screen { window.setFrame(SubtitleBarLayout.initialFrame(in: screen.visibleFrame), display: false) }
            }
            window.setFrameAutosaveName(frameName)
            panel = window
        }
        panel?.orderFrontRegardless()
    }

    func showHistory() {
        mainWindow?.deminiaturize(nil)
        mainWindow?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func receive(_ entry: ConversationEntry?) {
        guard let entry else { presentation = SubtitlePresentation(); return }
        offer(entry)
    }

    private func offer(_ entry: ConversationEntry) {
        guard let english = entry.english else { return }
        presentation.offer(.init(id: entry.id, text: english))
    }
    func toggleHold() {
        presentation.setHeld(!presentation.isHeld)
    }

    func hide() { panel?.orderOut(nil) }

}

@MainActor
struct FloatingCaptionView: View {
    @ObservedObject var captions: FloatingCaptions
    @State private var showFullText = false
    @State private var inspectedText = ""
    @State private var showSessionDetails = false

    var body: some View {
        VStack(spacing: 6) {
            Text(captions.presentation.current.flatMap { CaptionLayout.sections($0.text).dropLast().last }
                 ?? CaptionLayout.sections(captions.presentation.previous).last ?? " ")
                .font(.system(size: 14)).foregroundStyle(.white.opacity(0.66)).lineLimit(1)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Previous subtitle")
            Text(captions.presentation.current.map { CaptionLayout.sections($0.text).last ?? $0.text }
                 ?? "Waiting for speech…")
                .font(.system(size: 18, weight: .medium)).foregroundStyle(.white)
                .multilineTextAlignment(.center).lineSpacing(2).lineLimit(2)
                .frame(maxWidth: .infinity).frame(height: 46)
                .accessibilityLabel("Current subtitle; wording may change")
            HStack(spacing: 14) {
                Button { showSessionDetails = true } label: {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(sessionLabel(at: context.date)).font(.system(size: 10)).monospacedDigit()
                    }
                }.help("Session status. Silence and holding captions do not pause billing.")
                    .popover(isPresented: $showSessionDetails) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text(captions.speechStatus)
                            Text(captions.englishStatus)
                            Text(captions.translationStatus)
                            Text("The 60-second limit includes silence. Restart from the main window.")
                        }.font(.callout).padding(16).frame(width: 340).textSelection(.enabled)
                    }
                Spacer()
                Button { captions.showHistory() } label: { Image(systemName: "clock.arrow.circlepath") }
                    .help("Open history").accessibilityLabel("Open history")
                Button {
                    inspectedText = captions.presentation.current?.text ?? "No subtitle yet"
                    showFullText = true
                } label: { Image(systemName: "text.alignleft") }
                    .help("Read the full subtitle").accessibilityLabel("Read the full subtitle")
                    .popover(isPresented: $showFullText) {
                        ScrollView { Text(inspectedText).textSelection(.enabled).padding() }
                            .frame(width: 420, height: 200)
                    }
                Button { captions.toggleHold() } label: {
                    Image(systemName: captions.presentation.isHeld ? "play.fill" : "pause.fill")
                }.help(captions.presentation.isHeld ? "Resume with the latest subtitle" : "Hold display; AI and charges continue")
                    .accessibilityLabel(captions.presentation.isHeld ? "Resume subtitles" : "Hold subtitles")
                Button { captions.stopAI?() } label: { Image(systemName: "stop.fill") }
                    .disabled(!captions.aiActive).help("Stop AI").accessibilityLabel("Stop AI")
                Button { captions.hide() } label: { Image(systemName: "xmark") }
                    .help("Hide subtitles; session continues").accessibilityLabel("Hide subtitles")
            }.font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).buttonStyle(.plain)
        }
        .padding(.horizontal, 20).padding(.vertical, 12)
        .frame(minWidth: 420, maxWidth: .infinity, minHeight: 126, maxHeight: .infinity)
        .background(Color(white: 0.07).opacity(0.92), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .preferredColorScheme(.dark)
    }

    private func sessionLabel(at now: Date) -> String {
        if let ends = captions.sessionEndsAt {
            let seconds = max(0, Int(ceil(ends.timeIntervalSince(now))))
            let state = captions.presentation.isHeld ? "Held" : (captions.englishEnabled ? "Listening" : "English off")
            return seconds > 0 ? "\(state) · \(seconds)s · charges apply" : "Ending…"
        }
        return captions.aiActive ? "AI running · charges apply" : "Stopped"
    }
}

// Allow background/text dragging without intercepting the SwiftUI buttons.
@MainActor
private final class SubtitleHostingView: NSHostingView<FloatingCaptionView> {
    override var mouseDownCanMoveWindow: Bool { true }
}

struct MainWindowRegistration: NSViewRepresentable {
    let captions: FloatingCaptions
    func makeNSView(context: Context) -> RegistrationView {
        let view = RegistrationView()
        view.captions = captions
        return view
    }
    func updateNSView(_ nsView: RegistrationView, context: Context) {}
    final class RegistrationView: NSView {
        weak var captions: FloatingCaptions?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { captions?.register(window) }
        }
    }
}
