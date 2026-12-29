import SwiftUI

@MainActor
final class Ledger: ObservableObject {
    @Published private(set) var entries: [Entry] = []
    @Published private(set) var loadingError: String?
    @Published private(set) var folderName: String?
    @Published private(set) var syncing = false
    @Published private(set) var syncError: String?
    @Published private(set) var lastSync: Date?
    private var book = Book()
    private let file: URL
    private let defaults = UserDefaults.standard
    private let writer: UUID
    private var bookmark: Data?
    private var pending = false

    init(file: URL = URL.applicationSupportDirectory.appendingPathComponent("Ledger.json")) {
        self.file = file
        writer = UUID(uuidString: defaults.string(forKey: "writer") ?? "") ?? UUID()
        defaults.set(writer.uuidString, forKey: "writer")
        bookmark = defaults.data(forKey: "bookmark")
        folderName = defaults.string(forKey: "folder")
        lastSync = defaults.object(forKey: "lastSync") as? Date
        load()
    }

    func load() {
        do {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            do {
                book = try Book.read(file)
            } catch CocoaError.fileReadNoSuchFile { book = Book() }
            entries = book.visible
            loadingError = nil
        } catch { loadingError = error.localizedDescription }
    }

    private func persist(_ next: Book) throws {
        if next == book { return }
        try next.write(file)
        book = next
        entries = next.visible
    }

    func save(_ entry: Entry, replacing original: Entry?) throws {
        guard loadingError == nil else { throw BookError.invalid }
        guard book.records[entry.id]?.change == original?.change else { throw BookError.conflict }
        var next = book
        next.accept(entry)
        try persist(next)
        refresh()
    }

    func connect(_ url: URL) throws {
        guard url.startAccessingSecurityScopedResource() else { throw BookError.permission }
        defer { url.stopAccessingSecurityScopedResource() }
        let data = try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        bookmark = data
        folderName = url.lastPathComponent
        defaults.set(data, forKey: "bookmark")
        defaults.set(folderName, forKey: "folder")
        lastSync = nil
        defaults.removeObject(forKey: "lastSync")
        refresh()
    }

    func disconnect() {
        bookmark = nil
        folderName = nil
        lastSync = nil
        syncError = nil
        for key in ["bookmark", "folder", "lastSync"] { defaults.removeObject(forKey: key) }
    }

    func refresh() {
        guard loadingError == nil, let bookmark else { return }
        if syncing { pending = true; return }
        syncing = true
        let current = book, id = writer
        Task {
            defer {
                syncing = false
                if pending { pending = false; refresh() }
            }
            do {
                let incoming = try await Task.detached(priority: .utility) {
                    try FolderSync.sync(current, bookmark: bookmark, writer: id)
                }.value
                var next = book
                next.merge(incoming)
                try persist(next)
                lastSync = Date()
                defaults.set(lastSync, forKey: "lastSync")
                syncError = nil
            } catch {
                syncError = error.localizedDescription
            }
        }
    }
}
