import XCTest
import UIKit
import ImageIO
import UniformTypeIdentifiers
@testable import FotoKu

private func piTempFolder() -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("fk-pi-" + UUID().uuidString,
                                                                            isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

/// Menjalankan putaran event sampai syarat terpenuhi atau waktu habis.
private func piWaitUntil(_ timeout: TimeInterval = 30, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    return condition()
}

/// Kamus properti dengan lokasi (Jakarta: 6.2088 S, 106.8456 E), tanggal, dan kamera.
private func piSampleProperties() -> [CFString: Any] {
    let gps: [CFString: Any] = [
        kCGImagePropertyGPSLatitude: 6.2088,
        kCGImagePropertyGPSLatitudeRef: "S",
        kCGImagePropertyGPSLongitude: 106.8456,
        kCGImagePropertyGPSLongitudeRef: "E",
        kCGImagePropertyGPSAltitude: 12.0,
        kCGImagePropertyGPSAltitudeRef: 0
    ]
    let exif: [CFString: Any] = [
        kCGImagePropertyExifDateTimeOriginal: "2024:05:17 14:03:09",
        kCGImagePropertyExifExposureTime: 1.0 / 120.0,
        kCGImagePropertyExifFNumber: 1.8,
        kCGImagePropertyExifISOSpeedRatings: [200],
        kCGImagePropertyExifFocalLength: 26.0,
        kCGImagePropertyExifLensModel: "Lensa Uji 26mm"
    ]
    let tiff: [CFString: Any] = [
        kCGImagePropertyTIFFMake: "KameraUji",
        kCGImagePropertyTIFFModel: "Model X"
    ]
    return [
        kCGImagePropertyGPSDictionary: gps,
        kCGImagePropertyExifDictionary: exif,
        kCGImagePropertyTIFFDictionary: tiff
    ]
}

/// Menulis JPEG kecil dengan properti metadata tertentu.
private func piWriteJPEG(to url: URL, width: Int = 64, height: Int = 48,
                         properties: [CFString: Any]?) throws {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
    let image = renderer.image { ctx in
        UIColor.orange.setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        UIColor.blue.setFill()
        ctx.fill(CGRect(x: 0, y: 0, width: width / 2, height: height / 2))
    }
    guard let cg = image.cgImage,
          let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil) else {
        throw ProjectStoreError.cannotWrite
    }
    if let props = properties {
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
    } else {
        CGImageDestinationAddImage(dest, cg, nil)
    }
    if !CGImageDestinationFinalize(dest) {
        throw ProjectStoreError.cannotWrite
    }
}

final class PhotoInfoTests: XCTestCase {

    // MARK: Membaca kamus properti

    func testParseLocationWithHemispheres() {
        func props(_ lat: Double, _ latRef: String, _ lon: Double, _ lonRef: String) -> [CFString: Any] {
            let gps: [CFString: Any] = [
                kCGImagePropertyGPSLatitude: lat,
                kCGImagePropertyGPSLatitudeRef: latRef,
                kCGImagePropertyGPSLongitude: lon,
                kCGImagePropertyGPSLongitudeRef: lonRef
            ]
            return [kCGImagePropertyGPSDictionary: gps]
        }
        let jakarta = PhotoMetadata.location(from: props(6.2088, "S", 106.8456, "E"))
        XCTAssertEqual(jakarta?.latitude ?? 0, -6.2088, accuracy: 1e-9)
        XCTAssertEqual(jakarta?.longitude ?? 0, 106.8456, accuracy: 1e-9)

        let newYork = PhotoMetadata.location(from: props(40.7128, "N", 74.0060, "W"))
        XCTAssertEqual(newYork?.latitude ?? 0, 40.7128, accuracy: 1e-9)
        XCTAssertEqual(newYork?.longitude ?? 0, -74.0060, accuracy: 1e-9)

        // Tanpa arah: dianggap utara dan timur.
        let gps: [CFString: Any] = [kCGImagePropertyGPSLatitude: 10.0, kCGImagePropertyGPSLongitude: 20.0]
        let plain = PhotoMetadata.location(from: [kCGImagePropertyGPSDictionary: gps])
        XCTAssertEqual(plain?.latitude ?? 0, 10.0, accuracy: 1e-9)
        XCTAssertEqual(plain?.longitude ?? 0, 20.0, accuracy: 1e-9)
    }

