import Foundation

public enum TriggerKey: String, Codable, CaseIterable, Sendable {
    case fn, rightOption, rightCommand, rightControl
}

public enum ModelID: String, Codable, CaseIterable, Sendable {
    case senseVoice, qwen3, qwen3Large
}

public struct Settings: Codable, Equatable, Sendable {
    public var trigger: TriggerKey = .fn
    public var model: ModelID = .qwen3
    public var microphoneUID: String? = nil
    public var removeFillers = true
    public var simplifiedChinese = true
    public var polishEnabled = true
    public var polishStyle: PolishStyle = .tidy
    /// The user's own prompt. nil follows the built-in one, so that updates still improve it.
    public var polishRules: String? = nil
    public var baseURL = "https://api.deepseek.com"
    public var llmModel = "deepseek-flash"
    public var sendAppName = false
    /// Empty means no translation.
    public var translateTo = ""
    public var playSounds = true
    public var keepHistory = true
    public var historyDays = 30
    public var dictionary = PersonalDictionary()
    /// Hint common software terms, which are otherwise often heard as similar Chinese words.
    public var techTerms = true

    public static let builtInTerms = [
        "PR", "merge", "commit", "push", "pull", "branch", "review", "rebase", "deploy", "staging", "release",
        "bug", "debug", "API", "token", "prompt", "agent", "frontend", "backend", "server", "Docker", "Python",
        "GitHub", "issue", "feature", "demo", "deadline", "DeepSeek", "Qwen", "千问", "ASR", "Claude",
    ]

    /// Look for new dictionary words in the history from time to time (uses the LLM).
    public var learnTerms = true
    /// In use as hints, newest first.
    public var learned: [LearnedTerm] = []
    /// Learned words the user removed; never learned again.
    public var blockedTerms: [String] = []
    public var lastTermSearch: Date? = nil

    /// The user's own words come first, because the recognizer only takes a limited number.
    public var vocabulary: [String] {
        var seen = Set<String>()
        return (dictionary.vocabulary + learned.map(\.term) + (techTerms ? Self.builtInTerms : []))
            .filter { seen.insert($0.lowercased()).inserted }
    }

    public static let learnedLimit = 50

    public mutating func learn(_ found: [LearnedTerm]) {
        learned = Array((found + learned).prefix(Self.learnedLimit))
    }

    public mutating func block(_ term: LearnedTerm) {
        learned.removeAll { $0 == term }
        blockedTerms.append(term.term)
    }

    public init() {}

    /// Missing or unknown fields fall back to defaults, so an update never wipes settings.
    public init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let v = try? c.decodeIfPresent(T.self, forKey: key) { value = v }
        }
        read(.trigger, &trigger); read(.model, &model)
        microphoneUID = try? c.decodeIfPresent(String.self, forKey: .microphoneUID)
        read(.removeFillers, &removeFillers); read(.simplifiedChinese, &simplifiedChinese)
        read(.polishEnabled, &polishEnabled)
        read(.polishStyle, &polishStyle); read(.baseURL, &baseURL); read(.llmModel, &llmModel)
        polishRules = try? c.decodeIfPresent(String.self, forKey: .polishRules)
        read(.sendAppName, &sendAppName); read(.translateTo, &translateTo)
        read(.playSounds, &playSounds); read(.keepHistory, &keepHistory)
        read(.historyDays, &historyDays); read(.dictionary, &dictionary)
        read(.techTerms, &techTerms); read(.learnTerms, &learnTerms)
        read(.learned, &learned); read(.blockedTerms, &blockedTerms)
        lastTermSearch = try? c.decodeIfPresent(Date.self, forKey: .lastTermSearch)
    }

    public static func load(from url: URL) -> Settings {
        guard let data = try? Data(contentsOf: url) else { return Settings() }
        if let s = try? JSONDecoder().decode(Settings.self, from: data) { return s }
        // Unreadable: keep a copy rather than silently overwriting the user's dictionary.
        let backup = url.appendingPathExtension("broken")
        try? FileManager.default.removeItem(at: backup)
        try? FileManager.default.copyItem(at: url, to: backup)
        return Settings()
    }

    public func save(to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}
