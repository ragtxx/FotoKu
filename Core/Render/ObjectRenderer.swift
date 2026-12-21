import UIKit
import CoreImage
import CoreGraphics

/// Menggambar objek kanvas (teks, balon, stiker) menjadi bitmap dan menempelkannya pada citra.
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
        }
    }

    /// Bitmap objek. `pixelScale` > 1 membuat bitmap lebih tajam (dipakai saat objek diperbesar).
    static func render(_ object: CanvasObject, canvasWidth: CGFloat, pixelScale: CGFloat = 1.0) -> UIImage? {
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
        }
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
    static func composite(_ objects: [CanvasObject], over image: CIImage) -> CIImage {
        if objects.isEmpty { return image }
        let base = image.fkNormalized()
        let extent = base.extent
        if extent.isEmpty || extent.isInfinite { return image }
        var result = base
        for object in objects {
            if let layer = layerImage(for: object, extent: extent) {
                result = layer.composited(over: result)
            }
        }
        return result.cropped(to: extent)
    }

    private static func layerImage(for object: CanvasObject, extent: CGRect) -> CIImage? {
        let canvasW = extent.width
        let canvasH = extent.height
        let natural = naturalSize(object, canvasWidth: canvasW)
        if natural.width < 1 || natural.height < 1 { return nil }

        let wanted = CGFloat(max(0.02, object.scale))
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

        let tx = extent.minX + CGFloat(object.cx) * canvasW
        let ty = extent.minY + (1.0 - CGFloat(object.cy)) * canvasH

        var t = CGAffineTransform(translationX: tx, y: ty)
        t = t.rotated(by: -CGFloat(object.rotation))
        t = t.scaledBy(x: k, y: k)
        t = t.translatedBy(x: -bw / 2.0, y: -bh / 2.0)

        var layer = CIImage(cgImage: cg).transformed(by: t)
        let opacity = fkClamp(object.opacity, 0.0, 1.0)
        if opacity < 0.999 {
            layer = layer.fk("CIColorMatrix", [
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(opacity))
            ])
        }
        return layer
    }
}
