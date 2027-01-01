import XCTest
import CoreImage
import UIKit
@testable import FotoKu

// MARK: - Pembantu

private func ctSolid(_ r: Double, _ g: Double, _ b: Double, a: Double = 1.0,
                     width: Int = 20, height: Int = 20) -> CIImage {
    let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b), alpha: CGFloat(a))
    return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
}

/// Piksel pada koordinat gambar (y ke bawah), nilai sRGB 0...255.
private func ctPixel(_ image: CIImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
    var bytes = [UInt8](repeating: 0, count: 4)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let e = image.extent
    let rect = CGRect(x: e.minX + CGFloat(x), y: e.maxY - CGFloat(y + 1), width: 1, height: 1)
    RenderEngine.shared.context.render(image, toBitmap: &bytes, rowBytes: 4, bounds: rect,
                                       format: CIFormat.RGBA8, colorSpace: space)
    return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]), Int(bytes[3]))
}

private func ctPoints(_ pairs: [(Double, Double)]) -> [CurvePoint] {
    var out: [CurvePoint] = []
    for pair in pairs {
        out.append(CurvePoint(x: pair.0, y: pair.1))
    }
    return out
}

/// Kurva yang mengangkat nada sedang: 0,5 menjadi 0,75.
private let ctLift: [CurvePoint] = ctPoints([(0, 0), (0.5, 0.75), (1, 1)])
/// Kurva yang menggelapkan nada sedang: 0,5 menjadi 0,2.
private let ctDarken: [CurvePoint] = ctPoints([(0, 0), (0.5, 0.2), (1, 1)])

final class ColorToolsTests: XCTestCase {

    // MARK: Model

    func testNewStepsSurviveJSONRoundTrip() throws {
        var curves = CurvesParams()
        curves.master = ctLift
        curves.blue = ctDarken
        var rgb = RGBAdjustParams()
        rgb.red = 0.4
        rgb.blue = -0.3
        var tone = ToneColorParams()
        tone.highlightAmount = 0.6
        tone.midtoneAmount = 0.2
        tone.midtoneColor = RGBAColor(r: 0.1, g: 0.2, b: 0.3)
        var frame = FrameParams()
        frame.thickness = 0.1
        frame.cornerRadius = 0.2
        frame.color = RGBAColor(r: 0.9, g: 0.1, b: 0.1)
        let steps: [EditStep] = [
            EditStep.applyingCurves(curves), EditStep.adjustingRGB(rgb),
            EditStep.toning(tone), EditStep.framing(frame)
        ]
        for step in steps {
            let data = try JSONEncoder().encode(step)
            let back = try JSONDecoder().decode(EditStep.self, from: data)
            XCTAssertEqual(back, step, "\(step.kind)")
        }
        let data = try JSONEncoder().encode(steps[0])
        let back = try JSONDecoder().decode(EditStep.self, from: data)
        XCTAssertEqual(back.curves?.master.count, 3)
        XCTAssertNil(back.frame)
    }

    func testOldStepsWithoutColorToolFieldsStillDecode() throws {
        let step = EditStep.adjusting(AdjustParams())
        let data = try JSONEncoder().encode(step)
        let back = try JSONDecoder().decode(EditStep.self, from: data)
        XCTAssertNil(back.curves)
        XCTAssertNil(back.rgbAdjust)
        XCTAssertNil(back.toneColor)
        XCTAssertNil(back.frame)
        XCTAssertEqual(back, step)
    }

    func testMaskableAndGeometricFlags() {
        let colorSteps: [EditStep] = [
            EditStep.applyingCurves(CurvesParams()), EditStep.adjustingRGB(RGBAdjustParams()),
            EditStep.toning(ToneColorParams())
        ]
        for step in colorSteps {
            XCTAssertTrue(step.isMaskable, "\(step.kind)")
            XCTAssertFalse(step.isGeometric, "\(step.kind)")
        }
        let frame = EditStep.framing(FrameParams())
        XCTAssertFalse(frame.isMaskable)
        XCTAssertFalse(frame.isGeometric)
    }

