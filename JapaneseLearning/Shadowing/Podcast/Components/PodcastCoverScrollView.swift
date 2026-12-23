import SwiftUI
import UIKit

struct PodcastCoverScrollView<Content: View>: View {
    let artworkURL: URL?
    var fallbackURL: URL? = nil
    var localVideoID: String? = nil
    var extendsCoverToStatusBar: Bool = true

    @ViewBuilder let content: (Bool) -> Content
    @State private var loadedArtwork: UIImage?
    @State private var isArtworkLoading = true
    @State private var artworkScrollOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            let topHeight = min(geometry.safeAreaInsets.top, statusBarHeight)
            let coverSize = min(geometry.size.width, 520)
            let coverHeight = topHeight + coverSize

            ScrollView {
                VStack(spacing: 0) {
                    Color.clear
                        .frame(maxWidth: .infinity)
                        .frame(height: coverHeight)
                        .background {
                            let pullDistance = max(0, -artworkScrollOffset)
                            let upwardScroll = min(max(0, artworkScrollOffset), coverHeight)
                            let cropInset = upwardScroll / 2
                            let blurProgress = min(upwardScroll / max(1, coverSize), 1)

                            cover(size: coverSize, topHeight: topHeight)
                            .blur(radius: loadedArtwork == nil ? 0 : 20 * blurProgress)
                            .mask {
                                Rectangle()
                                    .padding(.vertical, cropInset)
                            }
                            .scaleEffect(
                                1 + pullDistance / max(1, coverHeight),
                                anchor: .top
                            )
                            .offset(y: cropInset - pullDistance)
                            .allowsHitTesting(false)
                        }
                    content(isArtworkLoading)
                }
            }
            .scrollBounceBehavior(.always)
            .onScrollGeometryChange(for: CGFloat.self) { scroll in
                scroll.contentOffset.y + scroll.contentInsets.top
            } action: { _, offset in
                artworkScrollOffset = offset
            }
            .ignoresSafeArea(.container, edges: .top)
        }
        .task(id: [artworkURL, fallbackURL]) {
            if let localVideoID,
               let file = LocalThumbnailStorage.existingFileURL(for: localVideoID),
               let image = UIImage(contentsOfFile: file.path) {
                loadedArtwork = image
            } else {
                let image = await LocalThumbnailStorage.loadPodcastArtwork(url: artworkURL, fallbackURL: fallbackURL)
                guard !Task.isCancelled else { return }
                loadedArtwork = image
            }
            isArtworkLoading = false
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarVisibility(.visible, for: .navigationBar)
        .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
        .toolbarVisibility(.hidden, for: .tabBar)
    }

    private var statusBarHeight: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.keyWindow != nil && $0.activationState == .foregroundActive }?
            .statusBarManager?.statusBarFrame.height ?? 0
    }

    @ViewBuilder
    private func cover(size: CGFloat, topHeight: CGFloat) -> some View {
        if let loadedArtwork {
            let image = Image(uiImage: loadedArtwork)
            ZStack(alignment: .top) {
                DetailArtworkCover(artwork: loadedArtwork, width: size, height: size)
                    .id(loadedArtwork)
                    .padding(.top, topHeight)

                if topHeight > 0, size > 0 {
                    ArtworkTopExtension(image: image, width: size, height: topHeight)
                }
            }

        } else {
            Color.clear
                .frame(height: topHeight + size)
                .overlay {
                    Image(systemName: "waveform")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                }
        }
    }
}
