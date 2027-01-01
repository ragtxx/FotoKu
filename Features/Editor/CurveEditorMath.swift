import CoreGraphics

/// Hitungan geometri editor kurva, dipisah dari tampilan supaya bisa diuji.
/// Pada grafik, y kurva makin besar makin ke atas; pada layar, y makin besar makin ke bawah.
enum CurveEditorMath {

    /// Posisi layar sebuah titik kurva di dalam kotak `size`.
    static func screenPoint(_ p: CurvePoint, size: CGSize) -> CGPoint {
        return CGPoint(x: CGFloat(p.x) * size.width, y: (1 - CGFloat(p.y)) * size.height)
    }

    /// Titik kurva untuk posisi layar `screen` (dibatasi ke 0...1).
    static func curvePoint(at screen: CGPoint, size: CGSize) -> CurvePoint {
        let w = max(size.width, 1)
        let h = max(size.height, 1)
        return CurvePoint(x: fkClamp(Double(screen.x / w), 0, 1),
                          y: fkClamp(Double(1 - screen.y / h), 0, 1))
    }

    /// Indeks titik kontrol yang paling dekat dengan `screen` dan masih dalam jarak `radius`.
    static func nearestIndex(_ points: [CurvePoint], to screen: CGPoint, size: CGSize,
                             radius: CGFloat) -> Int? {
        var best: Int? = nil
        var bestDistance = radius * radius
        for (i, p) in points.enumerated() {
            let s = screenPoint(p, size: size)
            let d = (s.x - screen.x) * (s.x - screen.x) + (s.y - screen.y) * (s.y - screen.y)
            if d <= bestDistance {
                best = i
                bestDistance = d
            }
        }
        return best
    }

    /// Memindahkan titik `index` ke posisi layar baru. Titik ujung hanya naik-turun; titik di antaranya
    /// tidak boleh melewati tetangganya (jarak x minimal `minGap`).
    static func moved(_ points: [CurvePoint], index: Int, to screen: CGPoint, size: CGSize,
                      minGap: Double = 0.04) -> [CurvePoint] {
        var out = points
        if index < 0 || index >= out.count { return out }
        let target = curvePoint(at: screen, size: size)
        var x = target.x
        if index == 0 || index == out.count - 1 {
            x = out[index].x
        } else {
            let low = out[index - 1].x + minGap
            let high = out[index + 1].x - minGap
            x = min(max(x, low), max(low, high))
        }
        out[index] = CurvePoint(x: x, y: target.y)
        return out
    }
}
