import AppKit
import Foundation
import ImageIO
import PDFKit
import UniformTypeIdentifiers

public enum TargetConvertFormat: String, CaseIterable, Codable, Identifiable {
    case png = "png"
    case tiff = "tiff"
    case jpg = "jpg"
    case pdf = "pdf"
    case docx = "docx"
    case heic = "heic"
    case icns = "icns"

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .png: return "PNG (无损高清)"
        case .tiff: return "TIFF (科研/印刷级)"
        case .jpg: return "JPG (高兼容压缩)"
        case .pdf: return "PDF (文档/多图合并)"
        case .docx: return "Word 文档 (.docx)"
        case .heic: return "HEIC (高效体积小)"
        case .icns: return "ICNS (macOS 图标)"
        }
    }

    public var supportsQuality: Bool {
        self == .jpg || self == .heic
    }

    public var supportsTIFFCompression: Bool {
        self == .tiff
    }
}

public struct ConvertOptions: Codable {
    public var format: TargetConvertFormat
    public var dpi: Double
    public var quality: Double          // 0.6 ... 1.0
    public var tiffLZW: Bool
    public var mergeIntoSinglePDF: Bool
    public var scalePercent: Double     // 25 ... 200 (100 = original)

    public init(
        format: TargetConvertFormat = .png,
        dpi: Double = 300,
        quality: Double = 0.95,
        tiffLZW: Bool = true,
        mergeIntoSinglePDF: Bool = true,
        scalePercent: Double = 100
    ) {
        self.format = format
        self.dpi = dpi
        self.quality = quality
        self.tiffLZW = tiffLZW
        self.mergeIntoSinglePDF = mergeIntoSinglePDF
        self.scalePercent = scalePercent
    }
}

public struct ConvertResult {
    public let outputURLs: [URL]
    public let errorMessage: String?
}

public enum FormatConverter {
    private static let imageExts: Set<String> = [
        "png", "jpg", "jpeg", "tiff", "tif", "heic", "webp", "bmp", "gif"
    ]
    private static let docExts: Set<String> = [
        "docx", "doc", "rtf", "html", "htm", "txt"
    ]

    public static func isConvertible(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return imageExts.contains(ext) || ext == "pdf" || docExts.contains(ext)
    }

    public static func isPDF(_ url: URL) -> Bool {
        url.pathExtension.lowercased() == "pdf"
    }

    public static func isWordOrDoc(_ url: URL) -> Bool {
        docExts.contains(url.pathExtension.lowercased())
    }

