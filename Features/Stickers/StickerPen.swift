import UIKit
import CoreGraphics

/// Palet warna stiker (semua orisinal, gaya vektor datar dengan garis tepi gelap).
enum SP {
    static let ink = UIColor(red: 0.13, green: 0.11, blue: 0.20, alpha: 1)
    static let red = UIColor(red: 0.92, green: 0.22, blue: 0.27, alpha: 1)
    static let darkRed = UIColor(red: 0.66, green: 0.12, blue: 0.20, alpha: 1)
    static let pink = UIColor(red: 1.0, green: 0.45, blue: 0.62, alpha: 1)
    static let orange = UIColor(red: 1.0, green: 0.60, blue: 0.15, alpha: 1)
    static let yellow = UIColor(red: 1.0, green: 0.84, blue: 0.20, alpha: 1)
    static let gold = UIColor(red: 0.86, green: 0.64, blue: 0.12, alpha: 1)
    static let green = UIColor(red: 0.28, green: 0.75, blue: 0.38, alpha: 1)
    static let darkGreen = UIColor(red: 0.12, green: 0.45, blue: 0.25, alpha: 1)
    static let teal = UIColor(red: 0.12, green: 0.70, blue: 0.72, alpha: 1)
    static let blue = UIColor(red: 0.22, green: 0.50, blue: 0.95, alpha: 1)
    static let navy = UIColor(red: 0.14, green: 0.22, blue: 0.50, alpha: 1)
    static let purple = UIColor(red: 0.58, green: 0.36, blue: 0.90, alpha: 1)
    static let brown = UIColor(red: 0.50, green: 0.32, blue: 0.20, alpha: 1)
    static let darkBrown = UIColor(red: 0.28, green: 0.17, blue: 0.10, alpha: 1)
    static let cream = UIColor(red: 1.0, green: 0.94, blue: 0.82, alpha: 1)
    static let white = UIColor.white
    static let gray = UIColor(red: 0.62, green: 0.64, blue: 0.70, alpha: 1)
    static let charcoal = UIColor(red: 0.20, green: 0.21, blue: 0.26, alpha: 1)
    static let skin = UIColor(red: 0.98, green: 0.80, blue: 0.66, alpha: 1)
    static let sky = UIColor(red: 0.55, green: 0.80, blue: 0.98, alpha: 1)
}

/// Pembuat jalur dengan koordinat satuan (0...1).
final class StickerPath {
    private let path = CGMutablePath()
    private let pen: StickerPen

    init(pen: StickerPen) {
        self.pen = pen
    }

    func move(_ x: Double, _ y: Double) {
        path.move(to: pen.pt(x, y))
    }

    func line(_ x: Double, _ y: Double) {
        path.addLine(to: pen.pt(x, y))
    }

    func curve(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ x: Double, _ y: Double) {
        path.addCurve(to: pen.pt(x, y), control1: pen.pt(x1, y1), control2: pen.pt(x2, y2))
    }

    func quad(_ cx: Double, _ cy: Double, _ x: Double, _ y: Double) {
        path.addQuadCurve(to: pen.pt(x, y), control: pen.pt(cx, cy))
    }

    func close() {
        path.closeSubpath()
    }

    var cgPath: CGPath {
        return path
    }
}

/// Alat gambar stiker pada kotak persegi. Semua parameter dalam pecahan 0...1 dari sisi kotak.
final class StickerPen {
    let ctx: CGContext
    let rect: CGRect

    init(ctx: CGContext, rect: CGRect) {
        self.ctx = ctx
        self.rect = rect
    }

    // MARK: Koordinat

    func pt(_ x: Double, _ y: Double) -> CGPoint {
        return CGPoint(x: rect.minX + CGFloat(x) * rect.width,
                       y: rect.minY + CGFloat(y) * rect.height)
    }

    func len(_ v: Double) -> CGFloat {
        return CGFloat(v) * rect.width
    }

    // MARK: Jalur dasar

    func builder() -> StickerPath {
        return StickerPath(pen: self)
    }

