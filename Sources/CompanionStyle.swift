import SwiftUI

// Semantic native surfaces follow the user's light/dark appearance.
enum CompanionStyle {
    static let accent = Color(red: 0.12, green: 0.48, blue: 0.46)
    static let canvas = Color(nsColor: .windowBackgroundColor)
    static let surface = Color(nsColor: .controlBackgroundColor)
}
