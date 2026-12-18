import AppKit
import CommonCrypto
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum ImageConvertFormat: String, CaseIterable {
    case png = "png"
    case jpg = "jpg"
    case heic = "heic"
    case tiff = "tiff"
    case icns = "icns"

    public var displayName: String {
        switch self {
        case .png: return "转为 PNG"
        case .jpg: return "转为 JPG"
        case .heic: return "转为 HEIC"
        case .tiff: return "转为 TIFF"
        case .icns: return "转为 macOS 图标 (ICNS)"
        }
    }
}

public struct FolderIconPreset {
    public let id: String
    public let title: String
    public let color: NSColor
    public let symbolName: String

    public static let presets: [FolderIconPreset] = [
        FolderIconPreset(id: "blue_code", title: "深海蓝 · 代码", color: NSColor(red: 0.14, green: 0.45, blue: 0.92, alpha: 1), symbolName: "chevron.left.forwardslash.chevron.right"),
        FolderIconPreset(id: "purple_design", title: "优雅紫 · 设计", color: NSColor(red: 0.52, green: 0.30, blue: 0.88, alpha: 1), symbolName: "paintbrush.fill"),
        FolderIconPreset(id: "green_work", title: "翡翠绿 · 项目", color: NSColor(red: 0.16, green: 0.68, blue: 0.44, alpha: 1), symbolName: "folder.fill.badge.gearshape"),
        FolderIconPreset(id: "orange_media", title: "暖阳橙 · 媒体", color: NSColor(red: 0.95, green: 0.50, blue: 0.16, alpha: 1), symbolName: "photo.fill"),
        FolderIconPreset(id: "red_important", title: "警示红 · 重要", color: NSColor(red: 0.88, green: 0.24, blue: 0.28, alpha: 1), symbolName: "star.fill"),
        FolderIconPreset(id: "graphite_archive", title: "石墨灰 · 归档", color: NSColor(red: 0.36, green: 0.40, blue: 0.46, alpha: 1), symbolName: "archivebox.fill"),
    ]
}

public enum FileActions {
    private static let supportedImageExtensions: Set<String> = [
        "png", "jpg", "jpeg", "webp", "heic", "tiff", "tif", "bmp", "gif"
    ]

    public static func isImageFile(_ url: URL) -> Bool {
        supportedImageExtensions.contains(url.pathExtension.lowercased())
    }

    public static func isDirectory(_ url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    // MARK: - 1. 新建文件
    @discardableResult
    public static func createNewFile(in directory: URL, template: FileTemplate) -> URL? {
        let fm = FileManager.default
        let baseName = "未命名"
        let ext = template.fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let candidate = uniqueURL(in: directory, baseName: baseName, ext: ext)

        if let customPath = template.customTemplatePath, fm.fileExists(atPath: customPath) {
            do {
                try fm.copyItem(at: URL(fileURLWithPath: customPath), to: candidate)
                return candidate
            } catch {
                return nil
            }
        }

        let content = template.defaultContent ?? ""
        do {
            try content.write(to: candidate, atomically: true, encoding: .utf8)
            if ext == "sh" || ext == "py" {
                try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: candidate.path)
            }
            return candidate
        } catch {
            return nil
        }
    }

    // MARK: - 2. 剪切与粘贴
    public static func cutItems(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        ConfigStore.shared.saveCutPaths(urls)
    }

    public static func pasteCutItems(into directory: URL) {
        let items = ConfigStore.shared.loadCutPaths()
        guard !items.isEmpty else { return }
        moveItems(items, to: directory)
        ConfigStore.shared.clearCutPaths()
    }

    // MARK: - 3. 发送 / 复制到目录 & 目录直达
    public static func moveItems(_ urls: [URL], to destinationDir: URL) {
        let fm = FileManager.default
        guard isDirectory(destinationDir) else { return }
        for src in urls {
            if src.deletingLastPathComponent().standardizedFileURL == destinationDir.standardizedFileURL {
                continue
            }
            let dest = uniqueDestinationURL(for: src, in: destinationDir)
            try? fm.moveItem(at: src, to: dest)
        }
    }