    public static func convert(urls: [URL], options: ConvertOptions) -> ConvertResult {
        guard !urls.isEmpty else {
            return ConvertResult(outputURLs: [], errorMessage: "未选择任何文件")
        }

        // Case 1: Merge multiple images into a single multi-page PDF
        if options.format == .pdf && options.mergeIntoSinglePDF && urls.count > 1 && urls.allSatisfy({ !isPDF($0) && !isWordOrDoc($0) }) {
            let dir = urls[0].deletingLastPathComponent()
            let base = urls[0].deletingPathExtension().lastPathComponent + "_合并"
            let dest = uniqueURL(in: dir, baseName: base, ext: "pdf")
            if mergeImagesToPDF(urls: urls, destination: dest, dpi: options.dpi, scalePercent: options.scalePercent) {
                return ConvertResult(outputURLs: [dest], errorMessage: nil)
            } else {
                return ConvertResult(outputURLs: [], errorMessage: "合并 PDF 失败")
            }
        }

        var outputs: [URL] = []
        var lastError: String?

        for src in urls {
            let ext = src.pathExtension.lowercased()
            let dir = src.deletingLastPathComponent()
            let base = src.deletingPathExtension().lastPathComponent

            if ext == "pdf" {
                if options.format == .pdf {
                    continue
                }
                if options.format == .docx {
                    let dest = uniqueURL(in: dir, baseName: base, ext: "docx")
                    if convertPDFToDocx(source: src, destination: dest) {
                        outputs.append(dest)
                    } else {
                        lastError = "PDF 转 Word 失败：\(src.lastPathComponent)"
                    }
                    continue
                }
                let pdfOutputs = renderPDF(src, to: options, in: dir, baseName: base)
                if pdfOutputs.isEmpty {
                    lastError = "PDF 渲染失败：\(src.lastPathComponent)"
                } else {
                    outputs.append(contentsOf: pdfOutputs)
                }
            } else if docExts.contains(ext) {
                if options.format == .docx {
                    if ext == "docx" { continue }
                    let dest = uniqueURL(in: dir, baseName: base, ext: "docx")
                    if convertDocumentToDocx(source: src, destination: dest) {
                        outputs.append(dest)
                    } else {
                        lastError = "文档转 Word 失败：\(src.lastPathComponent)"
                    }
                } else if options.format == .pdf {
                    let dest = uniqueURL(in: dir, baseName: base, ext: "pdf")
                    if convertDocumentToPDF(source: src, destination: dest) {
                        outputs.append(dest)
                    } else {
                        lastError = "文档转 PDF 失败：\(src.lastPathComponent)"
                    }
                } else {
                    // Doc -> temp PDF -> target image format at requested DPI
                    let tempPDF = FileManager.default.temporaryDirectory
                        .appendingPathComponent("sr_doc_\(UUID().uuidString).pdf")
                    defer { try? FileManager.default.removeItem(at: tempPDF) }
                    if convertDocumentToPDF(source: src, destination: tempPDF) {
                        let rendered = renderPDF(tempPDF, to: options, in: dir, baseName: base)
                        outputs.append(contentsOf: rendered)
                    } else {
                        lastError = "文档转换失败：\(src.lastPathComponent)"
                    }
                }
            } else if imageExts.contains(ext) {
                if options.format == .pdf {
                    let dest = uniqueURL(in: dir, baseName: base, ext: "pdf")
                    if mergeImagesToPDF(urls: [src], destination: dest, dpi: options.dpi, scalePercent: options.scalePercent) {
                        outputs.append(dest)
                    } else {
                        lastError = "图片转 PDF 失败：\(src.lastPathComponent)"
                    }
                } else if options.format == .icns {
                    let dest = uniqueURL(in: dir, baseName: base, ext: "icns")
                    if writeICNS(fromImageURL: src, to: dest) {
                        outputs.append(dest)
                    } else {
                        lastError = "生成 ICNS 失败：\(src.lastPathComponent)"
                    }
                } else {
                    let suffix = options.dpi != 72 ? "_\(Int(options.dpi))dpi" : ""
                    let dest = uniqueURL(in: dir, baseName: "\(base)\(suffix)", ext: options.format.rawValue)
                    if convertImage(source: src, destination: dest, options: options) {
                        outputs.append(dest)
                    } else {
                        lastError = "图片转换失败：\(src.lastPathComponent)"
                    }
                }
            }
        }

        return ConvertResult(outputURLs: outputs, errorMessage: outputs.isEmpty ? (lastError ?? "未生成输出文件") : nil)
    }

    // MARK: - Image -> Image (with exact DPI metadata, optional scaling, quality, TIFF LZW)
    private static func convertImage(source: URL, destination: URL, options: ConvertOptions) -> Bool {
        guard let imageSource = CGImageSourceCreateWithURL(source as CFURL, nil),
              let originalCG = CGImageSourceCreateImageAtIndex(imageSource, 0, nil) else {
            return false
        }

        let finalCG: CGImage
        if abs(options.scalePercent - 100.0) > 0.5 {
            let factor = max(0.1, min(4.0, options.scalePercent / 100.0))
            let newW = max(1, Int(Double(originalCG.width) * factor))
            let newH = max(1, Int(Double(originalCG.height) * factor))
            finalCG = resizeCGImage(originalCG, width: newW, height: newH) ?? originalCG
        } else {
            finalCG = originalCG
        }

        return writeCGImage(finalCG, to: destination, options: options)
    }

