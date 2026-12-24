import AppKit
import Foundation

public struct ActionRequest: Codable {
    public var kind: String
    public var directoryPath: String?
    public var targetPaths: [String]
    public var templateID: String?
    public var favoritePath: String?
    public var toolID: String?
    public var imageFormat: String?
    public var folderPresetID: String?

    public init(
        kind: String,
        directoryPath: String? = nil,
        targetPaths: [String] = [],
        templateID: String? = nil,
        favoritePath: String? = nil,
        toolID: String? = nil,
        imageFormat: String? = nil,
        folderPresetID: String? = nil
    ) {
        self.kind = kind
        self.directoryPath = directoryPath
        self.targetPaths = targetPaths
        self.templateID = templateID
        self.favoritePath = favoritePath
        self.toolID = toolID
        self.imageFormat = imageFormat
        self.folderPresetID = folderPresetID
    }
}

public enum ActionBridge {
    public static var onOpenConvertPanel: (([URL]) -> Void)?
    public static var onOpenBatchRenamePanel: (([URL]) -> Void)?
    public static var onOpenImageCompressPanel: (([URL]) -> Void)?
    public static var onOpenOcrPanel: ((URL) -> Void)?
    public static var onOpenDiskSpacePanel: ((URL) -> Void)?

    public static func send(_ request: ActionRequest) {
        guard let data = try? JSONEncoder().encode(request) else { return }
        let encoded = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        guard let url = URL(string: "superright://run?p=\(encoded)") else { return }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.open(url, configuration: config, completionHandler: nil)
    }

    public static func handle(url: URL) {
        guard url.scheme == "superright",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let raw = components.queryItems?.first(where: { $0.name == "p" })?.value else {
            return
        }

        var base64 = raw
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }

        guard let data = Data(base64Encoded: base64),
              let req = try? JSONDecoder().decode(ActionRequest.self, from: data) else {
            return
        }

        let config = ConfigStore.shared.load()
        let dirURL = req.directoryPath.map { URL(fileURLWithPath: $0) }
        let targetURLs = req.targetPaths.map { URL(fileURLWithPath: $0) }

        switch req.kind {
        case "newFile":
            if let dir = dirURL,
               let tid = req.templateID,
               let template = config.templates.first(where: { $0.id == tid }) {
                FileActions.createNewFile(in: dir, template: template)
            }

        case "cut":
            FileActions.cutItems(targetURLs)

        case "paste":
            if let dir = dirURL {
                FileActions.pasteCutItems(into: dir)
            }

        case "moveToFavorite":
            if let fav = req.favoritePath {
                FileActions.moveItems(targetURLs, to: URL(fileURLWithPath: fav))
            }

        case "copyToFavorite":
            if let fav = req.favoritePath {
                FileActions.copyItems(targetURLs, to: URL(fileURLWithPath: fav))
            }

        case "copyPath":
            FileActions.copyPaths(targetURLs)

        case "copyFileName":
            FileActions.copyFileNames(targetURLs)

        case "quickOpen":
            if let tid = req.toolID,
               let tool = config.quickOpenTools.first(where: { $0.id == tid }) {
                FileActions.openInTool(tool, targetURLs: targetURLs, directoryURL: dirURL)
            }

        case "openConvertPanel":
            DispatchQueue.main.async {
                onOpenConvertPanel?(targetURLs)
            }

        case "openBatchRenamePanel":
            DispatchQueue.main.async {
                onOpenBatchRenamePanel?(targetURLs)
            }

        case "openImageCompressPanel":
            DispatchQueue.main.async {
                onOpenImageCompressPanel?(targetURLs)
            }

        case "openOcrPanel":
            if let first = targetURLs.first {
                DispatchQueue.main.async {
                    onOpenOcrPanel?(first)
                }
            }

        case "openDiskSpacePanel":
            if let dir = dirURL ?? targetURLs.first {
                DispatchQueue.main.async {
                    onOpenDiskSpacePanel?(dir)
                }
            }

        case "cleanZip":
            FileActions.cleanZip(targetURLs, askPassword: false)

        case "cleanZipEncrypted":
            FileActions.cleanZip(targetURLs, askPassword: true)

        case "convertImage":
            if let rawFmt = req.imageFormat,
               let fmt = TargetConvertFormat(rawValue: rawFmt) {
                DispatchQueue.global(qos: .userInitiated).async {
                    let opts = ConvertOptions(format: fmt, dpi: 300, quality: 0.95, tiffLZW: true, mergeIntoSinglePDF: true)
                    let res = FormatConverter.convert(urls: targetURLs, options: opts)
                    if !res.outputURLs.isEmpty {
                        DispatchQueue.main.async {
                            NSWorkspace.shared.activateFileViewerSelecting(res.outputURLs)
                        }
                    }
                }
            }

        case "applyFolderIcon":
            if let pid = req.folderPresetID,
               let preset = FolderIconPreset.presets.first(where: { $0.id == pid }) {
                FileActions.applyFolderIconPreset(preset, to: targetURLs)
            }

        case "resetFolderIcon":
            FileActions.resetFolderIcons(for: targetURLs)

        case "fileHash":
            if let first = targetURLs.first {
                NSApp.activate(ignoringOtherApps: true)
                FileActions.computeAndShowHashes(for: first)
            }

        case "toggleHidden":
            FileActions.toggleHiddenFlag(targetURLs)

        case "permanentDelete":
            NSApp.activate(ignoringOtherApps: true)
            FileActions.permanentlyDelete(targetURLs)

        default:
            break
        }
    }
}
