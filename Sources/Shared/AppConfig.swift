import Foundation

public struct FileTemplate: Codable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var fileExtension: String
    public var iconSymbol: String
    public var enabled: Bool
    public var customTemplatePath: String?
    public var defaultContent: String?

    public init(
        id: String = UUID().uuidString,
        name: String,
        fileExtension: String,
        iconSymbol: String = "doc",
        enabled: Bool = true,
        customTemplatePath: String? = nil,
        defaultContent: String? = nil
    ) {
        self.id = id
        self.name = name
        self.fileExtension = fileExtension
        self.iconSymbol = iconSymbol
        self.enabled = enabled
        self.customTemplatePath = customTemplatePath
        self.defaultContent = defaultContent
    }
}

public struct QuickOpenTool: Codable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var appPath: String
    public var iconSymbol: String
    public var enabled: Bool
    public var isTerminal: Bool

    public init(
        id: String = UUID().uuidString,
        name: String,
        appPath: String,
        iconSymbol: String = "app",
        enabled: Bool = true,
        isTerminal: Bool = false
    ) {
        self.id = id
        self.name = name
        self.appPath = appPath
        self.iconSymbol = iconSymbol
        self.enabled = enabled
        self.isTerminal = isTerminal
    }

    public var isInstalled: Bool {
        FileManager.default.fileExists(atPath: appPath)
    }
}

public struct FavoriteDirectory: Codable, Identifiable, Equatable {
    public var id: String
    public var name: String
    public var path: String

    public init(id: String = UUID().uuidString, name: String, path: String) {
        self.id = id
        self.name = name
        self.path = path
    }
}

public struct FeatureToggles: Codable, Equatable {
    public var newFile: Bool = true
    public var cutPaste: Bool = true
    public var sendCopyToFolder: Bool = true
    public var favoriteJump: Bool = true
    public var copyPath: Bool = true
    public var copyFileName: Bool = true
    public var quickOpen: Bool = true
    public var permanentDelete: Bool = true
    public var toggleHidden: Bool = true
    public var fileHash: Bool = true
    public var imageConvert: Bool = true
    public var folderIcon: Bool = true
    public var batchRename: Bool = true
    public var cleanZip: Bool = true
    public var imageCompress: Bool = true
    public var imageOcr: Bool = true
    public var diskSpaceInspect: Bool = true
    public var clipboardHistory: Bool = true

    public init(
        newFile: Bool = true,
        cutPaste: Bool = true,
        sendCopyToFolder: Bool = true,
        favoriteJump: Bool = true,
        copyPath: Bool = true,
        copyFileName: Bool = true,
        quickOpen: Bool = true,
        permanentDelete: Bool = true,
        toggleHidden: Bool = true,
        fileHash: Bool = true,
        imageConvert: Bool = true,
        folderIcon: Bool = true,
        batchRename: Bool = true,
        cleanZip: Bool = true,
        imageCompress: Bool = true,
        imageOcr: Bool = true,
        diskSpaceInspect: Bool = true,
        clipboardHistory: Bool = true
    ) {
        self.newFile = newFile
        self.cutPaste = cutPaste
        self.sendCopyToFolder = sendCopyToFolder
        self.favoriteJump = favoriteJump
        self.copyPath = copyPath
        self.copyFileName = copyFileName
        self.quickOpen = quickOpen
        self.permanentDelete = permanentDelete
        self.toggleHidden = toggleHidden
        self.fileHash = fileHash
        self.imageConvert = imageConvert
        self.folderIcon = folderIcon
        self.batchRename = batchRename
        self.cleanZip = cleanZip
        self.imageCompress = imageCompress
        self.imageOcr = imageOcr
        self.diskSpaceInspect = diskSpaceInspect
        self.clipboardHistory = clipboardHistory
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        newFile = try c.decodeIfPresent(Bool.self, forKey: .newFile) ?? true
        cutPaste = try c.decodeIfPresent(Bool.self, forKey: .cutPaste) ?? true
        sendCopyToFolder = try c.decodeIfPresent(Bool.self, forKey: .sendCopyToFolder) ?? true
        favoriteJump = try c.decodeIfPresent(Bool.self, forKey: .favoriteJump) ?? true
        copyPath = try c.decodeIfPresent(Bool.self, forKey: .copyPath) ?? true
        copyFileName = try c.decodeIfPresent(Bool.self, forKey: .copyFileName) ?? true
        quickOpen = try c.decodeIfPresent(Bool.self, forKey: .quickOpen) ?? true
        permanentDelete = try c.decodeIfPresent(Bool.self, forKey: .permanentDelete) ?? true
        toggleHidden = try c.decodeIfPresent(Bool.self, forKey: .toggleHidden) ?? true
        fileHash = try c.decodeIfPresent(Bool.self, forKey: .fileHash) ?? true
        imageConvert = try c.decodeIfPresent(Bool.self, forKey: .imageConvert) ?? true
        folderIcon = try c.decodeIfPresent(Bool.self, forKey: .folderIcon) ?? true
        batchRename = try c.decodeIfPresent(Bool.self, forKey: .batchRename) ?? true
        cleanZip = try c.decodeIfPresent(Bool.self, forKey: .cleanZip) ?? true
        imageCompress = try c.decodeIfPresent(Bool.self, forKey: .imageCompress) ?? true
        imageOcr = try c.decodeIfPresent(Bool.self, forKey: .imageOcr) ?? true
        diskSpaceInspect = try c.decodeIfPresent(Bool.self, forKey: .diskSpaceInspect) ?? true
        clipboardHistory = try c.decodeIfPresent(Bool.self, forKey: .clipboardHistory) ?? true
    }
}