    func testIdentityDetection() {
        XCTAssertTrue(CurvesParams().isIdentity)
        var c = CurvesParams()
        c.green = ctLift
        XCTAssertFalse(c.isIdentity)
        XCTAssertTrue(RGBAdjustParams().isIdentity)
        var r = RGBAdjustParams()
        r.green = 0.2
        XCTAssertFalse(r.isIdentity)
        XCTAssertTrue(ToneColorParams().isIdentity)
        var t = ToneColorParams()
        t.midtoneAmount = 0.3
        XCTAssertFalse(t.isIdentity)
        var f = FrameParams()
        XCTAssertFalse(f.isIdentity)
        f.thickness = 0
        XCTAssertTrue(f.isIdentity)
        f.cornerRadius = 0.1
        XCTAssertFalse(f.isIdentity)
    }

    func testPresetsAreSortedAndSpanTheWholeRange() {
        for preset in CurvePreset.allCases {
            let pts = preset.points
            XCTAssertEqual(pts.count, 5, preset.title)
            XCTAssertEqual(pts.first?.x ?? 9, 0, accuracy: 1e-9)
            XCTAssertEqual(pts.last?.x ?? 9, 1, accuracy: 1e-9)
            for i in 0..<pts.count {
                XCTAssertGreaterThanOrEqual(pts[i].y, 0)
                XCTAssertLessThanOrEqual(pts[i].y, 1)
                if i > 0 {
                    XCTAssertGreaterThan(pts[i].x, pts[i - 1].x)
                }
            }
        }
        XCTAssertTrue(CurvesParams.isStraight(CurvePreset.straight.points))
        XCTAssertFalse(CurvesParams.isStraight(CurvePreset.contrast.points))
    }

    // MARK: Matematika kurva

    func testCurveTableOfStraightLineIsIdentity() {
        let table = ColorPipeline.curveTable(CurvesParams.straight, count: 256)
        XCTAssertEqual(table.count, 256)
        for i in 0..<256 {
            XCTAssertEqual(table[i], Double(i) / 255.0, accuracy: 1e-6, "i=\(i)")
        }
    }

    func testCurveTableFollowsControlPoints() {
        let table = ColorPipeline.curveTable(ctLift, count: 256)
        XCTAssertEqual(table[0], 0, accuracy: 1e-9)
        XCTAssertEqual(table[255], 1, accuracy: 1e-9)
        XCTAssertEqual(table[128], 0.75, accuracy: 0.02)
        for i in 1..<256 {
            XCTAssertGreaterThanOrEqual(table[i], table[i - 1] - 1e-9, "i=\(i)")
        }
    }

    func testCurveTableNeverOvershootsControlPoints() {
        let pts = ctPoints([(0, 0), (0.3, 0.9), (0.6, 0.1), (1, 1)])
        let table = ColorPipeline.curveTable(pts, count: 256)
        for k in 0..<256 {
            let x = Double(k) / 255.0
            XCTAssertGreaterThanOrEqual(table[k], 0)
            XCTAssertLessThanOrEqual(table[k], 1)
            if x <= 0.6 {
                XCTAssertLessThanOrEqual(table[k], 0.9 + 1e-6, "x=\(x)")
            }
            if x >= 0.3 && x <= 0.6 {
                XCTAssertGreaterThanOrEqual(table[k], 0.1 - 1e-6, "x=\(x)")
            }
        }
    }

