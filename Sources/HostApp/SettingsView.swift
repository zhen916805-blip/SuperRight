import AppKit
import Combine
import SwiftUI

final class ConfigViewModel: ObservableObject {
    @Published var config: SuperRightConfig
    @Published var extensionStatusMessage: String = "正在检测访达扩展状态..."
    @Published var isExtensionEnabled: Bool = false

    init() {
        self.config = ConfigStore.shared.load()
        refreshExtensionStatus()
    }

    func save() {
        ConfigStore.shared.save(config)
    }

    func resetDefaults() {
        config = SuperRightConfig.defaultConfig()
        save()
    }

    func refreshExtensionStatus() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        task.arguments = ["-m", "-v", "-i", "com.superright.app.FinderSync"]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        do {
            try task.run()
            task.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let output = String(data: data, encoding: .utf8) ?? ""
            if output.contains("+") && output.contains("com.superright.app.FinderSync") {
                isExtensionEnabled = true
                extensionStatusMessage = "访达扩展已注册并启用"
            } else if output.contains("com.superright.app.FinderSync") {
                isExtensionEnabled = false
                extensionStatusMessage = "访达扩展已注册，但尚未在系统设置中勾选启用"
            } else {
                isExtensionEnabled = false
                extensionStatusMessage = "访达扩展尚未注册，请点击下方按钮注册并启用"
            }
        } catch {
            isExtensionEnabled = false
            extensionStatusMessage = "无法检测扩展状态：\(error.localizedDescription)"
        }
    }

    func enableFinderExtension() {
        if let appexURL = Bundle.main.builtInPlugInsURL?.appendingPathComponent("SuperRightFinderSync.appex"),
           FileManager.default.fileExists(atPath: appexURL.path) {
            runPluginkit(["-a", appexURL.path])
        }
        runPluginkit(["-e", "use", "-i", "com.superright.app.FinderSync"])
        refreshExtensionStatus()
    }

    func openSystemExtensionSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.ExtensionsPreferences") {
            NSWorkspace.shared.open(url)
        }
    }

    func addCustomTemplate() {
        let panel = NSOpenPanel()
        panel.title = "选择要作为右键新建模板的文件"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        if panel.runModal() == .OK, let url = panel.url {
            if let template = ConfigStore.shared.importCustomTemplate(from: url) {
                config.templates.append(template)
                save()
            }
        }
    }

    func removeTemplate(_ template: FileTemplate) {
        if let customPath = template.customTemplatePath {
            try? FileManager.default.removeItem(atPath: customPath)
        }
        config.templates.removeAll { $0.id == template.id }
        save()
    }

    func addFavoriteDirectory() {
        let panel = NSOpenPanel()
        panel.title = "选择常用目录"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        if panel.runModal() == .OK, let url = panel.url {
            if !config.favoriteDirectories.contains(where: { $0.path == url.path }) {
                let dir = FavoriteDirectory(name: url.lastPathComponent, path: url.path)
                config.favoriteDirectories.append(dir)
                save()
            }
        }
    }

    func removeFavoriteDirectory(_ dir: FavoriteDirectory) {
        config.favoriteDirectories.removeAll { $0.id == dir.id }
        save()
    }

    func addCustomTool() {
        let panel = NSOpenPanel()
        panel.title = "选择要添加到快捷打开的应用程序"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.allowedContentTypes = [.application]
        if panel.runModal() == .OK, let url = panel.url {
            let name = url.deletingPathExtension().lastPathComponent
            let tool = QuickOpenTool(
                name: name,
                appPath: url.path,
                iconSymbol: "app.badge",
                enabled: true,
                isTerminal: false
            )
            config.quickOpenTools.append(tool)
            save()
        }
    }

    func removeTool(_ tool: QuickOpenTool) {
        config.quickOpenTools.removeAll { $0.id == tool.id }
        save()
    }

    private func runPluginkit(_ args: [String]) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        task.arguments = args
        try? task.run()
        task.waitUntilExit()
    }
}

struct SettingsView: View {
    @StateObject private var vm = ConfigViewModel()