public struct SuperRightConfig: Codable, Equatable {
    public var features: FeatureToggles
    public var watchedFolders: [String]
    public var templates: [FileTemplate]
    public var quickOpenTools: [QuickOpenTool]
    public var favoriteDirectories: [FavoriteDirectory]

    public init(
        features: FeatureToggles,
        watchedFolders: [String],
        templates: [FileTemplate],
        quickOpenTools: [QuickOpenTool],
        favoriteDirectories: [FavoriteDirectory]
    ) {
        self.features = features
        self.watchedFolders = watchedFolders
        self.templates = templates
        self.quickOpenTools = quickOpenTools
        self.favoriteDirectories = favoriteDirectories
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        features = try c.decodeIfPresent(FeatureToggles.self, forKey: .features) ?? FeatureToggles()
        watchedFolders = try c.decodeIfPresent([String].self, forKey: .watchedFolders) ?? ["/", FileManager.default.homeDirectoryForCurrentUser.path]
        templates = try c.decodeIfPresent([FileTemplate].self, forKey: .templates) ?? Self.defaultTemplates()
        quickOpenTools = try c.decodeIfPresent([QuickOpenTool].self, forKey: .quickOpenTools) ?? Self.defaultQuickOpenTools()
        favoriteDirectories = try c.decodeIfPresent([FavoriteDirectory].self, forKey: .favoriteDirectories) ?? Self.defaultFavoriteDirectories()
    }

    public static func defaultConfig() -> SuperRightConfig {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return SuperRightConfig(
            features: FeatureToggles(),
            watchedFolders: ["/", home],
            templates: defaultTemplates(),
            quickOpenTools: defaultQuickOpenTools(),
            favoriteDirectories: defaultFavoriteDirectories()
        )
    }

    public static func defaultFavoriteDirectories() -> [FavoriteDirectory] {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return [
            FavoriteDirectory(id: "desktop", name: "桌面", path: home.appendingPathComponent("Desktop").path),
            FavoriteDirectory(id: "downloads", name: "下载", path: home.appendingPathComponent("Downloads").path),
            FavoriteDirectory(id: "documents", name: "文稿", path: home.appendingPathComponent("Documents").path),
        ]
    }

    public static func defaultTemplates() -> [FileTemplate] {
        [
            FileTemplate(id: "txt", name: "文本文档 (TXT)", fileExtension: "txt", iconSymbol: "doc.text", enabled: true, defaultContent: ""),
            FileTemplate(id: "md", name: "Markdown 文档", fileExtension: "md", iconSymbol: "doc.richtext", enabled: true, defaultContent: "# 新建文档\n\n"),
            FileTemplate(id: "json", name: "JSON 文件", fileExtension: "json", iconSymbol: "curlybraces", enabled: true, defaultContent: "{\n  \n}\n"),
            FileTemplate(id: "docx", name: "Word 文档 (.docx)", fileExtension: "docx", iconSymbol: "doc.fill", enabled: true),
            FileTemplate(id: "xlsx", name: "Excel 表格 (.xlsx)", fileExtension: "xlsx", iconSymbol: "tablecells", enabled: true),
            FileTemplate(id: "pptx", name: "PowerPoint 演示 (.pptx)", fileExtension: "pptx", iconSymbol: "play.rectangle", enabled: true),
            FileTemplate(id: "sh", name: "Shell 脚本 (.sh)", fileExtension: "sh", iconSymbol: "terminal", enabled: true, defaultContent: "#!/bin/zsh\n\n"),
            FileTemplate(id: "py", name: "Python 脚本 (.py)", fileExtension: "py", iconSymbol: "chevron.left.forwardslash.chevron.right", enabled: false, defaultContent: "#!/usr/bin/env python3\n\n"),
        ]
    }

