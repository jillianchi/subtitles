import Foundation
import Combine

@MainActor
final class TextTranslation: ObservableObject {
    @Published private(set) var isRequesting = false
    @Published private(set) var snapshot: TranslationSnapshot?
    @Published private(set) var english = ""
    @Published private(set) var translations: [String: String] = [:]
    @Published private(set) var response: TranslationResponse?
    @Published private(set) var elapsedSeconds: Double?
    @Published private(set) var lastFinishedElapsedSeconds: Double?
    @Published private(set) var status = "Ready for English updates when speech starts, or a manual translation."
    private var task: Task<Void, Never>?
    private var session: URLSession?
    private var generation = UUID()
    private let keyLoader: @MainActor () throws -> String

    init(keyLoader: @escaping @MainActor () throws -> String = { try LocalSpeechConfiguration.loadKey() }) {
        self.keyLoader = keyLoader
    }

    func translate(_ source: TranslationSnapshot, retainingPrevious: Bool = false,
                   completion: (@MainActor (Bool, TranslationResponse?) -> Void)? = nil) {
        guard !isRequesting, !source.source.isEmpty else { return }
        if !retainingPrevious {
            snapshot = source
            english = ""
            translations = [:]
        }
        response = nil
        elapsedSeconds = nil
        let request: URLRequest
        do {
            let key = try keyLoader()
            var prepared = URLRequest(url: TranslationWire.url)
            prepared.httpMethod = "POST"
            prepared.timeoutInterval = retainingPrevious ? 8 : 30
            prepared.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            prepared.setValue("application/json", forHTTPHeaderField: "Content-Type")
            prepared.httpBody = try TranslationWire.body(for: source)
            request = prepared
        } catch {
            status = (error as? SpeechSetupError)?.localizedDescription
                ?? (error as? CredentialStorageError)?.localizedDescription
                ?? "Could not prepare the translation request."
            completion?(false, nil)
            return
        }
        generation = UUID()
        let token = generation
        let config = URLSessionConfiguration.ephemeral
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.timeoutIntervalForResource = retainingPrevious ? 8 : 30
        let transport = URLSession(configuration: config, delegate: NoRedirectSessionDelegate(), delegateQueue: nil)
        session = transport
        isRequesting = true
        status = "Sending this transcript snapshot for English translation…"
        let started = Date()
        task = Task { [weak self] in
            defer { transport.finishTasksAndInvalidate() }
            var succeeded = false
            var reportedResponse: TranslationResponse?
            do {
                let (data, metadata) = try await transport.data(for: request)
                guard let self, self.generation == token, !Task.isCancelled else { return }
                self.elapsedSeconds = Date().timeIntervalSince(started)
                guard let http = metadata as? HTTPURLResponse else { throw TranslationFailure.malformed }
                guard http.statusCode == 200 else { throw TranslationFailure.http(http.statusCode) }
                let decoded = try TranslationWire.response(data)
                // Keep reported usage even when completion is empty/truncated.
                self.response = decoded
                reportedResponse = decoded
                let translations = try decoded.completedTranslations(for: source)
                self.translations = translations
                self.english = translations[source.turnID ?? "manual"] ?? ""
                self.snapshot = source
                succeeded = true
                self.status = source.isProvisional
                    ? "Snapshot translated. Its Original text was provisional, so this English is provisional too."
                    : "Snapshot translated. Provider-committed speech can still contain recognition errors."
            } catch {
                guard let self, self.generation == token else { return }
                self.elapsedSeconds = Date().timeIntervalSince(started)
                self.status = (error as? TranslationFailure)?.localizedDescription ?? TranslationFailure.network.localizedDescription
                if !self.english.isEmpty { self.status += " Previous English remains visible with its original source snapshot." }
            }
            guard let self, self.generation == token else { return }
            self.lastFinishedElapsedSeconds = self.elapsedSeconds
            self.isRequesting = false
            self.task = nil
            self.session = nil
            completion?(succeeded, reportedResponse)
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
        translations = [:]
        response = nil
        elapsedSeconds = nil
        lastFinishedElapsedSeconds = nil
        status = "Ready for English updates when speech starts, or a manual translation."
    }
}
