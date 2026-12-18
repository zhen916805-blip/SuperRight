import Foundation

public enum BatchRenameMode: String, CaseIterable, Identifiable {
    case numbering = "统一命名 + 编号"
    case replace = "查找与替换"
    case affix = "添加前缀 / 后缀"
    case normalize = "文件名规范化"

    public var id: String { rawValue }
}

public enum BatchRenameSortOrder: String, CaseIterable, Identifiable {
    case nameAsc = "按原文件名"
    case dateModifiedAsc = "按修改时间"
    case fileSizeAsc = "按文件大小"

    public var id: String { rawValue }
}

public enum BatchCaseTransform: String, CaseIterable, Identifiable {
    case none = "保持大小写"
    case lower = "全部小写"
    case upper = "全部大写"
    case capitalized = "首字母大写"

    public var id: String { rawValue }
}

public enum BatchSpaceReplace: String, CaseIterable, Identifiable {
    case none = "保持空格"
    case underscore = "空格转为 _"
    case hyphen = "空格转为 -"
    case remove = "删除所有空格"

    public var id: String { rawValue }
}

public struct BatchRenameOptions {
    public var mode: BatchRenameMode = .numbering
    public var includeExtension: Bool = false
    public var sortOrder: BatchRenameSortOrder = .nameAsc

    // Mode 1: Numbering
    public var basePattern: String = "Figure_"
    public var startIndex: Int = 1
    public var zeroPadDigits: Int = 2
    public var insertDatePrefix: Bool = false

    // Mode 2: Find & Replace
    public var findText: String = ""
    public var replaceText: String = ""
    public var caseSensitive: Bool = false
    public var useRegex: Bool = false

    // Mode 3: Prefix / Suffix
    public var prefixText: String = ""
    public var suffixText: String = ""

    // Mode 4: Normalize
    public var spaceReplace: BatchSpaceReplace = .underscore
    public var trimWhitespace: Bool = true
    public var caseTransform: BatchCaseTransform = .none

    public init() {}
}

public struct RenamePreviewItem: Identifiable {
    public let id: String
    public let sourceURL: URL
    public let originalName: String
    public let proposedName: String
    public let isDirectory: Bool
    public let error: String?

    public var hasChanged: Bool {
        originalName != proposedName
    }
}

public struct RenameMapping {
    public let fromURL: URL
    public let toURL: URL
}

