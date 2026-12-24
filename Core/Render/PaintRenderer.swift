import UIKit
import CoreImage
import CoreGraphics

/// Menggambar coretan kuas (kuas warna, kuas abu-abu, penghapus) pada citra.
///
/// Coretan digambar ke dua lapisan bitmap: lapisan warna (RGBA) dan lapisan abu-abu (hanya alfa
/// dipakai sebagai mask). Penghapus menghapus dari kedua lapisan, dan hanya memengaruhi coretan
/// yang digambar sebelumnya dalam daftar yang sama.
enum PaintRenderer {

    /// Sisi terpanjang lapisan (piksel). Foto yang lebih besar memakai lapisan yang diperkecil lalu diperbesar.
    static let maxLayerSide: CGFloat = 4096

    static func apply(_ strokes: [StrokeSpec], to image: CIImage) -> CIImage {
        if strokes.isEmpty { return image }
        let base = image.fkNormalized()
        let extent = base.extent
        if extent.isEmpty || extent.isInfinite { return image }

        var hasColor = false
        var hasGray = false
        for s in strokes {
            if s.points.isEmpty { continue }
            if s.kind == StrokeKind.color { hasColor = true }
            if s.kind == StrokeKind.gray { hasGray = true }
        }
        if !hasColor && !hasGray { return image }

        let width = extent.width
        let height = extent.height
        let layerScale = min(1.0, maxLayerSide / max(width, height))
        let lw = max(1, Int((width * layerScale).rounded()))
        let lh = max(1, Int((height * layerScale).rounded()))

        let colorCtx: CGContext? = hasColor ? makeContext(lw, lh) : nil
        let grayCtx: CGContext? = hasGray ? makeContext(lw, lh) : nil
        if colorCtx == nil && grayCtx == nil { return image }

        for stroke in strokes {
            draw(stroke, colorCtx: colorCtx, grayCtx: grayCtx, lw: CGFloat(lw), lh: CGFloat(lh))
        }

        let upscale = CGAffineTransform(scaleX: width / CGFloat(lw), y: height / CGFloat(lh))
        var result = base

        if let g = grayCtx, let grayCG = g.makeImage() {
            var mask = CIImage(cgImage: grayCG)
            if layerScale < 1.0 {
                mask = mask.transformed(by: upscale)
            }
            let desaturated = base.fkGrayscale()
            result = desaturated.fk("CIBlendWithAlphaMask", [
                "inputBackgroundImage": result,
                "inputMaskImage": mask
            ])
        }

        if let c = colorCtx, let colorCG = c.makeImage() {
            var layer = CIImage(cgImage: colorCG)
            if layerScale < 1.0 {
                layer = layer.transformed(by: upscale)
            }
            result = layer.composited(over: result)
        }
        return result.cropped(to: extent)
    }

    // MARK: Konteks bitmap

    private static func makeContext(_ w: Int, _ h: Int) -> CGContext? {
        let space = CGColorSpaceCreateDeviceRGB()
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        return CGContext(data: nil, width: w, height: h, bitsPerComponent: 8,
                         bytesPerRow: 0, space: space, bitmapInfo: info)
    }

    // MARK: Satu coretan

    private static func draw(_ s: StrokeSpec, colorCtx: CGContext?, grayCtx: CGContext?, lw: CGFloat, lh: CGFloat) {
        if s.points.isEmpty { return }
        let diameter = max(1.0, CGFloat(s.size) * lw)
        let hardness = CGFloat(min(max(s.hardness, 0.0), 1.0))
        let opacity = CGFloat(min(max(s.opacity, 0.0), 1.0))

        var points: [CGPoint] = []
        var pressures: [CGFloat] = []
        for sp in s.points {
            points.append(CGPoint(x: CGFloat(sp.x) * lw, y: (1.0 - CGFloat(sp.y)) * lh))
            pressures.append(CGFloat(min(max(sp.p, 0.05), 1.0)))
        }

        switch s.kind {
        case .color:
            if let ctx = colorCtx {
                stamp(ctx: ctx, points: points, pressures: pressures, diameter: diameter,
                      hardness: hardness, color: s.color.uiColor, eraser: false, opacity: opacity)
            }
        case .gray:
            if let ctx = grayCtx {
                stamp(ctx: ctx, points: points, pressures: pressures, diameter: diameter,
                      hardness: hardness, color: UIColor.white, eraser: false, opacity: opacity)
            }
        case .eraser:
            if let ctx = colorCtx {
                stamp(ctx: ctx, points: points, pressures: pressures, diameter: diameter,
                      hardness: hardness, color: UIColor.white, eraser: true, opacity: 1.0)
            }
            if let ctx = grayCtx {
                stamp(ctx: ctx, points: points, pressures: pressures, diameter: diameter,
                      hardness: hardness, color: UIColor.white, eraser: true, opacity: 1.0)
            }
        }
    }

