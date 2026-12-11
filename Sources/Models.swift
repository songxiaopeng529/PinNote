import Foundation
import SwiftUI

enum NoteCategory: String, Codable, CaseIterable, Identifiable {
    case slate = "默认"
    case blue = "代码/配置"
    case green = "账号/地址"
    case amber = "常用语"
    case purple = "重要"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .slate: return Color(nsColor: .systemGray)
        case .blue: return Color(red: 0.22, green: 0.52, blue: 0.98)
        case .green: return Color(red: 0.16, green: 0.74, blue: 0.49)
        case .amber: return Color(red: 0.96, green: 0.62, blue: 0.12)
        case .purple: return Color(red: 0.62, green: 0.38, blue: 0.96)
        }
    }
}

struct NoteItem: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var content: String
    var category: NoteCategory
    var isPinned: Bool
    var createdAt: Date
    var updatedAt: Date
    var useCount: Int

    init(
        id: UUID = UUID(),
        title: String = "",
        content: String,
        category: NoteCategory = .slate,
        isPinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        useCount: Int = 0
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.category = category
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.useCount = useCount
    }

    var displayTitle: String {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty {
            return trimmedTitle
        }
        let firstLine = content
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .newlines)
            .first ?? "空便签"
        return firstLine.isEmpty ? "空便签" : firstLine
    }

    var previewSubtitle: String {
        let cleaned = content
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ↵ ")
        return cleaned
    }
}

@MainActor
final class NoteStore: ObservableObject {
    @Published var notes: [NoteItem] = []
    @Published var selectedNoteID: UUID?
    @Published var searchQuery: String = ""
    @Published var filterCategory: NoteCategory? = nil
    @Published var onlyPinned: Bool = false

    let storageURL: URL

    init() {
        let fm = FileManager.default
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("PinNote", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.storageURL = dir.appendingPathComponent("notes.json")
        load()
    }

    var filteredNotes: [NoteItem] {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = notes.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned {
                return lhs.isPinned && !rhs.isPinned
            }
            return lhs.updatedAt > rhs.updatedAt
        }

        return base.filter { item in
            if onlyPinned && !item.isPinned { return false }
            if let cat = filterCategory, item.category != cat { return false }
            if query.isEmpty { return true }
            return item.title.lowercased().contains(query)
                || item.content.lowercased().contains(query)
                || item.category.rawValue.lowercased().contains(query)
        }
    }

    func ensureValidSelection() {
        let list = filteredNotes
        if let current = selectedNoteID, list.contains(where: { $0.id == current }) {
            return
        }
        selectedNoteID = list.first?.id
    }

    @discardableResult
    func addCapturedText(_ rawText: String) -> (item: NoteItem, isDuplicate: Bool) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existingIndex = notes.firstIndex(where: { $0.content.trimmingCharacters(in: .whitespacesAndNewlines) == text }) {
            notes[existingIndex].updatedAt = Date()
            let item = notes[existingIndex]
            selectedNoteID = item.id
            save()
            return (item, true)
        }

        let newItem = NoteItem(content: text)
        notes.insert(newItem, at: 0)
        selectedNoteID = newItem.id
        save()
        return (newItem, false)
    }

    @discardableResult
    func createBlankNote() -> NoteItem {
        let newItem = NoteItem(
            title: "新便签",
            content: "",
            category: filterCategory ?? .slate,
            isPinned: onlyPinned
        )
        notes.insert(newItem, at: 0)
        searchQuery = ""
        selectedNoteID = newItem.id
        save()
        return newItem
    }

    func updateNote(_ updated: NoteItem) {
        guard let idx = notes.firstIndex(where: { $0.id == updated.id }) else { return }
        notes[idx] = updated
        save()
    }

    func updateTitle(id: UUID, title: String) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].title = title
        save()
    }

    func updateContent(id: UUID, content: String) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].content = content
        notes[idx].updatedAt = Date()
        save()
    }

    func updateCategory(id: UUID, category: NoteCategory) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].category = category
        save()
    }

    func togglePin(id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].isPinned.toggle()
        notes[idx].updatedAt = Date()
        save()
    }

    func markUsed(id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].useCount += 1
        save()
    }

    func deleteNote(id: UUID) {
        let currentFiltered = filteredNotes
        let currentPos = currentFiltered.firstIndex(where: { $0.id == id })
        notes.removeAll { $0.id == id }
        save()

        let nextList = filteredNotes
        if let pos = currentPos, !nextList.isEmpty {
            let clamped = min(pos, nextList.count - 1)
            selectedNoteID = nextList[clamped].id
        } else {
            selectedNoteID = nextList.first?.id
        }
    }

    func moveSelection(delta: Int) {
        let list = filteredNotes
        guard !list.isEmpty else {
            selectedNoteID = nil
            return
        }
        guard let current = selectedNoteID,
              let idx = list.firstIndex(where: { $0.id == current }) else {
            selectedNoteID = list.first?.id
            return
        }
        let nextIdx = max(0, min(list.count - 1, idx + delta))
        selectedNoteID = list[nextIdx].id
    }

    func load() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: storageURL.path),
              let data = try? Data(contentsOf: storageURL) else {
            seedWelcomeNote()
            return
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let decoded = try? decoder.decode([NoteItem].self, from: data) {
            self.notes = decoded
            self.selectedNoteID = filteredNotes.first?.id
        } else {
            seedWelcomeNote()
        }
    }

    private func seedWelcomeNote() {
        let welcome = NoteItem(
            title: "使用说明（示例便签，可随时删除）",
            content: "选中任意文本按 ⌥⇧C 即可静默存入便签；按 ⌥⇧V 唤起面板，直接输入中英文搜索，回车即可自动上屏。",
            category: .blue,
            isPinned: true
        )
        self.notes = [welcome]
        self.selectedNoteID = welcome.id
        save()
    }

    func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(notes) {
            try? data.write(to: storageURL, options: .atomic)
        }
    }
}
