import CoreImage
import CoreGraphics
import UIKit

/// Mencari berkas aset proyek (mask, foto sisipan, dll.) berdasarkan nama relatif.
typealias AssetResolver = (String) -> CIImage?

/// Menjalankan daftar langkah non-destruktif pada citra dasar.
/// Sama persis untuk pratinjau (citra dasar diperkecil) dan ekspor (resolusi penuh).
final class RenderEngine {
    static let shared = RenderEngine()

    let context: CIContext

    init() {
        context = CIContext(options: nil)
    }

    /// Menerapkan satu langkah. Hasil selalu berextent mulai dari (0, 0).
    func applyStep(_ step: EditStep, to input: CIImage, assets: AssetResolver?) -> CIImage {
        let img = input.fkNormalized()
        var out = img
        switch step.kind {
        case .adjust:
            if let p = step.adjust {
                out = AdjustPipeline.apply(p, to: img)
            }
        case .effect:
            if let p = step.effect {
                out = FilterLibrary.apply(p, to: img)
            }
        case .crop:
            if let p = step.crop {
                out = GeometryPipeline.crop(p, img)
            }
        case .rotate90:
            out = GeometryPipeline.rotate90(step.quarterTurns ?? 0, img)
        case .rotateFree:
            if let p = step.rotateFree {
                out = GeometryPipeline.rotateFree(p, img)
            }
        case .flip:
            out = GeometryPipeline.flip(horizontal: step.flipH ?? false,
                                        vertical: step.flipV ?? false, img)
        case .resize:
            if let p = step.resize {
                out = GeometryPipeline.resize(p, img)
            }
        case .border:
            if let p = step.border {
                out = GeometryPipeline.border(p, img)
            }
        case .distort:
            if let p = step.distort {
                out = DistortPipeline.apply(p, to: img)
            }
        case .paint:
            if let strokes = step.paint {
                out = PaintRenderer.apply(strokes, to: img)
            }
        case .bake:
            if let objects = step.objects {
                out = ObjectRenderer.composite(objects, over: img, assets: assets)
            }
        case .cutout:
            if let sel = step.selection, sel.hasContent,
               let mask = SelectionRenderer.maskImage(for: sel, extent: img.extent, assets: assets) {
                let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: img.extent)
                out = img.fkMasked(background: clear, mask: mask).cropped(to: img.extent)
            }
        case .background:
            if let color = step.fill {
                let solid = CIImage.fkSolid(color.withAlpha(1.0), rect: img.extent)
                out = img.composited(over: solid).cropped(to: img.extent)
            }
        }
        // Seleksi: hasil langkah hanya dipakai di area putih mask; di luarnya tetap citra semula.
        if step.isMaskable, let sel = step.selection, sel.hasContent,
           let mask = SelectionRenderer.maskImage(for: sel, extent: img.extent, assets: assets) {
            out = out.cropped(to: img.extent).fkMasked(background: img, mask: mask).cropped(to: img.extent)
        }
        return out.fkNormalized()
    }

    /// Menerapkan semua langkah tersimpan, plus langkah `pending` (pratinjau sementara).
    ///
    /// Coretan yang masih "mengambang" (`livePaint`) selalu ikut digambar. Objek yang masih
    /// mengambang (`liveObjects`) hanya ikut bila `includeLiveObjects` true (ekspor); pada
    /// pratinjau, objek digambar sebagai lapisan terpisah di atas kanvas agar mudah digeser.
    func render(base: CIImage, state: EditState, pending: EditStep?, assets: AssetResolver?,
                includeLiveObjects: Bool = false) -> CIImage {
        var img = base.fkNormalized()
        for step in state.steps {
            img = applyStep(step, to: img, assets: assets)
        }
        var paintApplied = false
        if let p = pending {
            // Langkah geometri mengubah bingkai: coretan yang mengambang ikut "ditempel" lebih dulu,
            // sama seperti yang terjadi saat langkah itu disimpan.
            if p.isGeometric && !state.livePaint.isEmpty {
                img = PaintRenderer.apply(state.livePaint, to: img).fkNormalized()
                paintApplied = true
            }
            img = applyStep(p, to: img, assets: assets)
        }
        if !paintApplied && !state.livePaint.isEmpty {
            img = PaintRenderer.apply(state.livePaint, to: img).fkNormalized()
        }
        if includeLiveObjects && !state.liveObjects.isEmpty {
            img = ObjectRenderer.composite(state.liveObjects, over: img, assets: assets).fkNormalized()
        }
        return img
    }

    func makeCGImage(_ image: CIImage) -> CGImage? {
        let e = image.extent
        if e.isInfinite || e.isEmpty { return nil }
        return context.createCGImage(image, from: e)
    }
}
