import AppKit
import SwiftUI

struct BatchRenameSheetView: View {
    @State private var currentURLs: [URL]
    let onClose: () -> Void

    @State private var options = BatchRenameOptions()
    @State private var lastMappings: [RenameMapping] = []
    @State private var statusMessage: String?
    @State private var isErrorMessage: Bool = false

    init(sourceURLs: [URL], onClose: @escaping () -> Void) {
        _currentURLs = State(initialValue: sourceURLs)
        self.onClose = onClose
    }

    private var previewItems: [RenamePreviewItem] {
        BatchRenamer.preview(urls: currentURLs, options: options)
    }

    private var hasConflicts: Bool {
        previewItems.contains { $0.error != nil }
    }

    private var changedCount: Int {
        previewItems.filter { $0.hasChanged }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            HStack(spacing: 12) {
                Image(systemName: "rectangle.and.pencil.and.ellipsis")
                    .font(.system(size: 24))
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("批量重命名")
                        .font(.headline)
                    Text("已选择 \(currentURLs.count) 个项目 · 待更改 \(changedCount) 项")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()

                Picker("排序", selection: $options.sortOrder) {
                    ForEach(BatchRenameSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 140)
            }

            // Mode Picker
            Picker("", selection: $options.mode) {
                ForEach(BatchRenameMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            // Mode-specific controls
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    switch options.mode {
                    case .numbering:
                        HStack(spacing: 12) {
                            Text("名称前缀：")
                                .frame(width: 72, alignment: .trailing)
                            TextField("例如 Figure_ 或 样本_", text: $options.basePattern)
                                .textFieldStyle(.roundedBorder)
                        }
                        HStack(spacing: 16) {
                            HStack(spacing: 6) {
                                Text("起始编号：")
                                Stepper(value: $options.startIndex, in: 0...99999) {
                                    Text("\(options.startIndex)")
                                        .monospacedDigit()
                                        .frame(minWidth: 32, alignment: .trailing)
                                }
                            }
                            HStack(spacing: 6) {
                                Text("补零位数：")
                                Picker("", selection: $options.zeroPadDigits) {
                                    Text("1 位 (1)").tag(1)
                                    Text("2 位 (01)").tag(2)
                                    Text("3 位 (001)").tag(3)
                                    Text("4 位 (0001)").tag(4)
                                }
                                .labelsHidden()
                                .frame(width: 105)
                            }
                            Toggle("加今日日期前缀", isOn: $options.insertDatePrefix)
                        }

                    case .replace:
                        HStack(spacing: 12) {
                            Text("查找内容：")
                                .frame(width: 72, alignment: .trailing)
                            TextField("输入要替换或删除的文字", text: $options.findText)
                                .textFieldStyle(.roundedBorder)
                        }
                        HStack(spacing: 12) {
                            Text("替换为：")
                                .frame(width: 72, alignment: .trailing)
                            TextField("留空表示删除", text: $options.replaceText)
                                .textFieldStyle(.roundedBorder)
                        }
                        HStack(spacing: 20) {
                            Toggle("区分大小写", isOn: $options.caseSensitive)
                            Toggle("启用正则表达式", isOn: $options.useRegex)
                        }

                    case .affix:
                        HStack(spacing: 12) {
                            Text("添加前缀：")
                                .frame(width: 72, alignment: .trailing)
                            TextField("加在文件名开头，如 2026_", text: $options.prefixText)
                                .textFieldStyle(.roundedBorder)
                        }
                        HStack(spacing: 12) {
                            Text("添加后缀：")
                                .frame(width: 72, alignment: .trailing)
                            TextField("加在扩展名之前，如 _final", text: $options.suffixText)
                                .textFieldStyle(.roundedBorder)
                        }

                    case .normalize:
                        HStack(spacing: 16) {
                            HStack(spacing: 6) {
                                Text("空格处理：")
                                Picker("", selection: $options.spaceReplace) {
                                    ForEach(BatchSpaceReplace.allCases) { item in
                                        Text(item.rawValue).tag(item)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 130)
                            }
                            HStack(spacing: 6) {
                                Text("大小写：")
                                Picker("", selection: $options.caseTransform) {
                                    ForEach(BatchCaseTransform.allCases) { item in
                                        Text(item.rawValue).tag(item)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: 120)
                            }
                            Toggle("清除首尾空格", isOn: $options.trimWhitespace)
                        }
                    }

                    Divider()

                    Toggle("同时修改文件扩展名（默认关闭以防误改格式）", isOn: $options.includeExtension)
                        .font(.caption)
                }
                .padding(8)
            }

            // Live Preview Table
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("实时预览（原名称 → 新名称）")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    if hasConflicts {
                        Label("存在重名或非法字符，请调整规则", systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundColor(.red)
                    }
                }

                List(previewItems) { item in
                    HStack(spacing: 8) {
                        Image(systemName: item.isDirectory ? "folder.fill" : "doc")
                            .foregroundColor(item.isDirectory ? .accentColor : .secondary)
                            .frame(width: 16)

                        Text(item.originalName)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        Image(systemName: "arrow.right")
                            .font(.caption2)
                            .foregroundColor(.secondary)

                        Text(item.proposedName)
                            .foregroundColor(item.error != nil ? .red : (item.hasChanged ? .primary : .secondary))
                            .fontWeight(item.hasChanged ? .medium : .regular)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        if let err = item.error {
                            Text(err)
                                .font(.caption2)
                                .foregroundColor(.red)
                        }
                    }
                    .padding(.vertical, 1)
                }
                .listStyle(.inset)
                .frame(minHeight: 170)
            }

            if let msg = statusMessage {
                FeedbackBanner(text: msg, kind: isErrorMessage ? .error : .success)
            }

            // Footer actions
            HStack {
                if !lastMappings.isEmpty {
                    Button("撤销上次重命名") {
                        performUndo()
                    }
                    .buttonStyle(TactilePillButtonStyle(isSelected: false))
                }

                Spacer()

                Button("关闭") {
                    onClose()
                }
                .keyboardShortcut(.cancelAction)

                Button("执行重命名 (\(changedCount))") {
                    performRename()
                }
                .buttonStyle(TactilePrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(hasConflicts || changedCount == 0)
            }
        }
        .padding(18)
        .frame(width: 660, height: 560)
    }

    private func performRename() {
        let items = previewItems
        let result = BatchRenamer.execute(items: items)
        if let err = result.error {
            statusMessage = err
            isErrorMessage = true
        } else {
            lastMappings = result.mappings
            // Update currentURLs so user sees the new names and can undo or continue
            let mapDict = Dictionary(uniqueKeysWithValues: result.mappings.map { ($0.fromURL.path, $0.toURL) })
            currentURLs = currentURLs.map { mapDict[$0.path] ?? $0 }
            statusMessage = "已成功重命名 \(result.mappings.count) 个项目（可点击左下角一键撤销）"
            isErrorMessage = false
            NSWorkspace.shared.activateFileViewerSelecting(currentURLs)
        }
    }

    private func performUndo() {
        let mappings = lastMappings
        if let err = BatchRenamer.undo(mappings: mappings) {
            statusMessage = err
            isErrorMessage = true
        } else {
            let reverseDict = Dictionary(uniqueKeysWithValues: mappings.map { ($0.toURL.path, $0.fromURL) })
            currentURLs = currentURLs.map { reverseDict[$0.path] ?? $0 }
            lastMappings = []
            statusMessage = "已撤销，全部恢复为原名称"
            isErrorMessage = false
            NSWorkspace.shared.activateFileViewerSelecting(currentURLs)
        }
    }
}