    func ellipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double) -> CGPath {
        let r = CGRect(x: rect.minX + CGFloat(cx - rx) * rect.width,
                       y: rect.minY + CGFloat(cy - ry) * rect.height,
                       width: CGFloat(rx * 2.0) * rect.width,
                       height: CGFloat(ry * 2.0) * rect.height)
        return CGPath(ellipseIn: r, transform: nil)
    }

    func circle(_ cx: Double, _ cy: Double, _ r: Double) -> CGPath {
        return ellipse(cx, cy, r, r)
    }

    func rrect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double) -> CGPath {
        let box = CGRect(x: rect.minX + CGFloat(x) * rect.width,
                         y: rect.minY + CGFloat(y) * rect.height,
                         width: CGFloat(w) * rect.width,
                         height: CGFloat(h) * rect.height)
        let radius = min(CGFloat(r) * rect.width, min(box.width, box.height) / 2.0)
        return CGPath(roundedRect: box, cornerWidth: radius, cornerHeight: radius, transform: nil)
    }

    /// Poligon tertutup.
    func poly(_ points: [(Double, Double)]) -> CGPath {
        let path = CGMutablePath()
        var first = true
        for p in points {
            if first {
                path.move(to: pt(p.0, p.1))
                first = false
            } else {
                path.addLine(to: pt(p.0, p.1))
            }
        }
        path.closeSubpath()
        return path
    }

    /// Garis patah terbuka.
    func polyline(_ points: [(Double, Double)]) -> CGPath {
        let path = CGMutablePath()
        var first = true
        for p in points {
            if first {
                path.move(to: pt(p.0, p.1))
                first = false
            } else {
                path.addLine(to: pt(p.0, p.1))
            }
        }
        return path
    }

    /// Busur dari sampel titik. Sudut dalam derajat, bertambah searah jarum jam di layar
    /// (0 = kanan, 90 = bawah, 270 = atas).
    func arc(_ cx: Double, _ cy: Double, _ r: Double, _ fromDeg: Double, _ toDeg: Double) -> CGPath {
        let steps = max(8, Int(abs(toDeg - fromDeg) / 6.0))
        let path = CGMutablePath()
        for i in 0...steps {
            let t = Double(i) / Double(steps)
            let deg = fromDeg + (toDeg - fromDeg) * t
            let rad = deg * Double.pi / 180.0
            let x = cx + r * cos(rad)
            let y = cy + r * sin(rad)
            if i == 0 {
                path.move(to: pt(x, y))
            } else {
                path.addLine(to: pt(x, y))
            }
        }
        return path
    }

    /// Bintang dengan `count` sudut. `rotationDeg` = -90 membuat satu sudut menghadap atas.
    func star(_ cx: Double, _ cy: Double, _ outer: Double, _ inner: Double, _ count: Int, _ rotationDeg: Double) -> CGPath {
        let path = CGMutablePath()
        let n = count * 2
        for i in 0..<n {
            let radius = (i % 2 == 0) ? outer : inner
            let deg = rotationDeg + Double(i) * 360.0 / Double(n)
            let rad = deg * Double.pi / 180.0
            let p = pt(cx + radius * cos(rad), cy + radius * sin(rad))
            if i == 0 {
                path.move(to: p)
            } else {
                path.addLine(to: p)
            }
        }
        path.closeSubpath()
        return path
    }

    /// Hati dalam kotak dengan sudut kiri-atas (x, y) dan lebar w (tinggi sekitar 0.8 w).
    func heart(_ x: Double, _ y: Double, _ w: Double) -> CGPath {
        let h = w * 0.8
        // Koordinat hati satuan: x 0.04...0.96, y 0.14...0.88
        func hx(_ u: Double) -> Double { return x + (u - 0.04) / 0.92 * w }
        func hy(_ v: Double) -> Double { return y + (v - 0.14) / 0.74 * h }
        let b = builder()
        b.move(hx(0.5), hy(0.88))
        b.curve(hx(0.12), hy(0.62), hx(0.04), hy(0.32), hx(0.22), hy(0.2))
        b.curve(hx(0.34), hy(0.12), hx(0.47), hy(0.17), hx(0.5), hy(0.3))
        b.curve(hx(0.53), hy(0.17), hx(0.66), hy(0.12), hx(0.78), hy(0.2))
        b.curve(hx(0.96), hy(0.32), hx(0.88), hy(0.62), hx(0.5), hy(0.88))
        b.close()
        return b.cgPath
    }

    /// Kepala panah: ujung di (x, y) + arah (dx, dy) * size.
    func arrowHead(_ x: Double, _ y: Double, _ dx: Double, _ dy: Double, _ size: Double) -> CGPath {
        let length = max(0.0001, (dx * dx + dy * dy).squareRoot())
        let ux = dx / length
        let uy = dy / length
        let tipX = x + ux * size
        let tipY = y + uy * size
        let px = -uy
        let py = ux
        let half = size * 0.6
        return poly([(tipX, tipY), (x + px * half, y + py * half), (x - px * half, y - py * half)])
    }

    /// Memutar jalur di sekitar titik (cx, cy), sudut dalam derajat searah jarum jam.
    func rotated(_ path: CGPath, _ cx: Double, _ cy: Double, _ deg: Double) -> CGPath {
        let c = pt(cx, cy)
        var t = CGAffineTransform(translationX: c.x, y: c.y)
        t = t.rotated(by: CGFloat(deg) * CGFloat.pi / 180.0)
        t = t.translatedBy(x: -c.x, y: -c.y)
        if let moved = path.copy(using: &t) {
            return moved
        }
        return path
    }

    /// Cermin kiri-kanan terhadap garis tengah kotak.
    func mirroredX(_ path: CGPath) -> CGPath {
        var t = CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 2.0 * rect.midX, ty: 0)
        if let moved = path.copy(using: &t) {
            return moved
        }
        return path
    }

    func rotatedEllipse(_ cx: Double, _ cy: Double, _ rx: Double, _ ry: Double, _ deg: Double) -> CGPath {
        return rotated(ellipse(cx, cy, rx, ry), cx, cy, deg)
    }

    func rotatedRect(_ cx: Double, _ cy: Double, _ w: Double, _ h: Double, _ deg: Double) -> CGPath {
        let base = rrect(cx - w / 2.0, cy - h / 2.0, w, h, 0.004)
        return rotated(base, cx, cy, deg)
    }

    // MARK: Melukis

    func fill(_ path: CGPath, _ color: UIColor) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setFillColor(color.cgColor)
        ctx.fillPath()
        ctx.restoreGState()
    }

    func fillEvenOdd(_ paths: [CGPath], _ color: UIColor) {
        ctx.saveGState()
        for p in paths {
            ctx.addPath(p)
        }
        ctx.setFillColor(color.cgColor)
        ctx.fillPath(using: CGPathFillRule.evenOdd)
        ctx.restoreGState()
    }

    func stroke(_ path: CGPath, _ color: UIColor, _ width: Double) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(len(width))
        ctx.setLineCap(CGLineCap.round)
        ctx.setLineJoin(CGLineJoin.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    func strokeButt(_ path: CGPath, _ color: UIColor, _ width: Double) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.setStrokeColor(color.cgColor)
        ctx.setLineWidth(len(width))
        ctx.setLineCap(CGLineCap.butt)
        ctx.setLineJoin(CGLineJoin.round)
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// Isi warna lalu garis tepi gelap.
    func shape(_ path: CGPath, _ color: UIColor, _ width: Double = 0.03) {
        fill(path, color)
        stroke(path, SP.ink, width)
    }

    func line(_ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double, _ color: UIColor, _ width: Double) {
        stroke(polyline([(x1, y1), (x2, y2)]), color, width)
    }

    /// Gabungan beberapa bentuk bertumpuk dengan satu garis tepi di sekelilingnya
    /// (garis dulu, lalu isi menutup garis bagian dalam).
    func union(_ paths: [CGPath], _ color: UIColor, _ width: Double = 0.03) {
        for p in paths {
            stroke(p, SP.ink, width * 2.0)
        }
        for p in paths {
            fill(p, color)
        }
    }

    /// Bulan sabit = lingkaran A dikurangi lingkaran B.
    func crescent(_ a: CGPath, _ b: CGPath, _ color: UIColor) {
        ctx.saveGState()
        ctx.addPath(a)
        ctx.clip()
        ctx.addPath(a)
        ctx.addPath(b)
        ctx.clip(using: CGPathFillRule.evenOdd)
        ctx.setFillColor(color.cgColor)
        ctx.fill(rect)
        ctx.restoreGState()

        // garis tepi luar (di luar B)
        ctx.saveGState()
        ctx.addRect(rect)
        ctx.addPath(b)
        ctx.clip(using: CGPathFillRule.evenOdd)
        stroke(a, SP.ink, 0.03)
        ctx.restoreGState()

        // garis tepi dalam (di dalam A)
        ctx.saveGState()
        ctx.addPath(a)
        ctx.clip()
        stroke(b, SP.ink, 0.03)
        ctx.restoreGState()
    }
}
