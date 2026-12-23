//
//  PodcastCatalogView.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/11/25.
//

import SwiftUI

struct PodcastCatalogView: View {
    @Environment(\.dismiss) private var dismiss
    let onPlay: (PodcastEpisode) -> Void
    @State private var language: VideoContentLanguage = .ja
    @State private var searchType: SearchType = .show
    @State private var browseIndex = 0
    @State private var shows: [ApplePodcastCatalog.Show] = []
    @State private var episodes: [PodcastEpisode] = []
    @State private var query = ""
    @State private var isLoading = true
    @State private var errorMessage: String?
    @State private var retry = 0

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("ストア", selection: $language) {
                        ForEach(VideoContentLanguage.allCases, id: \.self) {
                            Text($0 == .ja ? "日本ストア" : "米国ストア").tag($0)
                        }
                    }
                    .pickerStyle(.segmented)

                    Picker("検索対象", selection: $searchType) {
                        Text("番組").tag(SearchType.show)
                        Text("エピソード").tag(SearchType.episode)
                    }
                    .pickerStyle(.segmented)
                }

                if searchType == .show {
                    ForEach(shows) { show in
                        NavigationLink {
                            PodcastChapterList(title: show.collectionName, onPlay: onPlay) {
                                try await ApplePodcastCatalog.episodes(for: show, language: language)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                PodcastArtwork(url: show.artworkURL, size: 52)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(show.collectionName)

                                    if let author = show.artistName {
                                        Text(author).font(.subheadline).foregroundStyle(.secondary)
                                    }
                                }
                            }
                        }
                    }
                } else {
                    ForEach(episodes) { episode in
                        NavigationLink {
                            PodcastEpisodeDetails(episode: episode, extendsCoverToStatusBar: false, onPlay: onPlay)
                        } label: {
                            PodcastEpisodeLabel(episode: episode)
                        }
                    }
                }

                if isLoading {
                    ProgressView()
                } else if let errorMessage {
                    Text(errorMessage).foregroundStyle(.secondary)
                    Button("再試行") { retry += 1 }
                } else {
                    if searchType == .show {
                        if shows.isEmpty {
                            Text("日本語の番組が見つかりません").foregroundStyle(.secondary)
                        } else {
                            Text("番組：\(shows.count)件取得").foregroundStyle(.secondary)
                        }
                    } else if episodes.isEmpty {
                        Text("日本語のエピソードが見つかりません").foregroundStyle(.secondary)
                    } else {
                        Text("エピソード：\(episodes.count)件取得").foregroundStyle(.secondary)
                    }

                    if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       browseIndex + 1 < browseTerms.count {
                        Button("さらに探す：\(browseTerms[browseIndex + 1])") { browseIndex += 1 }
                    }
                }
            }
            .searchable(text: $query, prompt: searchType == .show ? "番組名・キーワードで検索" : "エピソード名・キーワードで検索")
            .onChange(of: query) { _, _ in resetSearch() }
            .onChange(of: language) { _, _ in resetSearch() }
            .onChange(of: searchType) { _, _ in resetSearch() }
            .navigationTitle("Podcast を探す")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                    }
                }
            }
            .task(id: SearchRequest(query: query, language: language, searchType: searchType, browseIndex: browseIndex, retry: retry)) {
                await search()
            }
        }
    }

    private enum SearchType: Hashable {
        case show, episode
    }

    private struct SearchRequest: Hashable {
        let query: String
        let language: VideoContentLanguage
        let searchType: SearchType
        let browseIndex: Int
        let retry: Int
    }

    private var browseTerms: [String] {
        ["ニュース", "雑談", "科学", "歴史", "文化", "テクノロジー"]
    }

    private func resetSearch() {
        shows = []
        episodes = []
        browseIndex = 0
        errorMessage = nil
        isLoading = true
    }

    private func search() async {
        let requestedLanguage = language
        let requestedType = searchType
        let requestedIndex = browseIndex
        let requestedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        errorMessage = nil
        isLoading = true

        do {
            if !requestedQuery.isEmpty {
                try await Task.sleep(for: .milliseconds(350))
            }
            let term = requestedQuery.isEmpty ? browseTerms[requestedIndex] : requestedQuery
            let append = requestedQuery.isEmpty && requestedIndex > 0

            switch requestedType {
                case .show:
                    let result = try await ApplePodcastCatalog.search(term, language: requestedLanguage)
                    try Task.checkCancellation()
                    if !append { shows = [] }
                    var ids = Set(shows.map(\.id))
                    shows.append(contentsOf: result.filter { ids.insert($0.id).inserted })
                case .episode:
                    let result = try await ApplePodcastCatalog.searchEpisodes(term, language: requestedLanguage)
                    try Task.checkCancellation()
                    if !append { episodes = [] }
                    var ids = Set(episodes.map(\.id))
                    episodes.append(contentsOf: result.filter { ids.insert($0.id).inserted })
            }
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }

        isLoading = false
    }
}
