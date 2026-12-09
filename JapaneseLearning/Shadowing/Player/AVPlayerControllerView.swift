//
//  AVPlayerControllerView.swift
//  JapaneseLearning
//
//  Created by 宇都宮　誠 on 2026/11/24.
//

import SwiftUI
import AVKit

private final class PodcastPlayerArtworkView: UIImageView {
    private let fade: CAGradientLayer = {
        let mask = CAGradientLayer()
        mask.colors = [UIColor.black.cgColor, UIColor.black.cgColor,
                       UIColor.clear.cgColor, UIColor.clear.cgColor]
        mask.locations = [0, 0.5, 0.9, 1]

        return mask
    }()

    var fadesArtwork = false {
        didSet {
            guard fadesArtwork != oldValue else { return }
            layer.mask = fadesArtwork ? fade : nil
            setNeedsLayout()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard fadesArtwork else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        fade.frame = bounds
        CATransaction.commit()
    }
}

@MainActor
final class NativePlayerHostController: UIViewController {
    private(set) var embeddedPlayer: AVPlayerViewController?
    private let artworkView = PodcastPlayerArtworkView()
    private var showsPodcastArtwork = false
    private var podcastArtwork: UIImage?

    func updatePodcastArtwork(enabled: Bool, image: UIImage?) {
        showsPodcastArtwork = enabled
        podcastArtwork = enabled ? image : nil
        guard enabled, let overlay = embeddedPlayer?.contentOverlayView else {
            artworkView.removeFromSuperview()
            artworkView.image = nil
            return
        }

        if artworkView.superview !== overlay {
            artworkView.frame = overlay.bounds
            artworkView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            artworkView.contentMode = .scaleAspectFit
            artworkView.clipsToBounds = true
            artworkView.isUserInteractionEnabled = false
            artworkView.accessibilityElementsHidden = true
            overlay.addSubview(artworkView)
        }
        artworkView.image = image ?? UIImage(systemName: "waveform")?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
        artworkView.contentMode = image == nil ? .center : .scaleAspectFit
        artworkView.backgroundColor = image == nil ? .black : .clear
        artworkView.fadesArtwork = image != nil
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        if showsPodcastArtwork, let overlay = embeddedPlayer?.contentOverlayView,
           artworkView.superview !== overlay {
            updatePodcastArtwork(enabled: true, image: podcastArtwork)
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
        artworkView.removeFromSuperview()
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
    var usesPodcastArtwork = false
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
        host.updatePodcastArtwork(enabled: usesPodcastArtwork, image: podcastArtwork)
        controller.player?.allowsExternalPlayback = true
        controller.allowsPictureInPicturePlayback = settingsStore.videoAllowsPictureInPicturePlayback
        return host
    }

    func updateUIViewController(_ host: NativePlayerHostController, context: Context) {
        host.updatePodcastArtwork(enabled: usesPodcastArtwork, image: podcastArtwork)
        host.embeddedPlayer?.allowsPictureInPicturePlayback = settingsStore.videoAllowsPictureInPicturePlayback
    }

    static func dismantleUIViewController(_ host: NativePlayerHostController, coordinator: ()) {
        host.detach()
    }
}
