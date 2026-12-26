import XCTest
import CoreImage
import CoreVideo
import UIKit
@testable import FotoKu

// MARK: - Pembantu

private func cutSolid(_ r: Double, _ g: Double, _ b: Double, width: Int = 100, height: Int = 80) -> CIImage {
    let color = CIColor(red: CGFloat(r), green: CGFloat(g), blue: CGFloat(b))
    return CIImage(color: color).cropped(to: CGRect(x: 0, y: 0, width: width, height: height))
}

/// Piksel pada koordinat Core Image (sumbu y ke atas).
private func cutPixel(_ image: CIImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int, a: Int) {
    var bytes = [UInt8](repeating: 0, count: 4)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let rect = CGRect(x: image.extent.minX + CGFloat(x), y: image.extent.minY + CGFloat(y), width: 1, height: 1)
    RenderEngine.shared.context.render(image, toBitmap: &bytes, rowBytes: 4, bounds: rect,
                                       format: CIFormat.RGBA8, colorSpace: space)
    return (Int(bytes[0]), Int(bytes[1]), Int(bytes[2]), Int(bytes[3]))
}

private func cutStroke(_ kind: StrokeKind, x: Double, y: Double, size: Double) -> StrokeSpec {
    var s = StrokeSpec()
    s.kind = kind
    s.size = size
    s.hardness = 1.0
    s.opacity = 1.0
    s.points = [StrokePoint(x: x, y: y)]
    return s
}

/// Lingkaran berdiameter 30 px di kiri atas (pusat 25, 20 dari atas) pada kanvas 100 x 80.
private func cutSelection() -> SelectionSpec {
    var spec = SelectionSpec()
    spec.strokes = [cutStroke(StrokeKind.color, x: 0.25, y: 0.25, size: 0.3)]
    return spec
}

private func makeBuffer(_ format: OSType, _ width: Int, _ height: Int) -> CVPixelBuffer? {
    var buffer: CVPixelBuffer?
    let status = CVPixelBufferCreate(kCFAllocatorDefault, width, height, format, nil, &buffer)
    return status == kCVReturnSuccess ? buffer : nil
}

private func tempFolder() -> URL {
    return FileManager.default.temporaryDirectory.appendingPathComponent("fk-test-" + UUID().uuidString,
                                                                         isDirectory: true)
}

final class CutoutTests: XCTestCase {

    // MARK: MaskCodec