    // MARK: - PDF -> PNG / TIFF / JPG / HEIC at exact DPI
    private static func renderPDF(_ pdfURL: URL, to options: ConvertOptions, in directory: URL, baseName: String) -> [URL] {
        guard let pdfDoc = PDFDocument(url: pdfURL), pdfDoc.pageCount > 0 else {
            return []
        }

        let scale = max(1.0, options.dpi / 72.0)
        var results: [URL] = []

        // Multi-page TIFF option when PDF has multiple pages and target is TIFF
        if options.format == .tiff && pdfDoc.pageCount > 1 && options.mergeIntoSinglePDF {
            let dest = uniqueURL(in: directory, baseName: "\(baseName)_\(Int(options.dpi))dpi", ext: "tiff")
            if let cgDest = CGImageDestinationCreateWithURL(dest as CFURL, UTType.tiff.identifier as CFString, pdfDoc.pageCount, nil) {
                let props = imageProperties(for: options)
                for i in 0..<pdfDoc.pageCount {
                    if let page = pdfDoc.page(at: i), let cg = renderPDFPage(page, scale: scale) {
                        CGImageDestinationAddImage(cgDest, cg, props as CFDictionary)
                    }
                }
                if CGImageDestinationFinalize(cgDest) {
                    return [dest]
                }
            }
        }

        for i in 0..<pdfDoc.pageCount {
            guard let page = pdfDoc.page(at: i),
                  let cg = renderPDFPage(page, scale: scale) else { continue }
            let pageSuffix = pdfDoc.pageCount > 1 ? "_p\(i + 1)" : ""
            let dest = uniqueURL(in: directory, baseName: "\(baseName)\(pageSuffix)_\(Int(options.dpi))dpi", ext: options.format.rawValue)
            if writeCGImage(cg, to: dest, options: options) {
                results.append(dest)
            }
        }
        return results
    }

    private static func renderPDFPage(_ page: PDFPage, scale: Double) -> CGImage? {
        let bounds = page.bounds(for: .mediaBox)
        let width = max(1, Int(bounds.width * scale))
        let height = max(1, Int(bounds.height * scale))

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

        ctx.setFillColor(NSColor.white.cgColor)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.interpolationQuality = .high
        ctx.scaleBy(x: scale, y: scale)
        ctx.translateBy(x: -bounds.origin.x, y: -bounds.origin.y)
        page.draw(with: .mediaBox, to: ctx)
        return ctx.makeImage()
    }

