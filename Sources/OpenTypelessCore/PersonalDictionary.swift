import Foundation

/// Words the user cares about, plus "heard as → write as" corrections.
public struct PersonalDictionary: Codable, Equatable, Sendable {
    public struct Rule: Codable, Equatable, Hashable, Sendable {
        public var heard: String
        public var written: String
        public init(heard: String, written: String) { self.heard = heard; self.written = written }
    }

    public var terms: [String]
    public var rules: [Rule]

    public init(terms: [String] = [], rules: [Rule] = []) { self.terms = terms; self.rules = rules }

    /// One entry per line: `DeepSeek` or `迪普西克 -> DeepSeek`.
    public init(text: String) {
        self.init()
        for line in text.split(whereSeparator: \.isNewline) {
            let entry = line.replacingOccurrences(of: "→", with: "->")
            let parts = entry.components(separatedBy: "->").map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 1, !parts[0].isEmpty {
                if !terms.contains(parts[0]) { terms.append(parts[0]) }
            } else if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty {
                rules.append(Rule(heard: parts[0], written: parts[1]))
            }
        }
    }

    public var text: String {
        (terms + rules.map { "\($0.heard) -> \($0.written)" }).joined(separator: "\n")
    }

    /// Everything worth hinting to the recognizer and the LLM.
    public var vocabulary: [String] {
        var seen = Set<String>()
        return (terms + rules.map(\.written)).filter { seen.insert($0).inserted }
    }

    /// Applies the correction rules, and restores the casing of known Latin terms.
    public func apply(to text: String) -> String {
        var s = text
        for rule in rules.sorted(by: { $0.heard.count > $1.heard.count }) {
            s = Self.replaceWord(rule.heard, with: rule.written, in: s)
        }
        for term in terms where term.unicodeScalars.contains(where: { $0.isASCII && $0.properties.isAlphabetic }) {
            s = Self.replaceWord(term, with: term, in: s)
        }
        return s
    }

    private static func replaceWord(_ word: String, with replacement: String, in text: String) -> String {
        let isWordChar: (Character?) -> Bool = { $0.map { $0.isASCII && ($0.isLetter || $0.isNumber) } ?? false }
        let pre = isWordChar(word.first) ? "(?<![A-Za-z0-9])" : ""
        let post = isWordChar(word.last) ? "(?![A-Za-z0-9])" : ""
        return text.replacing(
            "(?i)" + pre + NSRegularExpression.escapedPattern(for: word) + post,
            with: NSRegularExpression.escapedTemplate(for: replacement))
    }
}
