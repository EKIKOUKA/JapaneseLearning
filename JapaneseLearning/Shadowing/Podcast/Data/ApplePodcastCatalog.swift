//
//  ApplePodcastCatalog.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/11/25.
//

import Foundation
import NaturalLanguage

enum ApplePodcastCatalog {
    struct Show: Decodable, Identifiable {
        let collectionId: Int
        let collectionName: String
        let artistName: String?
        let collectionViewUrl: URL?
        let feedUrl: URL?
        let artworkUrl600: URL?
        let artworkUrl100: URL?

        var artworkURL: URL? { artworkUrl600 ?? artworkUrl100 }

        var id: Int { collectionId }
    }

    private struct SearchResponse<Result: Decodable>: Decodable {
        let results: [Result]
    }

    // Episode search can contain collection records as well as episode records.
    private struct EpisodeResult: Decodable {
        let trackId: Int?
        let collectionId: Int?
        let trackName: String?
        let collectionName: String?
        let artistName: String?
        let feedUrl: URL?
        let episodeUrl: URL?
        let episodeGuid: String?
        let collectionViewUrl: URL?
        let trackViewUrl: URL?
        let artworkUrl600: URL?
        let artworkUrl160: URL?
        let artworkUrl100: URL?
        let description: String?
        let shortDescription: String?
        let releaseDate: String?
        let trackTimeMillis: Double?
    }

    static func search(_ query: String, language: VideoContentLanguage) async throws -> [Show] {
        let results: [Show] = try await searchResults(query, language: language, entity: "podcast")
        var ids = Set<Int>()
        let shows = results.filter { isWebURL($0.feedUrl) && ids.insert($0.id).inserted }
        let feeds = await loadFeeds(shows.compactMap(\.feedUrl))
        try Task.checkCancellation()
        return shows.filter { show in
            guard let url = show.feedUrl, let feed = feeds[url] else { return false }
            return isJapanese(feed, title: show.collectionName)
        }
    }

    static func searchEpisodes(_ query: String, language: VideoContentLanguage) async throws -> [PodcastEpisode] {
        let results: [EpisodeResult] = try await searchResults(query, language: language, entity: "podcastEpisode")
        let candidates = results.filter { $0.trackId != nil && isWebURL($0.feedUrl) && isWebURL($0.episodeUrl) }
        let feeds = await loadFeeds(candidates.compactMap(\.feedUrl))
        try Task.checkCancellation()
        var seen = Set<String>()
        let dateParser = ISO8601DateFormatter()
        return candidates.compactMap { item in
            guard let feedURL = item.feedUrl, let feed = feeds[feedURL],
                  let title = item.trackName, let show = item.collectionName,
                  let audio = item.episodeUrl,
                  isJapanese(feed, title: show, extraText: item.description ?? item.shortDescription) else { return nil }
            // Prefer the RSS enclosure so the same episode keeps its existing library ID.
            let matched = feed.items.first { rssItem in
                (!rssItem.guid.isEmpty && item.episodeGuid == rssItem.guid) ||
                    URL(string: rssItem.audio, relativeTo: feed.resolvedURL)?.absoluteURL == audio
            }
            let rssAudio = matched.flatMap { URL(string: $0.audio, relativeTo: feed.resolvedURL)?.absoluteURL }
                .flatMap { isWebURL($0) ? $0 : nil }
            let episode = PodcastEpisode(
                title: title, show: show, language: .ja,
                source: item.trackViewUrl.flatMap(applePodcastsURL)
                    ?? item.collectionId.flatMap { podcastPage(id: $0, episodeID: item.trackId, language: language) }
                    ?? item.collectionViewUrl.flatMap(applePodcastsURL)
                    ?? feedURL,
                feed: feedURL,
                audioURL: rssAudio ?? audio,
                reader: item.artistName,
                durationSeconds: matched?.duration ?? item.trackTimeMillis.flatMap { $0.isFinite && $0 >= 0 ? $0 / 1000 : nil },
                artworkURL: matched.flatMap { feed.webURL($0.artwork) } ?? item.artworkUrl600 ?? item.artworkUrl160 ?? item.artworkUrl100,
                showArtworkURL: feed.webURL(feed.artwork),
                summary: matched?.summary ?? item.description ?? item.shortDescription,
                showSummary: feed.summary,
                publishedDate: item.releaseDate.flatMap { dateParser.date(from: $0) },
                episodePageURL: matched.flatMap { feed.webURL($0.link) }
            )
            return seen.insert(episode.id).inserted ? episode : nil
        }
    }

