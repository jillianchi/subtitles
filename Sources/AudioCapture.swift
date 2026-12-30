import AppKit
import AudioToolbox
import CoreMedia
import CoreGraphics
import ScreenCaptureKit
import SwiftUI

struct AudioReading: Sendable {
    let decibels: Double
    let buffers: Int
    let formatSupported: Bool
}

// ScreenCaptureKit delivers samples on this object's serial queue, away from UI work.
// Only that queue accesses the meter/PCM state. Callbacks pass value copies,
// never the system's sample buffer references.
final class AudioMeterOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "conversation-companion.audio-meter")
    private var buffers = 0
    private var lastUpdate: UInt64 = 0
    private var pcmPending = Data()
    private let onReading: @Sendable (AudioReading) -> Void
    private let onError: @Sendable (String) -> Void
    private let onPCM: (@Sendable (CapturedAudioChunk) -> Void)?

    init(onReading: @escaping @Sendable (AudioReading) -> Void,
         onError: @escaping @Sendable (String) -> Void,
         onPCM: (@Sendable (CapturedAudioChunk) -> Void)? = nil) {
        self.onReading = onReading
        self.onError = onError
        self.onPCM = onPCM
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                of outputType: SCStreamOutputType) {
        guard outputType == .audio, sampleBuffer.isValid else { return }
        buffers += 1
        let now = DispatchTime.now().uptimeNanoseconds
        let shouldReport = now - lastUpdate >= 100_000_000
        guard shouldReport || onPCM != nil else { return }
        if shouldReport { lastUpdate = now }

        // SCK supplies linear PCM. Copy this buffer only to compute a level;
        // Meter-only mode never sends samples. Transcription mode also converts
        // every buffer, not only the ten per second used for meter updates.
        guard let description = CMSampleBufferGetFormatDescription(sampleBuffer),
              let format = CMAudioFormatDescriptionGetStreamBasicDescription(description),
              format.pointee.mFormatID == kAudioFormatLinearPCM,
              format.pointee.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.pointee.mBitsPerChannel == 32,
              let block = CMSampleBufferGetDataBuffer(sampleBuffer) else {
            if shouldReport { onReading(.init(decibels: -60, buffers: buffers, formatSupported: false)) }
            return
        }
        let byteCount = CMBlockBufferGetDataLength(block)
        guard byteCount > 0, byteCount % MemoryLayout<Float>.size == 0 else { return }
        var samples = [Float](repeating: 0, count: byteCount / MemoryLayout<Float>.size)
        let status = samples.withUnsafeMutableBytes {
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: byteCount,
                                       destination: $0.baseAddress!)
        }
        guard status == kCMBlockBufferNoErr else { return }
        if let onPCM {
            guard format.pointee.mSampleRate == Double(ScribeWire.sampleRate),
                  format.pointee.mChannelsPerFrame == 1 else {
                if shouldReport { onReading(.init(decibels: -60, buffers: buffers, formatSupported: false)) }
                return
            }
            pcmPending.append(ScribeWire.pcm16(samples))
            while pcmPending.count >= ScribeWire.chunkBytes {
                onPCM(.init(data: Data(pcmPending.prefix(ScribeWire.chunkBytes)),
                            readyAt: ProcessInfo.processInfo.systemUptime))
                pcmPending.removeFirst(ScribeWire.chunkBytes)
            }
        }
        guard shouldReport else { return }
        let energy = samples.reduce(0.0) { sum, sample in
            let value = Double(sample)
            return sum + (value.isFinite ? value * value : 0)
        }
        let rms = sqrt(energy / Double(samples.count))
        let db = max(-60, min(0, 20 * log10(max(rms, 0.000001))))
        onReading(.init(decibels: db, buffers: buffers, formatSupported: true))
    }

    func stream(_ stream: SCStream, didStopWithError error: any Error) {
        onError(error.localizedDescription)
    }
}

@MainActor
final class AudioCapture: ObservableObject {
    let transcription: RealtimeTranscription
    let translation: TextTranslation
    let rolling: RollingTranslation
    @Published private(set) var applications: [SCRunningApplication] = []
    @Published var selectedPID: Int32 = 0
    @Published private(set) var isBusy = false
    @Published private(set) var isCapturing = false
    @Published private(set) var status = "Choose the app playing your audio."
    @Published private(set) var decibels = -60.0
    @Published private(set) var buffers = 0
    @Published private(set) var needsCapturePermission = false
    @Published private(set) var requestedPermissionThisLaunch = false
    private var stream: SCStream?
    private var output: AudioMeterOutput?
    private var session = UUID()

