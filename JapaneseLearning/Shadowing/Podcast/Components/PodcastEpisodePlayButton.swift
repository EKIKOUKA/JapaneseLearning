import SwiftUI

private struct PodcastPlaybackProgressBar: View {
    let progress: CGFloat
    let fillColor: Color
    let trackColor: Color

    var body: some View {
        GeometryReader { geometry in
            trackColor
                .overlay(alignment: .leading) {
                    Rectangle()
                        .fill(fillColor)
                        .frame(width: geometry.size.width * progress)
                }
                .clipShape(Capsule())
        }
        .accessibilityHidden(true)
    }
}

struct PodcastEpisodePlayButton: View {
    let episode: PodcastEpisode
    var compact = false
    var isPlaying = false
    var audioMeter: PodcastAudioMeter? = nil
    let action: () -> Void

    var body: some View {
        if compact {
            playButton.buttonStyle(CompactPodcastPlayButtonStyle())
        } else {
            playButton
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
        }
    }

    private var playButton: some View {
        Button(action: action) {
            HStack(spacing: compact ? 6 : 10) {
                Group {
                    if isPlaying {
                        LiveAudioWaveform(meter: audioMeter)
                            .frame(height: 16)
                    } else {
                        Image(systemName: "play.fill")
                    }
                }
                .accessibilityHidden(true)

                if !durationLabel.isEmpty {
                    if (episode.currentTime ?? 0) > 1 {
                        PodcastPlaybackProgressBar(
                            progress: episode.playbackProgress,
                            fillColor: .white,
                            trackColor: .white.opacity(0.35)
                        )
                        .frame(width: compact ? 28 : 44, height: compact ? 4 : 6)
                    }

                    Text(durationLabel)
                }
            }
            .font((compact ? Font.caption : .subheadline).weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, compact ? 9 : 8)
            .padding(.vertical, compact ? 5 : 6)
            .foregroundStyle(.white)
            .accessibilityElement(children: .combine)
        }
        .accessibilityLabel(isPlaying ? "\(episode.title)を再生中" : "\(episode.title)を再生")
        .accessibilityValue(durationLabel)
    }

    private var durationLabel: String {
        guard let duration = episode.durationSeconds, duration.isFinite, duration > 0 else { return "" }
        return Duration.seconds(duration).formatted(.units(allowed: [.minutes], width: .abbreviated))
    }
}

private struct CompactPodcastPlayButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(.tint, in: Capsule())
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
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
