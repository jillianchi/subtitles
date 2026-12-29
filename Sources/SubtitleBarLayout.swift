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

    static func currentLineCount(in size: CGSize) -> Int { size.height < 90 ? 1 : 2 }

    static func fontSize(in size: CGSize) -> CGFloat {
        let byHeight = (size.height - 44) / 3.25
        let byWidth = (size.width - 32) / 36
        return max(13, min(18, byHeight, byWidth))
    }

    static func previousFontSize(in size: CGSize) -> CGFloat {
        max(11, min(13, fontSize(in: size) * 0.75))
    }
}
