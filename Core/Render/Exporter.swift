import Foundation
import CoreImage
import ImageIO
import UIKit

enum ExportError: Error {
    case cannotLoad
    case cannotEncode
}

/// Ekspor resolusi penuh. Dipanggil dari thread latar.
enum Exporter {

    /// Merender seluruh langkah pada foto asli resolusi penuh.
    static func renderFull(doc: ProjectDocument, store: ProjectStore) throws -> CIImage {
        guard let base = ImageLoader.ciImage(url: store.originalURL(for: doc)) else {
            throw ExportError.cannotLoad
        }
        let assets = store.assetResolver(for: doc.id)
        return RenderEngine.shared.render(base: base, state: doc.state, pending: nil, assets: assets,
                                          includeLiveObjects: true)
    }

    /// Menghasilkan data berkas (JPEG atau PNG). `watermark` = teks "Dibuat dengan ..." (boleh nil).
    static func exportData(doc: ProjectDocument,
                           store: ProjectStore,
                           format: ExportFormat,
                           watermark: String?) throws -> Data {
        var image = try renderFull(doc: doc, store: store)
        if let text = watermark, !text.isEmpty {
            image = addWatermark(text, to: image)
        }
        let extent = image.extent
        if extent.isEmpty || extent.isInfinite { throw ExportError.cannotEncode }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let context = RenderEngine.shared.context

        if format.isPNG {
            if let data = context.pngRepresentation(of: image, format: .RGBA8, colorSpace: colorSpace, options: [:]) {
                return data
            }
            throw ExportError.cannotEncode
        }

        // JPEG tidak mendukung transparansi: rata dengan latar putih.
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1)).cropped(to: extent)
        let flat = image.composited(over: white).cropped(to: extent)
        let key = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        let options: [CIImageRepresentationOption: Any] = [key: format.quality]
        if let data = context.jpegRepresentation(of: flat, colorSpace: colorSpace, options: options) {
            return data
        }
        throw ExportError.cannotEncode
    }

    /// PNG (RGBA 8-bit, sRGB) dari citra, transparansi dipertahankan.
    static func pngData(of image: CIImage) throws -> Data {
        let extent = image.extent
        if extent.isEmpty || extent.isInfinite { throw ExportError.cannotEncode }
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        if let data = RenderEngine.shared.context.pngRepresentation(of: image, format: .RGBA8,
                                                                    colorSpace: colorSpace, options: [:]) {
            return data
        }
        throw ExportError.cannotEncode
    }

    /// Memangkas ke kotak `box` (pecahan 0...1, titik asal kiri atas) ditambah ruang kosong `padding`
    /// (pecahan sisi terpanjang kotak). Hasil berextent mulai dari (0, 0).
    static func cropped(_ image: CIImage, toNormalized box: CGRect, padding: CGFloat) -> CIImage {
        let e = image.extent
        if e.isEmpty || e.isInfinite { return image }
        let pad = max(box.width * e.width, box.height * e.height) * padding
        var rect = CGRect(x: e.minX + box.minX * e.width,
                          y: e.minY + (1.0 - box.maxY) * e.height,
                          width: box.width * e.width,
                          height: box.height * e.height)
        rect = rect.insetBy(dx: -pad, dy: -pad).intersection(e)
        if rect.isEmpty || rect.isNull { return image }
        return image.cropped(to: rect).fkNormalized()
    }

    /// Memperkecil bila sisi terpanjang melebihi `maxPixel` (tidak pernah memperbesar).
    static func fitted(_ image: CIImage, maxPixel: CGFloat) -> CIImage {
        let e = image.extent
        let longest = max(e.width, e.height)
        if e.isEmpty || e.isInfinite || longest <= maxPixel { return image }
        let scale = maxPixel / longest
        return image.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).fkNormalized()
    }

    /// PNG kecil untuk daftar (sisi terpanjang `maxPixel`).
    static func thumbnailPNG(of image: CIImage, maxPixel: CGFloat) -> Data? {
        let small = fitted(image, maxPixel: maxPixel)
        guard let cg = RenderEngine.shared.makeCGImage(small) else { return nil }
        return UIImage(cgImage: cg).pngData()
    }

    /// Menulis data ke berkas sementara agar bisa dibagikan atau disimpan.
    static func writeTemporaryFile(_ data: Data, baseName: String, ext: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("export-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var safe = baseName.replacingOccurrences(of: "/", with: "-")
        if safe.isEmpty { safe = "FotoKu" }
        let url = dir.appendingPathComponent(safe + "." + ext)
        try data.write(to: url, options: [.atomic])
        return url
    }

    /// Teks kecil di pojok kanan bawah.
    static func addWatermark(_ text: String, to image: CIImage) -> CIImage {
        let extent = image.extent
        let fontSize = max(12.0, extent.width * 0.028)
        let font = UIFont.systemFont(ofSize: fontSize, weight: .semibold)
        let shadow = NSShadow()
        shadow.shadowColor = UIColor.black.withAlphaComponent(0.6)
        shadow.shadowOffset = CGSize(width: 0, height: fontSize * 0.06)
        shadow.shadowBlurRadius = fontSize * 0.12
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: UIColor.white.withAlphaComponent(0.92),
            .shadow: shadow
        ]
        let attributed = NSAttributedString(string: text, attributes: attrs)
        let textSize = attributed.size()
        let pad = fontSize * 0.6
        let size = CGSize(width: ceil(textSize.width + pad * 2), height: ceil(textSize.height + pad * 2))
        if size.width > extent.width { return image }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)
        let strip = renderer.image { _ in
            attributed.draw(at: CGPoint(x: pad, y: pad))
        }
        guard let cg = strip.cgImage else { return image }
        let layer = CIImage(cgImage: cg).transformed(
            by: CGAffineTransform(translationX: extent.maxX - size.width - pad * 0.5,
                                  y: extent.minY + pad * 0.5))
        return layer.composited(over: image).cropped(to: extent)
    }
}
