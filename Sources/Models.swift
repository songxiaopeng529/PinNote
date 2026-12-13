import Foundation
import SwiftUI

enum TagPalette: String, Codable, CaseIterable, Identifiable {
    case blue
    case green
    case amber
    case purple
    case red
    case pink
    case cyan
    case indigo
    case teal
    case brown

    var id: String { rawValue }

    var label: String {
        switch self {
        case .blue: return "科技蓝"
        case .green: return "翡翠绿"
        case .amber: return "琥珀橙"
        case .purple: return "星云紫"
        case .red: return "珊瑚红"
        case .pink: return "樱花粉"
        case .cyan: return "冰川青"
        case .indigo: return "靛青蓝"
        case .teal: return "松石绿"
        case .brown: return "摩卡棕"
        }
    }

    var color: Color {
        switch self {
        case .blue: return Color(red: 0.22, green: 0.52, blue: 0.98)
        case .green: return Color(red: 0.16, green: 0.74, blue: 0.49)
        case .amber: return Color(red: 0.96, green: 0.62, blue: 0.12)
        case .purple: return Color(red: 0.62, green: 0.38, blue: 0.96)
        case .red: return Color(red: 0.94, green: 0.32, blue: 0.32)
        case .pink: return Color(red: 0.93, green: 0.36, blue: 0.64)
        case .cyan: return Color(red: 0.12, green: 0.68, blue: 0.86)
        case .indigo: return Color(red: 0.36, green: 0.40, blue: 0.92)
        case .teal: return Color(red: 0.13, green: 0.66, blue: 0.62)
        case .brown: return Color(red: 0.64, green: 0.47, blue: 0.33)
        }
    }
}

struct TagItem: Identifiable, Codable, Equatable {
    var id: UUID
    var name: String
    var palette: TagPalette

    init(id: UUID = UUID(), name: String, palette: TagPalette) {
        self.id = id
        self.name = name
        self.palette = palette
    }

    var color: Color { palette.color }

    static let defaultPresets: [TagItem] = [
        TagItem(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111101")!,
            name: "代码/配置",
            palette: .blue
        ),
        TagItem(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111102")!,
            name: "账号/地址",
            palette: .green
        ),
        TagItem(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111103")!,
            name: "常用语",
            palette: .amber
        ),
        TagItem(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111104")!,
            name: "重要",
            palette: .purple
        )
    ]
}

struct NoteItem: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var content: String
    var tagIDs: [UUID]
    var isPinned: Bool
    var createdAt: Date
    var updatedAt: Date
    var useCount: Int
    fileprivate var needsLegacyMigration = false

    // 仅用于兼容读取 v1.0.0 旧版 notes.json 中的 category 字段
    private enum CodingKeys: String, CodingKey {
        case id, title, content, tagIDs, category, isPinned, createdAt, updatedAt, useCount
    }

    init(
        id: UUID = UUID(),
        title: String = "",
        content: String,
        tagIDs: [UUID] = [],
        isPinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        useCount: Int = 0
    ) {
        self.id = id
        self.title = title
        self.content = content
        self.tagIDs = tagIDs
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.useCount = useCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        self.content = try container.decode(String.self, forKey: .content)
        self.isPinned = try container.decodeIfPresent(Bool.self, forKey: .isPinned) ?? false
        self.createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        self.updatedAt = try container.decodeIfPresent(Date.self, forKey: .updatedAt) ?? Date()
        self.useCount = try container.decodeIfPresent(Int.self, forKey: .useCount) ?? 0

        if let ids = try container.decodeIfPresent([UUID].self, forKey: .tagIDs) {
            self.tagIDs = ids
        } else if let legacyCategory = try container.decodeIfPresent(String.self, forKey: .category) {
            needsLegacyMigration = true
            // 迁移 v1.0.0 的分类名称
            if let matched = TagItem.defaultPresets.first(where: { $0.name == legacyCategory }) {
                self.tagIDs = [matched.id]
            } else {
                self.tagIDs = []
            }
        } else {
            self.tagIDs = []
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(content, forKey: .content)
        try container.encode(tagIDs, forKey: .tagIDs)
        try container.encode(isPinned, forKey: .isPinned)
        try container.encode(createdAt, forKey: .createdAt)
        try container.encode(updatedAt, forKey: .updatedAt)
        try container.encode(useCount, forKey: .useCount)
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
        content
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\n", with: " ↵ ")
    }
}

