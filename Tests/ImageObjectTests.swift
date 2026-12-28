import XCTest
import CoreImage
import ImageIO
import UIKit
import UniformTypeIdentifiers
@testable import FotoKu

// MARK: - Pembantu

private func imgSolid(_ r: Double, _ g: Double, _ b: Double, width: Int, height: Int) -> CIImage {
    let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b))
    return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
}

/// Piksel pada koordinat Core Image (sumbu y ke atas), nilai sRGB 0...255 (alfa terkali).
private func imgPixel(_ image: CIImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
    var bytes = [UInt8](repeating: 0, count: 4)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let rect = CGRect(x: image.extent.minX + CGFloat(x), y: image.extent.minY + CGFloat(y), width: 1, height: 1)
    RenderEngine.shared.context.render(image, toBitmap: &bytes, rowBytes: 4, bounds: rect,
                                       format: CIFormat.RGBA8, colorSpace: space)
    return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]), Int(bytes[3]))
}

/// Objek foto sisipan dengan lebar `fraction` dari kanvas, di tengah.
private func imageObject(_ name: String, aspect: Double = 1.0, fraction: Double = 0.25,
                         blend: ImageBlend = ImageBlend.normal) -> CanvasObject {
    var object = CanvasObject(type: ObjectType.image)
    object.image = ImageSpec(assetID: name, aspect: aspect, blend: blend, widthFraction: fraction)
    object.cx = 0.5
    object.cy = 0.5
    return object
}

private func resolver(_ table: [String: CIImage]) -> AssetResolver {
    return { name in
        return table[name]
    }
}

/// Gambar 100 x 100: separuh kiri merah pekat, separuh kanan transparan.
private func halfTransparentRed() -> CIImage {
    let clear = CIImage(color: CIColor.clear).cropped(to: CGRect(x: 0, y: 0, width: 100, height: 100))
    let red = imgSolid(1, 0, 0, width: 50, height: 100)
    return red.composited(over: clear)
}

/// Gambar 100 x 100: separuh kiri merah, separuh kanan biru (keduanya pekat).
private func redBlueHalves() -> CIImage {
    let blue = imgSolid(0, 0, 1, width: 100, height: 100)
    let red = imgSolid(1, 0, 0, width: 50, height: 100)
    return red.composited(over: blue)
}

private func tempFolder() -> URL {
    return FileManager.default.temporaryDirectory.appendingPathComponent("fk-img-" + UUID().uuidString,
                                                                         isDirectory: true)
}

final class ImageObjectTests: XCTestCase {

    // MARK: Model

    func testImageObjectSurvivesJSONRoundTrip() throws {
        var object = imageObject("photo-1.png", aspect: 1.5, fraction: 0.4, blend: ImageBlend.multiply)
        object.rotation = 0.7
        object.flipX = true
        let data = try JSONEncoder().encode([object])
        let back = try JSONDecoder().decode([CanvasObject].self, from: data)
        XCTAssertEqual(back.count, 1)
        XCTAssertEqual(back[0], object)
        XCTAssertEqual(back[0].image?.blend, ImageBlend.multiply)
        XCTAssertEqual(back[0].image?.assetID, "photo-1.png")
    }

    func testOldObjectsWithoutImageStillDecode() throws {
        var sticker = CanvasObject(type: ObjectType.sticker)
        sticker.sticker = StickerSpec(id: "hr_red", isEmoji: false)
        let data = try JSONEncoder().encode(sticker)
        let back = try JSONDecoder().decode(CanvasObject.self, from: data)
        XCTAssertNil(back.image)
        XCTAssertEqual(back.type, ObjectType.sticker)
    }

    func testBlendModesListIsComplete() {
        XCTAssertEqual(ImageBlend.allCases.count, 4)
        XCTAssertEqual(ImageBlend(rawValue: "replace"), ImageBlend.replace)
    }

    // MARK: Ukuran

    func testImageSizeFollowsCanvasWidthAndAspect() {
        let spec = ImageSpec(assetID: "a", aspect: 2.0, blend: ImageBlend.normal, widthFraction: 0.5)
        let size = ObjectRenderer.imageSize(spec, canvasWidth: 400)
        XCTAssertEqual(size.width, 200, accuracy: 0.01)
        XCTAssertEqual(size.height, 100, accuracy: 0.01)
        let bigger = ObjectRenderer.imageSize(spec, canvasWidth: 800)
        XCTAssertEqual(bigger.width, 400, accuracy: 0.01)
        XCTAssertEqual(bigger.height, 200, accuracy: 0.01)
    }

