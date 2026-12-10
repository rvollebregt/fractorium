import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public struct RenderedImage: Sendable {
    public let width: Int
    public let height: Int
    public let rgba: Data

    public init(width: Int, height: Int, rgba: Data) {
        self.width = width
        self.height = height
        self.rgba = rgba
    }

    public func cgImage() throws -> CGImage {
        guard let provider = CGDataProvider(data: rgba as CFData),
              let image = CGImage(
                width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                space: CGColorSpace(name: CGColorSpace.sRGB)!,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else {
            throw FractoriumError.imageEncodingFailed("Could not create an image of \(width) × \(height) pixels.")
        }
        return image
    }

    public func writePNG(to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw FractoriumError.imageEncodingFailed("Could not create \(url.path).")
        }
        CGImageDestinationAddImage(destination, try cgImage(), nil)
        guard CGImageDestinationFinalize(destination) else {
            throw FractoriumError.imageEncodingFailed("Could not write \(url.path).")
        }
    }
}

extension RenderedImage {
    public func jpegData(quality: Double = 0.85) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw FractoriumError.imageEncodingFailed("Could not create a JPEG encoder.")
        }
        CGImageDestinationAddImage(destination, try cgImage(), [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination) else {
            throw FractoriumError.imageEncodingFailed("Could not encode the JPEG image.")
        }
        return data as Data
    }

    public static func contactSheet(_ images: [RenderedImage], columns: Int, cellSize: Int) throws -> RenderedImage {
        let rows = max(1, (images.count + columns - 1) / columns)
        let width = columns * cellSize, height = rows * cellSize
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw FractoriumError.imageEncodingFailed("Could not create the contact sheet.")
        }
        context.setFillColor(gray: 0.08, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        for (index, image) in images.enumerated() {
            let cell = CGRect(x: (index % columns) * cellSize, y: height - (index / columns + 1) * cellSize, width: cellSize, height: cellSize)
            context.draw(try image.cgImage(), in: Self.fitted(image, in: cell.insetBy(dx: 4, dy: 4)))
        }
        guard let data = context.data else { throw FractoriumError.imageEncodingFailed("The contact sheet has no pixels.") }
        return RenderedImage(width: width, height: height, rgba: Data(bytes: data, count: width * height * 4))
    }

    private static func fitted(_ image: RenderedImage, in cell: CGRect) -> CGRect {
        let scale = min(cell.width / CGFloat(image.width), cell.height / CGFloat(image.height))
        let size = CGSize(width: CGFloat(image.width) * scale, height: CGFloat(image.height) * scale)
        return CGRect(x: cell.midX - size.width / 2, y: cell.midY - size.height / 2, width: size.width, height: size.height)
    }
}
