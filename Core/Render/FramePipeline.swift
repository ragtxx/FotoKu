import CoreImage
import CoreGraphics

/// Bingkai polos di dalam foto (ukuran foto tetap) dan sudut membulat (sudut menjadi transparan).
enum FramePipeline {

    /// Persegi panjang membulat satu warna di dalam `rect`, transparan di luarnya, tepi halus.
    /// Memakai generator bawaan Core Image; bila tidak tersedia, digambar dengan Core Graphics.
    static func roundedRect(_ rect: CGRect, radius: CGFloat, color: CIColor) -> CIImage? {
        if rect.width < 1 || rect.height < 1 { return nil }
        let r = min(max(radius, 0), min(rect.width, rect.height) / 2)
        if r < 0.5 {
            return CIImage(color: color).cropped(to: rect)
        }
        if let filter = CIFilter(name: "CIRoundedRectangleGenerator") {
            filter.setValue(CIVector(cgRect: rect), forKey: "inputExtent")
            filter.setValue(NSNumber(value: Double(r)), forKey: "inputRadius")
            filter.setValue(color, forKey: "inputColor")
            if let out = filter.outputImage {
                return out.cropped(to: rect)
            }
        }
        return drawnRoundedRect(rect, radius: r, color: color)
    }

    /// Cadangan: persegi panjang membulat yang digambar ke bitmap sebesar `rect`.
    static func drawnRoundedRect(_ rect: CGRect, radius: CGFloat, color: CIColor) -> CIImage? {
        let w = Int(rect.width.rounded(.up))
        let h = Int(rect.height.rounded(.up))
        if w < 1 || h < 1 { return nil }
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }
        ctx.setFillColor(red: color.red, green: color.green, blue: color.blue, alpha: color.alpha)
        let r = min(max(radius, 0), CGFloat(min(w, h)) / 2)
        let path = CGPath(roundedRect: CGRect(x: 0, y: 0, width: w, height: h),
                          cornerWidth: r, cornerHeight: r, transform: nil)
        ctx.addPath(path)
        ctx.fillPath()
        guard let cg = ctx.makeImage() else { return nil }
        return CIImage(cgImage: cg).transformed(by: CGAffineTransform(translationX: rect.minX, y: rect.minY))
    }

    /// Menerapkan bingkai dan sudut membulat. Hasilnya berukuran sama dengan `img`.
    static func apply(_ p: FrameParams, to img: CIImage) -> CIImage {
        if p.isIdentity { return img }
        let e = img.extent
        if e.isInfinite || e.isEmpty { return img }
        let shorter = min(e.width, e.height)
        let thickness = (CGFloat(fkClamp(p.thickness, 0, 0.3)) * shorter).rounded()
        let radius = CGFloat(fkClamp(p.cornerRadius, 0, 0.5)) * shorter
        let white = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
        let clear = CIImage.fkSolid(RGBAColor.clear, rect: e)

        if thickness < 0.5 {
            // Hanya sudut membulat: foto dipotong oleh bentuk luar.
            guard let mask = roundedRect(e, radius: radius, color: white) else { return img }
            return img.fkMasked(background: clear, mask: mask).cropped(to: e)
        }

        guard let outer = roundedRect(e, radius: radius, color: p.color.ciColor) else { return img }
        let ring = outer.composited(over: clear).cropped(to: e)
        let inner = e.insetBy(dx: thickness, dy: thickness)
        if inner.width < 1 || inner.height < 1 {
            return ring
        }
        // Sudut dalam mengikuti sudut luar supaya lebar bingkai tetap rata.
        let innerRadius = max(radius - thickness, 0)
        guard let innerMask = roundedRect(inner, radius: innerRadius, color: white) else { return img }
        return img.fkMasked(background: ring, mask: innerMask).cropped(to: e)
    }
}
