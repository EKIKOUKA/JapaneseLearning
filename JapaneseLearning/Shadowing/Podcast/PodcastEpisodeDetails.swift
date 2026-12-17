//
//  PodcastEpisodeDetails.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/11/27.
//

import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit
import Foundation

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

struct PodcastPlayButtonAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct PodcastEpisodeLabel: View {
    let episode: PodcastEpisode
    var homeStyle = false

    var body: some View {
        if homeStyle {
            homeLabel
        } else {
            catalogLabel
        }
    }

    private var homeLabel: some View {
        HStack(spacing: 14) {
            PodcastArtwork(url: episode.artworkURL, fallbackURL: episode.showArtworkURL, size: 96)

            VStack(alignment: .leading, spacing: 5) {
                if let date = episode.publishedDate {
                    Text(date.formatted(.dateTime.month(.defaultDigits).day()))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Text(episode.title)
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                HStack(spacing: 8) {
                    // The play control is layered above the navigation link.
                    Color.clear.frame(width: 24, height: 24)
                        .anchorPreference(key: PodcastPlayButtonAnchor.self, value: .bounds) { $0 }

                    if let duration = episode.durationSeconds, duration > 0 {
                        GeometryReader { geometry in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.secondary.opacity(0.22))
                                Capsule()
                                    .fill(Color.accentColor)
                                    .frame(width: geometry.size.width * progressFraction)
                            }
                        }
                        .frame(width: 42)
                        .frame(height: 4)

                        Text(durationLabel(duration))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color.accentColor.opacity(0.11), in: Capsule())
                .fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 116, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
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

    private func durationLabel(_ seconds: Double) -> String {
        let totalMinutes = max(0, Int(seconds / 60))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return hours > 0 ? "\(hours)時間\(minutes)分" : "\(minutes)分"
    }

    private var progressFraction: CGFloat {
        guard let duration = episode.durationSeconds, duration > 0 else { return 0 }
        return CGFloat(min(1, max(0, (episode.currentTime ?? 0) / duration)))
    }
}

struct PodcastEpisodePlayButton: View {
    let episode: PodcastEpisode
    let isPlaying: Bool
    let audioMeter: PodcastAudioMeter?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isPlaying {
                    LiveAudioWaveform(meter: audioMeter)
                } else {
                    Image(systemName: "play.fill")
                        .font(.system(size: 15, weight: .bold))
                }
            }
            .foregroundStyle(Color.accentColor)
            .frame(width: 24, height: 24)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isPlaying ? "\(episode.title)を再生中" : "\(episode.title)を再生")
    }
}

private struct LiveAudioWaveform: View {
    let meter: PodcastAudioMeter?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: reduceMotion || meter == nil)) { _ in
            let heights = barHeights
            HStack(alignment: .center, spacing: 2) {
                ForEach(heights.indices, id: \.self) { index in
                    Capsule()
                        .frame(width: 2.5, height: heights[index])
                }
            }
            .frame(width: 22, height: 24)
            .animation(.linear(duration: 0.045), value: heights)
        }
        .accessibilityHidden(true)
    }

    private var barHeights: [CGFloat] {
        if reduceMotion { return [5, 11, 17, 11, 5] }
        guard let levels = meter?.levels else {
            return Array(repeating: 2.5, count: PodcastAudioMeter.barCount)
        }
        let decibels = levels.map { 20 * log10(max($0, 0.0001)) }
        let peak = decibels.max() ?? -80
        let activity = min(1, max(0, (peak + 49) / 31))
        let midpoint = decibels.sorted()[PodcastAudioMeter.barCount / 2]
        return decibels.map { value in
            let contrast = min(1, max(0, 0.55 + (value - midpoint) / 7))
            return CGFloat(2.5 + 19 * activity * contrast)
        }
    }
}

struct PodcastEpisodeDetails: View {
    let episode: PodcastEpisode
    let onPlay: () -> Void

    var body: some View {
        PodcastDetailLayout(
            title: episode.title,
            artworkURL: episode.artworkURL,
            fallbackURL: episode.showArtworkURL,
            localVideoID: episode.id
        ) { isArtworkLoading in
            details(isArtworkLoading: isArtworkLoading)
        }
    }

    private func details(isArtworkLoading: Bool) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            VStack(alignment: .leading, spacing: 8) {
                if let date = episode.publishedDate {
                    Text(date.formatted(date: .abbreviated, time: .omitted))
                }
                if let duration = episode.durationSeconds {
                    Text(Duration.seconds(duration).formatted(.time(pattern: .hourMinuteSecond)))
                }
            }

            Button(action: onPlay) {
                Label("再生", systemImage: "play.fill")
            }
            .buttonStyle(.borderedProminent)
            .disabled(isArtworkLoading)

            Link("Apple Podcastsで聴く", destination: episode.source)

