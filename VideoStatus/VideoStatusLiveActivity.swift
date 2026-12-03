//
//  VideoStatusLiveActivity.swift
//  VideoStatus
//
//  Created by 宇都宮　誠 on 6/19/R8.
//

import ActivityKit
import WidgetKit
import SwiftUI
import UIKit

nonisolated struct VideoStatusAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        var progress: Double
        var status: String
        var errorMessage: String
    }

    var videoId: String
    var videoTitle: String
    var prefersDarkAppearance: Bool? = nil
}

private struct LiveActivityThumbnail: View {
    let videoID: String
    let height: CGFloat
    let cornerRadius: CGFloat

    var body: some View {
        Group {
            if let url = AppGroupThumbnailStorage.existingFileURL(for: videoID),
               let data = try? Data(contentsOf: url),
               let image = UIImage(data: data) {
                Image(uiImage: presentationImage(from: image))
                    .resizable()
                    .scaledToFit()
                    .frame(height: height)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Image(systemName: "play.rectangle.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(height: height)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }

    private func presentationImage(from image: UIImage) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.opaque = true

        let size = CGSize(width: height * image.size.width / image.size.height, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

struct VideoStatusLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: VideoStatusAttributes.self) { context in
            Group {
                HStack(alignment: .center, spacing: 10) {
                    LiveActivityThumbnail(
                        videoID: context.attributes.videoId,
                        height: 36,
                        cornerRadius: 8
                    )
                    .foregroundStyle(.primary)

                    Text(context.attributes .videoTitle)
                        .font(.headline)
                        .lineLimit(1...)
                        .layoutPriority(1)

                    Spacer()
                }

                VStack(alignment: .leading, spacing: 12) {
                    if !context.state.errorMessage.isEmpty {
                        Text(context.state.errorMessage)
                            .lineLimit(1...2)
                    } else {
                        Text(context.state.status)
                            .font(.body)
                    }

                    ProgressView(value: context.state.progress)
                        .tint(.primary)

                    HStack {
                        Spacer()

                        Text("\(Int(context.state.progress * 100))%")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.top, 5)
            }
            .padding(15)
            .environment(\.colorScheme, context.attributes.prefersDarkAppearance == true ? .dark : .light)
            .activityBackgroundTint(Color(white: context.attributes.prefersDarkAppearance == true ? 0.16 : 0.96))
            .activitySystemActionForegroundColor(context.attributes.prefersDarkAppearance == true ? .white : .black)
            .widgetURL(URL(string: "japaneselearning://video/\(context.attributes.videoId)"))

        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    HStack(alignment: .center, spacing: 10) {
                        LiveActivityThumbnail(
                            videoID: context.attributes.videoId,
                            height: 30,
                            cornerRadius: 6
                        )

                        VStack(alignment: .leading, spacing: 3) {
                            Text(context.attributes.videoTitle)
                                .font(.headline)
                                .lineLimit(2)

                            Text(context.state.status)
                                .font(.caption)
                                .foregroundStyle(.secondary)

                            ProgressView(value: context.state.progress, total: 1.0)
                                .frame(maxWidth: .infinity)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } compactLeading: {
                LiveActivityThumbnail(
                    videoID: context.attributes.videoId,
                    height: 22,
                    cornerRadius: 4
                )
            } compactTrailing: {
                Text("\(Int(context.state.progress * 100))%")
            } minimal: {
                LiveActivityThumbnail(
                    videoID: context.attributes.videoId,
                    height: 22,
                    cornerRadius: 4
                )
            }
        }
    }
}


#Preview("準備中", as: .content, using: VideoStatusAttributes(
    videoId: "j10LhF7F7F8",
    videoTitle: "日本語シャドーイング"
)) {
    VideoStatusLiveActivity()
} contentStates: {
    VideoStatusAttributes.ContentState(
        progress: 0.0,
        status: "レッスンを準備しています",
        errorMessage: ""
    )
}

#Preview("downloaded", as: .content, using: VideoStatusAttributes(
    videoId: "j10LhF7F7F8",
    videoTitle: "日本語シャドーイング"
)) {
    VideoStatusLiveActivity()
} contentStates: {
    VideoStatusAttributes.ContentState(
        progress: 0.2,
        status: "動画のダウンロードが完了しました",
        errorMessage: ""
    )
}

#Preview("whisper-transcribed", as: .content, using: VideoStatusAttributes(
    videoId: "j10LhF7F7F8",
    videoTitle: "日本語シャドーイング"
)) {
    VideoStatusLiveActivity()
} contentStates: {
    VideoStatusAttributes.ContentState(
        progress: 0.5,
        status: "AI音声認識、字幕が生成しました",
        errorMessage: ""
    )
}

#Preview("FFmpeg-sliced", as: .content, using: VideoStatusAttributes(
    videoId: "j10LhF7F7F8",
    videoTitle: "日本語シャドーイング"
)) {
    VideoStatusLiveActivity()
} contentStates: {
    VideoStatusAttributes.ContentState(
        progress: 0.75,
        status: "動画の切片化処理が完了しました",
        errorMessage: ""
    )
}

#Preview("uploaded-R2", as: .content, using: VideoStatusAttributes(
    videoId: "j10LhF7F7F8",
    videoTitle: "日本語シャドーイング"
)) {
    VideoStatusLiveActivity()
} contentStates: {
    VideoStatusAttributes.ContentState(
        progress: 0.9,
        status: "ストレージにアップロードが完了しました",
        errorMessage: ""
    )
}

#Preview("ready", as: .content, using: VideoStatusAttributes(
    videoId: "j10LhF7F7F8",
    videoTitle: "蚊に刺された、どこが一番痒い？蚊に刺された、どこが一番痒い？"
)) {
    VideoStatusLiveActivity()
} contentStates: {
    VideoStatusAttributes.ContentState(
        progress: 1.0,
        status: "動画の処理が完了しました！",
        errorMessage: ""
    )
}

#Preview("failed", as: .content, using: VideoStatusAttributes(
    videoId: "j10LhF7F7F8",
    videoTitle: "蚊に刺された、どこが一番痒い？蚊に刺された、どこが一番痒い？"
)) {
    VideoStatusLiveActivity()
} contentStates: {
    VideoStatusAttributes.ContentState(
        progress: 0.0,
        status: "エラーが発生しました",
        errorMessage: "通信エラー"
    )
}
