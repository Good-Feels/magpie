import Foundation
import ClipboardEngine

/// Read a bounded HTML prefix only after an explicit request for a single clip.
final class PageTitleLoader: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    static func fetch(_ link: ClipLink) async throws -> String {
        guard link.canRequestTitle else { throw URLError(.unsupportedURL) }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForResource = 8
        let session = URLSession(configuration: configuration, delegate: PageTitleLoader(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(from: link.url)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.mimeType == "text/html" else { throw URLError(.badServerResponse) }
        var prefix = Data()
        for try await byte in bytes {
            prefix.append(byte)
            if prefix.count == 131072 { break }
            if byte == 62, prefix.suffix(8).elementsEqual("</title>".utf8) { break }
        }
        guard let title = extract(from: String(decoding: prefix, as: UTF8.self)) else {
            throw URLError(.cannotParseResponse)
        }
        return title
    }

    static func extract(from html: String) -> String? {
        guard let start = html.range(of: #"(?i)<title(?:\s[^>]*)?>"#, options: .regularExpression),
              let end = html[start.upperBound...].range(of: "</title>", options: .caseInsensitive) else { return nil }
        var title = String(html[start.upperBound..<end.lowerBound].prefix(1024))
        // Treat the title as text. Never render HTML, scripts or external resources.
        for (entity, character) in [("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"),
                                     ("&lt;", "<"), ("&gt;", ">"), ("&nbsp;", " "), ("&amp;", "&")] {
            title = title.replacingOccurrences(of: entity, with: character)
        }
        return ClipLink.title(title)
    }
}