            if let summary = episode.summary {
                Text(cleaned(summary))
                    .textSelection(.enabled)
            }

            NavigationLink {
                PodcastShowDetails(episode: episode)
            } label: {
                Label("番組情報", systemImage: "info.circle")
            }
        }
        .frame(maxWidth: 600, alignment: .leading)
        .padding(20)
        .frame(maxWidth: .infinity)
    }
}

private struct PodcastShowDetails: View {
    let episode: PodcastEpisode

    var body: some View {
        PodcastDetailLayout(title: episode.show, artworkURL: episode.showArtworkURL) { _ in
            VStack(alignment: .leading, spacing: 16) {
                if let reader = episode.reader {
                    Text(reader).foregroundStyle(.secondary)
                }
                if let summary = episode.showSummary {
                    Text(cleaned(summary)).textSelection(.enabled)
                }
                Link("番組ページを開く", destination: episode.source)
            }
            .frame(maxWidth: 600, alignment: .leading)
            .padding(20)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct PodcastDetailLayout<Content: View>: View {
    let title: String
    let artworkURL: URL?
    var fallbackURL: URL? = nil
    var localVideoID: String? = nil
    @ViewBuilder let content: (Bool) -> Content
    @State private var loadedArtwork: UIImage?
    @State private var isArtworkLoading = true
    @State private var artworkScrollOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            let topHeight = min(geometry.safeAreaInsets.top, statusBarHeight)
            let coverSize = min(geometry.size.width, 520)

            ScrollView {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: topHeight + coverSize)
                        Text(title)
                            .font(.title2.bold())
                            .accessibilityAddTraits(.isHeader)
                            .frame(maxWidth: 600, alignment: .leading)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 16)
                            .frame(maxWidth: .infinity, minHeight: 100, alignment: .center)
                    }
                    .background {
                        GeometryReader { header in
                            let pullDistance = max(0, -artworkScrollOffset)
                            let cropInset = min(max(0, artworkScrollOffset), header.size.height) / 2

                            cover(
                                width: header.size.width,
                                size: coverSize,
                                topHeight: topHeight,
                                bottomHeight: max(100, header.size.height - topHeight - coverSize)
                            )
                            .mask {
                                Rectangle()
                                    .padding(.vertical, cropInset)
                            }
                            .scaleEffect(
                                1 + pullDistance / max(1, header.size.height),
                                anchor: .top
                            )
                            .offset(y: cropInset - pullDistance)
                            .allowsHitTesting(false)
                        }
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
    private func cover(width: CGFloat, size: CGFloat, topHeight: CGFloat, bottomHeight: CGFloat) -> some View {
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
                .frame(height: topHeight + size + bottomHeight)
                .overlay {
                    Image(systemName: "waveform")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                }
        }
    }
}

private func cleaned(_ text: String) -> String {
    text.replacingOccurrences(of: #"(?i)<br\s*/?>|</p>"#, with: "\n", options: .regularExpression)
        .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        .replacingOccurrences(of: "&nbsp;", with: " ")
        .trimmingCharacters(in: .whitespacesAndNewlines)
}

private enum ArtworkVariableBlur {
    nonisolated static let context = CIContext()

    nonisolated static func render(_ image: CGImage) -> CGImage? {
        guard !Task.isCancelled else { return nil }
        let input = CIImage(cgImage: image)
        let extent = input.extent

        // Core Image uses a bottom-left origin. Black = sharp, white = full blur.
        // Reserve the upper artwork, including faces and cover typography.
        // Increase the blur only over the bottom 28% of the cover.
        let blurStart: CGFloat = 0.72
        let gradient = CIFilter.linearGradient()
        gradient.point0 = CGPoint(x: extent.midX, y: extent.maxY - extent.height * blurStart)
        gradient.point1 = CGPoint(x: extent.midX, y: extent.minY)
        gradient.color0 = CIColor(red: 0, green: 0, blue: 0)
        gradient.color1 = CIColor(red: 1, green: 1, blue: 1)
        guard let linearMask = gradient.outputImage?.cropped(to: extent) else { return nil }

        let curve = CIFilter.gammaAdjust()
        curve.inputImage = linearMask
        curve.power = 1.8
        guard let mask = curve.outputImage else { return nil }

        let blur = CIFilter.maskedVariableBlur()
        blur.inputImage = input.clampedToExtent()
        blur.mask = mask
        // 6.5% of width was far too strong. Cap the radius at 2.0%
        // (about 8 points on a 400-point-wide phone).
        blur.radius = Float(extent.width * 0.012)
        guard let output = blur.outputImage?.cropped(to: extent),
              !Task.isCancelled else { return nil }

        // Explicitly preserve the original pixels above blurStart. Some
        // variable-blur implementations can soften pixels near the mask edge.
        // Make the guard fade in while the blur radius is still very small.
        let guardGradient = CIFilter.linearGradient()
        guardGradient.point0 = CGPoint(x: extent.midX, y: extent.maxY - extent.height * blurStart)
        guardGradient.point1 = CGPoint(x: extent.midX, y: extent.maxY - extent.height * (blurStart + 0.08))
        guardGradient.color0 = CIColor(red: 0, green: 0, blue: 0)
        guardGradient.color1 = CIColor(red: 1, green: 1, blue: 1)
        guard let guardMask = guardGradient.outputImage?.cropped(to: extent) else { return nil }
        let blend = CIFilter.blendWithMask()
        blend.inputImage = output
        blend.backgroundImage = input
        blend.maskImage = guardMask
        guard let protectedOutput = blend.outputImage?.cropped(to: extent),
              !Task.isCancelled else { return nil }
        
        return context.createCGImage(protectedOutput, from: extent)
    }
}

/// Reconstruct a smooth horizontal colour field rather than magnifying individual pixels.
struct ArtworkTopExtension: View {
    let image: Image
    let width: CGFloat
    let height: CGFloat
    @State private var colors: [Color] = []

    var body: some View {
        let seam = min(18, width * 0.045)
        let fadeEnd = height / (height + seam)

        LinearGradient(colors: colors.isEmpty ? [.clear, .clear] : colors,
                       startPoint: .leading, endPoint: .trailing)
            .frame(width: width, height: height + seam)
            .mask {
                LinearGradient(stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: fadeEnd),
                    .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .onAppear { colors = edgeColors() }
            .onChange(of: image) { _, _ in colors = edgeColors() }
    }

    private func edgeColors() -> [Color] {
        let size = 128
        let renderer = ImageRenderer(content: image.resizable().scaledToFit()
            .frame(width: CGFloat(size), height: CGFloat(size), alignment: .top))
        renderer.scale = 1

        guard let cgImage = renderer.cgImage,
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return [] }

        var pixels = [UInt8](repeating: 0, count: size * size * 4)

        return pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: size, height: size,
                bitsPerComponent: 8,
                bytesPerRow: size * 4,
                space: space,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue
            ) else {
                return []
            }

            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: size, height: size))
            let bytes = buffer.bindMemory(to: UInt8.self)