    var body: some View {
        TabView {
            generalTab
                .tabItem {
                    Label("常规", systemImage: "slider.horizontal.3")
                }

            templatesTab
                .tabItem {
                    Label("新建模板", systemImage: "doc.badge.plus")
                }

            favoritesTab
                .tabItem {
                    Label("常用目录", systemImage: "folder.badge.gearshape")
                }

            clipboardTab
                .tabItem {
                    Label("剪贴板", systemImage: "doc.on.clipboard")
                }

            toolsTab
                .tabItem {
                    Label("快捷打开", systemImage: "terminal")
                }

            aboutTab
                .tabItem {
                    Label("关于", systemImage: "info.circle")
                }
        }
        .padding(16)
        .frame(width: 660, height: 560)
    }

    private var generalTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            SurfaceCard("访达扩展状态") {
                HStack(spacing: 12) {
                    Image(systemName: vm.isExtensionEnabled ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .foregroundColor(vm.isExtensionEnabled ? .green : .orange)
                        .font(.title2)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(vm.extensionStatusMessage)
                            .font(.headline)
                        Text("扩展由访达按需加载，关闭此设置窗口后零后台轮询、极低内存占用。")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button("一键启用") {
                        vm.enableFinderExtension()
                    }
                    .buttonStyle(TactilePrimaryButtonStyle())

                    Button("系统设置") {
                        vm.openSystemExtensionSettings()
                    }
                    .buttonStyle(TactilePillButtonStyle())
                }
            }

            SurfaceCard("右键菜单功能开关") {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("右键新建文件（常用格式 + 自定义模板）", isOn: $vm.config.features.newFile)
                        Toggle("文件剪切与粘贴（补全 macOS 原生右键剪切）", isOn: $vm.config.features.cutPaste)
                        Toggle("发送到 / 复制到常用目录", isOn: $vm.config.features.sendCopyToFolder)
                        Toggle("常用目录一键直达", isOn: $vm.config.features.favoriteJump)
                        Divider()
                        Toggle("复制文件/文件夹绝对路径", isOn: $vm.config.features.copyPath)
                        Toggle("拷贝文件名称", isOn: $vm.config.features.copyFileName)
                        Toggle("快捷打开工具（终端、VS Code、Cursor 等）", isOn: $vm.config.features.quickOpen)
                        Divider()
                        Toggle("彻底删除（跳过废纸篓，带二次确认）", isOn: $vm.config.features.permanentDelete)
                        Toggle("隐藏 / 显示所选文件", isOn: $vm.config.features.toggleHidden)
                        Toggle("计算文件哈希值（MD5 / SHA1 / SHA256 / SHA512）", isOn: $vm.config.features.fileHash)
                        Toggle("批量重命名（统一编号 / 查找替换 / 前后缀 / 规范化 + 一键撤销）", isOn: $vm.config.features.batchRename)
                        Toggle("干净压缩 ZIP（自动排除 .DS_Store 与 __MACOSX，支持密码加密）", isOn: $vm.config.features.cleanZip)
                        Toggle("图片一键瘦身（按最大边长 + 质量批量压缩体积）", isOn: $vm.config.features.imageCompress)
                        Toggle("离线图片文字识别 OCR（本地提取中英文并自动复制）", isOn: $vm.config.features.imageOcr)
                        Toggle("文件夹大文件透视（一键排行 Top 15 最大文件/子目录）", isOn: $vm.config.features.diskSpaceInspect)
                        Toggle("格式转换（PNG / TIFF / JPG / PDF / Word，可选 DPI 与清晰度）", isOn: $vm.config.features.imageConvert)
                        Toggle("自定义文件夹图标", isOn: $vm.config.features.folderIcon)
                        Divider()
                        Toggle("剪贴板历史记录（顶部菜单栏快速回溯最近 50 条）", isOn: $vm.config.features.clipboardHistory)
                            .onChange(of: vm.config.features.clipboardHistory) { _, enabled in
                                ClipboardManager.shared.setEnabled(enabled)
                            }
                    }
                    .padding(8)
                }
                .onChange(of: vm.config.features) { _, _ in
                    vm.save()
                }
            }

            HStack {
                Text("配置文件：~/Library/Application Support/SuperRight/config.json")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
                Button("恢复默认设置") {
                    vm.resetDefaults()
                }
            }
        }
    }

    private var templatesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("勾选要在“新建文件”子菜单中显示的格式，或导入自定义模板。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Button("添加自定义模板...") {
                    vm.addCustomTemplate()
                }
            }

            List {
                ForEach($vm.config.templates) { $template in
                    HStack {
                        Toggle("", isOn: $template.enabled)
                            .labelsHidden()
                            .onChange(of: template.enabled) { _, _ in vm.save() }
                        Image(systemName: template.iconSymbol)
                            .frame(width: 20)
                            .foregroundColor(.accentColor)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(template.name)
                            Text(".\(template.fileExtension)\(template.customTemplatePath != nil ? " · 自定义模板" : "")")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        if template.customTemplatePath != nil {
                            Button(role: .destructive) {
                                vm.removeTemplate(template)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
            .listStyle(.inset)
        }
    }

    private var favoritesTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("用于右键「发送到目录」「复制到目录」及「常用目录直达」。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Button("添加常用目录...") {
                    vm.addFavoriteDirectory()
                }
            }

            List {
                ForEach(vm.config.favoriteDirectories) { dir in
                    HStack {
                        Image(systemName: "folder.fill")
                            .foregroundColor(.accentColor)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(dir.name)
                            Text(dir.path)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            vm.removeFavoriteDirectory(dir)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 2)
                }
            }
            .listStyle(.inset)
        }
    }

    private var clipboardTab: some View {
        ClipboardHistoryView()
    }

    private var toolsTab: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("自动检测已安装的终端与代码编辑器，右键菜单仅显示已启用且已安装的应用。")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Button("添加应用...") {
                    vm.addCustomTool()
                }
            }

            List {
                ForEach($vm.config.quickOpenTools) { $tool in
                    HStack {
                        Toggle("", isOn: $tool.enabled)
                            .labelsHidden()
                            .onChange(of: tool.enabled) { _, _ in vm.save() }
                        Image(systemName: tool.iconSymbol)
                            .frame(width: 20)
                            .foregroundColor(tool.isInstalled ? .accentColor : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(tool.name)
                                Text(tool.isInstalled ? "已安装" : "未安装")
                                    .font(.caption2)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1)
                                    .background(tool.isInstalled ? Color.green.opacity(0.15) : Color.gray.opacity(0.15))
                                    .foregroundColor(tool.isInstalled ? .green : .secondary)
                                    .cornerRadius(4)
                            }
                            Text(tool.appPath)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            vm.removeTool(tool)
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(.vertical, 2)
                }
            }
            .listStyle(.inset)
        }
    }

    private var aboutTab: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Image(nsImage: NSApp.applicationIconImage)
                    .resizable()
                    .frame(width: 64, height: 64)
                VStack(alignment: .leading, spacing: 4) {
                    Text("SuperRight")
                        .font(.title2.bold())
                    Text("版本 1.6.0 · 极简轻量化 macOS 访达右键增强工具")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
            }

            Divider()

            Text("已内置功能")
                .font(.headline)
            VStack(alignment: .leading, spacing: 6) {
                Text("• 右键新建文件（常见格式 + 自定义模板）、拷贝路径/文件名、快捷打开终端与编辑器")
                Text("• 文件剪切与粘贴、发送到/复制到常用目录、常用目录一键直达")
                Text("• 彻底删除、隐藏/显示文件、文件哈希值计算（MD5/SHA1/SHA256/SHA512）")
                Text("• 图片格式转换（PNG/JPG/HEIC/TIFF/ICNS）、自定义文件夹图标")
                Text("• 剪贴板历史记录（轻量自动记录最近 50 条文本、支持搜索/置顶收藏/菜单栏一键回溯）")
                Text("• 批量重命名（4 种模式、实时预览、重名冲突拦截与一键撤销）")
                Text("• 干净压缩 ZIP（排除 Mac 垃圾文件 + 可选密码加密）与图片一键瘦身")
                Text("• 离线图片文字识别 OCR（Apple Vision）与文件夹大文件空间透视")
            }
            .font(.subheadline)
            .foregroundColor(.secondary)

            Spacer()
        }
        .padding(8)
    }
}
