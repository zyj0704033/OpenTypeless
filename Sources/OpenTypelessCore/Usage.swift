import Foundation

public struct TokenUsage: Codable, Equatable, Sendable {
    public var cached = 0, uncached = 0, output = 0
    public init(cached: Int = 0, uncached: Int = 0, output: Int = 0) {
        self.cached = cached; self.uncached = uncached; self.output = output
    }

    /// Reads the `usage` part of a chat completion.
    init?(reply: Data) {
        struct Reply: Decodable {
            struct Usage: Decodable {
                var prompt_tokens: Int
                var completion_tokens: Int
                var prompt_cache_hit_tokens: Int?
            }
            var usage: Usage
        }
        guard let u = (try? JSONDecoder().decode(Reply.self, from: reply))?.usage else { return nil }
        let hit = min(u.prompt_cache_hit_tokens ?? 0, u.prompt_tokens)
        self.init(cached: hit, uncached: u.prompt_tokens - hit, output: u.completion_tokens)
    }
}

/// DeepSeek has no API for spending, so this estimates it from token counts.
public enum DeepSeekPrice {
    /// Prices as of December 2026, in yuan per million tokens outside peak hours. Peak hours cost twice as much.
    static let cached = 0.02, uncached = 1.0, output = 4.0

    /// nil if the price is not known.
    public static func cost(_ u: TokenUsage, baseURL: String, model: String, at date: Date) -> Double? {
        guard URL(string: baseURL)?.host == "api.deepseek.com", model == "deepseek-flash" else { return nil }
        let base = (Double(u.cached) * cached + Double(u.uncached) * uncached + Double(u.output) * output) / 1e6
        return base * (isPeak(date) ? 2 : 1)
    }

    /// Weekdays 9:00-12:00 and 14:00-18:00 in Beijing. Public holidays are not known here, so they count as peak.
    static func isPeak(_ date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let c = calendar.dateComponents([.weekday, .hour], from: date)
        guard let day = c.weekday, let hour = c.hour, (2...6).contains(day) else { return false }
        return (9..<12).contains(hour) || (14..<18).contains(hour)
    }
}

/// Tokens and estimated cost per day, kept on this computer.
public struct UsageLog: Sendable {
    public struct Total: Codable, Equatable, Sendable {
        public var tokens = TokenUsage()
        public var requests = 0
        public var cost = 0.0
        /// Share of the input that DeepSeek had cached, 0 to 1.
        public var cacheRate: Double? {
            let input = tokens.cached + tokens.uncached
            return input == 0 ? nil : Double(tokens.cached) / Double(input)
        }
    }

    private(set) var days: [String: Total] = [:]
    let url: URL

    public init(url: URL) {
        self.url = url
        if let data = try? Data(contentsOf: url),
           let saved = try? JSONDecoder().decode([String: Total].self, from: data) { days = saved }
    }

    static func key(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    public mutating func add(_ u: TokenUsage, cost: Double, at date: Date = Date()) throws {
        var day = days[Self.key(date)] ?? Total()
        Self.merge(Total(tokens: u, requests: 1, cost: cost), into: &day)
        days[Self.key(date)] = day
        try JSONEncoder().encode(days).write(to: url, options: .atomic)
    }

    public func day(_ date: Date = Date()) -> Total { days[Self.key(date)] ?? Total() }

    public func month(_ date: Date = Date()) -> Total {
        let prefix = Self.key(date).prefix(8)
        return days.filter { $0.key.hasPrefix(prefix) }.values.reduce(into: Total()) { Self.merge($1, into: &$0) }
    }

    private static func merge(_ t: Total, into sum: inout Total) {
        sum.tokens.cached += t.tokens.cached; sum.tokens.uncached += t.tokens.uncached; sum.tokens.output += t.tokens.output
        sum.requests += t.requests; sum.cost += t.cost
    }
}
