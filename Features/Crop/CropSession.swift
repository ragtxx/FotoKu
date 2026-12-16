import Foundation
import CoreGraphics
import SwiftUI

/// Pilihan rasio. `ratio` = lebar/tinggi dalam piksel; nil berarti bebas atau mengikuti gambar asli.
struct CropAspect: Identifiable, Equatable {
    let id: String
    let title: String
    let ratio: CGFloat?

    static let free = CropAspect(id: "free", title: "Bebas", ratio: nil)
    static let original = CropAspect(id: "original", title: "Asli", ratio: nil)

    static let presets: [CropAspect] = [
        CropAspect.free,
        CropAspect.original,
        CropAspect(id: "1:1", title: "Persegi 1:1", ratio: 1.0),
        CropAspect(id: "4:3", title: "4:3", ratio: 4.0 / 3.0),
        CropAspect(id: "3:4", title: "3:4", ratio: 3.0 / 4.0),
        CropAspect(id: "3:2", title: "3:2", ratio: 3.0 / 2.0),
        CropAspect(id: "2:3", title: "2:3", ratio: 2.0 / 3.0),
        CropAspect(id: "16:9", title: "16:9", ratio: 16.0 / 9.0),
        CropAspect(id: "9:16", title: "9:16", ratio: 9.0 / 16.0),
        CropAspect(id: "5:4", title: "5:4", ratio: 5.0 / 4.0),
        CropAspect(id: "4:5", title: "4:5", ratio: 4.0 / 5.0),
        CropAspect(id: "golden", title: "Rasio emas", ratio: 1.618)
    ]
}

/// Keadaan alat potong yang dibagi antara panel dan lapisan di atas kanvas.
final class CropSession: ObservableObject {
    /// Rect potong, ternormalisasi (0...1) terhadap bingkai gambar, sumbu y ke bawah.
    @Published var rect = CGRect(x: 0, y: 0, width: 1, height: 1)
    @Published var angle: Double = 0
    @Published var presetID = "free"
    /// Rasio piksel (lebar/tinggi) yang dikunci; nil = bebas.
    @Published var pixelRatio: CGFloat? = nil

    private(set) var imageAspect: CGFloat = 1

    var bounds: CGRect {
        return CropMath.inscribedBounds(imageAspect: imageAspect, angleDegrees: angle)
    }

    /// Rasio ternormalisasi untuk CropMath.adjust.
    var normalizedRatio: CGFloat? {
        guard let r = pixelRatio else { return nil }
        return r / max(imageAspect, 0.01)
    }

    func begin(imageSize: CGSize) {
        imageAspect = imageSize.height > 0 ? imageSize.width / imageSize.height : 1
        angle = 0
        presetID = "free"
        pixelRatio = nil
        rect = CGRect(x: 0, y: 0, width: 1, height: 1)
    }

    func select(_ aspect: CropAspect) {
        presetID = aspect.id
        if aspect.id == "free" {
            pixelRatio = nil
            return
        }
        let ratio = aspect.id == "original" ? imageAspect : (aspect.ratio ?? imageAspect)
        pixelRatio = ratio
        rect = CropMath.fit(aspect: ratio, imageAspect: imageAspect, in: bounds)
    }

    func selectCustom(width: Double, height: Double) {
        if width <= 0 || height <= 0 { return }
        presetID = "custom"
        let ratio = CGFloat(width / height)
        pixelRatio = ratio
        rect = CropMath.fit(aspect: ratio, imageAspect: imageAspect, in: bounds)
    }

    /// Kunci atau lepas proporsi pada rect saat ini (mode bebas).
    func setLocked(_ locked: Bool) {
        if locked {
            pixelRatio = (rect.width * imageAspect) / max(rect.height, 0.0001)
            if presetID == "free" { presetID = "locked" }
        } else {
            pixelRatio = nil
            presetID = "free"
        }
    }

    var isLocked: Bool {
        return pixelRatio != nil
    }

    func setAngle(_ value: Double) {
        angle = value
        rect = CropMath.constrain(rect, to: bounds)
    }

    func params() -> CropParams {
        let x = min(max(Double(rect.minX), 0), 1)
        let y = min(max(Double(rect.minY), 0), 1)
        let w = min(max(Double(rect.width), 0.01), 1 - x)
        let h = min(max(Double(rect.height), 0.01), 1 - y)
        return CropParams(x: x, y: y, w: w, h: h, angle: angle)
    }
}
