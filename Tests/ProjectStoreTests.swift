import XCTest
import UIKit
@testable import FotoKu

final class ProjectStoreTests: XCTestCase {
    private var root: URL!
    private var store: ProjectStore!

    override func setUp() {
        super.setUp()
        root = FileManager.default.temporaryDirectory
            .appendingPathComponent("fk-tests-" + UUID().uuidString, isDirectory: true)
        store = ProjectStore(root: root)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
        super.tearDown()
    }

    private func writeJPEG(width: Int, height: Int, to url: URL) throws {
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
        let data = image.jpegData(compressionQuality: 0.9)!
        try data.write(to: url)
    }

    func testCreateBlankAndLoad() throws {
        let doc = try store.createBlank(width: 300, height: 200, color: RGBAColor.white, name: "Tes")
        XCTAssertEqual(doc.pixelWidth, 300)
        XCTAssertEqual(doc.pixelHeight, 200)
        let loaded = try store.load(id: doc.id)
        XCTAssertEqual(loaded.name, "Tes")
        XCTAssertTrue(loaded.isBlank)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.originalURL(for: loaded).path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.thumbnailURL(for: doc.id).path))
    }

    func testSaveStatePersists() throws {
        var doc = try store.createBlank(width: 100, height: 100, color: RGBAColor.black, name: "A")
        doc.state.steps.append(EditStep.rotating90(1))
        doc.state.steps.append(EditStep.adjusting(AdjustParams(brightness: 0.25)))
        try store.save(doc)
        let loaded = try store.load(id: doc.id)
        XCTAssertEqual(loaded.state.steps.count, 2)
        XCTAssertEqual(loaded.state.steps[1].adjust?.brightness ?? 0, 0.25, accuracy: 0.0001)
    }

    func testListIsSortedByModifiedDate() throws {
        let first = try store.createBlank(width: 64, height: 64, color: RGBAColor.white, name: "Pertama")
        Thread.sleep(forTimeInterval: 1.1)
        let second = try store.createBlank(width: 64, height: 64, color: RGBAColor.white, name: "Kedua")
        let list = store.list()
        XCTAssertEqual(list.count, 2)
        XCTAssertEqual(list.first?.id, second.id)
        XCTAssertEqual(list.last?.id, first.id)
    }

    func testRenameDuplicateDelete() throws {
        let doc = try store.createBlank(width: 64, height: 64, color: RGBAColor.white, name: "Asli")
        store.rename(id: doc.id, to: "Baru")
        XCTAssertEqual(try store.load(id: doc.id).name, "Baru")

        let copy = try store.duplicate(id: doc.id, newName: "Salinan")
        XCTAssertNotEqual(copy.id, doc.id)
        XCTAssertEqual(store.list().count, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: store.originalURL(for: copy).path))

        store.delete(id: doc.id)
        XCTAssertEqual(store.list().count, 1)
        XCTAssertEqual(store.list().first?.id, copy.id)
    }

    func testImportFastDownscalesAndMaximumKeeps() throws {
        let file = root.appendingPathComponent("besar.jpg")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try writeJPEG(width: 3000, height: 2000, to: file)

        let fast = try store.createFromFile(file, name: "Cepat", option: .fast)
        XCTAssertEqual(max(fast.pixelWidth, fast.pixelHeight), 2048)

        let full = try store.createFromFile(file, name: "Penuh", option: .maximum)
        XCTAssertEqual(full.pixelWidth, 3000)
        XCTAssertEqual(full.pixelHeight, 2000)
    }

    func testExportAppliesSteps() throws {
        var doc = try store.createBlank(width: 200, height: 100, color: RGBAColor.white, name: "Ekspor")
        doc.state.steps.append(EditStep.rotating90(1))
        try store.save(doc)

        let png = try Exporter.exportData(doc: doc, store: store, format: ExportFormat.png, watermark: nil)
        let pngImage = UIImage(data: png)
        XCTAssertNotNil(pngImage)
        XCTAssertEqual(pngImage?.size.width ?? 0, 100, accuracy: 1)
        XCTAssertEqual(pngImage?.size.height ?? 0, 200, accuracy: 1)

        let jpg = try Exporter.exportData(doc: doc, store: store, format: ExportFormat.jpegHigh,
                                          watermark: "Dibuat dengan FotoKu")
        let jpgImage = UIImage(data: jpg)
        XCTAssertNotNil(jpgImage)
        XCTAssertEqual(jpgImage?.size.width ?? 0, 100, accuracy: 1)
    }

    func testOldProjectFileWithMissingFieldsStillLoads() throws {
        let doc = try store.createBlank(width: 64, height: 64, color: RGBAColor.white, name: "Lama")
        let json = """
        {"id":"\(doc.id.uuidString)","originalFile":"original.png","pixelWidth":64,"pixelHeight":64}
        """
        let url = store.folder(for: doc.id).appendingPathComponent("project.json")
        try json.data(using: .utf8)!.write(to: url)
        let loaded = try store.load(id: doc.id)
        XCTAssertEqual(loaded.pixelWidth, 64)
        XCTAssertTrue(loaded.state.steps.isEmpty)
    }
}
