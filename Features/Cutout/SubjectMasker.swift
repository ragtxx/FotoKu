import Vision
import CoreVideo
import CoreGraphics

enum SubjectMaskError: Error {
    case noSubject
}

/// Memilih subjek utama foto secara otomatis memakai Vision (di perangkat, tanpa internet).
/// iOS 17 ke atas memakai "foreground instance mask"; iOS 16 memakai segmentasi orang.
enum SubjectMasker {

    /// Mask 8-bit (255 = subjek) berukuran sama dengan `image`. Dipanggil dari thread latar.
    static func subjectMask(for image: CGImage) throws -> GrayMask {
        let width = image.width
        let height = image.height
        let handler = VNImageRequestHandler(cgImage: image, options: [:])

        if #available(iOS 17.0, *) {
            if let mask = foregroundInstanceMask(handler: handler, width: width, height: height) {
                return mask
            }
        }
        return try personMask(handler: handler, width: width, height: height)
    }

    @available(iOS 17.0, *)
    private static func foregroundInstanceMask(handler: VNImageRequestHandler, width: Int, height: Int) -> GrayMask? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        do {
            try handler.perform([request])
            guard let observation = request.results?.first, !observation.allInstances.isEmpty else {
                return nil
            }
            let buffer = try observation.generateScaledMaskForImage(forInstances: observation.allInstances,
                                                                    from: handler)
            guard let raw = MaskCodec.grayMask(from: buffer),
                  let fitted = MaskCodec.resized(raw, width: width, height: height) else {
                return nil
            }
            return MaskCodec.hasSubject(fitted) ? fitted : nil
        } catch {
            return nil
        }
    }

    private static func personMask(handler: VNImageRequestHandler, width: Int, height: Int) throws -> GrayMask {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = VNGeneratePersonSegmentationRequest.QualityLevel.accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try handler.perform([request])
        guard let observation = request.results?.first,
              let raw = MaskCodec.grayMask(from: observation.pixelBuffer),
              let fitted = MaskCodec.resized(raw, width: width, height: height),
              MaskCodec.hasSubject(fitted) else {
            throw SubjectMaskError.noSubject
        }
        return fitted
    }
}
