import Foundation
import CoreGraphics

// Place the first bar above the Dock in the active screen's visible frame.
// AppKit restores later user moves/resizes using its normal window autosave.
enum SubtitleBarLayout {
    static func initialFrame(in screen: CGRect) -> CGRect {
        let width = max(1, min(840, screen.width - 32))
        let height = max(1, min(136, screen.height))
        let bottom = min(64, max(0, (screen.height - height) / 2))
        return CGRect(x: screen.midX - width / 2, y: screen.minY + bottom,
                      width: width, height: height)
    }
}
