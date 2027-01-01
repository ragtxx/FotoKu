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
    /// `historySource` = citra sumber untuk langkah kuas riwayat (hasil setelah beberapa langkah pertama).
    func applyStep(_ step: EditStep, to input: CIImage, assets: AssetResolver?,
                   historySource: CIImage? = nil) -> CIImage {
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
        case .clone:
            if let p = step.retouch {
                out = RetouchPipeline.clone(p, to: img)
            }
        case .historyPaint:
            if let p = step.retouch, let source = historySource {
                out = RetouchPipeline.historyPaint(p, source: source, to: img)
            }
        case .warp:
            if let p = step.retouch {
                out = WarpEngine.apply(p, to: img, context: context)
            }
        case .redEye:
            if let p = step.retouch {
                out = RetouchPipeline.fixRedEye(p, in: img, context: context)
            }
        case .perspective:
            if let p = step.perspective {
                out = GeometryPipeline.perspective(p, img)
            }
        case .scaleRotate:
            if let p = step.scaleRotate {
                out = GeometryPipeline.scaleRotate(p, img)
            }
        case .curves:
            if let p = step.curves {
                out = ColorPipeline.curves(p, img)
            }
        case .rgbAdjust:
            if let p = step.rgbAdjust {
                out = ColorPipeline.rgbAdjust(p, img)
            }
        case .toneColor:
            if let p = step.toneColor {
                out = ColorPipeline.toneColor(p, img)
            }
        case .frame:
            if let p = step.frame {
                out = FramePipeline.apply(p, to: img)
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
        let steps = state.steps

        // Kuas riwayat melukis dari hasil setelah k langkah pertama; hanya yang dibutuhkan disimpan.
        var wanted = Set<Int>()
        for step in steps where step.kind == StepKind.historyPaint {
            if let k = step.retouch?.sourceStepCount { wanted.insert(k) }
        }
        if let p = pending, p.kind == StepKind.historyPaint, let k = p.retouch?.sourceStepCount {
            wanted.insert(k)
        }
        var snapshots: [Int: CIImage] = [:]
        if wanted.contains(0) { snapshots[0] = img }

        for (index, step) in steps.enumerated() {
            var source: CIImage? = nil
            if step.kind == StepKind.historyPaint, let k = step.retouch?.sourceStepCount,
               RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: index, sourceCount: k) {
                source = snapshots[k]
            }
            img = applyCaching(step, index: index, steps: steps, base: base, input: img,
                               assets: assets, historySource: source)
            if wanted.contains(index + 1) { snapshots[index + 1] = img }
        }
        var paintApplied = false
        if let p = pending {
            // Langkah geometri mengubah bingkai: coretan yang mengambang ikut "ditempel" lebih dulu,
            // sama seperti yang terjadi saat langkah itu disimpan.
            if p.isGeometric && !state.livePaint.isEmpty {
                img = PaintRenderer.apply(state.livePaint, to: img).fkNormalized()
                paintApplied = true
            }
            var source: CIImage? = nil
            if p.kind == StepKind.historyPaint, let k = p.retouch?.sourceStepCount,
               RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: steps.count, sourceCount: k) {
                source = snapshots[k]
            }
            img = applyStep(p, to: img, assets: assets, historySource: source)
        }
        if !paintApplied && !state.livePaint.isEmpty {
            img = PaintRenderer.apply(state.livePaint, to: img).fkNormalized()
        }
        if includeLiveObjects && !state.liveObjects.isEmpty {
            img = ObjectRenderer.composite(state.liveObjects, over: img, assets: assets).fkNormalized()
        }
        return img
    }

    /// Seperti `applyStep`, tetapi hasil langkah warp (mahal karena dihitung di CPU) diingat selama
    /// foto dasar dan semua langkah sebelumnya tidak berubah.
    private func applyCaching(_ step: EditStep, index: Int, steps: [EditStep], base: CIImage,
                              input: CIImage, assets: AssetResolver?, historySource: CIImage?) -> CIImage {
        if step.kind != StepKind.warp {
            return applyStep(step, to: input, assets: assets, historySource: historySource)
        }
        let prefix = steps[0...index]
        if let hit = StepResultCache.shared.lookup(base: base, steps: prefix) {
            return hit
        }
        let result = applyStep(step, to: input, assets: assets, historySource: nil)
        let e = result.extent
        if !e.isInfinite && !e.isEmpty && e.width * e.height <= StepResultCache.maxPixels {
            StepResultCache.shared.store(base: base, steps: prefix, result: result)
        }
        return result
    }

    func makeCGImage(_ image: CIImage) -> CGImage? {
        let e = image.extent
        if e.isInfinite || e.isEmpty { return nil }
        return context.createCGImage(image, from: e)
    }
}


/// Ingatan kecil untuk hasil langkah yang mahal (warp). Kuncinya: citra dasar yang sama (objek yang sama)
/// dan daftar langkah yang sama dari awal sampai langkah itu. Hanya untuk gambar kecil (pratinjau).
final class StepResultCache {
    static let shared = StepResultCache()
    /// Gambar lebih besar dari ini (piksel) tidak diingat, supaya ekspor foto besar tidak menimbun memori.
    static let maxPixels: CGFloat = 4_200_000

    private struct Entry {
        let base: CIImage
        let steps: [EditStep]
        let result: CIImage
    }

    private var entries: [Entry] = []
    private let lock = NSLock()
    private let limit = 4

    func lookup(base: CIImage, steps: ArraySlice<EditStep>) -> CIImage? {
        lock.lock()
        defer { lock.unlock() }
        for entry in entries {
            if entry.base === base && entry.steps.count == steps.count && entry.steps.elementsEqual(steps) {
                return entry.result
            }
        }
        return nil
    }

    func store(base: CIImage, steps: ArraySlice<EditStep>, result: CIImage) {
        lock.lock()
        defer { lock.unlock() }
        entries.append(Entry(base: base, steps: Array(steps), result: result))
        if entries.count > limit {
            entries.removeFirst()
        }
    }
}