    func testNormalizedPointsFixesOrderRangeDuplicatesAndEnds() {
        let messy = ctPoints([(0.8, 0.7), (0.2, 0.4), (0.2001, 0.9), (1.5, 2)])
        let fixed = ColorPipeline.normalizedPoints(messy)
        XCTAssertEqual(fixed.count, 4)
        XCTAssertEqual(fixed[0].x, 0, accuracy: 1e-9)
        XCTAssertEqual(fixed[0].y, 0.4, accuracy: 1e-9)
        XCTAssertEqual(fixed[1].x, 0.2, accuracy: 1e-9)
        XCTAssertEqual(fixed[2].x, 0.8, accuracy: 1e-9)
        XCTAssertEqual(fixed[3].x, 1, accuracy: 1e-9)
        XCTAssertEqual(fixed[3].y, 1, accuracy: 1e-9)

        let empty = ColorPipeline.normalizedPoints([])
        XCTAssertEqual(empty.count, 2)
        XCTAssertEqual(empty[1].y, 1, accuracy: 1e-9)
    }

    func testCombinedTableAppliesTheMasterCurveFirst() {
        var p = CurvesParams()
        p.master = ctLift
        p.blue = ctDarken
        let table = ColorPipeline.combinedTable(p, count: 256)
        XCTAssertEqual(table.count, 256 * 3)
        let red = Double(table[128 * 3])
        let green = Double(table[128 * 3 + 1])
        let blue = Double(table[128 * 3 + 2])
        XCTAssertEqual(red, 0.75, accuracy: 0.03)
        XCTAssertEqual(green, 0.75, accuracy: 0.03)
        XCTAssertLessThan(blue, red - 0.05)
    }

    // MARK: Kurva pada gambar

    func testCurvesIdentityReturnsTheSameImage() {
        let src = ctSolid(0.5, 0.5, 0.5)
        XCTAssertEqual(ColorPipeline.curves(CurvesParams(), src).extent, src.extent)
    }

    func testMasterCurveLiftsMidGray() {
        let src = ctSolid(0.5, 0.5, 0.5)
        var p = CurvesParams()
        p.master = ctLift
        let out = ColorPipeline.curves(p, src)
        let before = ctPixel(src, 5, 5)
        let after = ctPixel(out, 5, 5)
        XCTAssertGreaterThan(after.r, before.r + 40)
        XCTAssertLessThan(after.r, 250)
        XCTAssertEqual(after.g, after.r, accuracy: 3)
        XCTAssertEqual(after.b, after.r, accuracy: 3)
        XCTAssertEqual(after.a, 255)
    }

    func testDarkeningCurveMakesMidGrayDarker() {
        let src = ctSolid(0.5, 0.5, 0.5)
        var p = CurvesParams()
        p.master = ctDarken
        let out = ColorPipeline.curves(p, src)
        XCTAssertLessThan(ctPixel(out, 5, 5).r, ctPixel(src, 5, 5).r - 40)
    }

    func testChannelCurveOnlyAffectsThatChannel() {
        let src = ctSolid(0.5, 0.5, 0.5)
        var p = CurvesParams()
        p.red = ctLift
        let out = ColorPipeline.curves(p, src)
        let before = ctPixel(src, 5, 5)
        let after = ctPixel(out, 5, 5)
        XCTAssertGreaterThan(after.r, before.r + 40)
        XCTAssertEqual(after.g, before.g, accuracy: 3)
        XCTAssertEqual(after.b, before.b, accuracy: 3)
    }

    func testInvertingCurveFlipsBlackAndWhite() {
        var p = CurvesParams()
        p.master = ctPoints([(0, 1), (1, 0)])
        let white = ColorPipeline.curves(p, ctSolid(1, 1, 1))
        let black = ColorPipeline.curves(p, ctSolid(0, 0, 0))
        XCTAssertLessThan(ctPixel(white, 5, 5).r, 8)
        XCTAssertGreaterThan(ctPixel(black, 5, 5).r, 247)
    }

    func testCurvesKeepTransparency() {
        var p = CurvesParams()
        p.master = ctLift
        let clear = ColorPipeline.curves(p, ctSolid(0.5, 0.5, 0.5, a: 0.0))
        XCTAssertEqual(ctPixel(clear, 5, 5).a, 0)
        let half = ColorPipeline.curves(p, ctSolid(0.5, 0.5, 0.5, a: 0.5))
        XCTAssertEqual(ctPixel(half, 5, 5).a, 128, accuracy: 4)
    }

