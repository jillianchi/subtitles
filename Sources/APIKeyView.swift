import SwiftUI

@MainActor
struct APIKeyView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("OpenRouter API key").font(.headline)
            Text("Saved in your Mac’s login Keychain. Subtitles won’t need access to your project folder.")
                .font(.callout).foregroundStyle(.secondary)
            SecureField("Paste your key", text: $key)
                .textFieldStyle(.roundedBorder)
                .onSubmit { save() }
            Text("Already using .env? Copy its key here once, locally. Command-line tests can keep using .env.")
                .font(.caption).foregroundStyle(.secondary)
            if let error { Text(error).font(.caption).foregroundStyle(.red) }
            HStack {
                Text("Saving makes no API request.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Cancel") { key = ""; dismiss() }.keyboardShortcut(.cancelAction)
                Button("Save") { save() }.keyboardShortcut(.defaultAction).disabled(key.isEmpty)
            }
        }.padding(24).frame(width: 440)
    }

    private func save() {
        do {
            try AppCredentials.save(key.trimmingCharacters(in: .whitespacesAndNewlines))
            key = ""
            dismiss()
        } catch {
            // Never include the submitted key or low-level OS payloads in UI errors.
            self.error = (error as? SpeechSetupError)?.localizedDescription
                ?? "Could not save to Keychain. Unlock your login Keychain and try again."
        }
    }
}
