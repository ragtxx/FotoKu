import XCTest
import CoreImage
import UIKit
@testable import FotoKu

// MARK: - Pembantu

private func rtSolid(_ r: Double, _ g: Double, _ b: Double, width: Int, height: Int) -> CIImage {
    let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b))
    return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
}

/// Mengisi kotak dengan satu warna. Koordinat kotak: y ke bawah (titik asal kiri atas gambar).
private func rtFill(_ image: CIImage, x: Int, y: Int, width: Int, height: Int,
                    _ r: Double, _ g: Double, _ b: Double) -> CIImage {
    let e = image.extent
    let rect = CGRect(x: e.minX + CGFloat(x), y: e.maxY - CGFloat(y + height),
                      width: CGFloat(width), height: CGFloat(height))
    let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b))
    return CIImage(color: color).cropped(to: rect).composited(over: image).cropped(to: e)
}

/// Piksel pada koordinat gambar (y ke bawah), nilai sRGB 0...255.
private func rtPixel(_ image: CIImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
    var bytes = [UInt8](repeating: 0, count: 4)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let e = image.extent
    let rect = CGRect(x: e.minX + CGFloat(x), y: e.maxY - CGFloat(y + 1), width: 1, height: 1)
    RenderEngine.shared.context.render(image, toBitmap: &bytes, rowBytes: 4, bounds: rect,
                                       format: CIFormat.RGBA8, colorSpace: space)
    return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]), Int(bytes[3]))
}

/// Nilai merah satu baris piksel (y ke bawah), dari kiri ke kanan.
private func rtRow(_ image: CIImage, y: Int) -> [Int] {
    let e = image.extent
    let rect = CGRect(x: e.minX, y: e.maxY - CGFloat(y + 1), width: e.width, height: 1)
    guard let cg = RenderEngine.shared.context.createCGImage(image, from: rect),
          let bytes = PixelPatch.rgbaBytes(of: cg) else {
        return []
    }
    var out: [Int] = []
    for i in 0..<cg.width {
        out.append(Int(bytes[i * 4]))
    }
    return out
}

/// Jumlah piksel yang merahnya di atas `threshold`.
private func rtCountBright(_ image: CIImage, threshold: Int) -> Int {
    guard let cg = RenderEngine.shared.makeCGImage(image),
          let bytes = PixelPatch.rgbaBytes(of: cg) else {
        return -1
    }
    var count = 0
    for i in 0..<(cg.width * cg.height) {
        if Int(bytes[i * 4]) > threshold { count += 1 }
    }
    return count
}

private func rtStroke(_ points: [(Double, Double)], size: Double, hardness: Double = 1.0) -> StrokeSpec {
    var s = StrokeSpec()
    s.kind = StrokeKind.color
    s.size = size
    s.hardness = hardness
    s.opacity = 1.0
    var list: [StrokePoint] = []
    for p in points {
        list.append(StrokePoint(x: p.0, y: p.1))
    }
    s.points = list
    return s
}

private func rtRetouchStep(_ kind: StepKind, strokes: [StrokeSpec], strength: Double = 1.0) -> EditStep {
    var spec = RetouchSpec()
    spec.strokes = strokes
    spec.strength = strength
    return EditStep.retouching(kind, spec)
}

private func rtWarpStep(_ stroke: StrokeSpec, mode: WarpMode, strength: Double = 1.0) -> EditStep {
    var spec = RetouchSpec()
    spec.strokes = [stroke]
    spec.strength = strength
    spec.warpMode = mode
    return EditStep.retouching(StepKind.warp, spec)
}

/// Langkah kuas warna penuh (menutup seluruh gambar) dengan warna tertentu.
private func rtPaintAll(_ color: RGBAColor) -> EditStep {
    var stroke = rtStroke([(0.5, 0.5)], size: 3.0)
    stroke.color = color
    return EditStep.painting([stroke])
}

/// Warna murni (RGBAColor.red dan .green bukan merah/hijau murni).
private let rtRed = RGBAColor(r: 1, g: 0, b: 0)
private let rtGreen = RGBAColor(r: 0, g: 1, b: 0)

private func rtTempFolder() -> URL {
    return FileManager.default.temporaryDirectory.appendingPathComponent("fk-rt-" + UUID().uuidString,
                                                                         isDirectory: true)
}

final class RetouchTests: XCTestCase {

    // MARK: Model

    func testRetouchStepsSurviveJSONRoundTrip() throws {
        var spec = RetouchSpec()
        spec.strokes = [rtStroke([(0.2, 0.3), (0.4, 0.5)], size: 0.1, hardness: 0.5)]
        spec.strength = 0.7
        spec.offsetX = -0.25
        spec.offsetY = 0.125
        spec.sourceStepCount = 3
        spec.warpMode = WarpMode.shrink
        spec.spots = [RedEyeSpot(x: 0.4, y: 0.6, radius: 0.05)]

        var state = EditState()
        state.steps = [
            EditStep.retouching(StepKind.clone, spec),
            EditStep.retouching(StepKind.historyPaint, spec),
            EditStep.retouching(StepKind.warp, spec),
            EditStep.retouching(StepKind.redEye, spec)
        ]
        let data = try JSONEncoder().encode(state)
        let back = try JSONDecoder().decode(EditState.self, from: data)
        XCTAssertEqual(back, state)
        XCTAssertEqual(back.steps[2].retouch?.warpMode, WarpMode.shrink)
        XCTAssertEqual(back.steps[3].retouch?.spots.count, 1)
    }