    func testImplausibleLocationsAreIgnored() {
        func props(_ lat: Double?, _ lon: Double?) -> [CFString: Any] {
            var gps: [CFString: Any] = [:]
            if let la = lat { gps[kCGImagePropertyGPSLatitude] = la }
            if let lo = lon { gps[kCGImagePropertyGPSLongitude] = lo }
            return [kCGImagePropertyGPSDictionary: gps]
        }
        XCTAssertNil(PhotoMetadata.location(from: props(91, 10)))
        XCTAssertNil(PhotoMetadata.location(from: props(10, 181)))
        XCTAssertNil(PhotoMetadata.location(from: props(0, 0)))
        XCTAssertNil(PhotoMetadata.location(from: props(Double.nan, 10)))
        XCTAssertNil(PhotoMetadata.location(from: props(10, nil)))
        XCTAssertNil(PhotoMetadata.location(from: [:]))
        XCTAssertNotNil(PhotoMetadata.location(from: props(90, 180)))
    }

    func testParseCameraAndExposure() {
        var props = piSampleProperties()
        props[kCGImagePropertyPixelWidth] = 4000
        props[kCGImagePropertyPixelHeight] = 3000
        let meta = PhotoMetadata.parse(properties: props)
        XCTAssertEqual(meta.cameraMake, "KameraUji")
        XCTAssertEqual(meta.cameraModel, "Model X")
        XCTAssertEqual(meta.cameraText, "KameraUji Model X")
        XCTAssertEqual(meta.lensModel, "Lensa Uji 26mm")
        XCTAssertEqual(meta.exposureTime ?? 0, 1.0 / 120.0, accuracy: 1e-9)
        XCTAssertEqual(meta.fNumber ?? 0, 1.8, accuracy: 1e-9)
        XCTAssertEqual(meta.iso, 200)
        XCTAssertEqual(meta.focalLength ?? 0, 26.0, accuracy: 1e-9)
        XCTAssertEqual(meta.exposureSummary, "1/120 s · f/1.8 · ISO 200 · 26 mm")
        XCTAssertEqual(meta.altitude ?? 0, 12.0, accuracy: 1e-9)
        XCTAssertEqual(meta.altitudeText, "12 m")
        XCTAssertEqual(meta.pixelWidth, 4000)
        XCTAssertEqual(meta.pixelHeight, 3000)
        XCTAssertTrue(meta.hasShootingInfo)
        XCTAssertNotNil(meta.location)
    }

    func testAltitudeBelowSeaLevelIsNegative() {
        let gps: [CFString: Any] = [
            kCGImagePropertyGPSLatitude: 31.5,
            kCGImagePropertyGPSLongitude: 35.4,
            kCGImagePropertyGPSAltitude: 430.0,
            kCGImagePropertyGPSAltitudeRef: 1
        ]
        let meta = PhotoMetadata.parse(properties: [kCGImagePropertyGPSDictionary: gps])
        XCTAssertEqual(meta.altitude ?? 0, -430.0, accuracy: 1e-9)
        XCTAssertEqual(meta.altitudeText, "-430 m")
    }

    func testDateTakenKeepsTheCameraWallClock() {
        let meta = PhotoMetadata.parse(properties: piSampleProperties())
        guard let date = meta.dateTaken else {
            XCTFail("tanggal tidak terbaca")
            return
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let c = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        XCTAssertEqual(c.year, 2024)
        XCTAssertEqual(c.month, 5)
        XCTAssertEqual(c.day, 17)
        XCTAssertEqual(c.hour, 14)
        XCTAssertEqual(c.minute, 3)
        XCTAssertEqual(c.second, 9)

        let broken: [CFString: Any] = [kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "bukan tanggal"] as [CFString: Any]]
        XCTAssertNil(PhotoMetadata.parse(properties: broken).dateTaken)
    }

    func testOrientationSwapsDimensions() {
        let rotated = PhotoMetadata.parse(properties: [
            kCGImagePropertyPixelWidth: 4000,
            kCGImagePropertyPixelHeight: 3000,
            kCGImagePropertyOrientation: 6
        ])
        XCTAssertEqual(rotated.pixelWidth, 3000)
        XCTAssertEqual(rotated.pixelHeight, 4000)
        let upright = PhotoMetadata.parse(properties: [
            kCGImagePropertyPixelWidth: 4000,
            kCGImagePropertyPixelHeight: 3000,
            kCGImagePropertyOrientation: 1
        ])
        XCTAssertEqual(upright.pixelWidth, 4000)
        XCTAssertEqual(upright.pixelHeight, 3000)
    }

