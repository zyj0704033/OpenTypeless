import Foundation

public struct HistoryEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var date: Date
    public var raw: String
    public var text: String
    public var app: String?
    public var seconds: Double
    public var model: ModelID?
    /// Waiting time after the user stopped talking.
    public var recognizeSeconds: Double?
    public var polishSeconds: Double?

    public init(id: UUID = UUID(), date: Date = Date(), raw: String, text: String, app: String?, seconds: Double,
                model: ModelID? = nil, recognizeSeconds: Double? = nil, polishSeconds: Double? = nil) {
        self.id = id; self.date = date; self.raw = raw; self.text = text
        self.app = app; self.seconds = seconds
        self.model = model; self.recognizeSeconds = recognizeSeconds; self.polishSeconds = polishSeconds
    }
}

extension HistoryEntry {
    /// When, where and how long, on one line.
    public var detail: String {
        var parts = [date.formatted(date: .abbreviated, time: .shortened)]
        if let app { parts.append(app) }
        parts.append(String(format: "说了 %.0f 秒", seconds))
        if let s = recognizeSeconds {
            parts.append((model.map { ModelCatalog.info($0).name + " " } ?? "") + String(format: "识别 %.1f 秒", s))
        }
        if let s = polishSeconds { parts.append(String(format: "润色 %.1f 秒", s)) }
        return parts.joined(separator: " · ")
    }

    /// Several entries as text, with what was heard and what was typed, for reporting problems.
    public static func report(_ entries: [HistoryEntry]) -> String {
        entries.enumerated().map { i, e in
            "\(i + 1). 原文：\(e.raw)\n   结果：\(e.raw == e.text ? "（同原文）" : e.text)\n   \(e.detail)"
        }.joined(separator: "\n\n")
    }
}

/// Local text-only history. Audio is never stored.
public struct History: Sendable {
    public private(set) var entries: [HistoryEntry] = []  // newest first
    let url: URL
    static let limit = 2000

    public init(url: URL) {
        self.url = url
        if let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([HistoryEntry].self, from: data) { entries = saved }
    }

    public mutating func add(_ entry: HistoryEntry, keepDays: Int) throws {
        entries.insert(entry, at: 0)
        prune(keepDays: keepDays, now: entry.date)
        try save()
    }

    public mutating func remove(_ id: UUID) throws {
        entries.removeAll { $0.id == id }
        try save()
    }

    public mutating func clear() throws {
        entries = []
        try save()
    }

    mutating func prune(keepDays: Int, now: Date) {
        let cutoff = now.addingTimeInterval(-Double(max(1, keepDays)) * 86_400)
        entries = Array(entries.filter { $0.date >= cutoff }.prefix(Self.limit))
    }

    private func save() throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(entries).write(to: url, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
