import UIKit
import CoreImage
import CoreGraphics

/// Menggambar objek kanvas (teks, balon, stiker, foto sisipan) menjadi bitmap dan menempelkannya pada citra.
///
/// Konvensi: bitmap objek tidak diputar dan tidak diskalakan (skala objek = 1). Pusat bitmap
/// = pusat objek (cx, cy). Ukuran dihitung dari lebar kanvas dalam piksel, sehingga pratinjau
/// dan ekspor resolusi penuh tampak sama.
enum ObjectRenderer {

    /// Sisi stiker (skala 1) sebagai pecahan lebar kanvas.
    static let stickerSideFraction: CGFloat = 0.28

    static func stickerSide(canvasWidth: CGFloat) -> CGFloat {
        return canvasWidth * stickerSideFraction
    }

    /// Ukuran foto sisipan (piksel kanvas) pada skala 1: lebar = lebar kanvas x pecahan, tinggi mengikuti rasio.
    static func imageSize(_ spec: ImageSpec, canvasWidth: CGFloat) -> CGSize {
        let aspect = CGFloat(min(max(spec.aspect, 0.1), 10.0))
        let fraction = CGFloat(min(max(spec.widthFraction, 0.02), 4.0))
        let width = max(1.0, canvasWidth * fraction)
        return CGSize(width: width, height: max(1.0, width / aspect))
    }

    /// Ukuran bitmap objek (piksel kanvas) pada skala piksel 1.
    static func naturalSize(_ object: CanvasObject, canvasWidth: CGFloat) -> CGSize {
        switch object.type {
        case .text:
            guard let t = object.text else { return CGSize.zero }
            let fs = max(1.0, CGFloat(t.fontSize) * canvasWidth)
            let m = TextRenderer.measure(t, canvasWidth: canvasWidth)
            let pad = TextRenderer.padding(for: t, fontSize: fs)
            return CGSize(width: m.width + pad * 2.0, height: m.height + pad * 2.0)
        case .bubble:
            guard let b = object.bubble else { return CGSize.zero }
            return BubbleLayout.compute(b, canvasWidth: canvasWidth).bitmapSize
        case .sticker:
            let s = stickerSide(canvasWidth: canvasWidth)
            return CGSize(width: s, height: s)
        case .image:
            guard let spec = object.image else { return CGSize.zero }
            return imageSize(spec, canvasWidth: canvasWidth)
        }
    }

    /// Bitmap objek. `pixelScale` > 1 membuat bitmap lebih tajam (dipakai saat objek diperbesar).
    /// `assets` dibutuhkan untuk foto sisipan (mencari berkasnya di folder assets proyek).
    static func render(_ object: CanvasObject, canvasWidth: CGFloat, pixelScale: CGFloat = 1.0,
                       assets: AssetResolver? = nil) -> UIImage? {
        let cw = canvasWidth * max(0.01, pixelScale)
        switch object.type {
        case .text:
            guard let t = object.text else { return nil }
            return TextRenderer.render(t, canvasWidth: cw)
        case .bubble:
            guard let b = object.bubble else { return nil }
            return BubbleRenderer.render(b, canvasWidth: cw)
        case .sticker:
            guard let s = object.sticker else { return nil }
            return StickerRenderer.render(s, flipX: object.flipX, side: stickerSide(canvasWidth: cw))
        case .image:
            guard let spec = object.image, let resolver = assets, let source = resolver(spec.assetID) else {
                return nil
            }
            return renderImage(source, spec: spec, flipX: object.flipX, canvasWidth: cw)
        }
    }

