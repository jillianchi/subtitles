import AppKit
import SwiftUI

@MainActor
final class FloatingCaptions: ObservableObject {
    @Published private(set) var presentation = SubtitlePresentation()
    @Published private(set) var isPreview = false
    @Published private(set) var previewEntries: [ConversationEntry] = []
    @Published var aiActive = false
    @Published var sessionEndsAt: Date?
    @Published var speechStatus = "No speech test running. Start a test from History."
    @Published var englishStatus = "Automatic English has not started."
    @Published var translationStatus = "No English request made."
    @Published var englishEnabled = true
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
    }
    func toggleHold() {
        presentation.setHeld(!presentation.isHeld)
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
    @State private var showSessionDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Button { showSessionDetails = true } label: {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text(sessionLabel(at: context.date))
                            .font(.caption2.bold()).foregroundStyle(.secondary)
                    }
                }.buttonStyle(.plain)
                    .help("Session time and status. Pauses do not stop the 60-second timer.")
                    .popover(isPresented: $showSessionDetails) {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Speech and English status").font(.headline)
                            Text(captions.speechStatus)
                            Text(captions.englishStatus)
                            Text(captions.translationStatus)
                            Text("The 60-second timer includes silence. If the test has ended, open History and choose Start another session. Restarting is explicit and may incur charges.")
                            Button("Open History") { captions.showHistory() }
                        }.padding(16).frame(width: 360).textSelection(.enabled)
                    }
                Spacer()
                Text(!captions.isPreview && !captions.englishEnabled ? "ENGLISH OFF" : (captions.presentation.isHeld ? "DISPLAY HELD" : (captions.presentation.isRevision ? "Revised · may change" : "Excerpt · may change")))
                    .font(.caption2).foregroundStyle(.secondary)
            }
            Text(captions.presentation.current.flatMap { CaptionLayout.sections($0.text).dropLast().last }
                 ?? CaptionLayout.sections(captions.presentation.previous).last ?? " ")
                .font(.system(size: 20, weight: .medium)).lineSpacing(4).lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: 88, alignment: .topLeading)
                .foregroundStyle(.secondary)
                .accessibilityLabel("Previous English phrase")
            Divider().opacity(0.35)
            Text(captions.presentation.current.map { CaptionLayout.sections($0.text).last ?? $0.text }
                 ?? "Waiting for translated speech…")
                .font(.system(size: 20, weight: .medium)).lineSpacing(4).lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                .frame(height: 88, alignment: .topLeading)
                .accessibilityLabel("Current English phrase; may be incomplete or revised")
            HStack {
                Button("History", systemImage: "clock.arrow.circlepath") { captions.showHistory() }
                Button("Full text", systemImage: "text.alignleft") {
                    inspectedText = captions.presentation.current?.text ?? "No caption yet"
                    showFullText = true
                }
                .popover(isPresented: $showFullText) {
                    ScrollView { Text(inspectedText).textSelection(.enabled).padding() }
                        .frame(width: 460, height: 240)
                }
                Button(captions.presentation.isHeld ? "Resume" : "Hold", systemImage: captions.presentation.isHeld ? "play.fill" : "pause.fill") { captions.toggleHold() }
                    .help("Holds only the display. Audio and AI charges continue. Resume jumps to the newest translation.")
                Spacer()
                Button(captions.isPreview ? "End preview" : "Stop AI") {
                    if captions.isPreview { captions.endPreview() } else { captions.stopAI?() }
                }.disabled(!captions.isPreview && !captions.aiActive)
            }.controlSize(.small)
        }.padding(16).frame(width: 580, height: 300).background(.regularMaterial).tint(CompanionStyle.accent)
    }

    private func sessionLabel(at now: Date) -> String {
        if captions.isPreview { return "LOCAL PREVIEW · NO API" }
        if let ends = captions.sessionEndsAt {
            let seconds = max(0, Int(ceil(ends.timeIntervalSince(now))))
            return seconds > 0 ? "SPEECH LIVE · \(seconds)s LEFT · CHARGES APPLY" : "TEST ENDING"
        }
        return captions.aiActive ? "AI RUNNING · CHARGES APPLY" : "AI STOPPED · OPEN HISTORY TO START"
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
