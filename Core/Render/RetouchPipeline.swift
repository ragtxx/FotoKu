import CoreImage
import CoreGraphics
import Foundation

/// Langkah retouch selain warp: klon, kuas riwayat, dan perbaikan mata merah.
/// Klon dan kuas riwayat memakai mask coretan lalu `CIBlendWithMask`; mata merah mengubah
/// tambalan piksel kecil di sekitar titik yang diketuk.
enum RetouchPipeline {

    // MARK: Mask coretan

    private struct MaskEntry {
        let strokes: [StrokeSpec]
        let width: Int
        let height: Int
        let image: CIImage
    }

    private static let maskLock = NSLock()
    private static var maskCache: [MaskEntry] = []
    private static let maskCacheLimit = 8

    /// Mask abu-abu opak seukuran `extent` (putih = terkena kuas), dikali `strength` (0...1).
    /// nil bila tidak ada coretan atau kekuatannya nol. Nilai abu-abu dipakai apa adanya (tanpa manajemen warna).
    static func strokeMask(_ strokes: [StrokeSpec], extent: CGRect, strength: Double) -> CIImage? {
        var hasPoints = false
        for stroke in strokes {
            if !stroke.points.isEmpty { hasPoints = true }
        }
        if !hasPoints || extent.isEmpty || extent.isInfinite { return nil }
        let amount = fkClamp(strength, 0.0, 1.0)
        if amount <= 0.0 { return nil }

        let size = SelectionRenderer.maskSize(for: extent)
        var small = cachedMask(strokes, size.width, size.height)
        if small == nil {
            small = buildMask(strokes, size.width, size.height)
            if let built = small {
                storeMask(strokes, size.width, size.height, built)
            }
        }
        guard let base = small else { return nil }

        let sx = extent.width / CGFloat(size.width)
        let sy = extent.height / CGFloat(size.height)
        var t = CGAffineTransform(scaleX: sx, y: sy)
        t = t.concatenating(CGAffineTransform(translationX: extent.minX, y: extent.minY))
        var mask = base.transformed(by: t).cropped(to: extent)

        if amount < 0.999 {
            let k = CGFloat(amount)
            mask = mask.fk("CIColorMatrix", [
                "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: k, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: k, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ])
        }
        return mask
    }

    private static func cachedMask(_ strokes: [StrokeSpec], _ width: Int, _ height: Int) -> CIImage? {
        maskLock.lock()
        defer { maskLock.unlock() }
        for entry in maskCache {
            if entry.width == width && entry.height == height && entry.strokes == strokes {
                return entry.image
            }
        }
        return nil
    }

    private static func storeMask(_ strokes: [StrokeSpec], _ width: Int, _ height: Int, _ image: CIImage) {
        maskLock.lock()
        defer { maskLock.unlock() }
        maskCache.append(MaskEntry(strokes: strokes, width: width, height: height, image: image))
        if maskCache.count > maskCacheLimit {
            maskCache.removeFirst()
        }
    }

    private static func buildMask(_ strokes: [StrokeSpec], _ width: Int, _ height: Int) -> CIImage? {
        let space = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.none.rawValue) else {
            return nil
        }
        let w = CGFloat(width)
        let h = CGFloat(height)
        ctx.setFillColor(gray: 0.0, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        for stroke in strokes {
            if stroke.points.isEmpty { continue }
            PaintRenderer.drawSelectionStroke(stroke, in: ctx, width: w, height: h, add: true)
        }
        guard let cg = ctx.makeImage() else { return nil }
        let options: [CIImageOption: Any] = [CIImageOption.colorSpace: NSNull()]
        return CIImage(cgImage: cg, options: options)
    }

    // MARK: Klon

    /// Menyalin bagian foto lain ke area yang dilukis. Titik sumber = titik tujuan + (offsetX x lebar, offsetY x tinggi),
    /// dengan y ke bawah. Sumber diambil dari citra sebelum langkah ini.
    static func clone(_ spec: RetouchSpec, to image: CIImage) -> CIImage {
        let extent = image.extent
        if extent.isEmpty || extent.isInfinite { return image }
        guard let mask = strokeMask(spec.strokes, extent: extent, strength: spec.strength) else { return image }
        let dx = spec.offsetX * Double(extent.width)
        let dy = -spec.offsetY * Double(extent.height)     // Core Image: y ke atas
        if abs(dx) < 0.5 && abs(dy) < 0.5 { return image }
        let shift = CGAffineTransform(translationX: CGFloat(-dx), y: CGFloat(-dy))
        let source = image.clampedToExtent().transformed(by: shift).cropped(to: extent)
        return source.fkMasked(background: image, mask: mask).cropped(to: extent)
    }

    // MARK: Kuas riwayat

    /// Memulihkan area yang dilukis ke `source` (hasil setelah beberapa langkah sebelumnya).
    /// Tanpa efek bila ukuran sumber tidak sama dengan ukuran citra sekarang.
    static func historyPaint(_ spec: RetouchSpec, source: CIImage, to image: CIImage) -> CIImage {
        let extent = image.extent
        let sourceExtent = source.extent
        if extent.isEmpty || extent.isInfinite || sourceExtent.isEmpty || sourceExtent.isInfinite { return image }
        if abs(sourceExtent.width - extent.width) > 0.5 || abs(sourceExtent.height - extent.height) > 0.5 {
            return image
        }
        guard let mask = strokeMask(spec.strokes, extent: extent, strength: spec.strength) else { return image }
        let aligned = source.fkNormalized().cropped(to: extent)
        return aligned.fkMasked(background: image, mask: mask).cropped(to: extent)
    }

    /// Sumber kuas riwayat sah bila ia keadaan sebelum langkah ke-`stepIndex` (atau lebih awal) dan tidak ada
    /// langkah geometri di antaranya (potong, putar, cermin, ubah ukuran, bingkai mengubah letak piksel).
    static func historySourceIsValid(steps: [EditStep], stepIndex: Int, sourceCount: Int) -> Bool {
        if sourceCount < 0 || stepIndex < 0 || stepIndex > steps.count || sourceCount > stepIndex {
            return false
        }
        if sourceCount == stepIndex { return true }
        for i in sourceCount..<stepIndex {
            if steps[i].isGeometric { return false }
        }
        return true
    }

    // MARK: Mata merah

    /// Memperbaiki mata merah di setiap titik langkah. Hanya tambalan kecil di sekitar titik yang dibaca dan ditulis.
    static func fixRedEye(_ spec: RetouchSpec, in image: CIImage, context: CIContext) -> CIImage {
        guard let size = PixelPatch.pixelSize(of: image) else { return image }
        let shortSide = Double(min(size.width, size.height))
        var result = image
        for spot in spec.spots {
            if !spot.x.isFinite || !spot.y.isFinite || !spot.radius.isFinite { continue }
            let radius = max(2.0, spot.radius * shortSide)
            let cx = spot.x * Double(size.width)
            let cy = spot.y * Double(size.height)      // y ke bawah
            let left = Int((cx - radius).rounded(FloatingPointRoundingRule.down)) - 1
            let top = Int((cy - radius).rounded(FloatingPointRoundingRule.down)) - 1
            let side = Int((radius * 2.0).rounded(FloatingPointRoundingRule.up)) + 3
            let wanted = PixelPatch.Region(x: left, y: top, width: side, height: side)
            guard let region = PixelPatch.clamp(wanted, width: size.width, height: size.height),
                  var bytes = PixelPatch.read(result, region: region, context: context) else {
                continue
            }
            let changed = correctRedEye(&bytes, region: region, centerX: cx, centerY: cy, radius: radius)
            if !changed { continue }
            if let patch = PixelPatch.image(fromRGBA: bytes, width: region.width, height: region.height) {
                result = PixelPatch.replacing(region, in: result, with: patch)
            }
        }
        return result
    }

    /// Mengurangi warna merah pada piksel yang jelas kemerahan di dalam lingkaran (pusat dan jari-jari dalam piksel gambar).
    /// Kulit dan warna lain tidak ikut berubah karena hanya piksel dengan merah jauh di atas rata-rata hijau dan biru
    /// yang diperbaiki. Piksel yang tidak pekat dilewati. Mengembalikan true bila ada piksel yang berubah.
    @discardableResult
    static func correctRedEye(_ bytes: inout [UInt8], region: PixelPatch.Region,
                              centerX: Double, centerY: Double, radius: Double) -> Bool {
        let w = region.width
        let h = region.height
        if w < 1 || h < 1 || radius <= 0.0 || bytes.count < w * h * 4 { return false }
        var changed = false
        for r in 0..<h {
            let py = Double(region.y + r) + 0.5
            for c in 0..<w {
                let o = (r * w + c) * 4
                if bytes[o + 3] != 255 { continue }
                let px = Double(region.x + c) + 0.5
                let dx = px - centerX
                let dy = py - centerY
                let dist = (dx * dx + dy * dy).squareRoot() / radius
                if dist >= 1.0 { continue }
                // Penuh di 60% bagian dalam, memudar sampai tepi lingkaran.
                let weight = min(1.0, (1.0 - dist) / 0.4)

                let red = Double(bytes[o])
                let green = Double(bytes[o + 1])
                let blue = Double(bytes[o + 2])
                let other = (green + blue) / 2.0
                let ratio = red / (other + 1.0)
                let redness = min(max((ratio - 1.7) / 0.7, 0.0), 1.0)
                let amount = redness * weight
                if amount <= 0.0 { continue }
                let target = other * 0.85
                if target >= red { continue }
                let corrected = red + (target - red) * amount
                let value = UInt8(min(max(corrected + 0.5, 0.0), 255.0))
                if value != bytes[o] {
                    bytes[o] = value
                    changed = true
                }
            }
        }
        return changed
    }
}