    // MARK: Penyesuaian RGB

    func testRGBAdjustIdentityReturnsTheSameImage() {
        let src = ctSolid(0.4, 0.5, 0.6)
        XCTAssertEqual(ColorPipeline.rgbAdjust(RGBAdjustParams(), src).extent, src.extent)
    }

    func testRGBAdjustRaisesAndLowersChannels() {
        let src = ctSolid(0.5, 0.5, 0.5)
        let before = ctPixel(src, 5, 5)

        var up = RGBAdjustParams()
        up.red = 1
        let redder = ctPixel(ColorPipeline.rgbAdjust(up, src), 5, 5)
        XCTAssertGreaterThan(redder.r, before.r + 20)
        XCTAssertEqual(redder.g, before.g, accuracy: 3)
        XCTAssertEqual(redder.b, before.b, accuracy: 3)

        var down = RGBAdjustParams()
        down.blue = -1
        let yellower = ctPixel(ColorPipeline.rgbAdjust(down, src), 5, 5)
        XCTAssertLessThan(yellower.b, before.b - 20)
        XCTAssertEqual(yellower.r, before.r, accuracy: 3)
    }

    // MARK: Warna sorotan dan midtone

    func testToneColorIdentityReturnsTheSameImage() {
        let src = ctSolid(0.5, 0.5, 0.5)
        XCTAssertEqual(ColorPipeline.toneColor(ToneColorParams(), src).extent, src.extent)
    }

    func testHighlightColorTintsBrightAreasOnly() {
        var p = ToneColorParams()
        p.highlightColor = RGBAColor(r: 0, g: 0, b: 1)
        p.highlightAmount = 1

        let bright = ctSolid(0.75, 0.75, 0.75)
        let tintedBright = ctPixel(ColorPipeline.toneColor(p, bright), 5, 5)
        XCTAssertGreaterThan(tintedBright.b - tintedBright.r, 15)

        let dark = ctSolid(0.15, 0.15, 0.15)
        let before = ctPixel(dark, 5, 5)
        let tintedDark = ctPixel(ColorPipeline.toneColor(p, dark), 5, 5)
        XCTAssertEqual(tintedDark.r, before.r, accuracy: 3)
        XCTAssertEqual(tintedDark.b, before.b, accuracy: 3)
    }

    func testMidtoneColorTintsMidGrayButNotBlackOrWhite() {
        var p = ToneColorParams()
        p.midtoneColor = RGBAColor(r: 1, g: 0, b: 0)
        p.midtoneAmount = 1

        let mid = ColorPipeline.toneColor(p, ctSolid(0.5, 0.5, 0.5))
        let tinted = ctPixel(mid, 5, 5)
        XCTAssertGreaterThan(tinted.r - tinted.b, 60)

        let white = ctPixel(ColorPipeline.toneColor(p, ctSolid(1, 1, 1)), 5, 5)
        XCTAssertGreaterThan(white.g, 250)
        XCTAssertGreaterThan(white.b, 250)
        let black = ctPixel(ColorPipeline.toneColor(p, ctSolid(0, 0, 0)), 5, 5)
        XCTAssertLessThan(black.r, 5)
    }

    func testToneColorKeepsTransparency() {
        var p = ToneColorParams()
        p.highlightAmount = 1
        p.midtoneAmount = 1
        let out = ColorPipeline.toneColor(p, ctSolid(0.9, 0.9, 0.9, a: 0.0))
        XCTAssertEqual(ctPixel(out, 5, 5).a, 0)
    }

