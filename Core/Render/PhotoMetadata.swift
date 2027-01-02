import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Titik lokasi foto dalam derajat desimal.
struct GeoPoint: Equatable {
    var latitude: Double
    var longitude: Double

    /// Mengembalikan titik bila nilainya masuk akal. Kamera yang belum mendapat sinyal GPS
    /// kadang menulis 0, 0: itu bukan lokasi sungguhan, jadi dianggap tidak ada.
    static func validated(latitude: Double, longitude: Double) -> GeoPoint? {
        if !latitude.isFinite || !longitude.isFinite { return nil }
        if abs(latitude) > 90 || abs(longitude) > 180 { return nil }
        if latitude == 0 && longitude == 0 { return nil }
        return GeoPoint(latitude: latitude, longitude: longitude)
    }

    /// Teks koordinat dengan titik desimal tetap (tidak tergantung bahasa perangkat),
    /// mis. "-6.20880, 106.84560".
    var text: String {
        return String(format: "%.5f, %.5f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
    }

    /// Alamat web Apple Peta untuk membuka titik ini di aplikasi Peta.
    func mapsURL(label: String) -> URL? {
        var parts = URLComponents(string: "https://maps.apple.com/")
        let pair = text.replacingOccurrences(of: " ", with: "")
        parts?.queryItems = [URLQueryItem(name: "ll", value: pair),
                             URLQueryItem(name: "q", value: label)]
        return parts?.url
    }
}

/// Data foto yang dibaca dari berkas asli proyek lewat ImageIO (EXIF, TIFF, GPS).
struct PhotoMetadata: Equatable {
    /// Jenis berkas, mis. "JPEG", "HEIC", "PNG".
    var fileType: String? = nil
    var fileSize: Int64? = nil
    /// Ukuran piksel setelah orientasi EXIF diterapkan.
    var pixelWidth = 0
    var pixelHeight = 0
    /// Waktu pemotretan. Disimpan apa adanya (jam dinding kamera) dengan zona waktu GMT.
    var dateTaken: Date? = nil
    var cameraMake: String? = nil
    var cameraModel: String? = nil
    var lensModel: String? = nil
    var exposureTime: Double? = nil
    var fNumber: Double? = nil
    var iso: Int? = nil
    var focalLength: Double? = nil
    var location: GeoPoint? = nil
    /// Meter di atas permukaan laut (negatif = di bawahnya).
    var altitude: Double? = nil

    // MARK: Membaca

