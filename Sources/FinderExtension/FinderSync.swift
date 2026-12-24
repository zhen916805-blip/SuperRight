import AppKit
import Cocoa
import FinderSync

@objc(FinderSync)
class FinderSync: FIFinderSync {
    private var config: SuperRightConfig
    private var cachedEnabledTemplates: [FileTemplate] = []
    private var cachedInstalledTools: [QuickOpenTool] = []
    private var iconCache: [String: NSImage] = [:]

    override init() {
        self.config = ConfigStore.shared.load()
        super.init()

        rebuildCaches()
        updateWatchedDirectories()

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(reloadConfig),
            name: ConfigStore.configChangedNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(volumesChanged),
            name: NSWorkspace.didMountNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(volumesChanged),
            name: NSWorkspace.didUnmountNotification,
            object: nil
        )
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    @objc private func volumesChanged() {
        updateWatchedDirectories()
    }

    @objc private func reloadConfig() {
        self.config = ConfigStore.shared.load()
        rebuildCaches()
        updateWatchedDirectories()
    }

    private func rebuildCaches() {
        cachedEnabledTemplates = config.templates.filter(\.enabled)
        cachedInstalledTools = config.quickOpenTools.filter { $0.enabled && $0.isInstalled }
    }

    private func updateWatchedDirectories() {
        var dirs: Set<URL> = [
            URL(fileURLWithPath: "/"),
            URL(fileURLWithPath: "/Volumes"),
        ]
        if let volumes = FileManager.default.mountedVolumeURLs(
            includingResourceValuesForKeys: nil,
            options: [.skipHiddenVolumes]
        ) {
            for vol in volumes {
                dirs.insert(vol)
            }
        }
        FIFinderSyncController.default().directoryURLs = dirs
    }

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        switch menuKind {
        case .contextualMenuForContainer, .contextualMenuForItems, .contextualMenuForSidebar:
            break
        default:
            return nil
        }

        let menu = NSMenu(title: "SuperRight")
        let selectedURLs = FIFinderSyncController.default().selectedItemURLs() ?? []
        let hasSelectedItems = !selectedURLs.isEmpty

