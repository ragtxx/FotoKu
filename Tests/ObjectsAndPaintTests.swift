import XCTest
import CoreImage
import UIKit
@testable import FotoKu

// MARK: - Pembantu

private func solidImage(_ r: Double, _ g: Double, _ b: Double, width: Int = 200, height: Int = 200) -> CIImage {
    let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b))
    return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
}

/// Piksel pada koordinat Core Image (sumbu y ke atas).
private func pixelAt(_ image: CIImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
    var bytes = [UInt8](repeating: 0, count: 4)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let rect = CGRect(x: image.extent.minX + CGFloat(x), y: image.extent.minY + CGFloat(y), width: 1, height: 1)
    RenderEngine.shared.context.render(image, toBitmap: &bytes, rowBytes: 4, bounds: rect,
                                       format: CIFormat.RGBA8, colorSpace: space)
    return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]), Int(bytes[3]))
}

private func hasVisiblePixels(_ cg: CGImage) -> Bool {
    let w = cg.width
    let h = cg.height
    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    let space = CGColorSpaceCreateDeviceRGB()
    let info = CGImageAlphaInfo.premultipliedLast.rawValue
    var found = false
    bytes.withUnsafeMutableBytes { raw in
        guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
                                  bytesPerRow: w * 4, space: space, bitmapInfo: info) else {
            return
        }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    }
    var i = 3
    while i < bytes.count {
        if bytes[i] > 16 {
            found = true
            break
        }
        i += 4
    }
    return found
}

private func makeText(_ string: String = "Halo") -> CanvasObject {
    var spec = TextSpec()
    spec.string = string
    var object = CanvasObject(type: ObjectType.text)
    object.text = spec
    return object
}

private func makeBubble() -> CanvasObject {
    var object = CanvasObject(type: ObjectType.bubble)
    object.bubble = BubbleSpec()
    return object
}

private func makeSticker(_ id: String = "hr_red") -> CanvasObject {
    var object = CanvasObject(type: ObjectType.sticker)
    object.sticker = StickerSpec(id: id, isEmoji: false)
    return object
}

// MARK: - Stiker

final class StickerLibraryTests: XCTestCase {

    func testAtLeastSixtyStickers() {
        XCTAssertGreaterThanOrEqual(StickerLibrary.all.count, 60)
    }

    func testAtLeastSixCategoriesAreUsed() {
        var used = Set<String>()
        for def in StickerLibrary.all {
            used.insert(def.category.rawValue)
        }
        XCTAssertGreaterThanOrEqual(used.count, 6)
    }

    func testEveryCategoryHasStickers() {
        for category in StickerCategory.allCases {
            XCTAssertFalse(StickerLibrary.stickers(in: category).isEmpty, "Kategori kosong: \(category.rawValue)")
        }
    }

    func testIDsAreUnique() {
        let ids = StickerLibrary.all.map { $0.id }
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testDefinitionLookup() {
        XCTAssertNotNil(StickerLibrary.definition(id: "hr_red"))
        XCTAssertNil(StickerLibrary.definition(id: "tidak_ada"))
    }

    func testEmojiListIsNotEmpty() {
        XCTAssertGreaterThanOrEqual(StickerLibrary.emoji.count, 20)
    }

    func testEveryStickerRendersVisiblePixels() {
        for def in StickerLibrary.all {
            let image = StickerRenderer.render(StickerSpec(id: def.id, isEmoji: false), flipX: false, side: 64)
            guard let cg = image?.cgImage else {
                XCTFail("Stiker tidak bisa digambar: \(def.id)")
                continue
            }
            XCTAssertEqual(cg.width, 64)
            XCTAssertTrue(hasVisiblePixels(cg), "Stiker kosong: \(def.id)")
        }
    }

    func testThumbnailIsCached() {
        let a = StickerLibrary.thumbnail(id: "st_five")
        let b = StickerLibrary.thumbnail(id: "st_five")
        XCTAssertNotNil(a)
        XCTAssertTrue(a === b)
    }
}

// MARK: - Teks, balon, objek

final class ObjectRendererTests: XCTestCase {

    func testNaturalSizeScalesWithCanvasWidth() {
        let object = makeText()
        let small = ObjectRenderer.naturalSize(object, canvasWidth: 500)
        let big = ObjectRenderer.naturalSize(object, canvasWidth: 1000)
        XCTAssertGreaterThan(small.width, 10)
        XCTAssertGreaterThan(big.width, small.width * 1.7)
        XCTAssertLessThan(big.width, small.width * 2.3)
    }

