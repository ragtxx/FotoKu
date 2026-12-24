import XCTest
import CoreImage
import UIKit
@testable import FotoKu

// MARK: - Pembantu

private func solidColor(_ r: Double, _ g: Double, _ b: Double, width: Int = 100, height: Int = 80) -> CIImage {
    let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b))
    return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
}

/// Piksel pada koordinat Core Image (sumbu y ke atas).
private func pixelOf(_ image: CIImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
    var bytes = [UInt8](repeating: 0, count: 4)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let rect = CGRect(x: image.extent.minX + CGFloat(x), y: image.extent.minY + CGFloat(y), width: 1, height: 1)
    RenderEngine.shared.context.render(image, toBitmap: &bytes, rowBytes: 4, bounds: rect,
                                       format: CIFormat.RGBA8, colorSpace: space)
    return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]), Int(bytes[3]))
}

/// Coretan satu titik (noktah bulat, tepi tegas) atau garis lurus dua titik.
/// Koordinat dinormalisasi dengan y ke bawah; `size` = diameter, pecahan lebar.
private func makeStroke(_ kind: StrokeKind, x: Double, y: Double, size: Double,
                        toX: Double? = nil, toY: Double? = nil) -> StrokeSpec {
    var s = StrokeSpec()
    s.kind = kind
    s.size = size
    s.hardness = 1.0
    s.opacity = 1.0
    var points = [StrokePoint(x: x, y: y)]
    if let tx = toX, let ty = toY {
        points.append(StrokePoint(x: tx, y: ty))
    }
    s.points = points
    return s
}

private let testExtent = CGRect(x: 0, y: 0, width: 100, height: 80)

/// Seleksi: lingkaran berdiameter 30 px di kiri atas (pusat 25, 20 dari atas) pada kanvas 100 x 80.
private func topLeftSelection() -> SelectionSpec {
    var spec = SelectionSpec()
    spec.strokes = [makeStroke(StrokeKind.color, x: 0.25, y: 0.25, size: 0.3)]
    return spec
}

final class SelectionTests: XCTestCase {

    // MARK: Model

    func testSpecWithoutContentIsInactive() {
        XCTAssertFalse(SelectionSpec().hasContent)

        var onlyErase = SelectionSpec()
        onlyErase.strokes = [makeStroke(StrokeKind.eraser, x: 0.5, y: 0.5, size: 0.2)]
        XCTAssertFalse(onlyErase.hasContent)

        var withBase = SelectionSpec()
        withBase.baseMaskID = "mask-x.png"
        XCTAssertTrue(withBase.hasContent)

        XCTAssertTrue(topLeftSelection().hasContent)
    }

    func testEmptyStateIgnoresInactiveSelectionButNotActiveOne() {
        var state = EditState()
        state.selection = SelectionSpec()
        XCTAssertTrue(state.isEmpty)
        state.selection = topLeftSelection()
        XCTAssertFalse(state.isEmpty)
    }

    func testCodableRoundTripAndOldFilesWithoutSelection() throws {
        var state = EditState()
        state.selection = topLeftSelection()
        state.selection?.feather = 0.4
        state.selection?.invert = true
        let data = try JSONEncoder().encode(state)
        let back = try JSONDecoder().decode(EditState.self, from: data)
        XCTAssertEqual(back, state)

        let oldJSON = "{\"steps\":[],\"liveObjects\":[],\"livePaint\":[]}"
        let old = try JSONDecoder().decode(EditState.self, from: Data(oldJSON.utf8))
        XCTAssertNil(old.selection)
    }

    // MARK: Mask

    func testAddStrokeMakesInsideWhiteAndOutsideBlack() {
        guard let mask = SelectionRenderer.maskImage(for: topLeftSelection(), extent: testExtent, assets: nil) else {
            XCTFail("mask nil")
            return
        }
        XCTAssertEqual(mask.extent.width, 100, accuracy: 0.5)
        XCTAssertEqual(mask.extent.height, 80, accuracy: 0.5)
        // Kiri atas menurut layar = y besar pada koordinat Core Image.
        XCTAssertGreaterThan(pixelOf(mask, 25, 60).g, 240)
        XCTAssertLessThan(pixelOf(mask, 75, 20).g, 15)
        XCTAssertLessThan(pixelOf(mask, 25, 15).g, 15)
    }

    func testEraseStrokeRemovesPartOfSelection() {
        var spec = SelectionSpec()
        spec.strokes = [
            makeStroke(StrokeKind.color, x: 0.5, y: 0.5, size: 0.5),    // radius 25 px
            makeStroke(StrokeKind.eraser, x: 0.5, y: 0.5, size: 0.2)    // radius 10 px
        ]
        guard let mask = SelectionRenderer.maskImage(for: spec, extent: testExtent, assets: nil) else {
            XCTFail("mask nil")
            return
        }
        XCTAssertLessThan(pixelOf(mask, 50, 40).g, 15)       // pusat: terhapus
        XCTAssertGreaterThan(pixelOf(mask, 68, 40).g, 240)   // cincin: tetap terpilih
        XCTAssertLessThan(pixelOf(mask, 90, 40).g, 15)       // di luar: tidak terpilih
    }

