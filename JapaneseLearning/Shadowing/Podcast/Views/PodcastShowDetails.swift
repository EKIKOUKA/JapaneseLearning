import SwiftUI

struct PodcastShowDetails: View {
    let episode: PodcastEpisode
    let extendsCoverToStatusBar: Bool
    let onPlay: (PodcastEpisode) -> Void
    @State private var episodes: [PodcastEpisode] = []
    @State private var loadError: String?
    @State private var isLoading = true
    @State private var retry = 0
    @State private var showWebsite: URL?
    @State private var browserPage: PodcastBrowserPage?

    var body: some View {
        PodcastCoverScrollView(
            artworkURL: episode.showArtworkURL,
            extendsCoverToStatusBar: extendsCoverToStatusBar
        ) { _ in
            VStack(alignment: .leading, spacing: 16) {
                Text(episode.show)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)

                if let summary = episode.showSummary {
                    PodcastSummaryPreview(
                        summary: cleanedPodcastSummary(summary),
                        showName: episode.show,
                        reader: episode.reader
                    )
                }

                if episode.feed != nil {
                    episodeSection
                }

                Text("番組について")
                    .font(.title2.bold())
                    .padding(.top, 30)

                Text(episode.showSummary ?? "")
                    .textSelection(.enabled)

                if let websiteURL {
                    Button {
                        browserPage = PodcastBrowserPage(url: websiteURL)
                    } label: {
                        Label("番組のウェブサイト", systemImage: "safari")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(.tint, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 30)
                }
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
        .sheet(item: $browserPage) { page in
            page.ignoresSafeArea()
        }
        .task(id: retry) {
            guard episode.feed != nil else { return }
            isLoading = true
            loadError = nil

            do {
                let content = try await ApplePodcastCatalog.showContents(for: episode)
                try Task.checkCancellation()
                showWebsite = content.website
                episodes = content.episodes.sorted {
                    ($0.publishedDate ?? .distantPast) > ($1.publishedDate ?? .distantPast)
                }
            } catch {
                guard !Task.isCancelled else { return }
                loadError = error.localizedDescription
            }
            isLoading = false
        }
    }

    private var websiteURL: URL? {
        if let showWebsite { return showWebsite }
        if episode.feed != nil, isLoading { return nil }
        let source = episode.source
        guard source != episode.feed, source.host != nil,
              ["http", "https"].contains(source.scheme?.lowercased() ?? "") else { return nil }
        return source
    }

    private var episodeSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            NavigationLink {
                allEpisodes
            } label: {
                HStack(spacing: 8) {
                    Text("エピソード")
                    Image(systemName: "chevron.right")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .font(.title2.bold())
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)

            if isLoading {
                ProgressView()
            } else if let loadError {
                Text(loadError).foregroundStyle(.secondary)
                Button("再試行") {
                    retry += 1
                }
            } else {
                ForEach(episodes.prefix(3)) { recent in
                    PodcastShowEpisodeRow(episode: recent, extendsCoverToStatusBar: extendsCoverToStatusBar, onPlay: onPlay)
                    Divider()
                }

                NavigationLink {
                    allEpisodes
                } label: {
                    HStack {
                        Text("すべてを見る（\(episodes.count)）")
                        Spacer()

                        Image(systemName: "chevron.right")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                    }
                    .font(.headline)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 8)
    }

    private var allEpisodes: some View {
        PodcastChapterList(title: episode.show, extendsCoverToStatusBar: extendsCoverToStatusBar, onPlay: onPlay) {
            if !isLoading, loadError == nil {
                return episodes
            }
            return try await ApplePodcastCatalog.showContents(for: episode).episodes
        }
    }
}
