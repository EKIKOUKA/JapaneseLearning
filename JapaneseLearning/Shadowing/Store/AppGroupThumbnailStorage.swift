import Foundation

/// メインアプリと Live Activity が、プレーヤーの種類に関係なく同じサムネイルを参照する。
enum AppGroupThumbnailStorage {
    static let groupIdentifier = "group.com.makoto.JapaneseLearning"

    private static var directoryURL: URL? {
        guard let containerURL = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: groupIdentifier
        ) else {
            return nil
        }

        let directoryURL = containerURL.appendingPathComponent("Thumbnails", isDirectory: true)
        try? FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        return directoryURL
    }

    static func fileURL(for videoID: String) -> URL? {
        directoryURL?.appendingPathComponent("\(videoID).jpg", isDirectory: false)
    }

    static func existingFileURL(for videoID: String) -> URL? {
        guard let url = fileURL(for: videoID),
              let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              (attributes[.size] as? NSNumber)?.intValue ?? 0 > 0 else {
            return nil
        }
        return url
    }
}
