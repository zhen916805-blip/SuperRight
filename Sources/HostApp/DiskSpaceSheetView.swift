import AppKit
import SwiftUI

struct DiskSpaceSheetView: View {
    let folderURL: URL
    let onClose: () -> Void

    @State private var report: DiskScanReport?
    @State private var isScanning: Bool = true
    @State private var selectedTab: Int = 0 // 0 = Top Files, 1 = Top Subfolders
    @State private var cancelled: Bool = false

    private var activeItems: [DiskEntryItem] {
        guard let r = report else { return [] }
        return selectedTab == 0 ? r.topFiles : r.topSubfolders
    }

    private var maxItemSize: Int64 {
        max(1, activeItems.first?.sizeBytes ?? 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "chart.bar.doc.horizontal")
                    .font(.system(size: 24))
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text("文件夹大文件透视")
                        .font(.headline)
                    Text(folderURL.path)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
                if let r = report {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(formatBytes(r.totalBytes))
                            .font(.headline.monospacedDigit())
                            .foregroundColor(.accentColor)
                        Text("共 \(r.totalFileCount) 个文件")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                }
            }

            Picker("", selection: $selectedTab) {
                Text("最大文件 Top 15").tag(0)
                Text("最大子文件夹 Top 15").tag(1)
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            if isScanning {
                VStack(spacing: 10) {
                    Spacer()
                    ProgressView()
                    Text("正在快速统计空间占用...")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, minHeight: 280)
            } else if activeItems.isEmpty {
                VStack {
                    Spacer()
                    Text(selectedTab == 0 ? "该目录中没有文件" : "该目录中没有子文件夹")
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, minHeight: 280)
            } else {
                List(activeItems) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
                            .foregroundColor(item.isDirectory ? .orange : .accentColor)
                            .frame(width: 18)

                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(item.name)
                                    .font(.subheadline.weight(.medium))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Text(formatBytes(item.sizeBytes))
                                    .font(.subheadline.weight(.semibold).monospacedDigit())
                                    .foregroundColor(.primary)
                            }

                            GeometryReader { geo in
                                let ratio = min(1.0, Double(item.sizeBytes) / Double(maxItemSize))
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(Color.primary.opacity(0.07))
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(item.isDirectory ? Color.orange.opacity(0.75) : Color.accentColor.opacity(0.8))
                                        .frame(width: max(4, geo.size.width * ratio))
                                }
                            }
                            .frame(height: 5)

                            if item.relativePath != item.name {
                                Text(item.relativePath)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }

                        Button("定位") {
                            NSWorkspace.shared.activateFileViewerSelecting([item.url])
                        }
                        .buttonStyle(TactilePillButtonStyle())
                    }
                    .padding(.vertical, 3)
                }
                .listStyle(.inset)
                .frame(minHeight: 280)
            }

            HStack {
                Text("仅按需扫描，关闭窗口立即释放内存")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
                Button("关闭") {
                    cancelled = true
                    onClose()
                }
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(width: 600, height: 480)
        .onAppear { startScan() }
        .onDisappear { cancelled = true }
    }

    private func startScan() {
        isScanning = true
        let target = folderURL
        DispatchQueue.global(qos: .userInitiated).async {
            let result = OcrAndDiskTools.scanFolder(target, topLimit: 15, isCancelled: { cancelled })
            DispatchQueue.main.async {
                if !cancelled {
                    report = result
                    isScanning = false
                }
            }
        }
    }

    private func formatBytes(_ bytes: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }
}
