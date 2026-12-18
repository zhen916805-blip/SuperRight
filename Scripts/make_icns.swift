import AppKit
import Foundation

guard CommandLine.arguments.count == 3 else {
    fputs("Usage: make_icns.swift <input.png> <output.icns>\n", stderr)
    exit(1)
}

let inputPath = CommandLine.arguments[1]
let outputPath = CommandLine.arguments[2]

guard let srcImage = NSImage(contentsOfFile: inputPath),
      let cgImage = srcImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("Failed to load input image: \(inputPath)\n", stderr)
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

let chunks: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024),
]

var body = Data()
for (fourCC, size) in chunks {
    guard let png = resizedPNG(from: cgImage, size: size),
          let tagData = fourCC.data(using: .ascii), tagData.count == 4 else { continue }
    var length = UInt32(8 + png.count).bigEndian
    body.append(tagData)
    withUnsafeBytes(of: &length) { body.append(contentsOf: $0) }
    body.append(png)
}

var icns = Data()
icns.append("icns".data(using: .ascii)!)
var totalLength = UInt32(8 + body.count).bigEndian
withUnsafeBytes(of: &totalLength) { icns.append(contentsOf: $0) }
icns.append(body)

try icns.write(to: URL(fileURLWithPath: outputPath), options: .atomic)
print("Generated \(outputPath) (\(icns.count) bytes)")
