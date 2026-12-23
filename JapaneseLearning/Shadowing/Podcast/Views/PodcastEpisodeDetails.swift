//
//  PodcastEpisodeDetails.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/11/27.
//

import SwiftUI

struct PodcastEpisodeDetails: View {
    let episode: PodcastEpisode
    var extendsCoverToStatusBar: Bool = true
    let onPlay: (PodcastEpisode) -> Void
    @State private var fetchedEpisodePageURL: URL?
    @State private var browserPage: PodcastBrowserPage?

    var body: some View {
        PodcastCoverScrollView(
            artworkURL: episode.artworkURL,
            fallbackURL: episode.showArtworkURL,
            localVideoID: episode.id,
            extendsCoverToStatusBar: extendsCoverToStatusBar
        ) { isArtworkLoading in
            details(isArtworkLoading: isArtworkLoading)
        }
        .sheet(item: $browserPage) { page in
            page
                .ignoresSafeArea()
        }
        .task(id: episode.id) {
            fetchedEpisodePageURL = nil
            guard episode.episodePageURL == nil, let feedURL = episode.feed else { return }
            let url = try? await ApplePodcastCatalog.episodePageURL(feedURL: feedURL, audioURL: episode.audioURL)
            guard !Task.isCancelled else { return }
            fetchedEpisodePageURL = url
        }
    }

    private func details(isArtworkLoading: Bool) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                if let date = episode.publishedDate {
                    Text(date.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Text(episode.title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
            }

            NavigationLink {
                PodcastShowDetails(episode: episode, extendsCoverToStatusBar: extendsCoverToStatusBar, onPlay: onPlay)
            } label: {
                detailLinkLabel(Text(episode.show))
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text("番組情報"))

            PodcastEpisodePlayButton(episode: episode) { onPlay(episode) }
                .disabled(isArtworkLoading)

            if let summary = episode.summary {
                Text(cleanedPodcastSummary(summary))
                    .textSelection(.enabled)
            }

            if let url = episodeLinks(
                in: episode.summary ?? "",
                pageURL: episode.episodePageURL ?? fetchedEpisodePageURL
            ).first {
                VStack(alignment: .leading, spacing: 12) {
                    Text("このエピソードから")
                        .font(.headline)
                        .accessibilityAddTraits(.isHeader)

                    Button {
                        browserPage = PodcastBrowserPage(url: url)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "safari")
                                .font(.largeTitle)
                                .foregroundStyle(.secondary)
                                .accessibilityHidden(true)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(url.host ?? url.absoluteString)
                                    .font(.subheadline.weight(.semibold))

                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.up.right.square.fill")
                                        .accessibilityHidden(true)

                                    Text(url.absoluteString)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            Image("SafariAppIcon")
                                .resizable()
                                .scaledToFit()
                                .frame(width: 32, height: 32)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.vertical, 30)
            }
        }
        .frame(maxWidth: 600, alignment: .leading)
        .padding(20)
        .frame(maxWidth: .infinity)
    }

    private func detailLinkLabel(_ title: Text) -> some View {
        HStack(spacing: 3) {
            title.multilineTextAlignment(.leading)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .accessibilityHidden(true)
        }
        .font(.body)
        .foregroundStyle(.secondary)
    }
}