    public static func copyItems(_ urls: [URL], to destinationDir: URL) {
        let fm = FileManager.default
        guard isDirectory(destinationDir) else { return }
        for src in urls {
            let dest = uniqueDestinationURL(for: src, in: destinationDir)
            try? fm.copyItem(at: src, to: dest)
        }
    }

    public static func openDirectoryInFinder(_ path: String) {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else { return }
        NSWorkspace.shared.open(url)
    }

    // MARK: - 4. 拷贝路径 / 文件名
    public static func copyPaths(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let joined = urls.map(\.path).joined(separator: "\n")
        setClipboard(joined)
    }

    public static func copyFileNames(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        let joined = urls.map(\.lastPathComponent).joined(separator: "\n")
        setClipboard(joined)
    }

    // MARK: - 5. 快捷打开工具
    public static func openInTool(_ tool: QuickOpenTool, targetURLs: [URL], directoryURL: URL?) {
        let appURL = URL(fileURLWithPath: tool.appPath)
        guard FileManager.default.fileExists(atPath: tool.appPath) else { return }

        let targets: [URL]
        if tool.isTerminal {
            if let first = targetURLs.first {
                targets = isDirectory(first) ? [first] : [first.deletingLastPathComponent()]
            } else if let dir = directoryURL {
                targets = [dir]
            } else {
                targets = [FileManager.default.homeDirectoryForCurrentUser]
            }
        } else {
            if !targetURLs.isEmpty {
                targets = targetURLs
            } else if let dir = directoryURL {
                targets = [dir]
            } else {
                return
            }
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open(targets, withApplicationAt: appURL, configuration: config, completionHandler: nil)
    }

    // MARK: - 6. 彻底删除（带确认）
    public static func permanentlyDelete(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = "确认彻底删除所选的 \(urls.count) 个项目？"
            let previewNames = urls.prefix(5).map(\.lastPathComponent).joined(separator: "\n")
            let suffix = urls.count > 5 ? "\n...等共 \(urls.count) 项" : ""
            alert.informativeText = "\(previewNames)\(suffix)\n\n此操作将直接移除文件且不会经过废纸篓，无法撤销。"
            alert.addButton(withTitle: "彻底删除")
            alert.addButton(withTitle: "取消")

            if alert.runModal() == .alertFirstButtonReturn {
                for url in urls {
                    try? FileManager.default.removeItem(at: url)
                }
            }
        }
    }

    // MARK: - 7. 显示 / 隐藏文件
    public static func toggleHiddenFlag(_ urls: [URL]) {
        for var url in urls {
            if let values = try? url.resourceValues(forKeys: [.isHiddenKey]) {
                let currentlyHidden = values.isHidden ?? false
                var resourceValues = URLResourceValues()
                resourceValues.isHidden = !currentlyHidden
                try? url.setResourceValues(resourceValues)
            }
        }
    }

    // MARK: - 8. 计算文件哈希值 (MD5 / SHA1 / SHA256 / SHA512)
    public static func computeAndShowHashes(for url: URL) {
        guard !isDirectory(url) else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return }
            let md5 = digestMD5(data)
            let sha1 = digestSHA1(data)
            let sha256 = digestSHA256(data)
            let sha512 = digestSHA512(data)

            let summary = """
            文件：\(url.lastPathComponent)

            MD5:
            \(md5)

            SHA1:
            \(sha1)

            SHA256:
            \(sha256)

            SHA512:
            \(sha512)
            """

