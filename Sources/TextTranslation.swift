import Foundation
import Combine

@MainActor
final class TextTranslation: ObservableObject {
    @Published private(set) var isRequesting = false
    @Published private(set) var snapshot: TranslationSnapshot?
    @Published private(set) var english = ""
    @Published private(set) var response: TranslationResponse?
    @Published private(set) var elapsedSeconds: Double?
    @Published private(set) var status = "Translate a snapshot when you are ready. No automatic translation requests."
    private var task: Task<Void, Never>?
    private var session: URLSession?
    private var generation = UUID()

    func translate(_ source: TranslationSnapshot) {
        guard !isRequesting, !source.source.isEmpty else { return }
        snapshot = source
        english = ""
        response = nil
        elapsedSeconds = nil
        let request: URLRequest
        do {
            let key = try LocalSpeechConfiguration.loadKey()
            var prepared = URLRequest(url: TranslationWire.url)
            prepared.httpMethod = "POST"
            prepared.timeoutInterval = 30
            prepared.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            prepared.setValue("application/json", forHTTPHeaderField: "Content-Type")
            prepared.httpBody = try TranslationWire.body(for: source)
            request = prepared
        } catch {
            status = (error as? SpeechSetupError)?.localizedDescription ?? "Could not prepare the translation request."
            return
        }
        generation = UUID()
        let token = generation
        let config = URLSessionConfiguration.ephemeral
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.timeoutIntervalForResource = 30
        let transport = URLSession(configuration: config, delegate: NoRedirectSessionDelegate(), delegateQueue: nil)
        session = transport
        isRequesting = true
        status = "Sending this Mandarin snapshot for English translation…"
        let started = Date()
        task = Task { [weak self] in
            defer { transport.finishTasksAndInvalidate() }
            do {
                let (data, metadata) = try await transport.data(for: request)
                guard let self, self.generation == token, !Task.isCancelled else { return }
                self.elapsedSeconds = Date().timeIntervalSince(started)
                guard let http = metadata as? HTTPURLResponse else { throw TranslationFailure.malformed }
                guard http.statusCode == 200 else { throw TranslationFailure.http(http.statusCode) }
                let decoded = try TranslationWire.response(data)
                // Keep reported usage even when completion is empty/truncated.
                self.response = decoded
                self.english = try decoded.completedEnglish()
                self.status = source.isProvisional
                    ? "Snapshot translated. Its Mandarin source was provisional, so this English is provisional too."
                    : "Snapshot translated. Provider-committed speech can still contain recognition errors."
            } catch {
                guard let self, self.generation == token else { return }
                self.elapsedSeconds = Date().timeIntervalSince(started)
                self.status = (error as? TranslationFailure)?.localizedDescription ?? TranslationFailure.network.localizedDescription
            }
            guard let self, self.generation == token else { return }
            self.isRequesting = false
            self.task = nil
            self.session = nil
        }
    }

    func cancel() {
        guard isRequesting else { return }
        generation = UUID()
        task?.cancel()
        session?.invalidateAndCancel()
        task = nil
        session = nil
        isRequesting = false
        status = "Cancelled locally. The provider may already have processed the request; check Activity for charges."
    }

    func reset() {
        cancel()
        snapshot = nil
        english = ""
        response = nil
        elapsedSeconds = nil
        status = "Translate a snapshot when you are ready. No automatic translation requests."
    }
}