        // 1. 新建文件
        if config.features.newFile && !cachedEnabledTemplates.isEmpty {
            let newFileRoot = NSMenuItem(title: "新建文件", action: nil, keyEquivalent: "")
            newFileRoot.image = badgeIcon(key: "newFile", symbol: "doc.badge.plus", hex: 0x2F80ED)

            let submenu = NSMenu(title: "新建文件")
            for (idx, template) in cachedEnabledTemplates.enumerated() {
                let item = NSMenuItem(title: template.name, action: #selector(handleNewFile(_:)), keyEquivalent: "")
                item.target = self
                item.tag = idx
                item.image = templateIcon(for: template)
                submenu.addItem(item)
            }
            newFileRoot.submenu = submenu
            menu.addItem(newFileRoot)
        }

        // 2. 剪切与粘贴
        if config.features.cutPaste {
            if hasSelectedItems {
                let cutItem = NSMenuItem(title: "剪切", action: #selector(handleCut(_:)), keyEquivalent: "")
                cutItem.target = self
                cutItem.image = badgeIcon(key: "cut", symbol: "scissors", hex: 0xF25C54)
                menu.addItem(cutItem)
            }

            let pendingCut = ConfigStore.shared.loadCutPaths()
            if !pendingCut.isEmpty {
                let pasteItem = NSMenuItem(title: "粘贴到此处 (\(pendingCut.count)项)", action: #selector(handlePaste(_:)), keyEquivalent: "")
                pasteItem.target = self
                pasteItem.image = badgeIcon(key: "paste", symbol: "doc.on.clipboard.fill", hex: 0x10B981)
                menu.addItem(pasteItem)
            }
        }

        // 3. 发送到 / 复制到常用目录
        if config.features.sendCopyToFolder && hasSelectedItems && !config.favoriteDirectories.isEmpty {
            let sendRoot = NSMenuItem(title: "发送到", action: nil, keyEquivalent: "")
            sendRoot.image = badgeIcon(key: "send", symbol: "paperplane.fill", hex: 0x0EA5E9)
            let sendSub = NSMenu(title: "发送到")
            for (idx, dir) in config.favoriteDirectories.enumerated() {
                let item = NSMenuItem(title: dir.name, action: #selector(handleMoveToFavorite(_:)), keyEquivalent: "")
                item.target = self
                item.tag = idx
                item.image = badgeIcon(key: "fav_folder_blue", symbol: "folder.fill", hex: 0x3B82F6)
                sendSub.addItem(item)
            }
            sendRoot.submenu = sendSub
            menu.addItem(sendRoot)

            let copyRoot = NSMenuItem(title: "复制到", action: nil, keyEquivalent: "")
            copyRoot.image = badgeIcon(key: "copy", symbol: "doc.on.doc.fill", hex: 0x14B8A6)
            let copySub = NSMenu(title: "复制到")
            for (idx, dir) in config.favoriteDirectories.enumerated() {
                let item = NSMenuItem(title: dir.name, action: #selector(handleCopyToFavorite(_:)), keyEquivalent: "")
                item.target = self
                item.tag = idx
                item.image = badgeIcon(key: "fav_folder_teal", symbol: "folder.fill", hex: 0x14B8A6)
                copySub.addItem(item)
            }
            copyRoot.submenu = copySub
            menu.addItem(copyRoot)
        }

        // 4. 常用目录直达
        if config.features.favoriteJump && !config.favoriteDirectories.isEmpty {
            let jumpRoot = NSMenuItem(title: "常用目录", action: nil, keyEquivalent: "")
            jumpRoot.image = badgeIcon(key: "jump", symbol: "folder.fill", hex: 0xF59E0B)
            let jumpSub = NSMenu(title: "常用目录")
            for (idx, dir) in config.favoriteDirectories.enumerated() {
                let item = NSMenuItem(title: dir.name, action: #selector(handleJumpFavorite(_:)), keyEquivalent: "")
                item.target = self
                item.tag = idx
                item.image = badgeIcon(key: "fav_folder_amber", symbol: "folder.fill", hex: 0xF59E0B)
                jumpSub.addItem(item)
            }
            jumpRoot.submenu = jumpSub
            menu.addItem(jumpRoot)
        }

        // 5. 快捷打开工具（使用真实 App 彩色图标）
        if config.features.quickOpen && !cachedInstalledTools.isEmpty {
            let openRoot = NSMenuItem(title: "快捷打开", action: nil, keyEquivalent: "")
            openRoot.image = badgeIcon(key: "quickOpen", symbol: "terminal.fill", hex: 0x7C3AED)

            let submenu = NSMenu(title: "快捷打开")
            for (idx, tool) in cachedInstalledTools.enumerated() {
                let item = NSMenuItem(title: "用 \(tool.name) 打开", action: #selector(handleQuickOpen(_:)), keyEquivalent: "")
                item.target = self
                item.tag = idx
                item.image = appIcon(forPath: tool.appPath, fallbackSymbol: tool.iconSymbol)
                submenu.addItem(item)
            }
            openRoot.submenu = submenu
            menu.addItem(openRoot)
        }

        // 6. 复制绝对路径 / 文件名
        if config.features.copyPath {
            let item = NSMenuItem(title: "复制绝对路径", action: #selector(handleCopyPath(_:)), keyEquivalent: "")
            item.target = self
            item.image = badgeIcon(key: "copyPath", symbol: "link", hex: 0x6366F1)
            menu.addItem(item)
        }

        if config.features.copyFileName {
            let item = NSMenuItem(title: "拷贝文件名", action: #selector(handleCopyFileName(_:)), keyEquivalent: "")
            item.target = self
            item.image = badgeIcon(key: "copyName", symbol: "textformat", hex: 0xEC4899)
            menu.addItem(item)
        }

        // 7. 批量重命名（选中文件/文件夹时直接显示）
        if config.features.batchRename && hasSelectedItems {
            let renameItem = NSMenuItem(title: "批量重命名...", action: #selector(handleOpenBatchRename(_:)), keyEquivalent: "")
            renameItem.target = self
            renameItem.image = badgeIcon(key: "batchRename", symbol: "rectangle.and.pencil.and.ellipsis", hex: 0x0EA5E9)
            menu.addItem(renameItem)
        }

        // 8. 格式转换（图片 / PDF / Word 文档，支持自定义 DPI 与清晰度）
        if config.features.imageConvert && selectedURLs.contains(where: { FormatConverter.isConvertible($0) }) {
            let convRoot = NSMenuItem(title: "格式转换", action: nil, keyEquivalent: "")
            convRoot.image = badgeIcon(key: "fmtConvert", symbol: "wand.and.stars", hex: 0x06B6D4)

            let convSub = NSMenu(title: "格式转换")

            let customItem = NSMenuItem(title: "自定义转换 (选择 DPI / 清晰度)...", action: #selector(handleOpenConvertPanel(_:)), keyEquivalent: "")
            customItem.target = self
            customItem.image = badgeIcon(key: "fmtCustom", symbol: "slider.horizontal.3", hex: 0x8B5CF6)
            convSub.addItem(customItem)

            if config.features.imageCompress && selectedURLs.contains(where: { FileActions.isImageFile($0) }) {
                let compressItem = NSMenuItem(title: "图片一键瘦身 (压小体积)...", action: #selector(handleOpenImageCompress(_:)), keyEquivalent: "")
                compressItem.target = self
                compressItem.image = badgeIcon(key: "imgCompress", symbol: "arrow.down.right.and.arrow.up.left", hex: 0x10B981)
                convSub.addItem(compressItem)
            }

            if config.features.imageOcr && selectedURLs.contains(where: { FileActions.isImageFile($0) }) {
                let ocrItem = NSMenuItem(title: "识别图片文字 (离线 OCR)...", action: #selector(handleOpenOcr(_:)), keyEquivalent: "")
                ocrItem.target = self
                ocrItem.image = badgeIcon(key: "imgOcr", symbol: "text.viewfinder", hex: 0x2563EB)
                convSub.addItem(ocrItem)
            }

            convSub.addItem(.separator())

            let quickFormats: [(String, TargetConvertFormat, UInt32)] = [
                ("一键转为 PDF (Word/图片均支持)", .pdf, 0xEF4444),
                ("一键转为 Word (.docx)", .docx, 0x2B579A),
                ("一键转为 PNG (300 DPI)", .png, 0x3B82F6),
                ("一键转为 TIFF (300 DPI · LZW)", .tiff, 0x10B981),
                ("一键转为 JPG (95% 高清)", .jpg, 0xF59E0B),
                ("一键转为 HEIC", .heic, 0x06B6D4),
                ("一键转为 macOS 图标 (ICNS)", .icns, 0x6366F1),
            ]
            for (idx, entry) in quickFormats.enumerated() {
                let item = NSMenuItem(title: entry.0, action: #selector(handleConvertImage(_:)), keyEquivalent: "")
                item.target = self
                item.tag = idx
                item.image = badgeIcon(key: "qfmt_\(entry.1.rawValue)", symbol: "arrow.triangle.2.circlepath", hex: entry.2)
                convSub.addItem(item)
            }

            convRoot.submenu = convSub
            menu.addItem(convRoot)
        }

        // 9. 干净压缩 ZIP（排除 .DS_Store 与 __MACOSX）
        if config.features.cleanZip && hasSelectedItems {
            let zipRoot = NSMenuItem(title: "干净压缩 ZIP", action: nil, keyEquivalent: "")
            zipRoot.image = badgeIcon(key: "cleanZip", symbol: "doc.zipper", hex: 0xF59E0B)

            let zipSub = NSMenu(title: "干净压缩 ZIP")
            let normalZip = NSMenuItem(title: "一键干净压缩（无 .DS_Store）", action: #selector(handleCleanZip(_:)), keyEquivalent: "")
            normalZip.target = self
            normalZip.image = badgeIcon(key: "zipNormal", symbol: "archivebox.fill", hex: 0xF59E0B)
            zipSub.addItem(normalZip)

            let encZip = NSMenuItem(title: "加密干净压缩（设密码）...", action: #selector(handleCleanZipEncrypted(_:)), keyEquivalent: "")
            encZip.target = self
            encZip.image = badgeIcon(key: "zipEnc", symbol: "lock.fill", hex: 0xEF4444)
            zipSub.addItem(encZip)

            zipRoot.submenu = zipSub
            menu.addItem(zipRoot)
        }

        // 10. 实用工具子菜单
        let toolsSubmenu = buildUtilitySubmenu(selectedURLs: selectedURLs)
        if !toolsSubmenu.items.isEmpty {
            let toolsRoot = NSMenuItem(title: "实用工具", action: nil, keyEquivalent: "")
            toolsRoot.image = badgeIcon(key: "utils", symbol: "wrench.and.screwdriver.fill", hex: 0xF97316)
            toolsRoot.submenu = toolsSubmenu
            menu.addItem(toolsRoot)
        }

        return menu.items.isEmpty ? nil : menu
    }

    private func buildUtilitySubmenu(selectedURLs: [URL]) -> NSMenu {
        let sub = NSMenu(title: "实用工具")
        let hasItems = !selectedURLs.isEmpty

        if config.features.folderIcon && selectedURLs.contains(where: { FileActions.isDirectory($0) }) {
            let iconRoot = NSMenuItem(title: "修改文件夹图标", action: nil, keyEquivalent: "")
            iconRoot.image = badgeIcon(key: "folderIcon", symbol: "paintbrush.fill", hex: 0xA855F7)
            let iconSub = NSMenu(title: "修改文件夹图标")
            for (idx, preset) in FolderIconPreset.presets.enumerated() {
                let item = NSMenuItem(title: preset.title, action: #selector(handleApplyFolderIcon(_:)), keyEquivalent: "")
                item.target = self
                item.tag = idx
                item.image = badgeIcon(key: "preset_\(preset.id)", symbol: preset.symbolName, color: preset.color)
                iconSub.addItem(item)
            }
            iconSub.addItem(.separator())
            let resetItem = NSMenuItem(title: "恢复默认图标", action: #selector(handleResetFolderIcon(_:)), keyEquivalent: "")
            resetItem.target = self
            resetItem.image = badgeIcon(key: "resetIcon", symbol: "arrow.uturn.backward", hex: 0x64748B)
            iconSub.addItem(resetItem)
            iconRoot.submenu = iconSub
            sub.addItem(iconRoot)
        }

        if config.features.diskSpaceInspect, currentTargetDirectory() != nil {
            let diskItem = NSMenuItem(title: "查看大文件排行 (空间透视)...", action: #selector(handleOpenDiskSpace(_:)), keyEquivalent: "")
            diskItem.target = self
            diskItem.image = badgeIcon(key: "diskSpace", symbol: "chart.bar.doc.horizontal", hex: 0x0EA5E9)
            sub.addItem(diskItem)
        }

        if config.features.fileHash, let first = selectedURLs.first, !FileActions.isDirectory(first) {
            let hashItem = NSMenuItem(title: "计算文件哈希值", action: #selector(handleFileHash(_:)), keyEquivalent: "")
            hashItem.target = self
            hashItem.image = badgeIcon(key: "hash", symbol: "number", hex: 0x10B981)
            sub.addItem(hashItem)
        }

        if config.features.toggleHidden && hasItems {
            let hideItem = NSMenuItem(title: "隐藏 / 显示文件", action: #selector(handleToggleHidden(_:)), keyEquivalent: "")
            hideItem.target = self
            hideItem.image = badgeIcon(key: "hidden", symbol: "eye.slash.fill", hex: 0x6366F1)
            sub.addItem(hideItem)
        }

        if config.features.permanentDelete && hasItems {
            if !sub.items.isEmpty { sub.addItem(.separator()) }
            let delItem = NSMenuItem(title: "彻底删除...", action: #selector(handlePermanentDelete(_:)), keyEquivalent: "")
            delItem.target = self
            delItem.image = badgeIcon(key: "delete", symbol: "trash.fill", hex: 0xEF4444)
            sub.addItem(delItem)
        }

        return sub
    }

    // MARK: - Colorful Menu Icon Rendering (Cached, Retina, Non-Template)
    private func templateIcon(for template: FileTemplate) -> NSImage {
        let ext = template.fileExtension.lowercased()
        let hex: UInt32
        switch ext {
        case "txt": hex = 0x64748B
        case "md", "markdown": hex = 0x8B5CF6
        case "json": hex = 0xF59E0B
        case "doc", "docx": hex = 0x2B579A
        case "xls", "xlsx": hex = 0x217346
        case "ppt", "pptx": hex = 0xD24726
        case "sh", "zsh": hex = 0x10B981
        case "py": hex = 0x3776AB
        default: hex = 0x06B6D4
        }
        return badgeIcon(key: "tpl_\(template.id)_\(ext)", symbol: template.iconSymbol, hex: hex)
    }

    private func appIcon(forPath path: String, fallbackSymbol: String) -> NSImage {
        let key = "app_\(path)"
        if let cached = iconCache[key] { return cached }

        let rawIcon = NSWorkspace.shared.icon(forFile: path)
        let targetSize = NSSize(width: 18, height: 18)
        let rendered = NSImage(size: targetSize, flipped: false) { rect in
            rawIcon.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0)
            return true
        }
        rendered.isTemplate = false
        iconCache[key] = rendered
        return rendered
    }

    private func badgeIcon(key: String, symbol: String, hex: UInt32) -> NSImage {
        let r = CGFloat((hex >> 16) & 0xFF) / 255.0
        let g = CGFloat((hex >> 8) & 0xFF) / 255.0
        let b = CGFloat(hex & 0xFF) / 255.0
        return badgeIcon(key: key, symbol: symbol, color: NSColor(srgbRed: r, green: g, blue: b, alpha: 1.0))
    }

    private func badgeIcon(key: String, symbol: String, color: NSColor) -> NSImage {
        if let cached = iconCache[key] { return cached }

        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let inset = rect.insetBy(dx: 0.5, dy: 0.5)
            let path = NSBezierPath(roundedRect: inset, xRadius: 4.5, yRadius: 4.5)
            let topColor = color.blended(withFraction: 0.18, of: .white) ?? color
            let bottomColor = color.blended(withFraction: 0.10, of: .black) ?? color
            NSGradient(starting: topColor, ending: bottomColor)?.draw(in: path, angle: -90)

            if let sf = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) {
                let symConfig = NSImage.SymbolConfiguration(pointSize: 10.5, weight: .semibold)
                    .applying(.init(paletteColors: [.white]))
                if let configured = sf.withSymbolConfiguration(symConfig) {
                    let s = configured.size
                    let drawRect = NSRect(
                        x: (rect.width - s.width) / 2.0,
                        y: (rect.height - s.height) / 2.0,
                        width: s.width,
                        height: s.height
                    )
                    configured.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
                }
            }
            return true
        }
        image.isTemplate = false
        iconCache[key] = image
        return image
    }

    // MARK: - Target Helpers
    private func currentTargetDirectory() -> URL? {
        let controller = FIFinderSyncController.default()
        if let target = controller.targetedURL() {
            return target
        }
        if let first = controller.selectedItemURLs()?.first {
            return FileActions.isDirectory(first) ? first : first.deletingLastPathComponent()
        }
        return nil
    }

    private func currentSelectedOrTargetURLs() -> [URL] {
        let controller = FIFinderSyncController.default()
        if let items = controller.selectedItemURLs(), !items.isEmpty {
            return items
        }
        if let target = controller.targetedURL() {
            return [target]
        }
        return []
    }

    // MARK: - Actions
    @objc private func handleNewFile(_ sender: NSMenuItem) {
        let idx = sender.tag
        guard idx >= 0, idx < cachedEnabledTemplates.count,
              let directory = currentTargetDirectory() else { return }
        let template = cachedEnabledTemplates[idx]
        ActionBridge.send(ActionRequest(kind: "newFile", directoryPath: directory.path, templateID: template.id))
    }

    @objc private func handleCut(_ sender: NSMenuItem) {
        let urls = FIFinderSyncController.default().selectedItemURLs() ?? []
        ActionBridge.send(ActionRequest(kind: "cut", targetPaths: urls.map(\.path)))
    }

    @objc private func handlePaste(_ sender: NSMenuItem) {
        guard let directory = currentTargetDirectory() else { return }
        ActionBridge.send(ActionRequest(kind: "paste", directoryPath: directory.path))
    }

    @objc private func handleMoveToFavorite(_ sender: NSMenuItem) {
        let idx = sender.tag
        guard idx >= 0, idx < config.favoriteDirectories.count else { return }
        let dir = config.favoriteDirectories[idx]
        let urls = FIFinderSyncController.default().selectedItemURLs() ?? []
        ActionBridge.send(ActionRequest(kind: "moveToFavorite", targetPaths: urls.map(\.path), favoritePath: dir.path))
    }

    @objc private func handleCopyToFavorite(_ sender: NSMenuItem) {
        let idx = sender.tag
        guard idx >= 0, idx < config.favoriteDirectories.count else { return }
        let dir = config.favoriteDirectories[idx]
        let urls = FIFinderSyncController.default().selectedItemURLs() ?? []
        ActionBridge.send(ActionRequest(kind: "copyToFavorite", targetPaths: urls.map(\.path), favoritePath: dir.path))
    }

    @objc private func handleJumpFavorite(_ sender: NSMenuItem) {
        let idx = sender.tag
        guard idx >= 0, idx < config.favoriteDirectories.count else { return }
        let dir = config.favoriteDirectories[idx]
        FileActions.openDirectoryInFinder(dir.path)
    }

    @objc private func handleCopyPath(_ sender: NSMenuItem) {
        let urls = currentSelectedOrTargetURLs()
        FileActions.copyPaths(urls)
        ActionBridge.send(ActionRequest(kind: "copyPath", targetPaths: urls.map(\.path)))
    }

    @objc private func handleCopyFileName(_ sender: NSMenuItem) {
        let urls = currentSelectedOrTargetURLs()
        FileActions.copyFileNames(urls)
        ActionBridge.send(ActionRequest(kind: "copyFileName", targetPaths: urls.map(\.path)))
    }

    @objc private func handleQuickOpen(_ sender: NSMenuItem) {
        let idx = sender.tag
        guard idx >= 0, idx < cachedInstalledTools.count else { return }
        let tool = cachedInstalledTools[idx]
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        ActionBridge.send(ActionRequest(
            kind: "quickOpen",
            directoryPath: currentTargetDirectory()?.path,
            targetPaths: selected.map(\.path),
            toolID: tool.id
        ))
    }

    @objc private func handleOpenBatchRename(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        guard !selected.isEmpty else { return }
        ActionBridge.send(ActionRequest(kind: "openBatchRenamePanel", targetPaths: selected.map(\.path)))
    }

    @objc private func handleOpenOcr(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        guard let firstImg = selected.first(where: { FileActions.isImageFile($0) }) else { return }
        ActionBridge.send(ActionRequest(kind: "openOcrPanel", targetPaths: [firstImg.path]))
    }

    @objc private func handleOpenDiskSpace(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        let targetDir: URL?
        if let first = selected.first, FileActions.isDirectory(first) {
            targetDir = first
        } else {
            targetDir = currentTargetDirectory()
        }
        guard let dir = targetDir else { return }
        ActionBridge.send(ActionRequest(kind: "openDiskSpacePanel", directoryPath: dir.path))
    }

    @objc private func handleOpenImageCompress(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        let images = selected.filter { FileActions.isImageFile($0) }
        guard !images.isEmpty else { return }
        ActionBridge.send(ActionRequest(kind: "openImageCompressPanel", targetPaths: images.map(\.path)))
    }

    @objc private func handleCleanZip(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        guard !selected.isEmpty else { return }
        ActionBridge.send(ActionRequest(kind: "cleanZip", targetPaths: selected.map(\.path)))
    }

    @objc private func handleCleanZipEncrypted(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        guard !selected.isEmpty else { return }
        ActionBridge.send(ActionRequest(kind: "cleanZipEncrypted", targetPaths: selected.map(\.path)))
    }

    @objc private func handleOpenConvertPanel(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        let convertible = selected.filter { FormatConverter.isConvertible($0) }
        guard !convertible.isEmpty else { return }
        ActionBridge.send(ActionRequest(kind: "openConvertPanel", targetPaths: convertible.map(\.path)))
    }

    @objc private func handleConvertImage(_ sender: NSMenuItem) {
        let quickOrder: [TargetConvertFormat] = [.pdf, .docx, .png, .tiff, .jpg, .heic, .icns]
        let idx = sender.tag
        guard idx >= 0, idx < quickOrder.count else { return }
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        let convertible = selected.filter { FormatConverter.isConvertible($0) }
        guard !convertible.isEmpty else { return }
        ActionBridge.send(ActionRequest(kind: "convertImage", targetPaths: convertible.map(\.path), imageFormat: quickOrder[idx].rawValue))
    }

    @objc private func handleApplyFolderIcon(_ sender: NSMenuItem) {
        let idx = sender.tag
        guard idx >= 0, idx < FolderIconPreset.presets.count else { return }
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        ActionBridge.send(ActionRequest(kind: "applyFolderIcon", targetPaths: selected.map(\.path), folderPresetID: FolderIconPreset.presets[idx].id))
    }

    @objc private func handleResetFolderIcon(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        ActionBridge.send(ActionRequest(kind: "resetFolderIcon", targetPaths: selected.map(\.path)))
    }

    @objc private func handleFileHash(_ sender: NSMenuItem) {
        guard let first = FIFinderSyncController.default().selectedItemURLs()?.first else { return }
        ActionBridge.send(ActionRequest(kind: "fileHash", targetPaths: [first.path]))
    }

    @objc private func handleToggleHidden(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        ActionBridge.send(ActionRequest(kind: "toggleHidden", targetPaths: selected.map(\.path)))
    }

    @objc private func handlePermanentDelete(_ sender: NSMenuItem) {
        let selected = FIFinderSyncController.default().selectedItemURLs() ?? []
        ActionBridge.send(ActionRequest(kind: "permanentDelete", targetPaths: selected.map(\.path)))
    }
}
