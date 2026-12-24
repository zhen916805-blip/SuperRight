import AppKit
import Foundation
import Vision

public struct DiskEntryItem: Identifiable {
    public let id: String
    public let url: URL
    public let name: String
    public let relativePath: String
    public let sizeBytes: Int64
    public let isDirectory: Bool
}

public struct DiskScanReport {
    public let rootURL: URL
    public let totalBytes: Int64
    public let totalFileCount: Int
    public let topFiles: [DiskEntryItem]
    public let topSubfolders: [DiskEntryItem]
}

public enum OcrAndDiskTools {
    // MARK: - 1. Native Apple Vision Offline OCR (Chinese + English, 0 dependencies)
    public static func recognizeText(from imageURL: URL, completion: @escaping (Result<String, Error>) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let imgSource = CGImageSourceCreateWithURL(imageURL as CFURL, nil),
                  let cgImage = CGImageSourceCreateImageAtIndex(imgSource, 0, nil) else {
                DispatchQueue.main.async {
                    completion(.failure(NSError(domain: "SuperRightOCR", code: 1, userInfo: [NSLocalizedDescriptionKey: "无法读取图片文件"])))
                }
                return
            }

            let request = VNRecognizeTextRequest { req, err in
                if let err = err {
                    DispatchQueue.main.async { completion(.failure(err)) }
                    return
                }
                let observations = req.results as? [VNRecognizedTextObservation] ?? []
                let lines = observations.compactMap { $0.topCandidates(1).first?.string }
                let text = lines.joined(separator: "\n")
                DispatchQueue.main.async { completion(.success(text)) }
            }
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US"]
            request.usesLanguageCorrection = true

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                DispatchQueue.main.async { completion(.failure(error)) }
            }
        }
    }

    // MARK: - 2. Lightweight Folder Disk Space Inspector (Top 15 Files & Direct Subfolders)
    public static func scanFolder(
        _ rootURL: URL,
        topLimit: Int = 15,
        isCancelled: @escaping () -> Bool
    ) -> DiskScanReport {
        let fm = FileManager.default
        let rootPath = rootURL.standardizedFileURL.path
        let keys: [URLResourceKey] = [.isRegularFileKey, .fileSizeKey, .totalFileAllocatedSizeKey]

        var totalBytes: Int64 = 0
        var totalFiles = 0
        var topFiles: [DiskEntryItem] = []
        var directFolderSizes: [String: Int64] = [:]

        if let enumerator = fm.enumerator(
            at: rootURL,
            includingPropertiesForKeys: keys,
            options: [.skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) {
            for case let fileURL as URL in enumerator {
                if isCancelled() { break }
                guard let vals = try? fileURL.resourceValues(forKeys: Set(keys)),
                      vals.isRegularFile == true else { continue }

                let size = Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
                totalBytes += size
                totalFiles += 1

                let fullPath = fileURL.standardizedFileURL.path
                let rel: String
                if fullPath.hasPrefix(rootPath + "/") {
                    rel = String(fullPath.dropFirst(rootPath.count + 1))
                } else {
                    rel = fileURL.lastPathComponent
                }

                // Attribute size to direct child folder if nested
                if let slashIdx = rel.firstIndex(of: "/") {
                    let topChild = String(rel[..<slashIdx])
                    directFolderSizes[topChild, default: 0] += size
                }

                // Maintain bounded top-K list in memory (never stores all files!)
                if topFiles.count < topLimit || size > (topFiles.last?.sizeBytes ?? 0) {
                    let item = DiskEntryItem(
                        id: fullPath,
                        url: fileURL,
                        name: fileURL.lastPathComponent,
                        relativePath: rel,
                        sizeBytes: size,
                        isDirectory: false
                    )
                    topFiles.append(item)
                    topFiles.sort { $0.sizeBytes > $1.sizeBytes }
                    if topFiles.count > topLimit {
                        topFiles.removeLast()
                    }
                }
            }
        }

        let topSubfolders = directFolderSizes
            .sorted { $0.value > $1.value }
            .prefix(topLimit)
            .map { name, sz in
                let subURL = rootURL.appendingPathComponent(name)
                return DiskEntryItem(
                    id: subURL.path,
                    url: subURL,
                    name: name,
                    relativePath: name,
                    sizeBytes: sz,
                    isDirectory: true
                )
            }

        return DiskScanReport(
            rootURL: rootURL,
            totalBytes: totalBytes,
            totalFileCount: totalFiles,
            topFiles: topFiles,
            topSubfolders: Array(topSubfolders)
        )
    }
}
