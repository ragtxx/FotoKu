import UIKit
import CoreGraphics
import CoreImage

/// Menggambar teks bergaya (isi, garis tepi, bayangan) menjadi bitmap.
/// Semua ukuran dalam piksel. `canvasWidth` = lebar kanvas dalam piksel
/// (sudah dikalikan skala piksel bila bitmap dibuat lebih tajam).
enum TextRenderer {

    // MARK: Font dan paragraf

    static func makeFont(_ spec: TextSpec, size: CGFloat) -> UIFont {
        if !spec.fontName.isEmpty, let custom = UIFont(name: spec.fontName, size: size) {
            return custom
        }
        let weight: UIFont.Weight = spec.bold ? UIFont.Weight.bold : UIFont.Weight.regular
        let system = UIFont.systemFont(ofSize: size, weight: weight)
        var descriptor = system.fontDescriptor
        if spec.design == 1 {
            if let d = descriptor.withDesign(UIFontDescriptor.SystemDesign.serif) { descriptor = d }
        } else if spec.design == 2 {
            if let d = descriptor.withDesign(UIFontDescriptor.SystemDesign.rounded) { descriptor = d }
        } else if spec.design == 3 {
            if let d = descriptor.withDesign(UIFontDescriptor.SystemDesign.monospaced) { descriptor = d }
        }
        if spec.italic {
            let traits = descriptor.symbolicTraits.union(UIFontDescriptor.SymbolicTraits.traitItalic)
            if let d = descriptor.withSymbolicTraits(traits) { descriptor = d }
        }
        return UIFont(descriptor: descriptor, size: size)
    }

    static func paragraphStyle(_ spec: TextSpec, fontSize: CGFloat) -> NSMutableParagraphStyle {
        let para = NSMutableParagraphStyle()
        if spec.alignment == 0 {
            para.alignment = NSTextAlignment.left
        } else if spec.alignment == 2 {
            para.alignment = NSTextAlignment.right
        } else {
            para.alignment = NSTextAlignment.center
        }
        para.lineSpacing = CGFloat(spec.lineSpacing) * fontSize
        para.lineBreakMode = NSLineBreakMode.byWordWrapping
        return para
    }

    private static func measuringAttributes(_ spec: TextSpec, fontSize: CGFloat) -> [NSAttributedString.Key: Any] {
        var attrs: [NSAttributedString.Key: Any] = [:]
        attrs[NSAttributedString.Key.font] = makeFont(spec, size: fontSize)
        attrs[NSAttributedString.Key.paragraphStyle] = paragraphStyle(spec, fontSize: fontSize)
        return attrs
    }

    // MARK: Ukuran

    /// Ukuran blok teks (tanpa bantalan) dalam piksel.
    static func measure(_ spec: TextSpec, canvasWidth: CGFloat) -> CGSize {
        let fs = max(1.0, CGFloat(spec.fontSize) * canvasWidth)
        let maxW = max(fs, CGFloat(spec.maxWidth) * canvasWidth)
        let attrs = measuringAttributes(spec, fontSize: fs)
        let text: String = spec.string.isEmpty ? " " : spec.string
        let bounds = (text as NSString).boundingRect(
            with: CGSize(width: maxW, height: CGFloat.greatestFiniteMagnitude),
            options: [NSStringDrawingOptions.usesLineFragmentOrigin, NSStringDrawingOptions.usesFontLeading],
            attributes: attrs,
            context: nil)
        let w = ceil(min(bounds.width, maxW)) + 2.0
        let h = ceil(bounds.height) + 2.0
        return CGSize(width: w, height: h)
    }

    /// Bantalan di sekeliling teks supaya garis tepi dan bayangan tidak terpotong.
    /// Simetris, sehingga pusat bitmap = pusat blok teks.
    static func padding(for spec: TextSpec, fontSize fs: CGFloat) -> CGFloat {
        var p = fs * 0.12
        if spec.strokeOn {
            p += fs * CGFloat(max(0.0, spec.strokeWidth))
        }
        if spec.shadowOn {
            let off = max(abs(CGFloat(spec.shadowX)), abs(CGFloat(spec.shadowY)))
            p += fs * (off + CGFloat(max(0.0, spec.shadowBlur)) * 2.5)
        }
        return ceil(p)
    }

    // MARK: Menggambar

