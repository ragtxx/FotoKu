import Foundation
import ImageIO

/// Hasil penghapusan geotag dari sebuah berkas foto.
enum GeotagRemovalResult: Equatable {
    /// Data lokasi ada dan sudah dihapus dari berkas.
    case removed
    /// Berkas memang tidak memuat data lokasi; tidak ada yang diubah.
    case nothingToRemove
}

enum GeotagError: Error {
    case cannotRead
    case unsupportedFormat
    case writeFailed
}

/// Menghapus data lokasi (GPS) dari berkas foto asli di folder proyek.
///
/// Cara pertama menyalin berkas lewat ImageIO tanpa mengompres ulang gambar
/// (`CGImageDestinationCopyImageSource` dengan `kCGImageMetadataShouldExcludeGPS`), sehingga
/// piksel dan metadata lain (tanggal, kamera) tetap utuh. Cara ini hanya didukung untuk sebagian
/// format (JPEG, PNG, TIFF). Bila gagal, foto ditulis ulang dengan kamus GPS dikosongkan.
/// Hasil tiap cara diperiksa dengan membaca ulang berkas sebelum menggantikan yang lama,
/// jadi foto tidak pernah rusak setengah jalan.
///
/// Catatan: ImageIO tidak menyaring data lokasi milik pabrikan di dalam MakerNote.
enum GeotagRemover {

    /// - Parameter forceReencode: melewati cara tanpa kompres ulang (dipakai untuk pengujian).
    static func removeGeotag(at url: URL, forceReencode: Bool = false) throws -> GeotagRemovalResult {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            throw GeotagError.cannotRead
        }
        if !PhotoMetadata.carriesGPS(properties: props) {
            return .nothingToRemove
        }
        guard let type = CGImageSourceGetType(src) else {
            throw GeotagError.unsupportedFormat
        }
        let width = intValue(props[kCGImagePropertyPixelWidth])
        let height = intValue(props[kCGImagePropertyPixelHeight])

        let fm = FileManager.default
        let ext = url.pathExtension.isEmpty ? "img" : url.pathExtension
        let temp = url.deletingLastPathComponent()
            .appendingPathComponent("geotag-" + UUID().uuidString + "." + ext)
        defer { try? fm.removeItem(at: temp) }

        var done = false
        if !forceReencode {
            if writeWithoutRecompressing(source: src, type: type, to: temp) {
                done = isClean(temp, width: width, height: height)
            }
            if !done { try? fm.removeItem(at: temp) }
        }
        if !done {
            if writeRecompressed(source: src, type: type, to: temp) {
                done = isClean(temp, width: width, height: height)
            }
            if !done { try? fm.removeItem(at: temp) }
        }
        if !done {
            throw GeotagError.writeFailed
        }
        _ = try fm.replaceItemAt(url, withItemAt: temp)
        return .removed
    }

    // MARK: Menulis

    private static func writeWithoutRecompressing(source: CGImageSource, type: CFString, to url: URL) -> Bool {
        let count = max(CGImageSourceGetCount(source), 1)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type, count, nil) else {
            return false
        }
        let options: [CFString: Any] = [kCGImageMetadataShouldExcludeGPS: true]
        return CGImageDestinationCopyImageSource(dest, source, options as CFDictionary, nil)
    }

    private static func writeRecompressed(source: CGImageSource, type: CFString, to url: URL) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type, 1, nil) else {
            return false
        }
        let properties: [CFString: Any] = [
            kCGImagePropertyGPSDictionary: kCFNull as Any,
            kCGImageDestinationLossyCompressionQuality: 0.95
        ]
        CGImageDestinationAddImageFromSource(dest, source, 0, properties as CFDictionary)
        return CGImageDestinationFinalize(dest)
    }

    // MARK: Memeriksa

    /// Berkas baru bisa dibaca, ukurannya sama, dan tidak lagi memuat data GPS.
    private static func isClean(_ url: URL, width: Int?, height: Int?) -> Bool {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              CGImageSourceGetCount(src) >= 1,
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            return false
        }
        if PhotoMetadata.carriesGPS(properties: props) { return false }
        if let w = width, intValue(props[kCGImagePropertyPixelWidth]) != w { return false }
        if let h = height, intValue(props[kCGImagePropertyPixelHeight]) != h { return false }
        return true
    }

    private static func intValue(_ value: Any?) -> Int? {
        guard let n = value as? NSNumber else { return nil }
        let d = n.doubleValue
        if !d.isFinite || abs(d) > 1.0e9 { return nil }
        return Int(d)
    }
}
