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

    /// Transformasi putar di sekitar pusat extent. Sudut positif = searah jarum jam di layar.
    static func aboutCenterTransform(angleDegrees: Double, extent e: CGRect) -> CGAffineTransform {
        let theta = -CGFloat(angleDegrees) * CGFloat.pi / 180.0
        var t = CGAffineTransform(translationX: e.midX, y: e.midY)
        t = t.rotated(by: theta)
        t = t.translatedBy(x: -e.midX, y: -e.midY)
        return t
    }
}
