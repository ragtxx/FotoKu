import CoreGraphics
import CoreImage
import CoreVideo
import UIKit

/// Mask 8-bit satu kanal (0 = tidak terpilih, 255 = terpilih). Baris pertama = bagian atas gambar.
struct GrayMask: Equatable {
    var bytes: [UInt8]
    var width: Int
    var height: Int
}

/// Pembantu mengubah mask antar bentuk: buffer piksel Vision, bitmap, dan berkas PNG.
/// Semuanya dikerjakan di CPU dengan nilai apa adanya, tanpa manajemen warna.
enum MaskCodec {

    // MARK: Dari buffer piksel (Vision)

    /// Mengubah buffer satu kanal (8-bit atau float 32-bit) menjadi mask 8-bit.
    static func grayMask(from buffer: CVPixelBuffer) -> GrayMask? {
        CVPixelBufferLockBaseAddress(buffer, CVPixelBufferLockFlags.readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, CVPixelBufferLockFlags.readOnly) }

        let w = CVPixelBufferGetWidth(buffer)
        let h = CVPixelBufferGetHeight(buffer)
        if w < 1 || h < 1 { return nil }
        guard let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
        let format = CVPixelBufferGetPixelFormatType(buffer)

        var out = [UInt8](repeating: 0, count: w * h)
        if format == kCVPixelFormatType_OneComponent8 {
            for y in 0..<h {
                let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: UInt8.self)
                for x in 0..<w {
                    out[y * w + x] = row[x]
                }
            }
        } else if format == kCVPixelFormatType_OneComponent32Float {
            for y in 0..<h {
                let row = base.advanced(by: y * rowBytes).assumingMemoryBound(to: Float.self)
                for x in 0..<w {
                    let v = row[x]
                    if v.isNaN { continue }
                    let c = min(max(v, 0.0), 1.0)
                    out[y * w + x] = UInt8(c * 255.0 + 0.5)
                }
            }
        } else {
            return nil
        }
        return GrayMask(bytes: out, width: w, height: h)
    }

    // MARK: Dari bitmap

    /// Salinan isi konteks abu-abu 8-bit (tanpa padding baris).
    static func grayMask(fromContext ctx: CGContext) -> GrayMask? {
        guard let data = ctx.data else { return nil }
        let w = ctx.width
        let h = ctx.height
        let rowBytes = ctx.bytesPerRow
        if w < 1 || h < 1 || ctx.bitsPerPixel != 8 { return nil }
        var out = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            let row = data.advanced(by: y * rowBytes).assumingMemoryBound(to: UInt8.self)
            for x in 0..<w {
                out[y * w + x] = row[x]
            }
        }
        return GrayMask(bytes: out, width: w, height: h)
    }

    /// Piksel RGBA 8-bit (premultiplied) dari gambar, ukuran apa adanya. Baris pertama = atas.
    static func rgbaBytes(of image: CGImage) -> [UInt8]? {
        let w = image.width
        let h = image.height
        if w < 1 || h < 1 { return nil }
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        var ok = false
        bytes.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return
            }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            ok = true
        }
        return ok ? bytes : nil
    }

    // MARK: Ke gambar

    static func cgImage(from mask: GrayMask) -> CGImage? {
        if mask.width < 1 || mask.height < 1 || mask.bytes.count < mask.width * mask.height { return nil }
        guard let provider = CGDataProvider(data: Data(mask.bytes) as CFData) else { return nil }
        return CGImage(width: mask.width, height: mask.height, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: mask.width, space: CGColorSpaceCreateDeviceGray(),
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true,
                       intent: CGColorRenderingIntent.defaultIntent)
    }

    /// PNG RGB (ruang warna sRGB, r = g = b = nilai mask). Ditandai sRGB agar pembacaan ulang
    /// lewat Core Image (yang mengelola warna) mengembalikan nilai yang sama.
    static func pngData(from mask: GrayMask) -> Data? {
        let n = mask.width * mask.height
        if n < 1 || mask.bytes.count < n { return nil }
        var rgba = [UInt8](repeating: 255, count: n * 4)
        for i in 0..<n {
            let v = mask.bytes[i]
            rgba[i * 4] = v
            rgba[i * 4 + 1] = v
            rgba[i * 4 + 2] = v
        }
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        guard let cg = CGImage(width: mask.width, height: mask.height, bitsPerComponent: 8, bitsPerPixel: 32,
                               bytesPerRow: mask.width * 4, space: space,
                               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true,
                               intent: CGColorRenderingIntent.defaultIntent) else { return nil }
        return UIImage(cgImage: cg).pngData()
    }

    // MARK: Operasi

    /// Mengubah ukuran mask dengan interpolasi bilinear (dihitung sendiri di CPU, hasilnya pasti).
    static func resized(_ mask: GrayMask, width: Int, height: Int) -> GrayMask? {
        if width < 1 || height < 1 { return nil }
        if mask.width == width && mask.height == height { return mask }
        let sw = mask.width
        let sh = mask.height
        if sw < 1 || sh < 1 || mask.bytes.count < sw * sh { return nil }

        // Indeks dan bobot kolom dihitung sekali.
        var x0s = [Int](repeating: 0, count: width)
        var x1s = [Int](repeating: 0, count: width)
        var xWeights = [Double](repeating: 0, count: width)
        let xScale = Double(sw) / Double(width)
        for x in 0..<width {
            let fx = (Double(x) + 0.5) * xScale - 0.5
            let cx = min(max(fx, 0.0), Double(sw - 1))
            let i0 = Int(cx.rounded(FloatingPointRoundingRule.down))
            x0s[x] = i0
            x1s[x] = min(i0 + 1, sw - 1)
            xWeights[x] = cx - Double(i0)
        }

        var out = [UInt8](repeating: 0, count: width * height)
        let yScale = Double(sh) / Double(height)
        for y in 0..<height {
            let fy = (Double(y) + 0.5) * yScale - 0.5
            let cy = min(max(fy, 0.0), Double(sh - 1))
            let j0 = Int(cy.rounded(FloatingPointRoundingRule.down))
            let j1 = min(j0 + 1, sh - 1)
            let wy = cy - Double(j0)
            for x in 0..<width {
                let a = Double(mask.bytes[j0 * sw + x0s[x]])
                let b = Double(mask.bytes[j0 * sw + x1s[x]])
                let c = Double(mask.bytes[j1 * sw + x0s[x]])
                let d = Double(mask.bytes[j1 * sw + x1s[x]])
                let top = a + (b - a) * xWeights[x]
                let bottom = c + (d - c) * xWeights[x]
                let value = top + (bottom - top) * wy + 0.5
                out[y * width + x] = UInt8(min(max(value, 0.0), 255.0))
            }
        }
        return GrayMask(bytes: out, width: width, height: height)
    }

    /// Gabungan dua mask berukuran sama (nilai terbesar per piksel).
    static func union(_ a: GrayMask, _ b: GrayMask) -> GrayMask? {
        if a.width != b.width || a.height != b.height { return nil }
        let n = a.width * a.height
        if a.bytes.count < n || b.bytes.count < n { return nil }
        var out = a.bytes
        for i in 0..<n {
            if b.bytes[i] > out[i] { out[i] = b.bytes[i] }
        }
        return GrayMask(bytes: out, width: a.width, height: a.height)
    }

    static func inverted(_ mask: GrayMask) -> GrayMask {
        var out = mask.bytes
        for i in 0..<out.count {
            out[i] = 255 - out[i]
        }
        return GrayMask(bytes: out, width: mask.width, height: mask.height)
    }

    /// Pecahan piksel yang terpilih (nilai di atas 127), 0...1.
    static func coverage(of mask: GrayMask) -> Double {
        let n = mask.width * mask.height
        if n < 1 || mask.bytes.count < n { return 0 }
        var count = 0
        for i in 0..<n {
            if mask.bytes[i] > 127 { count += 1 }
        }
        return Double(count) / Double(n)
    }

    /// Mask dianggap berisi subjek bila minimal 0,1% pikselnya terpilih.
    static func hasSubject(_ mask: GrayMask) -> Bool {
        return coverage(of: mask) > 0.001
    }

    // MARK: Batas bagian yang tidak transparan

    /// Kotak (pecahan 0...1, titik asal kiri atas) yang melingkupi piksel dengan alfa di atas `threshold`.
    /// nil bila seluruh gambar transparan. Gambar besar diperkecil dulu agar cepat.
    static func opaqueBounds(of image: CGImage, threshold: UInt8 = 8) -> CGRect? {
        let longest = max(image.width, image.height)
        let scale: CGFloat = longest > 512 ? 512.0 / CGFloat(longest) : 1.0
        let w = max(1, Int((CGFloat(image.width) * scale).rounded()))
        let h = max(1, Int((CGFloat(image.height) * scale).rounded()))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        var ok = false
        bytes.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                      bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return
            }
            ctx.interpolationQuality = CGInterpolationQuality.medium
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            ok = true
        }
        if !ok { return nil }

        var minX = w
        var minY = h
        var maxX = -1
        var maxY = -1
        for y in 0..<h {
            for x in 0..<w {
                if bytes[(y * w + x) * 4 + 3] > threshold {
                    if x < minX { minX = x }
                    if x > maxX { maxX = x }
                    if y < minY { minY = y }
                    if y > maxY { maxY = y }
                }
            }
        }
        if maxX < 0 || maxY < 0 { return nil }
        let fw = CGFloat(w)
        let fh = CGFloat(h)
        return CGRect(x: CGFloat(minX) / fw, y: CGFloat(minY) / fh,
                      width: CGFloat(maxX - minX + 1) / fw, height: CGFloat(maxY - minY + 1) / fh)
    }
}
