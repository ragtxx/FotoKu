import CoreImage
import CoreGraphics

/// Implementasi efek instan. Semua memakai CIFilter bawaan. Citra masukan selalu
/// berextent mulai (0, 0); hasil dipotong ke extent masukan oleh FilterLibrary.apply.
enum FX {

    static func minSide(_ img: CIImage) -> Double {
        return Double(min(img.extent.width, img.extent.height))
    }

    // MARK: Pembantu

    /// Noise abu-abu dengan ukuran butiran relatif terhadap gambar (pratinjau dan ekspor serupa).
    static func grayNoise(for img: CIImage) -> CIImage? {
        guard let generator = CIFilter(name: "CIRandomGenerator")?.outputImage else { return nil }
        let e = img.extent
        let longSide = Double(max(e.width, e.height))
        let s = CGFloat(max(1.0, longSide / 2048.0))
        let small = CGRect(x: 0, y: 0, width: e.width / s + 2, height: e.height / s + 2)
        var noise = generator.cropped(to: small)
        if s > 1.001 {
            noise = noise.transformed(by: CGAffineTransform(scaleX: s, y: s))
        }
        let gray = noise.fk("CIColorMatrix", [
            "inputRVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputBVector": CIVector(x: 1, y: 0, z: 0, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1)
        ])
        return gray.cropped(to: e)
    }

