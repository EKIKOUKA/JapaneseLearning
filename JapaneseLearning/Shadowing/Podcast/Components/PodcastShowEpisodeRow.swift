import SwiftUI

struct PodcastShowEpisodeRow: View {
    let episode: PodcastEpisode
    let extendsCoverToStatusBar: Bool
    let onPlay: (PodcastEpisode) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            NavigationLink {
                PodcastEpisodeDetails(episode: episode, extendsCoverToStatusBar: extendsCoverToStatusBar, onPlay: onPlay)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    if let date = episode.publishedDate {
                        Text(date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }

                    Text(episode.title)
                        .font(.headline)
                        .lineLimit(1...2)

                    if !summaryPreview.isEmpty {
                        Text(summaryPreview)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2, reservesSpace: true)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            PodcastEpisodePlayButton(episode: PodcastLibrary.shared.episode(id: episode.id) ?? episode, compact: true) {
                onPlay(episode)
            }
        }
    }

    private var summaryPreview: String {
        cleanedPodcastSummary(episode.summary ?? "")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
    }
}
