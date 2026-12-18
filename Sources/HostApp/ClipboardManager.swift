import AppKit
import Combine
import Foundation

struct ClipboardEntry: Codable, Identifiable, Equatable {
    let id: String
    let content: String
    let timestamp: TimeInterval
    var isPinned: Bool

    init(id: String = UUID().uuidString, content: String, timestamp: TimeInterval = Date().timeIntervalSince1970, isPinned: Bool = false) {
        self.id = id
        self.content = content
        self.timestamp = timestamp
        self.isPinned = isPinned
    }

    var previewText: String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ↵ ")
            .replacingOccurrences(of: "\t", with: " ")
        if trimmed.count > 60 {
            return String(trimmed.prefix(60)) + "…"
        }
        return trimmed
    }

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "MM-dd HH:mm"
        return f
    }()

    var formattedTime: String {
        Self.timeFormatter.string(from: Date(timeIntervalSince1970: timestamp))
    }
}

final class ClipboardManager: ObservableObject {
    static let shared = ClipboardManager()

    @Published private(set) var entries: [ClipboardEntry] = []
    @Published var isEnabled: Bool = true

    private let maxEntries = 50
    private let maxTextLength = 100_000
    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var isInternalCopy = false

    private var historyFileURL: URL {
        ConfigStore.shared.appSupportDirectory.appendingPathComponent("clipboard_history.json")
    }

    private init() {
        isEnabled = ConfigStore.shared.load().features.clipboardHistory
        loadHistory()
        if isEnabled {
            startMonitoring()
        }
    }

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        if enabled {
            startMonitoring()
        } else {
            stopMonitoring()
        }
    }

    func startMonitoring() {
        guard timer == nil else { return }
        lastChangeCount = NSPasteboard.general.changeCount
        let t = Timer(timeInterval: 0.8, repeats: true) { [weak self] _ in
            self?.pollPasteboard()
        }
        t.tolerance = 0.4
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stopMonitoring() {
        timer?.invalidate()
        timer = nil
    }

    private func pollPasteboard() {
        let currentCount = NSPasteboard.general.changeCount
        guard currentCount != lastChangeCount else { return }
        lastChangeCount = currentCount

        if isInternalCopy {
            isInternalCopy = false
            return
        }

        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, text.count <= maxTextLength else { return }

        addEntry(text)
    }

    private func addEntry(_ text: String) {
        var wasPinned = false
        if let existingIndex = entries.firstIndex(where: { $0.content == text }) {
            wasPinned = entries[existingIndex].isPinned
            entries.remove(at: existingIndex)
        }

        let newEntry = ClipboardEntry(content: text, isPinned: wasPinned)
        entries.insert(newEntry, at: 0)
        sortAndTrim()
        saveHistory()
    }

    func copyToPasteboard(_ entry: ClipboardEntry) {
        isInternalCopy = true
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(entry.content, forType: .string)
        lastChangeCount = pb.changeCount

        if let idx = entries.firstIndex(where: { $0.id == entry.id }) {
            let updated = ClipboardEntry(id: entry.id, content: entry.content, isPinned: entry.isPinned)
            entries.remove(at: idx)
            entries.insert(updated, at: 0)
            sortAndTrim()
            saveHistory()
        }
    }

    func togglePin(_ entry: ClipboardEntry) {
        guard let idx = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[idx].isPinned.toggle()
        sortAndTrim()
        saveHistory()
    }

    func remove(_ entry: ClipboardEntry) {
        entries.removeAll { $0.id == entry.id }
        saveHistory()
    }

    func clearUnpinned() {
        entries.removeAll { !$0.isPinned }
        saveHistory()
    }

    private func sortAndTrim() {
        let pinned = entries.filter(\.isPinned)
        let unpinned = entries.filter { !$0.isPinned }
        let trimmedUnpinned = Array(unpinned.prefix(max(0, maxEntries - pinned.count)))
        entries = pinned + trimmedUnpinned
    }

    private func loadHistory() {
        guard let data = try? Data(contentsOf: historyFileURL),
              let decoded = try? JSONDecoder().decode([ClipboardEntry].self, from: data) else {
            entries = []
            return
        }
        entries = decoded
    }

    private func saveHistory() {
        guard let data = try? JSONEncoder().encode(entries) else { return }
        try? data.write(to: historyFileURL, options: .atomic)
    }
}
