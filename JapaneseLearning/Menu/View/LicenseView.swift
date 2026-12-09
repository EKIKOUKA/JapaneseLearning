//
//  LicensesView.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/12/02.
//

import SwiftUI

struct LicensesView: View {
    var body: some View {
        List {
            license("DeviceKit", resource: "DeviceKit",
                    repository: "https://github.com/devicekit/DeviceKit")
            license("Stripe iOS SDK", resource: "stripe-ios-spm",
                    repository: "https://github.com/stripe/stripe-ios-spm")
        }
        .navigationTitle("ライセンス")
        .navigationBarTitleDisplayMode(.large)
    }

    private func license(_ name: String, resource: String, repository: String) -> some View {
        NavigationLink {
            LicenseDetailsView(name: name, resource: resource, repository: repository)
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(name)
                Text("MIT License")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct LicenseDetailsView: View {
    let name: String
    let resource: String
    let repository: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let url = Bundle.main.url(forResource: resource, withExtension: "txt"),
                   let license = try? String(contentsOf: url, encoding: .utf8) {
                    Text(verbatim: license).textSelection(.enabled)
                } else {
                    Text("ライセンス本文を読み込めませんでした。")
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.large)
    }
}
