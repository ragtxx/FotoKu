import Foundation
import ImageIO
import CoreImage
import UIKit
import UniformTypeIdentifiers

/// Pembacaan gambar lewat ImageIO: ukuran, thumbnail dengan orientasi EXIF diterapkan,
/// dan metadata GPS. Foto besar tidak pernah didekode penuh bila tidak perlu.
enum ImageLoader {

    static func pixelSize(source: CGImageSource) -> CGSize? {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] else {
            return nil
        }
        let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue ?? 0
        let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue ?? 0
        let orientation = (props[kCGImagePropertyOrientation] as? NSNumber)?.intValue ?? 1
        if w <= 0 || h <= 0 { return nil }
        if orientation >= 5 && orientation <= 8 {
            return CGSize(width: h, height: w)
        }
        return CGSize(width: w, height: h)
    }

    static func pixelSize(url: URL) -> CGSize? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return pixelSize(source: src)
    }

    /// Thumbnail dengan orientasi diterapkan, sisi terpanjang paling banyak `maxPixel`.
    static func thumbnail(source: CGImageSource, maxPixel: Int) -> CGImage? {
        // Jangan pernah memperbesar: batasi pada sisi terpanjang gambar asli.
        var limit = maxPixel
        if let size = pixelSize(source: source) {
            limit = min(maxPixel, Int(max(size.width, size.height)))
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: max(limit, 1)
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    static func thumbnail(url: URL, maxPixel: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return thumbnail(source: src, maxPixel: maxPixel)
    }

    /// Citra Core Image resolusi penuh (dimuat malas), orientasi EXIF diterapkan.
    static func ciImage(url: URL) -> CIImage? {
        let options: [CIImageOption: Any] = [.applyOrientationProperty: true]
        return CIImage(contentsOf: url, options: options)
    }

    static func gpsCoordinate(source: CGImageSource) -> (Double, Double)? {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
              let lat = (gps[kCGImagePropertyGPSLatitude] as? NSNumber)?.doubleValue,
              let lon = (gps[kCGImagePropertyGPSLongitude] as? NSNumber)?.doubleValue else {
            return nil
        }
        let latRef = (gps[kCGImagePropertyGPSLatitudeRef] as? String) ?? "N"
        let lonRef = (gps[kCGImagePropertyGPSLongitudeRef] as? String) ?? "E"
        return (latRef == "S" ? -lat : lat, lonRef == "W" ? -lon : lon)
    }

    /// Ekstensi berkas yang cocok dengan jenis data gambar (jpg, heic, png, ...).
    static func fileExtension(source: CGImageSource) -> String {
        if let cfType = CGImageSourceGetType(source) {
            let identifier = cfType as String
            if let type = UTType(identifier), let ext = type.preferredFilenameExtension {
                // "jpeg" -> "jpg" supaya nama berkas lebih lazim.
                return ext == "jpeg" ? "jpg" : ext
            }
        }
        return "jpg"
    }

    static func jpegData(from image: CGImage, quality: Double) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            return nil
        }
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        if !CGImageDestinationFinalize(dest) { return nil }
        return data as Data
    }

    /// Memperkecil CGImage (mis. untuk thumbnail proyek).
    static func downscaled(_ image: CGImage, maxPixel: Int) -> UIImage {
        let w = CGFloat(image.width)
        let h = CGFloat(image.height)
        let longSide = max(w, h)
        let scale = longSide > CGFloat(maxPixel) ? CGFloat(maxPixel) / longSide : 1.0
        let size = CGSize(width: max(1, (w * scale).rounded()), height: max(1, (h * scale).rounded()))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        return renderer.image { _ in
            UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
        }
    }
}