    init() {
        let text = TextTranslation()
        let automatic = RollingTranslation(translator: text)
        let speech = RealtimeTranscription()
        translation = text
        rolling = automatic
        transcription = speech
        speech.onSessionStarted = { [weak automatic] in automatic?.beginSession() }
        speech.onTranscriptChanged = { [weak automatic] text in automatic?.update(text) }
        speech.onSessionStopped = { [weak automatic] in automatic?.endSession() }
    }

    private func hasCapturePermission() -> Bool {
        let allowed = CGPreflightScreenCaptureAccess()
        needsCapturePermission = !allowed
        if !allowed {
            applications = []
            selectedPID = 0
            status = "macOS has not granted capture access to this running build. Use Grant capture access, then quit/reopen if requested. If Settings already shows access, quit this app and remove/re-add its entry for this build in Screen & System Audio Recording."
        }
        return allowed
    }

    func requestCapturePermission() {
        guard !isBusy, !isCapturing, !requestedPermissionThisLaunch else { return }
        requestedPermissionThisLaunch = true
        needsCapturePermission = !CGRequestScreenCaptureAccess()
        status = needsCapturePermission
            ? "Permission requested once. Check System Settings → Privacy & Security → Screen & System Audio Recording, then quit/reopen this app. Opening the app picker will not request permission again."
            : "Capture permission granted. Open the app picker to choose your audio source."
        if !needsCapturePermission { Task { await loadApplications() } }
    }

    func openCaptureSettings() {
        guard let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") else { return }
        NSWorkspace.shared.open(url)
    }

    func loadApplications() async {
        guard !isBusy, !isCapturing else { return }
        guard hasCapturePermission() else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            // Audio belongs to an application, not just its visible windows.
            // Do not hide sources when their windows are minimized/on another Space.
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            applications = content.applications.filter {
                $0.processID != ProcessInfo.processInfo.processIdentifier && !$0.applicationName.isEmpty
            }.sorted { $0.applicationName.localizedCaseInsensitiveCompare($1.applicationName) == .orderedAscending }
            if !applications.contains(where: { $0.processID == selectedPID }) {
                selectedPID = 0
            }
            status = applications.isEmpty
                ? "macOS returned no named capture apps. Open a browser on this Mac, check capture permission, then reopen the app picker."
                : "Choose the app playing your audio. If it is missing, launch it and reopen the app picker."
        } catch {
            applications = []
            selectedPID = 0
            let detail = error as NSError
            status = "Cannot list apps (code \(detail.code)): \(error.localizedDescription). Check capture permission, then quit/reopen this build."
            needsCapturePermission = !CGPreflightScreenCaptureAccess()
        }
    }

    func start(transcribe: Bool = false) async {
        guard !isBusy, !isCapturing, selectedPID != 0 else { return }
        guard hasCapturePermission() else { return }
        isBusy = true
        defer { isBusy = false }
        buffers = 0
        decibels = -60
        let token = UUID()
        session = token
        do {
            // Refresh: browsers can quit or displays can change after selection.
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
            guard let app = content.applications.first(where: { $0.processID == selectedPID }),
                  let display = content.displays.first else {
                status = "The app or display is no longer available. Reopen the app picker."
                return
            }
            let filter = SCContentFilter(display: display, including: [app], exceptingWindows: [])
            if transcribe {
                translation.reset()
                try await transcription.connect()
            }
            let configuration = SCStreamConfiguration()
            configuration.capturesAudio = true
            configuration.excludesCurrentProcessAudio = true
            // ScreenCaptureKit performs the resampling/downmix for STT mode.
            configuration.sampleRate = transcribe ? ScribeWire.sampleRate : 48_000
            configuration.channelCount = transcribe ? 1 : 2
            // The stream API uses a display filter, but no screen output is registered.
            configuration.width = 2
            configuration.height = 2
            configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
            if #available(macOS 15.0, *) { configuration.captureMicrophone = false }

            let sendPCM: (@Sendable (CapturedAudioChunk) -> Void)?
            if transcribe {
                sendPCM = { [weak self] data in
                    Task { @MainActor [weak self] in
                        guard let self, self.session == token else { return }
                        self.transcription.enqueue(data)
                    }
                }
            } else {
                sendPCM = nil
            }
            let meter = AudioMeterOutput(onReading: { [weak self] reading in
                Task { @MainActor [weak self] in
                    guard let self, self.session == token else { return }
                    self.buffers = reading.buffers
                    self.decibels = reading.decibels
                    self.status = reading.formatSupported
                        ? "Receiving audio buffers. Pause and resume the video to check the level."
                        : "Audio arrived, but its sample format is unsupported by this meter."
                    if !reading.formatSupported && self.transcription.isConnected {
                        self.transcription.stop(message: "Unsupported capture format. Connection closed without sending those samples.")
                    }
                }
            }, onError: { [weak self] message in
                Task { @MainActor [weak self] in
                    guard let self, self.session == token else { return }
                    self.session = UUID()
                    self.isCapturing = false
                    self.stream = nil
                    self.output = nil
                    self.decibels = -60
                    self.status = "Capture stopped: \(message)"
                    self.transcription.stop(message: "Audio capture stopped; realtime connection closed. Unfinished text remains provisional.")
                }
            }, onPCM: sendPCM)
            let capture = SCStream(filter: filter, configuration: configuration, delegate: meter)
            try capture.addStreamOutput(meter, type: .audio, sampleHandlerQueue: meter.queue)
            output = meter
            stream = capture
            try await capture.startCapture()
            guard session == token else {
                try? await capture.stopCapture()
                return
            }
            isCapturing = true
            if buffers == 0 { status = "Capture started; waiting for audio buffers. Play an unmuted video in the selected browser." }
        } catch {
            transcription.stop(message: "Could not start transcription/capture: \(error.localizedDescription)")
            session = UUID()
            stream = nil
            output = nil
            status = "Could not start capture: \(error.localizedDescription)"
        }
    }

    func stop() async {
        guard !isBusy else { return }
        disconnectAI()
        isBusy = true
        defer { isBusy = false }
        session = UUID()
        let capture = stream
        do {
            try await capture?.stopCapture()
            stream = nil
            output = nil
            isCapturing = false
            decibels = -60
            status = "Stopped. No audio is being processed."
        } catch {
            // Keep the stream and Stop available if the system did not confirm stop.
            status = "Stop failed: \(error.localizedDescription). Try Stop again or quit the app."
        }
    }

    // Both UI stop controls use this entry point: disconnect models immediately,
    // then await the operating system's capture shutdown.
    func requestStop() {
        disconnectAI()
        Task { await stop() }
    }

    func disconnectAI() {
        transcription.stop()
        translation.cancel()
    }
}