    func testImageSizeSurvivesNonsenseValues() {
        let spec = ImageSpec(assetID: "a", aspect: 0.0, blend: ImageBlend.normal, widthFraction: 0.0)
        let size = ObjectRenderer.imageSize(spec, canvasWidth: 400)
        XCTAssertGreaterThan(size.width, 0)
        XCTAssertGreaterThan(size.height, 0)
        XCTAssertFalse(size.width.isNaN || size.height.isNaN)
    }

    func testNaturalSizeUsesImageSpec() {
        let object = imageObject("a", aspect: 0.5, fraction: 0.25)
        let size = ObjectRenderer.naturalSize(object, canvasWidth: 400)
        XCTAssertEqual(size.width, 100, accuracy: 0.01)
        XCTAssertEqual(size.height, 200, accuracy: 0.01)
    }

    func testDefaultWidthFractionKeepsPhotoInsideCanvas() {
        XCTAssertEqual(ImageAssets.defaultWidthFraction(aspect: 1.0, canvasAspect: 1.0), 0.5, accuracy: 0.0001)
        // Foto sangat tinggi: lebar dipersempit supaya tingginya tidak melebihi separuh kanvas.
        XCTAssertEqual(ImageAssets.defaultWidthFraction(aspect: 0.2, canvasAspect: 1.0), 0.1, accuracy: 0.0001)
        // Foto lebar di kanvas lebar: tetap paling lebar setengah kanvas.
        XCTAssertEqual(ImageAssets.defaultWidthFraction(aspect: 4.0, canvasAspect: 0.5), 0.5, accuracy: 0.0001)
    }

    // MARK: Bitmap

    func testBitmapNeedsAssetResolver() {
        let object = imageObject("foto.png", aspect: 2.0, fraction: 0.5)
        XCTAssertNil(ObjectRenderer.render(object, canvasWidth: 400))
        XCTAssertNil(ObjectRenderer.render(object, canvasWidth: 400, pixelScale: 1.0, assets: resolver([:])))
        let table = ["foto.png": imgSolid(0, 1, 0, width: 60, height: 30)]
        guard let bitmap = ObjectRenderer.render(object, canvasWidth: 400, pixelScale: 1.0, assets: resolver(table)) else {
            XCTFail("bitmap")
            return
        }
        XCTAssertEqual(Double(bitmap.size.width), 200, accuracy: 1.0)
        XCTAssertEqual(Double(bitmap.size.height), 100, accuracy: 1.0)
    }

    func testBitmapIsMirroredWhenFlipped() {
        var object = imageObject("rb", aspect: 1.0, fraction: 0.25)
        let table = ["rb": redBlueHalves()]
        guard let normal = ObjectRenderer.render(object, canvasWidth: 400, pixelScale: 1.0, assets: resolver(table)),
              let ncg = normal.cgImage else {
            XCTFail("normal bitmap")
            return
        }
        object.flipX = true
        guard let flipped = ObjectRenderer.render(object, canvasWidth: 400, pixelScale: 1.0, assets: resolver(table)),
              let fcg = flipped.cgImage else {
            XCTFail("flipped bitmap")
            return
        }
        let a = imgPixel(CIImage(cgImage: ncg), 10, 50)    // kiri
        let b = imgPixel(CIImage(cgImage: fcg), 10, 50)
        XCTAssertGreaterThan(a.r, 200)
        XCTAssertLessThan(a.b, 60)
        XCTAssertGreaterThan(b.b, 200)
        XCTAssertLessThan(b.r, 60)
    }

    // MARK: Mode campur

    private func canvas(_ r: Double, _ g: Double, _ b: Double) -> CIImage {
        return imgSolid(r, g, b, width: 400, height: 300)
    }

    func testNormalBlendCoversTheImageBeneath() {
        let object = imageObject("red", fraction: 0.25)
        let table = ["red": imgSolid(1, 0, 0, width: 80, height: 80)]
        let out = ObjectRenderer.composite([object], over: canvas(0, 0, 1), assets: resolver(table))
        XCTAssertEqual(out.extent.width, 400, accuracy: 0.5)
        XCTAssertEqual(out.extent.height, 300, accuracy: 0.5)
        let center = imgPixel(out, 200, 150)
        XCTAssertGreaterThan(center.r, 240)
        XCTAssertLessThan(center.b, 15)
        let corner = imgPixel(out, 5, 5)
        XCTAssertGreaterThan(corner.b, 240)
        XCTAssertLessThan(corner.r, 15)
    }

