import CoreGraphics

enum CropHandle {
    case move
    case topLeft
    case top
    case topRight
    case right
    case bottomRight
    case bottom
    case bottomLeft
    case left
}

/// Perhitungan murni untuk alat potong (mudah diuji). Semua rect memakai koordinat
/// ternormalisasi 0...1 terhadap bingkai gambar, sumbu y ke bawah.
enum CropMath {
    static let minSize: CGFloat = 0.06

    /// Persegi (dalam koordinat ternormalisasi) terbesar yang masih berada di dalam gambar
    /// yang sudah diluruskan sebesar `angleDegrees`. Hanya bergantung pada rasio gambar.
    static func inscribedBounds(imageAspect: CGFloat, angleDegrees: Double) -> CGRect {
        let theta = CGFloat(abs(angleDegrees)) * CGFloat.pi / 180.0
        let c = cos(theta)
        let s = sin(theta)
        let w = max(imageAspect, 0.01)
        let h: CGFloat = 1.0
        let d1 = w * c + h * s
        let d2 = w * s + h * c
        var scale: CGFloat = 1.0
        if d1 > 0 { scale = min(scale, w / d1) }
        if d2 > 0 { scale = min(scale, h / d2) }
        scale = max(0.05, min(1.0, scale))
        return CGRect(x: (1.0 - scale) / 2.0, y: (1.0 - scale) / 2.0, width: scale, height: scale)
    }

    /// Rect terbesar dengan rasio piksel `aspect` (lebar/tinggi) di dalam `bounds`, di tengah.
    static func fit(aspect: CGFloat, imageAspect: CGFloat, in bounds: CGRect) -> CGRect {
        let rn = max(aspect, 0.01) / max(imageAspect, 0.01)
        var w = bounds.width
        var h = w / rn
        if h > bounds.height {
            h = bounds.height
            w = h * rn
        }
        return CGRect(x: bounds.midX - w / 2.0, y: bounds.midY - h / 2.0, width: w, height: h)
    }

    /// Mengecilkan (menjaga rasio) lalu menggeser rect agar berada di dalam bounds.
    static func constrain(_ r: CGRect, to bounds: CGRect) -> CGRect {
        var w = max(r.width, minSize)
        var h = max(r.height, minSize)
        let f = min(1.0, bounds.width / w, bounds.height / h)
        w *= f
        h *= f
        let x = min(max(r.midX - w / 2.0, bounds.minX), bounds.maxX - w)
        let y = min(max(r.midY - h / 2.0, bounds.minY), bounds.maxY - h)
        return CGRect(x: x, y: y, width: w, height: h)
    }

