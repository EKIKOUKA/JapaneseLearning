import SafariServices
import SwiftUI

struct PodcastBrowserPage: Identifiable, UIViewControllerRepresentable {
    let url: URL
    var id: URL { url }

    func makeUIViewController(context: Context) -> SFSafariViewController {
        SFSafariViewController(url: url)
    }

    func updateUIViewController(_ controller: SFSafariViewController, context: Context) {}
}