    func testBitmapsAreCreatedForEveryObjectType() {
        let objects = [makeText(), makeBubble(), makeSticker()]
        for object in objects {
            let image = ObjectRenderer.render(object, canvasWidth: 800)
            XCTAssertNotNil(image, "Objek tidak bisa digambar: \(object.type.rawValue)")
            if let size = image?.size {
                XCTAssertGreaterThan(size.width, 4)
                XCTAssertGreaterThan(size.height, 4)
            }
        }
    }

    func testTextRendersWithAllStyleOptions() {
        for design in 0..<4 {
            var spec = TextSpec()
            spec.design = design
            spec.italic = true
            spec.strokeOn = true
            spec.shadowOn = true
            spec.string = "Selamat\nPagi"
            XCTAssertNotNil(TextRenderer.render(spec, canvasWidth: 600), "Desain \(design)")
        }
    }

    func testEveryBubbleStyleAndShapeRenders() {
        for style in BubbleStyle.allCases {
            for shape in BubbleShape.allCases {
                var spec = BubbleSpec()
                spec.style = style
                spec.shape = shape
                XCTAssertNotNil(BubbleRenderer.render(spec, canvasWidth: 800), "\(style.rawValue) \(shape.rawValue)")
            }
        }
    }

    func testBubbleBitmapAlwaysContainsTail() {
        var spec = BubbleSpec()
        spec.tailX = 1.5
        spec.tailY = 2.0
        let layout = BubbleLayout.compute(spec, canvasWidth: 1000)
        XCTAssertGreaterThanOrEqual(layout.bitmapSize.width / 2.0, abs(layout.tip.x))
        XCTAssertGreaterThanOrEqual(layout.bitmapSize.height / 2.0, abs(layout.tip.y))
    }

    func testContentKeyIgnoresPlacement() {
        let a = makeText()
        var b = a
        b.cx = 0.2
        b.cy = 0.8
        b.scale = 2.5
        b.rotation = 1.0
        b.opacity = 0.5
        XCTAssertEqual(ObjectRenderer.contentKey(a), ObjectRenderer.contentKey(b))
        b.text?.string = "Lain"
        XCTAssertNotEqual(ObjectRenderer.contentKey(a), ObjectRenderer.contentKey(b))
        var c = a
        c.flipX = true
        XCTAssertNotEqual(ObjectRenderer.contentKey(a), ObjectRenderer.contentKey(c))
    }

    func testCompositeDrawsObjectOverBackground() {
        let background = solidImage(0, 0, 1, width: 400, height: 300)
        var sticker = makeSticker("hr_red")
        sticker.cx = 0.5
        sticker.cy = 0.5
        sticker.scale = 1.5
        let out = ObjectRenderer.composite([sticker], over: background)
        XCTAssertEqual(out.extent.width, 400, accuracy: 0.5)
        XCTAssertEqual(out.extent.height, 300, accuracy: 0.5)
        // Pojok tetap biru; pusat berubah karena stiker.
        let corner = pixelAt(out, 4, 4)
        XCTAssertGreaterThan(corner.b, 240)
        XCTAssertLessThan(corner.r, 15)
        let center = pixelAt(out, 200, 150)
        XCTAssertTrue(center.r > 30 || center.b < 235, "Pusat tidak berubah: \(center)")
    }

    func testEmptyObjectListLeavesImageUntouched() {
        let background = solidImage(0.2, 0.4, 0.6, width: 100, height: 100)
        let out = ObjectRenderer.composite([], over: background)
        XCTAssertEqual(out.extent, background.extent)
    }

    func testObjectsSurviveJSONRoundTrip() throws {
        var bubble = makeBubble()
        bubble.cx = 0.31
        bubble.rotation = 0.5
        bubble.bubble?.tailX = 0.7
        let data = try JSONEncoder().encode([bubble, makeText(), makeSticker()])
        let back = try JSONDecoder().decode([CanvasObject].self, from: data)
        XCTAssertEqual(back.count, 3)
        XCTAssertEqual(back[0], bubble)
    }

    func testRotationSnapsNearQuarterTurns() {
        XCTAssertEqual(ObjectOverlayView.snapped(0.01), 0.0, accuracy: 0.000001)
        XCTAssertEqual(ObjectOverlayView.snapped(Double.pi / 2.0 + 0.02), Double.pi / 2.0, accuracy: 0.000001)
        XCTAssertEqual(ObjectOverlayView.snapped(0.5), 0.5, accuracy: 0.000001)
    }
}

// MARK: - Kuas

final class PaintRendererTests: XCTestCase {

    private func stroke(_ kind: StrokeKind, color: RGBAColor = RGBAColor(r: 1, g: 0, b: 0)) -> StrokeSpec {
        var s = StrokeSpec()
        s.kind = kind
        s.color = color
        s.size = 0.2
        s.hardness = 1.0
        s.opacity = 1.0
        s.points = [StrokePoint(x: 0.4, y: 0.5, p: 1.0), StrokePoint(x: 0.6, y: 0.5, p: 1.0)]
        return s
    }

