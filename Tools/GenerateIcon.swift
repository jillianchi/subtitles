import AppKit

// Original vector-drawn subtitle mark. Generate every macOS icon resolution
// locally; no fonts, downloaded assets or additional packages are required.
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
var chunks = Data()
for (points, scale, type) in [(16, 1, "icp4"), (16, 2, "ic11"), (32, 1, "icp5"), (32, 2, "ic12"),
                              (128, 1, "ic07"), (128, 2, "ic13"), (256, 1, "ic08"), (256, 2, "ic14"),
                              (512, 1, "ic09"), (512, 2, "ic10")] {
    let size = points * scale
    guard let context = CGContext(data: nil, width: size, height: size,
        bitsPerComponent: 8, bytesPerRow: size * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fatalError("Cannot draw icon") }
    context.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    func rounded(_ rect: CGRect, radius: CGFloat, color: CGColor) {
        context.setFillColor(color)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
        context.fillPath()
    }
    rounded(CGRect(x: 96, y: 96, width: 832, height: 832), radius: 186,
            color: CGColor(red: 0.10, green: 0.12, blue: 0.14, alpha: 1))
    context.setStrokeColor(CGColor(red: 0.49, green: 0.83, blue: 0.77, alpha: 1))
    context.setLineWidth(26)
    context.addPath(CGPath(roundedRect: CGRect(x: 238, y: 302, width: 548, height: 420),
                           cornerWidth: 58, cornerHeight: 58, transform: nil))
    context.strokePath()
    let white = CGColor(gray: 0.97, alpha: 1)
    rounded(CGRect(x: 312, y: 494, width: 270, height: 38), radius: 12, color: white)
    rounded(CGRect(x: 606, y: 494, width: 106, height: 38), radius: 12, color: white)
    rounded(CGRect(x: 312, y: 404, width: 130, height: 38), radius: 12, color: white)
    rounded(CGRect(x: 466, y: 404, width: 246, height: 38), radius: 12, color: white)
    guard let image = context.makeImage(), let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        fatalError("Cannot encode icon")
    }
    let suffix = scale == 2 ? "@2x" : ""
    // Modern ICNS chunks contain PNG payloads with a four-byte type and
    // big-endian length. Writing this container avoids external converters.
    chunks.append(contentsOf: type.utf8)
    var length = UInt32(png.count + 8).bigEndian
    withUnsafeBytes(of: &length) { chunks.append(contentsOf: $0) }
    chunks.append(png)
    try png.write(to: output.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
}

var icon = Data("icns".utf8)
var totalLength = UInt32(chunks.count + 8).bigEndian
withUnsafeBytes(of: &totalLength) { icon.append(contentsOf: $0) }
icon.append(chunks)
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
try icon.write(to: destination, options: .atomic)
// Decode the finished icon with AppKit before putting it in a signed bundle.
guard let decoded = NSImage(contentsOf: destination), decoded.isValid else {
    fatalError("Generated icon cannot be decoded")
}
