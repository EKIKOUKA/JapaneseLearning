import SwiftUI

struct PodcastChapterList: View {
    let title: String
    var extendsCoverToStatusBar = false
    let onPlay: (PodcastEpisode) -> Void
    let loadEpisodes: () async throws -> [PodcastEpisode]

    @State private var episodes: [PodcastEpisode] = []
    @State private var loading = true
    @State private var errorMessage: String?
    @State private var retry = 0
    @State private var query = ""
    @State private var sortOrder: SortOrder = .newestFirst

    private enum SortOrder: Hashable {
        case newestFirst, oldestFirst
    }

    var body: some View {
        let results = visibleEpisodes

        List {
            if loading {
                ProgressView()
            } else if let errorMessage {
                Text(errorMessage).foregroundStyle(.secondary)

                Button("再試行") {
                    retry += 1
                }
            } else if episodes.isEmpty {
                Text("再生できるエピソードが見つかりません").foregroundStyle(.secondary)
            }

            ForEach(results) { episode in
                PodcastShowEpisodeRow(
                    episode: episode,
                    extendsCoverToStatusBar: extendsCoverToStatusBar,
                    onPlay: onPlay
                )
            }

            if !episodes.isEmpty, results.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .listStyle(.plain)
        .animation(.default, value: sortOrder)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("「\(title)」を検索"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("並べ替え", selection: $sortOrder) {
                        Label("新しい順に並べ替え", systemImage: "arrow.down")
                            .tag(SortOrder.newestFirst)

                        Label("古い順に並べ替え", systemImage: "arrow.up")
                            .tag(SortOrder.oldestFirst)
                    }
                } label: {
                    Label("並べ替え", systemImage: sortOrder == .newestFirst ? "arrow.up.arrow.down" : "arrow.up.to.line")
                }
            }
        }
        .task(id: retry) {
            loading = true
            errorMessage = nil

            do {
                let result = try await loadEpisodes()
                try Task.checkCancellation()
                episodes = result
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }

            loading = false
        }
    }

    private var visibleEpisodes: [PodcastEpisode] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = term.isEmpty ? episodes : episodes.filter { episode in
            episode.title.localizedStandardContains(term)
                || episode.summary.map { cleanedPodcastSummary($0).localizedStandardContains(term) } == true
        }

        return matching.sorted { first, second in
            guard let firstDate = first.publishedDate else { return false }
            guard let secondDate = second.publishedDate else { return true }

            return sortOrder == .newestFirst ? firstDate > secondDate : firstDate < secondDate
        }
    }
}
