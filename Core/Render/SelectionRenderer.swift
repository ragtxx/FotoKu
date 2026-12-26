import CoreImage
import CoreGraphics
import UIKit

/// Membuat mask seleksi dari `SelectionSpec`: citra abu-abu opak, putih = terpilih, hitam = tidak.
/// Nilai abu-abu dibaca apa adanya (tanpa manajemen warna) sebagai bobot campuran.
/// Juga membuat lapisan merah transparan untuk menampilkan seleksi di atas kanvas.
enum SelectionRenderer {

    /// Sisi terpanjang mask (piksel). Foto yang lebih besar memakai mask yang diperkecil lalu diperbesar.
    static let maxMaskSide: CGFloat = 2048

    /// Kelembutan tepi maksimum (pecahan sisi terpendek mask) ketika `feather` = 1.
    static let maxFeatherFraction: Double = 0.05

    private struct CacheEntry {
        let spec: SelectionSpec
        let width: Int
        let height: Int
        let image: CIImage
    }

    private static let cacheLock = NSLock()
    private static var cache: [CacheEntry] = []
    private static let cacheLimit = 4

    // MARK: Ukuran

    static func maskSize(for extent: CGRect) -> (width: Int, height: Int) {
        let longest = max(extent.width, extent.height)
        let scale: CGFloat = longest > maxMaskSide ? maxMaskSide / longest : 1.0
        let w = max(1, Int((extent.width * scale).rounded()))
        let h = max(1, Int((extent.height * scale).rounded()))
        return (w, h)
    }

    // MARK: Mask

    /// Mask seukuran `extent` (putih = terpilih), atau nil bila seleksi tidak punya isi.
    static func maskImage(for spec: SelectionSpec, extent: CGRect, assets: AssetResolver?) -> CIImage? {
        if !spec.hasContent { return nil }
        if extent.isEmpty || extent.isInfinite { return nil }
        let size = maskSize(for: extent)

        var small: CIImage? = cachedMask(spec, size.width, size.height)
        if small == nil {
            if let built = buildMask(spec, width: size.width, height: size.height, assets: assets) {
                small = built.image
                if built.complete {
                    storeMask(spec, size.width, size.height, built.image)
                }
            }
        }
        guard let mask = small else { return nil }

        let sx = extent.width / CGFloat(size.width)
        let sy = extent.height / CGFloat(size.height)
        var t = CGAffineTransform(scaleX: sx, y: sy)
        t = t.concatenating(CGAffineTransform(translationX: extent.minX, y: extent.minY))
        return mask.transformed(by: t).cropped(to: extent)
    }

    private static func cachedMask(_ spec: SelectionSpec, _ w: Int, _ h: Int) -> CIImage? {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        for entry in cache {
            if entry.width == w && entry.height == h && entry.spec == spec {
                return entry.image
            }
        }
        return nil
    }

    private static func storeMask(_ spec: SelectionSpec, _ w: Int, _ h: Int, _ image: CIImage) {
        cacheLock.lock()
        defer { cacheLock.unlock() }
        cache.append(CacheEntry(spec: spec, width: w, height: h, image: image))
        if cache.count > cacheLimit {
            cache.removeFirst()
        }
    }

    /// Menggambar dasar + coretan ke konteks abu-abu (tanpa balik dan tanpa haluskan tepi).
    /// `complete` false bila mask dasar tidak bisa dimuat. `hasAddedStroke` true bila ada coretan tambah.
    private static func rasterize(_ spec: SelectionSpec, width: Int, height: Int,
                                  assets: AssetResolver?) -> (ctx: CGContext, complete: Bool, hasAddedStroke: Bool)? {
        let space = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return nil
        }
        let w = CGFloat(width)
        let h = CGFloat(height)
        let full = CGRect(x: 0, y: 0, width: w, height: h)

        // Awal: semua hitam (tidak terpilih).
        ctx.setFillColor(gray: 0.0, alpha: 1.0)
        ctx.fill(full)

