import Foundation
import CoreGraphics

// Geometry is independent of the caption text: incoming words cannot resize
// the bar or make the font pulse. Only the user's window resize changes type.
enum SubtitleBarLayout {
    static let minimumSize = CGSize(width: 320, height: 76)

    static func initialFrame(in screen: CGRect) -> CGRect {
        let width = max(1, screen.width - 32)
        let height = max(1, min(96, screen.height))
        let bottom = min(48, max(0, (screen.height - height) / 2))
        return CGRect(x: screen.midX - width / 2, y: screen.minY + bottom,
                      width: width, height: height)
    }

    static func showsPrevious(in size: CGSize) -> Bool { size.height >= 130 }

    static func fontSize(in size: CGSize) -> CGFloat {
        let previousSpace: CGFloat = showsPrevious(in: size) ? 24 : 0
        let byHeight = (size.height - 36 - previousSpace) / 2.5
        let byWidth = (size.width - 32) / 24
        return max(14, min(32, byHeight, byWidth))
    }
}