    /// Rect baru setelah `handle` diseret sejauh (dx, dy) (satuan ternormalisasi).
    /// `ratio` = lebar/tinggi ternormalisasi bila proporsi dikunci, nil bila bebas.
    static func adjust(start: CGRect, handle: CropHandle, dx: CGFloat, dy: CGFloat,
                       bounds: CGRect, ratio: CGFloat?) -> CGRect {
        if handle == .move {
            var r = start
            r.origin.x = min(max(start.minX + dx, bounds.minX), bounds.maxX - start.width)
            r.origin.y = min(max(start.minY + dy, bounds.minY), bounds.maxY - start.height)
            return r
        }

        let movesLeft = (handle == .topLeft || handle == .left || handle == .bottomLeft)
        let movesRight = (handle == .topRight || handle == .right || handle == .bottomRight)
        let movesTop = (handle == .topLeft || handle == .top || handle == .topRight)
        let movesBottom = (handle == .bottomLeft || handle == .bottom || handle == .bottomRight)

        var left = start.minX
        var right = start.maxX
        var top = start.minY
        var bottom = start.maxY
        if movesLeft { left = max(bounds.minX, min(start.minX + dx, start.maxX - minSize)) }
        if movesRight { right = min(bounds.maxX, max(start.maxX + dx, start.minX + minSize)) }
        if movesTop { top = max(bounds.minY, min(start.minY + dy, start.maxY - minSize)) }
        if movesBottom { bottom = min(bounds.maxY, max(start.maxY + dy, start.minY + minSize)) }

        guard let rn = ratio, rn > 0 else {
            return CGRect(x: left, y: top, width: right - left, height: bottom - top)
        }

        // Proporsi terkunci: sisi yang berlawanan menjadi jangkar.
        let anchorX: CGFloat? = movesLeft ? start.maxX : (movesRight ? start.minX : nil)
        let anchorY: CGFloat? = movesTop ? start.maxY : (movesBottom ? start.minY : nil)
        let dirX: CGFloat = movesLeft ? -1.0 : 1.0
        let dirY: CGFloat = movesTop ? -1.0 : 1.0

        if let ax = anchorX, let ay = anchorY {
            let px = movesLeft ? left : right
            let py = movesTop ? top : bottom
            var w = max(abs(px - ax), minSize)
            var h = max(abs(py - ay), minSize)
            if w > h * rn {
                h = w / rn
            } else {
                w = h * rn
            }
            let availW = dirX > 0 ? bounds.maxX - ax : ax - bounds.minX
            let availH = dirY > 0 ? bounds.maxY - ay : ay - bounds.minY
            let f = min(1.0, availW / w, availH / h)
            w *= f
            h *= f
            return CGRect(x: dirX > 0 ? ax : ax - w, y: dirY > 0 ? ay : ay - h, width: w, height: h)
        }

        if let ax = anchorX {
            let edge = movesLeft ? left : right
            var w = max(abs(edge - ax), minSize)
            var h = w / rn
            let availW = dirX > 0 ? bounds.maxX - ax : ax - bounds.minX
            let availH = 2.0 * min(start.midY - bounds.minY, bounds.maxY - start.midY)
            let f = min(1.0, availW / w, availH / h)
            w *= f
            h *= f
            return CGRect(x: dirX > 0 ? ax : ax - w, y: start.midY - h / 2.0, width: w, height: h)
        }

        if let ay = anchorY {
            let edge = movesTop ? top : bottom
            var h = max(abs(edge - ay), minSize)
            var w = h * rn
            let availH = dirY > 0 ? bounds.maxY - ay : ay - bounds.minY
            let availW = 2.0 * min(start.midX - bounds.minX, bounds.maxX - start.midX)
            let f = min(1.0, availH / h, availW / w)
            w *= f
            h *= f
            return CGRect(x: start.midX - w / 2.0, y: dirY > 0 ? ay : ay - h, width: w, height: h)
        }

        return start
    }

    /// Menentukan bagian rect yang disentuh pada titik `p` (koordinat tampilan).
    static func hitTest(point p: CGPoint, rect: CGRect, corner: CGFloat, edge: CGFloat) -> CropHandle? {
        let nearLeft = abs(p.x - rect.minX) <= corner
        let nearRight = abs(p.x - rect.maxX) <= corner
        let nearTop = abs(p.y - rect.minY) <= corner
        let nearBottom = abs(p.y - rect.maxY) <= corner
        if nearLeft && nearTop { return .topLeft }
        if nearRight && nearTop { return .topRight }
        if nearLeft && nearBottom { return .bottomLeft }
        if nearRight && nearBottom { return .bottomRight }
        let withinX = p.x >= rect.minX - edge && p.x <= rect.maxX + edge
        let withinY = p.y >= rect.minY - edge && p.y <= rect.maxY + edge
        if abs(p.x - rect.minX) <= edge && withinY { return .left }
        if abs(p.x - rect.maxX) <= edge && withinY { return .right }
        if abs(p.y - rect.minY) <= edge && withinX { return .top }
        if abs(p.y - rect.maxY) <= edge && withinX { return .bottom }
        if rect.contains(p) { return .move }
        return nil
    }
}
