//
//  PodcastLibrary.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/11/25.
//

import Foundation
import Observation

struct PodcastTranscriptCache: Codable {
    let duration: Double
    let windows: [Int: [CaptionLine]]
}

@MainActor
@Observable
final class PodcastLibrary {
    static let shared = PodcastLibrary()

    private(set) var episodes: [PodcastEpisode] = []
    private(set) var readError: String?
    private let directory: URL

    private init() {
        directory = URL.applicationSupportDirectory.appending(path: "PodcastLibrary", directoryHint: .isDirectory)
        do {
            episodes = try read([PodcastEpisode].self, at: "episodes.json") ?? [.sample]
        } catch {
            readError = error.localizedDescription
        }
    }

    func episode(id: String) -> PodcastEpisode? {
        episodes.first { $0.id == id }
    }

    func add(_ episode: PodcastEpisode) throws {
        guard self.episode(id: episode.id) == nil else { return }
        try saveEpisodes(episodes + [episode])
    }

    func remove(_ episode: PodcastEpisode) throws {
        let remaining = episodes.filter { $0.id != episode.id }
        for filename in transcriptFilenames(episode) {
            try removeFile(at: filename)
        }
        try saveEpisodes(remaining)
        LocalThumbnailStorage.removePodcastArtwork(for: episode, keeping: remaining)
    }

    func updatePlaybackProgress(for episodeID: String, currentTime: Double) {
        guard currentTime.isFinite,
              let index = episodes.firstIndex(where: { $0.id == episodeID }) else { return }

        var updatedEpisodes = episodes
        updatedEpisodes[index].currentTime = max(0, currentTime)
        do {
            try saveEpisodes(updatedEpisodes)
        } catch {
            print("Podcast playback progress could not be saved: \(error)")
        }
    }

    func transcript(for episode: PodcastEpisode) throws -> PodcastTranscriptCache? {
        for filename in transcriptFilenames(episode) {
            guard let cache = try read(PodcastTranscriptCache.self, at: filename) else { continue }
            // 古い字幕のうち、単語単位の時刻情報がない区間だけ再生成する。
            let windows = cache.windows.filter { _, lines in
                lines.allSatisfy { $0.segments?.isEmpty == false }
            }
            let updated = PodcastTranscriptCache(duration: cache.duration, windows: windows)
            if filename != captionFilename(episode) || windows.count != cache.windows.count {
                try saveTranscript(updated, for: episode)
            }
            for legacy in transcriptFilenames(episode).dropFirst() {
                try removeFile(at: legacy)
            }
            return updated
        }
        return nil
    }

    func saveTranscript(_ cache: PodcastTranscriptCache, for episode: PodcastEpisode) throws {
        guard self.episode(id: episode.id) != nil else { throw CancellationError() }
        try write(cache, at: captionFilename(episode))
    }

    private func captionFilename(_ episode: PodcastEpisode) -> String {
        "\(episode.id)-transcript.json"
    }

    private func transcriptFilenames(_ episode: PodcastEpisode) -> [String] {
        [captionFilename(episode), "\(episode.id)-transcript-v3.json", "\(episode.id)-transcript-v2.json", "\(episode.id)-transcript-v1.json"]
    }

    private func removeFile(at filename: String) throws {
        do {
            try FileManager.default.removeItem(at: directory.appending(path: filename))
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        }
    }

    private func saveEpisodes(_ updated: [PodcastEpisode]) throws {
        guard readError == nil else { throw CocoaError(.fileReadCorruptFile) }
        try write(updated, at: "episodes.json")
        episodes = updated
    }

    private func read<T: Decodable>(_ type: T.Type, at filename: String) throws -> T? {
        do {
            return try JSONDecoder().decode(type, from: Data(contentsOf: directory.appending(path: filename)))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
    }

    private func write<T: Encodable>(_ value: T, at filename: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try JSONEncoder().encode(value).write(to: directory.appending(path: filename), options: .atomic)
    }
}
