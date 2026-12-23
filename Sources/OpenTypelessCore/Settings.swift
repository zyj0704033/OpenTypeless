import Foundation

public enum TriggerKey: String, Codable, CaseIterable, Sendable {
    case fn, rightOption, rightCommand, rightControl
}

public enum ModelID: String, Codable, CaseIterable, Sendable {
    case senseVoice, qwen3, qwen3Large
}

/// A prompt the user saved under a name.
public struct SavedPrompt: Codable, Equatable, Sendable {
    public var name: String
    public var text: String
    public init(name: String, text: String) { self.name = name; self.text = text }
}

public enum PromptChoice: Hashable, Sendable {
    case builtIn, saved(String), unsaved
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
    public var savedPrompts: [SavedPrompt] = []
    public var baseURL = "https://api.deepseek.com"
    public var llmModel = "deepseek-flash"
    public var sendAppName = false
    /// Empty means no translation.
    public var translateTo = ""
    public var playSounds = true
    public var keepHistory = true
    public var checkUpdates = true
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

    /// The text being used; setting the built-in text goes back to following it.
    public var promptText: String {
        get { polishRules ?? Polisher.defaultRules }
        set { polishRules = newValue == Polisher.defaultRules ? nil : newValue }
    }

    public var promptChoice: PromptChoice {
        guard let text = polishRules, !text.allSatisfy(\.isWhitespace) else { return .builtIn }
        return savedPrompts.first { $0.text == text }.map { .saved($0.name) } ?? .unsaved
    }

    public mutating func usePrompt(_ choice: PromptChoice) {
        switch choice {
        case .builtIn: polishRules = nil
        case .saved(let name): if let p = savedPrompts.first(where: { $0.name == name }) { polishRules = p.text }
        case .unsaved: break
        }
    }

    /// Saves the text being used. An existing version with the same name is replaced.
    public mutating func savePrompt(as name: String) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, promptChoice != .builtIn, let text = polishRules else { return }
        if let i = savedPrompts.firstIndex(where: { $0.name == name }) { savedPrompts[i].text = text }
        else { savedPrompts.append(SavedPrompt(name: name, text: text)) }
    }

    /// The text stays in use, as unsaved changes, so nothing is lost by mistake.
    public mutating func deletePrompt(_ name: String) {
        savedPrompts.removeAll { $0.name == name }
    }

    /// The same words for the prompt, with the newest last: a new word then leaves the text before it unchanged,
    /// and DeepSeek's cache still applies to it.
    public var promptVocabulary: [String] {
        let new = Set(learned.map(\.term)), all = vocabulary
        return all.filter { !new.contains($0) } + all.filter(new.contains).reversed()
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
        read(.savedPrompts, &savedPrompts)
        read(.sendAppName, &sendAppName); read(.translateTo, &translateTo)
        read(.playSounds, &playSounds); read(.keepHistory, &keepHistory)
        read(.checkUpdates, &checkUpdates)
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
