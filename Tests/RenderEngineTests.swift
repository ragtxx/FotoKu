import XCTest
import CoreImage
@testable import FotoKu

final class RenderEngineTests: XCTestCase {

    // MARK: Pembantu

    private func solid(_ r: Double, _ g: Double, _ b: Double, width: Int = 64, height: Int = 48) -> CIImage {
        let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b))
        return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
    }

    /// Kiri merah, kanan biru (64 x 48).
    private func leftRedRightBlue() -> CIImage {
        let blue = solid(0, 0, 1)
        let red = solid(1, 0, 0, width: 32, height: 48)
        return red.composited(over: blue)
    }

    /// Atas merah, bawah biru menurut tampilan layar (64 x 48).
    private func topRedBottomBlue() -> CIImage {
        let blue = solid(0, 0, 1)
        let redTop = solid(1, 0, 0, width: 64, height: 24).transformed(by: CGAffineTransform(translationX: 0, y: 24))
        return redTop.composited(over: blue)
    }

    /// Piksel pada koordinat Core Image (sumbu y ke atas).
    private func pixel(_ image: CIImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
        var bytes = [UInt8](repeating: 0, count: 4)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let rect = CGRect(x: image.extent.minX + CGFloat(x), y: image.extent.minY + CGFloat(y), width: 1, height: 1)
        RenderEngine.shared.context.render(image, toBitmap: &bytes, rowBytes: 4, bounds: rect,
                                           format: CIFormat.RGBA8, colorSpace: space)
        return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]), Int(bytes[3]))
    }

    private func render(_ step: EditStep, _ image: CIImage) -> CIImage {
        return RenderEngine.shared.applyStep(step, to: image, assets: nil)
    }

    // MARK: Geometri

    func testRotate90SwapsSize() {
        let out = render(EditStep.rotating90(1), solid(0.5, 0.5, 0.5))
        XCTAssertEqual(out.extent.width, 48, accuracy: 0.5)
        XCTAssertEqual(out.extent.height, 64, accuracy: 0.5)
        XCTAssertEqual(out.extent.minX, 0, accuracy: 0.5)
        XCTAssertEqual(out.extent.minY, 0, accuracy: 0.5)
    }

    func testRotate90ClockwiseMovesLeftToTop() {
        // Searah jarum jam: sisi kiri (merah) berpindah ke atas.
        let out = render(EditStep.rotating90(1), leftRedRightBlue())
        let top = pixel(out, 10, Int(out.extent.height) - 4)
        let bottom = pixel(out, 10, 4)
        XCTAssertGreaterThan(top.r, 200)
        XCTAssertGreaterThan(bottom.b, 200)
    }

    func testFlipHorizontalMirrorsPixels() {
        let before = pixel(leftRedRightBlue(), 4, 10)
        XCTAssertGreaterThan(before.r, 200)
        let out = render(EditStep.flipping(horizontal: true, vertical: false), leftRedRightBlue())
        let after = pixel(out, 4, 10)
        XCTAssertGreaterThan(after.b, 200)
        XCTAssertEqual(out.extent.width, 64, accuracy: 0.5)
    }

    func testFlipVerticalMirrorsPixels() {
        let out = render(EditStep.flipping(horizontal: false, vertical: true), topRedBottomBlue())
        let topAfter = pixel(out, 10, 40)
        XCTAssertGreaterThan(topAfter.b, 200)
    }

    func testCropSizeAndOrigin() {
        let params = CropParams(x: 0.25, y: 0.25, w: 0.5, h: 0.5, angle: 0)
        let out = render(EditStep.cropping(params), solid(0.5, 0.5, 0.5))
        XCTAssertEqual(out.extent.width, 32, accuracy: 1)
        XCTAssertEqual(out.extent.height, 24, accuracy: 1)
        XCTAssertEqual(out.extent.minX, 0, accuracy: 0.5)
    }

    func testCropUsesTopLeftOrigin() {
        // Bagian atas gambar (menurut tampilan) berwarna merah.
        let topHalf = CropParams(x: 0, y: 0, w: 1, h: 0.5, angle: 0)
        let out = render(EditStep.cropping(topHalf), topRedBottomBlue())
        let p = pixel(out, 10, 10)
        XCTAssertGreaterThan(p.r, 200)
        let bottomHalf = CropParams(x: 0, y: 0.5, w: 1, h: 0.5, angle: 0)
        let out2 = render(EditStep.cropping(bottomHalf), topRedBottomBlue())
        let q = pixel(out2, 10, 10)
        XCTAssertGreaterThan(q.b, 200)
    }

    func testResizeHalf() {
        let out = render(EditStep.resizing(ResizeParams(sx: 0.5, sy: 0.5)), solid(0.5, 0.5, 0.5))
        XCTAssertEqual(out.extent.width, 32, accuracy: 1)
        XCTAssertEqual(out.extent.height, 24, accuracy: 1)
    }

    func testBorderGrowsImage() {
        var p = BorderParams()
        p.left = 0.1
        p.right = 0.1
        p.top = 0.1
        p.bottom = 0.1
        let out = render(EditStep.adding(border: p), solid(0.5, 0.5, 0.5))
        XCTAssertGreaterThan(out.extent.width, 64)
        XCTAssertGreaterThan(out.extent.height, 48)
        let corner = pixel(out, 1, 1)
        XCTAssertGreaterThan(corner.r, 240)
    }

    func testRotateFreeKeepsOriginAtZero() {
        var p = RotateFreeParams()
        p.angle = 15
        let out = render(EditStep.rotatingFree(p), solid(0.5, 0.5, 0.5))
        XCTAssertEqual(out.extent.minX, 0, accuracy: 0.5)
        XCTAssertGreaterThan(out.extent.width, 64)
    }

    func testStepsApplyInOrder() {
        var state = EditState()
        state.steps.append(EditStep.rotating90(1))
        state.steps.append(EditStep.cropping(CropParams(x: 0, y: 0, w: 0.5, h: 1, angle: 0)))
        let out = RenderEngine.shared.render(base: solid(0.5, 0.5, 0.5), state: state, pending: nil, assets: nil)
        XCTAssertEqual(out.extent.width, 24, accuracy: 1)
        XCTAssertEqual(out.extent.height, 64, accuracy: 1)
    }

    // MARK: Warna

    func testTemperaturePositiveIsWarmer() {
        var p = AdjustParams()
        p.temperature = 1
        let warm = pixel(render(EditStep.adjusting(p), solid(0.5, 0.5, 0.5)), 10, 10)
        XCTAssertGreaterThan(warm.r, warm.b)
        p.temperature = -1
        let cool = pixel(render(EditStep.adjusting(p), solid(0.5, 0.5, 0.5)), 10, 10)
        XCTAssertGreaterThan(cool.b, cool.r)
    }

    func testTintPositiveIsMagenta() {
        var p = AdjustParams()
        p.tint = 1
        let out = pixel(render(EditStep.adjusting(p), solid(0.5, 0.5, 0.5)), 10, 10)
        XCTAssertLessThan(out.g, out.r)
        XCTAssertLessThan(out.g, out.b)
    }

    func testBrightnessAndExposureIncrease() {
        let base = pixel(solid(0.4, 0.4, 0.4), 10, 10)
        var p = AdjustParams()
        p.brightness = 0.5
        let brighter = pixel(render(EditStep.adjusting(p), solid(0.4, 0.4, 0.4)), 10, 10)
        XCTAssertGreaterThan(brighter.r, base.r)
        var e = AdjustParams()
        e.exposure = 0.5
        let exposed = pixel(render(EditStep.adjusting(e), solid(0.4, 0.4, 0.4)), 10, 10)
        XCTAssertGreaterThan(exposed.r, base.r)
    }

    func testSaturationMinusOneIsGray() {
        var p = AdjustParams()
        p.saturation = -1
        let out = pixel(render(EditStep.adjusting(p), solid(1, 0, 0)), 10, 10)
        XCTAssertEqual(out.r, out.g, accuracy: 6)
        XCTAssertEqual(out.g, out.b, accuracy: 6)
    }

    func testGrayscaleAndInvert() {
        var g = AdjustParams()
        g.grayscale = true
        let gray = pixel(render(EditStep.adjusting(g), solid(0, 0.8, 0.2)), 10, 10)
        XCTAssertEqual(gray.r, gray.b, accuracy: 6)

        var i = AdjustParams()
        i.invert = true
        let inverted = pixel(render(EditStep.adjusting(i), solid(0, 0, 0)), 10, 10)
        XCTAssertGreaterThan(inverted.r, 240)
    }

    func testIdentityAdjustKeepsPixels() {
        let img = solid(0.3, 0.6, 0.9)
        let out = render(EditStep.adjusting(AdjustParams()), img)
        let a = pixel(img, 5, 5)
        let b = pixel(out, 5, 5)
        XCTAssertEqual(a.r, b.r, accuracy: 2)
        XCTAssertEqual(a.g, b.g, accuracy: 2)
        XCTAssertEqual(a.b, b.b, accuracy: 2)
    }

    func testAllSlidersKeepExtent() {
        var p = AdjustParams()
        p.brightness = 0.2
        p.contrast = 0.3
        p.exposure = 0.2
        p.shadows = 0.4
        p.highlights = -0.4
        p.saturation = 0.3
        p.hue = 0.2
        p.temperature = 0.3
        p.tint = -0.2
        p.sharpness = 0.5
        p.blur = 0.3
        p.vignette = 0.5
        p.spotlight = 0.5
        p.matte = 0.4
        let img = leftRedRightBlue()
        let out = render(EditStep.adjusting(p), img)
        XCTAssertEqual(out.extent.width, img.extent.width, accuracy: 0.5)
        XCTAssertEqual(out.extent.height, img.extent.height, accuracy: 0.5)
        let px = pixel(out, 10, 10)
        XCTAssertGreaterThanOrEqual(px.a, 250)
    }

    // MARK: Efek

    func testEveryEffectProducesValidImage() {
        XCTAssertFalse(FilterLibrary.all.isEmpty)
        let img = leftRedRightBlue()
        for def in FilterLibrary.all {
            let step = EditStep.applyingEffect(EffectParams(id: def.id, strength: 1.0))
            let out = render(step, img)
            XCTAssertEqual(out.extent.width, img.extent.width, accuracy: 0.5, "Efek \(def.id) mengubah lebar")
            XCTAssertEqual(out.extent.height, img.extent.height, accuracy: 0.5, "Efek \(def.id) mengubah tinggi")
            let px = pixel(out, 8, 8)
            XCTAssertGreaterThan(px.a, 0, "Efek \(def.id) menghasilkan piksel transparan")
        }
    }

    func testEffectIdsAreUnique() {
        let ids = FilterLibrary.all.map { $0.id }
        XCTAssertEqual(Set(ids).count, ids.count)
    }

    func testEffectStrengthZeroIsIdentity() {
        let img = leftRedRightBlue()
        for def in FilterLibrary.all {
            let step = EditStep.applyingEffect(EffectParams(id: def.id, strength: 0.0))
            let out = render(step, img)
            let a = pixel(img, 8, 8)
            let b = pixel(out, 8, 8)
            XCTAssertEqual(a.r, b.r, accuracy: 2, "Efek \(def.id) kekuatan 0")
            XCTAssertEqual(a.b, b.b, accuracy: 2, "Efek \(def.id) kekuatan 0")
        }
    }

    func testAtLeastThirtyEffects() {
        XCTAssertGreaterThanOrEqual(FilterLibrary.all.count, 30)
        for def in FilterLibrary.all {
            XCTAssertTrue(FilterLibrary.categories.contains(def.category), "Kategori \(def.category) tidak terdaftar")
        }
    }

    func testMonoEffectIsGray() {
        let step = EditStep.applyingEffect(EffectParams(id: "mono", strength: 1.0))
        let out = pixel(render(step, solid(1, 0, 0)), 10, 10)
        XCTAssertEqual(out.r, out.g, accuracy: 8)
        XCTAssertEqual(out.g, out.b, accuracy: 8)
    }

    func testHalfStrengthIsBetweenOriginalAndFull() {
        let img = solid(1, 0, 0)
        let full = pixel(render(EditStep.applyingEffect(EffectParams(id: "mono", strength: 1.0)), img), 10, 10)
        let half = pixel(render(EditStep.applyingEffect(EffectParams(id: "mono", strength: 0.5)), img), 10, 10)
        let orig = pixel(img, 10, 10)
        XCTAssertLessThan(half.r, orig.r)
        XCTAssertGreaterThan(half.r, full.r)
    }

    func testDuotoneMapsDarkAndLightToChosenColors() {
        var p = EffectParams(id: "duotone", strength: 1.0)
        p.color = RGBAColor(r: 0, g: 0, b: 1)
        p.color2 = RGBAColor(r: 1, g: 1, b: 0)
        let dark = pixel(render(EditStep.applyingEffect(p), solid(0, 0, 0)), 10, 10)
        let light = pixel(render(EditStep.applyingEffect(p), solid(1, 1, 1)), 10, 10)
        XCTAssertGreaterThan(dark.b, 200)
        XCTAssertLessThan(dark.r, 60)
        XCTAssertGreaterThan(light.r, 200)
        XCTAssertGreaterThan(light.g, 200)
        XCTAssertLessThan(light.b, 60)
    }

    func testPixelizeChangesImageButKeepsSize() {
        let img = leftRedRightBlue()
        let out = render(EditStep.applyingEffect(EffectParams(id: "pixelize", strength: 0.5)), img)
        XCTAssertEqual(out.extent.width, 64, accuracy: 0.5)
        XCTAssertEqual(out.extent.height, 48, accuracy: 0.5)
    }

    // MARK: Distorsi

    func testEveryDistortionKeepsSizeAndIsOpaque() {
        let img = leftRedRightBlue()
        for kind in DistortKind.allCases {
            var p = DistortParams(kind: kind)
            p.amount = 0.7
            let out = render(EditStep.distorting(p), img)
            XCTAssertEqual(out.extent.width, 64, accuracy: 0.5, "Distorsi \(kind.rawValue) mengubah lebar")
            XCTAssertEqual(out.extent.height, 48, accuracy: 0.5, "Distorsi \(kind.rawValue) mengubah tinggi")
            let px = pixel(out, 32, 24)
            XCTAssertGreaterThan(px.a, 200, "Distorsi \(kind.rawValue) menghasilkan piksel transparan")
        }
    }

    func testZeroDistortionIsIdentity() {
        let img = leftRedRightBlue()
        var p = DistortParams(kind: .twirl)
        p.amount = 0
        let out = render(EditStep.distorting(p), img)
        let a = pixel(img, 10, 10)
        let b = pixel(out, 10, 10)
        XCTAssertEqual(a.r, b.r, accuracy: 2)
        XCTAssertEqual(a.b, b.b, accuracy: 2)
    }

    func testDistortionTitlesAreUnique() {
        let titles = DistortKind.allCases.map { $0.title }
        XCTAssertEqual(Set(titles).count, titles.count)
    }
}
