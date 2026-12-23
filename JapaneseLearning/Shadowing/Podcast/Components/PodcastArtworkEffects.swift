import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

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
