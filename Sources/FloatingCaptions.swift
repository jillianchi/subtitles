import AppKit
import SwiftUI

@MainActor
final class FloatingCaptions: ObservableObject {
    @Published private(set) var presentation = SubtitlePresentation()
    @Published private(set) var isPreview = false
    @Published private(set) var previewEntries: [ConversationEntry] = []
    @Published var aiActive = false
    private var panel: NSPanel?
    private weak var mainWindow: NSWindow?
    private var previewTask: Task<Void, Never>?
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
            let window = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 580, height: 300),
                styleMask: [.titled, .closable, .nonactivatingPanel], backing: .buffered, defer: false)
            window.title = "English captions"
            window.level = .floating
            window.isFloatingPanel = true
            window.hidesOnDeactivate = false
            window.isReleasedWhenClosed = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.contentView = NSHostingView(rootView: FloatingCaptionView(captions: self))
            window.center()
            window.setFrameAutosaveName("FloatingEnglishCaptions")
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
        guard !isPreview else { return }
        guard let entry else { presentation = SubtitlePresentation(); return }
        offer(entry)
    }

    private func offer(_ entry: ConversationEntry) {
        guard let english = entry.english else { return }
        presentation.offer(.init(id: entry.id, text: english))
        tick()
    }

    func tick() {
        var next = presentation
        next.tick(at: ProcessInfo.processInfo.systemUptime)
        // A no-op timer tick must not invalidate the UI four times a second.
        if next != presentation { presentation = next }
    }
    func toggleHold() {
        presentation.setHeld(!presentation.isHeld)
        tick()
    }

    func endPreview() {
        previewTask?.cancel()
        previewTask = nil
        isPreview = false
        presentation = SubtitlePresentation()
    }

    func startPreview() {
        endPreview()
        isPreview = true
        previewEntries = []
        show()
        previewTask = Task { [weak self] in
            let samples = [
                ("我们需要多区域部署。", "We need multi-region deployment.", "sample-1"),
                ("我们目前不需要多区域部署。", "We do not need multi-region deployment right now.", "sample-1"),
                ("先在新加坡部署。", "Let’s start with a deployment in Singapore.", "sample-2"),
                ("以后再扩展到其他区域。", "We can expand to other regions later.", "sample-3"),
                ("请确认数据保存在哪里。", "Please confirm where the data will be stored.", "sample-4")
            ]
            for (index, sample) in samples.enumerated() {
                guard let self, !Task.isCancelled else { return }
                let turn = ConversationTurn(id: sample.2, source: sample.0, speaker: nil,
                    seconds: Double(index * 4), hasAudioTime: false, isProvisional: index < 2, awaitingSpeakers: false)
                let entry = ConversationEntry(turn: turn, english: sample.1, translatedTurn: turn)
                if let position = self.previewEntries.firstIndex(where: { $0.id == entry.id }) {
                    self.previewEntries[position] = entry
                } else { self.previewEntries.append(entry) }
                self.offer(entry)
                do { try await Task.sleep(for: .seconds(4)) } catch { return }
            }
        }
    }
}

@MainActor
struct FloatingCaptionView: View {
    @ObservedObject var captions: FloatingCaptions
    @State private var showFullText = false
    @State private var inspectedText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(captions.isPreview ? "LOCAL PREVIEW · NO API" : (captions.aiActive ? "AI RUNNING · CHARGES APPLY" : "AI STOPPED"))
                    .font(.caption2.bold()).foregroundStyle(.secondary)
                Spacer()
                Text(captions.presentation.isHeld ? "DISPLAY HELD" : (captions.presentation.isRevision ? "Revised · may change" : "Excerpt · may change"))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Text(captions.presentation.current.flatMap { CaptionLayout.sections($0.text).dropLast().last }
                 ?? CaptionLayout.sections(captions.presentation.previous).last ?? " ")
                .font(.system(size: 15)).foregroundStyle(.secondary).lineLimit(2)
                .frame(height: 40, alignment: .topLeading)
            Text(captions.presentation.current.map { CaptionLayout.sections($0.text).last ?? $0.text }
                 ?? "Waiting for translated speech…")
                .font(.system(size: 22, weight: .medium)).lineSpacing(3).lineLimit(5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            HStack {
                Button("History") { captions.showHistory() }
                Button("Full text") {
                    inspectedText = captions.presentation.current?.text ?? "No caption yet"
                    showFullText = true
                }
                .popover(isPresented: $showFullText) {
                    ScrollView { Text(inspectedText).textSelection(.enabled).padding() }
                        .frame(width: 460, height: 240)
                }
                Button(captions.presentation.isHeld ? "Resume captions" : "Hold captions") { captions.toggleHold() }
                    .help("Holds only the display. Audio and AI charges continue. Resume jumps to the newest translation.")
                Spacer()
                Button(captions.isPreview ? "End preview" : "Stop AI") {
                    if captions.isPreview { captions.endPreview() } else { captions.stopAI?() }
                }.disabled(!captions.isPreview && !captions.aiActive)
            }.controlSize(.small)
        }.padding(16).frame(width: 580, height: 300).background(.regularMaterial)
    }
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
