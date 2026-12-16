import Foundation
import CoreImage
import CoreGraphics

/// Tabel warna 3D (CIColorCubeWithColorSpace) yang dibuat lewat kode, dengan cache.
/// Dipakai efek yang memetakan warna piksel ke warna lain (Heat Map, X-ray, dll.).
enum ColorCube {
    private static var cache: [String: Data] = [:]
    private static let lock = NSLock()

    static func data(key: String, dimension: Int, map: (Double, Double, Double) -> (Double, Double, Double)) -> Data {
        lock.lock()
        let cached = cache[key]
        lock.unlock()
        if let d = cached { return d }

        var floats = [Float](repeating: 0, count: dimension * dimension * dimension * 4)
        let denom = Double(dimension - 1)
        var i = 0
        for b in 0..<dimension {
            for g in 0..<dimension {
                for r in 0..<dimension {
                    let out = map(Double(r) / denom, Double(g) / denom, Double(b) / denom)
                    floats[i] = Float(fkClamp(out.0, 0, 1))
                    floats[i + 1] = Float(fkClamp(out.1, 0, 1))
                    floats[i + 2] = Float(fkClamp(out.2, 0, 1))
                    floats[i + 3] = 1
                    i += 4
                }
            }
        }
        let result = floats.withUnsafeBufferPointer { Data(buffer: $0) }
        lock.lock()
        cache[key] = result
        lock.unlock()
        return result
    }

    static func apply(_ img: CIImage, key: String, dimension: Int = 16,
                      map: (Double, Double, Double) -> (Double, Double, Double)) -> CIImage {
        let cube = data(key: key, dimension: dimension, map: map)
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        return img.fk("CIColorCubeWithColorSpace", [
            "inputCubeDimension": dimension,
            "inputCubeData": cube,
            "inputColorSpace": space
        ])
    }

    /// Interpolasi linear antar titik warna (t di 0...1).
    static func gradient(_ stops: [(Double, Double, Double)], _ t: Double) -> (Double, Double, Double) {
        if stops.isEmpty { return (t, t, t) }
        if stops.count == 1 { return stops[0] }
        let x = fkClamp(t, 0, 1) * Double(stops.count - 1)
        let lower = min(Int(x), stops.count - 2)
        let f = x - Double(lower)
        let a = stops[lower]
        let b = stops[lower + 1]
        return (a.0 + (b.0 - a.0) * f, a.1 + (b.1 - a.1) * f, a.2 + (b.2 - a.2) * f)
    }

    static func luminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        return 0.299 * r + 0.587 * g + 0.114 * b
    }
}
