//
//  AppVersionCheckView.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/12/02.
//

import SwiftUI

struct AppVersionCheckView: View {
    private struct LookupResponse: Decodable {
        let results: [Listing]
    }

    private struct Listing: Decodable {
        let bundleId: String?
        let version: String?
        let trackViewUrl: URL?
    }

    private enum Result {
        case current
        case update(String, URL)
        case unavailable
        case failed
    }

    @State private var isChecking = false
    @State private var result: Result?

    private var installedVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }

    var body: some View {
        LabeledContent {
            Text(installedVersion ?? "—")
        } label: {
            Label("バージョン", systemImage: "info.circle")
        }

        Button {
            guard !isChecking else { return }
            isChecking = true
            result = nil

            Task {
                await checkVersion()
            }
        } label: {
            Label("アップデートを確認", systemImage: "arrow.clockwise")
        }
        .disabled(isChecking)

        if isChecking {
            ProgressView("確認中…")
        }

        if let result {
            switch result {
                case .current:
                    Text("アップデートはありません。").foregroundStyle(.secondary)
                case let .update(version, url):
                    Link(destination: url) {
                        Label("App Storeでバージョン \(version) を開く", systemImage: "arrow.up.right.square")
                    }
                case .unavailable:
                    Text("このストアで公開バージョンを確認できませんでした。").foregroundStyle(.secondary)
                case .failed:
                    Text("確認できませんでした。時間をおいて再試行してください。").foregroundStyle(.secondary)
            }
        }
    }

    private func checkVersion() async {
        defer { isChecking = false }

        guard let installedVersion, let bundleID = Bundle.main.bundleIdentifier else {
            result = .unavailable
            return
        }

        var components = URLComponents()
        components.scheme = "https"
        components.host = "itunes.apple.com"
        components.path = "/lookup"
        components.queryItems = [
            URLQueryItem(name: "bundleId", value: bundleID),
            URLQueryItem(name: "country", value: "jp")
        ]

        guard let url = components.url else {
            result = .failed
            return
        }

        do {
            let response: LookupResponse = try await RequestAPI.$reportsErrors.withValue(false) {
                try await RequestAPI.getExternalJSON(
                    from: url,
                    failureMessage: "確認できませんでした。時間をおいて再試行してください。"
                )
            }

            guard let listing = response.results.first(where: { $0.bundleId == bundleID }),
                  let version = listing.version, let storeURL = listing.trackViewUrl else {
                result = .unavailable
                return
            }

            result = version.compare(installedVersion, options: .numeric) == .orderedDescending
                ? .update(version, storeURL) : .current
        } catch {
            result = .failed
        }
    }
}
