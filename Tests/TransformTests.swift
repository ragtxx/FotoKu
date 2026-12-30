import XCTest
import CoreImage
import UIKit
@testable import FotoKu

// MARK: - Pembantu

private func tfSolid(_ r: Double, _ g: Double, _ b: Double, width: Int, height: Int) -> CIImage {
    let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b))
    return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
}

/// Mengisi kotak dengan satu warna. Koordinat kotak: y ke bawah (titik asal kiri atas gambar).
private func tfFill(_ image: CIImage, x: Int, y: Int, width: Int, height: Int,
                    _ r: Double, _ g: Double, _ b: Double) -> CIImage {
    let e = image.extent
    let rect = CGRect(x: e.minX + CGFloat(x), y: e.maxY - CGFloat(y + height),
                      width: CGFloat(width), height: CGFloat(height))
    let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b))
    return CIImage(color: color).cropped(to: rect).composited(over: image).cropped(to: e)
}

/// Piksel pada koordinat gambar (y ke bawah), nilai sRGB 0...255.
private func tfPixel(_ image: CIImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
    var bytes = [UInt8](repeating: 0, count: 4)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let e = image.extent
    let rect = CGRect(x: e.minX + CGFloat(x), y: e.maxY - CGFloat(y + 1), width: 1, height: 1)
    RenderEngine.shared.context.render(image, toBitmap: &bytes, rowBytes: 4, bounds: rect,
                                       format: CIFormat.RGBA8, colorSpace: space)
    return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]), Int(bytes[3]))
}

private func tfTempFolder() -> URL {
    return FileManager.default.temporaryDirectory.appendingPathComponent("fk-tf-" + UUID().uuidString,
                                                                         isDirectory: true)
}

/// Menjalankan putaran event sampai syarat terpenuhi atau waktu habis.
private func tfWaitUntil(_ timeout: TimeInterval = 30, _ condition: () -> Bool) -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        RunLoop.current.run(until: Date().addingTimeInterval(0.05))
    }
    return condition()
}

private func tfPerspective(_ vertical: Double, _ horizontal: Double, crop: Bool = true) -> PerspectiveParams {
    var p = PerspectiveParams()
    p.vertical = vertical
    p.horizontal = horizontal
    p.autoCrop = crop
    return p
}

final class TransformTests: XCTestCase {

    // MARK: Model

    func testNewStepsSurviveJSONRoundTrip() throws {
        var place = ScaleRotateParams()
        place.scale = 1.5
        place.stretchX = 0.8
        place.stretchY = 1.2
        place.angle = 33
        place.offsetX = -0.1
        place.offsetY = 0.2
        let steps: [EditStep] = [
            EditStep.changingPerspective(tfPerspective(0.4, -0.25, crop: false)),
            EditStep.scalingAndRotating(place)
        ]
        for step in steps {
            let data = try JSONEncoder().encode(step)
            let back = try JSONDecoder().decode(EditStep.self, from: data)
            XCTAssertEqual(back, step)
        }
        let data = try JSONEncoder().encode(steps[0])
        let back = try JSONDecoder().decode(EditStep.self, from: data)
        XCTAssertEqual(back.perspective?.vertical ?? 9, 0.4, accuracy: 1e-9)
        XCTAssertEqual(back.perspective?.autoCrop, false)
        XCTAssertNil(back.scaleRotate)
    }

    func testOldStepsWithoutTransformFieldsStillDecode() throws {
        let step = EditStep.adjusting(AdjustParams())
        let data = try JSONEncoder().encode(step)
        let back = try JSONDecoder().decode(EditStep.self, from: data)
        XCTAssertNil(back.perspective)
        XCTAssertNil(back.scaleRotate)
        XCTAssertEqual(back, step)
    }

    func testTransformStepsAreGeometricAndNotMaskable() {
        let steps: [EditStep] = [
            EditStep.changingPerspective(PerspectiveParams()),
            EditStep.scalingAndRotating(ScaleRotateParams())
        ]
        for step in steps {
            XCTAssertTrue(step.isGeometric, "\(step.kind)")
            XCTAssertFalse(step.isMaskable, "\(step.kind)")
        }
    }

