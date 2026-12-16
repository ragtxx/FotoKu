import CoreImage
import CoreGraphics

extension DistortKind {
    /// Nama tampilan (kunci terjemahan).
    var title: String {
        switch self {
        case .bulge: return "Gembung & Cubit"
        case .twirl: return "Pusaran"
        case .spherize: return "Bola"
        case .circularWrap: return "Lingkar"
        case .dizziness: return "Pusing"
        case .stretchH: return "Tarik Mendatar"
        case .stretchV: return "Tarik Tegak"
        }
    }
}

/// Distorsi geometri memakai CIFilter bawaan.
enum DistortPipeline {

    static func apply(_ p: DistortParams, to input: CIImage) -> CIImage {
        let amount = fkClamp(p.amount, -1, 1)
        if abs(amount) < 0.001 { return input }
        let e = input.extent
        let m = Double(min(e.width, e.height))
        let center = CIVector(x: e.minX + CGFloat(p.centerX) * e.width,
                              y: e.minY + CGFloat(1.0 - p.centerY) * e.height)
        let radius = max(2.0, m * fkClamp(p.radius, 0.05, 1.0))
        let src = input.clampedToExtent()
        var out: CIImage

        switch p.kind {
        case .bulge:
            out = src.fk("CIBumpDistortion", [
                "inputCenter": center, "inputRadius": radius, "inputScale": amount
            ])
        case .spherize:
            out = src.fk("CIBumpDistortion", [
                "inputCenter": center, "inputRadius": radius * 1.5, "inputScale": amount
            ])
        case .twirl:
            out = src.fk("CITwirlDistortion", [
                "inputCenter": center, "inputRadius": radius, "inputAngle": amount * 2.0 * Double.pi
            ])
        case .circularWrap:
            let wrapped = input.fk("CICircularWrap", [
                "inputCenter": center, "inputRadius": radius, "inputAngle": amount * Double.pi
            ])
            let background = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: e)
            out = wrapped.composited(over: background)
        case .dizziness:
            let zoomed = src.fk("CIZoomBlur", [
                "inputCenter": center, "inputAmount": abs(amount) * m * 0.05
            ])
            out = zoomed.fk("CITwirlDistortion", [
                "inputCenter": center, "inputRadius": radius * 1.6, "inputAngle": amount * Double.pi
            ])
        case .stretchH:
            out = src.fk("CIBumpDistortionLinear", [
                "inputCenter": center, "inputRadius": radius, "inputAngle": 0.0, "inputScale": amount
            ])
        case .stretchV:
            out = src.fk("CIBumpDistortionLinear", [
                "inputCenter": center, "inputRadius": radius, "inputAngle": Double.pi / 2.0, "inputScale": amount
            ])
        }
        return out.cropped(to: e)
    }
}