    func testToneWeightsFollowBrightness() {
        // Bobot dibaca dari peta kecerahan: sorotan mulai naik setelah 0,5; midtone berpuncak di 0,5.
        // Angka yang terbaca sudah dikodekan ke sRGB, jadi setengah bobot terbaca sekitar 188, bukan 128.
        let levels: [Double] = [0.0, 0.25, 0.5, 0.75, 1.0]
        var highlight: [Int] = []
        var midtone: [Int] = []
        for level in levels {
            let luma = ColorPipeline.luminanceMap(of: ctSolid(level, level, level))
            highlight.append(ctPixel(ColorPipeline.highlightWeight(luma), 5, 5).r)
            midtone.append(ctPixel(ColorPipeline.midtoneWeight(luma), 5, 5).r)
        }
        XCTAssertLessThan(highlight[0], 12)
        XCTAssertLessThan(highlight[1], 12)
        XCTAssertLessThan(highlight[2], 12)
        XCTAssertGreaterThan(highlight[3], highlight[2] + 60)
        XCTAssertGreaterThan(highlight[4], 240)
        XCTAssertLessThan(midtone[0], 12)
        XCTAssertLessThan(midtone[4], 12)
        XCTAssertGreaterThan(midtone[2], 240)
        XCTAssertGreaterThan(midtone[2], midtone[1] + 30)
        XCTAssertGreaterThan(midtone[2], midtone[3] + 30)
    }

    // MARK: Bingkai dan sudut membulat

    func testFrameIdentityReturnsTheSameImage() {
        let src = ctSolid(1, 1, 1, width: 100, height: 100)
        var f = FrameParams()
        f.thickness = 0
        XCTAssertEqual(FramePipeline.apply(f, to: src).extent, src.extent)
    }

    func testFrameThicknessPaintsInsideEdges() {
        let src = ctSolid(1, 1, 1, width: 100, height: 100)
        var f = FrameParams()
        f.thickness = 0.1
        f.color = RGBAColor(r: 1, g: 0, b: 0)
        let out = FramePipeline.apply(f, to: src)
        XCTAssertEqual(out.extent, src.extent)
        for spot in [(3, 50), (50, 3), (96, 50), (50, 96), (8, 8)] {
            let px = ctPixel(out, spot.0, spot.1)
            XCTAssertGreaterThan(px.r, 200, "\(spot)")
            XCTAssertLessThan(px.g, 60, "\(spot)")
        }
        for spot in [(50, 50), (12, 12), (87, 87)] {
            let px = ctPixel(out, spot.0, spot.1)
            XCTAssertGreaterThan(px.g, 200, "\(spot)")
        }
    }

    func testFrameRoundedCornersMakeCornersTransparent() {
        let src = ctSolid(1, 1, 1, width: 100, height: 100)
        var f = FrameParams()
        f.thickness = 0
        f.cornerRadius = 0.3
        let out = FramePipeline.apply(f, to: src)
        XCTAssertEqual(out.extent, src.extent)
        XCTAssertEqual(ctPixel(out, 1, 1).a, 0)
        XCTAssertEqual(ctPixel(out, 98, 1).a, 0)
        XCTAssertEqual(ctPixel(out, 1, 98).a, 0)
        XCTAssertEqual(ctPixel(out, 98, 98).a, 0)
        XCTAssertGreaterThan(ctPixel(out, 50, 50).a, 240)
        XCTAssertGreaterThan(ctPixel(out, 50, 1).a, 240)
        XCTAssertGreaterThan(ctPixel(out, 1, 50).a, 240)
        XCTAssertGreaterThan(ctPixel(out, 12, 12).a, 240)
    }