    /// Foto sisipan menjadi bitmap seukuran `imageSize` (sudah dicerminkan bila perlu).
    private static func renderImage(_ source: CIImage, spec: ImageSpec, flipX: Bool, canvasWidth: CGFloat) -> UIImage? {
        let size = imageSize(spec, canvasWidth: canvasWidth)
        let w = max(1.0, size.width.rounded())
        let h = max(1.0, size.height.rounded())
        let src = source.fkNormalized()
        let e = src.extent
        if e.isEmpty || e.isInfinite || e.width < 1 || e.height < 1 { return nil }
        var t = CGAffineTransform(scaleX: w / e.width, y: h / e.height)
        if flipX {
            t = t.concatenating(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: w, ty: 0))
        }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        let scaled = src.transformed(by: t).cropped(to: rect)
        guard let cg = RenderEngine.shared.context.createCGImage(scaled, from: rect) else { return nil }
        return UIImage(cgImage: cg, scale: 1.0, orientation: UIImage.Orientation.up)
    }

    /// Bagian objek yang memengaruhi isi bitmap (bukan posisi, skala, putaran, atau opasitas).
    /// Dipakai untuk memutuskan apakah bitmap perlu digambar ulang.
    static func contentKey(_ object: CanvasObject) -> CanvasObject {
        var key = object
        key.cx = 0.5
        key.cy = 0.5
        key.scale = 1.0
        key.rotation = 0
        key.opacity = 1.0
        return key
    }

    // MARK: Menempelkan pada citra Core Image

    /// Menempelkan semua objek (urutan array = urutan tumpukan, terakhir di paling atas).
    /// `assets` dibutuhkan bila ada foto sisipan.
    static func composite(_ objects: [CanvasObject], over image: CIImage, assets: AssetResolver? = nil) -> CIImage {
        if objects.isEmpty { return image }
        let base = image.fkNormalized()
        let extent = base.extent
        if extent.isEmpty || extent.isInfinite { return image }
        var result = base
        for object in objects {
            guard let layer = placedLayer(for: object, extent: extent, assets: assets) else { continue }
            var mode = ImageBlend.normal
            if object.type == ObjectType.image, let spec = object.image {
                mode = spec.blend
            }
            result = blend(layer, mode: mode, over: result, extent: extent)
        }
        return result.cropped(to: extent)
    }

    /// Lapisan objek yang sudah diposisikan pada kanvas (belum diberi opasitas).
    struct PlacedLayer {
        var image: CIImage
        /// Persegi putih seukuran foto sisipan (diputar dan diskalakan sama seperti fotonya); nil untuk objek lain.
        var footprint: CIImage?
        var opacity: CGFloat
    }

    static func placedLayer(for object: CanvasObject, extent: CGRect, assets: AssetResolver?) -> PlacedLayer? {
        let canvasW = extent.width
        let canvasH = extent.height
        let natural = naturalSize(object, canvasWidth: canvasW)
        if natural.width < 1 || natural.height < 1 { return nil }

        let wanted = CGFloat(max(0.02, object.scale))
        let tx = extent.minX + CGFloat(object.cx) * canvasW
        let ty = extent.minY + (1.0 - CGFloat(object.cy)) * canvasH
        let opacity = CGFloat(fkClamp(object.opacity, 0.0, 1.0))

        if object.type == ObjectType.image {
            guard let spec = object.image, let resolver = assets, let source = resolver(spec.assetID) else {
                return nil
            }
            let src = source.fkNormalized()
            let e = src.extent
            if e.isEmpty || e.isInfinite || e.width < 1 || e.height < 1 { return nil }
            let sx = natural.width * wanted / e.width
            let sy = natural.height * wanted / e.height
            var t = CGAffineTransform(translationX: tx, y: ty)
            t = t.rotated(by: -CGFloat(object.rotation))
            t = t.scaledBy(x: object.flipX ? -sx : sx, y: sy)
            t = t.translatedBy(x: -e.width / 2.0, y: -e.height / 2.0)
            let white = CIImage(color: CIColor(red: 1, green: 1, blue: 1, alpha: 1))
            let footprint = white.cropped(to: CGRect(x: 0, y: 0, width: e.width, height: e.height)).transformed(by: t)
            return PlacedLayer(image: src.transformed(by: t), footprint: footprint, opacity: opacity)
        }

        // Bitmap digambar lebih besar bila objek diperbesar, supaya tetap tajam (maksimum 4x dan 8192 px).
        var pixelScale = min(max(1.0, wanted), 4.0)
        let longest = max(natural.width, natural.height) * pixelScale
        if longest > 8192.0 {
            pixelScale = pixelScale * 8192.0 / longest
        }
        guard let bitmap = render(object, canvasWidth: canvasW, pixelScale: pixelScale),
              let cg = bitmap.cgImage else {
            return nil
        }
        let bw = CGFloat(cg.width)
        let bh = CGFloat(cg.height)
        if bw < 1 || bh < 1 { return nil }

        // Skala dari piksel bitmap ke piksel kanvas.
        let k = (natural.width * wanted) / bw

        var t = CGAffineTransform(translationX: tx, y: ty)
        t = t.rotated(by: -CGFloat(object.rotation))
        t = t.scaledBy(x: k, y: k)
        t = t.translatedBy(x: -bw / 2.0, y: -bh / 2.0)
        return PlacedLayer(image: CIImage(cgImage: cg).transformed(by: t), footprint: nil, opacity: opacity)
    }

    /// Memudarkan lapisan (mengalikan alfa).
    static func faded(_ image: CIImage, opacity: CGFloat) -> CIImage {
        if opacity >= 0.999 { return image }
        return image.fk("CIColorMatrix", [
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: opacity)
        ])
    }

    /// Menempelkan satu lapisan pada `base` dengan mode campur `mode`. Hasil dipangkas ke `extent`.
    static func blend(_ layer: PlacedLayer, mode: ImageBlend, over base: CIImage, extent: CGRect) -> CIImage {
        let top = faded(layer.image, opacity: layer.opacity)
        switch mode {
        case .normal:
            return top.composited(over: base).cropped(to: extent)
        case .multiply:
            // Kalikan: warna dikalikan dengan yang di bawahnya (lebih gelap). Bagian lapisan yang
            // transparan tidak mengubah apa pun.
            return top.fk("CIMultiplyBlendMode", ["inputBackgroundImage": base]).cropped(to: extent)
        case .add:
            // Tambah: dijumlahkan dalam ruang warna sRGB (seperti aplikasi foto pada umumnya),
            // bukan dalam cahaya linear, supaya hasilnya sama dengan yang dibayangkan pengguna.
            // CILinearDodgeBlendMode menjaga alfa tetap benar (tidak lebih dari 1); bila filter
            // itu tidak ada, dipakai penjumlahan biasa.
            let fg = top.fk("CILinearToSRGBToneCurve")
            let bg = base.fk("CILinearToSRGBToneCurve")
            let params: [String: Any] = ["inputBackgroundImage": bg]
            let sum = fg.fkApply("CILinearDodgeBlendMode", params)
                ?? fg.fk("CIAdditionCompositing", params)
            return sum.fk("CISRGBToneCurveToLinear").cropped(to: extent)
        case .replace:
            // Ganti: seluruh persegi foto sisipan menimpa piksel di bawahnya, termasuk bagian yang
            // transparan (di sana foto di bawahnya ikut menjadi transparan).
            guard let footprint = layer.footprint else {
                return top.composited(over: base).cropped(to: extent)
            }
            let cleared = base.fk("CISourceOutCompositing", ["inputBackgroundImage": footprint])
            let replaced = layer.image.composited(over: cleared).cropped(to: extent)
            if layer.opacity >= 0.999 { return replaced }
            // Opasitas < 1: campuran antara hasil ganti dan gambar semula.
            let mixed = base.fk("CIDissolveTransition", [
                "inputTargetImage": replaced,
                "inputTime": Double(layer.opacity)
            ])
            return mixed.cropped(to: extent)
        }
    }
}