    func testIdentityDetection() {
        XCTAssertTrue(PerspectiveParams().isIdentity)
        XCTAssertTrue(ScaleRotateParams().isIdentity)
        var p = PerspectiveParams()
        p.vertical = 0.0001
        XCTAssertTrue(p.isIdentity)
        p.vertical = 0.1
        XCTAssertFalse(p.isIdentity)

        var q = ScaleRotateParams()
        q.angle = 0.01
        XCTAssertTrue(q.isIdentity)
        q.angle = 1
        XCTAssertFalse(q.isIdentity)
        q = ScaleRotateParams()
        q.stretchY = 1.2
        XCTAssertFalse(q.isIdentity)
        q = ScaleRotateParams()
        q.offsetX = 0.01
        XCTAssertFalse(q.isIdentity)
        q = ScaleRotateParams()
        q.scale = 2
        XCTAssertFalse(q.isIdentity)
    }

    // MARK: Geometri perspektif

    func testPerspectiveCornersMoveOnlyInward() {
        let size = CGSize(width: 400, height: 300)
        let values: [Double] = [-1, -0.5, 0, 0.5, 1]
        for v in values {
            for h in values {
                let c = GeometryPipeline.perspectiveCorners(tfPerspective(v, h), size: size)
                XCTAssertEqual(c.count, 4)
                for pt in c {
                    XCTAssertGreaterThanOrEqual(pt.x, -0.001)
                    XCTAssertLessThanOrEqual(pt.x, 400.001)
                    XCTAssertGreaterThanOrEqual(pt.y, -0.001)
                    XCTAssertLessThanOrEqual(pt.y, 300.001)
                }
                XCTAssertTrue(GeometryPipeline.contains(c, CGPoint(x: 200, y: 150)), "v=\(v) h=\(h)")
            }
        }
    }

    func testVerticalPositiveNarrowsTopAndNegativeNarrowsBottom() {
        let size = CGSize(width: 400, height: 300)
        // Urutan sudut: kiri-atas, kanan-atas, kanan-bawah, kiri-bawah; sumbu y ke atas.
        var c = GeometryPipeline.perspectiveCorners(tfPerspective(1, 0), size: size)
        XCTAssertEqual(c[0].x, 120, accuracy: 0.01)
        XCTAssertEqual(c[1].x, 280, accuracy: 0.01)
        XCTAssertEqual(c[2].x, 400, accuracy: 0.01)
        XCTAssertEqual(c[3].x, 0, accuracy: 0.01)
        c = GeometryPipeline.perspectiveCorners(tfPerspective(-1, 0), size: size)
        XCTAssertEqual(c[0].x, 0, accuracy: 0.01)
        XCTAssertEqual(c[1].x, 400, accuracy: 0.01)
        XCTAssertEqual(c[2].x, 280, accuracy: 0.01)
        XCTAssertEqual(c[3].x, 120, accuracy: 0.01)
    }

    func testHorizontalPositiveShortensTheLeftSide() {
        let size = CGSize(width: 400, height: 300)
        let c = GeometryPipeline.perspectiveCorners(tfPerspective(0, 1), size: size)
        XCTAssertEqual(c[0].y, 210, accuracy: 0.01)
        XCTAssertEqual(c[3].y, 90, accuracy: 0.01)
        XCTAssertEqual(c[1].y, 300, accuracy: 0.01)
        XCTAssertEqual(c[2].y, 0, accuracy: 0.01)
    }

    func testInscribedRectOfTheWholeFrameIsTheFrame() {
        let size = CGSize(width: 400, height: 300)
        let quad = GeometryPipeline.perspectiveCorners(PerspectiveParams(), size: size)
        let r = GeometryPipeline.inscribedRect(in: quad, frame: size)
        XCTAssertEqual(r.width, 400, accuracy: 1)
        XCTAssertEqual(r.height, 300, accuracy: 1)
        XCTAssertEqual(r.minX, 0, accuracy: 1)
        XCTAssertEqual(r.minY, 0, accuracy: 1)
    }

