import Foundation
import UIKit
import ImageIO

/// Satu potongan (gambar PNG dengan latar transparan) di album "Cutouts".
struct CutoutItem: Identifiable, Equatable {
    let id: String              // nama dasar berkas (UUID)
    let url: URL                // PNG penuh
    let thumbnailURL: URL       // PNG kecil untuk daftar
    let date: Date
}

/// Album "Cutouts": folder Documents/Cutouts/ berisi potongan yang bisa dipakai ulang di proyek lain.
final class CutoutStore {
    static let shared = CutoutStore(root: nil)

    let root: URL
    private let fm = FileManager.default
    private static let thumbSuffix = ".thumb.png"

    init(root: URL?) {
        if let r = root {
            self.root = r
        } else {
            let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            self.root = docs.appendingPathComponent("Cutouts", isDirectory: true)
        }
        try? FileManager.default.createDirectory(at: self.root, withIntermediateDirectories: true)
    }

    private func fullURL(_ id: String) -> URL {
        return root.appendingPathComponent(id + ".png")
    }

    private func thumbURL(_ id: String) -> URL {
        return root.appendingPathComponent(id + CutoutStore.thumbSuffix)
    }

    /// Menyimpan potongan baru. `thumbnailPNG` boleh nil (dibuat dari gambar penuh).
    @discardableResult
    func save(pngData: Data, thumbnailPNG: Data?) throws -> CutoutItem {
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        let id = UUID().uuidString
        try pngData.write(to: fullURL(id), options: [.atomic])
        var thumb = thumbnailPNG
        if thumb == nil, let cg = ImageLoader.thumbnail(url: fullURL(id), maxPixel: 256) {
            thumb = UIImage(cgImage: cg).pngData()
        }
        if let t = thumb {
            try? t.write(to: thumbURL(id), options: [.atomic])
        }
        return CutoutItem(id: id, url: fullURL(id), thumbnailURL: thumbURL(id), date: Date())
    }

    /// Semua potongan, yang terbaru di atas.
    func list() -> [CutoutItem] {
        let keys: [URLResourceKey] = [.contentModificationDateKey]
        let items = (try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: keys)) ?? []
        var result: [CutoutItem] = []
        for url in items {
            let name = url.lastPathComponent
            if !name.hasSuffix(".png") || name.hasSuffix(CutoutStore.thumbSuffix) { continue }
            let id = String(name.dropLast(4))
            let values = try? url.resourceValues(forKeys: Set(keys))
            let date = values?.contentModificationDate ?? Date.distantPast
            result.append(CutoutItem(id: id, url: url, thumbnailURL: thumbURL(id), date: date))
        }
        result.sort { $0.date > $1.date }
        return result
    }

    func delete(_ item: CutoutItem) {
        try? fm.removeItem(at: item.url)
        try? fm.removeItem(at: item.thumbnailURL)
    }
}