    /// Menggambar teks (garis tepi lalu isi) pada konteks UIKit yang sedang aktif.
    static func drawText(_ spec: TextSpec, in rect: CGRect, fontSize fs: CGFloat, cg: CGContext) {
        let font = makeFont(spec, size: fs)
        let para = paragraphStyle(spec, fontSize: fs)
        // Tambah tinggi cadangan agar baris terakhir tidak ikut terpotong.
        let drawRect = CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height + fs * 0.5)
        let text: String = spec.string.isEmpty ? " " : spec.string
        let nsText = text as NSString

        if spec.strokeOn && spec.strokeWidth > 0.001 {
            cg.saveGState()
            cg.setLineJoin(CGLineJoin.round)
            cg.setLineCap(CGLineCap.round)
            var strokeAttrs: [NSAttributedString.Key: Any] = [:]
            strokeAttrs[NSAttributedString.Key.font] = font
            strokeAttrs[NSAttributedString.Key.paragraphStyle] = para
            strokeAttrs[NSAttributedString.Key.foregroundColor] = spec.strokeColor.uiColor
            strokeAttrs[NSAttributedString.Key.strokeColor] = spec.strokeColor.uiColor
            // Nilai positif = hanya garis. Setengah lebar garis tertutup isi, jadi dikali 2.
            strokeAttrs[NSAttributedString.Key.strokeWidth] = NSNumber(value: spec.strokeWidth * 200.0)
            nsText.draw(in: drawRect, withAttributes: strokeAttrs)
            cg.restoreGState()
        }

        var fillAttrs: [NSAttributedString.Key: Any] = [:]
        fillAttrs[NSAttributedString.Key.font] = font
        fillAttrs[NSAttributedString.Key.paragraphStyle] = para
        fillAttrs[NSAttributedString.Key.foregroundColor] = spec.fill.uiColor
        nsText.draw(in: drawRect, withAttributes: fillAttrs)
    }

    /// Bitmap objek teks lengkap dengan bayangan dan bantalan.
    static func render(_ spec: TextSpec, canvasWidth: CGFloat) -> UIImage? {
        let fs = max(1.0, CGFloat(spec.fontSize) * canvasWidth)
        let content = measure(spec, canvasWidth: canvasWidth)
        let pad = padding(for: spec, fontSize: fs)
        let size = CGSize(width: content.width + pad * 2.0, height: content.height + pad * 2.0)
        if size.width < 1 || size.height < 1 { return nil }
        let textRect = CGRect(x: pad, y: pad, width: content.width, height: content.height)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: size, format: format)

        var shadowImage: UIImage? = nil
        if spec.shadowOn {
            let dx = CGFloat(spec.shadowX) * fs
            let dy = CGFloat(spec.shadowY) * fs
            let shadowRect = textRect.offsetBy(dx: dx, dy: dy)
            var silhouetteSpec = spec
            let c = spec.shadowColor
            silhouetteSpec.fill = RGBAColor(r: c.r, g: c.g, b: c.b, a: 1.0)
            silhouetteSpec.strokeColor = silhouetteSpec.fill
            let silhouette = renderer.image { ctx in
                drawText(silhouetteSpec, in: shadowRect, fontSize: fs, cg: ctx.cgContext)
            }
            let blurPx = CGFloat(max(0.0, spec.shadowBlur)) * fs
            shadowImage = blurred(silhouette, radius: blurPx)
        }

        let alpha = CGFloat(spec.shadowColor.a)
        return renderer.image { ctx in
            if let shadow = shadowImage {
                shadow.draw(in: CGRect(origin: CGPoint.zero, size: size),
                            blendMode: CGBlendMode.normal,
                            alpha: alpha)
            }
            drawText(spec, in: textRect, fontSize: fs, cg: ctx.cgContext)
        }
    }

    // MARK: Pembantu

    static func blurred(_ image: UIImage, radius: CGFloat) -> UIImage {
        if radius < 0.5 { return image }
        guard let cg = image.cgImage else { return image }
        let input = CIImage(cgImage: cg)
        let extent = input.extent
        let output = input.fkBlurred(radius: Double(radius))
        guard let result = RenderEngine.shared.context.createCGImage(output, from: extent) else {
            return image
        }
        return UIImage(cgImage: result)
    }
}