    static func read(url: URL) -> PhotoMetadata? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            return nil
        }
        var meta = parse(properties: props)
        if let type = CGImageSourceGetType(src) {
            meta.fileType = typeName(identifier: type as String)
        }
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           let size = attrs[.size] as? NSNumber {
            meta.fileSize = size.int64Value
        }
        return meta
    }

    /// Mengubah kamus properti ImageIO menjadi `PhotoMetadata`. Murni, mudah diuji.
    static func parse(properties props: [CFString: Any]) -> PhotoMetadata {
        var m = PhotoMetadata()

        let w = int(props[kCGImagePropertyPixelWidth]) ?? 0
        let h = int(props[kCGImagePropertyPixelHeight]) ?? 0
        let orientation = int(props[kCGImagePropertyOrientation]) ?? 1
        if orientation >= 5 && orientation <= 8 {
            m.pixelWidth = h
            m.pixelHeight = w
        } else {
            m.pixelWidth = w
            m.pixelHeight = h
        }

        let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any]
        let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any]

        m.cameraMake = cleaned(tiff?[kCGImagePropertyTIFFMake] as? String)
        m.cameraModel = cleaned(tiff?[kCGImagePropertyTIFFModel] as? String)
        m.lensModel = cleaned(exif?[kCGImagePropertyExifLensModel] as? String)

        let dateText = (exif?[kCGImagePropertyExifDateTimeOriginal] as? String)
            ?? (exif?[kCGImagePropertyExifDateTimeDigitized] as? String)
            ?? (tiff?[kCGImagePropertyTIFFDateTime] as? String)
        if let text = dateText {
            m.dateTaken = exifDateFormatter.date(from: text)
        }

        if let t = double(exif?[kCGImagePropertyExifExposureTime]), t.isFinite, t > 0 {
            m.exposureTime = t
        }
        if let f = double(exif?[kCGImagePropertyExifFNumber]), f.isFinite, f > 0 {
            m.fNumber = f
        }
        if let list = exif?[kCGImagePropertyExifISOSpeedRatings] as? [Any], let first = list.first {
            m.iso = int(first)
        }
        if let f = double(exif?[kCGImagePropertyExifFocalLength]), f.isFinite, f > 0 {
            m.focalLength = f
        }

        m.location = location(from: props)
        if let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
           let alt = double(gps[kCGImagePropertyGPSAltitude]), alt.isFinite {
            let below = (int(gps[kCGImagePropertyGPSAltitudeRef]) ?? 0) == 1
            m.altitude = below ? -abs(alt) : abs(alt)
        }
        return m
    }

    /// Lokasi dari kamus GPS (garis lintang/bujur dengan arah N/S/E/W), atau nil bila tidak ada
    /// atau tidak masuk akal.
    static func location(from props: [CFString: Any]) -> GeoPoint? {
        guard let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any],
              let lat = double(gps[kCGImagePropertyGPSLatitude]),
              let lon = double(gps[kCGImagePropertyGPSLongitude]) else {
            return nil
        }
        let latRef = ((gps[kCGImagePropertyGPSLatitudeRef] as? String) ?? "N").uppercased()
        let lonRef = ((gps[kCGImagePropertyGPSLongitudeRef] as? String) ?? "E").uppercased()
        let signedLat = latRef.hasPrefix("S") ? -abs(lat) : lat
        let signedLon = lonRef.hasPrefix("W") ? -abs(lon) : lon
        return GeoPoint.validated(latitude: signedLat, longitude: signedLon)
    }

    /// Apakah kamus GPS memuat sesuatu selain nomor versi (lokasi, ketinggian, arah, waktu GPS ...).
    static func carriesGPS(properties props: [CFString: Any]) -> Bool {
        guard let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any] else { return false }
        let versionKey = kCGImagePropertyGPSVersion as String
        for key in gps.keys {
            if (key as String) != versionKey { return true }
        }
        return false
    }

    // MARK: Teks untuk tampilan

    /// "1/120 s", "0.5 s", "2 s".
    var exposureText: String? {
        guard let t = exposureTime, t > 0 else { return nil }
        if t >= 0.5 {
            return PhotoMetadata.trimmed(t, decimals: 1) + " s"
        }
        let d = 1.0 / t
        return "1/" + PhotoMetadata.trimmed(d, decimals: d < 10 ? 1 : 0) + " s"
    }

    /// "f/1.8".
    var apertureText: String? {
        guard let f = fNumber, f > 0 else { return nil }
        return "f/" + PhotoMetadata.trimmed(f, decimals: 1)
    }

    /// "ISO 100".
    var isoText: String? {
        guard let value = iso, value > 0 else { return nil }
        return "ISO \(value)"
    }

    /// "26 mm".
    var focalLengthText: String? {
        guard let f = focalLength, f > 0 else { return nil }
        return PhotoMetadata.trimmed(f, decimals: 1) + " mm"
    }

    /// "1/120 s · f/1.8 · ISO 100 · 26 mm" (hanya bagian yang ada).
    var exposureSummary: String? {
        let parts = [exposureText, apertureText, isoText, focalLengthText].compactMap { $0 }
        if parts.isEmpty { return nil }
        return parts.joined(separator: " · ")
    }

    /// "12 m" atau "-3 m" (di bawah permukaan laut).
    var altitudeText: String? {
        guard let a = altitude else { return nil }
        return PhotoMetadata.trimmed(a, decimals: 0) + " m"
    }

    /// Merek dan model kamera tanpa mengulang nama merek ("Apple iPhone 15", bukan "Apple Apple iPhone 15").
    var cameraText: String? {
        let make = cameraMake ?? ""
        let model = cameraModel ?? ""
        if make.isEmpty && model.isEmpty { return nil }
        if make.isEmpty { return model }
        if model.isEmpty { return make }
        if model.lowercased().hasPrefix(make.lowercased()) { return model }
        return make + " " + model
    }

    /// Ada keterangan pemotretan (tanggal, kamera, eksposur)?
    var hasShootingInfo: Bool {
        return dateTaken != nil || cameraText != nil || lensModel != nil || exposureSummary != nil
    }

    // MARK: Pembantu

    /// Bilangan dengan paling banyak `decimals` angka di belakang koma; ".0" dibuang.
    static func trimmed(_ value: Double, decimals: Int) -> String {
        let text = String(format: "%.\(max(decimals, 0))f", locale: Locale(identifier: "en_US_POSIX"), value)
        if text.contains(".") {
            var result = text
            while result.hasSuffix("0") { result.removeLast() }
            if result.hasSuffix(".") { result.removeLast() }
            return result
        }
        return text
    }

    static func typeName(identifier: String) -> String? {
        guard let type = UTType(identifier), let ext = type.preferredFilenameExtension else { return nil }
        return ext.uppercased()
    }

    /// Format tanggal EXIF "yyyy:MM:dd HH:mm:ss" dibaca sebagai jam dinding (GMT) agar jamnya
    /// tampil sama seperti yang dicatat kamera.
    static let exifDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f
    }()

    private static func double(_ value: Any?) -> Double? {
        if let n = value as? NSNumber { return n.doubleValue }
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        return nil
    }

    private static func int(_ value: Any?) -> Int? {
        guard let d = double(value), d.isFinite, abs(d) < 1.0e9 else { return nil }
        return Int(d)
    }

    private static func cleaned(_ text: String?) -> String? {
        guard let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
        return t
    }
}
