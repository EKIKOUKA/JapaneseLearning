import SwiftUI
import UIKit

struct PodcastSummaryPreview: View {
    let summary: String
    let showName: String
    let reader: String?
    @State private var previewHeight: CGFloat = 0
    @State private var fullHeight: CGFloat = 0
    @State private var showsFullSummary = false

    var body: some View {
        Text(summary)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height in
                previewHeight = height
            }
            .background(alignment: .topLeading) {
                Text(summary)
                    .fixedSize(horizontal: false, vertical: true)
                    .hidden()
                    .accessibilityHidden(true)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { height in
                        fullHeight = height
                    }
            }
            .overlay(alignment: .bottomTrailing) {
                if previewHeight > 0, fullHeight > previewHeight + 0.5 {
                    Button("さらに表示") {
                        showsFullSummary = true
                    }
                    .buttonStyle(.plain)
                    .fontWeight(.semibold)
                    .foregroundStyle(Color.accentColor)
                    .background(alignment: .leading) {
                        let background = Color(uiColor: .systemBackground)
                        background
                        LinearGradient(colors: [.clear, background], startPoint: .leading, endPoint: .trailing)
                            .frame(width: 18)
                            .offset(x: -18)
                    }
                }
            }
            .sheet(isPresented: $showsFullSummary) {
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 16) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(showName)
                                    .font(.title3.bold())
                                    .accessibilityAddTraits(.isHeader)

                                if let reader, !reader.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                    Text(reader)
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Text(summary)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                    }
                    .navigationTitle("情報")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button {
                                showsFullSummary = false
                            } label: {
                                Image(systemName: "xmark")
                            }
                        }
                    }
                }
            }
    }
}