public enum BatchRenamer {
    private static let dateStampFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        return f
    }()

    public static func sortURLs(_ urls: [URL], by order: BatchRenameSortOrder) -> [URL] {
        switch order {
        case .nameAsc:
            return urls.sorted {
                $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending
            }
        case .dateModifiedAsc:
            return urls.sorted {
                let d0 = (try? $0.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let d1 = (try? $1.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return d0 < d1
            }
        case .fileSizeAsc:
            return urls.sorted {
                let s0 = (try? $0.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                let s1 = (try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                return s0 < s1
            }
        }
    }

    public static func preview(urls: [URL], options: BatchRenameOptions) -> [RenamePreviewItem] {
        let sorted = sortURLs(urls, by: options.sortOrder)
        let today = dateStampFormatter.string(from: Date())

        var rawItems: [(url: URL, orig: String, proposed: String, isDir: Bool, err: String?)] = []
        var destinationCount: [String: Int] = [:]

        for (offset, url) in sorted.enumerated() {
            let isDir = FileActions.isDirectory(url)
            let originalName = url.lastPathComponent
            let ext = isDir ? "" : url.pathExtension
            let stem = (!isDir && !ext.isEmpty) ? url.deletingPathExtension().lastPathComponent : originalName

            let targetInput = (options.includeExtension || isDir || ext.isEmpty) ? originalName : stem
            var transformed = transform(
                input: targetInput,
                index: options.startIndex + offset,
                today: today,
                options: options
            )

            if !options.includeExtension && !isDir && !ext.isEmpty {
                transformed = "\(transformed).\(ext)"
            }

            var error: String? = nil
            let trimmedCheck = transformed.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedCheck.isEmpty {
                error = "新文件名不能为空"
            } else if transformed.contains("/") || transformed.contains(":") {
                error = "不能包含 / 或 : 字符"
            } else if transformed == "." || transformed == ".." {
                error = "非法文件名"
            }

            let destPath = url.deletingLastPathComponent().appendingPathComponent(transformed).path.lowercased()
            destinationCount[destPath, default: 0] += 1
            rawItems.append((url, originalName, transformed, isDir, error))
        }

        let sourcePathSet = Set(sorted.map { $0.path.lowercased() })

        return rawItems.map { item in
            var err = item.err
            let destURL = item.url.deletingLastPathComponent().appendingPathComponent(item.proposed)
            let destKey = destURL.path.lowercased()

            if err == nil {
                if (destinationCount[destKey] ?? 0) > 1 {
                    err = "存在重名冲突"
                } else if item.orig != item.proposed &&
                          !sourcePathSet.contains(destKey) &&
                          FileManager.default.fileExists(atPath: destURL.path) {
                    err = "目标名称已存在"
                }
            }

            return RenamePreviewItem(
                id: item.url.path,
                sourceURL: item.url,
                originalName: item.orig,
                proposedName: item.proposed,
                isDirectory: item.isDir,
                error: err
            )
        }
    }

    private static func transform(input: String, index: Int, today: String, options: BatchRenameOptions) -> String {
        switch options.mode {
        case .numbering:
            let digits = max(1, min(6, options.zeroPadDigits))
            let numStr = String(format: "%0\(digits)d", index)
            let datePart = options.insertDatePrefix ? "\(today)_" : ""
            return "\(datePart)\(options.basePattern)\(numStr)"

        case .replace:
            guard !options.findText.isEmpty else { return input }
            if options.useRegex {
                let regexOpts: NSRegularExpression.Options = options.caseSensitive ? [] : [.caseInsensitive]
                guard let regex = try? NSRegularExpression(pattern: options.findText, options: regexOpts) else {
                    return input
                }
                let range = NSRange(input.startIndex..., in: input)
                return regex.stringByReplacingMatches(in: input, options: [], range: range, withTemplate: options.replaceText)
            } else {
                let compareOpts: String.CompareOptions = options.caseSensitive ? [] : [.caseInsensitive]
                return input.replacingOccurrences(of: options.findText, with: options.replaceText, options: compareOpts)
            }

        case .affix:
            return "\(options.prefixText)\(input)\(options.suffixText)"

        case .normalize:
            var s = options.trimWhitespace ? input.trimmingCharacters(in: .whitespacesAndNewlines) : input
            switch options.spaceReplace {
            case .none: break
            case .underscore: s = s.replacingOccurrences(of: " ", with: "_")
            case .hyphen: s = s.replacingOccurrences(of: " ", with: "-")
            case .remove: s = s.replacingOccurrences(of: " ", with: "")
            }
            switch options.caseTransform {
            case .none: break
            case .lower: s = s.lowercased()
            case .upper: s = s.uppercased()
            case .capitalized: s = s.capitalized
            }
            return s
        }
    }

    /// Two-phase safe rename (prevents cyclic collisions like 1->2 and 2->3)
    public static func execute(items: [RenamePreviewItem]) -> (mappings: [RenameMapping], error: String?) {
        let changed = items.filter { $0.hasChanged }
        guard !changed.isEmpty else { return ([], nil) }
        if let firstErr = changed.first(where: { $0.error != nil })?.error {
            return ([], firstErr)
        }

        let fm = FileManager.default
        let batchToken = UUID().uuidString.prefix(8)

        // Phase 1: move all changed items to unique temporary names in the same directory
        var staged: [(tempURL: URL, originalURL: URL, finalURL: URL)] = []
        for (idx, item) in changed.enumerated() {
            let dir = item.sourceURL.deletingLastPathComponent()
            let finalURL = dir.appendingPathComponent(item.proposedName)
            let tempURL = dir.appendingPathComponent(".sr_tmp_\(batchToken)_\(idx)")
            do {
                try fm.moveItem(at: item.sourceURL, to: tempURL)
                staged.append((tempURL, item.sourceURL, finalURL))
            } catch {
                // Rollback phase 1
                for prev in staged.reversed() {
                    try? fm.moveItem(at: prev.tempURL, to: prev.originalURL)
                }
                return ([], "重命名失败：\(item.originalName)（\(error.localizedDescription)）")
            }
        }

        // Phase 2: move from temporary names to final target names
        var completed: [RenameMapping] = []
        for entry in staged {
            do {
                try fm.moveItem(at: entry.tempURL, to: entry.finalURL)
                completed.append(RenameMapping(fromURL: entry.originalURL, toURL: entry.finalURL))
            } catch {
                // Rollback already completed + remaining staged
                for done in completed.reversed() {
                    try? fm.moveItem(at: done.toURL, to: done.fromURL)
                }
                for rem in staged where !completed.contains(where: { $0.fromURL == rem.originalURL }) {
                    if fm.fileExists(atPath: rem.tempURL.path) {
                        try? fm.moveItem(at: rem.tempURL, to: rem.originalURL)
                    }
                }
                return ([], "重命名落位失败：\(entry.finalURL.lastPathComponent)（\(error.localizedDescription)）")
            }
        }

        return (completed, nil)
    }

    public static func undo(mappings: [RenameMapping]) -> String? {
        guard !mappings.isEmpty else { return nil }
        let fm = FileManager.default
        let batchToken = UUID().uuidString.prefix(8)

        var staged: [(tempURL: URL, originalFrom: URL)] = []
        for (idx, m) in mappings.enumerated() {
            let dir = m.toURL.deletingLastPathComponent()
            let tempURL = dir.appendingPathComponent(".sr_undo_\(batchToken)_\(idx)")
            do {
                try fm.moveItem(at: m.toURL, to: tempURL)
                staged.append((tempURL, m.fromURL))
            } catch {
                return "撤销失败：\(m.toURL.lastPathComponent)"
            }
        }

        for entry in staged {
            do {
                try fm.moveItem(at: entry.tempURL, to: entry.originalFrom)
            } catch {
                return "撤销恢复失败：\(entry.originalFrom.lastPathComponent)"
            }
        }
        return nil
    }
}