    func testInvertFlipsMask() {
        var spec = topLeftSelection()
        spec.invert = true
        guard let mask = SelectionRenderer.maskImage(for: spec, extent: testExtent, assets: nil) else {
            XCTFail("mask nil")
            return
        }
        XCTAssertLessThan(pixelOf(mask, 25, 60).g, 15)
        XCTAssertGreaterThan(pixelOf(mask, 75, 20).g, 240)
    }

    func testFeatherSoftensEdge() {
        var hard = topLeftSelection()
        hard.feather = 0
        var soft = topLeftSelection()
        soft.feather = 1.0
        guard let hardMask = SelectionRenderer.maskImage(for: hard, extent: testExtent, assets: nil),
              let softMask = SelectionRenderer.maskImage(for: soft, extent: testExtent, assets: nil) else {
            XCTFail("mask nil")
            return
        }
        // 16 px di kanan pusat lingkaran (jari-jari 15): tepat di luar tepi.
        XCTAssertLessThan(pixelOf(hardMask, 41, 60).g, 15)
        XCTAssertGreaterThan(pixelOf(softMask, 41, 60).g, 20)
        // Bagian dalam tetap terpilih penuh.
        XCTAssertGreaterThan(pixelOf(softMask, 25, 60).g, 200)
    }

    func testBaseMaskAssetIsScaledToExtent() {
        let black = solidColor(0, 0, 0, width: 20, height: 16)
        let whiteLeft = solidColor(1, 1, 1, width: 10, height: 16)
        let base = whiteLeft.composited(over: black)
        let resolver: AssetResolver = { name in
            return name == "mask-test.png" ? base : nil
        }
        var spec = SelectionSpec()
        spec.baseMaskID = "mask-test.png"
        guard let mask = SelectionRenderer.maskImage(for: spec, extent: testExtent, assets: resolver) else {
            XCTFail("mask nil")
            return
        }
        XCTAssertEqual(mask.extent.width, 100, accuracy: 0.5)
        XCTAssertGreaterThan(pixelOf(mask, 20, 40).g, 240)
        XCTAssertLessThan(pixelOf(mask, 80, 40).g, 15)
    }

    func testMissingBaseMaskMeansNoSelection() {
        var spec = SelectionSpec()
        spec.baseMaskID = "mask-hilang.png"
        let resolver: AssetResolver = { _ in return nil }
        XCTAssertNil(SelectionRenderer.maskImage(for: spec, extent: testExtent, assets: resolver))
    }

    func testBigImageUsesCappedMaskButFullExtent() {
        let big = CGRect(x: 0, y: 0, width: 4000, height: 3000)
        let size = SelectionRenderer.maskSize(for: big)
        XCTAssertEqual(size.width, 2048)
        XCTAssertEqual(size.height, 1536)
        guard let mask = SelectionRenderer.maskImage(for: topLeftSelection(), extent: big, assets: nil) else {
            XCTFail("mask nil")
            return
        }
        XCTAssertEqual(mask.extent.width, 4000, accuracy: 0.5)
        XCTAssertEqual(mask.extent.height, 3000, accuracy: 0.5)
        // Pusat lingkaran: (25%, 25%) dari kiri atas.
        XCTAssertGreaterThan(pixelOf(mask, 1000, 2250).g, 240)
        XCTAssertLessThan(pixelOf(mask, 3000, 750).g, 15)
    }

    // MARK: Menerapkan efek hanya di area terpilih

    func testAdjustStepOnlyChangesSelectedArea() {
        let image = solidColor(0.5, 0.5, 0.5)
        var params = AdjustParams()
        params.brightness = 0.5
        var step = EditStep.adjusting(params)
        var spec = SelectionSpec()
        spec.strokes = [makeStroke(StrokeKind.color, x: 0.25, y: 0.5, size: 0.5)]   // jari-jari 25 px di kiri
        step.selection = spec

        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)
        XCTAssertEqual(out.extent.width, 100, accuracy: 0.5)
        XCTAssertEqual(out.extent.height, 80, accuracy: 0.5)