            // Nine broad, overlapping samples suppress texture and narrow lines.
            return (0..<9).map { index in
                let center = Double(index) * Double(size - 1) / 8
                var sum = SIMD3<Double>(repeating: 0)
                var total = 0.0
                // Skip transparent padding introduced by fitting non-square artwork.
                let firstRow = (0..<size).first { row in
                    (0..<size).contains { x in bytes[(row * size + x) * 4 + 3] > 230 }
                } ?? 0

                for y in firstRow..<min(size, firstRow + 3) {
                    for x in 0..<size {
                        let distance = (Double(x) - center) / 11
                        let weight = exp(-0.5 * distance * distance)
                        let i = (y * size + x) * 4
                        let alpha = Double(bytes[i + 3]) / 255
                        guard alpha > 0.9 else { continue }

                        let rgb = SIMD3(Double(bytes[i]), Double(bytes[i + 1]), Double(bytes[i + 2])) / (255 * alpha)
                        sum += rgb * weight
                        total += weight
                    }
                }

                let rgb = sum / max(total, 1)

                return Color(red: rgb.x, green: rgb.y, blue: rgb.z)
            }
        }
    }
}


struct DetailArtworkCover: View {
    let artwork: UIImage
    let width: CGFloat
    let height: CGFloat

    @State private var blurredArtwork: UIImage?

    var body: some View {
        Image(uiImage: blurredArtwork ?? artwork)
            .resizable()
            .scaledToFill()
            .frame(width: width, height: height)
            .clipped()
            .mask {
                LinearGradient(stops: [
                    .init(color: .black, location: 0),
                    .init(color: .black, location: 0.78),
                    .init(color: .black.opacity(0.68), location: 0.9),
                    .init(color: .clear, location: 1)
                ], startPoint: .top, endPoint: .bottom)
            }
            .task(id: CGSize(width: width, height: height)) {
                blurredArtwork = nil
                guard width > 0, height > 0, width.isFinite, height.isFinite else { return }
                let scale = 1040 / max(width, height)
                let renderer = ImageRenderer(content: Image(uiImage: artwork)
                    .resizable().scaledToFill()
                    .frame(width: width * scale, height: height * scale)
                    .clipped())
                renderer.scale = 1
                guard let input = renderer.cgImage else { return }
                let task = Task.detached(priority: .userInitiated) {
                    ArtworkVariableBlur.render(input)
                }
                let result = await withTaskCancellationHandler {
                    await task.value
                } onCancel: {
                    task.cancel()
                }
                guard !Task.isCancelled, let result else { return }
                blurredArtwork = UIImage(cgImage: result)
            }
    }
}
