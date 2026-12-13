import CoreImage
import CoreGraphics

/// Definisi satu efek instan. `make` menghasilkan efek penuh; bila `blends` bernilai true,
/// hasilnya dicampur dengan gambar asli sesuai kekuatan. Bila false, efek memakai
/// `params.strength` sendiri (mis. Pixelize).
struct EffectDef: Identifiable {
    let id: String
    let name: String
    let category: String
    let usesColor: Bool
    let usesCenter: Bool
    let blends: Bool
    let make: (CIImage, EffectParams) -> CIImage
}

enum FilterLibrary {
    static let all: [EffectDef] = [
        EffectDef(id: "mono", name: "Hitam Putih", category: "Dasar",
                  usesColor: false, usesCenter: false, blends: true,
                  make: { img, _ in img.fk("CIPhotoEffectMono") }),
        EffectDef(id: "sepia", name: "Sepia", category: "Dasar",
                  usesColor: false, usesCenter: false, blends: true,
                  make: { img, _ in img.fk("CISepiaTone", ["inputIntensity": 1.0]) }),
        EffectDef(id: "instant", name: "Instant", category: "Film",
                  usesColor: false, usesCenter: false, blends: true,
                  make: { img, _ in img.fk("CIPhotoEffectInstant") }),
        EffectDef(id: "noir", name: "Noir", category: "Dasar",
                  usesColor: false, usesCenter: false, blends: true,
                  make: { img, _ in img.fk("CIPhotoEffectNoir") })
    ]

    static func def(for id: String) -> EffectDef? {
        return all.first(where: { $0.id == id })
    }

    static func displayName(for id: String) -> String {
        if let d = def(for: id) { return L(d.name) }
        return id
    }

    static func apply(_ p: EffectParams, to img: CIImage) -> CIImage {
        guard let d = def(for: p.id) else { return img }
        let strength = fkClamp(p.strength, 0, 1)
        if strength <= 0.001 { return img }
        let full = d.make(img, p).cropped(to: img.extent)
        let out = d.blends ? img.fkBlended(with: full, amount: strength) : full
        return out.cropped(to: img.extent)
    }
}