        let before = pixelOf(image, 85, 40)
        let outside = pixelOf(out, 85, 40)
        let inside = pixelOf(out, 25, 40)
        XCTAssertEqual(outside.r, before.r, accuracy: 3)
        XCTAssertGreaterThan(inside.r, before.r + 20)
    }

    func testSameStepWithoutSelectionChangesEverything() {
        let image = solidColor(0.5, 0.5, 0.5)
        var params = AdjustParams()
        params.brightness = 0.5
        let out = RenderEngine.shared.applyStep(EditStep.adjusting(params), to: image, assets: nil)
        let before = pixelOf(image, 85, 40)
        XCTAssertGreaterThan(pixelOf(out, 85, 40).r, before.r + 20)
        XCTAssertGreaterThan(pixelOf(out, 25, 40).r, before.r + 20)
    }

    func testEffectStepRespectsSelectionToo() {
        let image = solidColor(0.2, 0.5, 0.9)
        var step = EditStep.applyingEffect(EffectParams(id: "sepia", strength: 1.0))
        step.selection = topLeftSelection()
        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)
        let before = pixelOf(image, 75, 20)
        let outside = pixelOf(out, 75, 20)
        XCTAssertEqual(outside.r, before.r, accuracy: 3)
        XCTAssertEqual(outside.b, before.b, accuracy: 3)
        let inside = pixelOf(out, 25, 60)
        XCTAssertGreaterThan(abs(inside.b - before.b), 30)
    }

    func testInvertedSelectionAppliesToTheRest() {
        let image = solidColor(0.5, 0.5, 0.5)
        var params = AdjustParams()
        params.brightness = 0.5
        var step = EditStep.adjusting(params)
        var spec = topLeftSelection()
        spec.invert = true
        step.selection = spec
        let out = RenderEngine.shared.applyStep(step, to: image, assets: nil)
        let before = pixelOf(image, 25, 60)
        XCTAssertEqual(pixelOf(out, 25, 60).r, before.r, accuracy: 3)
        XCTAssertGreaterThan(pixelOf(out, 75, 20).r, before.r + 20)
    }

    // MARK: Aturan penempelan seleksi ke langkah

    func testMaskableStepsCarryTheActiveSelection() {
        var state = EditState()
        state.selection = topLeftSelection()
        let adjust = EditorViewModel.attachingSelection(to: EditStep.adjusting(AdjustParams()), state: state)
        XCTAssertNotNil(adjust.selection)
        let distort = EditorViewModel.attachingSelection(to: EditStep.distorting(DistortParams(kind: DistortKind.bulge)),
                                                         state: state)
        XCTAssertNotNil(distort.selection)
        let rotate = EditorViewModel.attachingSelection(to: EditStep.rotating90(1), state: state)
        XCTAssertNil(rotate.selection)
    }

    func testStepWithoutActiveSelectionStaysPlain() {
        let state = EditState()
        let step = EditorViewModel.attachingSelection(to: EditStep.adjusting(AdjustParams()), state: state)
        XCTAssertNil(step.selection)
        var inactive = EditState()
        inactive.selection = SelectionSpec()
        let step2 = EditorViewModel.attachingSelection(to: EditStep.adjusting(AdjustParams()), state: inactive)
        XCTAssertNil(step2.selection)
    }

    func testApplyingAdjustKeepsSelectionAndStoresCopyInStep() {
        var state = EditState()
        state.selection = topLeftSelection()
        let next = EditorViewModel.applying(EditStep.adjusting(AdjustParams()), to: state)
        XCTAssertNotNil(next.selection)
        XCTAssertEqual(next.steps.count, 1)
        XCTAssertEqual(next.steps.last?.selection, state.selection)
    }

    func testGeometricStepClearsSelectionAndBakesLiveItems() {
        var state = EditState()
        state.selection = topLeftSelection()
        state.livePaint = [makeStroke(StrokeKind.color, x: 0.5, y: 0.5, size: 0.1)]
        let next = EditorViewModel.applying(EditStep.rotating90(1), to: state)
        XCTAssertNil(next.selection)
        XCTAssertTrue(next.livePaint.isEmpty)
        XCTAssertEqual(next.steps.count, 2)
        XCTAssertEqual(next.steps.first?.kind, StepKind.paint)
        XCTAssertEqual(next.steps.last?.kind, StepKind.rotate90)
        XCTAssertNil(next.steps.last?.selection)
    }

    // MARK: Lapisan tampilan

    func testOverlayIsRedWhereSelectedAndClearElsewhere() {
        guard let image = SelectionRenderer.overlayImage(for: topLeftSelection(), size: CGSize(width: 100, height: 80),
                                                         assets: nil, context: RenderEngine.shared.context),
              let cg = image.cgImage else {
            XCTFail("overlay nil")
            return
        }
        XCTAssertEqual(cg.width, 100)
        XCTAssertEqual(cg.height, 80)

        var bytes = [UInt8](repeating: 0, count: 100 * 80 * 4)
        bytes.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: 100, height: 80, bitsPerComponent: 8,
                                      bytesPerRow: 400, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
                return
            }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: 100, height: 80))
        }
        // Baris 0 = atas. Kiri atas terpilih: (25, 20). Kanan bawah tidak: (75, 60).
        func rgba(_ x: Int, _ yFromTop: Int) -> (Int, Int, Int, Int) {
            let i = (yFromTop * 100 + x) * 4
            return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]), Int(bytes[i + 3]))
        }
        let selected = rgba(25, 20)
        let other = rgba(75, 60)
        XCTAssertGreaterThan(selected.3, 80)
        XCTAssertGreaterThan(selected.0, selected.1)
        XCTAssertGreaterThan(selected.0, selected.2)
        XCTAssertEqual(other.3, 0)
    }

    func testOverlayIsNilWithoutSelectionContent() {
        let image = SelectionRenderer.overlayImage(for: SelectionSpec(), size: CGSize(width: 100, height: 80),
                                                   assets: nil, context: RenderEngine.shared.context)
        XCTAssertNil(image)
    }
}