    func testMissingAssetLeavesImageUntouched() {
        let object = imageObject("tidak-ada", fraction: 0.25)
        let out = ObjectRenderer.composite([object], over: canvas(0.2, 0.4, 0.6), assets: resolver([:]))
        let center = imgPixel(out, 200, 150)
        let plain = imgPixel(canvas(0.2, 0.4, 0.6), 200, 150)
        XCTAssertEqual(center.r, plain.r)
        XCTAssertEqual(center.g, plain.g)
        XCTAssertEqual(center.b, plain.b)
    }

    func testMultiplyBlendDarkensByMultiplyingColors() {
        let object = imageObject("tint", fraction: 0.25, blend: ImageBlend.multiply)
        let table = ["tint": imgSolid(1.0, 0.5, 0.0, width: 80, height: 80)]
        let out = ObjectRenderer.composite([object], over: canvas(0.8, 0.8, 0.8), assets: resolver(table))
        let center = imgPixel(out, 200, 150)
        // 0.8 x (1.0, 0.5, 0.0) = (0.8, 0.4, 0.0) -> (204, 102, 0)
        XCTAssertEqual(center.r, 204, accuracy: 8)
        XCTAssertEqual(center.g, 102, accuracy: 8)
        XCTAssertEqual(center.b, 0, accuracy: 8)
        // Di luar foto sisipan tidak berubah.
        let corner = imgPixel(out, 5, 5)
        XCTAssertEqual(corner.r, 204, accuracy: 3)
        XCTAssertEqual(corner.g, 204, accuracy: 3)
    }

    func testMultiplyWithWhiteChangesNothing() {
        let object = imageObject("white", fraction: 0.25, blend: ImageBlend.multiply)
        let table = ["white": imgSolid(1, 1, 1, width: 80, height: 80)]
        let out = ObjectRenderer.composite([object], over: canvas(0.3, 0.5, 0.7), assets: resolver(table))
        let center = imgPixel(out, 200, 150)
        let plain = imgPixel(canvas(0.3, 0.5, 0.7), 200, 150)
        XCTAssertEqual(center.r, plain.r, accuracy: 3)
        XCTAssertEqual(center.g, plain.g, accuracy: 3)
        XCTAssertEqual(center.b, plain.b, accuracy: 3)
    }

    func testAddBlendBrightensByAddingSRGBValues() {
        let object = imageObject("glow", fraction: 0.25, blend: ImageBlend.add)
        let table = ["glow": imgSolid(0.4, 0.2, 0.0, width: 80, height: 80)]
        let out = ObjectRenderer.composite([object], over: canvas(0.3, 0.3, 0.3), assets: resolver(table))
        let center = imgPixel(out, 200, 150)
        // (0.3 + 0.4, 0.3 + 0.2, 0.3 + 0.0) dalam ruang sRGB -> (178, 128, 77)
        XCTAssertEqual(center.r, 178, accuracy: 10)
        XCTAssertEqual(center.g, 128, accuracy: 10)
        XCTAssertEqual(center.b, 77, accuracy: 10)
        XCTAssertEqual(center.a, 255)
        let corner = imgPixel(out, 5, 5)
        XCTAssertEqual(corner.r, 77, accuracy: 4)
    }

    func testAddBlendClampsAtWhite() {
        let object = imageObject("bright", fraction: 0.25, blend: ImageBlend.add)
        let table = ["bright": imgSolid(0.8, 0.8, 0.8, width: 80, height: 80)]
        let out = ObjectRenderer.composite([object], over: canvas(0.8, 0.8, 0.8), assets: resolver(table))
        let center = imgPixel(out, 200, 150)
        XCTAssertGreaterThan(center.r, 250)
        XCTAssertGreaterThan(center.g, 250)
        XCTAssertGreaterThan(center.b, 250)
        XCTAssertEqual(center.a, 255)
    }

