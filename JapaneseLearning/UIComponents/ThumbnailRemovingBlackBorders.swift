//
//  ThumbnailRemovingBlackBorders.swift
//  JapaneseLearning
//
//  Created by Makoto on 2026/11/28.
//

import UIKit

@MainActor
enum ThumbnailRemovingBlackBorders {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 80
        cache.totalCostLimit = 32 * 1024 * 1024
        
        return cache
    }()

    static func image(for video: VideoItem) -> UIImage? {
        let key = "\(video.id).\(video.thumbnailRefreshID)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        
        guard let url = AppGroupThumbnailStorage.existingFileURL(for: video.id),
              let original = UIImage(contentsOfFile: url.path) else { return nil }

        let result = removingBlackBorders(from: original) ?? original
        let cost = result.cgImage.map { $0.bytesPerRow * $0.height } ?? 0
        cache.setObject(result, forKey: key, cost: cost)
        
        return result
    }

    private static func removingBlackBorders(from image: UIImage) -> UIImage? {
        guard image.imageOrientation == .up, let source = image.cgImage else { return nil }

        let horizontal = blackInsets(in: source, vertical: false)
        let vertical = blackInsets(in: source, vertical: true)
        guard horizontal.start + horizontal.end + vertical.start + vertical.end > 0,
              let cropped = source.cropping(to: CGRect(
                  x: horizontal.start, y: vertical.start,
                  width: source.width - horizontal.start - horizontal.end,
                  height: source.height - vertical.start - vertical.end
              )) else { return nil }
        
        return UIImage(cgImage: cropped, scale: image.scale, orientation: .up)
    }

    private static func blackInsets(in source: CGImage, vertical: Bool) -> (start: Int, end: Int) {
        // 検出方向は原寸のままにし、黒帯の境界を画素単位で調べる。
        let width = vertical ? min(source.width, 160) : source.width
        let height = vertical ? source.height : min(source.height, 120)
        guard width >= 32, height >= 16,
              let context = CGContext(
                  data: nil, width: width, height: height, bitsPerComponent: 8,
                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                      CGBitmapInfo.byteOrder32Big.rawValue
              ), let data = context.data else { return (0, 0) }

        context.interpolationQuality = .none
        context.draw(source, in: CGRect(x: 0, y: 0, width: width, height: height))
        let pixels = data.assumingMemoryBound(to: UInt8.self)

        func nearBlackRatio(at position: Int) -> Double {
            let length = vertical ? width : height
            // 反対方向の黒帯が判定に入らないよう、中央部分を調べる。
            let samples = (length / 4)..<(length - length / 4)
            var count = 0
            for sample in samples {
                let x = vertical ? sample : position
                let y = vertical ? position : sample
                let index = y * context.bytesPerRow + x * 4
                if pixels[index + 3] >= 250,
                   pixels[index] <= 24, pixels[index + 1] <= 24, pixels[index + 2] <= 24 {
                    count += 1
                }
            }
            
            return Double(count) / Double(samples.count)
        }

        func borderCandidate(fromStart: Bool) -> (size: Int, clearBoundary: Bool, visibleContent: Bool) {
            let length = vertical ? height : width
            func ratio(_ offset: Int) -> Double {
                nearBlackRatio(at: fromStart ? offset : length - 1 - offset)
            }
            
            let limit = length / 4
            var edge = 0
            while edge < limit, ratio(edge) >= 0.95 {
                edge += 1
            }
            guard edge > 0, edge < limit else { return (0, false, false) }

            let innerRatios = (edge..<(edge + 3)).map { ratio($0) }
            
            return (
                edge,
                innerRatios.allSatisfy { $0 <= 0.75 },
                innerRatios.allSatisfy { $0 <= 0.92 }
            )
        }

        let start = borderCandidate(fromStart: true)
        let end = borderCandidate(fromStart: false)
        // 両端に黒帯があれば、暗い被写体に接する側も判定に含める。
        let paired = start.size >= 2 && end.size >= 2 &&
            start.visibleContent && end.visibleContent &&
            (start.clearBoundary || end.clearBoundary ||
             abs(start.size - end.size) <= max(2, min(start.size, end.size) / 4))
        
        return (start.clearBoundary || paired ? start.size : 0,
                end.clearBoundary || paired ? end.size : 0)
    }
}
