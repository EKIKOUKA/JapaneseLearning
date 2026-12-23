import SwiftUI

struct PodcastArtwork: View {
    let url: URL?
    var fallbackURL: URL? = nil
    let size: CGFloat

    var body: some View {
        PodcastArtworkImage(url: url, fallbackURL: fallbackURL)
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size * 0.16))
    }
}

struct PodcastArtworkImage: View {
    let url: URL?
    let fallbackURL: URL?
    var contentMode: ContentMode = .fill

    var body: some View {
        PodcastArtworkLoader(url: url, fallbackURL: fallbackURL) { image in
            image.resizable().aspectRatio(contentMode: contentMode)
        } placeholder: {
            placeholder
        }
    }

    private var placeholder: some View {
        ZStack {
            Rectangle().fill(Color(red: 0.12, green: 0.16, blue: 0.22))

            Image(systemName: "waveform")
                .font(.title2)
                .foregroundStyle(.white.opacity(0.7))
        }
    }
}

private struct PodcastArtworkLoader<Artwork: View, Placeholder: View>: View {
    let url: URL?
    let fallbackURL: URL?
    @ViewBuilder let artwork: (Image) -> Artwork
    @ViewBuilder let placeholder: () -> Placeholder

    var body: some View {
        AsyncImage(url: url ?? fallbackURL) { phase in
            switch phase {
                case .success(let image):
                    artwork(image)
                case .failure where url != nil && fallbackURL != nil && url != fallbackURL:
                    AsyncImage(url: fallbackURL, content: artwork, placeholder: placeholder)
                default:
                    placeholder()
            }
        }
        .accessibilityHidden(true)
    }
}