    func testOldStepsWithoutRetouchStillDecode() throws {
        let step = EditStep.adjusting(AdjustParams())
        let data = try JSONEncoder().encode(step)
        let back = try JSONDecoder().decode(EditStep.self, from: data)
        XCTAssertNil(back.retouch)
        XCTAssertEqual(back, step)
    }

    func testRetouchStepsAreMaskableAndNotGeometric() {
        let kinds: [StepKind] = [StepKind.clone, StepKind.historyPaint, StepKind.warp, StepKind.redEye]
        for kind in kinds {
            let step = EditStep.retouching(kind, RetouchSpec())
            XCTAssertTrue(step.isMaskable, "\(kind)")
            XCTAssertFalse(step.isGeometric, "\(kind)")
        }
    }

    func testRetouchStepTakesActiveSelection() {
        var sel = SelectionSpec()
        sel.strokes = [rtStroke([(0.5, 0.5)], size: 0.2)]
        var state = EditState()
        state.selection = sel
        let next = EditorViewModel.applying(rtRetouchStep(StepKind.clone, strokes: []), to: state)
        XCTAssertEqual(next.steps.count, 1)
        XCTAssertEqual(next.steps[0].selection, sel)
    }

    // MARK: Pembantu piksel

    func testReplacingOnlyTouchesTheRegionAndKeepsOrientation() {
        let gray = rtSolid(0.5, 0.5, 0.5, width: 30, height: 20)
        let white = rtSolid(1, 1, 1, width: 4, height: 4)
        let region = PixelPatch.Region(x: 10, y: 5, width: 4, height: 4)
        let out = PixelPatch.replacing(region, in: gray, with: white)

        XCTAssertEqual(out.extent, gray.extent)
        XCTAssertGreaterThan(rtPixel(out, 10, 5).r, 250)
        XCTAssertGreaterThan(rtPixel(out, 13, 8).r, 250)
        XCTAssertLessThan(rtPixel(out, 14, 8).r, 140)
        XCTAssertLessThan(rtPixel(out, 9, 5).r, 140)
        XCTAssertLessThan(rtPixel(out, 10, 4).r, 140)
        XCTAssertLessThan(rtPixel(out, 10, 9).r, 140)
    }

    func testReadReturnsTopRowFirst() {
        let black = rtSolid(0, 0, 0, width: 8, height: 8)
        let image = rtFill(black, x: 0, y: 2, width: 8, height: 1, 1, 1, 1)
        let region = PixelPatch.Region(x: 0, y: 0, width: 8, height: 4)
        guard let bytes = PixelPatch.read(image, region: region, context: RenderEngine.shared.context) else {
            XCTFail("tidak terbaca")
            return
        }
        XCTAssertEqual(bytes.count, 8 * 4 * 4)
        XCTAssertLessThan(Int(bytes[(1 * 8 + 3) * 4]), 10)       // baris 1: hitam
        XCTAssertGreaterThan(Int(bytes[(2 * 8 + 3) * 4]), 245)   // baris 2: putih
        XCTAssertLessThan(Int(bytes[(3 * 8 + 3) * 4]), 10)       // baris 3: hitam
    }

    func testClampRegion() {
        let r = PixelPatch.clamp(PixelPatch.Region(x: -5, y: -5, width: 20, height: 20), width: 10, height: 8)
        XCTAssertEqual(r, PixelPatch.Region(x: 0, y: 0, width: 10, height: 8))
        XCTAssertNil(PixelPatch.clamp(PixelPatch.Region(x: 20, y: 0, width: 5, height: 5), width: 10, height: 8))
    }

    // MARK: Klon

    private func redBlueHalves() -> CIImage {
        let blue = rtSolid(0, 0, 1, width: 200, height: 100)
        return rtFill(blue, x: 0, y: 0, width: 100, height: 100, 1, 0, 0)
    }

    private func cloneStep(strokes: [StrokeSpec], offsetX: Double, offsetY: Double, strength: Double = 1.0) -> EditStep {
        var spec = RetouchSpec()
        spec.strokes = strokes
        spec.strength = strength
        spec.offsetX = offsetX
        spec.offsetY = offsetY
        return EditStep.retouching(StepKind.clone, spec)
    }

    func testCloneCopiesSourceIntoPaintedArea() {
        let image = redBlueHalves()
        let step = cloneStep(strokes: [rtStroke([(0.75, 0.5)], size: 0.2)], offsetX: -0.5, offsetY: 0)
        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)

