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
    private let onPCM: (@Sendable (Data) -> Void)?

    init(onReading: @escaping @Sendable (AudioReading) -> Void,
         onError: @escaping @Sendable (String) -> Void,
         onPCM: (@Sendable (Data) -> Void)? = nil) {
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
                onPCM(Data(pcmPending.prefix(ScribeWire.chunkBytes)))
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
    @Published private(set) var status = "Load apps when you are ready to allow capture access."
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
            ? "Permission requested once. Check System Settings → Privacy & Security → Screen & System Audio Recording, then quit/reopen this app. Load apps will not keep requesting permission."
            : "Capture permission granted. Click Load / refresh apps."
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
                ? "macOS returned no named capture apps. Open a browser on this Mac, check capture permission, then refresh."
                : "Found \(applications.count) apps. Select the browser playing public audio on this Mac. If it is missing, open it here and refresh."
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
                status = "The app or display is no longer available. Load apps again."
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

            let sendPCM: (@Sendable (Data) -> Void)?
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

    func disconnectAI() {
        transcription.stop()
        translation.cancel()
    }
}

@MainActor
struct AudioCaptureView: View {
    @StateObject private var capture = AudioCapture()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Browser audio → English captions").font(.title2.bold())
                Text("Open a public Mandarin YouTube video on this same Mac, load apps and select its browser. Start transcription; automatic English updates during speech when enabled below.")
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Load / refresh apps") { Task { await capture.loadApplications() } }
                        .disabled(capture.isBusy || capture.isCapturing)
                    Picker("Source", selection: $capture.selectedPID) {
                        Text("Choose an app").tag(Int32(0))
                        ForEach(capture.applications, id: \.processID) { app in
                            Text("\(app.applicationName) (\(app.processID))").tag(app.processID)
                        }
                    }
                    .disabled(capture.isBusy || capture.isCapturing)
                }
                if capture.needsCapturePermission {
                    HStack {
                        Button("Grant capture access…") { capture.requestCapturePermission() }
                            .disabled(capture.requestedPermissionThisLaunch)
                        Button("Open capture settings") { capture.openCaptureSettings() }
                    }
                }
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(capture.isCapturing ? "LISTENING TO SELECTED APP" : "NOT CAPTURING")
                        Spacer()
                        Text(String(format: "%.0f dBFS", capture.decibels)).monospacedDigit()
                    }
                    .font(.caption.weight(.semibold))
                    ProgressView(value: (capture.decibels + 60) / 60)
                        .accessibilityLabel("Audio level")
                    Text("\(capture.buffers) audio buffers received").font(.caption).monospacedDigit()
                    Text(capture.status).font(.callout).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                }
                .padding(20)
                .background(.background, in: RoundedRectangle(cornerRadius: 12))
                HStack {
                    Button("Start audio meter") { Task { await capture.start() } }
                        .buttonStyle(.borderedProminent)
                        .disabled(capture.isBusy || capture.isCapturing || capture.selectedPID == 0)
                    Button("Stop capture") { Task { await capture.stop() } }
                        .disabled(capture.isBusy || !capture.isCapturing)
                    if capture.isBusy { ProgressView().controlSize(.small) }
                }
                SpeechTestView(capture: capture, transcription: capture.transcription, translation: capture.translation, rolling: capture.rolling)
                Text("Capture covers the selected app, potentially all tabs/windows. No microphone, screen image output or recording to disk. The meter stays local; transcription uploads audio, and Translate current text sends a text snapshot to OpenRouter and its providers.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown")")
                    .font(.caption2).foregroundStyle(.secondary)
            }
            .padding(28)
        }
        .frame(minWidth: 700, minHeight: 600)
    }
}

