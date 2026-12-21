import UIKit
import CoreGraphics

/// Tata letak balon kata dalam piksel. Pusat badan balon = pusat bitmap, sehingga
/// balon tidak "melompat" saat ekornya digeser.
struct BubbleLayout {
    var bodySize: CGSize
    var bitmapSize: CGSize
    var textSize: CGSize
    var tip: CGPoint            // ujung ekor relatif terhadap pusat
    var fontSize: CGFloat
    var borderPx: CGFloat

    static func bodyFactor(style: BubbleStyle, shape: BubbleShape) -> CGFloat {
        switch style {
        case .speech, .whisper:
            return shape == BubbleShape.round ? 1.42 : 1.0
        case .thought:
            return shape == BubbleShape.round ? 1.46 : 1.08
        case .scream:
            return shape == BubbleShape.round ? 1.8 : 1.32
        }
    }

    static func compute(_ b: BubbleSpec, canvasWidth cw: CGFloat) -> BubbleLayout {
        let fs = max(1.0, CGFloat(b.text.fontSize) * cw)
        let ts = TextRenderer.measure(b.text, canvasWidth: cw)
        let padX = fs * 0.55
        let padY = fs * 0.40
        let rectW = ts.width + padX * 2.0
        let rectH = ts.height + padY * 2.0
        let f = bodyFactor(style: b.style, shape: b.shape)
        let bodyW = max(fs * 2.0, rectW * f)
        let bodyH = max(fs * 1.6, rectH * f)
        let border = max(1.0, CGFloat(b.borderWidth) * cw)
        let tailX = CGFloat(min(max(b.tailX, -2.5), 2.5))
        let tailY = CGFloat(min(max(b.tailY, -2.5), 2.5))
        let tip = CGPoint(x: tailX * bodyW, y: tailY * bodyH)
        let margin = border * 2.0 + 6.0
        let hx = max(bodyW / 2.0, abs(tip.x)) + margin
        let hy = max(bodyH / 2.0, abs(tip.y)) + margin
        return BubbleLayout(bodySize: CGSize(width: bodyW, height: bodyH),
                            bitmapSize: CGSize(width: ceil(hx * 2.0), height: ceil(hy * 2.0)),
                            textSize: ts,
                            tip: tip,
                            fontSize: fs,
                            borderPx: border)
    }
}

/// Menggambar balon kata: Bicara, Pikiran, Teriak, Bisik; bentuk bulat atau persegi.
enum BubbleRenderer {

    static func render(_ b: BubbleSpec, canvasWidth cw: CGFloat) -> UIImage? {
        let layout = BubbleLayout.compute(b, canvasWidth: cw)
        let size = layout.bitmapSize
        if size.width < 2 || size.height < 2 { return nil }

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        return renderer.image { ctx in
            let cg = ctx.cgContext
            let c = CGPoint(x: size.width / 2.0, y: size.height / 2.0)
            let bodyRect = CGRect(x: c.x - layout.bodySize.width / 2.0,
                                  y: c.y - layout.bodySize.height / 2.0,
                                  width: layout.bodySize.width,
                                  height: layout.bodySize.height)
            let tip = CGPoint(x: c.x + layout.tip.x, y: c.y + layout.tip.y)
            let paths = shapePaths(style: b.style, shape: b.shape, rect: bodyRect, tip: tip)

            // 1) garis tepi (lebar ganda; setengah bagian dalam ditutup isi di langkah berikut)
            cg.saveGState()
            cg.setLineWidth(layout.borderPx * 2.0)
            cg.setLineJoin(CGLineJoin.round)
            cg.setLineCap(CGLineCap.round)
            cg.setStrokeColor(b.border.cgColor)
            if b.style == BubbleStyle.whisper {
                let dash: [CGFloat] = [layout.borderPx * 5.0, layout.borderPx * 3.2]
                cg.setLineDash(phase: 0, lengths: dash)
            }
            for path in paths {
                cg.addPath(path)
                cg.strokePath()
            }
            cg.restoreGState()

            // 2) isi
            cg.setFillColor(b.fill.cgColor)
            for path in paths {
                cg.addPath(path)
                cg.fillPath()
            }

            // 3) teks di tengah badan balon
            let ts = layout.textSize
            let textRect = CGRect(x: c.x - ts.width / 2.0, y: c.y - ts.height / 2.0,
                                  width: ts.width, height: ts.height)
            TextRenderer.drawText(b.text, in: textRect, fontSize: layout.fontSize, cg: cg)
        }
    }

    // MARK: Bentuk