    private static func searchResults<Result: Decodable>(_ query: String, language: VideoContentLanguage, entity: String) async throws -> [Result] {
        let term = query.isEmpty ? (language == .ja ? "ニュース" : "podcast") : query
        var request = URLComponents(string: "https://itunes.apple.com/search")!
        request.queryItems = [
            URLQueryItem(name: "term", value: term),
            URLQueryItem(name: "country", value: language == .ja ? "JP" : "US"),
            URLQueryItem(name: "media", value: "podcast"),
            URLQueryItem(name: "entity", value: entity),
            URLQueryItem(name: "limit", value: "100")
        ]
        request.percentEncodedQuery = request.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        let (data, _) = try await fetch(request.url!)
        return try JSONDecoder().decode(SearchResponse<Result>.self, from: data).results
    }

    static func episodes(for show: Show, language: VideoContentLanguage) async throws -> [PodcastEpisode] {
        guard let feed = show.feedUrl else { throw URLError(.unsupportedURL) }
        let source = show.collectionViewUrl.flatMap(applePodcastsURL)
            ?? podcastPage(id: show.collectionId, language: language)
            ?? feed
        let rss = try await readFeed(feed)
        return episodes(from: rss, feed: feed, showName: show.collectionName, source: source,
                        reader: show.artistName, showArtwork: show.artworkURL)
    }

    static func showContents(for episode: PodcastEpisode) async throws -> (episodes: [PodcastEpisode], website: URL?) {
        guard let feed = episode.feed else { throw URLError(.unsupportedURL) }
        let rss = try await readFeed(feed)
        return (
            episodes(from: rss, feed: feed, showName: episode.show, source: episode.source,
                     reader: episode.reader, showArtwork: episode.showArtworkURL),
            rss.webURL(rss.website)
        )
    }

    private static func episodes(from rss: Feed, feed: URL, showName: String, source: URL,
                                 reader: String?, showArtwork: URL?) -> [PodcastEpisode] {
        guard isJapanese(rss, title: showName) else { return [] }
        let dateParser = DateFormatter()
        dateParser.locale = Locale(identifier: "en_US_POSIX")
        dateParser.dateFormat = "EEE, dd MMM yyyy HH:mm:ss Z"
        var seen = Set<URL>()

        return rss.items.compactMap { item in
            guard let url = rss.webURL(item.audio), seen.insert(url).inserted else { return nil }

            return PodcastEpisode(
                title: item.title.isEmpty ? showName : item.title,
                show: showName,
                language: .ja,
                source: source,
                feed: feed,
                audioURL: url,
                reader: reader,
                durationSeconds: item.duration,
                artworkURL: rss.webURL(item.artwork),
                showArtworkURL: rss.webURL(rss.artwork) ?? showArtwork,
                summary: item.summary,
                showSummary: rss.summary,
                publishedDate: dateParser.date(from: item.published),
                episodePageURL: rss.webURL(item.link)
            )
        }
    }

    static func episodePageURL(feedURL: URL, audioURL: URL) async throws -> URL? {
        let feed = try await readFeed(feedURL)
        return feed.items.first { feed.webURL($0.audio) == audioURL }
            .flatMap { feed.webURL($0.link) }
    }

    private static func applePodcastsURL(_ url: URL) -> URL? {
        PodcastEpisode.isApplePodcastsURL(url) ? url : nil
    }

    private static func podcastPage(id: Int, episodeID: Int? = nil, language: VideoContentLanguage) -> URL? {
        let store = language == .ja ? "jp" : "us"
        var page = URLComponents(string: "https://podcasts.apple.com/\(store)/podcast/id\(id)")

        if let episodeID {
            page?.queryItems = [URLQueryItem(name: "i", value: String(episodeID))]
        }
        return page?.url
    }

    private nonisolated static func isWebURL(_ url: URL?) -> Bool {
        guard let url, let scheme = url.scheme?.lowercased(), url.host != nil else { return false }
        return scheme == "https" || scheme == "http"
    }

    private nonisolated static func fetch(_ url: URL) async throws -> (Data, URL) {
        let request = URLRequest(url: url, timeoutInterval: 12)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse,
              (200..<300).contains(response.statusCode) else { throw URLError(.badServerResponse) }
        return (data, response.url ?? url)
    }

    private nonisolated struct Feed: Sendable {
        let resolvedURL: URL
        let language: String
        let artwork: String
        let summary: String?
        let website: String
        let items: [FeedParser.Item]

        func webURL(_ value: String) -> URL? {
            let url = URL(string: value, relativeTo: resolvedURL)?.absoluteURL
            return !value.isEmpty && ApplePodcastCatalog.isWebURL(url) ? url : nil
        }
    }

    private nonisolated static func readFeed(_ url: URL) async throws -> Feed {
        guard isWebURL(url) else { throw URLError(.unsupportedURL) }
        let (data, resolvedURL) = try await fetch(url)
        let delegate = FeedParser()
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = delegate
        guard parser.parse() else { throw URLError(.cannotParseResponse) }
        return Feed(resolvedURL: resolvedURL, language: delegate.language, artwork: delegate.artwork,
                    summary: delegate.summary, website: delegate.website, items: delegate.items)
    }