    func testEmptyPropertiesGiveNoShootingInfo() {
        let meta = PhotoMetadata.parse(properties: [:])
        XCTAssertFalse(meta.hasShootingInfo)
        XCTAssertNil(meta.location)
        XCTAssertNil(meta.exposureSummary)
        XCTAssertNil(meta.cameraText)
    }

    func testCarriesGPS() {
        XCTAssertFalse(PhotoMetadata.carriesGPS(properties: [:]))
        let versionOnly: [CFString: Any] = [kCGImagePropertyGPSVersion: [2, 2, 0, 0]]
        XCTAssertFalse(PhotoMetadata.carriesGPS(properties: [kCGImagePropertyGPSDictionary: versionOnly]))
        let withAltitude: [CFString: Any] = [kCGImagePropertyGPSAltitude: 3.0]
        XCTAssertTrue(PhotoMetadata.carriesGPS(properties: [kCGImagePropertyGPSDictionary: withAltitude]))
        XCTAssertTrue(PhotoMetadata.carriesGPS(properties: piSampleProperties()))
    }

    // MARK: Teks tampilan

    func testExposureText() {
        func text(_ t: Double) -> String? {
            var m = PhotoMetadata()
            m.exposureTime = t
            return m.exposureText
        }
        XCTAssertEqual(text(1.0 / 120.0), "1/120 s")
        XCTAssertEqual(text(1.0 / 4.0), "1/4 s")
        XCTAssertEqual(text(0.4), "1/2.5 s")
        XCTAssertEqual(text(0.5), "0.5 s")
        XCTAssertEqual(text(2), "2 s")
        XCTAssertEqual(text(2.5), "2.5 s")
        XCTAssertEqual(text(30), "30 s")
        XCTAssertNil(text(0))
        XCTAssertNil(text(-1))
    }

    func testApertureIsoAndFocalLengthText() {
        var m = PhotoMetadata()
        m.fNumber = 1.78
        m.iso = 125
        m.focalLength = 6.86
        XCTAssertEqual(m.apertureText, "f/1.8")
        XCTAssertEqual(m.isoText, "ISO 125")
        XCTAssertEqual(m.focalLengthText, "6.9 mm")
        m.fNumber = 2.0
        m.focalLength = 50.0
        XCTAssertEqual(m.apertureText, "f/2")
        XCTAssertEqual(m.focalLengthText, "50 mm")
    }

    func testCameraTextDoesNotRepeatTheMake() {
        var m = PhotoMetadata()
        m.cameraMake = "Apple"
        m.cameraModel = "iPhone 15 Pro"
        XCTAssertEqual(m.cameraText, "Apple iPhone 15 Pro")
        m.cameraMake = "Canon"
        m.cameraModel = "Canon EOS R5"
        XCTAssertEqual(m.cameraText, "Canon EOS R5")
        m.cameraMake = "Sony"
        m.cameraModel = nil
        XCTAssertEqual(m.cameraText, "Sony")
        m.cameraMake = nil
        m.cameraModel = "Model Z"
        XCTAssertEqual(m.cameraText, "Model Z")
    }

    func testCoordinateTextAndMapsURL() {
        let p = GeoPoint(latitude: -6.2088, longitude: 106.8456)
        XCTAssertEqual(p.text, "-6.20880, 106.84560")
        let url = p.mapsURL(label: "Lokasi foto")
        XCTAssertNotNil(url)
        let string = url?.absoluteString ?? ""
        XCTAssertTrue(string.hasPrefix("https://maps.apple.com/"), string)
        XCTAssertTrue(string.contains("ll=-6.20880"), string)
        XCTAssertTrue(string.contains(",106.84560") || string.contains("%2C106.84560"), string)
    }

    func testTrimmedNumber() {
        XCTAssertEqual(PhotoMetadata.trimmed(2.0, decimals: 1), "2")
        XCTAssertEqual(PhotoMetadata.trimmed(2.26, decimals: 1), "2.3")
        XCTAssertEqual(PhotoMetadata.trimmed(120.4, decimals: 0), "120")
        XCTAssertEqual(PhotoMetadata.trimmed(-3.0, decimals: 0), "-3")
        XCTAssertEqual(PhotoMetadata.trimmed(10.0, decimals: 1), "10")
    }

    // MARK: Berkas sungguhan