    func testFloatBufferConvertsToBytes() {
        guard let buffer = makeBuffer(kCVPixelFormatType_OneComponent32Float, 2, 2) else {
            XCTFail("buffer")
            return
        }
        CVPixelBufferLockBaseAddress(buffer, [])
        let base = CVPixelBufferGetBaseAddress(buffer)!
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let values: [[Float]] = [[0.0, 0.5], [1.0, 2.0]]   // 2.0 dipotong ke 1
        for y in 0..<2 {
            let row = base.advanced(by: y * stride).assumingMemoryBound(to: Float.self)
            for x in 0..<2 {
                row[x] = values[y][x]
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        guard let mask = MaskCodec.grayMask(from: buffer) else {
            XCTFail("mask")
            return
        }
        XCTAssertEqual(mask.width, 2)
        XCTAssertEqual(mask.height, 2)
        XCTAssertEqual(mask.bytes, [0, 128, 255, 255])
    }

    func testByteBufferConvertsToBytes() {
        guard let buffer = makeBuffer(kCVPixelFormatType_OneComponent8, 3, 2) else {
            XCTFail("buffer")
            return
        }
        CVPixelBufferLockBaseAddress(buffer, [])
        let base = CVPixelBufferGetBaseAddress(buffer)!
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        let values: [[UInt8]] = [[0, 100, 255], [7, 8, 9]]
        for y in 0..<2 {
            let row = base.advanced(by: y * stride).assumingMemoryBound(to: UInt8.self)
            for x in 0..<3 {
                row[x] = values[y][x]
            }
        }
        CVPixelBufferUnlockBaseAddress(buffer, [])

        guard let mask = MaskCodec.grayMask(from: buffer) else {
            XCTFail("mask")
            return
        }
        XCTAssertEqual(mask.bytes, [0, 100, 255, 7, 8, 9])
    }

    func testResizeKeepsCornerValues() {
        let small = GrayMask(bytes: [255, 0, 0, 255], width: 2, height: 2)
        guard let big = MaskCodec.resized(small, width: 8, height: 8) else {
            XCTFail("resize")
            return
        }
        XCTAssertEqual(big.width, 8)
        XCTAssertEqual(big.height, 8)
        XCTAssertGreaterThan(Int(big.bytes[0]), 240)          // kiri atas
        XCTAssertLessThan(Int(big.bytes[7]), 15)              // kanan atas
        XCTAssertLessThan(Int(big.bytes[56]), 15)             // kiri bawah
        XCTAssertGreaterThan(Int(big.bytes[63]), 240)         // kanan bawah
    }

    func testResizeToDifferentAspectKeepsHalves() {
        var bytes = [UInt8](repeating: 0, count: 8 * 8)
        for y in 0..<8 {
            for x in 0..<4 {
                bytes[y * 8 + x] = 255
            }
        }
        let source = GrayMask(bytes: bytes, width: 8, height: 8)
        guard let result = MaskCodec.resized(source, width: 16, height: 4) else {
            XCTFail("resize")
            return
        }
        XCTAssertEqual(result.width, 16)
        XCTAssertEqual(result.height, 4)
        XCTAssertEqual(result.bytes.count, 64)
        XCTAssertGreaterThan(Int(result.bytes[1 * 16 + 2]), 240)
        XCTAssertLessThan(Int(result.bytes[1 * 16 + 13]), 15)
        XCTAssertNil(MaskCodec.resized(source, width: 0, height: 4))
    }

    func testUnionTakesMaximumAndNeedsSameSize() {
        let a = GrayMask(bytes: [0, 100, 200, 50], width: 2, height: 2)
        let b = GrayMask(bytes: [10, 90, 255, 0], width: 2, height: 2)
        XCTAssertEqual(MaskCodec.union(a, b)?.bytes, [10, 100, 255, 50])
        let other = GrayMask(bytes: [1, 2, 3], width: 3, height: 1)
        XCTAssertNil(MaskCodec.union(a, other))
    }

    func testInvertedFlipsValues() {
        let m = GrayMask(bytes: [0, 255, 100], width: 3, height: 1)
        XCTAssertEqual(MaskCodec.inverted(m).bytes, [255, 0, 155])
    }

    func testCoverageAndHasSubject() {
        let half = GrayMask(bytes: [255, 0, 200, 100], width: 2, height: 2)
        XCTAssertEqual(MaskCodec.coverage(of: half), 0.5, accuracy: 0.001)
        XCTAssertTrue(MaskCodec.hasSubject(half))
        let empty = GrayMask(bytes: [0, 0, 0, 0], width: 2, height: 2)
        XCTAssertFalse(MaskCodec.hasSubject(empty))
    }

    func testPNGRoundTripThroughProjectAssetKeepsValues() throws {
        var bytes = [UInt8](repeating: 0, count: 16 * 8)
        for y in 0..<8 {
            for x in 0..<16 {
                bytes[y * 16 + x] = x < 5 ? 0 : (x < 11 ? 128 : 255)
            }
        }
        let mask = GrayMask(bytes: bytes, width: 16, height: 8)
        guard let png = MaskCodec.pngData(from: mask) else {
            XCTFail("png")
            return
        }
        let dir = tempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = ProjectStore(root: dir)
        let id = UUID()
        try store.saveAsset(png, named: "mask-t.png", for: id)

        var spec = SelectionSpec()
        spec.baseMaskID = "mask-t.png"
        guard let flat = SelectionRenderer.flattenedMask(spec, width: 16, height: 8,
                                                         assets: store.assetResolver(for: id)) else {
            XCTFail("flatten")
            return
        }
        XCTAssertEqual(Int(flat.bytes[2]), 0, accuracy: 6)
        XCTAssertEqual(Int(flat.bytes[8]), 128, accuracy: 6)
        XCTAssertEqual(Int(flat.bytes[14]), 255, accuracy: 6)
        // Baris bawah sama dengan baris atas (kolom).
        XCTAssertEqual(Int(flat.bytes[7 * 16 + 8]), 128, accuracy: 6)
    }

    func testOpaqueBoundsFindsTheVisibleRectangle() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 50), format: format)
        let image = renderer.image { _ in
            UIColor.red.setFill()
            UIBezierPath(rect: CGRect(x: 20, y: 10, width: 20, height: 10)).fill()
        }
        guard let cg = image.cgImage, let box = MaskCodec.opaqueBounds(of: cg) else {
            XCTFail("bounds")
            return
        }
        XCTAssertEqual(Double(box.minX), 0.2, accuracy: 0.03)
        XCTAssertEqual(Double(box.minY), 0.2, accuracy: 0.03)
        XCTAssertEqual(Double(box.width), 0.2, accuracy: 0.03)
        XCTAssertEqual(Double(box.height), 0.2, accuracy: 0.03)
    }

    func testOpaqueBoundsOfFullyTransparentImageIsNil() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 20, height: 20), format: format)
        let image = renderer.image { _ in }
        guard let cg = image.cgImage else {
            XCTFail("cg")
            return
        }
        XCTAssertNil(MaskCodec.opaqueBounds(of: cg))
    }

    // MARK: Tongkat ajaib

    private func twoColorBytes(width: Int, height: Int, leftWidth: Int) -> [UInt8] {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                if x < leftWidth {
                    bytes[i] = 255; bytes[i + 1] = 0; bytes[i + 2] = 0
                } else {
                    bytes[i] = 0; bytes[i + 1] = 0; bytes[i + 2] = 255
                }
            }
        }
        return bytes
    }

    func testWandSelectsOnlySimilarColor() {
        let rgba = twoColorBytes(width: 20, height: 10, leftWidth: 10)
        guard let mask = MagicWand.select(rgba: rgba, width: 20, height: 10, seedX: 2, seedY: 5, tolerance: 0.1) else {
            XCTFail("mask")
            return
        }
        XCTAssertEqual(Int(mask.bytes[5 * 20 + 3]), 255)
        XCTAssertEqual(Int(mask.bytes[5 * 20 + 15]), 0)
        XCTAssertEqual(MaskCodec.coverage(of: mask), 0.5, accuracy: 0.001)
    }

    func testWandToleranceGrowsSelection() {
        // Gradasi abu-abu: kolom x bernilai x * 10.
        var rgba = [UInt8](repeating: 255, count: 20 * 10 * 4)
        for y in 0..<10 {
            for x in 0..<20 {
                let i = (y * 20 + x) * 4
                let v = UInt8(x * 10)
                rgba[i] = v; rgba[i + 1] = v; rgba[i + 2] = v
            }
        }
        guard let tight = MagicWand.select(rgba: rgba, width: 20, height: 10, seedX: 0, seedY: 0, tolerance: 0.0),
              let loose = MagicWand.select(rgba: rgba, width: 20, height: 10, seedX: 0, seedY: 0, tolerance: 1.0) else {
            XCTFail("mask")
            return
        }
        let tightCount = tight.bytes.filter { $0 > 127 }.count
        let looseCount = loose.bytes.filter { $0 > 127 }.count
        XCTAssertEqual(tightCount, 10)          // hanya kolom pertama
        XCTAssertGreaterThan(looseCount, tightCount * 5)
    }

    func testWandOnlyFollowsConnectedPixels() {
        // Merah di x 0...4 dan 16...20, biru di tengah.
        let width = 21
        let height = 5
        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let i = (y * width + x) * 4
                let isRed = x <= 4 || x >= 16
                rgba[i] = isRed ? 255 : 0
                rgba[i + 1] = 0
                rgba[i + 2] = isRed ? 0 : 255
            }
        }
        guard let mask = MagicWand.select(rgba: rgba, width: width, height: height, seedX: 2, seedY: 2,
                                          tolerance: 0.1) else {
            XCTFail("mask")
            return
        }
        XCTAssertEqual(Int(mask.bytes[2 * width + 1]), 255)
        XCTAssertEqual(Int(mask.bytes[2 * width + 18]), 0)
    }

    func testWandRejectsBadInput() {
        XCTAssertNil(MagicWand.select(rgba: [1, 2, 3], width: 4, height: 4, seedX: 0, seedY: 0, tolerance: 0.5))
        XCTAssertNil(MagicWand.select(rgba: [], width: 0, height: 0, seedX: 0, seedY: 0, tolerance: 0.5))
    }

    // MARK: Seleksi diratakan

    func testFlattenedMaskCombinesBaseAndStrokes() {
        let black = cutSolid(0, 0, 0, width: 20, height: 16)
        let whiteLeft = cutSolid(1, 1, 1, width: 10, height: 16)
        let base = whiteLeft.composited(over: black)
        let resolver: AssetResolver = { name in
            return name == "mask-base.png" ? base : nil
        }
        var spec = SelectionSpec()
        spec.baseMaskID = "mask-base.png"
        spec.strokes = [
            cutStroke(StrokeKind.eraser, x: 0.25, y: 0.5, size: 0.1),   // lubang di tengah area kiri
            cutStroke(StrokeKind.color, x: 0.75, y: 0.5, size: 0.1)     // tambahan di area kanan
        ]
        guard let flat = SelectionRenderer.flattenedMask(spec, width: 100, height: 80, assets: resolver) else {
            XCTFail("flatten")
            return
        }
        XCTAssertEqual(flat.width, 100)
        XCTAssertEqual(flat.height, 80)
        XCTAssertGreaterThan(Int(flat.bytes[10 * 100 + 10]), 240)   // kiri: terpilih
        XCTAssertLessThan(Int(flat.bytes[40 * 100 + 25]), 15)       // lubang hasil hapus
        XCTAssertGreaterThan(Int(flat.bytes[40 * 100 + 75]), 240)   // tambahan di kanan
        XCTAssertLessThan(Int(flat.bytes[10 * 100 + 90]), 15)       // kanan jauh: tidak terpilih
    }

    func testFlattenedMaskAppliesInvert() {
        var spec = cutSelection()
        spec.invert = true
        guard let flat = SelectionRenderer.flattenedMask(spec, width: 100, height: 80, assets: nil) else {
            XCTFail("flatten")
            return
        }
        XCTAssertLessThan(Int(flat.bytes[20 * 100 + 25]), 15)
        XCTAssertGreaterThan(Int(flat.bytes[60 * 100 + 75]), 240)
    }

    // MARK: Langkah potong latar dan warna latar

    func testCutoutMakesOutsideTransparent() {
        let out = RenderEngine.shared.applyStep(EditStep.cuttingOut(keeping: cutSelection()),
                                                to: cutSolid(0.2, 0.6, 0.3), assets: nil)
        XCTAssertEqual(out.extent.width, 100, accuracy: 0.5)
        XCTAssertEqual(out.extent.height, 80, accuracy: 0.5)
        XCTAssertGreaterThan(cutPixel(out, 25, 60).a, 240)
        XCTAssertLessThan(cutPixel(out, 75, 20).a, 15)
    }

    func testCutoutOfInvertedSelectionRemovesTheSelectedArea() {
        var spec = cutSelection()
        spec.invert = true
        let out = RenderEngine.shared.applyStep(EditStep.cuttingOut(keeping: spec),
                                                to: cutSolid(0.2, 0.6, 0.3), assets: nil)
        XCTAssertLessThan(cutPixel(out, 25, 60).a, 15)
        XCTAssertGreaterThan(cutPixel(out, 75, 20).a, 240)
    }

    func testCutoutWithoutSelectionKeepsEverything() {
        let out = RenderEngine.shared.applyStep(EditStep.cuttingOut(keeping: SelectionSpec()),
                                                to: cutSolid(0.2, 0.6, 0.3), assets: nil)
        XCTAssertGreaterThan(cutPixel(out, 75, 20).a, 240)
    }

    func testBackgroundFillsTransparentArea() {
        let image = cutSolid(0.2, 0.6, 0.3)
        let cut = RenderEngine.shared.applyStep(EditStep.cuttingOut(keeping: cutSelection()), to: image, assets: nil)
        let filled = RenderEngine.shared.applyStep(EditStep.fillingBackground(RGBAColor.red), to: cut, assets: nil)
        let outside = cutPixel(filled, 75, 20)
        XCTAssertGreaterThan(outside.a, 240)
        XCTAssertGreaterThan(outside.r, 180)
        XCTAssertLessThan(outside.g, 90)
        // Bagian yang dipertahankan tetap hijau.
        let inside = cutPixel(filled, 25, 60)
        XCTAssertGreaterThan(inside.g, inside.r)
    }

    func testCutoutConsumesSelectionAndBackgroundIsNotMasked() {
        var state = EditState()
        state.selection = cutSelection()
        let next = EditorViewModel.applying(EditStep.cuttingOut(keeping: cutSelection()), to: state)
        XCTAssertNil(next.selection)
        XCTAssertEqual(next.steps.count, 1)
        XCTAssertEqual(next.steps.last?.kind, StepKind.cutout)
        XCTAssertNotNil(next.steps.last?.selection)

        var active = EditState()
        active.selection = cutSelection()
        let fill = EditorViewModel.attachingSelection(to: EditStep.fillingBackground(RGBAColor.white), state: active)
        XCTAssertNil(fill.selection)
    }

    func testNewStepKindsSurviveJSON() throws {
        var state = EditState()
        state.steps = [EditStep.cuttingOut(keeping: cutSelection()), EditStep.fillingBackground(RGBAColor.red)]
        let data = try JSONEncoder().encode(state)
        let back = try JSONDecoder().decode(EditState.self, from: data)
        XCTAssertEqual(back, state)
        XCTAssertEqual(back.steps.last?.fill, RGBAColor.red)
    }

    // MARK: Pembantu ekspor

    func testCroppedUsesTopLeftOriginAndZeroesTheExtent() {
        // Atas merah, bawah biru (100 x 80).
        let blue = cutSolid(0, 0, 1)
        let red = cutSolid(1, 0, 0, width: 100, height: 40).transformed(by: CGAffineTransform(translationX: 0, y: 40))
        let image = red.composited(over: blue)

        let top = Exporter.cropped(image, toNormalized: CGRect(x: 0, y: 0, width: 1, height: 0.5), padding: 0)
        XCTAssertEqual(top.extent.width, 100, accuracy: 0.5)
        XCTAssertEqual(top.extent.height, 40, accuracy: 0.5)
        XCTAssertEqual(top.extent.minX, 0, accuracy: 0.5)
        XCTAssertEqual(top.extent.minY, 0, accuracy: 0.5)
        XCTAssertGreaterThan(cutPixel(top, 10, 10).r, 200)

        let middle = Exporter.cropped(image, toNormalized: CGRect(x: 0.25, y: 0.25, width: 0.5, height: 0.5), padding: 0)
        XCTAssertEqual(middle.extent.width, 50, accuracy: 0.5)
        XCTAssertEqual(middle.extent.height, 40, accuracy: 0.5)
    }

    func testFittedNeverEnlarges() {
        let big = cutSolid(0.5, 0.5, 0.5, width: 4000, height: 3000)
        let small = Exporter.fitted(big, maxPixel: 2048)
        XCTAssertEqual(small.extent.width, 2048, accuracy: 1)
        XCTAssertEqual(small.extent.height, 1536, accuracy: 1)
        let tiny = cutSolid(0.5, 0.5, 0.5, width: 100, height: 80)
        XCTAssertEqual(Exporter.fitted(tiny, maxPixel: 2048).extent.width, 100, accuracy: 0.5)
    }

    func testPNGKeepsTransparency() throws {
        let cut = RenderEngine.shared.applyStep(EditStep.cuttingOut(keeping: cutSelection()),
                                                to: cutSolid(0.2, 0.6, 0.3), assets: nil)
        let data = try Exporter.pngData(of: cut)
        XCTAssertGreaterThan(data.count, 50)
        guard let image = UIImage(data: data), let cg = image.cgImage else {
            XCTFail("decode")
            return
        }
        XCTAssertEqual(cg.width, 100)
        XCTAssertEqual(cg.height, 80)
        // Ada piksel transparan dan piksel terlihat.
        let box = MaskCodec.opaqueBounds(of: cg)
        XCTAssertNotNil(box)
        if let b = box {
            XCTAssertLessThan(Double(b.width), 0.6)
        }
    }

    // MARK: Album Cutouts

    func testCutoutStoreSavesListsAndDeletes() throws {
        let dir = tempFolder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = CutoutStore(root: dir)
        XCTAssertTrue(store.list().isEmpty)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30), format: format)
        let image = renderer.image { _ in
            UIColor.green.setFill()
            UIBezierPath(ovalIn: CGRect(x: 5, y: 5, width: 30, height: 20)).fill()
        }
        guard let png = image.pngData() else {
            XCTFail("png")
            return
        }
        let first = try store.save(pngData: png, thumbnailPNG: nil)
        let second = try store.save(pngData: png, thumbnailPNG: png)
        let items = store.list()
        XCTAssertEqual(items.count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.thumbnailURL.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.url.path))
        XCTAssertFalse(items.contains(where: { $0.id.hasSuffix(".thumb") }))

        store.delete(first)
        XCTAssertEqual(store.list().count, 1)
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.url.path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: first.thumbnailURL.path))
    }
}
