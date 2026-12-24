import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var settingsWindow: NSWindow?
    private var convertWindow: NSWindow?
    private var renameWindow: NSWindow?
    private var compressWindow: NSWindow?
    private var ocrWindow: NSWindow?
    private var diskSpaceWindow: NSWindow?
    private var launchedViaURL = false

    func application(_ application: NSApplication, open urls: [URL]) {
        launchedViaURL = true
        for url in urls {
            ActionBridge.handle(url: url)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        _ = ClipboardManager.shared
        ActionBridge.onOpenConvertPanel = { [weak self] urls in
            self?.openConvertWindow(for: urls)
        }
        ActionBridge.onOpenBatchRenamePanel = { [weak self] urls in
            self?.openBatchRenameWindow(for: urls)
        }
        ActionBridge.onOpenImageCompressPanel = { [weak self] urls in
            self?.openImageCompressWindow(for: urls)
        }
        ActionBridge.onOpenOcrPanel = { [weak self] url in
            self?.openOcrWindow(for: url)
        }
        ActionBridge.onOpenDiskSpacePanel = { [weak self] url in
            self?.openDiskSpaceWindow(for: url)
        }
        setupStatusBar()

        // 仅首次启动（尚无配置文件）时自动弹出设置窗口；平时静默驻留菜单栏，不加载 SwiftUI 窗口以省内存
        let isSilentLaunch = CommandLine.arguments.contains("--silent")
        if !isSilentLaunch {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self = self, !self.launchedViaURL else { return }
                self.openSettingsWindow()
            }
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettingsWindow()
        return true
    }

    func windowWillClose(_ notification: Notification) {
        if let closed = notification.object as? NSWindow {
            if closed === settingsWindow {
                settingsWindow?.contentViewController = nil
                settingsWindow = nil
            } else if closed === convertWindow {
                convertWindow?.contentViewController = nil
                convertWindow = nil
            } else if closed === renameWindow {
                renameWindow?.contentViewController = nil
                renameWindow = nil
            } else if closed === compressWindow {
                compressWindow?.contentViewController = nil
                compressWindow = nil
            } else if closed === ocrWindow {
                ocrWindow?.contentViewController = nil
                ocrWindow = nil
            } else if closed === diskSpaceWindow {
                diskSpaceWindow?.contentViewController = nil
                diskSpaceWindow = nil
            }
        }
    }

    func openConvertWindow(for urls: [URL]) {
        guard !urls.isEmpty else { return }
        if let existing = convertWindow {
            existing.contentViewController = nil
            existing.close()
            convertWindow = nil
        }

        let view = ConvertSheetView(sourceURLs: urls) { [weak self] in
            self?.convertWindow?.close()
        }
        let hostingController = NSHostingController(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 470, height: 430),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "SuperRight · 格式转换"
        window.contentViewController = hostingController
        window.delegate = self
        window.center()
        window.isReleasedWhenClosed = false
        convertWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func openBatchRenameWindow(for urls: [URL]) {
        guard !urls.isEmpty else { return }
        if let existing = renameWindow {
            existing.contentViewController = nil
            existing.close()
            renameWindow = nil
        }

        let view = BatchRenameSheetView(sourceURLs: urls) { [weak self] in
            self?.renameWindow?.close()
        }
        let hostingController = NSHostingController(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 660, height: 560),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "SuperRight · 批量重命名"
        window.contentViewController = hostingController
        window.delegate = self
        window.center()
        window.isReleasedWhenClosed = false
        renameWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func openImageCompressWindow(for urls: [URL]) {
        guard !urls.isEmpty else { return }
        if let existing = compressWindow {
            existing.contentViewController = nil
            existing.close()
            compressWindow = nil
        }

        let view = ImageCompressSheetView(sourceURLs: urls) { [weak self] in
            self?.compressWindow?.close()
        }
        let hostingController = NSHostingController(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 480, height: 370),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window.title = "SuperRight · 图片一键瘦身"
        window.contentViewController = hostingController
        window.delegate = self
        window.center()
        window.isReleasedWhenClosed = false
        compressWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func openOcrWindow(for imageURL: URL) {
        if let existing = ocrWindow {
            existing.contentViewController = nil
            existing.close()
            ocrWindow = nil
        }

        let view = OcrResultSheetView(imageURL: imageURL) { [weak self] in
            self?.ocrWindow?.close()
        }
        let hostingController = NSHostingController(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 540, height: 400),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "SuperRight · 离线文字识别 (OCR)"
        window.contentViewController = hostingController
        window.delegate = self
        window.center()
        window.isReleasedWhenClosed = false
        ocrWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func openDiskSpaceWindow(for folderURL: URL) {
        if let existing = diskSpaceWindow {
            existing.contentViewController = nil
            existing.close()
            diskSpaceWindow = nil
        }

        let view = DiskSpaceSheetView(folderURL: folderURL) { [weak self] in
            self?.diskSpaceWindow?.close()
        }
        let hostingController = NSHostingController(rootView: view)
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 600, height: 480),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "SuperRight · 文件夹大文件透视"
        window.contentViewController = hostingController
        window.delegate = self
        window.center()
        window.isReleasedWhenClosed = false
        diskSpaceWindow = window

        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "computermouse.fill", accessibilityDescription: "SuperRight")
            button.image?.isTemplate = true
        }

        let menu = NSMenu()
        menu.delegate = self
        item.menu = menu
        statusItem = item
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()

        let clipboard = ClipboardManager.shared
        if clipboard.isEnabled {
            let header = NSMenuItem(title: "最近剪贴板历史", action: nil, keyEquivalent: "")
            header.isEnabled = false
            menu.addItem(header)

            let recent = Array(clipboard.entries.prefix(10))
            if recent.isEmpty {
                let empty = NSMenuItem(title: "  (暂无记录)", action: nil, keyEquivalent: "")
                empty.isEnabled = false
                menu.addItem(empty)
            } else {
                for (idx, entry) in recent.enumerated() {
                    let prefix = entry.isPinned ? "📌 " : ""
                    let item = NSMenuItem(title: "\(prefix)\(entry.previewText)", action: #selector(selectClipboardItem(_:)), keyEquivalent: "")
                    item.target = self
                    item.tag = idx
                    menu.addItem(item)
                }
            }

            if !clipboard.entries.isEmpty {
                let clearItem = NSMenuItem(title: "清空未置顶剪贴板", action: #selector(clearClipboard), keyEquivalent: "")
                clearItem.target = self
                menu.addItem(clearItem)
            }
            menu.addItem(.separator())
        }

        let settingsItem = NSMenuItem(title: "打开 SuperRight 设置...", action: #selector(openSettingsWindow), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let extItem = NSMenuItem(title: "在系统设置中管理访达扩展...", action: #selector(openExtensionSettings), keyEquivalent: "")
        extItem.target = self
        menu.addItem(extItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 SuperRight", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func selectClipboardItem(_ sender: NSMenuItem) {
        let entries = ClipboardManager.shared.entries
        guard sender.tag >= 0, sender.tag < entries.count else { return }
        ClipboardManager.shared.copyToPasteboard(entries[sender.tag])
    }

    @objc private func clearClipboard() {
        ClipboardManager.shared.clearUnpinned()
    }

    @objc func openSettingsWindow() {
        if settingsWindow == nil {
            let hostingController = NSHostingController(rootView: SettingsView())
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 680, height: 560),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "SuperRight"
            window.contentViewController = hostingController
            window.delegate = self
            window.center()
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }

        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func openExtensionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