        var complete = true
        if let id = spec.baseMaskID {
            complete = false
            if let resolver = assets, let baseCI = resolver(id) {
                let e = baseCI.extent
                if !e.isEmpty && !e.isInfinite {
                    let moved = baseCI.fkNormalized()
                    let fit = moved.transformed(by: CGAffineTransform(scaleX: w / e.width, y: h / e.height))
                    ctx.interpolationQuality = CGInterpolationQuality.high
                    if let cg = RenderEngine.shared.context.createCGImage(fit, from: full) {
                        ctx.draw(cg, in: full)
                        complete = true
                    }
                }
            }
        }

        var hasAddedStroke = false
        for stroke in spec.strokes {
            if stroke.points.isEmpty { continue }
            let adding = stroke.kind != StrokeKind.eraser
            if adding { hasAddedStroke = true }
            PaintRenderer.drawSelectionStroke(stroke, in: ctx, width: w, height: h, add: adding)
        }
        return (ctx, complete, hasAddedStroke)
    }

    /// Menggambar mask pada resolusi `width` x `height`. `complete` false bila mask dasar
    /// tidak bisa dimuat (hasil tidak disimpan di cache supaya dicoba lagi nanti).
    private static func buildMask(_ spec: SelectionSpec, width: Int, height: Int,
                                  assets: AssetResolver?) -> (image: CIImage, complete: Bool)? {
        guard let raster = rasterize(spec, width: width, height: height, assets: assets) else { return nil }

        // Mask dasar hilang dan tidak ada coretan tambahan: anggap tidak ada seleksi
        // (lebih baik efek berlaku di seluruh foto daripada tidak terlihat sama sekali).
        if !raster.complete && !raster.hasAddedStroke { return nil }

        guard let cg = raster.ctx.makeImage() else { return nil }
        let full = CGRect(x: 0, y: 0, width: width, height: height)
        let options: [CIImageOption: Any] = [CIImageOption.colorSpace: NSNull()]
        var mask = CIImage(cgImage: cg, options: options)
        if spec.invert {
            mask = mask.fk("CIColorInvert")
        }
        if spec.feather > 0.001 {
            let radius = fkClamp(spec.feather, 0, 1) * maxFeatherFraction * Double(min(width, height))
            mask = mask.fkBlurred(radius: radius)
        }
        return (mask.cropped(to: full), raster.complete)
    }

    /// Mask datar (8-bit) berisi dasar + coretan + balik, pada resolusi tertentu. Haluskan tepi
    /// tidak ikut dihitung (nilainya tetap disimpan terpisah di `feather`). Dipakai saat
    /// menggabungkan seleksi baru dengan yang lama.
    static func flattenedMask(_ spec: SelectionSpec, width: Int, height: Int, assets: AssetResolver?) -> GrayMask? {
        guard let raster = rasterize(spec, width: width, height: height, assets: assets),
              let mask = MaskCodec.grayMask(fromContext: raster.ctx) else { return nil }
        return spec.invert ? MaskCodec.inverted(mask) : mask
    }

    // MARK: Lapisan tampilan

    /// Lapisan merah transparan (RGBA) berukuran `size` piksel; area terpilih berwarna merah.
    /// nil bila seleksi tidak punya isi.
    static func overlayImage(for spec: SelectionSpec, size: CGSize, assets: AssetResolver?,
                             context: CIContext) -> UIImage? {
        let w = max(1.0, size.width.rounded())
        let h = max(1.0, size.height.rounded())
        let extent = CGRect(x: 0, y: 0, width: w, height: h)
        guard let mask = maskImage(for: spec, extent: extent, assets: assets) else { return nil }

        // Alfa = nilai mask * 0.5; warna tetap merah. Nilai mask dipakai apa adanya.
        let zero = CIVector(x: 0, y: 0, z: 0, w: 0)
        let tinted = mask.fk("CIColorMatrix", [
            "inputRVector": zero,
            "inputGVector": zero,
            "inputBVector": zero,
            "inputAVector": CIVector(x: 0.5, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0.95, y: 0.2, z: 0.25, w: 0)
        ])
        guard let cg = context.createCGImage(tinted.cropped(to: extent), from: extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}
