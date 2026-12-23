import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A published version of the app on GitHub.
public struct Release: Equatable, Sendable {
    public static let repository = "zyj0704033/OpenTypeless"
    public var version: String
    public var page: URL

    init?(reply: Data) {
        struct Reply: Decodable { var tag_name: String }
        guard let tag = (try? JSONDecoder().decode(Reply.self, from: reply))?.tag_name,
              let numbers = Self.numbers(tag) else { return nil }
        version = numbers.map(String.init).joined(separator: ".")
        // Built here rather than read from the reply, so that the app only ever opens its own page.
        page = URL(string: "https://github.com/\(Self.repository)/releases/tag/v\(version)")!
    }

    static func numbers(_ version: String) -> [Int]? {
        let parts = (version.hasPrefix("v") ? version.dropFirst() : version[...]).split(separator: ".", omittingEmptySubsequences: false)
        let numbers = parts.compactMap { $0.allSatisfy(\.isASCII) ? UInt16($0).map(Int.init) : nil }
        return numbers.count == 3 && parts.count == 3 ? numbers : nil
    }

    public func isNewer(than current: String) -> Bool {
        guard let new = Self.numbers(version), let old = Self.numbers(current) else { return false }
        return old.lexicographicallyPrecedes(new)
    }

    public static func latest() async throws -> Release {
        let url = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
        guard (response as? HTTPURLResponse)?.statusCode == 200, let release = Release(reply: data)
        else { throw URLError(.badServerResponse) }
        return release
    }
}
