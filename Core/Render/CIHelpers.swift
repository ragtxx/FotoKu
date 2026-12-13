import CoreImage
import CoreGraphics
import UIKit

@inline(__always)
func fkClamp(_ value: Double, _ lo: Double, _ hi: Double) -> Double {
    return min(max(value, lo), hi)
}

extension CIImage {
    /// Menerapkan CIFilter berdasarkan nama. Kunci parameter yang tidak dikenal filter
    /// diabaikan (aman dari crash). Mengembalikan nil bila filter tidak ada atau gagal.
    func fkApply(_ name: String, _ params: [String: Any] = [:]) -> CIImage? {
        guard let filter = CIFilter(name: name) else { return nil }
        filter.setValue(self, forKey: kCIInputImageKey)
        let keys = filter.inputKeys
        for (key, value) in params {
            if keys.contains(key) {
                filter.setValue(value, forKey: key)
            }
        }
        return filter.outputImage
    }

    /// Seperti fkApply, tetapi mengembalikan citra asli bila filter gagal.
    func fk(_ name: String, _ params: [String: Any] = [:]) -> CIImage {
        return fkApply(name, params) ?? self
    }

    /// Menggeser citra agar extent dimulai di (0, 0).
    func fkNormalized() -> CIImage {
        let e = extent
        if e.isInfinite || e.isEmpty { return self }
        if e.origin == CGPoint.zero { return self }
        return transformed(by: CGAffineTransform(translationX: -e.origin.x, y: -e.origin.y))
    }

    /// Blur Gaussian yang menjaga ukuran citra.
    func fkBlurred(radius: Double) -> CIImage {
        if radius < 0.05 { return self }
        let e = extent
        let blurred = clampedToExtent().fk("CIGaussianBlur", ["inputRadius": radius])
        return blurred.cropped(to: e)
    }

    /// Campuran linear: hasil = self * (1 - amount) + other * amount. Extent keduanya harus sama.
    func fkBlended(with other: CIImage, amount: Double) -> CIImage {
        let t = fkClamp(amount, 0, 1)
        if t <= 0.001 { return self }
        if t >= 0.999 { return other.cropped(to: extent) }
        let faded = other.fk("CIColorMatrix", [
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: CGFloat(t))
        ])
        return faded.composited(over: self).cropped(to: extent)
    }

    /// Terapkan `self` di area putih mask dan `background` di area hitam.
    func fkMasked(background: CIImage, mask: CIImage) -> CIImage {
        return fk("CIBlendWithMask", [
            "inputBackgroundImage": background,
            "inputMaskImage": mask
        ])
    }

    /// Citra satu warna dengan ukuran tertentu.
    static func fkSolid(_ color: RGBAColor, rect: CGRect) -> CIImage {
        return CIImage(color: color.ciColor).cropped(to: rect)
    }

    /// Versi skala abu-abu (desaturasi penuh).
    func fkGrayscale() -> CIImage {
        return fk("CIColorControls", ["inputSaturation": 0.0])
    }
}