    /// Menggambar satu coretan seleksi ke konteks abu-abu (mask): putih = menambah area,
    /// hitam = menghapus sebagian. Titik dinormalisasi (y ke bawah), sama seperti coretan kuas.
    static func drawSelectionStroke(_ s: StrokeSpec, in ctx: CGContext, width lw: CGFloat, height lh: CGFloat,
                                    add: Bool) {
        if s.points.isEmpty { return }
        let diameter = max(1.0, CGFloat(s.size) * lw)
        let hardness = CGFloat(min(max(s.hardness, 0.0), 1.0))

        var points: [CGPoint] = []
        var pressures: [CGFloat] = []
        for sp in s.points {
            points.append(CGPoint(x: CGFloat(sp.x) * lw, y: (1.0 - CGFloat(sp.y)) * lh))
            pressures.append(CGFloat(min(max(sp.p, 0.05), 1.0)))
        }
        stamp(ctx: ctx, points: points, pressures: pressures, diameter: diameter,
              hardness: hardness, color: add ? UIColor.white : UIColor.black, eraser: false, opacity: 1.0)
    }

    private static func stamp(ctx: CGContext, points: [CGPoint], pressures: [CGFloat], diameter: CGFloat,
                              hardness: CGFloat, color: UIColor, eraser: Bool, opacity: CGFloat) {
        ctx.saveGState()
        if eraser {
            ctx.setBlendMode(CGBlendMode.destinationOut)
        }
        let useGroup = !eraser && opacity < 0.999
        if useGroup {
            ctx.setAlpha(opacity)
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
        }

        if hardness >= 0.92 {
            hardStroke(ctx: ctx, points: points, pressures: pressures, diameter: diameter, color: color)
        } else {
            softStroke(ctx: ctx, points: points, pressures: pressures, diameter: diameter,
                       hardness: hardness, color: color)
        }

        if useGroup {
            ctx.endTransparencyLayer()
        }
        ctx.restoreGState()
    }

    /// Tepi tegas: garis dengan ujung bulat.
    private static func hardStroke(ctx: CGContext, points: [CGPoint], pressures: [CGFloat],
                                   diameter: CGFloat, color: UIColor) {
        ctx.setStrokeColor(color.cgColor)
        ctx.setFillColor(color.cgColor)
        ctx.setLineCap(CGLineCap.round)
        ctx.setLineJoin(CGLineJoin.round)

        if points.count == 1 {
            let r = diameter * pressures[0] / 2.0
            let p = points[0]
            ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2.0, height: r * 2.0))
            return
        }

        var minP: CGFloat = 1.0
        var maxP: CGFloat = 0.0
        var sumP: CGFloat = 0.0
        for v in pressures {
            minP = min(minP, v)
            maxP = max(maxP, v)
            sumP += v
        }
        if maxP - minP <= 0.05 {
            // tekanan hampir tetap: satu jalur panjang
            let avg = sumP / CGFloat(pressures.count)
            ctx.setLineWidth(diameter * avg)
            ctx.beginPath()
            ctx.move(to: points[0])
            for i in 1..<points.count {
                ctx.addLine(to: points[i])
            }
            ctx.strokePath()
        } else {
            for i in 1..<points.count {
                let w = diameter * (pressures[i - 1] + pressures[i]) / 2.0
                ctx.setLineWidth(w)
                ctx.beginPath()
                ctx.move(to: points[i - 1])
                ctx.addLine(to: points[i])
                ctx.strokePath()
            }
        }
    }

    /// Tepi lembut: cap gradien radial di sepanjang jalur.
    private static func softStroke(ctx: CGContext, points: [CGPoint], pressures: [CGFloat],
                                   diameter: CGFloat, hardness: CGFloat, color: UIColor) {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        if !color.getRed(&r, green: &g, blue: &b, alpha: &a) {
            r = 1; g = 1; b = 1; a = 1
        }
        let components: [CGFloat] = [r, g, b, a,
                                     r, g, b, a,
                                     r, g, b, 0]
        let locations: [CGFloat] = [0.0, hardness, 1.0]
        let space = CGColorSpaceCreateDeviceRGB()
        guard let gradient = CGGradient(colorSpace: space, colorComponents: components,
                                        locations: locations, count: 3) else {
            return
        }

        func stampAt(_ p: CGPoint, _ pressure: CGFloat) {
            let radius = max(0.5, diameter * pressure / 2.0)
            ctx.drawRadialGradient(gradient, startCenter: p, startRadius: 0,
                                   endCenter: p, endRadius: radius, options: [])
        }

        let spacing = max(1.0, diameter * 0.1)
        stampAt(points[0], pressures[0])
        if points.count < 2 { return }

        var leftover: CGFloat = 0.0
        for i in 1..<points.count {
            let a0 = points[i - 1]
            let b0 = points[i]
            let dx = b0.x - a0.x
            let dy = b0.y - a0.y
            let segLen = (dx * dx + dy * dy).squareRoot()
            if segLen < 0.0001 { continue }
            var d = spacing - leftover
            while d <= segLen {
                let t = d / segLen
                let p = CGPoint(x: a0.x + dx * t, y: a0.y + dy * t)
                let pr = pressures[i - 1] + (pressures[i] - pressures[i - 1]) * t
                stampAt(p, pr)
                d += spacing
            }
            leftover = segLen - (d - spacing)
        }
    }
}