    func testReplaceBlendPunchesHolesWhereTheImageIsTransparent() {
        let table = ["half": halfTransparentRed()]
        let normal = ObjectRenderer.composite([imageObject("half", fraction: 0.25)],
                                              over: canvas(0, 0, 1), assets: resolver(table))
        let replaced = ObjectRenderer.composite([imageObject("half", fraction: 0.25, blend: ImageBlend.replace)],
                                                over: canvas(0, 0, 1), assets: resolver(table))
        // Foto sisipan berukuran 100 x 100 piksel (25% dari lebar 400) dengan pusat (200, 150).
        // Kiri pusat = merah pekat; kanan pusat = transparan.
        let leftNormal = imgPixel(normal, 170, 150)
        let rightNormal = imgPixel(normal, 230, 150)
        XCTAssertGreaterThan(leftNormal.r, 240)
        XCTAssertGreaterThan(rightNormal.b, 240)          // biru di bawahnya masih tampak
        XCTAssertEqual(rightNormal.a, 255)

        let leftReplaced = imgPixel(replaced, 170, 150)
        let rightReplaced = imgPixel(replaced, 230, 150)
        XCTAssertGreaterThan(leftReplaced.r, 240)
        XCTAssertEqual(rightReplaced.a, 0)                // melubangi
        // Di luar persegi foto sisipan tidak berubah.
        let outside = imgPixel(replaced, 20, 20)
        XCTAssertGreaterThan(outside.b, 240)
        XCTAssertEqual(outside.a, 255)
    }

    func testReplaceWithFullOpaqueImageActsLikeNormal() {
        let table = ["red": imgSolid(1, 0, 0, width: 80, height: 80)]
        let out = ObjectRenderer.composite([imageObject("red", fraction: 0.25, blend: ImageBlend.replace)],
                                           over: canvas(0, 0, 1), assets: resolver(table))
        let center = imgPixel(out, 200, 150)
        XCTAssertGreaterThan(center.r, 240)
        XCTAssertLessThan(center.b, 15)
        XCTAssertEqual(center.a, 255)
    }

    func testOpacityMixesTheInsertedImage() {
        var object = imageObject("red", fraction: 0.25)
        object.opacity = 0.5
        let table = ["red": imgSolid(1, 0, 0, width: 80, height: 80)]
        let out = ObjectRenderer.composite([object], over: canvas(0, 0, 1), assets: resolver(table))
        let center = imgPixel(out, 200, 150)
        XCTAssertGreaterThan(center.r, 100)
        XCTAssertGreaterThan(center.b, 100)
        XCTAssertLessThan(center.r, 235)
        XCTAssertLessThan(center.b, 235)
    }

    // MARK: Posisi, skala, putaran, cermin

    func testScaleEnlargesTheInsertedImage() {
        var object = imageObject("red", fraction: 0.25)    // 100 x 100 piksel
        let table = ["red": imgSolid(1, 0, 0, width: 80, height: 80)]
        let small = ObjectRenderer.composite([object], over: canvas(0, 0, 1), assets: resolver(table))
        XCTAssertLessThan(imgPixel(small, 270, 150).r, 15)       // 70 piksel dari pusat: di luar
        object.scale = 2.0
        let big = ObjectRenderer.composite([object], over: canvas(0, 0, 1), assets: resolver(table))
        XCTAssertGreaterThan(imgPixel(big, 270, 150).r, 240)     // sekarang di dalam (setengah lebar = 100)
    }

    func testRotationTurnsAWideImageUpright() {
        var object = imageObject("wide", aspect: 2.0, fraction: 0.5)   // 200 x 100 piksel
        object.rotation = Double.pi / 2.0
        let table = ["wide": imgSolid(1, 0, 0, width: 200, height: 100)]
        let out = ObjectRenderer.composite([object], over: canvas(1, 1, 1), assets: resolver(table))
        // Setelah diputar 90 derajat: lebar 100 (x 150...250), tinggi 200 (y 50...250 pada sumbu Core Image).
        let above = imgPixel(out, 200, 230)
        XCTAssertGreaterThan(above.r, 240, "Seharusnya merah di (200, 230): \(above)")
        XCTAssertLessThan(above.g, 15, "Seharusnya merah di (200, 230): \(above)")
        let side = imgPixel(out, 280, 150)
        XCTAssertGreaterThan(side.g, 240, "Seharusnya putih di (280, 150): \(side)")
    }

    func testPositionMovesTheInsertedImage() {
        var object = imageObject("red", fraction: 0.25)
        object.cx = 0.25
        object.cy = 0.25
        let table = ["red": imgSolid(1, 0, 0, width: 80, height: 80)]
        let out = ObjectRenderer.composite([object], over: canvas(0, 0, 1), assets: resolver(table))
        // cx = 0.25 -> x = 100; cy = 0.25 dari atas -> y Core Image = 300 - 75 = 225.
        XCTAssertGreaterThan(imgPixel(out, 100, 225).r, 240)
        XCTAssertLessThan(imgPixel(out, 300, 75).r, 15)
    }