    func testColorStrokePaintsOnlyUnderTheStroke() {
        let out = PaintRenderer.apply([stroke(StrokeKind.color)], to: solidImage(1, 1, 1))
        let inside = pixelAt(out, 100, 100)
        XCTAssertGreaterThan(inside.r, 200)
        XCTAssertLessThan(inside.g, 60)
        let outside = pixelAt(out, 5, 5)
        XCTAssertGreaterThan(outside.g, 240)
    }

    func testEraserRemovesEarlierPaint() {
        let out = PaintRenderer.apply([stroke(StrokeKind.color), stroke(StrokeKind.eraser)], to: solidImage(1, 1, 1))
        let center = pixelAt(out, 100, 100)
        XCTAssertGreaterThan(center.g, 200)
    }

    func testGrayStrokeDesaturates() {
        let base = solidImage(1, 0, 0)
        let out = PaintRenderer.apply([stroke(StrokeKind.gray)], to: base)
        let inside = pixelAt(out, 100, 100)
        XCTAssertLessThan(abs(inside.r - inside.g), 30)
        XCTAssertLessThan(abs(inside.g - inside.b), 30)
        let outside = pixelAt(out, 5, 5)
        XCTAssertGreaterThan(outside.r, 240)
        XCTAssertLessThan(outside.g, 20)
    }

    func testSinglePointStrokeMakesADot() {
        var s = stroke(StrokeKind.color)
        s.points = [StrokePoint(x: 0.5, y: 0.5, p: 1.0)]
        let out = PaintRenderer.apply([s], to: solidImage(1, 1, 1))
        let center = pixelAt(out, 100, 100)
        XCTAssertGreaterThan(center.r, 200)
        XCTAssertLessThan(center.g, 80)
    }

    func testSoftStrokeIsStillVisibleAtCenter() {
        var s = stroke(StrokeKind.color)
        s.hardness = 0.2
        let out = PaintRenderer.apply([s], to: solidImage(1, 1, 1))
        let center = pixelAt(out, 100, 100)
        XCTAssertLessThan(center.g, 120)
    }

    func testNoStrokesReturnsSameExtent() {
        let base = solidImage(0.3, 0.3, 0.3)
        XCTAssertEqual(PaintRenderer.apply([], to: base).extent, base.extent)
    }
}

// MARK: - Menempelkan item mengambang

final class BakingLiveTests: XCTestCase {

    func testBakingMovesLiveItemsIntoSteps() {
        var state = EditState()
        state.liveObjects = [makeSticker()]
        var stroke = StrokeSpec()
        stroke.points = [StrokePoint(x: 0.5, y: 0.5, p: 1.0)]
        state.livePaint = [stroke]
        let baked = EditorViewModel.bakingLive(in: state)
        XCTAssertTrue(baked.liveObjects.isEmpty)
        XCTAssertTrue(baked.livePaint.isEmpty)
        XCTAssertEqual(baked.steps.map { $0.kind }, [StepKind.paint, StepKind.bake])
    }

    func testBakingEmptyStateChangesNothing() {
        let state = EditState()
        let baked = EditorViewModel.bakingLive(in: state)
        XCTAssertTrue(baked.steps.isEmpty)
    }

    func testGeometricSteps() {
        XCTAssertTrue(EditStep.rotating90(1).isGeometric)
        XCTAssertTrue(EditStep.flipping(horizontal: true, vertical: false).isGeometric)
        XCTAssertTrue(EditStep.resizing(ResizeParams(sx: 0.5, sy: 0.5)).isGeometric)
        XCTAssertTrue(EditStep.adding(border: BorderParams()).isGeometric)
        XCTAssertFalse(EditStep.adjusting(AdjustParams()).isGeometric)
        XCTAssertFalse(EditStep.painting([]).isGeometric)
    }

    func testEngineDrawsLiveObjectsOnlyWhenAsked() {
        let base = solidImage(0, 0, 1, width: 300, height: 300)
        var state = EditState()
        var sticker = makeSticker("hr_red")
        sticker.scale = 2.0
        state.liveObjects = [sticker]

        let preview = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil)
        let exported = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil,
                                                  includeLiveObjects: true)
        let previewCenter = pixelAt(preview, 150, 150)
        XCTAssertGreaterThan(previewCenter.b, 240)
        XCTAssertLessThan(previewCenter.r, 15)
        let exportCenter = pixelAt(exported, 150, 150)
        XCTAssertTrue(exportCenter.r > 30 || exportCenter.b < 235, "Ekspor tidak memuat objek: \(exportCenter)")
    }
}
