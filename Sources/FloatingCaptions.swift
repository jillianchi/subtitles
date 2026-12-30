import AppKit
import SwiftUI

@MainActor
final class FloatingCaptions: ObservableObject {
    @Published private(set) var presentation = SubtitlePresentation()
    @Published var aiActive = false
    @Published var captureActive = false
    @Published var isBusy = false
    @Published var sessionStartedAt: Date?
    @Published var speechStatus = "Not listening. Press Start in the main window."
    @Published var englishStatus = "Automatic English has not started."
    @Published var translationStatus = "No English request made."
    @Published var englishEnabled = true
    private var panel: NSPanel?
    private weak var mainWindow: NSWindow?
    private var closeObserver: NSObjectProtocol?
    var stopSession: (() -> Void)?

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
            let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 96),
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
            window.contentMinSize = SubtitleBarLayout.minimumSize
            window.contentMaxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: 300)
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.contentView = SubtitleHostingView(rootView: FloatingCaptionView(captions: self))
            let frameName = "Subtitles.Bar.v2"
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

    func fitToScreen() {
        guard let panel, let screen = panel.screen ?? NSScreen.main else { return }
        panel.setFrame(SubtitleBarLayout.initialFrame(in: screen.visibleFrame), display: true)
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
    func hide() { panel?.orderOut(nil) }

}

@MainActor
struct FloatingCaptionView: View {
    @ObservedObject var captions: FloatingCaptions
    @State private var showSessionDetails = false

    var body: some View {
        GeometryReader { geometry in
            let font = SubtitleBarLayout.fontSize(in: geometry.size)
            let previousFont = SubtitleBarLayout.previousFontSize(in: geometry.size)
            VStack(spacing: 3) {
                VStack(spacing: 3) {
                    Text(captions.presentation.current.flatMap { CaptionLayout.sections($0.text).dropLast().last }
                         ?? CaptionLayout.sections(captions.presentation.previous).last ?? " ")
                        .font(.system(size: previousFont))
                        .foregroundStyle(.white.opacity(0.66)).lineLimit(1)
                        .frame(maxWidth: .infinity).frame(height: previousFont * 1.25)
                        .accessibilityLabel("Previous subtitle")
                    Text(captions.presentation.current.map { CaptionLayout.sections($0.text).last ?? $0.text }
                         ?? "Waiting for speech…")
                        .font(.system(size: font, weight: .medium)).foregroundStyle(.white)
                        .multilineTextAlignment(.center).lineSpacing(1)
                        .lineLimit(SubtitleBarLayout.currentLineCount(in: geometry.size))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .accessibilityLabel("Current subtitle; wording may change")
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .overlay(SubtitleDragSurface().help("Drag to move subtitles"))
                HStack(spacing: 10) {
                    Button { showSessionDetails = true } label: {
                        TimelineView(.periodic(from: .now, by: 1)) { context in
                            Text(sessionLabel(at: context.date, compact: geometry.size.width < 500)).font(.system(size: 10)).monospacedDigit().lineLimit(1)
                        }
                    }.help("Session status. Silence and hiding subtitles do not pause billing.")
                        .popover(isPresented: $showSessionDetails) {
                            VStack(alignment: .leading, spacing: 10) {
                                Text(captions.speechStatus)
                                Text(captions.englishStatus)
                                Text(captions.translationStatus)
                                Text("The session stays active until stopped or disconnected. Silence and hiding the bar do not pause billing.")
                            }.font(.callout).padding(16).frame(width: 340).textSelection(.enabled)
                        }
                    Spacer()
                    Button { captions.showHistory() } label: { Image(systemName: "clock.arrow.circlepath") }
                        .help("Open history").accessibilityLabel("Open history")
                    Button { captions.stopSession?() } label: { Image(systemName: "stop.fill") }
                        .disabled(captions.isBusy || (!captions.aiActive && !captions.captureActive))
                        .help("Stop session and audio capture").accessibilityLabel("Stop session")
                    Menu {
                        Button("Fit to screen width") { captions.fitToScreen() }
                        Button("Hide subtitles") { captions.hide() }
                    } label: { Image(systemName: "ellipsis") }
                        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                        .help("More subtitle controls").accessibilityLabel("More subtitle controls")
                    Button { captions.hide() } label: { Image(systemName: "xmark") }
                        .help("Close subtitles; session continues").accessibilityLabel("Close subtitle window")
                }.font(.system(size: 11)).foregroundStyle(.white.opacity(0.65)).buttonStyle(.plain)
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
        }
        .frame(minWidth: SubtitleBarLayout.minimumSize.width, minHeight: SubtitleBarLayout.minimumSize.height)
        .background(Color(white: 0.07).opacity(0.92), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .preferredColorScheme(.dark)
    }

    private func sessionLabel(at now: Date, compact: Bool) -> String {
        if let started = captions.sessionStartedAt {
            let seconds = max(0, Int(now.timeIntervalSince(started)))
            let state = captions.englishEnabled ? "Listening" : "English off"
            if compact { return "\(state) · charges apply" }
            return "\(state) · \(String(format: "%02d:%02d", seconds / 60, seconds % 60)) · charges apply"
        }
        if captions.aiActive { return "AI running · charges apply" }
        if captions.captureActive { return captions.isBusy ? "Stopping…" : "Audio capture only" }
        return "Stopped"
    }
}

// Native dragging over caption text; the footer remains interactive.
@MainActor
private struct SubtitleDragSurface: NSViewRepresentable {
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ nsView: DragView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { true }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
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