    /// Semua jalur yang membentuk balon (badan, ekor, gelembung pikiran).
    static func shapePaths(style: BubbleStyle, shape: BubbleShape, rect: CGRect, tip: CGPoint) -> [CGPath] {
        var result: [CGPath] = []
        let isRound = (shape == BubbleShape.round)
        let minSide = min(rect.width, rect.height)

        switch style {
        case .speech, .whisper:
            if isRound {
                result.append(CGPath(ellipseIn: rect, transform: nil))
            } else {
                let r = minSide * 0.22
                result.append(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
            }
            if let tail = tailPath(rect: rect, tip: tip, round: isRound, baseHalf: minSide * 0.16) {
                result.append(tail)
            }
        case .scream:
            result.append(spikyPath(rect: rect, spikes: 15, depth: 0.2, square: !isRound))
            if let tail = tailPath(rect: rect, tip: tip, round: isRound, baseHalf: minSide * 0.12) {
                result.append(tail)
            }
        case .thought:
            if isRound {
                result.append(cloudPath(rect: rect))
            } else {
                let r = minSide * 0.38
                result.append(CGPath(roundedRect: rect, cornerWidth: r, cornerHeight: r, transform: nil))
            }
            result.append(contentsOf: thoughtTrail(rect: rect, tip: tip, round: isRound))
        }
        return result
    }

    /// Jarak dari pusat ke tepi badan pada arah (dx, dy) yang sudah dinormalkan.
    private static func edgeDistance(rect: CGRect, dx: CGFloat, dy: CGFloat, round: Bool) -> CGFloat {
        let a = rect.width / 2.0
        let b = rect.height / 2.0
        if round {
            let q = (dx * dx) / (a * a) + (dy * dy) / (b * b)
            return q > 0 ? 1.0 / sqrt(q) : a
        }
        let big = CGFloat.greatestFiniteMagnitude
        let tx: CGFloat = abs(dx) < 0.0001 ? big : a / abs(dx)
        let ty: CGFloat = abs(dy) < 0.0001 ? big : b / abs(dy)
        return min(tx, ty)
    }

    /// Ekor segitiga dari tepi badan ke ujung. Nil bila ujung berada di dalam badan.
    static func tailPath(rect: CGRect, tip: CGPoint, round: Bool, baseHalf: CGFloat) -> CGPath? {
        let cx = rect.midX
        let cy = rect.midY
        let vx = tip.x - cx
        let vy = tip.y - cy
        let len = sqrt(vx * vx + vy * vy)
        if len < 1 { return nil }
        let dx = vx / len
        let dy = vy / len
        let edge = edgeDistance(rect: rect, dx: dx, dy: dy, round: round)
        if len <= edge { return nil }
        let px = -dy
        let py = dx
        let inset = baseHalf * 0.8
        let bx = cx + dx * (edge - inset)
        let by = cy + dy * (edge - inset)
        let p1 = CGPoint(x: bx + px * baseHalf, y: by + py * baseHalf)
        let p2 = CGPoint(x: bx - px * baseHalf, y: by - py * baseHalf)
        let path = CGMutablePath()
        path.move(to: p1)
        path.addLine(to: tip)
        path.addLine(to: p2)
        path.closeSubpath()
        return path
    }

    /// Tiga lingkaran kecil dari badan menuju ujung (balon pikiran).
    private static func thoughtTrail(rect: CGRect, tip: CGPoint, round: Bool) -> [CGPath] {
        let cx = rect.midX
        let cy = rect.midY
        let vx = tip.x - cx
        let vy = tip.y - cy
        let len = sqrt(vx * vx + vy * vy)
        if len < 1 { return [] }
        let dx = vx / len
        let dy = vy / len
        let edge = edgeDistance(rect: rect, dx: dx, dy: dy, round: round)
        if len <= edge { return [] }
        let total = len - edge
        let base = min(rect.width, rect.height) * 0.12
        let fractions: [CGFloat] = [0.18, 0.52, 0.88]
        let radii: [CGFloat] = [base, base * 0.72, base * 0.5]
        var out: [CGPath] = []
        for i in 0..<3 {
            let dist = edge + total * fractions[i]
            let center = CGPoint(x: cx + dx * dist, y: cy + dy * dist)
            let r = radii[i]
            let circle = CGRect(x: center.x - r, y: center.y - r, width: r * 2.0, height: r * 2.0)
            out.append(CGPath(ellipseIn: circle, transform: nil))
        }
        return out
    }

    /// Awan: elips di tengah ditambah tonjolan di sekelilingnya.
    private static func cloudPath(rect: CGRect) -> CGPath {
        let path = CGMutablePath()
        let a = rect.width / 2.0
        let b = rect.height / 2.0
        let cx = rect.midX
        let cy = rect.midY
        let inner = CGRect(x: cx - a * 0.86, y: cy - b * 0.86, width: a * 1.72, height: b * 1.72)
        path.addEllipse(in: inner)
        let bumps = 11
        let ringA = a * 0.82
        let ringB = b * 0.82
        let bumpA = a * 0.2
        let bumpB = b * 0.2
        for i in 0..<bumps {
            let theta = CGFloat(i) / CGFloat(bumps) * 2.0 * CGFloat.pi
            let px = cx + ringA * cos(theta)
            let py = cy + ringB * sin(theta)
            let r = CGRect(x: px - bumpA, y: py - bumpB, width: bumpA * 2.0, height: bumpB * 2.0)
            path.addEllipse(in: r)
        }
        return path
    }

    /// Bintang bergerigi untuk balon teriak.
    private static func spikyPath(rect: CGRect, spikes: Int, depth: CGFloat, square: Bool) -> CGPath {
        let a = rect.width / 2.0
        let b = rect.height / 2.0
        let cx = rect.midX
        let cy = rect.midY
        let n = spikes * 2
        let big = CGFloat.greatestFiniteMagnitude
        let path = CGMutablePath()
        for i in 0..<n {
            let theta = CGFloat(i) / CGFloat(n) * 2.0 * CGFloat.pi - CGFloat.pi / 2.0
            let outer = (i % 2 == 0)
            let rScale: CGFloat = outer ? 1.0 : (1.0 - depth)
            let ct = cos(theta)
            let st = sin(theta)
            let px: CGFloat
            let py: CGFloat
            if square {
                let tx: CGFloat = abs(ct) < 0.0001 ? big : a / abs(ct)
                let ty: CGFloat = abs(st) < 0.0001 ? big : b / abs(st)
                let t = min(tx, ty)
                px = ct * t * rScale
                py = st * t * rScale
            } else {
                px = a * ct * rScale
                py = b * st * rScale
            }
            let point = CGPoint(x: cx + px, y: cy + py)
            if i == 0 {
                path.move(to: point)
            } else {
                path.addLine(to: point)
            }
        }
        path.closeSubpath()
        return path
    }
}
