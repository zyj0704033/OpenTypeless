import Foundation

/// Fast, offline text fixes. Used on every transcript, and as the only cleanup when
/// AI polishing is off or unreachable.
public enum TextCleaner {
    public static func clean(_ raw: String, removeFillers: Bool = true) -> String {
        var s = raw
        s = s.replacing(#"<\|[^|]*\|>"#, with: "")
        if removeFillers {
            // Hesitation sounds only. Words such as 那个/就是 can carry meaning; the LLM judges those.
            s = s.replacing(#"(^|[，。！？、,.!?\s])(?:[嗯呃]+|[额唔啊]+(?=[，,、。.…]|$))[，,、。.…\s]*"#, with: "$1")
            s = s.replacing(#"(?i)(^|[\s,.!?，。！？])(?:um+|uh+|erm*|hm+)\b[,.…]*\s*"#, with: "$1")
        }
        let cjk = #"\p{Han}\p{Hiragana}\p{Katakana}"#
        s = s.replacing("(?<=[\(cjk)，。！？、；：])[ \\t]+(?=[\(cjk)，。！？、；：])", with: "")
        s = s.replacing(#"([，,、])[，,、]+"#, with: "$1")
        s = s.replacing(#"^[，,、。.\s]+"#, with: "")
        s = s.replacing(#"[ \t]{2,}"#, with: " ")
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Recognizers sometimes answer in Traditional characters. Japanese is left alone.
    /// (Explicit kana ranges: on macOS \p{Katakana} also matches "。".)
    public static func simplified(_ s: String) -> String {
        guard s.range(of: "[ぁ-ゖァ-ヺ]", options: .regularExpression) == nil else { return s }
        return s.applyingTransform(StringTransform("Hant-Hans"), reverse: false) ?? s
    }

    /// Joins separately recognized segments, adding a space only between Latin text.
    public static func join(_ parts: [String]) -> String {
        parts.filter { !$0.isEmpty }.reduce("") { acc, next in
            guard let a = acc.unicodeScalars.last, let b = next.unicodeScalars.first else { return acc + next }
            return acc + (a.isASCII && b.isASCII ? " " : "") + next
        }
    }
}

extension String {
    func replacing(_ pattern: String, with template: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern) else {
            assertionFailure("bad pattern: \(pattern)")
            return self
        }
        return re.stringByReplacingMatches(
            in: self, range: NSRange(startIndex..., in: self), withTemplate: template)
    }
}