@MainActor
struct SpeechTestView: View {
    @ObservedObject var capture: AudioCapture
    @ObservedObject var transcription: RealtimeTranscription
    @ObservedObject var translation: TextTranslation
    @ObservedObject var rolling: RollingTranslation
    @State private var confirmUpload = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Divider()
            Text("LIVE MANDARIN TRANSCRIPTION · 60-SECOND TEST")
                .font(.caption.weight(.semibold))
            Text("\(transcription.speakerLabels ? "Scribe v3 Live · experimental speaker labels" : "Scribe v2 Realtime · no speaker labels") via OpenRouter · Mandarin (zh)")
                .font(.caption).foregroundStyle(.secondary)
            Toggle("Speaker labels · experimental Scribe v3", isOn: $transcription.speakerLabels)
                .toggleStyle(.checkbox)
                .disabled(capture.isBusy || capture.isCapturing || transcription.isConnecting || transcription.isConnected)
            Text("V3 speaker support through OpenRouter still needs live verification. If rejected, stop capture, uncheck this option and test the v2 baseline; there is no automatic model fallback.")
                .font(.caption).foregroundStyle(.secondary)
            Text("V2 is the default for the latency comparison. Speaker labels use v3; compare the same clip before trading caption speed for speaker information.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Start transcription…") { confirmUpload = true }
                    .disabled(capture.isBusy || capture.isCapturing || capture.selectedPID == 0)
                Button("Disconnect AI") { capture.disconnectAI() }
                    .disabled(!transcription.isConnected && !transcription.isConnecting && !translation.isRequesting)
                Spacer()
                Text(transcription.isConnected ? "AI CONNECTION OPEN · BILLING ACTIVE" : "AI DISCONNECTED")
                    .font(.caption.bold())
                    .foregroundStyle(transcription.isConnected ? .orange : .secondary)
            }
            Text(transcription.status).font(.caption).textSelection(.enabled)
            HStack {
                if let seconds = transcription.firstTextAfterAudioSeconds {
                    Text(String(format: "First text after first audio send: %.2fs", seconds))
                }
                if let last = transcription.lastTextReceivedAt {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        Text("Last text event: \(Int(max(0, context.date.timeIntervalSince(last))))s ago")
                    }
                }
            }.font(.caption).monospacedDigit()
            Text("Speech timing includes silence before playback and network/model delay; it is not measured word-to-caption latency.")
                .font(.caption).foregroundStyle(.secondary)
            TranslationTestView(translation: translation, rolling: rolling, transcript: transcription.transcript)
            DisclosureGroup("Live Mandarin transcript and audio counters") {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if !transcription.transcript.committed.isEmpty {
                            Text(transcription.transcript.committed).textSelection(.enabled)
                        }
                        if !transcription.transcript.partial.isEmpty {
                            Text(transcription.transcript.partial).foregroundStyle(.secondary).textSelection(.enabled)
                            Text("Provisional · can change; stopping does not finalize it")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        if transcription.transcript.committed.isEmpty && transcription.transcript.partial.isEmpty {
                            Text("Mandarin words will appear here as speech arrives.")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .font(.title3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: 140)
                Text("Audio chunks sent: \(transcription.chunksSent) · Partial changes: \(transcription.transcript.partialUpdates) · Committed segments: \(transcription.transcript.committedSegments)")
                    .font(.caption).monospacedDigit()
                Text("Commits with speaker metadata received: \(transcription.transcript.segments.filter(\.isDiarized).count)")
                    .font(.caption).monospacedDigit()
            }
        }
        .alert("Send public browser audio?", isPresented: $confirmUpload) {
            Button("Cancel", role: .cancel) {}
            Button("Send audio & start") { Task { await capture.start(transcribe: true) } }
        } message: {
            Text("This sends live audio from the selected app (potentially all tabs) to OpenRouter and ElevenLabs using \(transcription.speakerLabels ? "Scribe v3 Live with experimental speaker labels" : "Scribe v2 Realtime without speaker labels"). Public metadata lists $0.22/session-hour for v3; check current rates and Activity. Speech charges apply by connection time, including silence; the test ends after 60 seconds. \(rolling.isEnabled ? "Automatic English is ON: each conversation row is also sent to a text-model provider, at most once every two seconds and up to 30 attempts. Draft revisions and changed speaker boundaries can cause additional translations. Text-token charges also apply." : "Automatic English is OFF; manual translation remains available.") Use public test audio. Nothing is recorded to disk by this app.")
        }
    }
}
