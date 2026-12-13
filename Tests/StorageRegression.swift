import Foundation

@main
struct StorageRegression {
    @MainActor
    static func main() throws {
        try withStore { dir in
            let store = NoteStore(storageDirectory: dir)
            expect(store.storageProblem == nil && store.notes.count == 1, "new store seeds one note")
            expect(store.tags == TagItem.defaultPresets, "new store seeds tags")
            expect(FileManager.default.fileExists(atPath: store.storageURL.path), "first-run notes written")
            expect(FileManager.default.fileExists(atPath: store.tagsStorageURL.path), "first-run tags written")
            let empty = Data("[]\n".utf8)
            try empty.write(to: store.storageURL)
            let reloaded = NoteStore(storageDirectory: dir)
            expect(reloaded.storageProblem == nil && reloaded.notes.isEmpty, "valid empty store stays empty")
            try assertBytes(empty, at: store.storageURL, "current format is not rewritten on launch")
        }

        for badFile in ["notes.json", "tags.json"] {
            try withStore { dir in
                let path = dir.appendingPathComponent(badFile)
                let original = Data("malformed local fixture\n".utf8)
                try original.write(to: path)
                let store = NoteStore(storageDirectory: dir)
                expect(store.storageProblem?.contains(badFile) == true, "invalid \(badFile) is surfaced")
                _ = store.createBlankNote()
                _ = store.addCapturedText("synthetic text")
                try assertBytes(original, at: path, "invalid \(badFile) is preserved")
                let otherFile = badFile == "notes.json" ? store.tagsStorageURL : store.storageURL
                expect(!FileManager.default.fileExists(atPath: otherFile.path), "other store is not initialized")
            }
        }

        try withStore { dir in
            let original = Data("""
            [
              {"id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","title":"Fixture","content":"keep this",
               "category":"代码/配置","isPinned":true,"useCount":7,
               "createdAt":"2026-12-11T10:00:00Z","updatedAt":"2026-12-11T10:01:00Z"},
              {"id":"bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb","content":"untagged","category":"默认"}
            ]
            """.utf8)
            let path = dir.appendingPathComponent("notes.json")
            try original.write(to: path)
            let store = NoteStore(storageDirectory: dir)
            expect(store.storageProblem == nil && store.notes.count == 2, "legacy notes load")
            let note = store.notes[0]
            expect(note.id == UUID(uuidString: "aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa"), "legacy ID")
            expect(note.title == "Fixture" && note.content == "keep this", "legacy text")
            expect(note.isPinned && note.useCount == 7, "legacy pin and usage count")
            expect(note.tagIDs == [TagItem.defaultPresets[0].id], "legacy category mapped")
            expect(store.notes[1].tagIDs.isEmpty, "default category becomes untagged")
            let snapshot = try backups(in: dir)
            expect(snapshot.count == 1, "migration creates one backup")
            try assertBytes(original, at: snapshot[0], "legacy backup matches original bytes")
            let migrated = try Data(contentsOf: path)
            let json = try JSONSerialization.jsonObject(with: migrated) as? [[String: Any]]
            expect(json?.first?["tagIDs"] != nil && json?.first?["category"] == nil, "current format written")
            let reloaded = NoteStore(storageDirectory: dir)
            expect(reloaded.storageProblem == nil && reloaded.notes.count == 2, "migrated store reopens")
            let reopenedBackups = try backups(in: dir)
            expect(reopenedBackups == snapshot, "reopen does not create another backup")
            try assertBytes(migrated, at: path, "reopen does not rewrite notes")
        }

        try withStore { dir in
            let notes = dir.appendingPathComponent("notes.json")
            let intact = Data("[]\n".utf8)
            try intact.write(to: notes)
            let tags = dir.appendingPathComponent("tags.json")
            try FileManager.default.createDirectory(at: tags, withIntermediateDirectories: false)
            let store = NoteStore(storageDirectory: dir)
            expect(store.storageProblem?.contains("tags.json") == true, "non-file tag read fails closed")
            _ = store.createBlankNote()
            try assertBytes(intact, at: notes, "tag read failure does not change valid notes")
        }

        // A non-root run can enforce a read-only fixture directory.
        try withStore { dir in
            let path = dir.appendingPathComponent("notes.json")
            let legacy = Data("""
            [{"id":"aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa","content":"keep me","category":"常用语"}]
            """.utf8)
            try legacy.write(to: path)
            let fm = FileManager.default
            try fm.setAttributes([.posixPermissions: 0o500], ofItemAtPath: dir.path)
            defer { try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path) }
            if !fm.isWritableFile(atPath: dir.path) {
                let store = NoteStore(storageDirectory: dir)
                expect(store.storageProblem?.contains("备份") == true, "backup failure blocks migration")
                try assertBytes(legacy, at: path, "backup failure keeps the original")
                let snapshots = try backups(in: dir)
                expect(snapshots.isEmpty, "failed backup leaves no snapshot")
            }
        }

        print("PinNote storage regression tests passed")
    }

    static func backups(in dir: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
            .filter { $0.lastPathComponent.hasPrefix("notes.pre-migration-") }
    }

    static func assertBytes(_ expected: Data, at path: URL, _ message: String) throws {
        let actual = try Data(contentsOf: path)
        expect(actual == expected, message)
    }

    static func expect(_ condition: Bool, _ message: String) {
        guard condition else { fatalError(message) }
    }

    @MainActor
    static func withStore(_ run: (URL) throws -> Void) throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PinNote-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        try run(dir)
    }
}
