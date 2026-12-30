import CoreImage
import CoreGraphics

/// Operasi geometri. Koordinat Core Image berpusat di kiri-bawah (sumbu y ke atas);
/// parameter model memakai kiri-atas (sumbu y ke bawah), jadi ada konversi di `crop`.
enum GeometryPipeline {

    /// Putar searah jarum jam kelipatan 90 derajat.
    static func rotate90(_ turns: Int, _ img: CIImage) -> CIImage {
        let n = ((turns % 4) + 4) % 4
        if n == 0 { return img }
        let theta = -CGFloat(n) * CGFloat.pi / 2.0
        return img.transformed(by: CGAffineTransform(rotationAngle: theta)).fkNormalized()
    }

    static func flip(horizontal: Bool, vertical: Bool, _ img: CIImage) -> CIImage {
        var out = img
        let e = img.extent
        if horizontal {
            out = out.transformed(by: CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: e.width, ty: 0))
        }
        if vertical {
            out = out.transformed(by: CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: e.height))
        }
        return out.fkNormalized()
    }

    /// Putar dengan sudut bebas (derajat, searah jarum jam).
    static func rotateFree(_ p: RotateFreeParams, _ img: CIImage) -> CIImage {
        if abs(p.angle) < 0.001 { return img }
        let e = img.extent
        let rotated = img.transformed(by: aboutCenterTransform(angleDegrees: p.angle, extent: e))
        let target = (p.expand ? rotated.extent : e).integral
        var out = rotated
        if p.fill.a > 0.001 {
            let bg = CIImage(color: p.fill.ciColor).cropped(to: target)
            out = rotated.composited(over: bg)
        }
        return out.cropped(to: target).fkNormalized()
    }

    /// Luruskan (putar kecil di sekitar pusat) lalu potong.
    /// `rect` dinyatakan pecahan dari bingkai asli (kiri-atas, sumbu y ke bawah).
    static func crop(_ p: CropParams, _ img: CIImage) -> CIImage {
        let e = img.extent
        var work = img
        if abs(p.angle) > 0.001 {
            work = img.transformed(by: aboutCenterTransform(angleDegrees: p.angle, extent: e))
        }
        let w = e.width
        let h = e.height
        let rw = max(1.0, CGFloat(p.w) * w)
        let rh = max(1.0, CGFloat(p.h) * h)
        let rx = e.minX + CGFloat(p.x) * w
        let ry = e.minY + (1.0 - CGFloat(p.y)) * h - rh
        let rect = CGRect(x: rx, y: ry, width: rw, height: rh).integral
        return work.cropped(to: rect).fkNormalized()
    }

    static func resize(_ p: ResizeParams, _ img: CIImage) -> CIImage {
        let sx = max(0.01, p.sx)
        let sy = max(0.01, p.sy)
        if abs(sx - 1.0) < 0.0001 && abs(sy - 1.0) < 0.0001 { return img }
        let scaled = img.fk("CILanczosScaleTransform", [
            "inputScale": sy,
            "inputAspectRatio": sx / sy
        ])
        let e = scaled.extent
        let target = CGRect(x: e.minX, y: e.minY,
                            width: max(1.0, (e.width).rounded()),
                            height: max(1.0, (e.height).rounded()))
        return scaled.cropped(to: target).fkNormalized()
    }

    /// Perluas tepi dengan warna solid.
    static func border(_ p: BorderParams, _ img: CIImage) -> CIImage {
        let e = img.extent
        let m = min(e.width, e.height)
        let l = (CGFloat(p.left) * m).rounded()
        let t = (CGFloat(p.top) * m).rounded()
        let r = (CGFloat(p.right) * m).rounded()
        let b = (CGFloat(p.bottom) * m).rounded()
        if l + t + r + b < 0.5 { return img }
        let outRect = CGRect(x: e.minX - l, y: e.minY - b,
                             width: e.width + l + r, height: e.height + t + b)
        let bg = CIImage(color: p.color.ciColor).cropped(to: outRect)
        return img.composited(over: bg).cropped(to: outRect).fkNormalized()
    }

    // MARK: Perspektif

    /// Seberapa jauh sudut bergeser ke dalam pada nilai slider maksimum (pecahan lebar atau tinggi).
    static let perspectiveMaxInset: CGFloat = 0.3

    /// Empat sudut foto setelah perspektif, dalam koordinat Core Image (titik asal kiri-bawah, y ke atas).
    /// Urutan: kiri-atas, kanan-atas, kanan-bawah, kiri-bawah. Sudut hanya bergeser ke dalam bingkai.
    static func perspectiveCorners(_ p: PerspectiveParams, size: CGSize) -> [CGPoint] {
        let w = size.width
        let h = size.height
        let v = CGFloat(fkClamp(p.vertical, -1.0, 1.0))
        let k = CGFloat(fkClamp(p.horizontal, -1.0, 1.0))
        let m = perspectiveMaxInset
        let insetTop = max(v, 0) * m * w
        let insetBottom = max(-v, 0) * m * w
        let insetLeft = max(k, 0) * m * h
        let insetRight = max(-k, 0) * m * h
        return [
            CGPoint(x: insetTop, y: h - insetLeft),          // kiri-atas
            CGPoint(x: w - insetTop, y: h - insetRight),     // kanan-atas
            CGPoint(x: w - insetBottom, y: insetRight),      // kanan-bawah
            CGPoint(x: insetBottom, y: insetLeft)            // kiri-bawah
        ]
    }

    /// Menggeser sudut-sudut foto ke dalam (efek perspektif). Dengan `autoCrop`, hasilnya dipotong ke
    /// persegi panjang terbesar di dalam bentuk baru yang berperbandingan sama dengan foto semula;
    /// tanpa itu, bingkai tetap dan sudut yang kosong menjadi transparan.
    static func perspective(_ p: PerspectiveParams, _ img: CIImage) -> CIImage {
        if p.isIdentity { return img }
        let e = img.extent
        if e.isInfinite || e.isEmpty { return img }
        let corners = perspectiveCorners(p, size: e.size)
        let shifted = img.fk("CIPerspectiveTransform", [
            "inputTopLeft": CIVector(cgPoint: corners[0]),
            "inputTopRight": CIVector(cgPoint: corners[1]),
            "inputBottomRight": CIVector(cgPoint: corners[2]),
            "inputBottomLeft": CIVector(cgPoint: corners[3])
        ])
        // Filter membuat extent seukuran bentuk baru; bingkai asli dipertahankan di bawahnya.
        let empty = CIImage.fkSolid(RGBAColor.clear, rect: e)
        var out = shifted.composited(over: empty).cropped(to: e)
        if p.autoCrop {
            let r = inscribedRect(in: corners, frame: e.size)
            if r.width >= 1 && r.height >= 1 {
                out = out.cropped(to: r)
            }
        }
        return out.fkNormalized()
    }

    /// Persegi panjang sejajar sumbu terbesar yang seluruhnya berada di dalam segi empat cembung `quad`
    /// (urutan titik mengelilingi bentuk) dan berperbandingan lebar-tinggi sama dengan `frame`.
    /// Hasilnya berupa kotak berukuran bulat; titik asalnya mengikuti koordinat `quad`.
    static func inscribedRect(in quad: [CGPoint], frame: CGSize) -> CGRect {
        if quad.count < 3 || frame.width < 1 || frame.height < 1 { return CGRect.zero }
        var minX = quad[0].x
        var maxX = quad[0].x
        var minY = quad[0].y
        var maxY = quad[0].y
        for pt in quad {
            minX = min(minX, pt.x)
            maxX = max(maxX, pt.x)
            minY = min(minY, pt.y)
            maxY = max(maxY, pt.y)
        }
        let bounds = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        if bounds.width < 1 || bounds.height < 1 { return CGRect.zero }

        // Skala 1 = ukuran bingkai asli. Batas atas: kotak tidak boleh lebih besar dari kotak pembatas.
        var low: CGFloat = 0
        var high = min(bounds.width / frame.width, bounds.height / frame.height)
        // Keberhasilan bersifat monoton (kotak lebih kecil dengan pusat sama selalu ikut muat),
        // jadi pencarian biner cukup.
        if let whole = fitting(scale: high, quad: quad, frame: frame, bounds: bounds) {
            return roundedFit(whole, frame: frame, scale: high)
        }
        var best: CGPoint? = nil
        for _ in 0..<22 {
            let mid = (low + high) / 2
            if let center = fitting(scale: mid, quad: quad, frame: frame, bounds: bounds) {
                low = mid
                best = center
            } else {
                high = mid
            }
        }
        guard let center = best, low > 0 else { return CGRect.zero }
        // Sisakan sekitar 1,5 piksel supaya tepi miring yang agak lembut tidak ikut terpotong masuk.
        let margin = 3.0 / min(frame.width, frame.height)
        let safe = low * 0.995 - margin
        if safe * min(frame.width, frame.height) < 1 { return CGRect.zero }
        return roundedFit(center, frame: frame, scale: safe)
    }

    /// Mencari pusat kotak berskala `scale` yang keempat sudutnya berada di dalam `quad`.
    /// Memilih yang paling dekat dengan pusat kotak pembatas supaya hasilnya terasa seimbang.
    private static func fitting(scale: CGFloat, quad: [CGPoint], frame: CGSize, bounds: CGRect) -> CGPoint? {
        let halfW = scale * frame.width / 2
        let halfH = scale * frame.height / 2
        let x0 = bounds.minX + halfW
        let x1 = bounds.maxX - halfW
        let y0 = bounds.minY + halfH
        let y1 = bounds.maxY - halfH
        if x1 < x0 - 1e-6 || y1 < y0 - 1e-6 { return nil }
        let steps = 32
        var best: CGPoint? = nil
        var bestDistance = CGFloat.greatestFiniteMagnitude
        let mid = CGPoint(x: bounds.midX, y: bounds.midY)
        for i in 0...steps {
            let fx = CGFloat(i) / CGFloat(steps)
            let cx = x0 + (x1 - x0) * fx
            for j in 0...steps {
                let fy = CGFloat(j) / CGFloat(steps)
                let cy = y0 + (y1 - y0) * fy
                let d = (cx - mid.x) * (cx - mid.x) + (cy - mid.y) * (cy - mid.y)
                if d >= bestDistance { continue }
                let corners = [
                    CGPoint(x: cx - halfW, y: cy - halfH), CGPoint(x: cx + halfW, y: cy - halfH),
                    CGPoint(x: cx + halfW, y: cy + halfH), CGPoint(x: cx - halfW, y: cy + halfH)
                ]
                var inside = true
                for c in corners where !contains(quad, c) {
                    inside = false
                    break
                }
                if inside {
                    best = CGPoint(x: cx, y: cy)
                    bestDistance = d
                }
            }
        }
        return best
    }

    private static func roundedFit(_ center: CGPoint, frame: CGSize, scale: CGFloat) -> CGRect {
        let w = max(1.0, (scale * frame.width).rounded(.down))
        let h = max(1.0, (scale * frame.height).rounded(.down))
        return CGRect(x: (center.x - w / 2).rounded(), y: (center.y - h / 2).rounded(), width: w, height: h)
    }

    /// Apakah titik berada di dalam (atau tepat di tepi) poligon cembung. Arah putaran titik bebas.
    static func contains(_ polygon: [CGPoint], _ point: CGPoint) -> Bool {
        let n = polygon.count
        if n < 3 { return false }
        var positive = false
        var negative = false
        for i in 0..<n {
            let a = polygon[i]
            let b = polygon[(i + 1) % n]
            let cross = (b.x - a.x) * (point.y - a.y) - (b.y - a.y) * (point.x - a.x)
            if cross > 1e-6 { positive = true }
            if cross < -1e-6 { negative = true }
            if positive && negative { return false }
        }
        return true
    }

    // MARK: Skala, regang, putar

    /// Skala, regang, putar, dan geser isi foto di dalam bingkai yang sama. Bagian yang tidak tertutup
    /// menjadi transparan; bagian yang keluar bingkai terpotong. Urutan: regang dan skala pada sumbu
    /// foto, lalu putar di sekitar pusat, lalu geser.
    static func scaleRotate(_ p: ScaleRotateParams, _ img: CIImage) -> CIImage {
        if p.isIdentity { return img }
        let e = img.extent
        if e.isInfinite || e.isEmpty { return img }
        let sx = CGFloat(fkClamp(p.scale * p.stretchX, 0.02, 20.0))
        let sy = CGFloat(fkClamp(p.scale * p.stretchY, 0.02, 20.0))
        let theta = -CGFloat(p.angle) * CGFloat.pi / 180.0
        // Sumbu y Core Image menghadap ke atas, jadi geser ke bawah berarti dikurangkan.
        var t = CGAffineTransform(translationX: e.midX + CGFloat(p.offsetX) * e.width,
                                  y: e.midY - CGFloat(p.offsetY) * e.height)
        t = t.rotated(by: theta)
        t = t.scaledBy(x: sx, y: sy)
        t = t.translatedBy(x: -e.midX, y: -e.midY)
        let moved = img.transformed(by: t)
        let empty = CIImage.fkSolid(RGBAColor.clear, rect: e)
        return moved.composited(over: empty).cropped(to: e).fkNormalized()
    }

    /// Transformasi putar di sekitar pusat extent. Sudut positif = searah jarum jam di layar.
    static func aboutCenterTransform(angleDegrees: Double, extent e: CGRect) -> CGAffineTransform {
        let theta = -CGFloat(angleDegrees) * CGFloat.pi / 180.0
        var t = CGAffineTransform(translationX: e.midX, y: e.midY)
        t = t.rotated(by: theta)
        t = t.translatedBy(x: -e.midX, y: -e.midY)
        return t
    }
}
