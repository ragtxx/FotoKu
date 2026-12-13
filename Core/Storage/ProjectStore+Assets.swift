import Foundation
import CoreImage

extension ProjectStore {
    /// Mencari berkas aset proyek (mask, foto sisipan) di folder assets/ proyek.
    func assetResolver(for id: UUID) -> AssetResolver {
        let dir = assetsFolder(for: id)
        return { name in
            let url = dir.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: url.path) { return nil }
            return CIImage(contentsOf: url)
        }
    }

    /// Menyimpan data sebagai aset proyek dan mengembalikan nama berkasnya.
    @discardableResult
    func saveAsset(_ data: Data, named name: String, for id: UUID) throws -> String {
        let dir = assetsFolder(for: id)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try data.write(to: dir.appendingPathComponent(name), options: [.atomic])
        return name
    }
}