    func testReadFromFile() throws {
        let dir = piTempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("foto.jpg")
        try piWriteJPEG(to: url, width: 80, height: 60, properties: piSampleProperties())

        guard let meta = PhotoMetadata.read(url: url) else {
            XCTFail("berkas tidak terbaca")
            return
        }
        XCTAssertEqual(meta.pixelWidth, 80)
        XCTAssertEqual(meta.pixelHeight, 60)
        XCTAssertEqual(meta.fileType, "JPEG")
        XCTAssertGreaterThan(meta.fileSize ?? 0, 100)
        XCTAssertEqual(meta.cameraMake, "KameraUji")
        XCTAssertEqual(meta.iso, 200)
        XCTAssertEqual(meta.location?.latitude ?? 0, -6.2088, accuracy: 1e-4)
        XCTAssertEqual(meta.location?.longitude ?? 0, 106.8456, accuracy: 1e-4)
        XCTAssertNotNil(meta.dateTaken)
    }

    func testReadFailsForANonImage() throws {
        let dir = piTempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("teks.jpg")
        try Data("bukan gambar".utf8).write(to: url)
        XCTAssertNil(PhotoMetadata.read(url: url))
        XCTAssertThrowsError(try GeotagRemover.removeGeotag(at: url))
    }

    // MARK: Hapus geotag

    func testRemoveGeotagWithoutRecompressing() throws {
        let dir = piTempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("foto.jpg")
        try piWriteJPEG(to: url, width: 80, height: 60, properties: piSampleProperties())
        XCTAssertNotNil(PhotoMetadata.read(url: url)?.location)

        let result = try GeotagRemover.removeGeotag(at: url)
        XCTAssertEqual(result, GeotagRemovalResult.removed)

        guard let after = PhotoMetadata.read(url: url) else {
            XCTFail("berkas tidak terbaca setelah geotag dihapus")
            return
        }
        XCTAssertNil(after.location)
        XCTAssertNil(after.altitude)
        XCTAssertEqual(after.pixelWidth, 80)
        XCTAssertEqual(after.pixelHeight, 60)
        // Metadata lain tidak ikut hilang.
        XCTAssertEqual(after.cameraMake, "KameraUji")
        XCTAssertEqual(after.iso, 200)
        XCTAssertNotNil(after.dateTaken)
        // Gambarnya masih bisa didekode.
        XCTAssertNotNil(ImageLoader.thumbnail(url: url, maxPixel: 64))

        // Berkas sementara tidak tertinggal.
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(leftovers, ["foto.jpg"])
    }

    func testRemoveGeotagByRewritingThePhoto() throws {
        let dir = piTempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("foto.jpg")
        try piWriteJPEG(to: url, width: 90, height: 40, properties: piSampleProperties())

        let result = try GeotagRemover.removeGeotag(at: url, forceReencode: true)
        XCTAssertEqual(result, GeotagRemovalResult.removed)

        guard let after = PhotoMetadata.read(url: url) else {
            XCTFail("berkas tidak terbaca setelah geotag dihapus")
            return
        }
        XCTAssertNil(after.location)
        XCTAssertEqual(after.pixelWidth, 90)
        XCTAssertEqual(after.pixelHeight, 40)
        XCTAssertNotNil(ImageLoader.thumbnail(url: url, maxPixel: 64))
        let leftovers = try FileManager.default.contentsOfDirectory(atPath: dir.path)
        XCTAssertEqual(leftovers, ["foto.jpg"])
    }

    func testPhotoWithoutLocationIsLeftUntouched() throws {
        let dir = piTempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("foto.jpg")
        var props = piSampleProperties()
        props.removeValue(forKey: kCGImagePropertyGPSDictionary)
        try piWriteJPEG(to: url, properties: props)
        let before = try Data(contentsOf: url)

        let result = try GeotagRemover.removeGeotag(at: url)
        XCTAssertEqual(result, GeotagRemovalResult.nothingToRemove)
        let after = try Data(contentsOf: url)
        XCTAssertEqual(before, after)
    }

    func testPhotoWithNoMetadataAtAllIsLeftUntouched() throws {
        let dir = piTempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("foto.jpg")
        try piWriteJPEG(to: url, properties: nil)
        let before = try Data(contentsOf: url)
        XCTAssertEqual(try GeotagRemover.removeGeotag(at: url), GeotagRemovalResult.nothingToRemove)
        XCTAssertEqual(try Data(contentsOf: url), before)
    }

    // MARK: Proyek