    func testFlipMirrorsTheInsertedImageInTheFinalComposite() {
        var object = imageObject("rb", fraction: 0.25)
        let table = ["rb": redBlueHalves()]
        let normal = ObjectRenderer.composite([object], over: canvas(1, 1, 1), assets: resolver(table))
        XCTAssertGreaterThan(imgPixel(normal, 170, 150).r, 240)
        XCTAssertLessThan(imgPixel(normal, 170, 150).b, 60)
        object.flipX = true
        let flipped = ObjectRenderer.composite([object], over: canvas(1, 1, 1), assets: resolver(table))
        XCTAssertGreaterThan(imgPixel(flipped, 170, 150).b, 240)
        XCTAssertLessThan(imgPixel(flipped, 170, 150).r, 60)
    }

    func testStackOrderPutsLaterObjectsOnTop() {
        let first = imageObject("red", fraction: 0.25)
        var second = imageObject("green", fraction: 0.25)
        second.cx = 0.5
        let table = ["red": imgSolid(1, 0, 0, width: 80, height: 80),
                     "green": imgSolid(0, 1, 0, width: 80, height: 80)]
        let out = ObjectRenderer.composite([first, second], over: canvas(0, 0, 1), assets: resolver(table))
        let center = imgPixel(out, 200, 150)
        XCTAssertGreaterThan(center.g, 240)
        XCTAssertLessThan(center.r, 15)
    }

    // MARK: Mesin render dan penyimpanan

