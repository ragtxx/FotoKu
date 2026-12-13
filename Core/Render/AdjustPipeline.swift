import CoreImage
import CoreGraphics

/// Penyesuaian warna berbasis slider. Semua parameter ruang (radius, ukuran) dihitung
/// relatif terhadap ukuran gambar agar hasil pratinjau dan ekspor serupa.
enum AdjustPipeline {
    static func apply(_ p: AdjustParams, to input: CIImage) -> CIImage {
        if p.isIdentity { return input }
        let extent = input.extent
        let w = Double(extent.width)
        let h = Double(extent.height)
        let minSide = min(w, h)
        var img = input

        // 1. Eksposur
        if p.exposure != 0 {
            img = img.fk("CIExposureAdjust", ["inputEV": p.exposure * 2.0])
        }

        // 2. Bayangan dan sorotan
        if p.shadows != 0 || p.highlights != 0 {
            let shadowAmount = max(0.0, p.shadows)
            let highlightAmount = 1.0 + min(0.0, p.highlights)
            img = img.fk("CIHighlightShadowAdjust", [
                "inputShadowAmount": shadowAmount,
                "inputHighlightAmount": highlightAmount
            ])
            let deeperShadows = min(0.0, p.shadows)
            let brighterHighlights = max(0.0, p.highlights)
            if deeperShadows != 0 || brighterHighlights != 0 {
                img = img.fk("CIToneCurve", [
                    "inputPoint0": CIVector(x: 0.0, y: 0.0),
                    "inputPoint1": CIVector(x: 0.25, y: CGFloat(0.25 + 0.18 * deeperShadows)),
                    "inputPoint2": CIVector(x: 0.5, y: 0.5),
                    "inputPoint3": CIVector(x: 0.75, y: CGFloat(0.75 + 0.18 * brighterHighlights)),
                    "inputPoint4": CIVector(x: 1.0, y: 1.0)
                ])
            }
        }

        // 3. Kecerahan, kontras, saturasi
        if p.brightness != 0 || p.contrast != 0 || p.saturation != 0 {
            img = img.fk("CIColorControls", [
                "inputBrightness": p.brightness * 0.5,
                "inputContrast": 1.0 + p.contrast * 0.6,
                "inputSaturation": 1.0 + p.saturation
            ])
        }

        // 4. Hue
        if p.hue != 0 {
            img = img.fk("CIHueAdjust", ["inputAngle": p.hue * Double.pi])
        }

        // 5. Suhu dan tint (penguatan kanal; arah pasti: suhu + = lebih hangat, tint + = lebih magenta)
        if p.temperature != 0 || p.tint != 0 {
            let rGain = 1.0 + 0.30 * p.temperature + 0.08 * p.tint
            let gGain = 1.0 - 0.30 * p.tint
            let bGain = 1.0 - 0.30 * p.temperature + 0.08 * p.tint
            img = img.fk("CIColorMatrix", [
                "inputRVector": CIVector(x: CGFloat(rGain), y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: CGFloat(gGain), z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(bGain), w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 0)
            ])
        }

        // 6. Matte (hitam terangkat, kontras lembut)
        if p.matte > 0 {
            let b = p.matte * 0.14
            img = img.fk("CIColorMatrix", [
                "inputRVector": CIVector(x: CGFloat(1.0 - b), y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: CGFloat(1.0 - b), z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(1.0 - b), w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                "inputBiasVector": CIVector(x: CGFloat(b), y: CGFloat(b), z: CGFloat(b), w: 0)
            ])
            img = img.fk("CIColorControls", ["inputSaturation": 1.0 - p.matte * 0.2])
        }

        // 7. Vignette
        if p.vignette > 0 {
            let radius = hypot(w, h) * 0.5 * (1.15 - 0.6 * p.vignette)
            img = img.fk("CIVignetteEffect", [
                "inputCenter": CIVector(x: extent.midX, y: extent.midY),
                "inputRadius": radius,
                "inputIntensity": p.vignette,
                "inputFalloff": 0.5
            ])
        }

        // 8. Spotlight (tengah terang, tepi digelapkan)
        if p.spotlight > 0 {
            let center = CIVector(x: extent.midX, y: extent.midY)
            let gradient = CIFilter(name: "CIRadialGradient", parameters: [
                "inputCenter": center,
                "inputRadius0": minSide * 0.22,
                "inputRadius1": minSide * 0.75,
                "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 1),
                "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 1)
            ])
            if let mask = gradient?.outputImage?.cropped(to: extent) {
                let dark = img.fk("CIExposureAdjust", ["inputEV": -2.2 * p.spotlight])
                img = img.fkMasked(background: dark, mask: mask)
            }
        }

        // 9. Ketajaman
        if p.sharpness > 0 {
            img = img.fk("CIUnsharpMask", [
                "inputRadius": max(1.0, minSide * 0.0035),
                "inputIntensity": p.sharpness * 1.6
            ])
        }

        // 10. Blur
        if p.blur > 0 {
            img = img.fkBlurred(radius: p.blur * minSide * 0.02)
        }

        // 11. Inversi dan skala abu-abu
        if p.invert {
            img = img.fk("CIColorInvert")
        }
        if p.grayscale {
            img = img.fkGrayscale()
        }

        return img.cropped(to: extent)
    }
}