        XCTAssertEqual(out.extent, image.extent)
        let center = rtPixel(out, 150, 50)
        XCTAssertGreaterThan(center.r, 240)
        XCTAssertLessThan(center.b, 15)
        let inner = rtPixel(out, 158, 50)
        XCTAssertGreaterThan(inner.r, 240)
        // Di luar kuas (jarak 25 piksel dari pusat) dan jauh dari kuas: tetap biru.
        XCTAssertGreaterThan(rtPixel(out, 175, 50).b, 240)
        XCTAssertGreaterThan(rtPixel(out, 150, 10).b, 240)
        XCTAssertGreaterThan(rtPixel(out, 190, 50).b, 240)
        // Sisi kiri tidak berubah.
        XCTAssertGreaterThan(rtPixel(out, 50, 50).r, 240)
    }

    func testCloneVerticalOffsetUsesScreenDirection() {
        // 100 x 200: separuh atas hijau, separuh bawah biru.
        let blue = rtSolid(0, 0, 1, width: 100, height: 200)
        let image = rtFill(blue, x: 0, y: 0, width: 100, height: 100, 0, 1, 0)
        // Tujuan di bawah (y = 150); sumber 100 piksel di atasnya, jadi offsetY = -0.5 (y ke bawah).
        let step = cloneStep(strokes: [rtStroke([(0.5, 0.75)], size: 0.3)], offsetX: 0, offsetY: -0.5)
        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)

        let center = rtPixel(out, 50, 150)
        XCTAssertGreaterThan(center.g, 240)
        XCTAssertLessThan(center.b, 15)
        XCTAssertGreaterThan(rtPixel(out, 50, 185).b, 240)
        XCTAssertGreaterThan(rtPixel(out, 50, 50).g, 240)
    }

    func testCloneWithoutStrokesOrWithZeroStrengthChangesNothing() {
        let image = redBlueHalves()
        let none = cloneStep(strokes: [], offsetX: -0.5, offsetY: 0)
        let outNone = RenderEngine.shared.applyStep(none, to: image, assets: nil)
        XCTAssertGreaterThan(rtPixel(outNone, 150, 50).b, 240)

        let zero = cloneStep(strokes: [rtStroke([(0.75, 0.5)], size: 0.2)], offsetX: -0.5, offsetY: 0, strength: 0)
        let outZero = RenderEngine.shared.applyStep(zero, to: image, assets: nil)
        XCTAssertGreaterThan(rtPixel(outZero, 150, 50).b, 240)
    }

    func testCloneStrengthBlendsPartly() {
        let image = redBlueHalves()
        let step = cloneStep(strokes: [rtStroke([(0.75, 0.5)], size: 0.2)], offsetX: -0.5, offsetY: 0, strength: 0.5)
        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)
        let p = rtPixel(out, 150, 50)
        XCTAssertGreaterThan(p.r, 100)
        XCTAssertLessThan(p.r, 235)
        XCTAssertGreaterThan(p.b, 100)
        XCTAssertLessThan(p.b, 235)
    }

    func testCloneIsLimitedBySelection() {
        let image = redBlueHalves()
        var step = cloneStep(strokes: [rtStroke([(0.75, 0.5)], size: 0.2)], offsetX: -0.5, offsetY: 0)
        var sel = SelectionSpec()
        sel.strokes = [rtStroke([(0.75, 0.5)], size: 0.06)]    // lingkaran berjari-jari 6 piksel
        step.selection = sel
        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)
        XCTAssertGreaterThan(rtPixel(out, 150, 50).r, 240)
        // Di dalam kuas klon (jari-jari 20) tetapi di luar seleksi (jari-jari 6).
        XCTAssertGreaterThan(rtPixel(out, 164, 50).b, 240)
    }

    // MARK: Kuas riwayat

    func testHistoryPaintRestoresOriginalPhoto() {
        let base = rtSolid(0, 0, 1, width: 100, height: 80)
        var state = EditState()
        state.steps = [
            rtPaintAll(rtRed),
            rtRetouchStep(StepKind.historyPaint, strokes: [rtStroke([(0.5, 0.5)], size: 0.3)])
        ]
        // sourceStepCount bawaan = 0 (foto asli)
        let out = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil)
        XCTAssertEqual(out.extent.width, 100, accuracy: 0.5)
        let center = rtPixel(out, 50, 40)
        XCTAssertGreaterThan(center.b, 240)
        XCTAssertLessThan(center.r, 15)
        let corner = rtPixel(out, 3, 3)
        XCTAssertGreaterThan(corner.r, 240)
        XCTAssertLessThan(corner.b, 15)
    }

    func testHistoryPaintCanRestoreAnIntermediateState() {
        let base = rtSolid(0, 0, 1, width: 100, height: 80)
        var spec = RetouchSpec()
        spec.strokes = [rtStroke([(0.5, 0.5)], size: 0.3)]
        spec.sourceStepCount = 1        // keadaan setelah langkah pertama (merah penuh)
        var state = EditState()
        state.steps = [
            rtPaintAll(rtRed),
            rtPaintAll(rtGreen),
            EditStep.retouching(StepKind.historyPaint, spec)
        ]
        let out = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil)
        let center = rtPixel(out, 50, 40)
        XCTAssertGreaterThan(center.r, 240)
        XCTAssertLessThan(center.g, 15)
        let corner = rtPixel(out, 3, 3)
        XCTAssertGreaterThan(corner.g, 240)
        XCTAssertLessThan(corner.r, 15)
    }

    func testHistoryPaintAsPendingStep() {
        let base = rtSolid(0, 0, 1, width: 100, height: 80)
        var state = EditState()
        state.steps = [rtPaintAll(rtRed)]
        let pending = rtRetouchStep(StepKind.historyPaint, strokes: [rtStroke([(0.5, 0.5)], size: 0.3)])
        let out = RenderEngine.shared.render(base: base, state: state, pending: pending, assets: nil)
        XCTAssertGreaterThan(rtPixel(out, 50, 40).b, 240)
        XCTAssertGreaterThan(rtPixel(out, 3, 3).r, 240)
    }

    func testHistoryPaintIsIgnoredAfterGeometricStep() {
        let base = rtSolid(0, 0, 1, width: 100, height: 80)
        var state = EditState()
        state.steps = [
            rtPaintAll(rtRed),
            EditStep.rotating90(1),
            rtRetouchStep(StepKind.historyPaint, strokes: [rtStroke([(0.5, 0.5)], size: 0.3)])
        ]
        let out = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil)
        XCTAssertEqual(out.extent.width, 80, accuracy: 0.5)
        XCTAssertEqual(out.extent.height, 100, accuracy: 0.5)
        // Sumber tidak sah: pusat tetap merah, bukan biru.
        let center = rtPixel(out, 40, 50)
        XCTAssertGreaterThan(center.r, 240)
        XCTAssertLessThan(center.b, 15)
    }

    func testHistoryPaintWithFutureSourceChangesNothing() {
        let base = rtSolid(0, 0, 1, width: 100, height: 80)
        var spec = RetouchSpec()
        spec.strokes = [rtStroke([(0.5, 0.5)], size: 0.3)]
        spec.sourceStepCount = 5
        var state = EditState()
        state.steps = [EditStep.retouching(StepKind.historyPaint, spec)]
        let out = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil)
        XCTAssertGreaterThan(rtPixel(out, 50, 40).b, 240)
    }

    func testHistoryPaintWithDifferentSizeChangesNothing() {
        let image = rtSolid(0, 0, 1, width: 100, height: 80)
        let source = rtSolid(1, 0, 0, width: 50, height: 40)
        var spec = RetouchSpec()
        spec.strokes = [rtStroke([(0.5, 0.5)], size: 0.3)]
        let out = RetouchPipeline.historyPaint(spec, source: source, to: image)
        XCTAssertGreaterThan(rtPixel(out, 50, 40).b, 240)
    }

    func testHistorySourceValidity() {
        let steps: [EditStep] = [
            EditStep.adjusting(AdjustParams()),
            EditStep.rotating90(1),
            EditStep.adjusting(AdjustParams())
        ]
        XCTAssertFalse(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 3, sourceCount: 0))
        XCTAssertFalse(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 3, sourceCount: 1))
        XCTAssertTrue(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 3, sourceCount: 2))
        XCTAssertTrue(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 3, sourceCount: 3))
        XCTAssertFalse(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 3, sourceCount: 4))
        XCTAssertTrue(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 1, sourceCount: 0))
        XCTAssertFalse(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 2, sourceCount: 1))
        XCTAssertFalse(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 1, sourceCount: -1))
        XCTAssertFalse(RetouchPipeline.historySourceIsValid(steps: steps, stepIndex: 9, sourceCount: 0))
    }

    // MARK: Mata merah

    func testRedEyeTurnsRedPupilDarkAndLeavesSkinAlone() {
        let skin = rtSolid(200.0 / 255.0, 150.0 / 255.0, 130.0 / 255.0, width: 120, height: 120)
        let image = rtFill(skin, x: 55, y: 55, width: 10, height: 10, 200.0 / 255.0, 40.0 / 255.0, 40.0 / 255.0)
        var spec = RetouchSpec()
        spec.spots = [RedEyeSpot(x: 0.5, y: 0.5, radius: 0.1)]
        let out = RenderEngine.shared.applyStep(EditStep.retouching(StepKind.redEye, spec), to: image, assets: nil)

        XCTAssertEqual(out.extent, image.extent)
        let pupil = rtPixel(out, 60, 60)
        XCTAssertLessThan(pupil.r, 60)
        XCTAssertLessThan(abs(pupil.r - pupil.g), 25)
        // Kulit di dalam lingkaran (jarak 10 dari pusat, jari-jari 12) dan di luarnya tidak berubah.
        let nearSkin = rtPixel(out, 70, 60)
        XCTAssertLessThanOrEqual(abs(nearSkin.r - 200), 3)
        XCTAssertLessThanOrEqual(abs(nearSkin.g - 150), 3)
        XCTAssertLessThanOrEqual(abs(nearSkin.b - 130), 3)
        let farSkin = rtPixel(out, 5, 5)
        XCTAssertLessThanOrEqual(abs(farSkin.r - 200), 3)
        XCTAssertLessThanOrEqual(abs(farSkin.g - 150), 3)
    }

    func testRedEyeOutsideTheCircleIsLeftRed() {
        let skin = rtSolid(200.0 / 255.0, 150.0 / 255.0, 130.0 / 255.0, width: 120, height: 120)
        // Bercak merah jauh dari titik yang diketuk.
        let image = rtFill(skin, x: 10, y: 10, width: 10, height: 10, 200.0 / 255.0, 40.0 / 255.0, 40.0 / 255.0)
        var spec = RetouchSpec()
        spec.spots = [RedEyeSpot(x: 0.5, y: 0.5, radius: 0.1)]
        let out = RenderEngine.shared.applyStep(EditStep.retouching(StepKind.redEye, spec), to: image, assets: nil)
        let p = rtPixel(out, 15, 15)
        XCTAssertGreaterThan(p.r, 190)
    }

    func testCorrectRedEyeBytes() {
        let w = 10
        let h = 10
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) {
            bytes[i * 4] = 200
            bytes[i * 4 + 1] = 150
            bytes[i * 4 + 2] = 130
            bytes[i * 4 + 3] = 255
        }
        // Piksel (5, 5) merah pekat; piksel (4, 5) setengah transparan (tidak boleh disentuh).
        let red = (5 * w + 5) * 4
        bytes[red] = 200
        bytes[red + 1] = 40
        bytes[red + 2] = 40
        let half = (5 * w + 4) * 4
        bytes[half] = 100
        bytes[half + 1] = 20
        bytes[half + 2] = 20
        bytes[half + 3] = 128

        let region = PixelPatch.Region(x: 0, y: 0, width: w, height: h)
        let changed = RetouchPipeline.correctRedEye(&bytes, region: region, centerX: 5.5, centerY: 5.5, radius: 4.0)
        XCTAssertTrue(changed)
        XCTAssertLessThan(Int(bytes[red]), 60)
        XCTAssertEqual(Int(bytes[red + 1]), 40)
        XCTAssertEqual(Int(bytes[half]), 100)
        XCTAssertEqual(Int(bytes[(5 * w + 6) * 4]), 200)     // kulit di dalam lingkaran

        var skinOnly = [UInt8](repeating: 0, count: w * h * 4)
        for i in 0..<(w * h) {
            skinOnly[i * 4] = 200
            skinOnly[i * 4 + 1] = 150
            skinOnly[i * 4 + 2] = 130
            skinOnly[i * 4 + 3] = 255
        }
        XCTAssertFalse(RetouchPipeline.correctRedEye(&skinOnly, region: region, centerX: 5.5, centerY: 5.5, radius: 4.0))
    }

    // MARK: Warp: medan

    func testResampleKeepsSpacingAndEndPoint() {
        let line = [WarpPoint(x: 0, y: 0), WarpPoint(x: 1, y: 0)]
        let exact = WarpEngine.resample(line, spacing: 0.25)
        XCTAssertEqual(exact.points.count, 5)
        XCTAssertEqual(exact.length, 1.0, accuracy: 1e-9)
        let uneven = WarpEngine.resample(line, spacing: 0.3)
        XCTAssertEqual(uneven.points.count, 5)
        XCTAssertEqual(uneven.points[4].x, 1.0, accuracy: 1e-9)
        let single = WarpEngine.resample([WarpPoint(x: 0.5, y: 0.5)], spacing: 0.1)
        XCTAssertEqual(single.points.count, 1)
        XCTAssertEqual(single.length, 0.0, accuracy: 1e-12)
    }

    func testPushFieldIsZeroOutsideBrushAndPointsAlongTheDrag() {
        var spec = RetouchSpec()
        spec.strokes = [rtStroke([(0.4, 0.5), (0.6, 0.5)], size: 0.3)]
        spec.warpMode = WarpMode.push
        let field = WarpEngine.buildField(width: 200, height: 100, spec: spec)
        XCTAssertEqual(field.gw, 200)
        XCTAssertEqual(field.gh, 100)

        let centerIndex = 50 * field.gw + 100
        XCTAssertGreaterThan(field.fx[centerIndex], 0.08)
        XCTAssertLessThan(field.fx[centerIndex], 0.25)
        XCTAssertEqual(field.fy[centerIndex], 0.0, accuracy: 1e-9)
        // Jauh dari kuas: tepat nol.
        XCTAssertEqual(field.fx[50 * field.gw + 10], 0.0)
        XCTAssertEqual(field.fx[5 * field.gw + 100], 0.0)
        XCTAssertEqual(field.fx[50 * field.gw + 190], 0.0)
    }

    func testFieldIsEmptyWithoutMovementOrStrength() {
        var spec = RetouchSpec()
        spec.strokes = [rtStroke([(0.5, 0.5)], size: 0.3)]
        spec.warpMode = WarpMode.push
        let tap = WarpEngine.buildField(width: 100, height: 100, spec: spec)
        XCTAssertNil(WarpEngine.activeArea(of: tap, width: 100, height: 100))

        var weak = RetouchSpec()
        weak.strokes = [rtStroke([(0.4, 0.5), (0.6, 0.5)], size: 0.3)]
        weak.strength = 0.0
        let none = WarpEngine.buildField(width: 100, height: 100, spec: weak)
        XCTAssertNil(WarpEngine.activeArea(of: none, width: 100, height: 100))
    }

    func testGrowAndShrinkFieldsPointOppositeWays() {
        var grow = RetouchSpec()
        grow.strokes = [rtStroke([(0.5, 0.5)], size: 0.5)]
        grow.warpMode = WarpMode.grow
        let g = WarpEngine.buildField(width: 100, height: 100, spec: grow)
        XCTAssertGreaterThan(g.fx[50 * g.gw + 60], 0.0)
        XCTAssertLessThan(g.fx[50 * g.gw + 40], 0.0)
        XCTAssertGreaterThan(g.fy[60 * g.gw + 50], 0.0)
        XCTAssertLessThan(g.fy[40 * g.gw + 50], 0.0)

        var shrink = grow
        shrink.warpMode = WarpMode.shrink
        let s = WarpEngine.buildField(width: 100, height: 100, spec: shrink)
        XCTAssertLessThan(s.fx[50 * s.gw + 60], 0.0)
        XCTAssertGreaterThan(s.fx[50 * s.gw + 40], 0.0)
    }

    func testActiveAreaStaysInsideImageAndCoversTheBrush() {
        var spec = RetouchSpec()
        spec.strokes = [rtStroke([(0.4, 0.5), (0.6, 0.5)], size: 0.3)]
        let field = WarpEngine.buildField(width: 200, height: 100, spec: spec)
        guard let area = WarpEngine.activeArea(of: field, width: 200, height: 100) else {
            XCTFail("tanpa area")
            return
        }
        XCTAssertGreaterThanOrEqual(area.region.x, 0)
        XCTAssertGreaterThanOrEqual(area.region.y, 0)
        XCTAssertLessThanOrEqual(area.region.x + area.region.width, 200)
        XCTAssertLessThanOrEqual(area.region.y + area.region.height, 100)
        XCTAssertLessThan(area.region.x, 90)
        XCTAssertGreaterThan(area.region.x + area.region.width, 140)
        XCTAssertLessThan(area.region.width, 200)
        XCTAssertGreaterThan(area.maxShift, 10)
        XCTAssertLessThanOrEqual(area.maxShift, 41)
    }

    // MARK: Warp: gambar

    private func whiteBlockOnBlack() -> CIImage {
        let black = rtSolid(0, 0, 0, width: 200, height: 100)
        return rtFill(black, x: 90, y: 0, width: 20, height: 100, 1, 1, 1)
    }

    func testPushMovesContentInDragDirection() {
        let image = whiteBlockOnBlack()
        let step = rtWarpStep(rtStroke([(0.45, 0.5), (0.55, 0.5)], size: 0.3), mode: WarpMode.push)
        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)
        XCTAssertEqual(out.extent, image.extent)

        let row = rtRow(out, y: 50)
        XCTAssertEqual(row.count, 200)
        var mass = 0
        var weighted = 0
        for (x, v) in row.enumerated() {
            mass += v
            weighted += x * v
        }
        XCTAssertGreaterThan(mass, 0)
        let centroid = Double(weighted) / Double(mass)
        // Blok semula berpusat di 99,5; didorong ke kanan sekitar 15 piksel.
        XCTAssertGreaterThan(centroid - 99.5, 8.0)
        XCTAssertLessThan(centroid - 99.5, 22.0)

        // Tempat blok semula kini kosong, tempat barunya terisi.
        XCTAssertLessThan(rtPixel(out, 100, 50).r, 40)
        XCTAssertGreaterThan(rtPixel(out, 114, 50).r, 200)
        // Baris di luar jangkauan kuas dan sisi gambar yang jauh tidak berubah.
        XCTAssertGreaterThan(rtPixel(out, 95, 5).r, 240)
        XCTAssertLessThan(rtPixel(out, 114, 5).r, 15)
        XCTAssertLessThan(rtPixel(out, 10, 50).r, 15)
        XCTAssertLessThan(rtPixel(out, 190, 50).r, 15)
    }

    func testPushDownMovesContentDown() {
        let black = rtSolid(0, 0, 0, width: 100, height: 200)
        let image = rtFill(black, x: 0, y: 90, width: 100, height: 20, 1, 1, 1)
        let step = rtWarpStep(rtStroke([(0.5, 0.45), (0.5, 0.55)], size: 0.6), mode: WarpMode.push)
        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)

        XCTAssertLessThan(rtPixel(out, 50, 100).r, 40)
        XCTAssertLessThan(rtPixel(out, 50, 92).r, 40)
        XCTAssertGreaterThan(rtPixel(out, 50, 114).r, 200)
        // Di luar kuas (lebar 60 dari 100, jadi kolom 5 jauh di luar) garis putih tidak berubah.
        XCTAssertGreaterThan(rtPixel(out, 5, 100).r, 240)
    }

    func testStrongerPushMovesContentFurther() {
        let image = whiteBlockOnBlack()
        let stroke = rtStroke([(0.45, 0.5), (0.55, 0.5)], size: 0.3)
        func centroid(_ strength: Double) -> Double {
            let out = RenderEngine.shared.applyStep(rtWarpStep(stroke, mode: WarpMode.push, strength: strength),
                                                    to: image, assets: nil)
            let row = rtRow(out, y: 50)
            var mass = 0
            var weighted = 0
            for (x, v) in row.enumerated() {
                mass += v
                weighted += x * v
            }
            return mass > 0 ? Double(weighted) / Double(mass) : 0.0
        }
        let weak = centroid(0.3)
        let strong = centroid(1.0)
        XCTAssertGreaterThan(weak, 99.5)
        XCTAssertGreaterThan(strong, weak + 2.0)
    }

    private func squareOnGray() -> CIImage {
        let gray = rtSolid(128.0 / 255.0, 128.0 / 255.0, 128.0 / 255.0, width: 100, height: 100)
        return rtFill(gray, x: 40, y: 40, width: 20, height: 20, 1, 1, 1)
    }

    func testGrowEnlargesAndShrinkReducesWhatIsUnderTheBrush() {
        let image = squareOnGray()
        let before = rtCountBright(image, threshold: 191)
        XCTAssertEqual(before, 400)

        let growStep = rtWarpStep(rtStroke([(0.5, 0.5)], size: 0.5), mode: WarpMode.grow)
        let grown = RenderEngine.shared.applyStep(growStep, to: image, assets: nil)
        let grownCount = rtCountBright(grown, threshold: 191)
        XCTAssertGreaterThan(grownCount, 560)
        XCTAssertLessThan(grownCount, 1000)

        let shrinkStep = rtWarpStep(rtStroke([(0.5, 0.5)], size: 0.5), mode: WarpMode.shrink)
        let shrunk = RenderEngine.shared.applyStep(shrinkStep, to: image, assets: nil)
        let shrunkCount = rtCountBright(shrunk, threshold: 191)
        XCTAssertLessThan(shrunkCount, 280)
        XCTAssertGreaterThan(shrunkCount, 20)

        // Di luar jangkauan kuas (jari-jari 25 piksel dari pusat) abu-abu tidak berubah.
        for p in [(3, 3), (96, 3), (3, 96), (96, 96), (95, 50), (4, 50)] {
            let pixel = rtPixel(grown, p.0, p.1)
            XCTAssertLessThanOrEqual(abs(pixel.r - 128), 2)
            let pixel2 = rtPixel(shrunk, p.0, p.1)
            XCTAssertLessThanOrEqual(abs(pixel2.r - 128), 2)
        }
    }

    func testWarpWithoutMovementOrStrengthReturnsTheSamePixels() {
        let image = whiteBlockOnBlack()
        let tap = rtWarpStep(rtStroke([(0.5, 0.5)], size: 0.3), mode: WarpMode.push)
        let outTap = RenderEngine.shared.applyStep(tap, to: image, assets: nil)
        XCTAssertGreaterThan(rtPixel(outTap, 95, 50).r, 240)
        XCTAssertLessThan(rtPixel(outTap, 112, 50).r, 15)

        let zero = rtWarpStep(rtStroke([(0.4, 0.5), (0.6, 0.5)], size: 0.3), mode: WarpMode.push, strength: 0.0)
        let outZero = RenderEngine.shared.applyStep(zero, to: image, assets: nil)
        XCTAssertGreaterThan(rtPixel(outZero, 95, 50).r, 240)
    }

    func testWarpIsLimitedBySelection() {
        let image = whiteBlockOnBlack()
        // Dorongan di baris 5 (kuas berjari-jari 30 piksel).
        var step = rtWarpStep(rtStroke([(0.45, 0.05), (0.55, 0.05)], size: 0.3), mode: WarpMode.push)
        // Seleksi: lingkaran berjari-jari 10 piksel di sekitar (100, 5).
        var sel = SelectionSpec()
        sel.strokes = [rtStroke([(0.5, 0.05)], size: 0.1)]
        step.selection = sel
        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)
        // Di dalam seleksi: blok didorong pergi.
        XCTAssertLessThan(rtPixel(out, 100, 5).r, 40)
        // Di luar seleksi walau masih di jangkauan kuas: tetap seperti semula.
        XCTAssertLessThan(rtPixel(out, 114, 5).r, 15)
        XCTAssertGreaterThan(rtPixel(out, 95, 25).r, 240)
    }

    func testRenderUsesWarpCacheAndNotStaleResults() {
        let base = whiteBlockOnBlack()
        let stroke = rtStroke([(0.45, 0.5), (0.55, 0.5)], size: 0.3)
        var state = EditState()
        state.steps = [rtWarpStep(stroke, mode: WarpMode.push)]

        let first = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil)
        XCTAssertNotNil(StepResultCache.shared.lookup(base: base, steps: state.steps[0...0]))
        let second = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil)
        XCTAssertEqual(rtPixel(first, 114, 50).r, rtPixel(second, 114, 50).r)
        XCTAssertGreaterThan(rtPixel(second, 114, 50).r, 200)

        // Langkah yang diubah tidak boleh memakai hasil lama.
        var changed = state
        changed.steps = [rtWarpStep(stroke, mode: WarpMode.push, strength: 0.0)]
        XCTAssertNil(StepResultCache.shared.lookup(base: base, steps: changed.steps[0...0]))
        let third = RenderEngine.shared.render(base: base, state: changed, pending: nil, assets: nil)
        XCTAssertLessThan(rtPixel(third, 114, 50).r, 15)
        XCTAssertGreaterThan(rtPixel(third, 95, 50).r, 240)
    }

    // MARK: ViewModel

    private func makeViewModel() throws -> (EditorViewModel, URL) {
        let root = rtTempFolder()
        let store = ProjectStore(root: root)
        let doc = try store.createBlank(width: 200, height: 100, color: RGBAColor(r: 0, g: 0, b: 1), name: "Uji")
        return (EditorViewModel(projectID: doc.id, store: store), root)
    }

    func testCloneNeedsASourceFirst() throws {
        let (vm, root) = try makeViewModel()
        defer { try? FileManager.default.removeItem(at: root) }
        vm.addCloneStroke(rtStroke([(0.5, 0.5)], size: 0.1), strength: 1.0)
        XCTAssertNotNil(vm.noticeText)
        XCTAssertTrue(vm.state.steps.isEmpty)
    }

    func testCloneKeepsTheSameOffsetUntilANewSourceIsChosen() throws {
        let (vm, root) = try makeViewModel()
        defer { try? FileManager.default.removeItem(at: root) }
        vm.chooseCloneSource(CGPoint(x: 0.2, y: 0.3))
        vm.addCloneStroke(rtStroke([(0.6, 0.7), (0.7, 0.7)], size: 0.1), strength: 0.8)
        vm.addCloneStroke(rtStroke([(0.5, 0.5)], size: 0.1), strength: 0.8)
        XCTAssertEqual(vm.state.steps.count, 2)
        let first = vm.state.steps[0].retouch
        let second = vm.state.steps[1].retouch
        XCTAssertEqual(first?.offsetX ?? 9, -0.4, accuracy: 1e-6)
        XCTAssertEqual(first?.offsetY ?? 9, -0.4, accuracy: 1e-6)
        XCTAssertEqual(second?.offsetX ?? 9, -0.4, accuracy: 1e-6)
        XCTAssertEqual(second?.offsetY ?? 9, -0.4, accuracy: 1e-6)
        XCTAssertEqual(first?.strength ?? 0, 0.8, accuracy: 1e-9)
        XCTAssertEqual(vm.state.steps[0].kind, StepKind.clone)

        // Penanda sumber ikut ke ujung coretan terakhir: (0.5, 0.5) + (-0.4, -0.4).
        XCTAssertEqual(Double(vm.cloneSource?.x ?? 9), 0.1, accuracy: 1e-6)
        XCTAssertEqual(Double(vm.cloneSource?.y ?? 9), 0.1, accuracy: 1e-6)

        vm.chooseCloneSource(CGPoint(x: 0.9, y: 0.9))
        vm.addCloneStroke(rtStroke([(0.8, 0.8)], size: 0.1), strength: 1.0)
        XCTAssertEqual(vm.state.steps[2].retouch?.offsetX ?? 9, 0.1, accuracy: 1e-6)

        vm.resetCloneSource()
        XCTAssertNil(vm.cloneSource)
    }

    func testHistorySourcesListOnlyUsableStates() throws {
        let (vm, root) = try makeViewModel()
        defer { try? FileManager.default.removeItem(at: root) }
        XCTAssertTrue(vm.historyPaintSources().isEmpty)

        vm.commit(EditStep.adjusting(AdjustParams()), label: "a")
        vm.commit(EditStep.adjusting(AdjustParams()), label: "b")
        let plain = vm.historyPaintSources()
        XCTAssertEqual(plain.map { $0.count }, [0, 1])
        XCTAssertEqual(plain[0].title, L("Foto asli"))
        XCTAssertTrue(plain[1].title.hasPrefix("1 · "))

        vm.commit(EditStep.rotating90(1), label: "c")
        vm.commit(EditStep.adjusting(AdjustParams()), label: "d")
        // Langkah: adjust, adjust, rotate, adjust. Hanya keadaan setelah 3 langkah (tepat sebelum adjust terakhir)
        // yang masih sejajar dengan keadaan sekarang; keadaan yang lebih lama terpisah oleh langkah putar.
        XCTAssertEqual(vm.historyPaintSources().map { $0.count }, [3])
    }

    func testHistoryStrokeRejectsUnusableSource() throws {
        let (vm, root) = try makeViewModel()
        defer { try? FileManager.default.removeItem(at: root) }
        vm.commit(EditStep.rotating90(1), label: "putar")
        vm.addHistoryStroke(rtStroke([(0.5, 0.5)], size: 0.1), sourceCount: 0, strength: 1.0)
        XCTAssertNotNil(vm.noticeText)
        XCTAssertEqual(vm.state.steps.count, 1)

        vm.noticeText = nil
        vm.addHistoryStroke(rtStroke([(0.5, 0.5)], size: 0.1), sourceCount: 1, strength: 1.0)
        XCTAssertNil(vm.noticeText)
        XCTAssertEqual(vm.state.steps.count, 2)
        XCTAssertEqual(vm.state.steps[1].kind, StepKind.historyPaint)
        XCTAssertEqual(vm.state.steps[1].retouch?.sourceStepCount, 1)
    }

    func testWarpStrokeStepsAndRedEyeStep() throws {
        let (vm, root) = try makeViewModel()
        defer { try? FileManager.default.removeItem(at: root) }
        // Ketukan saja tidak menggeser apa pun, jadi tidak menambah langkah pada mode dorong.
        vm.addWarpStroke(rtStroke([(0.5, 0.5)], size: 0.1), mode: WarpMode.push, strength: 0.8)
        XCTAssertTrue(vm.state.steps.isEmpty)

        vm.addWarpStroke(rtStroke([(0.4, 0.5), (0.5, 0.5)], size: 0.1), mode: WarpMode.push, strength: 0.8)
        vm.addWarpStroke(rtStroke([(0.5, 0.5)], size: 0.1), mode: WarpMode.grow, strength: 0.5)
        XCTAssertEqual(vm.state.steps.count, 2)
        XCTAssertEqual(vm.state.steps[0].kind, StepKind.warp)
        XCTAssertEqual(vm.state.steps[0].retouch?.warpMode, WarpMode.push)
        XCTAssertEqual(vm.state.steps[1].retouch?.warpMode, WarpMode.grow)
        XCTAssertEqual(vm.state.steps[1].retouch?.strokes.first?.kind, StrokeKind.color)

        vm.addRedEye(at: CGPoint(x: 0.3, y: 0.4), radius: 0.05)
        XCTAssertEqual(vm.state.steps.count, 3)
        XCTAssertEqual(vm.state.steps[2].kind, StepKind.redEye)
        XCTAssertEqual(vm.state.steps[2].retouch?.spots.count, 1)
        XCTAssertEqual(vm.state.steps[2].retouch?.spots.first?.x ?? 9, 0.3, accuracy: 1e-6)
        XCTAssertEqual(vm.state.steps[2].retouch?.spots.first?.y ?? 9, 0.4, accuracy: 1e-6)
    }

    func testEveryStepKindHasATitle() {
        let kinds: [StepKind] = [
            StepKind.adjust, StepKind.effect, StepKind.distort, StepKind.crop, StepKind.rotate90,
            StepKind.rotateFree, StepKind.flip, StepKind.resize, StepKind.border, StepKind.paint,
            StepKind.bake, StepKind.cutout, StepKind.background, StepKind.clone, StepKind.historyPaint,
            StepKind.warp, StepKind.redEye, StepKind.perspective, StepKind.scaleRotate
        ]
        for kind in kinds {
            XCTAssertFalse(EditorViewModel.stepTitle(EditStep(kind: kind)).isEmpty, "\(kind)")
        }
    }
}
