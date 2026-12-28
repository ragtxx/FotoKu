import Foundation
import ImageIO
import UIKit

/// Menyiapkan gambar dari berkas menjadi aset proyek (foto sisipan): orientasi EXIF diterapkan,
/// diperkecil bila lebih besar dari `maxPixel`, disimpan sebagai PNG bila ada transparansi
/// dan sebagai JPEG bila tidak ada.
enum ImageAssets {

    struct Prepared {
        let data: Data
        let fileExtension: String
        let pixelSize: CGSize

        /// Lebar dibagi tinggi.
        var aspect: Double {
            return Double(pixelSize.width) / Double(max(1.0, pixelSize.height))
        }
    }

    static func prepare(url: URL, maxPixel: Int = 2048) -> Prepared? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = ImageLoader.thumbnail(source: source, maxPixel: maxPixel) else {
            return nil
        }
        var hasAlpha: Bool
        let info = cg.alphaInfo
        hasAlpha = (info == CGImageAlphaInfo.first || info == CGImageAlphaInfo.last
                    || info == CGImageAlphaInfo.premultipliedFirst || info == CGImageAlphaInfo.premultipliedLast)
        if let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
           let flag = props[kCGImagePropertyHasAlpha] as? NSNumber {
            hasAlpha = flag.boolValue
        }
        let size = CGSize(width: cg.width, height: cg.height)
        if hasAlpha {
            guard let png = UIImage(cgImage: cg).pngData() else { return nil }
            return Prepared(data: png, fileExtension: "png", pixelSize: size)
        }
        guard let jpeg = ImageLoader.jpegData(from: cg, quality: 0.92) else { return nil }
        return Prepared(data: jpeg, fileExtension: "jpg", pixelSize: size)
    }

    /// Lebar awal foto sisipan (pecahan lebar kanvas): paling lebar setengah kanvas, dan tingginya
    /// tidak lebih dari setengah tinggi kanvas. `canvasAspect` = tinggi kanvas dibagi lebarnya.
    static func defaultWidthFraction(aspect: Double, canvasAspect: Double) -> Double {
        let a = fkClamp(aspect, 0.1, 10.0)
        let c = fkClamp(canvasAspect, 0.1, 10.0)
        return fkClamp(min(0.5, 0.5 * c * a), 0.1, 0.5)
    }
}
