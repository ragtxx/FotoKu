import Foundation
import UIKit
import ImageIO

enum ProjectStoreError: Error {
    case cannotReadImage
    case cannotWrite
    case notFound
}

/// Penyimpanan proyek di folder Documents/Projects/<uuid>/:
/// project.json, original.<ext>, thumb.jpg (dan assets/ untuk Tahap 2).
final class ProjectStore {
    static let shared = ProjectStore(root: nil)

    let root: URL
    private let fm = FileManager.default

    init(root: URL?) {
        if let r = root {
            self.root = r
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            self.root = docs.appendingPathComponent("Projects", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.root, withIntermediateDirectories: true)
    }

    // MARK: Lokasi

    func folder(for id: UUID) -> URL {
        return root.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func originalURL(for doc: ProjectDocument) -> URL {
        return folder(for: doc.id).appendingPathComponent(doc.originalFile)
    }

    func thumbnailURL(for id: UUID) -> URL {
        return folder(for: id).appendingPathComponent("thumb.jpg")
    }

    func assetsFolder(for id: UUID) -> URL {
        return folder(for: id).appendingPathComponent("assets", isDirectory: true)
    }

    private func jsonURL(for id: UUID) -> URL {
        return folder(for: id).appendingPathComponent("project.json")
    }

    // MARK: JSON

    private func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }

    private func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    // MARK: Baca dan tulis

    func load(id: UUID) throws -> ProjectDocument {
        let url = jsonURL(for: id)
        guard fm.fileExists(atPath: url.path) else { throw ProjectStoreError.notFound }
        let data = try Data(contentsOf: url)
        return try makeDecoder().decode(ProjectDocument.self, from: data)
    }

    func save(_ doc: ProjectDocument) throws {
        var copy = doc
        copy.modifiedAt = Date()
        let data = try makeEncoder().encode(copy)
        try data.write(to: jsonURL(for: doc.id), options: [.atomic])
    }

    func list() -> [ProjectSummary] {
        var result: [ProjectSummary] = []
        let items = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for item in items {
            guard let id = UUID(uuidString: item.lastPathComponent) else { continue }
            guard let doc = try? load(id: id) else { continue }
            let thumb = thumbnailURL(for: id)
            let summary = ProjectSummary(
                id: id,
                name: doc.name,
                modifiedAt: doc.modifiedAt,
                pixelWidth: doc.pixelWidth,
                pixelHeight: doc.pixelHeight,
                thumbnailURL: fm.fileExists(atPath: thumb.path) ? thumb : nil)
            result.append(summary)
        }
        result.sort { $0.modifiedAt > $1.modifiedAt }
        return result
    }

    // MARK: Membuat proyek

    /// Membuat proyek dari berkas gambar. `option` = .fast memperkecil ke 2048 px.
    func createFromFile(_ source: URL, name: String, option: ImportSizeOption) throws -> ProjectDocument {
        guard let src = CGImageSourceCreateWithURL(source as CFURL, nil),
              let size = ImageLoader.pixelSize(source: src) else {
            throw ProjectStoreError.cannotReadImage
        }
        let id = UUID()
        let dir = folder(for: id)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        var fileName = "original." + ImageLoader.fileExtension(source: src)
        var finalSize = size
        let longSide = max(size.width, size.height)

        if option == .fast && longSide > 2048 {
            guard let small = ImageLoader.thumbnail(source: src, maxPixel: 2048),
                  let data = ImageLoader.jpegData(from: small, quality: 0.92) else {
                try? fm.removeItem(at: dir)
                throw ProjectStoreError.cannotReadImage
            }
            fileName = "original.jpg"
            try data.write(to: dir.appendingPathComponent(fileName), options: [.atomic])
            finalSize = CGSize(width: small.width, height: small.height)
        } else {
            try fm.copyItem(at: source, to: dir.appendingPathComponent(fileName))
        }

        var doc = ProjectDocument(id: id,
                                  name: name,
                                  originalFile: fileName,
                                  pixelWidth: Int(finalSize.width),
                                  pixelHeight: Int(finalSize.height))
        if let gps = ImageLoader.gpsCoordinate(source: src) {
            doc.latitude = gps.0
            doc.longitude = gps.1
        }
        writeThumbnail(for: doc)
        try save(doc)
        return doc
    }

    /// Kanvas kosong berwarna solid.
    func createBlank(width: Int, height: Int, color: RGBAColor, name: String) throws -> ProjectDocument {
        let w = min(max(width, 16), 4096)
        let h = min(max(height, 16), 4096)
        let id = UUID()
        let dir = folder(for: id)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format)
        let image = renderer.image { ctx in
            color.uiColor.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
        guard let png = image.pngData() else {
            try? fm.removeItem(at: dir)
            throw ProjectStoreError.cannotWrite
        }
        try png.write(to: dir.appendingPathComponent("original.png"), options: [.atomic])
        let doc = ProjectDocument(id: id, name: name, originalFile: "original.png",
                                  pixelWidth: w, pixelHeight: h, isBlank: true)
        writeThumbnail(for: doc)
        try save(doc)
        return doc
    }

    func writeThumbnail(for doc: ProjectDocument) {
        let url = originalURL(for: doc)
        guard let cg = ImageLoader.thumbnail(url: url, maxPixel: 480),
              let data = ImageLoader.jpegData(from: cg, quality: 0.8) else { return }
        try? data.write(to: thumbnailURL(for: doc.id), options: [.atomic])
    }

    /// Menyimpan gambar hasil render sebagai thumbnail proyek.
    func writeThumbnail(cgImage: CGImage, id: UUID) {
        let small = ImageLoader.downscaled(cgImage, maxPixel: 480)
        guard let data = small.jpegData(compressionQuality: 0.8) else { return }
        try? data.write(to: thumbnailURL(for: id), options: [.atomic])
    }

    // MARK: Kelola proyek

    func duplicate(id: UUID, newName: String) throws -> ProjectDocument {
        var doc = try load(id: id)
        let newID = UUID()
        try fm.copyItem(at: folder(for: id), to: folder(for: newID))
        doc.id = newID
        doc.name = newName
        doc.createdAt = Date()
        try save(doc)
        return doc
    }

    func rename(id: UUID, to name: String) {
        guard var doc = try? load(id: id) else { return }
        doc.name = name
        try? save(doc)
    }

    func delete(id: UUID) {
        try? fm.removeItem(at: folder(for: id))
    }
}
