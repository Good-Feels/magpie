import Foundation

/// A single web address. Keep the clipboard payload separate from its presentation.
public struct ClipLink: Equatable, Sendable {
    public let url: URL
    public let host: String

    public init?(_ value: String?) {
        guard let value, value.utf8.count <= 4096 else { return nil }
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
              let url = URL(string: text), let scheme = url.scheme?.lowercased(),
              ["https", "http"].contains(scheme), let host = url.host?.lowercased(),
              !host.isEmpty, url.user == nil, url.password == nil else { return nil }
        self.url = url
        self.host = host
    }

    /// Manual title lookups only. Never send a query string, fragment, or literal IP.
    public var canRequestTitle: Bool {
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard url.scheme?.lowercased() == "https", url.port == nil, url.query == nil,
              url.fragment == nil, labels.count >= 2,
              labels.allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" } }),
              let suffix = labels.last, suffix.count >= 2, suffix.allSatisfy(\.isLetter),
              !["internal", "local", "localhost", "lan", "home", "arpa"].contains(String(suffix))
        else { return false }
        return true
    }

    public static func title(_ text: String?) -> String? {
        guard let text else { return nil }
        let result = text.prefix(512).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return result.isEmpty ? nil : String(result.prefix(180))
    }
}