    /// Mask lingkaran: putih di tengah, hitam di luar. Pusat dalam pecahan (y ke bawah).
    static func radialMask(extent e: CGRect, centerX: Double, centerY: Double,
                           inner: Double, outer: Double) -> CIImage? {
        let cx = e.minX + CGFloat(centerX) * e.width
        let cy = e.minY + (1.0 - CGFloat(centerY)) * e.height
        let gradient = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": CIVector(x: cx, y: cy),
            "inputRadius0": inner,
            "inputRadius1": max(outer, inner + 1.0),
            "inputColor0": CIColor(red: 1, green: 1, blue: 1, alpha: 1),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 1)
        ])
        return gradient?.outputImage?.cropped(to: e)
    }

    static func channelGains(_ img: CIImage, r: Double, g: Double, b: Double,
                             biasR: Double = 0, biasG: Double = 0, biasB: Double = 0) -> CIImage {
        return img.fk("CIColorMatrix", [
            "inputRVector": CIVector(x: CGFloat(r), y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: CGFloat(g), z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: CGFloat(b), w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            "inputBiasVector": CIVector(x: CGFloat(biasR), y: CGFloat(biasG), z: CGFloat(biasB), w: 0)
        ])
    }

    // MARK: Efek

    static func boost(_ img: CIImage) -> CIImage {
        let o = img.fk("CIColorControls", ["inputSaturation": 1.35, "inputContrast": 1.12])
        return o.fk("CIVibrance", ["inputAmount": 0.7])
    }

    static func filmGrain(_ img: CIImage) -> CIImage {
        guard let noise = grayNoise(for: img) else { return img }
        return noise.fk("CISoftLightBlendMode", ["inputBackgroundImage": img])
    }

    static func lomo(_ img: CIImage) -> CIImage {
        var o = img.fk("CIColorControls", ["inputContrast": 1.22, "inputSaturation": 1.3])
        o = channelGains(o, r: 1.05, g: 1.0, b: 0.92)
        let e = o.extent
        return o.fk("CIVignetteEffect", [
            "inputCenter": CIVector(x: e.midX, y: e.midY),
            "inputRadius": hypot(Double(e.width), Double(e.height)) * 0.38,
            "inputIntensity": 1.0,
            "inputFalloff": 0.6
        ])
    }

    static func crossProcess(_ img: CIImage) -> CIImage {
        return img.fk("CIColorPolynomial", [
            "inputRedCoefficients": CIVector(x: 0.0, y: 1.55, z: -1.1, w: 0.55),
            "inputGreenCoefficients": CIVector(x: 0.0, y: 0.9, z: 0.6, w: -0.5),
            "inputBlueCoefficients": CIVector(x: 0.1, y: 0.55, z: 0.35, w: 0.0)
        ])
    }

    static func fauxHDR(_ img: CIImage) -> CIImage {
        var o = img.fk("CIHighlightShadowAdjust", ["inputShadowAmount": 0.9, "inputHighlightAmount": 0.7])
        o = o.fk("CIUnsharpMask", ["inputRadius": max(2.0, minSide(img) * 0.02), "inputIntensity": 1.1])
        return o.fk("CIVibrance", ["inputAmount": 0.6])
    }

    static func fading(_ img: CIImage) -> CIImage {
        let o = img.fk("CIColorControls", ["inputSaturation": 0.62, "inputContrast": 0.88])
        return channelGains(o, r: 0.94, g: 0.94, b: 0.92, biasR: 0.07, biasG: 0.06, biasB: 0.04)
    }

    static func popColor(_ img: CIImage) -> CIImage {
        let o = img.fk("CIColorControls", ["inputSaturation": 1.6, "inputContrast": 1.12])
        return o.fk("CIVibrance", ["inputAmount": 0.7])
    }

    static func popArt(_ img: CIImage) -> CIImage {
        let o = img.fk("CIColorControls", ["inputSaturation": 2.0, "inputContrast": 1.35])
        return o.fk("CIColorPosterize", ["inputLevels": 4.0])
    }

    static func posterize(_ img: CIImage) -> CIImage {
        return img.fk("CIColorPosterize", ["inputLevels": 5.0])
    }

    static func neon(_ img: CIImage) -> CIImage {
        let edges = img.fk("CIEdges", ["inputIntensity": 8.0])
        let vivid = edges.fk("CIColorControls", ["inputSaturation": 1.8, "inputContrast": 1.2])
        return vivid.fk("CIBloom", ["inputRadius": max(2.0, minSide(img) * 0.012), "inputIntensity": 1.0])
    }

    static func heatMap(_ img: CIImage) -> CIImage {
        let stops: [(Double, Double, Double)] = [
            (0.0, 0.0, 0.35), (0.0, 0.45, 1.0), (0.1, 0.9, 0.4), (1.0, 0.85, 0.0), (1.0, 0.1, 0.05)
        ]
        return ColorCube.apply(img, key: "heatmap") { r, g, b in
            return ColorCube.gradient(stops, ColorCube.luminance(r, g, b))
        }
    }

    static func xray(_ img: CIImage) -> CIImage {
        return ColorCube.apply(img, key: "xray") { r, g, b in
            let l = 1.0 - ColorCube.luminance(r, g, b)
            return (l * 0.55, l * 0.85, min(1.0, l * 1.05 + 0.1))
        }
    }

    static func pencil(_ img: CIImage) -> CIImage {
        let gray = img.fkGrayscale()
        let inverted = gray.fk("CIColorInvert")
        let blurred = inverted.fkBlurred(radius: max(2.0, minSide(img) * 0.012))
        return blurred.fk("CIColorDodgeBlendMode", ["inputBackgroundImage": gray])
    }

    static func gritty(_ img: CIImage) -> CIImage {
        var o = img.fk("CIColorControls", ["inputContrast": 1.3, "inputSaturation": 0.65])
        o = o.fk("CIUnsharpMask", ["inputRadius": max(1.5, minSide(img) * 0.004), "inputIntensity": 1.4])
        if let noise = grayNoise(for: o) {
            o = noise.fk("CIOverlayBlendMode", ["inputBackgroundImage": o])
        }
        return o
    }

    static func glow(_ img: CIImage) -> CIImage {
        return img.fk("CIBloom", ["inputRadius": max(3.0, minSide(img) * 0.02), "inputIntensity": 1.0])
    }

    static func softGlow(_ img: CIImage) -> CIImage {
        let blurred = img.fkBlurred(radius: max(3.0, minSide(img) * 0.015))
        let layer = blurred.fk("CIExposureAdjust", ["inputEV": -0.7])
        return layer.fk("CIScreenBlendMode", ["inputBackgroundImage": img])
    }

    static func duotone(_ img: CIImage, _ p: EffectParams) -> CIImage {
        let c0 = (p.color ?? RGBAColor(r: 0.10, g: 0.05, b: 0.35)).ciColor
        let c1 = (p.color2 ?? RGBAColor(r: 1.0, g: 0.65, b: 0.55)).ciColor
        return img.fk("CIFalseColor", ["inputColor0": c0, "inputColor1": c1])
    }

    static func colorize(_ img: CIImage, _ p: EffectParams) -> CIImage {
        let c = (p.color ?? RGBAColor(r: 0.85, g: 0.55, b: 0.25)).ciColor
        return img.fk("CIColorMonochrome", ["inputColor": c, "inputIntensity": 1.0])
    }

    static func tint(_ img: CIImage, _ p: EffectParams) -> CIImage {
        let c = p.color ?? RGBAColor(r: 0.25, g: 0.6, b: 1.0)
        let wash = CIImage(color: CIColor(red: CGFloat(c.r), green: CGFloat(c.g), blue: CGFloat(c.b), alpha: 0.55))
            .cropped(to: img.extent)
        return wash.composited(over: img)
    }

    static func pixelize(_ img: CIImage, _ p: EffectParams) -> CIImage {
        let scale = max(2.0, minSide(img) * (0.004 + 0.07 * fkClamp(p.strength, 0, 1)))
        return img.fk("CIPixellate", ["inputCenter": CIVector(x: 0, y: 0), "inputScale": scale])
    }

    static func focalBlur(_ img: CIImage, _ p: EffectParams) -> CIImage {
        let m = minSide(img)
        let blurred = img.fkBlurred(radius: max(4.0, m * 0.025))
        guard let mask = radialMask(extent: img.extent, centerX: p.centerX ?? 0.5, centerY: p.centerY ?? 0.5,
                                    inner: m * 0.18, outer: m * 0.45) else { return blurred }
        return img.fkMasked(background: blurred, mask: mask)
    }

    static func tiltShift(_ img: CIImage, _ p: EffectParams) -> CIImage {
        let e = img.extent
        let h = Double(e.height)
        let center = Double(e.minY) + (1.0 - (p.centerY ?? 0.5)) * h
        let band = h * 0.12
        let span = h * 0.22

        func ramp(from y0: Double, to y1: Double) -> CIImage? {
            let f = CIFilter(name: "CILinearGradient", parameters: [
                "inputPoint0": CIVector(x: 0, y: CGFloat(y0)),
                "inputPoint1": CIVector(x: 0, y: CGFloat(y1)),
                "inputColor0": CIColor(red: 0, green: 0, blue: 0, alpha: 1),
                "inputColor1": CIColor(red: 1, green: 1, blue: 1, alpha: 1)
            ])
            return f?.outputImage?.cropped(to: e)
        }

        guard let upper = ramp(from: center + band, to: center + band + span),
              let lower = ramp(from: center - band, to: center - band - span) else { return img }
        let mask = upper.fk("CIAdditionCompositing", ["inputBackgroundImage": lower])
        let blurred = img.fkBlurred(radius: max(4.0, minSide(img) * 0.02))
        return blurred.fkMasked(background: img, mask: mask)
    }

    static func outline(_ img: CIImage) -> CIImage {
        let edges = img.fk("CIEdges", ["inputIntensity": 5.0])
        let dark = edges.fk("CIColorInvert")
        return dark.fk("CIMultiplyBlendMode", ["inputBackgroundImage": img])
    }

    static func circleSplash(_ img: CIImage, _ p: EffectParams) -> CIImage {
        let m = minSide(img)
        let gray = img.fkGrayscale()
        guard let mask = radialMask(extent: img.extent, centerX: p.centerX ?? 0.5, centerY: p.centerY ?? 0.5,
                                    inner: m * 0.14, outer: m * 0.26) else { return img }
        return img.fkMasked(background: gray, mask: mask)
    }

    static func crystallize(_ img: CIImage) -> CIImage {
        return img.fk("CICrystallize", ["inputRadius": max(3.0, minSide(img) * 0.02),
                                        "inputCenter": CIVector(x: 0, y: 0)])
    }

    static func pointillize(_ img: CIImage) -> CIImage {
        return img.fk("CIPointillize", ["inputRadius": max(2.0, minSide(img) * 0.012),
                                        "inputCenter": CIVector(x: 0, y: 0)])
    }

    static func halftone(_ img: CIImage) -> CIImage {
        return img.fk("CIDotScreen", ["inputCenter": CIVector(x: 0, y: 0), "inputAngle": 0.6,
                                      "inputWidth": max(3.0, minSide(img) * 0.012), "inputSharpness": 0.8])
    }

    static func hexel(_ img: CIImage) -> CIImage {
        return img.fk("CIHexagonalPixellate", ["inputCenter": CIVector(x: 0, y: 0),
                                               "inputScale": max(4.0, minSide(img) * 0.03)])
    }

    static func vivid(_ img: CIImage) -> CIImage {
        let o = img.fk("CIVibrance", ["inputAmount": 1.0])
        return o.fk("CIColorControls", ["inputContrast": 1.1])
    }
}
