import Foundation
import UIKit

/// Satu keadaan lama yang bisa dijadikan sumber kuas riwayat.
struct HistorySource: Identifiable, Equatable {
    /// Jumlah langkah yang sudah diterapkan (0 = foto asli).
    let count: Int
    let title: String

    var id: Int {
        return count
    }
}

/// Alat retus: klon, kuas riwayat, warp, dan mata merah. Setiap coretan atau ketukan menjadi satu langkah
/// (satu tahap riwayat), sehingga bisa diurungkan satu per satu.
extension EditorViewModel {

    // MARK: Pembantu

    /// Coretan retus hanya membawa bentuk kuas: jenis dan transparansi diatur oleh langkahnya.
    static func retouchStroke(_ stroke: StrokeSpec) -> StrokeSpec {
        var s = stroke
        s.kind = StrokeKind.color
        s.opacity = 1.0
        return s
    }

    /// Nama singkat sebuah langkah (untuk daftar sumber kuas riwayat).
    static func stepTitle(_ step: EditStep) -> String {
        switch step.kind {
        case .adjust: return L("Warna")
        case .effect: return L("Efek")
        case .crop: return L("Potong")
        case .rotate90: return L("Putar 90°")
        case .rotateFree: return L("Putar bebas")
        case .flip: return L("Cermin")
        case .resize: return L("Ubah ukuran")
        case .border: return L("Bingkai")
        case .distort: return L("Distorsi")
        case .paint: return L("Kuas")
        case .bake: return L("Objek")
        case .cutout: return L("Hapus latar")
        case .background: return L("Warna latar")
        case .clone: return L("Klon")
        case .historyPaint: return L("Kuas riwayat")
        case .warp: return L("Warp")
        case .redEye: return L("Mata merah")
        case .perspective: return L("Perspektif")
        case .scaleRotate: return L("Skala dan putar")
        case .curves: return L("Kurva")
        case .rgbAdjust: return L("RGB")
        case .toneColor: return L("Nada warna")
        case .frame: return L("Bingkai polos")
        }
    }

    // MARK: Klon

    /// Menandai titik sumber klon (`point` 0...1, y ke bawah). Coretan berikutnya menyalin dari sana.
    func chooseCloneSource(_ point: CGPoint) {
        cloneSource = point
        cloneOffset = nil
    }

    func resetCloneSource() {
        cloneSource = nil
        cloneOffset = nil
    }

    /// Menyalin bagian foto di sekitar titik sumber ke area yang dilukis. Jarak sumber dan tujuan ditetapkan
    /// pada coretan pertama lalu dipertahankan, jadi coretan berikutnya tetap menyalin dari tempat yang sejajar.
    func addCloneStroke(_ stroke: StrokeSpec, strength: Double) {
        guard let source = cloneSource, let first = stroke.points.first else {
            noticeText = L("Pilih titik sumber dulu: ketuk bagian foto yang ingin disalin.")
            return
        }
        var offset = cloneOffset
        if offset == nil {
            offset = CGPoint(x: source.x - CGFloat(first.x), y: source.y - CGFloat(first.y))
        }
        guard let used = offset else { return }
        cloneOffset = used

        var spec = RetouchSpec()
        spec.strokes = [EditorViewModel.retouchStroke(stroke)]
        spec.strength = strength
        spec.offsetX = Double(used.x)
        spec.offsetY = Double(used.y)

        // Penanda sumber ikut pindah ke ujung coretan supaya coretan berikutnya mudah disambung.
        if let last = stroke.points.last {
            let nx = min(max(CGFloat(last.x) + used.x, 0.0), 1.0)
            let ny = min(max(CGFloat(last.y) + used.y, 0.0), 1.0)
            cloneSource = CGPoint(x: nx, y: ny)
        }
        commit(EditStep.retouching(StepKind.clone, spec), label: L("Klon"))
    }

    // MARK: Kuas riwayat

    /// Keadaan lama yang bisa dipakai sebagai sumber: semua keadaan sebelum langkah terakhir, selama tidak ada
    /// langkah potong, putar, cermin, ubah ukuran, atau bingkai sesudahnya.
    func historyPaintSources() -> [HistorySource] {
        let steps = state.steps
        var list: [HistorySource] = []
        for k in 0..<steps.count {
            if !RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: steps.count, sourceCount: k) {
                continue
            }
            let title: String
            if k == 0 {
                title = L("Foto asli")
            } else {
                title = String(k) + " · " + EditorViewModel.stepTitle(steps[k - 1])
            }
            list.append(HistorySource(count: k, title: title))
        }
        return list
    }

    /// Mengembalikan area yang dilukis ke keadaan setelah `sourceCount` langkah pertama (0 = foto asli).
    func addHistoryStroke(_ stroke: StrokeSpec, sourceCount: Int, strength: Double) {
        let steps = state.steps
        if !RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: steps.count, sourceCount: sourceCount) {
            noticeText = L("Riwayat ini tidak bisa dipakai karena foto sudah dipotong, diputar, atau dicerminkan sesudahnya.")
            return
        }
        var spec = RetouchSpec()
        spec.strokes = [EditorViewModel.retouchStroke(stroke)]
        spec.strength = strength
        spec.sourceStepCount = sourceCount
        commit(EditStep.retouching(StepKind.historyPaint, spec), label: L("Kuas riwayat"))
    }

    // MARK: Warp

    /// Warp dengan kuas: dorong (ikut arah seretan), kembang, atau kempis.
    func addWarpStroke(_ stroke: StrokeSpec, mode: WarpMode, strength: Double) {
        if mode == WarpMode.push && EditorViewModel.strokeSpan(stroke) < 0.004 { return }
        var spec = RetouchSpec()
        spec.strokes = [EditorViewModel.retouchStroke(stroke)]
        spec.strength = strength
        spec.warpMode = mode
        let label: String
        switch mode {
        case WarpMode.push: label = L("Warp: dorong")
        case WarpMode.grow: label = L("Warp: kembang")
        case WarpMode.shrink: label = L("Warp: kempis")
        }
        commit(EditStep.retouching(StepKind.warp, spec), label: label)
    }

    /// Lebar kotak yang melingkupi coretan (pecahan 0...1), terbesar dari lebar dan tingginya.
    static func strokeSpan(_ stroke: StrokeSpec) -> Double {
        guard let first = stroke.points.first else { return 0.0 }
        var minX = first.x
        var maxX = first.x
        var minY = first.y
        var maxY = first.y
        for p in stroke.points {
            minX = min(minX, p.x)
            maxX = max(maxX, p.x)
            minY = min(minY, p.y)
            maxY = max(maxY, p.y)
        }
        return max(maxX - minX, maxY - minY)
    }

    // MARK: Mata merah

    /// Memperbaiki mata merah di sekitar titik ketukan (`point` 0...1, y ke bawah).
    /// `radius` = pecahan sisi terpendek foto.
    func addRedEye(at point: CGPoint, radius: Double) {
        var spec = RetouchSpec()
        spec.spots = [RedEyeSpot(x: Double(point.x), y: Double(point.y), radius: radius)]
        commit(EditStep.retouching(StepKind.redEye, spec), label: L("Mata merah"))
    }
}
