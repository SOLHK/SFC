import Foundation

enum Kind: String, Codable, CaseIterable, Identifiable {
    case ride, breakfast, lunch, dinner, milkTea, coffee, other, charge, fuel, toll, parking
    var id: Self { self }

    enum Group { case income, personal, driving }
    var group: Group {
        switch self {
        case .ride: return .income
        case .breakfast, .lunch, .dinner, .milkTea, .coffee, .other: return .personal
        case .charge, .fuel, .toll, .parking: return .driving
        }
    }

    var title: String {
        switch self {
        case .ride: return "顺风车"
        case .breakfast: return "早餐"
        case .lunch: return "中餐"
        case .dinner: return "晚餐"
        case .milkTea: return "奶茶"
        case .coffee: return "咖啡"
        case .charge: return "充电"
        case .fuel: return "加油"
        case .toll: return "过路费"
        case .parking: return "停车费"
        case .other: return "其他"
        }
    }
}

// Both money and distance use two fixed decimal places. No floating point at input.
func units(_ input: String) -> Int? {
    let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        .replacingOccurrences(of: ",", with: ".").replacingOccurrences(of: "。", with: ".")
    let parts = text.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count <= 2, parts[0].count <= 7,
          parts.allSatisfy({ $0.utf8.allSatisfy { (48...57).contains($0) } }) else { return nil }
    let fraction = parts.count == 2 ? String(parts[1]) : ""
    guard fraction.count <= 2,
          let result = Int(String(parts[0]) + (fraction + "00").prefix(2)), result > 0 else { return nil }
    return result
}

func digits(_ value: Int, short: Bool = false) -> String {
    let n = abs(value)
    let whole = (value < 0 ? "−" : "") + String(n / 100)
    if short && n % 100 == 0 { return whole }
    let decimal = String(format: "%02d", n % 100)
    return whole + "." + (short && decimal.last == "0" ? String(decimal.prefix(1)) : decimal)
}

struct Entry: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: Kind
    var cents: Int
    var distance: Int
    var date: Date
    var note = ""
    var modified = Date()
    var revision = 1
    var change = UUID()
    var removed = false

    func updated(kind: Kind, cents: Int, distance: Int, date: Date, note: String) -> Entry {
        Entry(id: id, kind: kind, cents: cents, distance: distance, date: date,
              note: note, revision: revision + 1)
    }

    func deleted() -> Entry {
        Entry(id: id, kind: .other, cents: 0, distance: 0, date: .distantPast,
              revision: revision + 1, removed: true)
    }
}

struct Totals {
    var count = 0, income = 0, drivingExpense = 0, distance = 0
    var costs: [Kind: Int] = [:]
    var personalExpenses: [Kind: Int] = [:]
    var personalTotal: Int { personalExpenses.values.reduce(0, +) }
    var net: Int { income - drivingExpense }
    var perKM: Int? { distance > 0 ? Int((Double(income) * 100 / Double(distance)).rounded()) : nil }
    init(_ entries: [Entry]) {
        for e in entries where !e.removed {
            switch e.kind.group {
            case .income:
                count += 1
                income += e.cents
                distance += e.distance
            case .personal:
                personalExpenses[e.kind, default: 0] += e.cents
            case .driving:
                drivingExpense += e.cents
                costs[e.kind, default: 0] += e.cents
            }
        }
    }
}

enum BookError: LocalizedError {
    case invalid, permission, conflict
    var errorDescription: String? {
        switch self {
        case .invalid: return "账本格式或版本有误，未覆盖原文件。"
        case .permission: return "无法访问同步目录，请重新选择文件夹。"
        case .conflict: return "这笔记录已在其他设备上更改，请重新打开后编辑。"
        }
    }
}

struct Book: Codable, Equatable {
    let format: Int
    private(set) var records: [UUID: Entry]
    init() { format = 1; records = [:] }

    var visible: [Entry] {
        records.values.filter { !$0.removed }.sorted { ($0.date, $0.id.uuidString) > ($1.date, $1.id.uuidString) }
    }

    mutating func accept(_ e: Entry) {
        if let old = records[e.id] {
            // Deletion is final. Compare concurrent edits in the same order on every phone.
            if old.removed && !e.removed { return }
            if old.removed == e.removed &&
                (old.revision, old.modified, old.change.uuidString) >=
                (e.revision, e.modified, e.change.uuidString) { return }
        }
        records[e.id] = e
    }

    mutating func merge(_ other: Book) {
        for row in other.records.values { accept(row) }
    }

    static func read(_ url: URL) throws -> Book {
        let book = try JSONDecoder().decode(Book.self, from: Data(contentsOf: url))
        guard book.format == 1, book.records.allSatisfy({ id, e in
            id == e.id && (1...1_000_000_000).contains(e.revision) &&
            (e.removed || ((1...999_999_999).contains(e.cents) &&
            (e.kind == .ride ? (1...999_999_999).contains(e.distance) : e.distance == 0) &&
            (0...253402300799).contains(e.date.timeIntervalSince1970) && e.note.count <= 200))
        }) else { throw BookError.invalid }
        return book
    }

    func write(_ url: URL) throws {
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

// Each installation owns one file. Other installations' snapshots are read-only.
enum FolderSync {
    static func exchange(_ local: Book, in directory: URL, writer: UUID) throws -> Book {
        let fm = FileManager.default
        let coordinator = NSFileCoordinator()
        let name = "SFC-" + writer.uuidString + ".json"
        let own = directory.appendingPathComponent(name)
        var combined = local
        var previous: Book?
        let files = try fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        for file in files {
            let raw = file.lastPathComponent
            let filename = raw.hasPrefix(".SFC-") && raw.hasSuffix(".json.icloud")
                ? String(raw.dropFirst().dropLast(7)) : raw
            guard filename.hasPrefix("SFC-"), filename.hasSuffix(".json"),
                  UUID(uuidString: String(filename.dropFirst(4).dropLast(5))) != nil else { continue }
            let url = directory.appendingPathComponent(filename)
            var error: NSError?
            var loaded: Result<Book, Error>?
            coordinator.coordinate(readingItemAt: url, options: [], error: &error) { target in
                loaded = Result { try Book.read(target) }
            }
            if let error { throw error }
            guard let loaded else { throw BookError.permission }
            let book = try loaded.get()
            combined.merge(book)
            if filename == name { previous = book }
        }
        if combined != previous && !combined.records.isEmpty {
            var error: NSError?
            var result: Result<Void, Error>?
            coordinator.coordinate(writingItemAt: own, options: .forReplacing, error: &error) { url in
                result = Result { try combined.write(url) }
            }
            if let error { throw error }
            guard let result else { throw BookError.permission }
            try result.get()
        }
        return combined
    }

    static func sync(_ local: Book, bookmark: Data, writer: UUID) throws -> Book {
        var stale = false
        let folder = try URL(resolvingBookmarkData: bookmark, options: .withoutUI,
                             relativeTo: nil, bookmarkDataIsStale: &stale)
        guard !stale, folder.startAccessingSecurityScopedResource() else { throw BookError.permission }
        defer { folder.stopAccessingSecurityScopedResource() }
        return try exchange(local, in: folder, writer: writer)
    }
}
