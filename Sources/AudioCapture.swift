import AppKit
import AudioToolbox
import CoreMedia
import ScreenCaptureKit
import SwiftUI

struct AudioReading: Sendable {
    let decibels: Double
    let buffers: Int
    let formatSupported: Bool
}

// ScreenCaptureKit delivers samples on this object's serial queue, away from UI work.
// Only that queue accesses the meter counters. Callbacks carry values, not audio.
final class AudioMeterOutput: NSObject, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "conversation-companion.audio-meter")
    private var buffers = 0
    private var lastUpdate: UInt64 = 0
    private let onReading: @Sendable (AudioReading) -> Void
    private let onError: @Sendable (String) -> Void

    init(onReading: @escaping @Sendable (AudioReading) -> Void,
         onError: @escaping @Sendable (String) -> Void) {
        self.onReading = onReading
        self.onError = onError
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer,
                of outputType: SCStreamOutputType) {
        guard outputType == .audio, sampleBuffer.isValid else { return }
        buffers += 1
        let now = DispatchTime.now().uptimeNanoseconds
        guard now - lastUpdate >= 100_000_000 else { return }
        lastUpdate = now

        // SCK supplies linear PCM. Copy this buffer only to compute a level;
        // neither samples nor transcripts are retained or written to disk.
        guard let description = CMSampleBufferGetFormatDescription(sampleBuffer),
              let format = CMAudioFormatDescriptionGetStreamBasicDescription(description),
              format.pointee.mFormatID == kAudioFormatLinearPCM,
              format.pointee.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              format.pointee.mBitsPerChannel == 32,
              let block = CMSampleBufferGetDataBuffer(sampleBuffer) else {
            onReading(.init(decibels: -60, buffers: buffers, formatSupported: false))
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
    @Published private(set) var applications: [SCRunningApplication] = []
    @Published var selectedPID: Int32 = 0
    @Published private(set) var isBusy = false
    @Published private(set) var isCapturing = false
    @Published private(set) var status = "Load apps when you are ready to allow capture access."
    @Published private(set) var decibels = -60.0
    @Published private(set) var buffers = 0
    private var stream: SCStream?
    private var output: AudioMeterOutput?
    private var session = UUID()

    func loadApplications() async {
        guard !isBusy, !isCapturing else { return }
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
            status = "Cannot list apps: \(error.localizedDescription). Check System Settings → Privacy & Security → Screen & System Audio Recording; the name varies by macOS version. You may need to quit and reopen this app."
        }
    }

    func start() async {
        guard !isBusy, !isCapturing, selectedPID != 0 else { return }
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
            let configuration = SCStreamConfiguration()
            configuration.capturesAudio = true
            configuration.excludesCurrentProcessAudio = true
            configuration.sampleRate = 48_000
            configuration.channelCount = 2
            // The stream API uses a display filter, but no screen output is registered.
            configuration.width = 2
            configuration.height = 2
            configuration.minimumFrameInterval = CMTime(value: 1, timescale: 1)
            if #available(macOS 15.0, *) { configuration.captureMicrophone = false }

            let meter = AudioMeterOutput(onReading: { [weak self] reading in
                Task { @MainActor [weak self] in
                    guard let self, self.session == token else { return }
                    self.buffers = reading.buffers
                    self.decibels = reading.decibels
                    self.status = reading.formatSupported
                        ? "Receiving audio buffers. Pause and resume the video to check the level."
                        : "Audio arrived, but its sample format is unsupported by this meter."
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
                }
            })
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
            session = UUID()
            stream = nil
            output = nil
            status = "Could not start capture: \(error.localizedDescription)"
        }
    }

    func stop() async {
        guard !isBusy else { return }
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
}

@MainActor
struct AudioCaptureView: View {
    @StateObject private var capture = AudioCapture()

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Real browser audio · capture test").font(.title2.bold())
            Text("Open Safari, Chrome or another browser on this same Mac and play a public YouTube video. Then load apps and select that browser. This checks audio capture; transcription and translation come next.")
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
                    .frame(minHeight: 65, alignment: .topLeading)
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
            Text("macOS may request Screen & System Audio Recording access. Capture covers audio from the selected app, potentially all its tabs/windows. No microphone, screen image output, disk recording or network requests are used by this test.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(28)
    }
}
