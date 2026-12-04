//
//  VideoMiniPlayerView.swift
//  JapaneseLearning
//
//  Created by Codex on 2026/06/30.
//

import SwiftUI
import AVFoundation

struct VideoMiniPlayerView: View {
    @GestureState private var reachedOpenThreshold = false
    @Environment(AppNavigationStore.self) private var navigationStore
    @Environment(PlayerViewManager.self) private var playerVM
    @Environment(\.transitionNamespace) private var transitionNamespace

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var isExpanded: Bool {
        placement == .expanded
    }

    var body: some View {
        if let video = playerVM.currentVideoItem, playerVM.player.currentItem != nil {
            HStack(spacing: 0) {
                if placement == .expanded || video.title.cleanedVideoTitle.textWidth < 155 {
                    if let artwork = ThumbnailRemovingBlackBorders.image(for: video)  {
                        Image(uiImage: artwork)
                            .resizable()
                            .scaledToFit()
                            .frame(height: 30)
                            .clipShape(.rect(cornerRadius: 5))
                            .padding(.trailing, 4)
                    }
                }

                Text(video.title.cleanedVideoTitle)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .font(.system(size: 15))

                Button {
                    if playerVM.isPlaying {
                        playerVM.pausePlayer()
                    } else {
                        playerVM.playPlayer()
                    }
                } label: {
                    Image(systemName: playerVM.isPlaying ? "pause.fill" : "play.fill")
                }
                .buttonStyle(PressScaleButtonStyle())

                if isExpanded {
                    Button {
                        playerVM.seekForward()
                    } label: {
                        Image(systemName: "10.arrow.trianglehead.clockwise")
                    }
                    .buttonStyle(PressScaleButtonStyle())
                }
            }
            .padding(.leading, 16)
            .padding(.trailing, 6)
            .contentShape(Rectangle())
            .matchedTransitionSourceIfAvailable(
                id: "mini-\(video.id)",
                in: transitionNamespace
            )
            .onTapGesture {
                presentVideo(video.id)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .updating($reachedOpenThreshold) { value, state, _ in
                        guard value.translation.height < -30,
                              abs(value.translation.height) > abs(value.translation.width) else {
                            return
                        }

                        state = true
                    }
            )
            .onChange(of: reachedOpenThreshold) { _, newValue in
                if newValue {
                    presentVideo(video.id)
                }
            }
        }
    }

    private func presentVideo(_ videoID: String) {
        let sourceID = "mini-\(videoID)"
        navigationStore.videoTransitionSourceID = sourceID
        navigationStore.presentedVideo = VideoSheetDestination(
            id: videoID,
            sourceID: sourceID,
            dismissesToMiniPlayer: true
        )
    }
}
