import Foundation

func episodeLinks(in summary: String, pageURL: URL?) -> [URL] {
    let anchors = #/(?i)<a\b[^>]*?\shref\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))/#
    let linkedURLs = summary.matches(of: anchors).compactMap { match -> URL? in
        guard let href = match.1 ?? match.2 ?? match.3 else { return nil }
        return URL(string: href.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&#38;", with: "&"))
    }
    let text = cleanedPodcastSummary(summary)
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    let visibleURLs = detector?.matches(in: text, range: NSRange(text.startIndex..., in: text))
        .compactMap(\.url) ?? []

    var seen = Set<URL>()
    return ([pageURL].compactMap { $0 } + linkedURLs + visibleURLs).filter { url in
        let scheme = url.scheme?.lowercased()
        return (scheme == "https" || scheme == "http") && url.host != nil && seen.insert(url).inserted
    }
}

func cleanedPodcastSummary(_ text: String) -> String {
    text.replacingOccurrences(of: #"(?i)<br\s*/?>|</p>"#, with: "\n", options: .regularExpression)
        .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        .replacingOccurrences(of: "&nbsp;", with: " ")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}
