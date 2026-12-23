import SwiftUI

struct PodcastEpisodeLabel: View {
    let episode: PodcastEpisode

    var body: some View {
        catalogLabel
    }

    private var catalogLabel: some View {
        HStack(spacing: 12) {
            PodcastArtwork(url: episode.artworkURL, fallbackURL: episode.showArtworkURL, size: 60)

            VStack(alignment: .leading, spacing: 4) {
                Text(episode.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)

                Text(episode.show)
                    .lineLimit(1)
                catalogMetadata
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var catalogMetadata: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Text(episode.language.displayName)

                if let date = episode.publishedDate {
                    Text(date.formatted(date: .abbreviated, time: .omitted))
                }
                if let duration = episode.durationSeconds {
                    Text(Duration.seconds(duration).formatted(.time(pattern: .hourMinuteSecond)))
                }
            }

            Text(episode.language.displayName)
        }
        .lineLimit(1)
    }
}