    func testInscribedRectFitsInsideAndKeepsTheAspectRatio() {
        let size = CGSize(width: 400, height: 300)
        let values: [Double] = [-1, -0.6, 0, 0.6, 1]
        for v in values {
            for h in values {
                let quad = GeometryPipeline.perspectiveCorners(tfPerspective(v, h), size: size)
                let r = GeometryPipeline.inscribedRect(in: quad, frame: size)
                XCTAssertGreaterThan(r.width, 50, "v=\(v) h=\(h)")
                XCTAssertEqual(r.width / r.height, 400.0 / 300.0, accuracy: 0.03, "v=\(v) h=\(h)")
                let corners = [
                    CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY),
                    CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)
                ]
                for corner in corners {
                    XCTAssertTrue(GeometryPipeline.contains(quad, corner), "v=\(v) h=\(h) \(corner)")
                }
            }
        }
    }

    func testInscribedRectBeatsTheCenteredGuessForATrapezoid() {
        let size = CGSize(width: 400, height: 300)
        let quad = GeometryPipeline.perspectiveCorners(tfPerspective(1, 0), size: size)
        let r = GeometryPipeline.inscribedRect(in: quad, frame: size)
        // Terbaik secara teori: 1 / 1,6 = 0,625 kali lebar bingkai. Kotak yang dipusatkan hanya 0,54.
        XCTAssertGreaterThan(r.width / 400.0, 0.58)
        XCTAssertLessThan(r.width / 400.0, 0.63)
        // Menempel ke sisi bawah yang lebar (sumbu y ke atas, jadi minY dekat 0).
        XCTAssertEqual(r.minY, 0, accuracy: 5)
    }

    func testContainsWorksForBothWindingDirections() {
        let square = [CGPoint(x: 0, y: 0), CGPoint(x: 10, y: 0), CGPoint(x: 10, y: 10), CGPoint(x: 0, y: 10)]
        XCTAssertTrue(GeometryPipeline.contains(square, CGPoint(x: 5, y: 5)))
        XCTAssertTrue(GeometryPipeline.contains(square, CGPoint(x: 10, y: 10)))
        XCTAssertFalse(GeometryPipeline.contains(square, CGPoint(x: 11, y: 5)))
        XCTAssertFalse(GeometryPipeline.contains(square, CGPoint(x: 5, y: -0.5)))
        let reversed = Array(square.reversed())
        XCTAssertTrue(GeometryPipeline.contains(reversed, CGPoint(x: 5, y: 5)))
        XCTAssertFalse(GeometryPipeline.contains(reversed, CGPoint(x: -1, y: 5)))
    }

    // MARK: Perspektif pada gambar

    func testPerspectiveIdentityReturnsTheSameImage() {
        let src = tfSolid(0.5, 0.5, 0.5, width: 120, height: 80)
        let out = GeometryPipeline.perspective(PerspectiveParams(), src)
        XCTAssertEqual(out.extent, src.extent)
    }

    func testPerspectiveWithoutCropKeepsFrameAndLeavesTransparentCorners() {
        let src = tfSolid(1, 1, 1, width: 200, height: 200)
        let out = GeometryPipeline.perspective(tfPerspective(1, 0, crop: false), src)
        XCTAssertEqual(out.extent.width, 200, accuracy: 0.5)
        XCTAssertEqual(out.extent.height, 200, accuracy: 0.5)
        XCTAssertEqual(tfPixel(out, 3, 2).a, 0)
        XCTAssertEqual(tfPixel(out, 196, 2).a, 0)
        XCTAssertGreaterThan(tfPixel(out, 100, 3).a, 240)
        XCTAssertGreaterThan(tfPixel(out, 8, 192).a, 240)
        XCTAssertGreaterThan(tfPixel(out, 191, 192).a, 240)
    }

    func testPerspectiveHorizontalShortensTheLeftSide() {
        let src = tfSolid(1, 1, 1, width: 200, height: 200)
        let out = GeometryPipeline.perspective(tfPerspective(0, 1, crop: false), src)
        XCTAssertEqual(tfPixel(out, 3, 3).a, 0)
        XCTAssertEqual(tfPixel(out, 3, 196).a, 0)
        XCTAssertGreaterThan(tfPixel(out, 193, 8).a, 240)
        XCTAssertGreaterThan(tfPixel(out, 193, 192).a, 240)
        XCTAssertGreaterThan(tfPixel(out, 4, 100).a, 240)
    }

    func testPerspectiveKeepsLeftRightOrientation() {
        var src = tfSolid(1, 0, 0, width: 200, height: 200)
        src = tfFill(src, x: 100, y: 0, width: 100, height: 200, 0, 1, 0)
        let out = GeometryPipeline.perspective(tfPerspective(0.5, 0, crop: false), src)
        let left = tfPixel(out, 50, 100)
        let right = tfPixel(out, 150, 100)
        XCTAssertGreaterThan(left.r, 200)
        XCTAssertLessThan(left.g, 60)
        XCTAssertGreaterThan(right.g, 200)
        XCTAssertLessThan(right.r, 60)
    }

    func testPerspectiveAutoCropGivesAnOpaqueSmallerPicture() {
        let src = tfSolid(0.2, 0.4, 0.9, width: 400, height: 300)
        let out = GeometryPipeline.perspective(tfPerspective(1, -0.5, crop: true), src)
        let e = out.extent
        XCTAssertEqual(e.origin.x, 0, accuracy: 0.01)
        XCTAssertEqual(e.origin.y, 0, accuracy: 0.01)
        XCTAssertLessThan(e.width, 330)
        XCTAssertGreaterThan(e.width, 100)
        XCTAssertEqual(e.width / e.height, 4.0 / 3.0, accuracy: 0.04)
        let w = Int(e.width)
        let h = Int(e.height)
        let spots: [(Int, Int)] = [(2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3), (w / 2, h / 2)]
        for spot in spots {
            XCTAssertGreaterThan(tfPixel(out, spot.0, spot.1).a, 240, "\(spot)")
        }
    }

    // MARK: Skala, regang, putar

    func testScaleRotateIdentityReturnsTheSameImage() {
        let src = tfSolid(0.5, 0.5, 0.5, width: 120, height: 80)
        let out = GeometryPipeline.scaleRotate(ScaleRotateParams(), src)
        XCTAssertEqual(out.extent, src.extent)
    }

    func testScalingDownLeavesATransparentFrame() {
        let src = tfSolid(1, 1, 1, width: 100, height: 100)
        var p = ScaleRotateParams()
        p.scale = 0.5
        let out = GeometryPipeline.scaleRotate(p, src)
        XCTAssertEqual(out.extent.width, 100, accuracy: 0.01)
        XCTAssertEqual(out.extent.height, 100, accuracy: 0.01)
        XCTAssertGreaterThan(tfPixel(out, 50, 50).a, 240)
        XCTAssertGreaterThan(tfPixel(out, 32, 32).a, 240)
        XCTAssertEqual(tfPixel(out, 15, 15).a, 0)
        XCTAssertEqual(tfPixel(out, 85, 85).a, 0)
    }

    func testScalingUpZoomsAroundTheCenterAndCropsToTheFrame() {
        var src = tfSolid(1, 1, 1, width: 100, height: 100)
        src = tfFill(src, x: 60, y: 45, width: 10, height: 10, 0, 0, 1)
        var p = ScaleRotateParams()
        p.scale = 2
        let out = GeometryPipeline.scaleRotate(p, src)
        XCTAssertEqual(out.extent.width, 100, accuracy: 0.01)
        XCTAssertEqual(out.extent.height, 100, accuracy: 0.01)
        let blue = tfPixel(out, 80, 50)
        XCTAssertGreaterThan(blue.b, 200)
        XCTAssertLessThan(blue.r, 60)
        // Tempat kotak biru semula kini putih, dan seluruh bingkai tetap terisi.
        XCTAssertGreaterThan(tfPixel(out, 65, 50).r, 200)
        XCTAssertGreaterThan(tfPixel(out, 95, 50).r, 200)
        XCTAssertGreaterThan(tfPixel(out, 5, 5).a, 240)
    }

    func testRotatingNinetyDegreesClockwiseMovesLeftToTop() {
        var src = tfSolid(1, 0, 0, width: 100, height: 100)
        src = tfFill(src, x: 50, y: 0, width: 50, height: 100, 0, 1, 0)
        var p = ScaleRotateParams()
        p.angle = 90
        let out = GeometryPipeline.scaleRotate(p, src)
        let top = tfPixel(out, 50, 15)
        let bottom = tfPixel(out, 50, 85)
        XCTAssertGreaterThan(top.r, 200)
        XCTAssertLessThan(top.g, 60)
        XCTAssertGreaterThan(bottom.g, 200)
        XCTAssertLessThan(bottom.r, 60)
    }

    func testOffsetMovesTheContent() {
        var src = tfSolid(1, 1, 1, width: 100, height: 100)
        src = tfFill(src, x: 45, y: 45, width: 10, height: 10, 1, 0, 0)

        var p = ScaleRotateParams()
        p.offsetX = 0.2
        var out = GeometryPipeline.scaleRotate(p, src)
        let moved = tfPixel(out, 70, 50)
        XCTAssertGreaterThan(moved.r, 200)
        XCTAssertLessThan(moved.g, 60)
        XCTAssertGreaterThan(tfPixel(out, 50, 50).g, 200)
        XCTAssertEqual(tfPixel(out, 8, 50).a, 0)

        p = ScaleRotateParams()
        p.offsetY = 0.2
        out = GeometryPipeline.scaleRotate(p, src)
        XCTAssertLessThan(tfPixel(out, 50, 70).g, 60)
        XCTAssertGreaterThan(tfPixel(out, 50, 50).g, 200)
        XCTAssertEqual(tfPixel(out, 50, 8).a, 0)
    }

    func testStretchOnlyChangesTheChosenAxis() {
        let src = tfSolid(1, 1, 1, width: 100, height: 100)
        var p = ScaleRotateParams()
        p.stretchX = 0.5
        let out = GeometryPipeline.scaleRotate(p, src)
        XCTAssertGreaterThan(tfPixel(out, 50, 5).a, 240)
        XCTAssertGreaterThan(tfPixel(out, 30, 50).a, 240)
        XCTAssertEqual(tfPixel(out, 10, 50).a, 0)
        XCTAssertEqual(tfPixel(out, 90, 50).a, 0)
    }

    func testScaleRotateNeverChangesTheFrame() {
        let src = tfSolid(0.3, 0.6, 0.9, width: 120, height: 80)
        var p = ScaleRotateParams()
        p.scale = 1.7
        p.stretchX = 0.6
        p.angle = 33
        p.offsetX = -0.2
        p.offsetY = 0.1
        let out = GeometryPipeline.scaleRotate(p, src)
        XCTAssertEqual(out.extent, CGRect(x: 0, y: 0, width: 120, height: 80))
    }

    // MARK: Mesin render dan riwayat

    func testRenderEngineRunsTheNewSteps() {
        let base = tfSolid(0.2, 0.4, 0.9, width: 400, height: 300)
        var state = EditState()
        state.steps = [EditStep.changingPerspective(tfPerspective(1, 0))]
        let cropped = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil)
        XCTAssertLessThan(cropped.extent.width, 330)

        var place = ScaleRotateParams()
        place.scale = 0.5
        let preview = RenderEngine.shared.render(base: base, state: EditState(),
                                                 pending: EditStep.scalingAndRotating(place), assets: nil)
        XCTAssertEqual(preview.extent.width, 400, accuracy: 0.01)
        XCTAssertEqual(tfPixel(preview, 5, 5).a, 0)
        XCTAssertGreaterThan(tfPixel(preview, 200, 150).a, 240)
    }

    func testApplyingATransformBakesLiveItemsAndClearsTheSelection() {
        var state = EditState()
        var sticker = CanvasObject(type: ObjectType.sticker)
        sticker.sticker = StickerSpec(id: "hr_red", isEmoji: false)
        state.liveObjects = [sticker]
        var stroke = StrokeSpec()
        stroke.points = [StrokePoint(x: 0.5, y: 0.5, p: 1.0)]
        var sel = SelectionSpec()
        sel.strokes = [stroke]
        state.selection = sel

        var place = ScaleRotateParams()
        place.angle = 10
        let next = EditorViewModel.applying(EditStep.scalingAndRotating(place), to: state)
        XCTAssertNil(next.selection)
        XCTAssertTrue(next.liveObjects.isEmpty)
        XCTAssertEqual(next.steps.map { $0.kind }, [StepKind.bake, StepKind.scaleRotate])
        XCTAssertNil(next.steps[1].selection)
    }

    func testHistorySourceIsInvalidAfterATransform() {
        var spec = RetouchSpec()
        spec.sourceStepCount = 0
        let steps: [EditStep] = [
            EditStep.changingPerspective(tfPerspective(0.5, 0)),
            EditStep.retouching(StepKind.historyPaint, spec)
        ]
        XCTAssertFalse(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 1, sourceCount: 0))
        XCTAssertTrue(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 1, sourceCount: 1))
    }

    // MARK: ViewModel

    func testFullSizeIgnoresAPreviewThatIsNotApplied() throws {
        let root = tfTempFolder()
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ProjectStore(root: root)
        let doc = try store.createBlank(width: 400, height: 300, color: RGBAColor(r: 0, g: 0, b: 1), name: "Uji")
        let vm = EditorViewModel(projectID: doc.id, store: store)
        vm.load()
        XCTAssertTrue(tfWaitUntil { vm.displayImage != nil })
        XCTAssertEqual(vm.fullResolutionSize.width, 400, accuracy: 1)
        XCTAssertEqual(vm.fullResolutionSize.height, 300, accuracy: 1)

        // Pratinjau perspektif yang belum diterapkan memperkecil gambar di layar ...
        vm.setPending(EditStep.changingPerspective(tfPerspective(1, 0)))
        XCTAssertTrue(tfWaitUntil { (vm.displayImage?.size.width ?? 400) < 399 })
        // ... tetapi ukuran akhir yang dihitung tetap ukuran tanpa pratinjau itu.
        XCTAssertEqual(vm.fullResolutionSize.width, 400, accuracy: 1)

        // Setelah diterapkan, ukurannya benar-benar berubah.
        vm.commit(EditStep.changingPerspective(tfPerspective(1, 0)), label: "Perspektif")
        XCTAssertTrue(tfWaitUntil { vm.fullResolutionSize.width < 399 })
        XCTAssertEqual(vm.state.steps.last?.kind, StepKind.perspective)
    }
}