    func testFrameWithBorderAndRadiusKeepsTheRingWidth() {
        let src = ctSolid(1, 1, 1, width: 100, height: 100)
        var f = FrameParams()
        f.thickness = 0.1
        f.cornerRadius = 0.3
        f.color = RGBAColor(r: 1, g: 0, b: 0)
        let out = FramePipeline.apply(f, to: src)
        XCTAssertEqual(ctPixel(out, 7, 7).a, 0)
        // Cincin berwarna mengikuti lengkung sudut.
        for spot in [(30, 3), (12, 12), (3, 30)] {
            let px = ctPixel(out, spot.0, spot.1)
            XCTAssertGreaterThan(px.a, 240, "\(spot)")
            XCTAssertGreaterThan(px.r, 200, "\(spot)")
            XCTAssertLessThan(px.g, 60, "\(spot)")
        }
        // Di dalam cincin fotonya kelihatan.
        for spot in [(50, 50), (50, 15), (18, 18)] {
            let px = ctPixel(out, spot.0, spot.1)
            XCTAssertGreaterThan(px.g, 200, "\(spot)")
            XCTAssertGreaterThan(px.a, 240, "\(spot)")
        }
    }

    func testFrameNeverChangesTheSize() {
        let src = ctSolid(0.3, 0.6, 0.9, width: 120, height: 80)
        let settings: [(Double, Double)] = [(0.04, 0), (0, 0.2), (0.15, 0.4), (0.3, 0.5)]
        for s in settings {
            var f = FrameParams()
            f.thickness = s.0
            f.cornerRadius = s.1
            let out = FramePipeline.apply(f, to: src)
            XCTAssertEqual(out.extent, src.extent, "\(s)")
        }
    }

    func testDrawnFallbackMatchesTheRoundedShape() {
        let white = CIColor(red: 1, green: 1, blue: 1, alpha: 1)
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        guard let drawn = FramePipeline.drawnRoundedRect(rect, radius: 30, color: white),
              let main = FramePipeline.roundedRect(rect, radius: 30, color: white) else {
            XCTFail("bentuk tidak terbuat")
            return
        }
        for image in [drawn, main] {
            XCTAssertEqual(ctPixel(image, 1, 1).a, 0)
            XCTAssertGreaterThan(ctPixel(image, 50, 50).a, 240)
            XCTAssertGreaterThan(ctPixel(image, 50, 1).a, 240)
        }
    }

    // MARK: Mesin render dan seleksi

    func testRenderEngineRunsTheNewSteps() {
        let base = ctSolid(0.5, 0.5, 0.5, width: 100, height: 100)
        let before = ctPixel(base, 50, 50)

        var curves = CurvesParams()
        curves.master = ctLift
        var state = EditState()
        state.steps = [EditStep.applyingCurves(curves)]
        let lifted = RenderEngine.shared.render(base: base, state: state, pending: nil, assets: nil)
        XCTAssertGreaterThan(ctPixel(lifted, 50, 50).r, before.r + 40)

        var rgb = RGBAdjustParams()
        rgb.green = 1
        let greener = RenderEngine.shared.render(base: base, state: EditState(),
                                                 pending: EditStep.adjustingRGB(rgb), assets: nil)
        XCTAssertGreaterThan(ctPixel(greener, 50, 50).g, before.g + 20)

        var tone = ToneColorParams()
        tone.midtoneColor = RGBAColor(r: 1, g: 0, b: 0)
        tone.midtoneAmount = 1
        let toned = RenderEngine.shared.render(base: base, state: EditState(),
                                               pending: EditStep.toning(tone), assets: nil)
        XCTAssertGreaterThan(ctPixel(toned, 50, 50).r - ctPixel(toned, 50, 50).b, 60)

        var frame = FrameParams()
        frame.thickness = 0
        frame.cornerRadius = 0.3
        let rounded = RenderEngine.shared.render(base: base, state: EditState(),
                                                 pending: EditStep.framing(frame), assets: nil)
        XCTAssertEqual(ctPixel(rounded, 1, 1).a, 0)
        XCTAssertEqual(rounded.extent, base.extent)
    }