@MainActor
struct AudioCaptureView: View {
    @ObservedObject var capture: AudioCapture
    let configureKey: () -> Void

    var body: some View {
        SpeechTestView(capture: capture, transcription: capture.transcription,
            translation: capture.translation, rolling: capture.rolling, configureKey: configureKey)
            .padding(12)
    }
}

@MainActor
struct SpeechTestView: View {
    @ObservedObject var capture: AudioCapture
    @ObservedObject var transcription: RealtimeTranscription
    @ObservedObject var translation: TextTranslation
    @ObservedObject var rolling: RollingTranslation
    let configureKey: () -> Void
    @State private var showDiagnostics = false
    @State private var showApps = false
    @AppStorage("Subtitles.Appearance") private var appearance = AppAppearance.system.rawValue
    @AppStorage("Subtitles.SourceLanguage") private var sourceLanguage = SpeechSourceLanguage.automatic.rawValue

    private var pickerApplications: [SCRunningApplication] {
        return capture.applications.filter {
            AudioAppSuggestions.priority(for: $0.bundleIdentifier) != nil
        }.sorted {
            let left = AudioAppSuggestions.priority(for: $0.bundleIdentifier) ?? 3
            let right = AudioAppSuggestions.priority(for: $1.bundleIdentifier) ?? 3
            if left != right { return left < right }
            return $0.applicationName.localizedCaseInsensitiveCompare($1.applicationName) == .orderedAscending
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Button { showApps = true } label: {
                    HStack(spacing: 6) {
                        Text(pickerApplications.first(where: { $0.processID == capture.selectedPID })?.applicationName ?? "Choose an app")
                            .lineLimit(1)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
                    }.font(.system(size: 11)).padding(.horizontal, 7).padding(.vertical, 4)
                        .frame(width: 170)
                        .background(CompanionStyle.surface, in: RoundedRectangle(cornerRadius: 5))
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Audio app")
                    .disabled(capture.isBusy || capture.isCapturing)
                    .popover(isPresented: $showApps, arrowEdge: .bottom) {
                        VStack(alignment: .leading, spacing: 3) {
                            if capture.isBusy {
                                HStack { ProgressView().controlSize(.small); Text("Finding apps…") }.padding(8)
                            } else if capture.needsCapturePermission {
                                Text("Allow audio capture in the main window to list apps.").padding(8)
                            } else if pickerApplications.isEmpty {
                                Text("Open a browser, meeting app or media player, then reopen this list.").padding(8)
                            } else {
                                ScrollView {
                                    VStack(spacing: 1) {
                                        ForEach(pickerApplications, id: \.processID) { app in
                                            Button {
                                                capture.selectedPID = app.processID
                                                showApps = false
                                            } label: {
                                                HStack {
                                                    Text(app.applicationName).lineLimit(1)
                                                    Spacer()
                                                    if capture.selectedPID == app.processID { Image(systemName: "checkmark") }
                                                }.padding(.horizontal, 7).padding(.vertical, 4)
                                                    .contentShape(Rectangle())
                                            }.buttonStyle(.plain)
                                        }
                                    }
                                }.frame(height: min(CGFloat(pickerApplications.count) * 26, 260))
                            }
                        }.font(.system(size: 11)).padding(4).frame(width: 210)
                            .task { await capture.loadApplications() }
                    }
                Button("Start") { startSession() }
                    .buttonStyle(.borderedProminent)
                    .disabled(capture.isBusy || transcription.isConnected || transcription.isConnecting || capture.selectedPID == 0)
                Button("Stop") { capture.requestStop() }.disabled(capture.isBusy || (!capture.isCapturing && !transcription.isConnected && !transcription.isConnecting && !translation.isRequesting))
                Menu {
                    Picker("Source language", selection: $sourceLanguage) {
                        ForEach(SpeechSourceLanguage.allCases, id: \.rawValue) { option in
                            Text(option.title).tag(option.rawValue)
                        }
                    }.pickerStyle(.menu)
                        .disabled(capture.isBusy || capture.isCapturing || transcription.isConnecting || transcription.isConnected)
                    Divider()
                    Picker("Appearance", selection: $appearance) {
                        ForEach(AppAppearance.allCases, id: \.rawValue) { option in
                            Text(option.title).tag(option.rawValue)
                        }
                    }.pickerStyle(.menu)
                    Divider()
                    Button("API key…", action: configureKey)
                        .disabled(transcription.isConnected || transcription.isConnecting || translation.isRequesting)
                    Divider()
                    Toggle("Translate automatically", isOn: Binding(get: { rolling.isEnabled }, set: { rolling.setEnabled($0) }))
                    Toggle("Speaker labels (experimental)", isOn: $transcription.speakerLabels)
                        .disabled(capture.isBusy || capture.isCapturing || transcription.isConnecting || transcription.isConnected)
                } label: { Image(systemName: "gearshape") }
                    .menuStyle(.borderlessButton).fixedSize()
                    .help("Settings").accessibilityLabel("Settings")
            }.font(.system(size: 11)).controlSize(.small)
            if !capture.applications.isEmpty && pickerApplications.isEmpty {
                Text("Open a browser, meeting app or media player, then open the app picker.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
            if capture.needsCapturePermission {
                HStack {
                    Button("Allow audio capture…") { capture.requestCapturePermission() }
                        .disabled(capture.requestedPermissionThisLaunch)
                    Button("Open System Settings") { capture.openCaptureSettings() }
                }.controlSize(.small)
            }
            HStack(spacing: 8) {
                Circle().fill(transcription.isConnected ? Color.primary.opacity(0.85) : Color.secondary.opacity(0.4))
                    .frame(width: 5, height: 5)
                Text(transcription.isConnected ? "Listening · \(transcription.requestedSourceLanguage?.title ?? "Auto") · charges apply" : (transcription.isConnecting ? "Connecting…" : (translation.isRequesting ? "Translating…" : "Not listening")))
                Spacer()
                if let started = transcription.sessionStartedAt {
                    Text(started, style: .timer).monospacedDigit()
                        .accessibilityLabel("Session elapsed time")
                }
            }.font(.system(size: 10)).foregroundStyle(.secondary)
            Text(capture.isCapturing || transcription.isConnecting ? transcription.status : capture.status)
                .font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .help(capture.isCapturing || transcription.isConnecting ? transcription.status : capture.status)
            if rolling.isSourceActive && rolling.hasFailed {
                Text(translation.status)
                    .font(.system(size: 11)).foregroundStyle(.orange).lineLimit(3).textSelection(.enabled)
            }
            TranslationTestView(translation: translation, rolling: rolling, transcript: transcription.transcript)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            transcription.sourceLanguage = SpeechSourceLanguage(rawValue: sourceLanguage) ?? .automatic
            await capture.loadApplications()
        }
        .onChange(of: sourceLanguage) { _, value in
            transcription.sourceLanguage = SpeechSourceLanguage(rawValue: value) ?? .automatic
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await capture.loadApplications() }
        }
        .onReceive(NotificationCenter.default.publisher(for: .subtitlesDiagnostics)) { _ in
            showDiagnostics = true
        }
        .sheet(isPresented: $showDiagnostics) {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Diagnostics").font(.headline)
                        Text("Audio, timing and model details").foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Done") { showDiagnostics = false }.keyboardShortcut(.cancelAction)
                }
                Divider()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        DisclosureGroup("Transcription timing") {
                            SpeechTimingView(transcription: transcription, translation: translation)
                        }.font(.caption)
                        DisclosureGroup("Audio settings & diagnostics") {
                            Group {
                                VStack(alignment: .leading, spacing: 8) {
                                    Toggle("Experimental speaker labels · v3", isOn: $transcription.speakerLabels)
                                        .toggleStyle(.checkbox)
                                        .disabled(capture.isBusy || capture.isCapturing || transcription.isConnecting || transcription.isConnected)
                                    Text("Play a public video in the selected app. Capture may include all its tabs/windows. No microphone, screen image output or recording to disk.")
                                    Text("\(transcription.speakerLabels ? "Scribe v3 Live · experimental voice labels" : "Scribe v2 Realtime · no voice labels") via OpenRouter")
                                    Text("V2 is the baseline. V3 speaker labels may affect delay and remain experimental through OpenRouter. There is no automatic model fallback or retry.")
                                    Text(transcription.status).textSelection(.enabled)
                                    Text(capture.status).textSelection(.enabled)
                                    HStack {
                                        Text(capture.isCapturing ? "CAPTURING" : "NOT CAPTURING")
                                        ProgressView(value: (capture.decibels + 60) / 60).frame(width: 130)
                                            .accessibilityLabel("Audio level")
                                        Text(String(format: "%.0f dBFS", capture.decibels)).monospacedDigit()
                                        Button("Start local audio meter") { Task { await capture.start() } }
                                            .disabled(capture.isBusy || capture.isCapturing || capture.selectedPID == 0)
                                    }
                                    Text("Buffers: \(capture.buffers) · Audio chunks sent: \(transcription.chunksSent) · Partial changes: \(transcription.transcript.partialUpdates) · Commits: \(transcription.transcript.committedSegments)")
                                    Text("Commits with speaker metadata received: \(transcription.transcript.segments.filter(\.isDiarized).count)")
                                    if let seconds = transcription.firstTextAfterAudioSeconds {
                                        Text(String(format: "First text after first audio send: %.2fs", seconds))
                                    }
                                    if let last = transcription.lastTextReceivedAt {
                                        TimelineView(.periodic(from: .now, by: 1)) { context in
                                            Text("Last text event: \(Int(max(0, context.date.timeIntervalSince(last))))s ago")
                                        }
                                    }
                                    Text("Speech timing includes silence before playback and network/model delay; it is not word-to-caption latency. Speech billing includes silence while connected; text-token charges are additional. Changing views or reading history does not stop billing.")
                                    DisclosureGroup("Full source transcript") {
                                        Text(transcription.transcript.committed).textSelection(.enabled)
                                        Text(transcription.transcript.partial).foregroundStyle(.secondary).textSelection(.enabled)
                                        Text("The last partial remains provisional when stopped.")
                                    }
                                }
                                .font(.caption).foregroundStyle(.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 8)
                            }
                        }.font(.caption)

                        DisclosureGroup("Translation & manual tools") {
                            TranslationTestView(translation: translation, rolling: rolling,
                                transcript: transcription.transcript).diagnostics.padding(.top, 12)
                        }
                    }.padding(4)
                }
                Text("Opening this window does not pause the session or billing.")
                    .font(.caption).foregroundStyle(.secondary)
            }.padding(24).frame(width: 650, height: 640).tint(CompanionStyle.accent)
        }
    }

    private func startSession() {
        Task {
            // A previous disconnected session can leave local capture running.
            // Stop it before restarting; never proceed if stopping failed.
            if capture.isCapturing {
                await capture.stop()
                guard !capture.isCapturing else { return }
            }
            await capture.start(transcribe: true)
        }
    }
}
