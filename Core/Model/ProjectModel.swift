import Foundation
import CoreGraphics

/// Pilihan ukuran saat mengimpor foto besar.
enum ImportSizeOption: String, Codable, CaseIterable {
    case maximum    // pertahankan berkas asli
    case fast       // perkecil ke sisi terpanjang 2048 px
    case ask        // selalu tanya
}

/// Isi berkas project.json di folder proyek.
struct ProjectDocument: Codable, Identifiable, Equatable {
    var version: Int
    var id: UUID
    var name: String
    var createdAt: Date
    var modifiedAt: Date
    var originalFile: String          // nama berkas gambar asli di folder proyek
    var pixelWidth: Int               // ukuran piksel setelah orientasi EXIF diterapkan
    var pixelHeight: Int
    var state: EditState
    var latitude: Double?
    var longitude: Double?
    var isBlank: Bool

    init(id: UUID = UUID(),
         name: String,
         originalFile: String,
         pixelWidth: Int,
         pixelHeight: Int,
         isBlank: Bool = false,
         latitude: Double? = nil,
         longitude: Double? = nil) {
        self.version = 1
        self.id = id
        self.name = name
        self.createdAt = Date()
        self.modifiedAt = Date()
        self.originalFile = originalFile
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.state = EditState()
        self.latitude = latitude
        self.longitude = longitude
        self.isBlank = isBlank
    }

    enum CodingKeys: String, CodingKey {
        case version, id, name, createdAt, modifiedAt, originalFile
        case pixelWidth, pixelHeight, state, latitude, longitude, isBlank
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(Int.self, forKey: .version)) ?? 1
        id = try c.decode(UUID.self, forKey: .id)
        name = (try? c.decode(String.self, forKey: .name)) ?? "Proyek"
        createdAt = (try? c.decode(Date.self, forKey: .createdAt)) ?? Date()
        modifiedAt = (try? c.decode(Date.self, forKey: .modifiedAt)) ?? Date()
        originalFile = try c.decode(String.self, forKey: .originalFile)
        pixelWidth = try c.decode(Int.self, forKey: .pixelWidth)
        pixelHeight = try c.decode(Int.self, forKey: .pixelHeight)
        // Bila langkah penyuntingan tidak terbaca (mis. dari versi lain), foto asli tetap selamat.
        state = (try? c.decode(EditState.self, forKey: .state)) ?? EditState()
        latitude = try? c.decodeIfPresent(Double.self, forKey: .latitude)
        longitude = try? c.decodeIfPresent(Double.self, forKey: .longitude)
        isBlank = (try? c.decode(Bool.self, forKey: .isBlank)) ?? false
    }
}

/// Ringkasan proyek untuk grid "Proyek Saya".
struct ProjectSummary: Identifiable, Equatable {
    let id: UUID
    var name: String
    var modifiedAt: Date
    var pixelWidth: Int
    var pixelHeight: Int
    var thumbnailURL: URL?
}