            DispatchQueue.main.async {
                let alert = NSAlert()
                alert.messageText = "文件哈希值"
                alert.informativeText = summary
                alert.addButton(withTitle: "复制 SHA256")
                alert.addButton(withTitle: "复制全部")
                alert.addButton(withTitle: "关闭")

                let response = alert.runModal()
                if response == .alertFirstButtonReturn {
                    setClipboard(sha256)
                } else if response == .alertSecondButtonReturn {
                    setClipboard(summary)
                }
            }
        }
    }

    // MARK: - 9. 图片格式转换 (原生 ImageIO / sips + iconutil)
    public static func convertImages(_ urls: [URL], to format: ImageConvertFormat) {
        let imageURLs = urls.filter { isImageFile($0) }
        guard !imageURLs.isEmpty else { return }

        DispatchQueue.global(qos: .userInitiated).async {
            for src in imageURLs {
                let dir = src.deletingLastPathComponent()
                let baseName = src.deletingPathExtension().lastPathComponent
                let dest = uniqueURL(in: dir, baseName: baseName, ext: format.rawValue)

                if format == .icns {
                    convertToICNS(source: src, destination: dest)
                } else {
                    convertWithImageIO(source: src, destination: dest, format: format)
                }
            }
        }
    }

    private static func convertWithImageIO(source: URL, destination: URL, format: ImageConvertFormat) {
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            return
        }

        let utType: UTType
        switch format {
        case .png: utType = .png
        case .jpg: utType = .jpeg
        case .heic: utType = .heic
        case .tiff: utType = .tiff
        case .icns: return
        }

        guard let dest = CGImageDestinationCreateWithURL(destination as CFURL, utType.identifier as CFString, 1, nil) else {
            return
        }
        let options: [CFString: Any] = (format == .jpg || format == .heic) ? [kCGImageDestinationLossyCompressionQuality: 0.9] : [:]
        CGImageDestinationAddImage(dest, cgImage, options as CFDictionary)
        CGImageDestinationFinalize(dest)
    }

    private static func convertToICNS(source: URL, destination: URL) {
        let fm = FileManager.default
        let tempDir = fm.temporaryDirectory.appendingPathComponent("superright_\(UUID().uuidString).iconset", isDirectory: true)
        defer { try? fm.removeItem(at: tempDir) }
        try? fm.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let sizes: [(Int, String)] = [
            (16, "icon_16x16.png"),
            (32, "icon_16x16@2x.png"),
            (32, "icon_32x32.png"),
            (64, "icon_32x32@2x.png"),
            (128, "icon_128x128.png"),
            (256, "icon_128x128@2x.png"),
            (256, "icon_256x256.png"),
            (512, "icon_256x256@2x.png"),
            (512, "icon_512x512.png"),
            (1024, "icon_512x512@2x.png"),
        ]

        for (px, filename) in sizes {
            let outURL = tempDir.appendingPathComponent(filename)
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/sips")
            p.arguments = ["-z", "\(px)", "\(px)", source.path, "--out", outURL.path]
            p.standardOutput = Pipe()
            p.standardError = Pipe()
            try? p.run()
            p.waitUntilExit()
        }

        let iconutil = Process()
        iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
        iconutil.arguments = ["-c", "icns", tempDir.path, "-o", destination.path]
        iconutil.standardOutput = Pipe()
        iconutil.standardError = Pipe()
        try? iconutil.run()
        iconutil.waitUntilExit()
    }

    // MARK: - 10. 自定义文件夹图标
    public static func applyFolderIconPreset(_ preset: FolderIconPreset, to folderURLs: [URL]) {
        let icon = renderFolderIcon(color: preset.color, symbolName: preset.symbolName)
        for url in folderURLs where isDirectory(url) {
            NSWorkspace.shared.setIcon(icon, forFile: url.path, options: [])
        }
    }

    public static func resetFolderIcons(for folderURLs: [URL]) {
        for url in folderURLs where isDirectory(url) {
            NSWorkspace.shared.setIcon(nil, forFile: url.path, options: [])
        }
    }

    private static func renderFolderIcon(color: NSColor, symbolName: String) -> NSImage {
        let size = NSSize(width: 512, height: 512)
        let image = NSImage(size: size)
        image.lockFocus()

        let backTab = NSBezierPath(roundedRect: NSRect(x: 36, y: 270, width: 190, height: 150), xRadius: 28, yRadius: 28)
        color.blended(withFraction: 0.22, of: .black)?.setFill()
        backTab.fill()

        let backBody = NSBezierPath(roundedRect: NSRect(x: 36, y: 90, width: 440, height: 300), xRadius: 34, yRadius: 34)
        color.blended(withFraction: 0.14, of: .black)?.setFill()
        backBody.fill()

        let frontRect = NSRect(x: 36, y: 70, width: 440, height: 286)
        let frontPath = NSBezierPath(roundedRect: frontRect, xRadius: 34, yRadius: 34)
        let gradient = NSGradient(
            starting: color.blended(withFraction: 0.18, of: .white) ?? color,
            ending: color
        )
        gradient?.draw(in: frontPath, angle: -90)

        if let symbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) {
            let config = NSImage.SymbolConfiguration(pointSize: 120, weight: .semibold)
            if let tinted = symbol.withSymbolConfiguration(config) {
                let symSize = tinted.size
                let drawRect = NSRect(
                    x: (size.width - symSize.width) / 2,
                    y: frontRect.minY + (frontRect.height - symSize.height) / 2,
                    width: symSize.width,
                    height: symSize.height
                )
                NSColor.white.withAlphaComponent(0.92).set()
                tinted.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 0.92)
            }
        }

        image.unlockFocus()
        return image
    }

    // MARK: - 11. 干净压缩 ZIP（排除 .DS_Store / __MACOSX / ._*，支持可选加密）
    public static func cleanZip(_ urls: [URL], askPassword: Bool) {
        guard !urls.isEmpty else { return }

        let executeZip: (String?) -> Void = { password in
            DispatchQueue.global(qos: .userInitiated).async {
                let parentDir = urls[0].deletingLastPathComponent()
                let baseName: String
                if urls.count == 1 {
                    let first = urls[0]
                    baseName = isDirectory(first) ? first.lastPathComponent : first.deletingPathExtension().lastPathComponent
                } else {
                    baseName = parentDir.lastPathComponent.isEmpty ? "归档" : "\(parentDir.lastPathComponent)_归档"
                }

                let destURL = uniqueURL(in: parentDir, baseName: baseName, ext: "zip")
                var args: [String] = ["-r", "-q"]
                if let pwd = password, !pwd.isEmpty {
                    args.append(contentsOf: ["-P", pwd])
                }
                args.append(destURL.path)
                args.append(contentsOf: urls.map(\.lastPathComponent))
                args.append(contentsOf: [
                    "-x", "*.DS_Store",
                    "-x", "*/.DS_Store",
                    "-x", "__MACOSX/*",
                    "-x", "*/__MACOSX/*",
                    "-x", "._*",
                    "-x", "*/._*",
                ])

                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/usr/bin/zip")
                proc.currentDirectoryURL = parentDir
                proc.arguments = args
                proc.standardOutput = Pipe()
                proc.standardError = Pipe()
                try? proc.run()
                proc.waitUntilExit()

                if proc.terminationStatus == 0 && FileManager.default.fileExists(atPath: destURL.path) {
                    DispatchQueue.main.async {
                        NSWorkspace.shared.activateFileViewerSelecting([destURL])
                    }
                }
            }
        }

        if askPassword {
            DispatchQueue.main.async {
                NSApp.activate(ignoringOtherApps: true)
                let alert = NSAlert()
                alert.messageText = "加密压缩为 ZIP"
                alert.informativeText = "请输入压缩包密码（已自动排除 .DS_Store 与 __MACOSX 垃圾文件）："
                alert.addButton(withTitle: "开始压缩")
                alert.addButton(withTitle: "取消")

                let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 24))
                field.placeholderString = "输入密码"
                alert.accessoryView = field
                alert.window.initialFirstResponder = field

                if alert.runModal() == .alertFirstButtonReturn {
                    let pwd = field.stringValue
                    if !pwd.isEmpty {
                        executeZip(pwd)
                    }
                }
            }
        } else {
            executeZip(nil)
        }
    }

    // MARK: - 12. 图片一键瘦身（按最大边长 + 质量压缩）
    public struct CompressStats {
        public let outputURLs: [URL]
        public let originalBytes: Int64
        public let outputBytes: Int64
    }

    public static func compressImages(
        _ urls: [URL],
        maxDimension: Int,       // 0 = keep original dimensions
        quality: Double,         // 0.5 ... 0.95
        convertPngToJpg: Bool
    ) -> CompressStats {
        let fm = FileManager.default
        var outputs: [URL] = []
        var totalIn: Int64 = 0
        var totalOut: Int64 = 0

        for src in urls where isImageFile(src) {
            let inSize = (try? fm.attributesOfItem(atPath: src.path)[.size] as? Int64) ?? 0
            guard let imgSource = CGImageSourceCreateWithURL(src as CFURL, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(imgSource, 0, nil) else {
                continue
            }

            let origW = cgImage.width
            let origH = cgImage.height
            let finalCG: CGImage
            if maxDimension > 0 && max(origW, origH) > maxDimension {
                let ratio = Double(maxDimension) / Double(max(origW, origH))
                let newW = max(1, Int((Double(origW) * ratio).rounded()))
                let newH = max(1, Int((Double(origH) * ratio).rounded()))
                finalCG = resizeImage(cgImage, width: newW, height: newH) ?? cgImage
            } else {
                finalCG = cgImage
            }

            let srcExt = src.pathExtension.lowercased()
            let outputAsJpg = convertPngToJpg || srcExt == "jpg" || srcExt == "jpeg"
            let outExt = outputAsJpg ? "jpg" : (srcExt == "heic" ? "heic" : "png")
            let utType: UTType = outputAsJpg ? .jpeg : (outExt == "heic" ? .heic : .png)

            let dir = src.deletingLastPathComponent()
            let stem = src.deletingPathExtension().lastPathComponent
            let dest = uniqueURL(in: dir, baseName: "\(stem)_瘦身", ext: outExt)

            if let cgDest = CGImageDestinationCreateWithURL(dest as CFURL, utType.identifier as CFString, 1, nil) {
                var props: [CFString: Any] = [:]
                if outputAsJpg || outExt == "heic" {
                    props[kCGImageDestinationLossyCompressionQuality] = max(0.3, min(0.95, quality))
                }
                CGImageDestinationAddImage(cgDest, finalCG, props as CFDictionary)
                if CGImageDestinationFinalize(cgDest) {
                    let outSize = (try? fm.attributesOfItem(atPath: dest.path)[.size] as? Int64) ?? 0
                    totalIn += inSize
                    totalOut += outSize
                    outputs.append(dest)
                }
            }
        }

        return CompressStats(outputURLs: outputs, originalBytes: totalIn, outputBytes: totalOut)
    }

    private static func resizeImage(_ image: CGImage, width: Int, height: Int) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    // MARK: - Helpers
    private static func setClipboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    private static func uniqueURL(in directory: URL, baseName: String, ext: String) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(ext.isEmpty ? baseName : "\(baseName).\(ext)")
        var index = 2
        while fm.fileExists(atPath: candidate.path) {
            let fileName = ext.isEmpty ? "\(baseName) \(index)" : "\(baseName) \(index).\(ext)"
            candidate = directory.appendingPathComponent(fileName)
            index += 1
        }
        return candidate
    }

    private static func uniqueDestinationURL(for src: URL, in directory: URL) -> URL {
        let ext = src.pathExtension
        let baseName = src.deletingPathExtension().lastPathComponent
        return uniqueURL(in: directory, baseName: baseName, ext: ext)
    }

    private static func digestMD5(_ data: Data) -> String {
        var digest = [UInt8](repeating: 0, count: Int(CC_MD5_DIGEST_LENGTH))
        data.withUnsafeBytes { _ = CC_MD5($0.baseAddress, CC_LONG(data.count), &digest) }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func digestSHA1(_ data: Data) -> String {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        data.withUnsafeBytes { _ = CC_SHA1($0.baseAddress, CC_LONG(data.count), &digest) }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func digestSHA256(_ data: Data) -> String {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA256_DIGEST_LENGTH))
        data.withUnsafeBytes { _ = CC_SHA256($0.baseAddress, CC_LONG(data.count), &digest) }
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func digestSHA512(_ data: Data) -> String {
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA512_DIGEST_LENGTH))
        data.withUnsafeBytes { _ = CC_SHA512($0.baseAddress, CC_LONG(data.count), &digest) }
        return digest.map { String(format: "%02x", $0) }.joined()
    }
}
