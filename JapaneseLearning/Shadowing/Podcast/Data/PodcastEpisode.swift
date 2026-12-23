//
//  PodcastEpisode.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/11/25.
//

import CryptoKit
import Foundation

struct PodcastEpisode: Codable, Hashable, Identifiable {
    let title: String
    let show: String
    let language: VideoContentLanguage
    let source: URL
    let feed: URL?
    let audioURL: URL
    var reader: String?
    var durationSeconds: Double?
    var artworkURL: URL?
    var showArtworkURL: URL?
    var summary: String?
    var showSummary: String?
    var publishedDate: Date?
    var currentTime: Double?
    var episodePageURL: URL?

    var playbackProgress: CGFloat {
        guard let duration = durationSeconds, duration.isFinite, duration > 0,
              let currentTime, currentTime.isFinite else { return 0 }
        return CGFloat(min(1, max(0, currentTime / duration)))
    }

    static func isApplePodcastsURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" &&
            url.host?.lowercased() == "podcasts.apple.com"
    }

    var id: String {
        let bytes = SHA256.hash(data: Data(audioURL.absoluteString.utf8))
        return "podcast-" + bytes.map { String(format: "%02x", $0) }.joined()
    }

    var video: VideoItem {
        VideoItem(
            id: id,
            title: title,
            durationSeconds: durationSeconds,
            currentTime: currentTime,
            aspectRatio: 16.0 / 9.0,
            contentLanguage: language
        )
    }

    static let sample = PodcastEpisode(
        title: "おくのほそ道 · 第10〜18章",
        show: "おくのほそ道",
        language: .ja,
        source: URL(string: "https://librivox.org/oku-no-hosomichi-by-matsuo-basho/")!,
        feed: URL(string: "https://librivox.org/rss/206")!,
        audioURL: URL(string: "https://archive.org/download/oku_no_hosomichi_librivox/okunohosomichi_10-18_basho.mp3")!
    )
}