    func testEngineDrawsLiveImageObjectsOnlyWithAssets() {
        var state = EditState()
        state.liveObjects = [imageObject("red", fraction: 0.25)]
        let base = canvas(0, 0, 1)
        let table = ["red": imgSolid(1, 0, 0, width: 80, height: 80)]
        let withAssets = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: resolver(table),
                                                    includeLiveObjects: true)
        XCTAssertGreaterThan(imgPixel(withAssets, 200, 150).r, 240)
        let without = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil,
                                                 includeLiveObjects: true)
        XCTAssertLessThan(imgPixel(without, 200, 150).r, 15)
        // Pratinjau biasa tidak menggambar objek mengambang (itu tugas lapisan objek di layar).
        let preview = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: resolver(table))
        XCTAssertLessThan(imgPixel(preview, 200, 150).r, 15)
    }

    func testBakingKeepsImageObjectsInTheStep() {
        var state = EditState()
        state.liveObjects = [imageObject("red", fraction: 0.25, blend: ImageBlend.multiply)]
        let baked = EditorViewModel.bakingLive(in: state)
        XCTAssertTrue(baked.liveObjects.isEmpty)
        XCTAssertEqual(baked.steps.count, 1)
        XCTAssertEqual(baked.steps[0].objects?.first?.image?.blend, ImageBlend.multiply)
        let table = ["red": imgSolid(1, 0.5, 0, width: 80, height: 80)]
        let out = RenderEngine.shared.render(base: canvas(0.8, 0.8, 0.8), state: baked, pending: nil,
                                             assets: resolver(table))
        XCTAssertEqual(imgPixel(out, 200, 150).g, 102, accuracy: 8)
    }

    // MARK: Menyiapkan aset

    private func writeImage(_ image: UIImage, type: UTType, orientation: Int? = nil, to url: URL) throws {
        guard let cg = image.cgImage,
              let dest = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil) else {
            XCTFail("tujuan")
            return
        }
        var props: [CFString: Any] = [:]
        if let o = orientation {
            props[kCGImagePropertyOrientation] = o
        }
        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(dest))
    }

    private func makeBitmap(width: Int, height: Int, opaque: Bool) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
        return renderer.image { _ in
            UIColor.orange.setFill()
            UIBezierPath(rect: CGRect(x: 0, y: 0, width: width / 2, height: height)).fill()
        }
    }

    func testPrepareKeepsTransparencyAsPNG() throws {
        let dir = tempFolder()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("potongan.png")
        try writeImage(makeBitmap(width: 40, height: 20, opaque: false), type: UTType.png, to: url)
        guard let prepared = ImageAssets.prepare(url: url, maxPixel: 2048) else {
            XCTFail("prepare")
            return
        }
        XCTAssertEqual(prepared.fileExtension, "png")
        XCTAssertEqual(Double(prepared.pixelSize.width), 40, accuracy: 0.5)
        XCTAssertEqual(prepared.aspect, 2.0, accuracy: 0.01)
        // Separuh kanan tetap transparan.
        guard let image = CIImage(data: prepared.data) else {
            XCTFail("decode")
            return
        }
        XCTAssertEqual(imgPixel(image, 35, 10).a, 0)
        XCTAssertGreaterThan(imgPixel(image, 5, 10).a, 250)
    }

    func testPrepareMakesJPEGForOpaquePhotosAndShrinksBigOnes() throws {
        let dir = tempFolder()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("foto.jpg")
        try writeImage(makeBitmap(width: 3000, height: 1000, opaque: true), type: UTType.jpeg, to: url)
        guard let prepared = ImageAssets.prepare(url: url, maxPixel: 2048) else {
            XCTFail("prepare")
            return
        }
        XCTAssertEqual(prepared.fileExtension, "jpg")
        XCTAssertEqual(Double(prepared.pixelSize.width), 2048, accuracy: 1.5)
        XCTAssertEqual(prepared.aspect, 3.0, accuracy: 0.02)
    }

    func testPrepareAppliesExifOrientation() throws {
        let dir = tempFolder()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("miring.jpg")
        // Orientasi 6 = harus diputar 90 derajat searah jarum jam: 40 x 20 menjadi 20 x 40.
        try writeImage(makeBitmap(width: 40, height: 20, opaque: true), type: UTType.jpeg, orientation: 6, to: url)
        guard let prepared = ImageAssets.prepare(url: url, maxPixel: 2048) else {
            XCTFail("prepare")
            return
        }
        XCTAssertEqual(Double(prepared.pixelSize.width), 20, accuracy: 0.5)
        XCTAssertEqual(Double(prepared.pixelSize.height), 40, accuracy: 0.5)
    }

    func testPrepareRejectsFilesThatAreNotImages() throws {
        let dir = tempFolder()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("catatan.txt")
        try "bukan gambar".write(to: url, atomically: true, encoding: String.Encoding.utf8)
        XCTAssertNil(ImageAssets.prepare(url: url, maxPixel: 2048))
    }

    // MARK: ViewModel

    func testInsertImageStoresAssetAndAddsObject() throws {
        let root = tempFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectStore(root: root)
        let doc = try store.createBlank(width: 400, height: 300, color: RGBAColor(r: 0, g: 0, b: 1), name: "Uji")

        let source = tempFolder()
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: source) }
        let url = source.appendingPathComponent("kedua.png")
        try writeImage(makeBitmap(width: 60, height: 30, opaque: false), type: UTType.png, to: url)

        let vm = EditorViewModel(projectID: doc.id, store: store)
        let done = expectation(description: "disisipkan")
        var newID: UUID? = nil
        vm.insertImage(from: url) { id in
            newID = id
            done.fulfill()
        }
        wait(for: [done], timeout: 20)

        guard let id = newID, let object = vm.object(withID: id) else {
            XCTFail("objek tidak ditambahkan")
            return
        }
        XCTAssertEqual(object.type, ObjectType.image)
        guard let spec = object.image else {
            XCTFail("tanpa spesifikasi")
            return
        }
        XCTAssertEqual(spec.aspect, 2.0, accuracy: 0.01)
        XCTAssertEqual(spec.blend, ImageBlend.normal)
        XCTAssertTrue(spec.assetID.hasSuffix(".png"))
        XCTAssertNotNil(store.assetResolver(for: doc.id)(spec.assetID))
        XCTAssertFalse(vm.isBusy)
        // Berkas sumber (bukan folder pemilih foto) tidak dihapus.
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    func testInsertImageReportsFailureForBrokenFile() throws {
        let root = tempFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectStore(root: root)
        let doc = try store.createBlank(width: 100, height: 100, color: RGBAColor(r: 1, g: 1, b: 1), name: "Uji")
        let source = tempFolder()
        try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: source) }
        let url = source.appendingPathComponent("rusak.png")
        try Data([1, 2, 3, 4]).write(to: url)

        let vm = EditorViewModel(projectID: doc.id, store: store)
        let done = expectation(description: "selesai")
        var result: UUID? = UUID()
        vm.insertImage(from: url) { id in
            result = id
            done.fulfill()
        }
        wait(for: [done], timeout: 20)
        XCTAssertNil(result)
        XCTAssertNotNil(vm.noticeText)
        XCTAssertTrue(vm.displayObjects.isEmpty)
    }
}
