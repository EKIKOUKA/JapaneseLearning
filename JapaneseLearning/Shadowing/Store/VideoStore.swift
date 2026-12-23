//
//  VideoStore.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on R 8/01/20.
//

import Observation
import Foundation

@Observable
class VideoStore {
    private var videos: [VideoItem] = []

    private var cacheOwnerID: String?
    private var videoCacheKey: String { "cached_videos.\(cacheOwnerID ?? "signed-out")" }
    private var playlistCategoriesCacheKey: String { "cached_playlist_categories.\(cacheOwnerID ?? "signed-out")" }

    @MainActor
    func accountChanged(to userID: String?) async {
        if cacheOwnerID != nil && cacheOwnerID != userID {
            UserDefaults.standard.removeObject(forKey: videoCacheKey)
            UserDefaults.standard.removeObject(forKey: playlistCategoriesCacheKey)
        }
        cacheOwnerID = userID
        videos = []
        QuickActionManager.shared.clearResumeVideo()
        guard userID != nil else { return }
        loadVideoCache()
    }

    // MARK: - Local Cache (UserDefaults)
    private func loadVideoCache() {
        if let data = UserDefaults.standard.data(forKey: videoCacheKey),
           let cachedVideos = try? JSONDecoder().decode([VideoItem].self, from: data) {
            self.videos = cachedVideos
        }
    }

    private func saveVideoCache() {
        if let encoded = try? JSONEncoder().encode(videos) {
            UserDefaults.standard.set(encoded, forKey: videoCacheKey)
        }
    }

    @MainActor
    private func upsertVideoLocally(_ video: VideoItem) {
        if let index = videos.firstIndex(where: { $0.id == video.id }) {
            videos[index] = video
        } else {
            videos.insert(video, at: 0)
        }

        saveVideoCache()
    }

    @MainActor
    func updateVideo(_ video: VideoItem) async {
        let owner = cacheOwnerID
        do {
            try await RequestAPI.post("update_video", body: video, requiresAuthentication: true)
            guard cacheOwnerID == owner else { return }
            upsertVideoLocally(video)
        } catch {
            print("❌ Update Error: \(error)")
        }
    }

    @MainActor
    func updateVideoAspectRatio(_ video: VideoItem) {
        Task {
            do {
                try await RequestAPI.post("update_video_aspect_ratio", body: video, requiresAuthentication: true)
                print("✅ aspectRatio Update Success")
                if let index = videos.firstIndex(where: { $0.id == video.id }) {
                    videos[index] = video
                }

                saveVideoCache()
            } catch {
                print("❌ Update Error: \(error)")
            }
        }
    }

    // MARK: - Video Details & Captions Fetching
    func fetchVideoSources(_ videoID: String) async throws -> VideoData {
        let video_decoded: VideoResponse = try await RequestAPI.get(
            "get_video",
            queryItems: [
                URLQueryItem(
                    name: "id",
                    value: videoID
                )
            ],
            requiresAuthentication: true
        )

        guard let videoURL = URL(string: video_decoded.url),
              let captionsURL = URL(string: video_decoded.captions) else {
            throw URLError(.badURL)
        }

        return VideoData(
            url: videoURL,
            captionsUrl: captionsURL
        )
    }

    func fetchCaptions(from url: URL) async throws -> [CaptionLine] {
        try await RequestAPI.getExternalJSON(from: url, failureMessage: "字幕を読み込めませんでした。")
    }

    // MARK: - Analytics & Study Practice Session Sync
    @MainActor
    func reportPracticeSession(
        contentLanguage: VideoContentLanguage,
        practiceDate: String,
        startedAt: Date,
        endedAt: Date,
        durationSeconds: Int
    ) async {
        guard let sessionToken = AppleAccountStore.savedSessionToken else { return }

        let payload = PracticeSessionPayload(
            id: UUID().uuidString,
            contentLanguage: contentLanguage,
            practiceDate: practiceDate,
            startedAt: sqliteUTCDateTimeString(from: startedAt),
            endedAt: sqliteUTCDateTimeString(from: endedAt),
            durationSeconds: durationSeconds
        )

        do {
            try await RequestAPI.post("update_practice_session", body: payload, authorizationToken: sessionToken)
        } catch {
            print("❌ practice session sync failed:", error)
        }
    }
}
