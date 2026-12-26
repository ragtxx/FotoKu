import Foundation
import CoreGraphics

/// Tongkat ajaib: memilih area yang warnanya mirip dengan titik yang diketuk (isi-banjir 4 arah).
enum MagicWand {

    /// Jarak warna RGB (0...441) yang masih dianggap "mirip" untuk toleransi 0...1.
    static func threshold(forTolerance tolerance: Double) -> Double {
        return 10.0 + fkClamp(tolerance, 0.0, 1.0) * 170.0
    }

    /// - Parameters:
    ///   - rgba: piksel RGBA 8-bit, baris pertama = atas gambar.
    ///   - seedX, seedY: piksel awal (di luar batas dipotong ke tepi).
    ///   - tolerance: 0...1.
    /// - Returns: mask 8-bit (255 = terpilih) seukuran gambar, atau nil bila data tidak sah.
    static func select(rgba: [UInt8], width: Int, height: Int, seedX: Int, seedY: Int,
                       tolerance: Double) -> GrayMask? {
        let total = width * height
        if width < 1 || height < 1 || rgba.count < total * 4 { return nil }
        let sx = min(max(seedX, 0), width - 1)
        let sy = min(max(seedY, 0), height - 1)
        let seed = sy * width + sx

        let seedR = Int(rgba[seed * 4])
        let seedG = Int(rgba[seed * 4 + 1])
        let seedB = Int(rgba[seed * 4 + 2])
        let limitDistance = threshold(forTolerance: tolerance)
        let limit = Int(limitDistance * limitDistance)

        var mask = [UInt8](repeating: 0, count: total)
        var stack: [Int32] = []
        stack.reserveCapacity(4096)
        mask[seed] = 255
        stack.append(Int32(seed))

        func visit(_ n: Int) {
            if mask[n] != 0 { return }
            let i = n * 4
            let dr = Int(rgba[i]) - seedR
            let dg = Int(rgba[i + 1]) - seedG
            let db = Int(rgba[i + 2]) - seedB
            if dr * dr + dg * dg + db * db <= limit {
                mask[n] = 255
                stack.append(Int32(n))
            }
        }

        while let item = stack.popLast() {
            let current = Int(item)
            let x = current % width
            let y = current / width
            if x > 0 { visit(current - 1) }
            if x < width - 1 { visit(current + 1) }
            if y > 0 { visit(current - width) }
            if y < height - 1 { visit(current + width) }
        }
        return GrayMask(bytes: mask, width: width, height: height)
    }
}
