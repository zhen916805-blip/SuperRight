import SwiftUI

struct ClipboardHistoryView: View {
    @ObservedObject private var manager = ClipboardManager.shared
    @State private var searchText = ""
    @State private var copiedID: String?

    private var filteredEntries: [ClipboardEntry] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return manager.entries }
        return manager.entries.filter { $0.content.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                TextField("搜索剪贴板历史...", text: $searchText)
                    .textFieldStyle(.roundedBorder)

                Button("清空未置顶") {
                    manager.clearUnpinned()
                }
                .disabled(manager.entries.allSatisfy(\.isPinned))
            }

            if filteredEntries.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 32))
                        .foregroundColor(.secondary)
                    Text(manager.entries.isEmpty ? "暂无剪贴板记录，复制任意文字后会自动出现在这里" : "没有找到匹配的剪贴板记录")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity)
            } else {
                List {
                    ForEach(filteredEntries) { entry in
                        HStack(spacing: 10) {
                            Button {
                                manager.togglePin(entry)
                            } label: {
                                Image(systemName: entry.isPinned ? "pin.fill" : "pin")
                                    .foregroundColor(entry.isPinned ? .orange : .secondary)
                            }
                            .buttonStyle(.borderless)
                            .help(entry.isPinned ? "取消置顶" : "置顶收藏")

                            VStack(alignment: .leading, spacing: 2) {
                                Text(entry.previewText)
                                    .lineLimit(2)
                                Text(entry.formattedTime)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }

                            Spacer()

                            Button {
                                manager.copyToPasteboard(entry)
                                withAnimation(.easeOut(duration: 0.16)) {
                                    copiedID = entry.id
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                                    if copiedID == entry.id {
                                        withAnimation(.easeOut(duration: 0.16)) {
                                            copiedID = nil
                                        }
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: copiedID == entry.id ? "checkmark" : "doc.on.doc")
                                        .font(.caption2.weight(.semibold))
                                    Text(copiedID == entry.id ? "已复制" : "复制")
                                }
                            }
                            .buttonStyle(TactilePillButtonStyle(
                                isSelected: copiedID == entry.id,
                                accent: .green
                            ))

                            Button(role: .destructive) {
                                manager.remove(entry)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .buttonStyle(.borderless)
                        }
                        .padding(.vertical, 3)
                    }
                }
                .listStyle(.inset)
            }

            HStack {
                Text("共 \(manager.entries.count) 条记录 · 也可直接点击顶部菜单栏图标快速选用最近 10 条")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Spacer()
            }
        }
    }
}
