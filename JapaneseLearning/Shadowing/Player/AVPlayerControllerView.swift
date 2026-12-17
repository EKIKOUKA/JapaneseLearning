//
//  AVPlayerControllerView.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/11/24.
//

import SwiftUI
import AVKit

private struct PodcastPlayerArtwork: View {
    var image: UIImage? = nil

    var body: some View {
        GeometryReader { geometry in
            if let image {
                DetailArtworkCover(artwork: image, width: geometry.size.width, height: geometry.size.height)
                    .id(image)
            } else {
                Color.black.overlay {
                    Image(systemName: "waveform").foregroundStyle(.white)
                }
            }
        }
    }
}

@MainActor
final class NativePlayerHostController: UIViewController {
    private(set) var embeddedPlayer: AVPlayerViewController?
    private let artworkHost = UIHostingController(rootView: PodcastPlayerArtwork())
    private var podcastArtwork: UIImage?

    func updatePodcastArtwork(image: UIImage?) {
        if podcastArtwork !== image {
            podcastArtwork = image
            artworkHost.rootView = PodcastPlayerArtwork(image: image)
        }
        guard let player = embeddedPlayer, let overlay = player.contentOverlayView else {
            detachArtwork()
            return
        }
        if artworkHost.parent !== player || artworkHost.view.superview !== overlay {
            detachArtwork()
            player.addChild(artworkHost)
            let artworkView = artworkHost.view!
            artworkView.backgroundColor = .clear
            artworkHost.safeAreaRegions = []
            artworkView.frame = overlay.bounds
            artworkView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            artworkView.isUserInteractionEnabled = false
            artworkView.accessibilityElementsHidden = true
            overlay.addSubview(artworkView)
            artworkHost.didMove(toParent: player)
        }
    }

    private func detachArtwork() {
        guard artworkHost.parent != nil else { return }
        artworkHost.willMove(toParent: nil)
        artworkHost.view.removeFromSuperview()
        artworkHost.removeFromParent()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if let overlay = embeddedPlayer?.contentOverlayView,
           artworkHost.view.superview !== overlay {
            updatePodcastArtwork(image: podcastArtwork)
        }
    }

    func attach(_ player: AVPlayerViewController) {
        embeddedPlayer = player
        addChild(player)
        player.view.frame = view.bounds
        player.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(player.view)
        player.didMove(toParent: self)
    }

    func detach() {
        detachArtwork()
        guard let player = embeddedPlayer else { return }
        if player.parent === self {
            player.willMove(toParent: nil)
            player.view.removeFromSuperview()
            player.removeFromParent()
        }
        embeddedPlayer = nil
    }
}

// 再生状態は AVPlayer に保持し、表示用コントローラーは画面ごとに生成する。
struct AVPlayerControllerView: UIViewControllerRepresentable {
    let player: AVPlayer
    var podcastArtwork: UIImage?
    @Environment(SettingsStore.self) private var settingsStore

    func makeUIViewController(context: Context) -> NativePlayerHostController {
        let controller = AVPlayerViewController()
        controller.player = player
        controller.view.backgroundColor = .clear
        controller.showsPlaybackControls = true
        controller.canStartPictureInPictureAutomaticallyFromInline = false
        controller.updatesNowPlayingInfoCenter = false
        controller.videoGravity = .resizeAspect
        let host = NativePlayerHostController()
        host.view.backgroundColor = .clear
        host.attach(controller)
        host.updatePodcastArtwork(image: podcastArtwork)
        controller.player?.allowsExternalPlayback = true
        controller.allowsPictureInPicturePlayback = settingsStore.videoAllowsPictureInPicturePlayback
        return host
    }

    func updateUIViewController(_ host: NativePlayerHostController, context: Context) {
        host.updatePodcastArtwork(image: podcastArtwork)
        host.embeddedPlayer?.allowsPictureInPicturePlayback = settingsStore.videoAllowsPictureInPicturePlayback
    }

    static func dismantleUIViewController(_ host: NativePlayerHostController, coordinator: ()) {
        host.detach()
    }
}