    func testOnlyColorStepsTakeTheActiveSelection() {
        var stroke = StrokeSpec()
        stroke.points = [StrokePoint(x: 0.5, y: 0.5, p: 1.0)]
        var sel = SelectionSpec()
        sel.strokes = [stroke]
        var state = EditState()
        state.selection = sel

        let colorSteps: [EditStep] = [
            EditStep.applyingCurves(CurvesParams()), EditStep.adjustingRGB(RGBAdjustParams()),
            EditStep.toning(ToneColorParams())
        ]
        for step in colorSteps {
            let attached = EditorViewModel.attachingSelection(to: step, state: state)
            XCTAssertNotNil(attached.selection, "\(step.kind)")
        }
        let framed = EditorViewModel.attachingSelection(to: EditStep.framing(FrameParams()), state: state)
        XCTAssertNil(framed.selection)
    }

    // MARK: Editor kurva

    func testCurveEditorScreenMappingRoundTrips() {
        let size = CGSize(width: 200, height: 200)
        let p = CurvePoint(x: 0.25, y: 0.75)
        let screen = CurveEditorMath.screenPoint(p, size: size)
        XCTAssertEqual(screen.x, 50, accuracy: 1e-6)
        XCTAssertEqual(screen.y, 50, accuracy: 1e-6)
        let back = CurveEditorMath.curvePoint(at: screen, size: size)
        XCTAssertEqual(back.x, 0.25, accuracy: 1e-9)
        XCTAssertEqual(back.y, 0.75, accuracy: 1e-9)
        let outside = CurveEditorMath.curvePoint(at: CGPoint(x: -30, y: 400), size: size)
        XCTAssertEqual(outside.x, 0, accuracy: 1e-9)
        XCTAssertEqual(outside.y, 0, accuracy: 1e-9)
    }

    func testCurveEditorPicksTheNearestPointWithinReach() {
        let size = CGSize(width: 200, height: 200)
        let pts = CurvesParams.straight
        XCTAssertEqual(CurveEditorMath.nearestIndex(pts, to: CGPoint(x: 104, y: 98), size: size, radius: 30), 2)
        XCTAssertEqual(CurveEditorMath.nearestIndex(pts, to: CGPoint(x: 2, y: 198), size: size, radius: 30), 0)
        XCTAssertNil(CurveEditorMath.nearestIndex(pts, to: CGPoint(x: 120, y: 190), size: size, radius: 20))
    }

    func testCurveEditorMovesPointsWithinTheirLimits() {
        let size = CGSize(width: 200, height: 200)
        let pts = CurvesParams.straight

        let up = CurveEditorMath.moved(pts, index: 2, to: CGPoint(x: 100, y: 40), size: size)
        XCTAssertEqual(up[2].x, 0.5, accuracy: 1e-9)
        XCTAssertEqual(up[2].y, 0.8, accuracy: 1e-9)

        // Titik dalam tidak boleh melewati tetangganya.
        let left = CurveEditorMath.moved(pts, index: 2, to: CGPoint(x: 10, y: 100), size: size)
        XCTAssertEqual(left[2].x, 0.29, accuracy: 1e-9)
        let right = CurveEditorMath.moved(pts, index: 2, to: CGPoint(x: 199, y: 100), size: size)
        XCTAssertEqual(right[2].x, 0.71, accuracy: 1e-9)

        // Titik ujung hanya naik-turun.
        let start = CurveEditorMath.moved(pts, index: 0, to: CGPoint(x: 150, y: 20), size: size)
        XCTAssertEqual(start[0].x, 0, accuracy: 1e-9)
        XCTAssertEqual(start[0].y, 0.9, accuracy: 1e-9)
        let end = CurveEditorMath.moved(pts, index: 4, to: CGPoint(x: 0, y: -50), size: size)
        XCTAssertEqual(end[4].x, 1, accuracy: 1e-9)
        XCTAssertEqual(end[4].y, 1, accuracy: 1e-9)

        // Indeks di luar jangkauan tidak mengubah apa pun.
        XCTAssertEqual(CurveEditorMath.moved(pts, index: 9, to: CGPoint(x: 1, y: 1), size: size), pts)
    }
}
