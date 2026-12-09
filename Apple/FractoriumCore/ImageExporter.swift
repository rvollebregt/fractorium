import CoreGraphics
import Foundation
import ImageIO

public enum ImageExporter {
    public static func write(_ image: FinalImage, format: ImageFormat, transparent: Bool, inkPaper: InkColor? = nil, jpegQuality: Double = 0.95, to url: URL) throws {
        let transparentOutput = transparent && format.supportsTransparency
        let prepared = transparentOutput ? straightAlpha(image, inkPaper: inkPaper) : image
        let cgImage = try makeImage(prepared, format: format, transparent: transparentOutput)
        guard let destination = CGImageDestinationCreateWithURL(url as CFURL, format.typeIdentifier, 1, nil) else {
            throw FractoriumError.imageEncodingFailed("Could not create \(url.path).")
        }
        let properties = format == .jpeg ? [kCGImageDestinationLossyCompressionQuality: jpegQuality] as CFDictionary : nil
        CGImageDestinationAddImage(destination, cgImage, properties)
        guard CGImageDestinationFinalize(destination) else {
            throw FractoriumError.imageEncodingFailed("Could not write \(url.path).")
        }
    }

    static func straightAlpha(_ image: FinalImage, inkPaper: InkColor?) -> FinalImage {
        var rgba = image.rgba
        let paper = inkPaper.map { [Float($0.red), Float($0.green), Float($0.blue)] }
        for i in stride(from: 0, to: rgba.count, by: 4) {
            let pixel = Array(rgba[i..<i + 4])
            let converted = paper.map { inkPixel(pixel, paper: $0) } ?? unpremultiplied(pixel)
            rgba.replaceSubrange(i..<i + 4, with: converted)
        }
        return FinalImage(width: image.width, height: image.height, rgba: rgba)
    }

    static func unpremultiplied(_ pixel: [Float]) -> [Float] {
        let alpha = min(max(pixel[3], 0), 1)
        guard alpha > 1e-4 else { return [0, 0, 0, 0] }
        return pixel[0..<3].map { min($0 / alpha, 1) } + [alpha]
    }

    static func inkPixel(_ pixel: [Float], paper: [Float]) -> [Float] {
        let transmittance = (0..<3).map { min(max(pixel[$0] / max(paper[$0], 1e-4), 0), 1) }
        let alpha = 1 - (transmittance.min() ?? 1)
        guard alpha > 1e-4 else { return [0, 0, 0, 0] }
        let color = (0..<3).map { min(max((pixel[$0] - (1 - alpha) * paper[$0]) / alpha, 0), 1) }
        return color + [alpha]
    }

    static func makeImage(_ image: FinalImage, format: ImageFormat, transparent: Bool) throws -> CGImage {
        switch format {
        case .png, .jpeg: try integerImage(image, bits: 8, transparent: transparent)
        case .png16: try integerImage(image, bits: 16, transparent: transparent)
        case .exr: try floatImage(image, transparent: transparent)
        }
    }

    private static func integerImage(_ image: FinalImage, bits: Int, transparent: Bool) throws -> CGImage {
        let maximum = Float((1 << bits) - 1)
        let values = image.rgba.enumerated().map { index, value in
            index % 4 == 3 && !transparent ? maximum : min(max(value, 0), 1) * maximum
        }
        let data: Data = bits == 8
            ? Data(values.map { UInt8($0.rounded()) })
            : values.map { UInt16($0.rounded()).bigEndian }.withUnsafeBytes { Data($0) }
        let info = CGBitmapInfo(rawValue: (transparent ? CGImageAlphaInfo.last : CGImageAlphaInfo.noneSkipLast).rawValue | (bits == 16 ? CGBitmapInfo.byteOrder16Big.rawValue : 0))
        return try cgImage(image, data: data, bits: bits, info: info)
    }

    private static func floatImage(_ image: FinalImage, transparent: Bool) throws -> CGImage {
        let values = image.rgba.enumerated().map { index, value in index % 4 == 3 && !transparent ? 1 : value }
        let data = values.withUnsafeBytes { Data($0) }
        let info = CGBitmapInfo(rawValue: (transparent ? CGImageAlphaInfo.last : CGImageAlphaInfo.noneSkipLast).rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        return try cgImage(image, data: data, bits: 32, info: info, colorSpace: CGColorSpace(name: CGColorSpace.linearSRGB)!)
    }

    private static func cgImage(_ image: FinalImage, data: Data, bits: Int, info: CGBitmapInfo, colorSpace: CGColorSpace = CGColorSpace(name: CGColorSpace.sRGB)!) throws -> CGImage {
        guard let provider = CGDataProvider(data: data as CFData),
              let result = CGImage(
                width: image.width, height: image.height, bitsPerComponent: bits, bitsPerPixel: bits * 4,
                bytesPerRow: image.width * bits / 2, space: colorSpace, bitmapInfo: info, provider: provider,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else {
            throw FractoriumError.imageEncodingFailed("Could not create a \(bits)-bit image of \(image.width) × \(image.height) pixels.")
        }
        return result
    }
}