    // MARK: - Images -> Single or Multi-page PDF (physical size honors DPI)
    private static func mergeImagesToPDF(urls: [URL], destination: URL, dpi: Double, scalePercent: Double) -> Bool {
        let safeDPI = max(72.0, dpi)
        let factor = max(0.1, min(4.0, scalePercent / 100.0))
        var firstBox = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let pdfContext = CGContext(destination as CFURL, mediaBox: &firstBox, nil) else {
            return false
        }

        var wroteAny = false
        for url in urls {
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil) else { continue }
            let pageW = (Double(cgImage.width) * factor / safeDPI) * 72.0
            let pageH = (Double(cgImage.height) * factor / safeDPI) * 72.0
            var pageBox = CGRect(x: 0, y: 0, width: max(1, pageW), height: max(1, pageH))

            pdfContext.beginPage(mediaBox: &pageBox)
            pdfContext.interpolationQuality = .high
            pdfContext.draw(cgImage, in: pageBox)
            pdfContext.endPage()
            wroteAny = true
        }
        pdfContext.closePDF()
        return wroteAny
    }

    // MARK: - Word (.docx/.doc/.rtf/.html/.txt) -> PDF (Native macOS NSAttributedString + Print Engine)
    private static func convertDocumentToPDF(source: URL, destination: URL) -> Bool {
        let ext = source.pathExtension.lowercased()
        let docType: NSAttributedString.DocumentType
        switch ext {
        case "docx": docType = .officeOpenXML
        case "doc": docType = .docFormat
        case "rtf": docType = .rtf
        case "html", "htm": docType = .html
        default: docType = .plain
        }

        var success = false
        let work = {
            guard let attrStr = try? NSAttributedString(
                url: source,
                options: [.documentType: docType],
                documentAttributes: nil
            ) else { return }

            let pageWidth: CGFloat = 595.0
            let margin: CGFloat = 56.0
            let textView = NSTextView(frame: NSRect(x: 0, y: 0, width: pageWidth - margin * 2, height: 700))
            textView.textStorage?.setAttributedString(attrStr)
            textView.sizeToFit()

            let printInfo = NSPrintInfo()
            printInfo.paperSize = NSSize(width: 595, height: 842)
            printInfo.topMargin = margin
            printInfo.bottomMargin = margin
            printInfo.leftMargin = margin
            printInfo.rightMargin = margin
            printInfo.horizontalPagination = .fit
            printInfo.verticalPagination = .automatic
            printInfo.jobDisposition = .save
            printInfo.dictionary()[NSPrintInfo.AttributeKey.jobSavingURL] = destination

            let printOp = NSPrintOperation(view: textView, printInfo: printInfo)
            printOp.showsPrintPanel = false
            printOp.showsProgressPanel = false
            success = printOp.run()
        }

        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.sync { work() }
        }
        return success && FileManager.default.fileExists(atPath: destination.path)
    }

    // MARK: - PDF -> Word (.docx)
    // Priority 1: On-demand pdf2docx (preserves images, tables, columns & editable text; 0 resident RAM)
    // Priority 2: Native PDFKit + AppKit OfficeOpenXML fallback
    private static func convertPDFToDocx(source: URL, destination: URL) -> Bool {
        if convertPDFToDocxViaPdf2Docx(source: source, destination: destination) {
            return true
        }
        return convertPDFToDocxNativeFallback(source: source, destination: destination)
    }

    private static func findPdf2DocxPython() -> String? {
        let fm = FileManager.default
        let venvPython = ConfigStore.shared.appSupportDirectory
            .appendingPathComponent("pdf2docx-venv/bin/python3").path
        let candidates = [
            venvPython,
            "/opt/homebrew/bin/python3",
            "/usr/local/bin/python3",
            "/usr/bin/python3",
        ]
        for py in candidates where fm.isExecutableFile(atPath: py) {
            if py == venvPython {
                return py
            }
            let check = Process()
            check.executableURL = URL(fileURLWithPath: py)
            check.arguments = ["-c", "import pdf2docx"]
            check.standardOutput = Pipe()
            check.standardError = Pipe()
            try? check.run()
            check.waitUntilExit()
            if check.terminationStatus == 0 {
                return py
            }
        }
        return nil
    }

    private static func convertPDFToDocxViaPdf2Docx(source: URL, destination: URL) -> Bool {
        guard let pythonPath = findPdf2DocxPython() else { return false }
        let script = """
        import sys, fitz
        if not hasattr(fitz.Rect, "get_area"):
            fitz.Rect.get_area = lambda self: abs(self)
        from pdf2docx import Converter
        cv = Converter(sys.argv[1])
        try:
            cv.convert(sys.argv[2], start=0, end=None)
        finally:
            cv.close()
        """
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: pythonPath)
        proc.arguments = ["-c", script, source.path, destination.path]
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            return proc.terminationStatus == 0 && FileManager.default.fileExists(atPath: destination.path)
        } catch {
            return false
        }
    }

    private static func convertPDFToDocxNativeFallback(source: URL, destination: URL) -> Bool {
        guard let pdfDoc = PDFDocument(url: source), pdfDoc.pageCount > 0 else {
            return false
        }

        let combined = NSMutableAttributedString()
        let pageBreak = NSAttributedString(string: "\u{000C}")
        let newline = NSAttributedString(string: "\n")

        for i in 0..<pdfDoc.pageCount {
            guard let page = pdfDoc.page(at: i) else { continue }
            if i > 0 {
                combined.append(pageBreak)
            }
            if let attr = page.attributedString, attr.length > 0 {
                combined.append(attr)
                combined.append(newline)
            } else if let plain = page.string, !plain.isEmpty {
                let fallback = NSAttributedString(
                    string: plain + "\n",
                    attributes: [.font: NSFont.systemFont(ofSize: 11)]
                )
                combined.append(fallback)
            }
        }

        if combined.length == 0 {
            let notice = NSAttributedString(
                string: "（该 PDF 为纯扫描图片，未检测到可选中文字层）",
                attributes: [.font: NSFont.systemFont(ofSize: 12)]
            )
            combined.append(notice)
        }

        do {
            let range = NSRange(location: 0, length: combined.length)
            let data = try combined.data(
                from: range,
                documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]
            )
            try data.write(to: destination, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Other Doc (.doc/.rtf/.html/.txt) -> Word (.docx)
    private static func convertDocumentToDocx(source: URL, destination: URL) -> Bool {
        let ext = source.pathExtension.lowercased()
        let docType: NSAttributedString.DocumentType
        switch ext {
        case "doc": docType = .docFormat
        case "rtf": docType = .rtf
        case "html", "htm": docType = .html
        default: docType = .plain
        }
        guard let attrStr = try? NSAttributedString(
            url: source,
            options: [.documentType: docType],
            documentAttributes: nil
        ) else { return false }

        do {
            let range = NSRange(location: 0, length: attrStr.length)
            let data = try attrStr.data(
                from: range,
                documentAttributes: [.documentType: NSAttributedString.DocumentType.officeOpenXML]
            )
            try data.write(to: destination, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Pure Swift ICNS Writer
    private static func writeICNS(fromImageURL source: URL, to destination: URL) -> Bool {
        guard let imgSource = CGImageSourceCreateWithURL(source as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(imgSource, 0, nil) else {
            return false
        }

        let chunks: [(String, Int)] = [
            ("icp4", 16), ("icp5", 32), ("icp6", 64),
            ("ic07", 128), ("ic08", 256), ("ic09", 512), ("ic10", 1024),
        ]

        var body = Data()
        for (fourCC, px) in chunks {
            guard let resized = resizeCGImage(cgImage, width: px, height: px) else { continue }
            let rep = NSBitmapImageRep(cgImage: resized)
            guard let png = rep.representation(using: .png, properties: [:]),
                  let tag = fourCC.data(using: .ascii) else { continue }
            var length = UInt32(8 + png.count).bigEndian
            body.append(tag)
            withUnsafeBytes(of: &length) { body.append(contentsOf: $0) }
            body.append(png)
        }

        var icns = Data()
        icns.append("icns".data(using: .ascii)!)
        var totalLength = UInt32(8 + body.count).bigEndian
        withUnsafeBytes(of: &totalLength) { icns.append(contentsOf: $0) }
        icns.append(body)

        do {
            try icns.write(to: destination, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    // MARK: - Low-level ImageIO helpers
    private static func imageProperties(for options: ConvertOptions) -> [CFString: Any] {
        var props: [CFString: Any] = [
            kCGImagePropertyDPIWidth: options.dpi,
            kCGImagePropertyDPIHeight: options.dpi,
        ]

        if options.format == .jpg || options.format == .heic {
            props[kCGImageDestinationLossyCompressionQuality] = max(0.1, min(1.0, options.quality))
        }

        if options.format == .tiff {
            let compressionValue = options.tiffLZW ? 5 : 1 // 5 = LZW, 1 = None
            props[kCGImagePropertyTIFFDictionary] = [
                kCGImagePropertyTIFFCompression: compressionValue,
                kCGImagePropertyTIFFXResolution: options.dpi,
                kCGImagePropertyTIFFYResolution: options.dpi,
                kCGImagePropertyTIFFResolutionUnit: 2, // pixels per inch
            ]
        }

        return props
    }

    private static func writeCGImage(_ image: CGImage, to destination: URL, options: ConvertOptions) -> Bool {
        let utType: UTType
        switch options.format {
        case .png: utType = .png
        case .jpg: utType = .jpeg
        case .tiff: utType = .tiff
        case .heic: utType = .heic
        default: return false
        }

        guard let dest = CGImageDestinationCreateWithURL(destination as CFURL, utType.identifier as CFString, 1, nil) else {
            return false
        }
        let props = imageProperties(for: options)
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        return CGImageDestinationFinalize(dest)
    }

    private static func resizeCGImage(_ image: CGImage, width: Int, height: Int) -> CGImage? {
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

    private static func uniqueURL(in directory: URL, baseName: String, ext: String) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent("\(baseName).\(ext)")
        var index = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = directory.appendingPathComponent("\(baseName) \(index).\(ext)")
            index += 1
        }
        return candidate
    }
}
