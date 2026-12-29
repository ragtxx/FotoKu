import CoreImage
import CoreGraphics
import UIKit

/// Pembaca dan penulis piksel untuk langkah retouch yang dihitung di CPU (warp, mata merah).
///
/// Hanya bagian kecil foto yang dibaca ("tambalan"): dirender dari citra, diubah di CPU, lalu
/// ditempelkan kembali dengan menimpa kotak yang sama. Bagian foto di luar kotak tidak disentuh.
/// Piksel berupa RGBA 8-bit premultiplied dalam ruang warna sRGB; baris pertama = atas gambar.
enum PixelPatch {

    /// Kotak piksel bilangan bulat (titik asal kiri atas, y ke bawah).
    struct Region: Equatable {
        var x: Int
        var y: Int
        var width: Int
        var height: Int
    }

    private static let colorSpace: CGColorSpace = {
        return CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    }()

    /// Memotong `region` agar berada di dalam gambar berukuran `width` x `height`. nil bila tidak ada sisa.
    static func clamp(_ region: Region, width: Int, height: Int) -> Region? {
        let x0 = max(0, region.x)
        let y0 = max(0, region.y)
        let x1 = min(width, region.x + region.width)
        let y1 = min(height, region.y + region.height)
        if x1 <= x0 || y1 <= y0 { return nil }
        return Region(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }

    /// Ukuran gambar dalam piksel bulat; nil bila extent tidak wajar.
    static func pixelSize(of image: CIImage) -> (width: Int, height: Int)? {
        let e = image.extent
        if e.isEmpty || e.isInfinite || e.isNull { return nil }
        let w = Int(e.width.rounded())
        let h = Int(e.height.rounded())
        if w < 1 || h < 1 { return nil }
        return (w, h)
    }

    // MARK: Membaca

    /// Piksel `region` (koordinat y ke bawah) dari citra. nil bila gagal dirender.
    static func read(_ image: CIImage, region: Region, context: CIContext) -> [UInt8]? {
        let e = image.extent
        if e.isEmpty || e.isInfinite || e.isNull { return nil }
        if region.width < 1 || region.height < 1 { return nil }
        let rect = CGRect(x: e.minX + CGFloat(region.x),
                          y: e.maxY - CGFloat(region.y + region.height),
                          width: CGFloat(region.width),
                          height: CGFloat(region.height))
        guard let cg = context.createCGImage(image, from: rect) else { return nil }
        if cg.width != region.width || cg.height != region.height { return nil }
        return rgbaBytes(of: cg)
    }

    /// Piksel RGBA 8-bit premultiplied (sRGB) dari gambar, tanpa padding baris.
    static func rgbaBytes(of image: CGImage) -> [UInt8]? {
        let w = image.width
        let h = image.height
        if w < 1 || h < 1 { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        var ok = false
        bytes.withUnsafeMutableBytes { raw in
            guard let base = raw.baseAddress,
                  let ctx = CGContext(data: base, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: colorSpace,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return
            }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            ok = true
        }
        return ok ? bytes : nil
    }

    // MARK: Menulis

    /// Citra dari piksel RGBA 8-bit premultiplied (sRGB). Extent mulai di (0, 0).
    static func image(fromRGBA bytes: [UInt8], width: Int, height: Int) -> CIImage? {
        if width < 1 || height < 1 || bytes.count < width * height * 4 { return nil }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: width * 4, space: colorSpace, bitmapInfo: info,
                               provider: provider, decode: nil, shouldInterpolate: false,
                               intent: CGColorRenderingIntent.defaultIntent) else {
            return nil
        }
        return CIImage(cgImage: cg)
    }

    /// Menimpa kotak `region` pada `image` dengan `patch` (extent mulai di (0, 0), ukuran sama dengan kotak).
    /// Piksel di luar kotak tetap persis seperti semula.
    static func replacing(_ region: Region, in image: CIImage, with patch: CIImage) -> CIImage {
        let e = image.extent
        if e.isEmpty || e.isInfinite || e.isNull { return image }
        let originX = e.minX + CGFloat(region.x)
        let originY = e.maxY - CGFloat(region.y + region.height)
        let rect = CGRect(x: originX, y: originY, width: CGFloat(region.width), height: CGFloat(region.height))
        let moved = patch.transformed(by: CGAffineTransform(translationX: originX, y: originY))
        let black = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: e)
        let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1)).cropped(to: rect)
        let mask = white.composited(over: black)
        return moved.clampedToExtent().fkMasked(background: image, mask: mask).cropped(to: e)
    }
}