    func testImportKeepsTheLocationAndRemovalClearsItEverywhere() throws {
        let dir = piTempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("sumber.jpg")
        try piWriteJPEG(to: source, width: 120, height: 80, properties: piSampleProperties())

        let store = ProjectStore(root: dir.appendingPathComponent("Projects", isDirectory: true))
        let doc = try store.createFromFile(source, name: "Uji lokasi", option: ImportSizeOption.maximum)
        XCTAssertEqual(doc.latitude ?? 0, -6.2088, accuracy: 1e-4)
        XCTAssertEqual(doc.longitude ?? 0, 106.8456, accuracy: 1e-4)
        XCTAssertNotNil(PhotoMetadata.read(url: store.originalURL(for: doc))?.location)

        let vm = EditorViewModel(projectID: doc.id, store: store)
        vm.load()
        XCTAssertTrue(piWaitUntil { vm.displayImage != nil })
        XCTAssertNotNil(vm.recordedLocation)

        var outcome: GeotagOutcome? = nil
        vm.removeGeotag { outcome = $0 }
        XCTAssertTrue(piWaitUntil { outcome != nil })
        XCTAssertEqual(outcome, GeotagOutcome.removed)
        XCTAssertNil(vm.recordedLocation)

        // Berkas asli tanpa GPS, dan project.json (disimpan di latar belakang) tanpa lokasi.
        XCTAssertNil(PhotoMetadata.read(url: store.originalURL(for: doc))?.location)
        XCTAssertTrue(piWaitUntil {
            guard let saved = try? store.load(id: doc.id) else { return false }
            return saved.latitude == nil && saved.longitude == nil
        })
        // Foto sumber milik pengguna tidak tersentuh.
        XCTAssertNotNil(PhotoMetadata.read(url: source)?.location)

        // Tombol kedua kali: tidak ada lagi yang dihapus.
        var second: GeotagOutcome? = nil
        vm.removeGeotag { second = $0 }
        XCTAssertTrue(piWaitUntil { second != nil })
        XCTAssertEqual(second, GeotagOutcome.nothingToRemove)
    }

    func testRecordedLocationSurvivesAResizedImportUntilRemoved() throws {
        let dir = piTempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("lebar.jpg")
        // Sisi terpanjang > 2048 px supaya opsi "cepat" memperkecilnya (dan membuang EXIF).
        try piWriteJPEG(to: source, width: 2200, height: 40, properties: piSampleProperties())

        let store = ProjectStore(root: dir.appendingPathComponent("Projects", isDirectory: true))
        let doc = try store.createFromFile(source, name: "Kecil", option: ImportSizeOption.fast)
        XCTAssertEqual(doc.pixelWidth, 2048)
        XCTAssertNotNil(doc.latitude)
        XCTAssertNil(PhotoMetadata.read(url: store.originalURL(for: doc))?.location)

        let vm = EditorViewModel(projectID: doc.id, store: store)
        vm.load()
        XCTAssertTrue(piWaitUntil { vm.displayImage != nil })
        XCTAssertNotNil(vm.recordedLocation)

        var outcome: GeotagOutcome? = nil
        vm.removeGeotag { outcome = $0 }
        XCTAssertTrue(piWaitUntil { outcome != nil })
        XCTAssertEqual(outcome, GeotagOutcome.removed)
        XCTAssertNil(vm.recordedLocation)
        XCTAssertTrue(piWaitUntil {
            guard let saved = try? store.load(id: doc.id) else { return false }
            return saved.latitude == nil && saved.longitude == nil
        })
    }

    func testBlankProjectHasNoLocation() throws {
        let dir = piTempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ProjectStore(root: dir)
        let doc = try store.createBlank(width: 100, height: 100, color: RGBAColor.white, name: "Kosong")
        let vm = EditorViewModel(projectID: doc.id, store: store)
        vm.load()
        XCTAssertTrue(piWaitUntil { vm.displayImage != nil })
        XCTAssertNil(vm.recordedLocation)

        var loadedMeta: PhotoMetadata? = nil
        var finished = false
        vm.loadPhotoMetadata { meta in
            loadedMeta = meta
            finished = true
        }
        XCTAssertTrue(piWaitUntil { finished })
        XCTAssertNotNil(loadedMeta)
        XCTAssertNil(loadedMeta?.location)
        XCTAssertEqual(loadedMeta?.pixelWidth, 100)
        XCTAssertEqual(loadedMeta?.fileType, "PNG")
    }
}