    public static func defaultQuickOpenTools() -> [QuickOpenTool] {
        [
            QuickOpenTool(id: "terminal", name: "终端 (Terminal)", appPath: "/System/Applications/Utilities/Terminal.app", iconSymbol: "terminal", enabled: true, isTerminal: true),
            QuickOpenTool(id: "iterm", name: "iTerm2", appPath: "/Applications/iTerm.app", iconSymbol: "terminal.fill", enabled: true, isTerminal: true),
            QuickOpenTool(id: "vscode", name: "VS Code", appPath: "/Applications/Visual Studio Code.app", iconSymbol: "chevron.left.forwardslash.chevron.right", enabled: true),
            QuickOpenTool(id: "cursor", name: "Cursor", appPath: "/Applications/Cursor.app", iconSymbol: "sparkles", enabled: true),
            QuickOpenTool(id: "sublime", name: "Sublime Text", appPath: "/Applications/Sublime Text.app", iconSymbol: "doc.plaintext", enabled: true),
            QuickOpenTool(id: "xcode", name: "Xcode", appPath: "/Applications/Xcode.app", iconSymbol: "hammer", enabled: false),
            QuickOpenTool(id: "typora", name: "Typora", appPath: "/Applications/Typora.app", iconSymbol: "text.alignleft", enabled: false),
        ]
    }
}

public struct CutClipboardState: Codable {
    public var paths: [String]
    public var timestamp: TimeInterval

    public init(paths: [String], timestamp: TimeInterval = Date().timeIntervalSince1970) {
        self.paths = paths
        self.timestamp = timestamp
    }
}

public final class ConfigStore {
    public static let shared = ConfigStore()
    public static let configChangedNotification = Notification.Name("com.superright.app.configChanged")

    private let fileManager = FileManager.default

    public var realHomeDirectory: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return fileManager.homeDirectoryForCurrentUser
    }

    public var appSupportDirectory: URL {
        let base = realHomeDirectory
            .appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent("Application Support", isDirectory: true)
            .appendingPathComponent("SuperRight", isDirectory: true)
        try? fileManager.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    public var templatesDirectory: URL {
        let dir = appSupportDirectory.appendingPathComponent("Templates", isDirectory: true)
        try? fileManager.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    public var configFileURL: URL {
        appSupportDirectory.appendingPathComponent("config.json")
    }

    public var cutStateFileURL: URL {
        appSupportDirectory.appendingPathComponent("cut_clipboard.json")
    }

    public func load() -> SuperRightConfig {
        guard let data = try? Data(contentsOf: configFileURL),
              let config = try? JSONDecoder().decode(SuperRightConfig.self, from: data) else {
            let defaults = SuperRightConfig.defaultConfig()
            save(defaults)
            return defaults
        }
        return config
    }

    public func save(_ config: SuperRightConfig) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(config) else { return }
        try? data.write(to: configFileURL, options: .atomic)
        DistributedNotificationCenter.default().post(
            name: Self.configChangedNotification,
            object: nil
        )
    }

    public func saveCutPaths(_ urls: [URL]) {
        let state = CutClipboardState(paths: urls.map(\.path))
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: cutStateFileURL, options: .atomic)
        }
    }

    public func loadCutPaths() -> [URL] {
        guard let data = try? Data(contentsOf: cutStateFileURL),
              let state = try? JSONDecoder().decode(CutClipboardState.self, from: data) else {
            return []
        }
        return state.paths
            .filter { fileManager.fileExists(atPath: $0) }
            .map { URL(fileURLWithPath: $0) }
    }

    public func clearCutPaths() {
        try? fileManager.removeItem(at: cutStateFileURL)
    }

    public func importCustomTemplate(from sourceURL: URL, displayName: String? = nil) -> FileTemplate? {
        let ext = sourceURL.pathExtension.lowercased()
        let baseName = displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = (baseName?.isEmpty == false) ? baseName! : sourceURL.deletingPathExtension().lastPathComponent
        let destName = "\(UUID().uuidString)_\(sourceURL.lastPathComponent)"
        let destURL = templatesDirectory.appendingPathComponent(destName)
        do {
            try fileManager.copyItem(at: sourceURL, to: destURL)
            return FileTemplate(
                name: title,
                fileExtension: ext.isEmpty ? "txt" : ext,
                iconSymbol: "doc.badge.plus",
                enabled: true,
                customTemplatePath: destURL.path
            )
        } catch {
            return nil
        }
    }
}