@MainActor
final class NoteStore: ObservableObject {
    @Published var notes: [NoteItem] = []
    @Published var tags: [TagItem] = []
    @Published var selectedNoteID: UUID?
    @Published var searchQuery: String = ""
    @Published var filterTagID: UUID? = nil
    @Published var onlyPinned: Bool = false

    @Published private(set) var storageProblem: String?

    let storageURL: URL
    let tagsStorageURL: URL

    init(storageDirectory: URL? = nil) {
        let fm = FileManager.default
        let dir = storageDirectory ?? fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PinNote", isDirectory: true)
        self.storageURL = dir.appendingPathComponent("notes.json")
        self.tagsStorageURL = dir.appendingPathComponent("tags.json")

        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            storageProblem = "无法打开便签数据目录。"
            return
        }
        loadStorage()
    }

    func tagsForNote(_ note: NoteItem) -> [TagItem] {
        note.tagIDs.compactMap { id in tags.first(where: { $0.id == id }) }
    }

    func primaryColor(for note: NoteItem) -> Color {
        tagsForNote(note).first?.color ?? Color(nsColor: .systemGray)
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
            if let tagID = filterTagID, !item.tagIDs.contains(tagID) { return false }
            if query.isEmpty { return true }
            let tagNames = tagsForNote(item).map { $0.name.lowercased() }.joined(separator: " ")
            return item.title.lowercased().contains(query)
                || item.content.lowercased().contains(query)
                || tagNames.contains(query)
        }
    }

    func ensureValidSelection() {
        let list = filteredNotes
        if let current = selectedNoteID, list.contains(where: { $0.id == current }) {
            return
        }
        selectedNoteID = list.first?.id
    }

    // MARK: - Tag CRUD

    @discardableResult
    func createTag(name: String, palette: TagPalette, attachToNoteID: UUID? = nil) -> TagItem? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let existing = tags.first(where: { $0.name.lowercased() == trimmed.lowercased() }) {
            if let noteID = attachToNoteID {
                attachTag(tagID: existing.id, toNoteID: noteID)
            }
            return existing
        }
        let newTag = TagItem(name: trimmed, palette: palette)
        tags.append(newTag)
        saveTags()
        if let noteID = attachToNoteID {
            attachTag(tagID: newTag.id, toNoteID: noteID)
        }
        return newTag
    }

    func updateTag(id: UUID, name: String, palette: TagPalette) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = tags.firstIndex(where: { $0.id == id }) else { return }
        tags[idx].name = trimmed
        tags[idx].palette = palette
        saveTags()
    }

    func moveTag(id: UUID, direction: Int) {
        guard let idx = tags.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0 && target < tags.count else { return }
        tags.swapAt(idx, target)
        saveTags()
    }

    func deleteTag(id: UUID) {
        tags.removeAll { $0.id == id }
        if filterTagID == id {
            filterTagID = nil
        }
        for i in notes.indices {
            notes[i].tagIDs.removeAll { $0 == id }
        }
        saveTags()
        saveNotes()
        ensureValidSelection()
    }

    func toggleTagOnNote(tagID: UUID, noteID: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == noteID }) else { return }
        if let pos = notes[idx].tagIDs.firstIndex(of: tagID) {
            notes[idx].tagIDs.remove(at: pos)
        } else {
            notes[idx].tagIDs.append(tagID)
        }
        saveNotes()
    }

    func attachTag(tagID: UUID, toNoteID noteID: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == noteID }) else { return }
        if !notes[idx].tagIDs.contains(tagID) {
            notes[idx].tagIDs.append(tagID)
            saveNotes()
        }
    }

    func clearTagsOnNote(noteID: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == noteID }) else { return }
        notes[idx].tagIDs.removeAll()
        saveNotes()
    }

    // MARK: - Note CRUD

    @discardableResult
    func addCapturedText(_ rawText: String) -> (item: NoteItem, isDuplicate: Bool) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existingIndex = notes.firstIndex(where: { $0.content.trimmingCharacters(in: .whitespacesAndNewlines) == text }) {
            notes[existingIndex].updatedAt = Date()
            let item = notes[existingIndex]
            selectedNoteID = item.id
            saveNotes()
            return (item, true)
        }

        let newItem = NoteItem(content: text)
        notes.insert(newItem, at: 0)
        selectedNoteID = newItem.id
        saveNotes()
        return (newItem, false)
    }

    @discardableResult
    func createBlankNote() -> NoteItem {
        let initialTags = filterTagID.map { [$0] } ?? []
        let newItem = NoteItem(
            title: "新便签",
            content: "",
            tagIDs: initialTags,
            isPinned: onlyPinned
        )
        notes.insert(newItem, at: 0)
        searchQuery = ""
        selectedNoteID = newItem.id
        saveNotes()
        return newItem
    }

    func updateTitle(id: UUID, title: String) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].title = title
        saveNotes()
    }

    func updateContent(id: UUID, content: String) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].content = content
        notes[idx].updatedAt = Date()
        saveNotes()
    }

    func togglePin(id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].isPinned.toggle()
        notes[idx].updatedAt = Date()
        saveNotes()
    }

    func markUsed(id: UUID) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].useCount += 1
        saveNotes()
    }

    func deleteNote(id: UUID) {
        let currentFiltered = filteredNotes
        let currentPos = currentFiltered.firstIndex(where: { $0.id == id })
        notes.removeAll { $0.id == id }
        saveNotes()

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

    // MARK: - Persistence

    // Missing is the only state that permits defaults. A read error must not
    // be mistaken for a first launch, even if the directory is writable.
    private func readIfPresent(_ url: URL) throws -> Data? {
        do {
            return try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private func loadStorage() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let tagData: Data?
        let noteData: Data?

        do {
            tagData = try readIfPresent(tagsStorageURL)
            tags = try tagData.map { try decoder.decode([TagItem].self, from: $0) }
                ?? TagItem.defaultPresets
        } catch {
            storageProblem = "无法读取标签文件 tags.json。"
            return
        }

        do {
            noteData = try readIfPresent(storageURL)
            if let noteData {
                notes = try decoder.decode([NoteItem].self, from: noteData)
                selectedNoteID = filteredNotes.first?.id
            } else {
                seedWelcomeNote()
            }
        } catch {
            storageProblem = "无法读取便签文件 notes.json。"
            return
        }

        // Validate both stores before initializing or migrating either one.
        var backedUpLegacyNotes = false
        if let noteData, notes.contains(where: { $0.needsLegacyMigration }) {
            let url = storageURL.deletingLastPathComponent()
                .appendingPathComponent("notes.pre-migration-\(UUID().uuidString).json")
            do {
                try noteData.write(to: url, options: .atomic)
                backedUpLegacyNotes = true
            } catch {
                storageProblem = "无法备份旧版便签，已停止迁移。"
                return
            }
        }

        if tagData == nil {
            writeTags(creating: true)
        }
        if noteData == nil {
            writeNotes(creating: true)
        } else if backedUpLegacyNotes {
            saveNotes()
        }
    }

    private func seedWelcomeNote() {
        let defaultTagID = tags.first?.id
        let welcome = NoteItem(
            title: "使用说明（示例便签，可随时删除）",
            content: "选中任意文本按 ⌥⇧C 即可静默存入便签；按 ⌥⇧V 唤起面板，直接输入中英文搜索，回车即可自动上屏。",
            tagIDs: defaultTagID.map { [$0] } ?? [],
            isPinned: true
        )
        notes = [welcome]
        selectedNoteID = welcome.id
    }

    private func saveTags() {
        writeTags(creating: false)
    }

    private func writeTags(creating: Bool) {
        write(tags, to: tagsStorageURL, creating: creating)
    }

    private func saveNotes() {
        writeNotes(creating: false)
    }

    private func writeNotes(creating: Bool) {
        write(notes, to: storageURL, creating: creating)
    }

    private func write<Value: Encodable>(_ value: Value, to url: URL, creating: Bool) {
        guard storageProblem == nil else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        do {
            let data = try encoder.encode(value)
            if creating {
                // Stage the complete file, then install it only if no file exists.
                let staged = url.deletingLastPathComponent()
                    .appendingPathComponent(".pinnote-\(UUID().uuidString).tmp")
                defer { try? FileManager.default.removeItem(at: staged) }
                try data.write(to: staged, options: .atomic)
                try FileManager.default.linkItem(at: staged, to: url)
            } else {
                try data.write(to: url, options: .atomic)
            }
        } catch {
            storageProblem = "无法保存 \(url.lastPathComponent)。"
        }
    }
}
