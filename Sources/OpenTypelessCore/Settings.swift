import Foundation

public enum TriggerKey: String, Codable, CaseIterable, Sendable {
    case fn, rightOption, rightCommand, rightControl
}

public enum ModelID: String, Codable, CaseIterable, Sendable {
    case senseVoice, qwen3
}

public struct Settings: Codable, Equatable, Sendable {
    public var trigger: TriggerKey = .fn
    public var model: ModelID = .senseVoice
    public var microphoneUID: String? = nil
    public var removeFillers = true
    public var simplifiedChinese = true
    public var polishEnabled = true
    public var polishStyle: PolishStyle = .tidy
    public var baseURL = "https://api.deepseek.com"
    public var llmModel = "deepseek-flash"
    public var sendAppName = false
    /// Empty means no translation.
    public var translateTo = ""
    public var playSounds = true
    public var keepHistory = true
    public var historyDays = 30
    public var dictionary = PersonalDictionary()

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
        read(.sendAppName, &sendAppName); read(.translateTo, &translateTo)
        read(.playSounds, &playSounds); read(.keepHistory, &keepHistory)
        read(.historyDays, &historyDays); read(.dictionary, &dictionary)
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
