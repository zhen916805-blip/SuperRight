import AppKit
import Foundation

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: make_ico.swift <input.png> <output.ico>\n", stderr)
    exit(1)
}

let inputPath = CommandLine.arguments[1]
let outputPath = CommandLine.arguments[2]

guard let srcImage = NSImage(contentsOfFile: inputPath),
      let cgImage = srcImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("Failed to load input image\n", stderr)
    exit(1)
}

func resizedPNG(from image: CGImage, size: Int) -> Data? {
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }
    ctx.interpolationQuality = .high
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    guard let resized = ctx.makeImage() else { return nil }
    let rep = NSBitmapImageRep(cgImage: resized)
    return rep.representation(using: .png, properties: [:])
}

let sizes = [16, 32, 48, 64, 128, 256]
var pngs: [(Int, Data)] = []
for s in sizes {
    if let d = resizedPNG(from: cgImage, size: s) {
        pngs.append((s, d))
    }
}

var ico = Data()
func appendUInt16(_ v: UInt16) {
    var le = v.littleEndian
    withUnsafeBytes(of: &le) { ico.append(contentsOf: $0) }
}
func appendUInt32(_ v: UInt32) {
    var le = v.littleEndian
    withUnsafeBytes(of: &le) { ico.append(contentsOf: $0) }
}

// ICONDIR header (6 bytes)
appendUInt16(0)
appendUInt16(1) // ICO
appendUInt16(UInt16(pngs.count))

var offset = UInt32(6 + pngs.count * 16)
for (size, data) in pngs {
    ico.append(UInt8(size == 256 ? 0 : size)) // width
    ico.append(UInt8(size == 256 ? 0 : size)) // height
    ico.append(0) // color palette
    ico.append(0) // reserved
    appendUInt16(1) // color planes
    appendUInt16(32) // bits per pixel
    appendUInt32(UInt32(data.count))
    appendUInt32(offset)
    offset += UInt32(data.count)
}

for (_, data) in pngs {
    ico.append(data)
}

let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
try ico.write(to: outURL, options: .atomic)
print("Generated \(outputPath) (\(ico.count) bytes)")
