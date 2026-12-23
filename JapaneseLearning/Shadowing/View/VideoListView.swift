//
//  VideoListView.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2025/12/23.
//

import SwiftUI

struct VideoListView: View {
    let onSelectVideo: (String) -> Void

    @Environment(\.transitionNamespace) private var transitionNamespace
    @Environment(PlayerViewManager.self) private var playerVM
    @State private var podcastLibrary = PodcastLibrary.shared
    @State private var showPodcastCatalog = false
    @State private var pendingPodcastID: String?
    @State private var podcastListError: String?

    @ViewBuilder
    private var podcastList: some View {
        if let error = podcastLibrary.readError {
            Text("Podcast 一覧を読み込めませんでした。\n\(error)")
                .font(.caption)
        }

        if !podcastLibrary.episodes.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(podcastLibrary.episodes) { episode in
                    HStack(spacing: 14) {
                        PodcastArtwork(url: episode.artworkURL, fallbackURL: episode.showArtworkURL, size: 96)
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)

                        VStack(alignment: .leading, spacing: 5) {
                            VStack(alignment: .leading, spacing: 5) {
                                if let date = episode.publishedDate {
                                    Text(date.formatted(.dateTime.month(.defaultDigits).day()))
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                }

                                Text(episode.title)
                                    .font(.headline.weight(.semibold))
                                    .lineLimit(2)
                            }
                            .allowsHitTesting(false)
                            .accessibilityHidden(true)

                            PodcastEpisodePlayButton(
                                episode: episode,
                                compact: true,
                                isPlaying: playerVM.isPlaying && !playerVM.isVideoLoading
                                    && playerVM.currentVideoItem?.id == episode.id,
                                audioMeter: playerVM.podcastAudioMeter
                            ) {
                                onSelectVideo(episode.id)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(12)
                    .background {
                        NavigationLink {
                            PodcastEpisodeDetails(episode: episode, onPlay: playPodcast)
                        } label: {
                            Color.clear
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(episode.title)
                    }
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    .matchedTransitionSourceIfAvailable(id: "list-\(episode.id)", in: transitionNamespace)
                    .contextMenu {
                        Button("一覧から削除", systemImage: "trash", role: .destructive) {
                            do {
                                try podcastLibrary.remove(episode)
                            } catch {
                                podcastListError = error.localizedDescription
                            }
                        }
                    }
                }
            }
        }
    }

    var body: some View {
        Group {
            if podcastLibrary.episodes.isEmpty && podcastLibrary.readError == nil {
                ContentUnavailableView(
                    "Podcast がありません",
                    systemImage: "waveform",
                    description: Text("右上のボタンから Podcast を探してください。")
                )
            } else {
                ScrollView {
                    podcastList
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                }
            }
        }
        .navigationTitle("ホーム")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarMinimizeNavigationBarIfAvailable()
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showPodcastCatalog = true
                } label: {
                    Label("Podcast を探す", systemImage: "magnifyingglass")
                }
            }
        }
        .sheet(isPresented: $showPodcastCatalog, onDismiss: {
            guard let pendingPodcastID else { return }
            self.pendingPodcastID = nil
            onSelectVideo(pendingPodcastID)
        }) {
            PodcastCatalogView { episode in
                do {
                    try podcastLibrary.add(episode)
                    pendingPodcastID = episode.id
                    showPodcastCatalog = false
                } catch {
                    podcastListError = error.localizedDescription
                }
            }
            .alert("Podcast", isPresented: podcastErrorPresented(inCatalog: true)) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(podcastListError ?? "")
            }
        }
        .alert("Podcast", isPresented: podcastErrorPresented(inCatalog: false)) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(podcastListError ?? "")
        }
    }

    private func playPodcast(_ episode: PodcastEpisode) {
        do {
            try podcastLibrary.add(episode)
            onSelectVideo(episode.id)
        } catch {
            podcastListError = error.localizedDescription
        }
    }

    private func podcastErrorPresented(inCatalog: Bool) -> Binding<Bool> {
        Binding(
            get: { showPodcastCatalog == inCatalog && podcastListError != nil },
            set: { if !$0 { podcastListError = nil } }
        )
    }
}