    private nonisolated static func loadFeeds(_ urls: [URL]) async -> [URL: Feed] {
        var seen = Set<URL>()
        let unique = urls.filter { seen.insert($0).inserted }
        return await withTaskGroup(of: (URL, Feed?).self) { group in
            var iterator = unique.makeIterator()
            for _ in 0..<10 {
                guard let url = iterator.next() else { break }
                group.addTask { (url, try? await readFeed(url)) }
            }
            var feeds: [URL: Feed] = [:]
            for await (url, feed) in group {
                feeds[url] = feed
                if !Task.isCancelled, let next = iterator.next() {
                    group.addTask { (next, try? await readFeed(next)) }
                }
            }
            return feeds
        }
    }

    private nonisolated static func isJapanese(_ feed: Feed, title: String, extraText: String? = nil) -> Bool {
        let code = feed.language.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased().replacingOccurrences(of: "_", with: "-").split(separator: "-").first
        if code == "ja" || code == "jpn" { return true }
        if let code, code != "und", code != "mul", code != "unknown" { return false }

        let samples = [feed.summary, extraText, title] + feed.items.prefix(3).map { $0.title }
        let text = samples.compactMap { $0 }.joined(separator: " ")
            .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(4000)))
        return recognizer.dominantLanguage == .japanese
    }

    private nonisolated final class FeedParser: NSObject, XMLParserDelegate {
        struct Item: Sendable {
            var guid = ""
            var title = ""
            var audio = ""
            var duration: Double?
            var artwork = ""
            var summary: String?
            var link = ""
            var published = ""
        }

        var language = ""
        var artwork = ""
        var summary: String?
        var website = ""
        var items: [Item] = []
        private var item: Item?
        private var path: [String] = []
        private var fragments: [String] = []

        func parser(_ parser: XMLParser, didStartElement name: String,
                    namespaceURI: String?, qualifiedName: String?, attributes: [String: String]) {
            path.append(name)
            fragments.append("")
            if path == ["rss", "channel", "itunes:image"] {
                artwork = attributes["href"] ?? artwork
            } else if path == ["rss", "channel", "item", "itunes:image"] {
                item?.artwork = attributes["href"] ?? ""
            }
            if path == ["rss", "channel", "item"] {
                item = Item()
            } else if path == ["rss", "channel", "item", "enclosure"],
                      let url = attributes["url"], !url.isEmpty {
                let mime = attributes["type"]?.lowercased() ?? ""
                if mime.hasPrefix("audio/") || mime == "application/octet-stream" || mime.isEmpty {
                    item?.audio = url
                }
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            append(string)
        }

        func parser(_ parser: XMLParser, foundCDATA data: Data) {
            append(String(decoding: data, as: UTF8.self))
        }

        private func append(_ text: String) {
            guard !fragments.isEmpty else { return }
            fragments[fragments.count - 1] += text
        }

        func parser(_ parser: XMLParser, didEndElement name: String,
                    namespaceURI: String?, qualifiedName: String?) {
            let text = fragments.removeLast()
            let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            switch path {
            case ["rss", "channel", "image", "url"]:
                if artwork.isEmpty { artwork = value }
            case ["rss", "channel", "description"], ["rss", "channel", "itunes:summary"]:
                if !value.isEmpty, summary == nil { summary = value }
            case ["rss", "channel", "link"]:
                if !value.isEmpty, website.isEmpty { website = value }
            case ["rss", "channel", "item", "description"], ["rss", "channel", "item", "itunes:summary"]:
                if !value.isEmpty, item?.summary == nil { item?.summary = value }
            case ["rss", "channel", "item", "pubDate"]:
                item?.published = value
            case ["rss", "channel", "language"]:
                language = value
            case ["rss", "channel", "item", "title"]:
                item?.title = value
            case ["rss", "channel", "item", "guid"]:
                item?.guid = value
            case ["rss", "channel", "item", "link"]:
                item?.link = value
            case ["rss", "channel", "item", "itunes:duration"]:
                let parts = value.split(separator: ":", omittingEmptySubsequences: false)
                let numbers = parts.compactMap { Double($0) }
                if !numbers.isEmpty, numbers.count == parts.count,
                   numbers.allSatisfy({ $0.isFinite && $0 >= 0 }) {
                    let duration = numbers.reduce(0) { $0 * 60 + $1 }
                    item?.duration = duration.isFinite ? duration : nil
                }
            case ["rss", "channel", "item"]:
                if let item, !item.audio.isEmpty { items.append(item) }
                item = nil
            default:
                break
            }
            path.removeLast()
            if path.contains("description") || path.contains("itunes:summary") {
                append(text)
            }
        }
    }
}
